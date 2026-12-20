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
package fountain::f_redis.facade

import fountain::f_redis.command.Command
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{RedisErrorException, UnavailableNodeException}
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** 门面哨兵/集群入口与静态哨兵手动可用性开关（verify WARNING #4/#8）。 */
@Test
public class FacadeTopology_test {
    private func dataNode(tag: String): TestFakeRedis {
        return TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$1\r\n" + tag + "\r\n" }
            else { "+OK\r\n" }
        })
    }

    @TestCase
    public func sentinelEntryDiscoversMasterAndRoutes(): Unit {
        let master = dataNode("M")
        let sentinel = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                let p = master.port.toString()
                "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                "*0\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let client: Command = Redis.sentinel(EndpointConfig("127.0.0.1", sentinel.port), "mymaster",
                                             commandTimeout: Some(2 * Duration.second),
                                             initSize: 1, minSize: 1, maxSize: 2)
        try {
            @Assert(Some("M"), client.get("k"))
            @Assert(true, sentinel.accepted.load() >= 1)
            @Assert(true, master.accepted.load() >= 1)
        } finally {
            client.close()
            sentinel.close()
            master.close()
        }
    }

    @TestCase
    public func clusterEntryUsesSlotTable(): Unit {
        let portBox = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let node = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "CLUSTER") {
                let p = portBox.load().value.toString()
                "*1\r\n*3\r\n:0\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" +
                    p.size.toString() + "\r\n" + p + "\r\n$5\r\nid-a1\r\n"
            } else if (c == "GET") {
                "$1\r\nC\r\n"
            } else {
                "+OK\r\n"
            }
        })
        portBox.store(Box<UInt16>(node.port))
        let client = Redis.cluster([EndpointConfig("127.0.0.1", node.port)],
                                   commandTimeout: Some(2 * Duration.second),
                                   initSize: 0, minSize: 0, maxSize: 1)
        try {
            @Assert(Some("C"), client.get("foo"))
            @Assert(true, node.accepted.load() >= 1)
        } finally {
            client.close()
            node.close()
        }
    }

    @TestCase
    public func staticSentinelExposesManualSwitchOnSingleNode(): Unit {
        let node = dataNode("M")
        let peer = "127.0.0.1:" + node.port.toString()
        let client = Redis.sentinel([MasterSlaves(EndpointConfig("127.0.0.1", node.port))],
                                    commandTimeout: Some(1 * Duration.second),
                                    initSize: 0, minSize: 0, maxSize: 1, checkOnBorrowing: false)
        try {
            @Assert(Some("M"), client.get("k"))
            client.markUnavailable(peer)
            @Assert(true, client.isUnavailable(peer))
            var failed = false
            try {
                let _v = client.get("k")
            } catch (e: UnavailableNodeException) {
                failed = true
            }
            @Assert(true, failed)
            client.markUnavailable(peer, unavailable: false)
            @Assert(false, client.isUnavailable(peer))
            @Assert(Some("M"), client.get("k"))
            // 单节点池对未知 peer 的标记必须拒绝
            var rejected = false
            try {
                client.markUnavailable("127.0.0.1:1")
            } catch (e: RedisErrorException) {
                rejected = true
            }
            @Assert(true, rejected)
        } finally {
            client.close()
            node.close()
        }
    }

    @TestCase
    public func staticSentinelManualSwitchWithReplicasAndBroadcastUnwrap(): Unit {
        let master = dataNode("M")
        let replica = dataNode("R")
        let masterPeer = "127.0.0.1:" + master.port.toString()
        let ms = Redis.sentinel([MasterSlaves(EndpointConfig("127.0.0.1", master.port),
                                              replicas: [EndpointConfig("127.0.0.1", replica.port)])],
                                commandTimeout: Some(1 * Duration.second),
                                initSize: 0, minSize: 0, maxSize: 1, checkOnBorrowing: false)
        try {
            @Assert(Some("R"), ms.get("k"))
            @Assert(true, ms.set("k", "v"))
            ms.markUnavailable(masterPeer)
            @Assert(true, ms.isUnavailable(masterPeer))
            let holder = AtomicReference<Box<String>>(Box<String>(""))
            spawn { holder.store(Box<String>(ms.get("k") ?? "")) }
            for (_ in 0..100) {
                if (holder.load().value.size > 0) {
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert("R", holder.load().value)
            var writeFailed = false
            try {
                let _w = ms.set("k", "v2")
            } catch (e: UnavailableNodeException) {
                writeFailed = true
            }
            @Assert(true, writeFailed)
            ms.markUnavailable(masterPeer, unavailable: false)
            @Assert(Some("M"), ms.get("k"))
        } finally {
            ms.close()
        }
        // 多主静态哨兵：Redis.broadcast 解包后对全部主广播
        let a = dataNode("A")
        let b = dataNode("B")
        let mp = Redis.sentinel([MasterSlaves(EndpointConfig("127.0.0.1", a.port)),
                                 MasterSlaves(EndpointConfig("127.0.0.1", b.port))],
                                commandTimeout: Some(1 * Duration.second),
                                initSize: 1, minSize: 1, maxSize: 1)
        try {
            let r = Redis.broadcast(mp, "FLUSHALL", [])
            @Assert(true, r.isComplete())
            @Assert(2, r.succeeded.size)
        } finally {
            mp.close()
            master.close()
            replica.close()
            a.close()
            b.close()
        }
    }
}
