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
import std.time.*
import fountain::f_base.UnsafeData
import fountain::f_redis.client.SingleClient
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.PoolExhaustedException
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.ring.{HashRing, MergeMode, KeyPartition, partitionByNode, mergeReplies, sameNodeOrThrow}
import fountain::f_redis.resp.Reply

/**
 * 多节点按键分池：每个节点两个池（普通 + 阻塞），键经一致性哈希环选节点。
 *
 * 与 `ClientPool` 的分工：`ClientPool` 管一条节点连接的生命周期，`MultiPool` 管"哪个键去哪个节点"，
 * 以及多键命令的分片（可拆分命令聚合、不可拆分命令拒绝，见 13.8）。
 */
internal class MultiPool {
    private let ring = HashRing()
    private let pools = HashMap<String, ClientPool>()
    private let blockingPools = HashMap<String, ClientPool>()
    private let initSize: Int64
    private let minSize: Int64
    private let maxSize: Int64
    private let borrowTimeout: Duration
    private let commandTimeout: ?Duration
    private let checkOnCreation: Bool
    private let checkOnBorrowing: Bool
    private let checkOnReturning: Bool
    private var closed = false

    init(configs: ArrayList<EndpointConfig>, initSize!: Int64 = 5, minSize!: Int64 = 5,
         maxSize!: Int64 = 64, borrowTimeout!: Duration = Duration.Max,
         commandTimeout!: ?Duration = None, checkOnCreation!: Bool = false,
         checkOnBorrowing!: Bool = true, checkOnReturning!: Bool = false) {
        this.initSize = initSize
        this.minSize = minSize
        this.maxSize = maxSize
        this.borrowTimeout = borrowTimeout
        this.commandTimeout = commandTimeout
        this.checkOnCreation = checkOnCreation
        this.checkOnBorrowing = checkOnBorrowing
        this.checkOnReturning = checkOnReturning
        for (cfg in configs) {
            addNode(cfg)
        }
    }

    func addNode(config: EndpointConfig): Unit {
        let peer = config.peer()
        if (pools.contains(peer)) {
            return
        }
        ring.addNode(peer)
        pools[peer] = ClientPool.regular(config, initSize: initSize, minSize: minSize, maxSize: maxSize,
                                        borrowTimeout: borrowTimeout, commandTimeout: commandTimeout,
                                        checkOnCreation: checkOnCreation, checkOnBorrowing: checkOnBorrowing,
                                        checkOnReturning: checkOnReturning)
        blockingPools[peer] = ClientPool.blocking(config, maxSize: 4, commandTimeout: commandTimeout)
    }

    func removeNode(peer: String): Unit {
        match (pools.get(peer)) {
            case Some(p) => p.close()
            case None => ()
        }
        match (blockingPools.get(peer)) {
            case Some(p) => p.close()
            case None => ()
        }
        pools.remove(peer)
        blockingPools.remove(peer)
        ring.removeNode(peer)
    }

    /** 键所属节点（不借连接，供路由与测试使用）。 */
    func peerOf(key: String): String {
        match (ring.route(key)) {
            case Some(p) => p
            case None => throw RedisErrorException("hash ring is empty")
        }
    }

    /** 借一个普通客户端，返回 (节点, 客户端)。 */
    func borrow(key: String): (String, SingleClient) {
        if (closed) {
            throw PoolExhaustedException("multi pool is closed")
        }
        let peer = peerOf(key)
        return (peer, pools[peer].borrow())
    }

    /** 借一个阻塞客户端（`BLPOP` 等）。 */
    func borrowBlocking(key: String): (String, SingleClient) {
        if (closed) {
            throw PoolExhaustedException("multi pool is closed")
        }
        let peer = peerOf(key)
        return (peer, blockingPools[peer].borrow())
    }

    func release(peer: String, client: SingleClient): Unit {
        pools[peer].release(client)
    }

    func releaseBlocking(peer: String, client: SingleClient): Unit {
        blockingPools[peer].release(client)
    }

    /**
     * 可拆分的多键命令：按节点分片、逐节点下发、按 `mode` 合并。
     *
     * 借出的客户端在成功/失败路径都会归还（`finally` 语义用显式中转实现），
     * 避免异常路径把连接死死占住。
     */
    func executeMultiKey(command: String, keys: Array<String>, mode: MergeMode): Reply {
        if (closed) {
            throw PoolExhaustedException("multi pool is closed")
        }
        let parts = partitionByNode(ring, keys)
        let results = ArrayList<Reply>()
        let held = ArrayList<(String, SingleClient)>()
        var failure: ?Exception = None
        try {
            for ((node, idx) in parts.groups) {
                let client = pools[node].borrow()
                held.add((node, client))
                let subKeys = ArrayList<String>()
                for (i in idx) {
                    subKeys.add(keys[i])
                }
                results.add(client.rawExecute(command, subKeys.unsafeData()))
            }
        } catch (e: Exception) {
            failure = e
        }
        for ((node, client) in held) {
            pools[node].release(client)
        }
        match (failure) {
            case Some(e) => throw e
            case None => return mergeReplies(mode, parts, results)
        }
    }

    /** 不可拆分的多键命令（`RENAME`/`SMOVE`/`BLPOP`）在发送前校验同节点。 */
    func requireSameNode(keys: Array<String>): String {
        return sameNodeOrThrow(ring, keys)
    }

    func nodes(): ArrayList<String> {
        let out = ArrayList<String>()
        for (k in pools.keys()) {
            out.add(k)
        }
        return out
    }

    func isClosed(): Bool {
        return closed
    }

    func close(): Unit {
        if (closed) {
            return
        }
        closed = true
        for (k in pools.keys()) {
            pools[k].close()
        }
        for (k in blockingPools.keys()) {
            blockingPools[k].close()
        }
        pools.clear()
        blockingPools.clear()
    }
}
