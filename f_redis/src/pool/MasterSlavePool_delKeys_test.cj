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
import std.collection.ArrayList
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class MasterSlavePool_delKeys_test {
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

    private func numberedKeys(prefix: String, n: Int64): Array<String> {
        let out = ArrayList<String>()
        for (i in 0..n) {
            out.add(prefix + i.toString())
        }
        return out.toArray()
    }

    private func pool(portMaster: UInt16, portReplica: UInt16): MasterSlavePool {
        return MasterSlavePool(EndpointConfig("127.0.0.1", portMaster), [EndpointConfig("127.0.0.1", portReplica)],
                               initSize: 1, minSize: 1, maxSize: 2,
                               commandTimeout: Some(1 * Duration.second))
    }

    @TestCase
    public func delKeysScansMasterAndMarksWrites(): Unit {
        let masterScans = AtomicInt64(0)
        let masterDels = AtomicInt64(0)
        let masterGets = AtomicInt64(0)
        let replicaScans = AtomicInt64(0)
        let replicaDels = AtomicInt64(0)
        let replicaGets = AtomicInt64(0)
        let master = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                masterScans.fetchAdd(1)
                let cur = if (a.size > 1) { a[1] } else { "0" }
                if (cur == "0") {
                    scanReply("3", ["k1", "k2"])
                } else {
                    scanReply("0", ["k3"])
                }
            } else if (c == "DEL") {
                masterDels.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else if (c == "GET") {
                masterGets.fetchAdd(1)
                "$-1\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let replica = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                replicaScans.fetchAdd(1)
                scanReply("0", ["stale"])
            } else if (c == "DEL") {
                replicaDels.fetchAdd(1)
                ":1\r\n"
            } else if (c == "GET") {
                replicaGets.fetchAdd(1)
                "$5\r\nstale\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let p = pool(master.port, replica.port)
        try {
            @Assert(3, p.delKeys(2, "k*"))
            @Assert(2, masterScans.load())
            @Assert(2, masterDels.load())
            @Assert(0, replicaScans.load())
            @Assert(0, replicaDels.load())
            @Assert(0, replicaGets.load())
            @Assert(true, p.hasPendingWrite("k1"))
            @Assert(true, p.hasPendingWrite("k2"))
            @Assert(true, p.hasPendingWrite("k3"))
            @Assert(None, p.get("k1"))
            @Assert(0, replicaGets.load())
            @Assert(true, masterGets.load() >= 1)
        } finally {
            p.close()
            master.close()
            replica.close()
        }
    }

    @TestCase
    public func delKeysBatchesLargePageAndMarksEachBatch(): Unit {
        let batches = AtomicReference<Box<String>>(Box<String>(""))
        let master = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scanReply("0", numberedKeys("k", 1010))
            } else if (c == "DEL") {
                let n = a.size - 1
                let prev = batches.load().value
                batches.store(Box<String>(prev + (if (prev.size == 0) { "" } else { "," }) + n.toString()))
                ":" + n.toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let replica = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let p = pool(master.port, replica.port)
        try {
            @Assert(1010, p.delKeys(1010, "*"))
            @Assert("1000,10", batches.load().value)
            // 128 键窗口：第二批 10 个键 + 第一批尾部 118 个键均被标记
            @Assert(true, p.hasPendingWrite("k882"))
            @Assert(true, p.hasPendingWrite("k1009"))
            @Assert(false, p.hasPendingWrite("k881"))
        } finally {
            p.close()
            master.close()
            replica.close()
        }
    }
}
