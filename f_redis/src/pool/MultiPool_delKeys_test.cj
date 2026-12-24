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
public class MultiPool_delKeys_test {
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

    private func multiPool(fA: TestFakeRedis, fB: TestFakeRedis, kickUnavailable!: Bool = false): MultiPool {
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", fA.port))
        cfgs.add(EndpointConfig("127.0.0.1", fB.port))
        return MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 1,
                         commandTimeout: Some(1 * Duration.second), kickUnavailable: kickUnavailable)
    }

    @TestCase
    public func delKeysVisitsEveryMasterAndSums(): Unit {
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let fakeA = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scansA.fetchAdd(1)
                scanReply("0", ["a1", "a2"])
            } else if (c == "DEL") {
                delsA.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let fakeB = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scansB.fetchAdd(1)
                scanReply("0", ["b1"])
            } else if (c == "DEL") {
                delsB.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let pool = multiPool(fakeA, fakeB)
        try {
            @Assert(3, pool.delKeys(10, "k*"))
            @Assert(1, scansA.load())
            @Assert(1, delsA.load())
            @Assert(1, scansB.load())
            @Assert(1, delsB.load())
        } finally {
            pool.close()
            fakeA.close()
            fakeB.close()
        }
    }

    @TestCase
    public func delKeysSplitsLargePagePerMaster(): Unit {
        let batchesA = AtomicReference<Box<String>>(Box<String>(""))
        let fakeA = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scanReply("0", numberedKeys("a", 1500))
            } else if (c == "DEL") {
                let n = a.size - 1
                let prev = batchesA.load().value
                batchesA.store(Box<String>(prev + (if (prev.size == 0) { "" } else { "," }) + n.toString()))
                ":" + n.toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let fakeB = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scanReply("0", ["b1"])
            } else if (c == "DEL") {
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let pool = multiPool(fakeA, fakeB)
        try {
            @Assert(1501, pool.delKeys(100000, "*"))
            @Assert("1000,500", batchesA.load().value)
        } finally {
            pool.close()
            fakeA.close()
            fakeB.close()
        }
    }

    @TestCase
    public func delKeysAggregatesFailureAndStillDeletesOtherMaster(): Unit {
        let peerA = AtomicReference<Box<String>>(Box<String>(""))
        let delB = AtomicInt64(0)
        let fakeA = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                "-ERR scan failed\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let fakeB = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scanReply("0", ["b1"])
            } else if (c == "DEL") {
                delB.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        peerA.store(Box<String>("127.0.0.1:" + fakeA.port.toString()))
        let pool = multiPool(fakeA, fakeB)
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
            @Assert(true, message.contains(peerA.load().value))
            @Assert(true, message.contains("scan failed"))
            @Assert(1, delB.load())
        } finally {
            pool.close()
            fakeA.close()
            fakeB.close()
        }
    }

    @TestCase
    public func delKeysSkipsKickedNode(): Unit {
        let scansA = AtomicInt64(0)
        let fakeA = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scansA.fetchAdd(1)
                scanReply("0", ["a1"])
            } else {
                "+OK\r\n"
            }
        })
        let fakeB = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scanReply("0", ["b1"])
            } else if (c == "DEL") {
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let pool = multiPool(fakeA, fakeB, kickUnavailable: true)
        try {
            pool.markUnavailable("127.0.0.1:" + fakeA.port.toString())
            @Assert(1, pool.delKeys(10, "k*"))
            @Assert(0, scansA.load())
        } finally {
            pool.close()
            fakeA.close()
            fakeB.close()
        }
    }
}
