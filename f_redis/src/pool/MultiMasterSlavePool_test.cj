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

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{CrossSlotException, UnavailableNodeException}
import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** MultiMasterSlavePool：哈希选分片 → 分片 MasterSlavePool 的 active 上执行。 */
@Test
public class MultiMasterSlavePool_test {
    private func handlerFor(tag: String): (String, ArrayList<String>) -> String {
        return { command: String, args: ArrayList<String> =>
            if (command == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (command == "PING") {
                "+PONG\r\n"
            } else if (command == "GET") {
                "$1\r\n" + tag + "\r\n"
            } else {
                "+OK\r\n"
            }
        }
    }

    private func firstKeyFor(pool: MultiMasterSlavePool, peer: String, prefix: String): String {
        for (i in 0..1000) {
            let k = prefix + i.toString()
            if (pool.peerOf(k) == peer) {
                return k
            }
        }
        return ""
    }

    @TestCase
    public func keyedCommandLandsOnOwningShardActive(): Unit {
        let mA = TestFakeRedis(handlerFor("A"))
        let sA = TestFakeRedis(handlerFor("a"))   // 从节点：未切换时不应被访问
        let mB = TestFakeRedis(handlerFor("B"))
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), [EndpointConfig("127.0.0.1", sA.port)]),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        // 扫描出分别落在 A、B 两个分片上的键（不假设 k0 归属）
        let peerA = "127.0.0.1:" + mA.port.toString()
        let peerB = "127.0.0.1:" + mB.port.toString()
        let keyA = firstKeyFor(pool, peerA, "k")
        let keyB = firstKeyFor(pool, peerB, "k")
        @Assert(true, keyA.size > 0 && keyB.size > 0)
        // 读分流：A 分片的只读带键命令走从节点 sA（懒建从池）；B 分片无从 → 走主
        @Assert(Some("a"), pool.get(keyA))
        @Assert(Some("B"), pool.get(keyB))
        @Assert(true, sA.accepted.load() >= 1)
        // 写命令走主，并在该分片记录读己之写：同线程再读同键回主
        @Assert(true, pool.set(keyA, "v"))
        @Assert(Some("A"), pool.get(keyA))
        // 把 A 分片切到从节点 sA 后，新线程读同键命中 sA
        pool.switchActiveOf(peerA, "127.0.0.1", sA.port)
        let holder = AtomicReference<Box<String>>(Box<String>(""))
        spawn { holder.store(Box<String>(pool.get(keyA) ?? "")) }
        for (_ in 0..100) {
            if (holder.load().value.size > 0) {
                break
            }
            sleep(10 * Duration.millisecond)
        }
        @Assert("a", holder.load().value)
        @Assert(Some("B"), pool.get(keyB))
        pool.close()
        mA.close()
        sA.close()
        mB.close()
    }

    @TestCase
    public func keylessCommandThrows(): Unit {
        let mA = TestFakeRedis(handlerFor("A"))
        let mB = TestFakeRedis(handlerFor("B"))
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), []),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 0, minSize: 0, maxSize: 1,
                                        commandTimeout: Some(1 * Duration.second))
        var thrown = false
        try {
            pool.ping()
        } catch (e: Exception) {
            thrown = true
        }
        @Assert(true, thrown)
        pool.close()
        mA.close()
        mB.close()
    }

    @TestCase
    public func keyIteratorsWalkAllShards(): Unit {
        let mA = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "KEYS") { "*1\r\n$1\r\nA\r\n" }
            else if (c == "SCAN") { "*2\r\n$1\r\n0\r\n*1\r\n$1\r\nA\r\n" }
            else { "+OK\r\n" }
        })
        let mB = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "KEYS") { "*1\r\n$1\r\nB\r\n" }
            else if (c == "SCAN") { "*2\r\n$1\r\n0\r\n*1\r\n$1\r\nB\r\n" }
            else { "+OK\r\n" }
        })
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), []),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        let byKeys = pool.keyIteratorByKeys("*")
        let ks = ArrayList<String>()
        while (true) {
            match (byKeys.next()) {
                case Some(k) => ks.add(k)
                case None => break
            }
        }
        @Assert(2, ks.size)
        @Assert(true, ks.contains("A") && ks.contains("B"))
        let byScan = pool.keyIteratorByScan()
        let ss = ArrayList<String>()
        while (true) {
            match (byScan.next()) {
                case Some(k) => ss.add(k)
                case None => break
            }
        }
        @Assert(2, ss.size)
        @Assert(true, ss.contains("A") && ss.contains("B"))
        pool.close()
        mA.close()
        mB.close()
    }

    /** WARNING#2：多主多从经 MasterSlavePool 读分流；主被标不可用时读降级从、写失败。 */
    @TestCase
    public func primaryUnavailableDegradesReadsAndFailsWrites(): Unit {
        let mA = TestFakeRedis(handlerFor("A"))
        let sA = TestFakeRedis(handlerFor("a"))
        let mB = TestFakeRedis(handlerFor("B"))
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), [EndpointConfig("127.0.0.1", sA.port)]),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        let peerA = "127.0.0.1:" + mA.port.toString()
        let keyA = firstKeyFor(pool, peerA, "mm:")
        @Assert(true, keyA.size > 0)
        @Assert(Some("a"), pool.get(keyA))
        // 分片内主不可用（MasterSlavePool 层开关）：读降级到从、写失败
        @Assert(true, pool.set(keyA, "v"))
        pool.masters[peerA].markUnavailable(peerA)
        @Assert(true, pool.masters[peerA].isUnavailable(peerA))
        let holder = AtomicReference<Box<String>>(Box<String>(""))
        spawn { holder.store(Box<String>(pool.get(keyA) ?? "")) }
        for (_ in 0..100) {
            if (holder.load().value.size > 0) {
                break
            }
            sleep(10 * Duration.millisecond)
        }
        @Assert("a", holder.load().value)
        var writeFailed = false
        try {
            let _w = pool.set(keyA, "v2")
        } catch (e: UnavailableNodeException) {
            writeFailed = true
        }
        @Assert(true, writeFailed)
        pool.masters[peerA].markUnavailable(peerA, unavailable: false)
        @Assert(Some("A"), pool.get(keyA))
        pool.close()
        mA.close()
        sA.close()
        mB.close()
    }

    /** V2：CMS.MERGE 只标记目标键，不标记只读源键。 */
    @TestCase
    public func cmsMergeMarksOnlyDestinationKey(): Unit {
        let mA = TestFakeRedis(handlerFor("A"))
        let mB = TestFakeRedis(handlerFor("B"))
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), []),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 0, minSize: 0, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        let peerA = "127.0.0.1:" + mA.port.toString()
        let key1 = firstKeyFor(pool, peerA, "cm1:")
        var key2 = ""
        for (i in 0..1000) {
            let k = "cm2:" + i.toString()
            if (pool.peerOf(k) == peerA && k != key1) {
                key2 = k
                break
            }
        }
        @Assert(true, key1.size > 0 && key2.size > 0)
        try {
            @Assert(true, pool.cmsMerge(key1, [key2]))
            @Assert(true, pool.masters[peerA].hasPendingWrite(key1))
            @Assert(false, pool.masters[peerA].hasPendingWrite(key2))
        } finally {
            pool.close()
            mA.close()
            mB.close()
        }
    }

    /** V3：SORT BY/GET 外部键跨分片时在发送前拒绝。 */
    @TestCase
    public func sortExternalKeysAreValidatedAcrossShards(): Unit {
        let mA = TestFakeRedis(handlerFor("A"))
        let mB = TestFakeRedis(handlerFor("B"))
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), []),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 0, minSize: 0, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        let peerA = "127.0.0.1:" + mA.port.toString()
        let peerB = "127.0.0.1:" + mB.port.toString()
        let keyA = firstKeyFor(pool, peerA, "sxa:")
        let keyB = firstKeyFor(pool, peerB, "sxb:")
        @Assert(true, keyA.size > 0 && keyB.size > 0)
        try {
            var rejected = false
            try {
                let _ = pool.sort(keyA, byPattern: Some(keyB + "->f"))
            } catch (e: CrossSlotException) {
                rejected = true
            }
            @Assert(true, rejected)
            rejected = false
            try {
                let _ = pool.sortStore(keyA, keyA, getPatterns: [keyB + "->f"])
            } catch (e: CrossSlotException) {
                rejected = true
            }
            @Assert(true, rejected)
        } finally {
            pool.close()
            mA.close()
            mB.close()
        }
    }
}
