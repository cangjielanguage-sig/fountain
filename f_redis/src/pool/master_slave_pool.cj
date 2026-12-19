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
package fountain::f_redis.pool

import std.collection.{ArrayList, HashMap}
import fountain::f_base.ExtendThreadLocal
import std.sync.*
import std.time.*
import fountain::f_redis.client.SingleClient
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{ConnectionException, PoolExhaustedException, RedisErrorException, UnavailableNodeException}

/** 主从组里的一个节点。`isActive` 是**派生观测值**，真源是 `MasterSlavePool.active`。 */
protected class MasterSlave {
    private let active: AtomicBool

    public MasterSlave(active: Bool, public let host: String, public let port: UInt16) {
        this.active = AtomicBool(active)
    }

    protected mut prop isActive: Bool {
        get() {
            active.load()
        }
        set(value) {
            active.store(value)
        }
    }

    public func key(): String {
        return host + ":" + port.toString()
    }
}

/**
 * 主从池：**只为当前 active 节点建池**，其余节点只记配置不建连接。
 *
 * 理由：业务只访问主节点，替每个从节点预先建池等于常驻一批永远用不上的连接。
 * 切换时为目标节点按配置**新建**一个池，替换引用后关闭旧池。
 * 读写路径：现阶段 active 是唯一可用节点（读分流见 design §14.4，尚未实现）。
 */
public class MasterSlavePool <: UnavailableSwitch {
    private let pool: AtomicReference<ClientPool>
    private let active: AtomicReference<Box<String>>
    private let hosts: HashMap<String, MasterSlave>
    private let configs: HashMap<String, EndpointConfig>
    private let mutex = Mutex()
    /** 从节点池（按构造顺序；主动节点若在从列表中会被跳过）。懒建连接，构造不连。 */
    private let replicaPools: HashMap<String, ClientPool>
    private let replicaOrder: ArrayList<String>
    /** 本线程刚写过的键（读己之写）：命中则同线程读同一键回主读；每条线程最多保留 128 个。 */
    private let recentWrites = ThreadLocal<ArrayList<String>>()
    private var closed = false
    private let initSize: Int64
    private let minSize: Int64
    private let maxSize: Int64
    private let borrowTimeout: Duration
    private let commandTimeout: ?Duration
    private let checkOnCreation: Bool
    private let checkOnBorrowing: Bool
    private let checkOnReturning: Bool
    /** 是否启用读分流到从节点。 */
    private let readFromReplicas: Bool
    /** 读从前是否先向从连接发送 `READONLY`（集群从节点必须开启才允许在从节点执行读命令）。 */
    private let readonlyOnReplicas: Bool
    /** 主节点是否被标记不可用（T9.4b）：写/固定走主立即失败，读降级到从。 */
    private let primaryDown: AtomicBool

    /** 第一个配置是主，其余为从；构造时只为主动节点建池。 */
    public init(master: EndpointConfig, slaves: Array<EndpointConfig>,
                initSize!: Int64 = 5, minSize!: Int64 = 5, maxSize!: Int64 = 64,
                borrowTimeout!: Duration = Duration.Max, commandTimeout!: ?Duration = None,
                checkOnCreation!: Bool = false, checkOnBorrowing!: Bool = true,
                checkOnReturning!: Bool = false, readFromReplicas!: Bool = true,
                readonlyOnReplicas!: Bool = false,
                primaryUnavailable!: Bool = false) {
        this.primaryDown = AtomicBool(primaryUnavailable)
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.commandTimeout = commandTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
        this.readFromReplicas = readFromReplicas
        this.readonlyOnReplicas = readonlyOnReplicas

        let hosts = HashMap<String, MasterSlave>()
        let configs = HashMap<String, EndpointConfig>()
        let all = ArrayList<EndpointConfig>()
        all.add(master)
        for (s in slaves) {
            all.add(s)
        }
        var index: Int64 = 0
        for (cfg in all) {
            let node = MasterSlave(index == 0, cfg.host, cfg.port)
            hosts[node.key()] = node
            configs[node.key()] = cfg
            index += 1
        }
        var actives = 0
        for ((_, node) in hosts) {
            if (node.isActive) {
                actives += 1
            }
        }
        if (actives != 1) {
            throw RedisErrorException("master-slave topology must have exactly one active node, got ${actives}")
        }
        let firstKey = master.host + ":" + master.port.toString()
        this.hosts = hosts
        this.configs = configs
        // 主不可用场景（Sentinel 探测主不可达、从可达）：主池以 0 预热 / 0 最小值懒壳创建，
        // 不发起任何指向主节点的建连；borrow/borrowBlocking 会先因 primaryDown 直接失败。
        let eagerInit = if (primaryUnavailable) { 0 } else { initSize }
        let eagerMin = if (primaryUnavailable) { 0 } else { minSize }
        this.pool = AtomicReference<ClientPool>(
            ClientPool.regular(master, initSize: eagerInit, minSize: eagerMin, maxSize: maxSize,
                               borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                               checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                               checkOnReturning: checkOnReturning))
        this.active = AtomicReference<Box<String>>(Box<String>(firstKey))
        // 从池**真懒建**：初始化不创建任何从池（也不建连接）；首次读分流借用时才创建
        this.replicaPools = HashMap<String, ClientPool>()
        let order = ArrayList<String>()
        for (cfg in slaves) {
            let rk = cfg.host + ":" + cfg.port.toString()
            if (rk != firstKey && !order.contains(rk)) {
                order.add(rk)
            }
        }
        this.replicaOrder = order
    }

    /** 懒建某从节点池（加锁；初始化阶段不建从池）。 */
    private func replicaPoolFor(rk: String): ClientPool {
        synchronized(mutex) {
            if (closed) {
                throw PoolExhaustedException("master-slave pool is closed")
            }
            match (replicaPools.get(rk)) {
                case Some(p) => return p
                case None => ()
            }
            let cfg = configs[rk]
            let p = ClientPool.regular(cfg, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                       borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                       checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                       checkOnReturning: checkOnReturning)
            replicaPools[rk] = p
            return p
        }
    }

    /** 记录本线程写入的键（读己之写窗口；仅保留最近 128 个）。 */
    public func markWriteKey(key: String): Unit {
        let list = recentWrites.getOrCompute({ => ArrayList<String>() })
        if (list.contains(key)) {
            return
        }
        if (list.size >= 128) {
            list.remove(at: 0)
        }
        list.add(key)
    }

    public func markWriteKeys(keys: Array<String>): Unit {
        for (k in keys) {
            markWriteKey(k)
        }
    }

    public func hasPendingWrite(key: String): Bool {
        match (recentWrites.get()) {
            case Some(list) => return list.contains(key)
            case None => return false
        }
    }

    /**
     * 只读命令读分流：有从节点且有键时优先从节点（轮询尝试可用从节点），否则主节点。
     * - 延迟不等待：直接读从节点；
     * - 同线程刚写过该键（读己之写）→ 回主读；
     * - 从池借不出连接时顺延下一个从，全部失败回落到主；
     * - 命令本身抛错（如 WRONGTYPE）直接上报，不偷偷改走主重试。
     */
    public func doExecuteRead<T>(key: ?String, body: (SingleClient) -> T): T {
        if (closed) {
            throw PoolExhaustedException("master-slave pool is closed")
        }
        if (!readFromReplicas) {
            return execMaster(body)
        }
        let down = primaryDown.load()
        if (!down) {
            if (let Some(k) <- key) {
                if (hasPendingWrite(k)) {
                    return execMaster(body)
                }
            }
        }
        for (rk in replicaOrder) {
            if (rk == activeNode()) {
                continue
            }
            let rp = replicaPoolFor(rk)
            var client: ?SingleClient = None
            try {
                client = Some(rp.borrowRaw())
            } catch (e: Exception) {
                continue
            }
            let c = client.getOrThrow()
            try {
                if (readonlyOnReplicas) {
                    let _rk = c.rawExecute("READONLY", [])
                }
                let r = body(c)
                rp.releaseClient(c)
                return r
            } catch (e: Exception) {
                rp.releaseClientAfterFailure(c)
                // 连接/超时类失败：该从节点视为不可用，顺延下一个从节点；服务端语义错误直接上报，不改走他处重试
                if (let ce: ConnectionException <- e) {
                    continue
                }
                throw e
            }
        }
        if (down) {
            throw UnavailableNodeException(activeNode())
        }
        return execMaster(body)
    }

    public func doExecuteReadKeys<T>(keys: Array<String>, body: (SingleClient) -> T): T {
        if (primaryDown.load()) {
            return doExecuteRead(None, body)
        }
        for (k in keys) {
            if (hasPendingWrite(k)) {
                return execMaster(body)
            }
        }
        return doExecuteRead(None, body)
    }

    /** 主节点执行（读分流回退与读己之写内部使用；生成侧的 doExecuteMaster 负责显式走主）。 */
    private func execMaster<T>(body: (SingleClient) -> T): T {
        let (node, client) = borrow()
        try {
            let r = body(client)
            release(node, client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(node, client)
            throw e
        }
    }

    private func buildPool(cfg: EndpointConfig): ClientPool {
        return ClientPool.regular(cfg, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                  borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                  checkOnCreation: checkOnCreation,
                                  checkOnBorrowing: checkOnBorrowing,
                                  checkOnReturning: checkOnReturning)
    }

    /** 当前 active 节点（"host:port"）。 */
    public func activeNode(): String {
        return active.load().value
    }

    /**
     * 主节点可用性开关（T9.4b）：将当前 active 主节点标记不可用/恢复。
     * - 不可用：写命令（含阻塞/事务）立即抛 `UnavailableNodeException(peer)`；读命令忽略读己之写标记、降级到从节点；
     *   主从池保持存在，不以占位命令替换（占位只用于 Sentinel 单主池，见 design §18）。
     * - 恢复：后续读写恢复正常；读己之写标记仍按线程保留（保守，宁可多读主）。
     * 传入非 active 节点抛 `RedisErrorException`。
     */
    public func markUnavailable(peer: String, unavailable!: Bool = true): Unit {
        synchronized(mutex) {
            if (peer != activeNode()) {
                throw RedisErrorException("unknown or non-active node in master-slave group: " + peer)
            }
            primaryDown.store(unavailable)
        }
    }

    public func isUnavailable(peer: String): Bool {
        return peer == activeNode() && primaryDown.load()
    }

    public func primaryUnavailable(): Bool {
        return primaryDown.load()
    }

    /**
     * 切换 active。目标必须已存在；重复切到当前 active 幂等。
     *
     * `active` 与 `pool` 在同一把锁内一起改，避免"标记指向 A、实际写 B"。
     */
    public func switchActive(host: String, port: UInt16): Unit {
        let key = host + ":" + port.toString()
        var previous: ?ClientPool = None
        synchronized(mutex) {
            if (closed) {
                throw PoolExhaustedException("master-slave pool is closed")
            }
            if (activeNode() == key) {
                return
            }
            let cfg = match (configs.get(key)) {
                case Some(c) => c
                case None => throw RedisErrorException("unknown node in master-slave group: " + key)
            }
            match (hosts.get(activeNode())) {
                case Some(old) => old.isActive = false
                case None => ()
            }
            let target = hosts.get(key).getOrThrow()
            let next = buildPool(cfg)
            previous = Some(pool.load())
            target.isActive = true
            pool.store(next)
            active.store(Box<String>(key))
            // 新 active 是经探测可达的提升节点：清除旧主不可用标记
            primaryDown.store(false)
        }
        // 旧池已无用（业务只访问 active），关闭以释放连接；放在锁外避免阻塞后续切换
        match (previous) {
            case Some(p) => p.close()
            case None => ()
        }
    }

    /** 借一个 active 节点的客户端，返回 `(节点, 客户端)`：切换期间借出的连接凭节点归还。 */
    public func borrow(): (String, SingleClient) {
        if (closed) {
            throw PoolExhaustedException("master-slave pool is closed")
        }
        if (primaryDown.load()) {
            throw UnavailableNodeException(activeNode())
        }
        let key = activeNode()
        return (key, pool.load().borrowRaw())
    }

    /** 命令抛错后的归还：节点不符直接关闭；否则交给 active 池判活并归还（死连接关闭后归池待借出重建）。 */
    public func releaseAfterFailure(node: String, client: SingleClient): Unit {
        if (node != activeNode()) {
            client.close()
            return
        }
        pool.load().releaseClientAfterFailure(client)
    }

    /** 归还到当前池；若期间发生切换（节点不符），直接关闭该连接，避免把旧主连接塞进新主的池。 */
    public func release(node: String, client: SingleClient): Unit {
        if (node == activeNode()) {
            pool.load().releaseClient(client)
        } else {
            client.close()
        }
    }

    /** 借 active 分片的阻塞专用连接（独立阻塞池，不占普通连接）。 */
    public func borrowBlocking(): (String, SingleClient) {
        if (closed) {
            throw PoolExhaustedException("master-slave pool is closed")
        }
        if (primaryDown.load()) {
            throw UnavailableNodeException(activeNode())
        }
        return pool.load().borrowBlocking()
    }

    /** 归还阻塞连接：节点不符（期间切换 active）或分片换了池则关闭。 */
    public func releaseBlocking(node: String, client: SingleClient): Unit {
        if (node == activeNode()) {
            pool.load().releaseBlocking(node, client)
        } else {
            client.close()
        }
    }

    public func releaseBlockingAfterFailure(node: String, client: SingleClient): Unit {
        if (node == activeNode()) {
            pool.load().releaseBlockingAfterFailure(node, client)
        } else {
            client.close()
        }
    }

    public func isClosed(): Bool {
        return closed
    }

    public func close(): Unit {
        synchronized(mutex) {
            if (closed) {
                return
            }
            closed = true
        }
        pool.load().close()
        for ((_, rp) in replicaPools) {
            rp.close()
        }
    }
}
