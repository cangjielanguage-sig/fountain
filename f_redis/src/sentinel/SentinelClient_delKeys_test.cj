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
package fountain::f_redis.sentinel

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class SentinelClient_delKeys_test {
    private func bulk(s: String): String {
        return "$" + s.size.toString() + "\r\n" + s + "\r\n"
    }

    private func scanReply(cursor: String, keys: Array<String>): String {
        let parts = ArrayList<String>()
        parts.add("*2\r\n")
        parts.add(bulk(cursor))
        parts.add("*" + keys.size.toString() + "\r\n")
        for (k in keys) {
            parts.add(bulk(k))
        }
        return String.join(parts.toArray(), delimiter: "")
    }

    private func masterNode(key: String, scans: AtomicInt64, dels: AtomicInt64, seenCount: AtomicReference<Box<String>>): TestFakeRedis {
        return TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                var count = ""
                for (i in 0..a.size) {
                    if (a[i] == "COUNT" && i + 1 < a.size) {
                        count = a[i + 1]
                    }
                }
                seenCount.store(Box<String>(count))
                scanReply("0", [key])
            } else if (c == "DEL") {
                dels.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
    }

    private func addrReply(port: UInt16): String {
        let p = port.toString()
        return "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
    }

    @TestCase
    public func delKeysDelegatesToDiscoveredMaster(): Unit {
        let scans = AtomicInt64(0)
        let dels = AtomicInt64(0)
        let seenCount = AtomicReference<Box<String>>(Box<String>(""))
        let master = masterNode("m1", scans, dels, seenCount)
        let sentinel = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                addrReply(master.port)
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                "*0\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let client = SentinelClient(EndpointConfig("127.0.0.1", sentinel.port), "mymaster",
                                    timeout: Some(2 * Duration.second), initSize: 1, minSize: 1, maxSize: 2)
        try {
            @Assert(1, client.delKeys("k*"))
            @Assert(1, scans.load())
            @Assert(1, dels.load())
            @Assert("100000", seenCount.load().value)
        } finally {
            client.close()
            sentinel.close()
            master.close()
        }
    }

    @TestCase
    public func delKeysDelegatesToMultiMasterDiscovery(): Unit {
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let seen = AtomicReference<Box<String>>(Box<String>(""))
        let masterA = masterNode("ma", scansA, delsA, seen)
        let masterB = masterNode("mb", scansB, delsB, seen)
        let sentinel = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                let name = if (a.size > 2) { a[2] } else { "" }
                if (name == "m2") {
                    addrReply(masterB.port)
                } else {
                    addrReply(masterA.port)
                }
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                "*0\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let sentinels: Array<EndpointConfig> = [EndpointConfig("127.0.0.1", sentinel.port)]
        let names: Array<String> = ["m1", "m2"]
        let client = SentinelClient(sentinels, names,
                                    timeout: Some(2 * Duration.second), initSize: 1, minSize: 1, maxSize: 2)
        try {
            @Assert(2, client.delKeys(10, "k*"))
            @Assert(1, scansA.load())
            @Assert(1, delsA.load())
            @Assert(1, scansB.load())
            @Assert(1, delsB.load())
        } finally {
            client.close()
            sentinel.close()
            masterA.close()
            masterB.close()
        }
    }

    @TestCase
    public func delKeysThrowsUnavailableWhenPlaceholder(): Unit {
        // 先占一个本机端口再关闭，使 Sentinel 上报的主地址不可达
        let dead = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else { "+PONG\r\n" }
        })
        let deadPort = dead.port
        dead.close()
        let sentinel = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                addrReply(deadPort)
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                "*0\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let client = SentinelClient(EndpointConfig("127.0.0.1", sentinel.port), "mymaster",
                                    timeout: Some(300 * Duration.millisecond), initSize: 0, minSize: 0, maxSize: 1)
        try {
            var thrown = false
            var message = ""
            try {
                client.delKeys(10, "k*")
            } catch (e: UnavailableNodeException) {
                thrown = true
                message = e.message
            }
            @Assert(true, thrown)
            @Assert("127.0.0.1:" + deadPort.toString(), message)
        } finally {
            client.close()
            sentinel.close()
        }
    }
}
