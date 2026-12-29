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
import std.convert.*
import std.sync.*
import std.time.*
import fountain::f_log.*
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig}
import fountain::f_redis.client.SingleClient
import fountain::f_redis.exception.{BroadcastException, ConnectionException, PoolExhaustedException, RedisErrorException}
import fountain::f_redis.ring.{HashRing, sameNodeOrThrow}

/**
 * 多主多从池：按**一致性哈希选分片**，每个分片是一个 `MasterSlavePool`（一主多从或一主无从）。
 *
 * 与 `MultiPool` 的区别：这里选中的不是一条连接池，而是一个**主从组**；
 * 分片内的读写落点（active）由该组自己的 `MasterSlavePool` 决定（切换/判活都在组内）。
 *
 * 有键命令按哈希定位分片；无键命令在多节点上不可用（抛异常）。
 */
public class MultiMasterSlavePool <: UnavailableSwitch {
    private static let log = LoggerFactory.getLogger('fountain::f_redis.pool')
    private let ring = HashRing()
    /** 分片表：key = 主节点 `host:port`；包内可见（`extend` 委派需要）。 */
    let masters = HashMap<String, MasterSlavePool>()
    private let initSize: Int64
    private let minSize: Int64
    private let maxSize: Int64
    private let borrowTimeout: Duration
    private let commandTimeout: ?Duration
    private let checkOnCreation: Bool
    private let checkOnBorrowing: Bool
    private let checkOnReturning: Bool
    private let blocking: ?BlockingPoolOptions
    private let mutex = Mutex()
    private let closed = AtomicBool(false)
    private let kickUnavailable: Bool
    private let shardConfigs = HashMap<String, (EndpointConfig, Array<EndpointConfig>)>()
    private let downShards = HashSet<String>()
    private let initialDown = HashSet<String>()

    public init(shards: Array<(EndpointConfig, Array<EndpointConfig>)>, initSize!: Int64 = 5, minSize!: Int64 = 5,
         maxSize!: Int64 = 64, borrowTimeout!: Duration = Duration.Max,
         commandTimeout!: ?Duration = None, checkOnCreation!: Bool = false,
         checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false,
         kickUnavailable!: Bool = false, unavailableShards!: Array<String> = [],
         blocking!: ?BlockingPoolOptions = None) {
        for (peer in unavailableShards) {
            this.initialDown.add(peer)
        }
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
        for ((master, slaves) in shards) {
            addShard(master, slaves)
        }
        log.debug{"multi master-slave pool created with ${shards.size} shard(s)"}
    }

    /** 增一个分片（主从组）；主地址已存在则忽略。 */
    func addShard(master: EndpointConfig, slaves: Array<EndpointConfig>): Unit {
        let peer = master.peer()
        shardConfigs[peer] = (master, slaves)
        if (masters.contains(peer)) {
            return
        }
        let down = initialDown.contains(peer)
        masters[peer] = MasterSlavePool(master, slaves, initSize: initSize, minSize: minSize,
                                         maxSize: maxSize, borrowTimeout: borrowTimeout,
                                         commandTimeout: commandTimeout,
                                         checkOnCreation: checkOnCreation,
                                         checkOnBorrowing: checkOnBorrowing,
                                         checkOnReturning: checkOnReturning,
                                         primaryUnavailable: down, blocking: blocking)
        if (down) {
            downShards.add(peer)
        }
        ring.addNode(peer)
    }

    /** 摘一个分片：先关池再摘环。 */
    func removeShard(peer: String): Unit {
        match (masters.get(peer)) {
            case Some(p) => p.close()
            case None => ()
        }
        masters.remove(peer)
        ring.removeNode(peer)
        shardConfigs.remove(peer)
        downShards.remove(peer)
    }

    private func buildShardPool(master: EndpointConfig, slaves: Array<EndpointConfig>): MasterSlavePool {
        return MasterSlavePool(master, slaves, initSize: initSize, minSize: minSize, maxSize: maxSize,
                               borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                               checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                               checkOnReturning: checkOnReturning, blocking: blocking)
    }

    func shardOf(peer: String): MasterSlavePool {
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("multi master-slave pool is closed")
            }
            match (masters.get(peer)) {
                case Some(p) => return p
                case None => throw RedisErrorException("no active shard for peer: " + peer)
            }
        }
    }

    func maybeShard(peer: String): ?MasterSlavePool {
        synchronized(mutex) {
            return masters.get(peer)
        }
    }

    func snapshotShards(): HashMap<String, MasterSlavePool> {
        let out = HashMap<String, MasterSlavePool>()
        synchronized(mutex) {
            for ((k, v) in masters) {
                out[k] = v
            }
        }
        return out
    }

    func markWriteKeyOn(peer: String, key: String): Unit {
        match (maybeShard(peer)) {
            case Some(p) => p.markWriteKey(key)
            case None => ()
        }
    }

    func markWriteKeysOn(peer: String, keys: Array<String>): Unit {
        match (maybeShard(peer)) {
            case Some(p) => p.markWriteKeys(keys)
            case None => ()
        }
    }

    /** 分片可用性开关（T9.4c）：语义同 MultiPool（kick 摘环/保留位置）。 */
    public func markUnavailable(peer: String, unavailable!: Bool = true): Unit {
        var toClose: ?MasterSlavePool = None
        var buildCfg: ?(EndpointConfig, Array<EndpointConfig>) = None
        var shouldKick = false
        var markedDown = false
        var markedUp = false
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("multi master-slave pool is closed")
            }
            match (shardConfigs.get(peer)) {
                case None => throw RedisErrorException("unknown shard in multi master-slave pool: " + peer)
                case Some(_) => ()
            }
            if (unavailable) {
                if (downShards.contains(peer)) {
                    return
                }
                downShards.add(peer)
                markedDown = true
                if (kickUnavailable) {
                    ring.removeNode(peer)
                    match (masters.get(peer)) {
                        case Some(p) =>
                            toClose = Some(p)
                            masters.remove(peer)
                        case None => ()
                    }
                } else {
                    match (masters.get(peer)) {
                        case Some(p) => toClose = Some(p)
                        case None => ()
                    }
                }
            } else {
                if (!downShards.contains(peer)) {
                    return
                }
                downShards.remove(peer)
                markedUp = true
                buildCfg = Some(shardConfigs[peer])
                shouldKick = kickUnavailable
            }
        }
        if (markedDown) {
            log.warn{"shard ${peer} marked unavailable in multi master-slave pool (kick=${kickUnavailable})"}
        }
        if (markedUp) {
            log.debug{"shard ${peer} restored in multi master-slave pool (kick=${kickUnavailable})"}
        }
        match (toClose) {
            case Some(p) => p.close()
            case None => ()
        }
        if (let Some(cfg) <- buildCfg) {
            let built = buildShardPool(cfg[0], cfg[1])
            var discard = false
            synchronized(mutex) {
                if (closed.load()) {
                    discard = true
                } else {
                    if (downShards.contains(peer)) {
                        discard = true
                    } else {
                        masters[peer] = built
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
            return downShards.contains(peer)
        }
    }

    /** 键所属分片（主节点 `host:port`）。环上残留的无分片条目跳过并惰性清理。 */
    func peerOf(key: String): String {
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("multi master-slave pool is closed")
            }
            let (found, stale) = ring.routeSkippingStale(key, { p: String => masters.contains(p) })
            for (s in stale) {
                ring.removeNode(s)
            }
            match (found) {
                case Some(p) => return p
                case None => throw RedisErrorException("hash ring is empty")
            }
        }
    }

    /** 分片名（主节点 host:port）字典序快照。 */
    private func sortedMasters(): ArrayList<String> {
        let order = ArrayList<String>()
        synchronized(mutex) {
            for ((k, _) in masters) {
                order.add(k)
            }
        }
        var i = 1
        while (i < order.size) {
            let v = order[i]
            var j = i - 1
            while (j >= 0 && order[j] > v) {
                order[j + 1] = order[j]
                j -= 1
            }
            order[j + 1] = v
            i += 1
        }
        return order
    }

    /** 扫描模式键遍历：逐分片推进 SCAN 游标链（每分片内 Keeps MasterSlavePool 的固定走主语义）。 */
    public func keyIteratorByScan(matchPattern!: ?String = None, count!: Int64 = 10,
                                  dedup!: Bool = true): KeyIterator {
        let nodes = sortedMasters()
        let shards = snapshotShards()
        let pat = matchPattern
        return KeyIterator.byScan(nodes.toArray(), { n: String, cur: String, c: Int64 =>
            let (next, ks) = shards[n].scan(Int64.parse(cur), matchCmdPattern: pat, count: c)
            return (next.toString(), ks)
        }, count: count, dedup: dedup)
    }

    /** 一次性模式键遍历：逐分片 KEYS 并去重（仅适合小库/离线任务）。 */
    public func keyIteratorByKeys(pattern: String, dedup!: Bool = true): KeyIterator {
        let nodes = sortedMasters()
        let shards = snapshotShards()
        return KeyIterator.byKeys(nodes.toArray(), { n: String => shards[n].keys(pattern) }, dedup: dedup)
    }

    /** 无键命令广播到每个分片的 active 主节点（节点字典序；失败清单/allowPartial 语义同 MultiPool）。 */
    public func broadcast(command: String, args: Array<String>, allowPartial!: Bool = false): BroadcastResult {
        if (closed.load()) {
            throw ConnectionException("multi master-slave pool is closed")
        }
        let order = sortedMasters()
        let snap = snapshotShards()
        let succeeded = ArrayList<String>()
        let failed = ArrayList<(String, String)>()
        for (peer in order) {
            var pool: ?MasterSlavePool = None
            var held: ?(String, SingleClient) = None
            try {
                let p = match (snap.get(peer)) {
                    case Some(x) => x
                    case None => throw RedisErrorException("shard removed during broadcast: " + peer)
                }
                pool = Some(p)
                let (node, client) = p.borrow()
                held = Some((node, client))
                client.rawExecuteReply(command, args)
                succeeded.add(peer)
                match (held) {
                    case Some((n, c)) =>
                        held = None
                        try {
                            p.release(n, c)
                        } catch (e: Exception) {
                            c.close()
                        }
                    case None => ()
                }
            } catch (e: Exception) {
                failed.add((peer, e.message))
                match (held) {
                    case Some((node, client)) =>
                        match (pool) {
                            case Some(p) =>
                                try {
                                    p.releaseAfterFailure(node, client)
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
            let parts = ArrayList<String>()
            for ((node, msg) in failed) {
                parts.add(node + "=" + msg)
            }
            throw BroadcastException("broadcast ${command} failed on ${failed.size} shard(s): " +
                String.join(parts.toArray(), delimiter: "; "))
        }
        return BroadcastResult(succeeded, failed)
    }

    /** 包内：切换某个分片的 active（供测试与上层切换策略调用）。 */
    func switchActiveOf(peer: String, host: String, port: UInt16): Unit {
        let p = shardOf(peer)
        p.switchActive(host, port)
    }

    /** 多键命令要求同分片，返回该分片；否则抛错。 */
    func requireSameNode(keys: Array<String>): String {
        synchronized(mutex) {
            if (closed.load()) {
                throw ConnectionException("multi master-slave pool is closed")
            }
            ring.pruneMissing({ p: String => masters.contains(p) })
            return sameNodeOrThrow(ring, keys)
        }
    }

    /**
     * 按 pattern 逐主（分片）批量删除：所有分片按主节点字典序调用 MasterSlavePool.delKeys 并汇总；
     * 单分片失败不影响其余分片，全部尝试后以 BroadcastException 汇总失败。
     */
    public func delKeys(scanSize: Int64, pattern: String): Int64 {
        if (scanSize <= 0) {
            throw RedisErrorException("scanSize must be positive")
        }
        if (closed.load()) {
            throw ConnectionException("multi master-slave pool is closed")
        }
        let order = sortedMasters()
        let snap = snapshotShards()
        var deleted: Int64 = 0
        let failed = ArrayList<(String, String)>()
        for (peer in order) {
            try {
                let p = match (snap.get(peer)) {
                    case Some(x) => x
                    case None => throw RedisErrorException("shard removed during delKeys: " + peer)
                }
                deleted += p.delKeys(scanSize, pattern)
            } catch (e: Exception) {
                failed.add((peer, e.message))
            }
        }
        if (failed.size > 0) {
            let parts = ArrayList<String>()
            for ((peer, msg) in failed) {
                parts.add(peer + "=" + msg)
            }
            throw BroadcastException("delKeys failed on ${failed.size} shard(s): " +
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
        let snapshot = ArrayList<MasterSlavePool>()
        synchronized(mutex) {
            for ((_, p) in masters) {
                snapshot.add(p)
            }
            masters.clear()
            shardConfigs.clear()
            downShards.clear()
            initialDown.clear()
        }
        for (p in snapshot) {
            p.close()
        }
        log.debug{"multi master-slave pool closed (${snapshot.size} shard(s))"}
    }
}
