/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/
package fountain::f_dbd.multid

import fountain::f_base.UnsafeData
import std.collection.ArrayList
import std.database.sql.{Connection, Datasource, SqlOption}
import std.sync.{AtomicBool, AtomicReference, CatchupStyle, Mutex, Timer}
import fountain::f_concurrent.{Int64Weight, LoadBalance, LoadBalanceAlgo, RoundRobin}
import fountain::f_dbpool.{ConnectionException, DatabasePool}
import fountain::f_dbd.common.DbdErrorCode
import fountain::f_dbd.driver.{DbdDatasource, DbdUrl}
import fountain::f_dbd.exception.DbdException
import fountain::f_log.LoggerFactory

/**
 * 当前选择表快照：`balance == None` 表示没有在线且权重为正的节点。
 *
 * 选择表本身不再修改，健康状态变化时整体替换快照（见 `MultiDatasource.refreshNodes`），
 * 避免业务线程与探活线程争用可变路由表。
 */
class NodeSelection {
    let balance: ?LoadBalance<Int64, Unit, Connection>

    init(balance: ?LoadBalance<Int64, Unit, Connection>) {
        this.balance = balance
    }
}

/**
 * 多节点数据源（设计 §6.4）：每个 `fdbm` 节点一个 `DatabasePool`，
 * 连接借用由 `LoadBalance` 按权重选择（轮询 / 随机）。
 *
 * 节点健康监听：按 `multidbm_nodeCheckInterval` 周期对每个节点做独立 `PING` 探活；
 * 失效节点从选择表排除并继续监听，恢复后按原权重重新加入。排除与恢复只替换选择表，
 * 不重建任何 `DatabasePool` 或 `DbdDatasource`。
 *
 * `preferredPooling = false`：本类内部已经是连接池，上层不需要再套一层。
 */
public class MultiDatasource <: Datasource {
    private static let logger = LoggerFactory.getLogger('fountain::f_dbd.multid.MultiDatasource')

    private let nodes: Array<DbdUrl>
    private let datasources: Array<DbdDatasource>
    private let probeDatasources: Array<DbdDatasource>
    private let pools: Array<DatabasePool>
    private let weights: Array<Int64>
    private let algorithmName: String
    private let online: Array<AtomicBool>
    private let selection: AtomicReference<NodeSelection>
    private var timer: ?Timer = None
    private let checkLock = Mutex()
    private let closed = AtomicBool(false)

    /**
     * @param url `multidbm://...` / `multidbd://...`
     * @param opts 统一覆盖各节点凭据与超时（在池创建前写入每个节点）
     */
    public init(url: String, opts!: Array<(String, String)> = []) {
        let parsed = MultiDUrl.parse(url)
        this.nodes = parsed.nodes
        let builtDatasources = ArrayList<DbdDatasource>()
        for (node in nodes) {
            let datasource = DbdDatasource(node, opts: opts)
            builtDatasources.add(datasource)
        }
        this.datasources = builtDatasources.unsafeData()

        // 先校验权重与算法：配置写错时不该先把池（及其后台线程）建出来再抛异常。
        let weights = effectiveWeights(nodes, url)
        this.weights = weights
        var total: Int64 = 0
        for (weight in weights) {
            total += weight
        }
        let loadName = MultiDConfig.getLoadBalance()
        this.algorithmName = loadName
        algorithmOf(loadName, total)

        let initSize = MultiDConfig.getInitSize()
        let minSize = MultiDConfig.getMinSize()
        let maxSize = MultiDConfig.getMaxSize()
        let checkOnCreation = MultiDConfig.getCheckOnCreation()
        let checkOnBorrowing = MultiDConfig.getCheckOnBorrowing()
        let checkOnReturning = MultiDConfig.getCheckOnReturning()
        let connectionLife = MultiDConfig.getConnectionLife()
        let idleTimeout = MultiDConfig.getIdleTimeout()
        let checkInterval = MultiDConfig.getCheckInterval()
        let connectTimeout = MultiDConfig.getConnectTimeout()
        let maxWaiting = MultiDConfig.getMaxWaiting()
        let checkSql = MultiDConfig.getCheckSql()
        let builtPools = ArrayList<DatabasePool>()
        for (datasource in datasources) {
            builtPools.add(DatabasePool(datasource,
                initSize: initSize,
                minSize: minSize,
                maxSize: maxSize,
                checkOnCreation: checkOnCreation,
                checkOnBorrowing: checkOnBorrowing,
                checkOnReturning: checkOnReturning,
                connectionLife: connectionLife,
                idleTimeout: idleTimeout,
                checkInterval: checkInterval,
                connectTimeout: connectTimeout,
                maxWaiting: maxWaiting,
                checkSql: checkSql))
        }
        this.pools = builtPools.unsafeData()

        // 探活使用独立数据源（有界 PING），不占用业务连接池的配额与连接。
        let probeOptions = probeOptionsOf(opts, MultiDConfig.getNodeCheckTimeout())
        let builtProbes = ArrayList<DbdDatasource>()
        for (node in nodes) {
            builtProbes.add(DbdDatasource(node, opts: probeOptions))
        }
        this.probeDatasources = builtProbes.unsafeData()

        let flags = Array<AtomicBool>(nodes.size) { _ => AtomicBool(true) }
        this.online = flags
        this.selection = AtomicReference<NodeSelection>(buildSelection(pools, weights, flags, loadName))

        let nodeCheckInterval = MultiDConfig.getNodeCheckInterval()
        this.timer = Some(Timer.repeat(nodeCheckInterval, nodeCheckInterval, { => monitorTick() }, style: Delay))
    }

    /**
     * 借一条连接（由当前选择表按权重选在线节点）。
     *
     * - 本数据源已关闭 / 池已关闭 → `CONFIG`；
     * - 无在线正权重节点 / 池耗尽等待超时（`ConnectionException` 的其它情形）→ `TIMEOUT`。
     */
    public func connect(): Connection {
        if (closed.load()) {
            throw DbdException(DbdErrorCode.CONFIG, 'the multid datasource is closed')
        }
        let current = selection.load()
        let balance = match (current.balance) {
            case Some(value) => value
            case None => throw DbdException(DbdErrorCode.TIMEOUT,
                'no available fdbm node: all nodes are offline or closed')
        }
        try {
            balance.call(())
        } catch (e: ConnectionException) {
            // 只依据状态判定（G06）：消息文本可被本地化/改写，不得作为契约
            if (closed.load() || anyPoolClosed()) {
                throw DbdException(DbdErrorCode.CONFIG, 'a node pool is closed: ${e.message}', cause: e)
            }
            throw DbdException(DbdErrorCode.TIMEOUT, 'cannot borrow a connection from the node pool: ${e.message}',
                cause: e)
        }
    }

    /**
     * 执行一轮节点探活并刷新选择表（定时器与包内用例共用；受 `checkLock` 串行化）。
     *
     * 每个节点都继续探活（包括已离线节点）；仅在状态翻转时更新并记录日志，
     * 有任一变化才以当前在线且权重为正的节点重建选择表快照。
     */
    func refreshNodes(): Unit {
        synchronized(checkLock) {
            if (!closed.load()) {
                var changed = false
                for (i in 0..nodes.size) {
                    if (closed.load()) {
                        break
                    }
                    let healthy = probeNode(i)
                    let wasOnline = online[i].load()
                    if (healthy != wasOnline) {
                        online[i].store(healthy)
                        changed = true
                        if (healthy) {
                            logger.info('fdbm node ${nodeLabel(i)} recovered; rejoined the cluster pool')
                        } else {
                            logger.warn('fdbm node ${nodeLabel(i)} is unavailable; excluded from the cluster pool')
                        }
                    }
                }
                if (changed && !closed.load()) {
                    selection.store(buildSelection(pools, weights, online, algorithmName))
                }
            }
        }
    }

    /** 定时器回调：整体兜住异常，避免 Timer 任务因未捕获异常失效。 */
    private func monitorTick(): Unit {
        if (closed.load()) {
            return
        }
        try {
            refreshNodes()
        } catch (e: Exception) {
            logger.error('node health check failed', e)
        }
    }

    /** 对单个节点做一次有界探活：成功建立 TX + PING/ACK 即在线，随后释放临时连接。 */
    private func probeNode(index: Int64): Bool {
        let probe = probeDatasources[index]
        try {
            let connection = probe.connect()
            try {
                connection.close()
            } catch (_: Exception) {
                ()
            }
            true
        } catch (e: Exception) {
            logger.debug('health probe to fdbm node ${nodeLabel(index)} failed: ${e.message}')
            false
        }
    }

    private func nodeLabel(index: Int64): String {
        let node = nodes[index]
        '${node.host}:${node.port}'
    }

    /** 任一节点池已关闭（`MultiDatasource` 关闭后池也会被关闭）。 */
    private func anyPoolClosed(): Bool {
        for (pool in pools) {
            if (pool.isClosed()) {
                return true
            }
        }
        false
    }

    /** 转发到每个节点；对已建立的连接不生效（各自持有选项副本）。 */
    public func setOption(key: String, value: String): Unit {
        for (datasource in datasources) {
            datasource.setOption(key, value)
        }
    }

    /**
     * 幂等关闭定时器与全部节点池。
     *
     * **不等待**池内部任务（借用中的连接由应用持有）；需要确定性收尾时应用应先把连接全部归还，
     * 再对池调用 `closeAndAwait`。这里刻意不用 `closeAndAwait`，否则只会白等到超时。
     */
    public func close(): Unit {
        if (closed.swap(true)) {
            return
        }
        match (timer) {
            case Some(value) => value.cancel()
            case None => ()
        }
        for (probe in probeDatasources) {
            try {
                probe.close()
            } catch (_: Exception) {
                ()
            }
        }
        for (pool in pools) {
            try {
                pool.close()
            } catch (_: Exception) {
                ()
            }
        }
    }

    public func isClosed(): Bool {
        closed.load()
    }

    /** 仅为探活数据源追加 `connection_timeout`（覆盖原 opts 中的同名项，其余凭据等选项保留）。 */
    private static func probeOptionsOf(opts: Array<(String, String)>, timeout: Duration): Array<(String, String)> {
        let options = ArrayList<(String, String)>()
        for (pair in opts) {
            if (pair[0] != SqlOption.ConnectionTimeout) {
                options.add(pair)
            }
        }
        options.add((SqlOption.ConnectionTimeout, '${timeout.toMilliseconds()}'))
        options.unsafeData()
    }

    /**
     * 以「在线且权重为正」的节点重建选择表快照。
     *
     * 没有任何可用节点时返回 `None`；否则沿用原算法与权重，闭包仍指向原 `DatabasePool`
     * （不重建任何连接池）。
     */
    private static func buildSelection(pools: Array<DatabasePool>, weights: Array<Int64>,
        online: Array<AtomicBool>, algorithmName: String): NodeSelection {
        var total: Int64 = 0
        for (i in 0..weights.size) {
            if (online[i].load() && weights[i] > 0) {
                total += weights[i]
            }
        }
        if (total <= 0) {
            return NodeSelection(None<LoadBalance<Int64, Unit, Connection>>)
        }
        let balance = LoadBalance<Int64, Unit, Connection>(0, algorithmOf(algorithmName, total))
        // 权重为 0 的节点不注册：累计权重会与前一节点相同，TreeMap 会把前一个覆盖掉。
        for (i in 0..weights.size) {
            if (online[i].load() && weights[i] > 0) {
                let pool = pools[i]
                balance.add(weights[i]) {_ => pool.connect()}
            }
        }
        NodeSelection(Some(balance))
    }

    /** 权重列表：未配置 → 等权；个数与节点数不符 / 全为 0 → `CONFIG`。 */
    private static func effectiveWeights(nodes: Array<DbdUrl>, url: String): Array<Int64> {
        let configured = MultiDConfig.getWeights()
        let weights = if (configured.isEmpty()) {
            Array<Int64>(nodes.size, repeat: 1)
        } else {
            configured
        }
        if (weights.size != nodes.size) {
            throw DbdException(DbdErrorCode.CONFIG,
                'illegal multid url \'${url}\': ${weights.size} weights for ${nodes.size} nodes')
        }
        var positive = false
        for (weight in weights) {
            if (weight < 0) {
                throw DbdException(DbdErrorCode.CONFIG,
                    'illegal multid url \'${url}\': negative weight ${weight}')
            }
            if (weight > 0) {
                positive = true
            }
        }
        if (!positive) {
            throw DbdException(DbdErrorCode.CONFIG,
                'illegal multid url \'${url}\': all node weights are zero')
        }
        weights
    }

    /** 算法名 → `LoadBalanceAlgo`；未知算法 → `CONFIG`。 */
    private static func algorithmOf(name: String, total: Int64): LoadBalanceAlgo<Int64> {
        if (name == 'roundrobin') {
            // min = 1：累计权重桶从 1 开始，`forward(1, inclusive)` 才能落在第一个桶内。
            return RoundRobin<Int64>(1, 1, total)
        }
        if (name == 'random') {
            return Int64Weight(1, total)
        }
        throw DbdException(DbdErrorCode.CONFIG,
            'illegal multidbm_loadbalance \'${name}\': expect random or roundrobin')
    }
}
