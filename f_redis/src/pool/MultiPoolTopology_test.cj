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
import fountain::f_redis.exception.CrossSlotException
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** T4.4：多池节点/分片增删后哈希环路由即时生效，无键命令广播失败清单。 */
@Test
public class MultiPoolTopology_test {
    private func serve(tag: String): TestFakeRedis {
        return TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$" + tag.size.toString() + "\r\n" + tag + "\r\n" }
            else { "+OK\r\n" }
        })
    }

    @TestCase
    public func addNodeRoutesNewKeysAndRemoveNodeDrops(): Unit {
        let a = serve("A")
        let b = serve("B")
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", a.port))
        let mp = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 2,
                           commandTimeout: Some(2 * Duration.second))
        try {
            let peerA = "127.0.0.1:" + a.port.toString()
            let peerB = "127.0.0.1:" + b.port.toString()
            mp.addNode(EndpointConfig("127.0.0.1", b.port))
            var kb = ""
            for (i in 0..500) {
                let k = "topo:" + i.toString()
                if (mp.peerOf(k) == peerB) {
                    kb = k
                    break
                }
            }
            @Assert(true, kb.size > 0)
            @Assert(Some("B"), mp.get(kb))
            // 摘除 A：所有键不再落到 A
            mp.removeNode(peerA)
            for (i in 0..300) {
                @Assert(peerB, mp.peerOf("topo:" + i.toString()))
            }
            @Assert(Some("B"), mp.get(kb))
        } finally {
            mp.close()
            a.close()
            b.close()
        }
    }

    @TestCase
    public func multiKeyCommandsValidateAllKeysOnMultiPool(): Unit {
        let a = serve("A")
        let b = serve("B")
        let cfgA = EndpointConfig("127.0.0.1", a.port)
        let cfgB = EndpointConfig("127.0.0.1", b.port)
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(cfgA)
        cfgs.add(cfgB)
        let mp = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 2,
                           commandTimeout: Some(2 * Duration.second))
        try {
            let peerA = "127.0.0.1:" + a.port.toString()
            let peerB = "127.0.0.1:" + b.port.toString()
            var ka = ""
            var kb = ""
            for (i in 0..500) {
                let k = "mk:" + i.toString()
                let p = mp.peerOf(k)
                if (p == peerA && ka.size == 0) { ka = k }
                if (p == peerB && kb.size == 0) { kb = k }
            }
            @Assert(true, ka.size > 0 && kb.size > 0)
            var renameRejected = false
            try {
                mp.rename(ka, kb)
            } catch (e: CrossSlotException) {
                renameRejected = true
            }
            @Assert(true, renameRejected)
            var bitopRejected = false
            try {
                mp.bitop(ka, [kb])
            } catch (e: CrossSlotException) {
                bitopRejected = true
            }
            @Assert(true, bitopRejected)
        } finally {
            mp.close()
            a.close()
            b.close()
        }
    }

    @TestCase
    public func addShardRoutesAndRemoveShardDrops(): Unit {
        let a = serve("A")
        let b = serve("B")
        let peerA = "127.0.0.1:" + a.port.toString()
        let peerB = "127.0.0.1:" + b.port.toString()
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", a.port), [])
        ]
        let mp = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                      commandTimeout: Some(2 * Duration.second))
        try {
            mp.addShard(EndpointConfig("127.0.0.1", b.port), [])
            var kb = ""
            for (i in 0..500) {
                let k = "shard:" + i.toString()
                if (mp.peerOf(k) == peerB) {
                    kb = k
                    break
                }
            }
            @Assert(true, kb.size > 0)
            @Assert(Some("B"), mp.get(kb))
            mp.removeShard(peerB)
            for (i in 0..300) {
                @Assert(peerA, mp.peerOf("shard:" + i.toString()))
            }
            @Assert(Some("A"), mp.get(kb))
        } finally {
            mp.close()
            a.close()
            b.close()
        }
    }

    @TestCase
    public func staleRingEntriesAreSkippedAndPruned(): Unit {
        let a = serve("A")
        let b = serve("B")
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", a.port))
        cfgs.add(EndpointConfig("127.0.0.1", b.port))
        let mp = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 2,
                           commandTimeout: Some(2 * Duration.second))
        var poolA: ?ClientPool = None
        try {
            let peerA = "127.0.0.1:" + a.port.toString()
            let peerB = "127.0.0.1:" + b.port.toString()
            var keyA = ""
            for (i in 0..500) {
                let k = "stale:" + i.toString()
                if (mp.peerOf(k) == peerA) {
                    keyA = k
                    break
                }
            }
            @Assert(true, keyA.size > 0)
            // 人为制造环上残留：池表移除 A（环里仍保留 A 的虚拟节点）
            poolA = Some(mp.pools[peerA])
            mp.pools.remove(peerA)
            @Assert(peerB, mp.peerOf(keyA))
            @Assert(Some("B"), mp.get(keyA))
        } finally {
            match (poolA) {
                case Some(p) => p.close()
                case None => ()
            }
            mp.close()
            a.close()
            b.close()
        }
    }

    @TestCase
    public func staleShardEntriesAreSkippedAndPruned(): Unit {
        let a = serve("A")
        let b = serve("B")
        let peerA = "127.0.0.1:" + a.port.toString()
        let peerB = "127.0.0.1:" + b.port.toString()
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", a.port), []),
            (EndpointConfig("127.0.0.1", b.port), [])
        ]
        let mp = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                      commandTimeout: Some(2 * Duration.second))
        var shardA: ?MasterSlavePool = None
        try {
            var keyA = ""
            for (i in 0..500) {
                let k = "staleshard:" + i.toString()
                if (mp.peerOf(k) == peerA) {
                    keyA = k
                    break
                }
            }
            @Assert(true, keyA.size > 0)
            shardA = Some(mp.masters[peerA])
            mp.masters.remove(peerA)
            @Assert(peerB, mp.peerOf(keyA))
            @Assert(Some("B"), mp.get(keyA))
        } finally {
            match (shardA) {
                case Some(s) => s.close()
                case None => ()
            }
            mp.close()
            a.close()
            b.close()
        }
    }
}
