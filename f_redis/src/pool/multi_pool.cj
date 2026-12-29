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

import std.collection.{ArrayList, HashMap, HashSet}
import std.sync.*
import std.time.*
import std.convert.*
import fountain::f_log.*
import fountain::f_base.UnsafeData
import fountain::f_redis.client.SingleClient
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig, GroupOptions}
import fountain::f_redis.exception.{BroadcastException, ConnectionException, PoolExhaustedException}
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.ring.{HashRing, MergeMode, KeyPartition, partitionByNode, mergeReplies, sameNodeOrThrow}
import fountain::f_redis.resp.Reply

/**
 * 多节点按键分池：每个节点两个池（普通 + 阻塞），键经一致性哈希环选节点。
 *
 * 与 `ClientPool` 的分工：`ClientPool` 管一条节点连接的生命周期，`MultiPool` 管"哪个键去哪个节点"，
 * 以及多键命令的分片（可拆分命令聚合、不可拆分命令拒绝，见 13.8）。
 */

/** 无键命令广播的结果：成功节点与失败明细（节点, 错误信息），按节点字典序排列。 */
public class BroadcastResult {
    public let succeeded: ArrayList<String>
    public let failed: ArrayList<(String, String)>

    protected init(succeeded: ArrayList<String>, failed: ArrayList<(String, String)>) {
        this.succeeded = succeeded
        this.failed = failed
    }

    public func isComplete(): Bool {
        return failed.size == 0
    }

    /** 失败节点的简要描述，便于日志。 */
    public func failureSummary(): String {
        let parts = ArrayList<String>()
        for ((node, msg) in failed) {
            parts.add(node + ": " + msg)
        }
        return String.join(parts.toArray(), delimiter: "; ")
    }
}

public class MultiPool <: UnavailableSwitch {
    private static let log = LoggerFactory.getLogger('fountain::f_redis.pool')
    private let ring = HashRing()
    let pools = HashMap<String, ClientPool>()
    private let initSize: Int64
    private let minSize: Int64
    private let maxSize: Int64
    private let borrowTimeout: Duration
    private let commandTimeout: ?Duration
    private let checkOnCreation: Bool
    private let checkOnBorrowing: Bool
    private let checkOnReturning: Bool
    private let blocking: ?BlockingPoolOptions
    private let broadcastConcurrent: Bool
    private let mutex = Mutex()
    private let closed = AtomicBool(false)
    /** 不可用主节点是否立即摘出哈希环（T9.4c 生效；仅多主拓扑）。 */
    private let kickUnavailable: Bool
    /** 节点原始配置（恢复重建用；摘环后 pools 不含但仍保留）。 */
    private let nodeConfigs = HashMap<String, EndpointConfig>()
    /** 被标记不可用的节点集合。 */
    private let downNodes = HashSet<String>()

    public init(configs: ArrayList<EndpointConfig>, initSize!: Int64 = 5, minSize!: Int64 = 5,
         maxSize!: Int64 = 64, borrowTimeout!: Duration = Duration.Max,
         commandTimeout!: ?Duration = None, checkOnCreation!: Bool = false,
         checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
         broadcastConcurrent!: Bool = false, options!: ?GroupOptions = None,
         kickUnavailable!: Bool = false, blocking!: ?BlockingPoolOptions = None) {
        this.kickUnavailable = kickUnavailable
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.commandTimeout = commandTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
        this.blocking = blocking
        this.broadcastConcurrent = match (options) {
            case Some(o) => o.broadcastConcurrent
            case None => broadcastConcurrent
        }
        for (cfg in configs) {
            addNode(cfg)
        }
        log.debug{"multi pool created with ${configs.size} node(s)"}
    }

    func addNode(config: EndpointConfig): Unit {
        let peer = config.peer()
        nodeConfigs[peer] = config
        if (pools.contains(peer)) {
            return
        }
        ring.addNode(peer)
        pools[peer] = ClientPool.regular(config, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                        borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                        checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                        checkOnReturning: checkOnReturning, blocking: blocking)
    }

    func removeNode(peer: String): Unit {
        match (pools.get(peer)) {
            case Some(p) => p.close()
            case None => ()
        }
        pools.remove(peer)
        ring.removeNode(peer)
        nodeConfigs.remove(peer)
        downNodes.remove(peer)
    }

    private func buildNodePool(cfg: EndpointConfig): ClientPool {
        return ClientPool.regular(cfg, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                  borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                  checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                  checkOnReturning: checkOnReturning, blocking: blocking)
    }

    /** 取节点池（锁内查找）；关闭或无该节点时抛明确异常。 */
    func poolOf(peer: String): ClientPool {
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("multi pool is closed")
            }
            match (pools.get(peer)) {
                case Some(p) => return p
                case None => throw RedisErrorException("no active pool for node: " + peer)
            }
        }
    }

    func maybePool(peer: String): ?ClientPool {
        synchronized(mutex) {
            return pools.get(peer)
        }
    }

    func snapshotPools(): HashMap<String, ClientPool> {
        let out = HashMap<String, ClientPool>()
        synchronized(mutex) {
            for ((k, v) in pools) {
                out[k] = v
            }
        }
        return out
    }

    /**
     * 节点可用性开关（T9.4c，多主环）：
     * - `kickUnavailable=true`：不可用时摘出活动环并关池（键由其哈希环剩余主承接）；恢复时重建池并重新纳入环；
     * - `kickUnavailable=false`：保留环位置但关闭其池——命中它的命令直接失败、不迁键；恢复时仅重建池；
     * - 幂等；未知节点抛 `RedisErrorException`。
     */
    public func markUnavailable(peer: String, unavailable!: Bool = true): Unit {
        var toClose: ?ClientPool = None
        var buildCfg: ?EndpointConfig = None
        var shouldKick = false
        var markedDown = false
        var markedUp = false
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("multi pool is closed")
            }
            if (!nodeConfigs.contains(peer)) {
                throw RedisErrorException("unknown node in multi pool: " + peer)
            }
            if (unavailable) {
                if (downNodes.contains(peer)) {
                    return
                }
                downNodes.add(peer)
                markedDown = true
                if (kickUnavailable) {
                    ring.removeNode(peer)
                    match (pools.get(peer)) {
                        case Some(p) =>
                            toClose = Some(p)
                            pools.remove(peer)
                        case None => ()
                    }
                } else {
                    match (pools.get(peer)) {
                        case Some(p) => toClose = Some(p)
                        case None => ()
                    }
                }
            } else {
                if (!downNodes.contains(peer)) {
                    return
                }
                downNodes.remove(peer)
                markedUp = true
                buildCfg = Some(nodeConfigs[peer])
                shouldKick = kickUnavailable
            }
        }
        if (markedDown) {
            log.warn{"node ${peer} marked unavailable in multi pool (kick=${kickUnavailable})"}
        }
        if (markedUp) {
            log.debug{"node ${peer} restored in multi pool (kick=${kickUnavailable})"}
        }
        match (toClose) {
            case Some(p) => p.close()
            case None => ()
        }
        if (let Some(cfg) <- buildCfg) {
            let built = buildNodePool(cfg)
            var discard = false
            synchronized(mutex) {
                if (closed.load()) {
                    discard = true
                } else {
                    if (downNodes.contains(peer)) {
                        discard = true
                    } else {
                        pools[peer] = built
                        if (shouldKick) {
                            ring.addNode(peer)
                        }
                    }
                }
            }
            if (discard) {
                built.close()
            }
        }
    }

    public func isUnavailable(peer: String): Bool {
        synchronized(mutex) {
            return downNodes.contains(peer)
        }
    }

    /** 键所属节点（不借连接，供路由与测试使用）。环上残留的无池条目跳过并惰性清理。 */
    func peerOf(key: String): String {
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("multi pool is closed")
            }
            let (found, stale) = ring.routeSkippingStale(key, { p: String => pools.contains(p) })
            for (s in stale) {
                ring.removeNode(s)
            }
            match (found) {
                case Some(p) => return p
                case None => throw RedisErrorException("hash ring is empty")
            }
        }
    }

    /** 借一个普通客户端，返回 (节点, 客户端)。 */
    func borrow(key: String): (String, SingleClient) {
        if (closed.load()) {
            throw ConnectionException("multi pool is closed")
        }
        let peer = peerOf(key)
        let pool = poolOf(peer)
        return (peer, pool.borrowRaw())
    }

    /** 借一个阻塞客户端（`BLPOP` 等）。 */
    func borrowBlocking(key: String): (String, SingleClient) {
        if (closed.load()) {
            throw ConnectionException("multi pool is closed")
        }
        let peer = peerOf(key)
        let pool = poolOf(peer)
        return pool.borrowBlocking()
    }

    func release(peer: String, client: SingleClient): Unit {
        match (maybePool(peer)) {
            case Some(p) =>
                try {
                    p.releaseClient(client)
                } catch (e: Exception) {
                    client.close()
                }
            case None => client.close()
        }
    }

    func releaseBlocking(peer: String, client: SingleClient): Unit {
        match (maybePool(peer)) {
            case Some(p) =>
                try {
                    p.releaseBlocking(peer, client)
                } catch (e: Exception) {
                    client.close()
                }
            case None => client.close()
        }
    }

    /** 已定位节点后的阻塞借出（多键阻塞命令经 requireSameNode 得到 peer）。 */
    func borrowBlockingOf(peer: String): (String, SingleClient) {
        if (closed.load()) {
            throw ConnectionException("multi pool is closed")
        }
        return poolOf(peer).borrowBlocking()
    }

    func releaseBlockingAfterFailure(peer: String, client: SingleClient): Unit {
        match (maybePool(peer)) {
            case Some(p) =>
                try {
                    p.releaseBlockingAfterFailure(peer, client)
                } catch (e: Exception) {
                    client.close()
                }
            case None => client.close()
        }
    }

    /**
     * 可拆分的多键命令：按节点分片、逐节点下发、按 `mode` 合并。
     *
     * 借出的客户端在成功/失败路径都会归还（`finally` 语义用显式中转实现），
     * 避免异常路径把连接死死占住。
     */
    func executeMultiKey(command: String, keys: Array<String>, mode: MergeMode): Reply {
        if (closed.load()) {
            throw ConnectionException("multi pool is closed")
        }
        var parts: ?KeyPartition = None
        let snap = HashMap<String, ClientPool>()
        synchronized(mutex) {
            ring.pruneMissing({ p: String => pools.contains(p) })
            parts = Some(partitionByNode(ring, keys))
            for ((k, v) in pools) {
                snap[k] = v
            }
        }
        let results = ArrayList<Reply>()
        let held = ArrayList<(ClientPool, SingleClient)>()
        var failure: ?Exception = None
        try {
            for ((node, idx) in parts.getOrThrow().groups) {
                let pool = match (snap.get(node)) {
                    case Some(p) => p
                    case None => throw RedisErrorException("node removed during multi-key execution: " + node)
                }
                let client = pool.borrowRaw()
                held.add((pool, client))
                let subKeys = ArrayList<String>()
                for (i in idx) {
                    subKeys.add(keys[i])
                }
                results.add(client.rawExecuteReply(command, subKeys.unsafeData()))
            }
        } catch (e: Exception) {
            failure = e
        }
        for ((pool, client) in held) {
            try {
                if (failure.isSome()) {
                    pool.releaseClientAfterFailure(client)
                } else {
                    pool.releaseClient(client)
                }
            } catch (e: Exception) {
                client.close()
            }
        }
        match (failure) {
            case Some(e) => throw e
            case None => return mergeReplies(mode, parts.getOrThrow(), results)
        }
    }

    /** 扫描模式键遍历（逐节点 SCAN 游标链，默认去重）。 */
    public func keyIteratorByScan(matchPattern!: ?String = None, count!: Int64 = 10,
                                  dedup!: Bool = true): KeyIterator {
        let nodes = sortedNodes()
        let p = snapshotPools()
        let pat = matchPattern
        return KeyIterator.byScan(nodes.toArray(), { n: String, cur: String, c: Int64 =>
            let (next, ks) = p[n].scan(Int64.parse(cur), matchCmdPattern: pat, count: c)
            return (next.toString(), ks)
        }, count: count, dedup: dedup)
    }

    /** 一次性模式键遍历（逐节点 KEYS；仅适合小库/离线任务）。 */
    public func keyIteratorByKeys(pattern: String, dedup!: Bool = true): KeyIterator {
        let nodes = sortedNodes()
        let p = snapshotPools()
        return KeyIterator.byKeys(nodes.toArray(), { n: String => p[n].keys(pattern) }, dedup: dedup)
    }

    /**
     * 无键命令广播（`FLUSHALL`/`SCRIPT LOAD`/`CONFIG SET` 等）：依次发给**每个节点**。
     *
     * 顺序固定为节点字典序，便于复现与对比日志；单节点失败不影响其他节点。
     * `allowPartial = false`（默认）时，只要有节点失败就抛 `RedisErrorException`，
     * 但**抛出前已保证所有节点都被尝试过**——不会因为首个失败就停下，避免"半个集群生效"。
     */
    public func broadcast(command: String, args: Array<String>, allowPartial!: Bool = false): BroadcastResult {
        if (closed.load()) {
            throw ConnectionException("multi pool is closed")
        }
        let order = sortedNodes()
        let snap = snapshotPools()
        if (broadcastConcurrent && order.size > 1) {
            return broadcastConcurrentImpl(command, args, order, snap, allowPartial)
        }
        let succeeded = ArrayList<String>()
        let failed = ArrayList<(String, String)>()
        for (node in order) {
            var borrowed: ?SingleClient = None
            var pool: ?ClientPool = None
            try {
                let p = match (snap.get(node)) {
                    case Some(x) => x
                    case None => throw RedisErrorException("node removed during broadcast: " + node)
                }
                pool = Some(p)
                let client = p.borrowRaw()
                borrowed = Some(client)
                client.rawExecuteReply(command, args)
                succeeded.add(node)
                try {
                    p.releaseClient(client)
                    borrowed = None
                } catch (e: Exception) {
                    client.close()
                    borrowed = None
                }
            } catch (e: Exception) {
                failed.add((node, e.message))
                match (borrowed) {
                    case Some(client) =>
                        match (pool) {
                            case Some(p) =>
                                try {
                                    p.releaseClientAfterFailure(client)
                                } catch (e2: Exception) {
                                    client.close()
                                }
                            case None => client.close()
                        }
                    case None => ()
                }
            }
        }
        if (!allowPartial && failed.size > 0) {
            throw BroadcastException("broadcast ${command} failed on ${failed.size} node(s): " + failureText(failed))
        }
        return BroadcastResult(succeeded, failed)
    }

    /**
     * 并发广播：每节点一个线程，主线程按 1 ms 轮询完成计数。
     *
     * 不用 `Future`：仓颉 SDK 是否提供可等待的 `spawn` 句柄未确认；
     * 这里只用 `AtomicInt64` + `sleep`，代价是最多 1 ms 的收尾延迟。
     */
    private func broadcastConcurrentImpl(command: String, args: Array<String>,
                                         order: ArrayList<String>, snap: HashMap<String, ClientPool>,
                                         allowPartial: Bool): BroadcastResult {
        let lock = Mutex()
        let done = SyncCounter(order.size)
        let succeeded = ArrayList<String>()
        let failed = ArrayList<(String, String)>()
        for (node in order) {
            let target = node
            spawn {
                var ok = false
                var borrowed: ?SingleClient = None
                var pool: ?ClientPool = None
                try {
                    let p = match (snap.get(target)) {
                        case Some(x) => x
                        case None => throw RedisErrorException("node removed during broadcast: " + target)
                    }
                    pool = Some(p)
                    let c = p.borrowRaw()
                    borrowed = Some(c)
                    c.rawExecuteReply(command, args)
                    ok = true
                    try {
                        p.releaseClient(c)
                        borrowed = None
                    } catch (e: Exception) {
                        c.close()
                        borrowed = None
                    }
                    synchronized(lock) {
                        succeeded.add(target)
                    }
                } catch (e: Exception) {
                    ok = false
                    synchronized(lock) {
                        failed.add((target, e.message))
                    }
                } finally {
                    match (borrowed) {
                        case Some(c) =>
                            match (pool) {
                                case Some(p) =>
                                    try {
                                        p.releaseClientAfterFailure(c)
                                    } catch (e2: Exception) {
                                        c.close()
                                    }
                                case None => c.close()
                            }
                        case None => ()
                    }
                    done.dec()
                }
            }
        }
        done.waitUntilZero()
        let failedCopy = ArrayList<(String, String)>()
        synchronized(lock) {
            for (f in failed) {
                failedCopy.add(f)
            }
        }
        if (!allowPartial && failedCopy.size > 0) {
            throw BroadcastException("broadcast ${command} failed on ${failedCopy.size} node(s): " + failureText(failedCopy))
        }
        return BroadcastResult(succeeded, failedCopy)
    }

    private func failureText(failed: ArrayList<(String, String)>): String {
        let parts = ArrayList<String>()
        for ((node, msg) in failed) {
            parts.add(node + "=" + msg)
        }
        return String.join(parts.toArray(), delimiter: ", ")
    }

    /** 节点名的字典序快照：广播顺序必须确定，不能依赖 HashMap 迭代顺序。 */
    func sortedNodes(): ArrayList<String> {
        let out = ArrayList<String>()
        synchronized(mutex) {
            for ((k, _) in pools) {
                out.add(k)
            }
        }
        var i = 1
        while (i < out.size) {
            let v = out[i]
            var j = i - 1
            while (j >= 0 && out[j] > v) {
                out[j + 1] = out[j]
                j -= 1
            }
            out[j + 1] = v
            i += 1
        }
        return out
    }

    /** 不可拆分的多键命令（`RENAME`/`SMOVE`/`BLPOP`）在发送前校验同节点。 */
    func requireSameNode(keys: Array<String>): String {
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("multi pool is closed")
            }
            ring.pruneMissing({ p: String => pools.contains(p) })
            return sameNodeOrThrow(ring, keys)
        }
    }

    func nodes(): ArrayList<String> {
        let out = ArrayList<String>()
        for (k in pools.keys()) {
            out.add(k)
        }
        return out
    }

    /**
     * 按 pattern 逐主批量删除：当前每个主节点按字典序调用其 delKeys 并汇总删除数；
     * 单主失败不影响其余主，全部尝试后以 BroadcastException 汇总失败。
     */
    public func delKeys(scanSize: Int64, pattern: String): Int64 {
        if (scanSize <= 0) {
            throw RedisErrorException("scanSize must be positive")
        }
        if (closed.load()) {
            throw ConnectionException("multi pool is closed")
        }
        let order = sortedNodes()
        let snap = snapshotPools()
        var deleted: Int64 = 0
        let failed = ArrayList<(String, String)>()
        for (node in order) {
            try {
                let p = match (snap.get(node)) {
                    case Some(x) => x
                    case None => throw RedisErrorException("node removed during delKeys: " + node)
                }
                deleted += p.delKeys(scanSize, pattern)
            } catch (e: Exception) {
                failed.add((node, e.message))
            }
        }
        if (failed.size > 0) {
            let parts = ArrayList<String>()
            for ((node, msg) in failed) {
                parts.add(node + "=" + msg)
            }
            throw BroadcastException("delKeys failed on ${failed.size} node(s): " +
                String.join(parts.toArray(), delimiter: "; "))
        }
        return deleted
    }

    public func isClosed(): Bool {
        return closed.load()
    }

    public func close(): Unit {
        var first = false
        synchronized(mutex) {
            if (!closed.load()) {
                closed.store(true)
                first = true
            }
        }
        if (!first) {
            return
        }
        let snapshot = ArrayList<ClientPool>()
        synchronized(mutex) {
            for ((_, p) in pools) {
                snapshot.add(p)
            }
            pools.clear()
            downNodes.clear()
            nodeConfigs.clear()
        }
        for (p in snapshot) {
            p.close()
        }
        log.debug{"multi pool closed (${snapshot.size} node pool(s))"}
    }
}
