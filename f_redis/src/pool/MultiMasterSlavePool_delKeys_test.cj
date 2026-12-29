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
import fountain::f_redis.exception.BroadcastException
import std.collection.ArrayList
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class MultiMasterSlavePool_delKeys_test {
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

    private func dataNode(tag: String, scans: AtomicInt64, dels: AtomicInt64, failScan!: Bool = false): TestFakeRedis {
        return TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                if (failScan) {
                    "-ERR scan failed\r\n"
                } else {
                    scanReply("0", [tag])
                }
            } else if (c == "DEL") {
                dels.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
    }

    private func quietReplica(scans: AtomicInt64, dels: AtomicInt64): TestFakeRedis {
        return TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                if (c == "SCAN") {
                    scans.fetchAdd(1)
                } else if (c == "DEL") {
                    dels.fetchAdd(1)
                }
                "+OK\r\n"
            }
        })
    }

    @TestCase
    public func delKeysVisitsMastersOnlyAndSums(): Unit {
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let repScansA = AtomicInt64(0)
        let repDelsA = AtomicInt64(0)
        let repScansB = AtomicInt64(0)
        let repDelsB = AtomicInt64(0)
        let mA = dataNode("a1", scansA, delsA)
        let mB = dataNode("b1", scansB, delsB)
        let rA = quietReplica(repScansA, repDelsA)
        let rB = quietReplica(repScansB, repDelsB)
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), [EndpointConfig("127.0.0.1", rA.port)]),
            (EndpointConfig("127.0.0.1", mB.port), [EndpointConfig("127.0.0.1", rB.port)])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        try {
            @Assert(2, pool.delKeys(10, "k*"))
            @Assert(1, scansA.load())
            @Assert(1, delsA.load())
            @Assert(1, scansB.load())
            @Assert(1, delsB.load())
            @Assert(0, repScansA.load())
            @Assert(0, repDelsA.load())
            @Assert(0, repScansB.load())
            @Assert(0, repDelsB.load())
        } finally {
            pool.close()
            mA.close()
            mB.close()
            rA.close()
            rB.close()
        }
    }

    @TestCase
    public func delKeysAggregatesFailureAcrossShards(): Unit {
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let repScansA = AtomicInt64(0)
        let repDelsA = AtomicInt64(0)
        let repScansB = AtomicInt64(0)
        let repDelsB = AtomicInt64(0)
        let mA = dataNode("a1", scansA, delsA, failScan: true)
        let mB = dataNode("b1", scansB, delsB)
        let rA = quietReplica(repScansA, repDelsA)
        let rB = quietReplica(repScansB, repDelsB)
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), [EndpointConfig("127.0.0.1", rA.port)]),
            (EndpointConfig("127.0.0.1", mB.port), [EndpointConfig("127.0.0.1", rB.port)])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        try {
            var thrown = false
            var message = ""
            try {
                pool.delKeys(10, "k*")
            } catch (e: BroadcastException) {
                thrown = true
                message = e.message
            }
            @Assert(true, thrown)
            @Assert(true, message.contains("127.0.0.1:" + mA.port.toString()))
            @Assert(true, message.contains("scan failed"))
            @Assert(1, delsB.load())
        } finally {
            pool.close()
            mA.close()
            mB.close()
            rA.close()
            rB.close()
        }
    }
}
