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
import fountain::f_redis.exception.RedisErrorException
import std.collection.ArrayList
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class ClientPool_delKeys_test {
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

    private func regularPool(port: UInt16): ClientPool {
        return ClientPool.regular(EndpointConfig("127.0.0.1", port), initSize: 1, minSize: 1, maxSize: 1,
                                  borrowTimeout: 1 * Duration.second,
                                  commandTimeout: Some(1 * Duration.second))
    }

    @TestCase
    public func delKeysLoopsCursorAndReturnsConnection(): Unit {
        let scans = AtomicInt64(0)
        let dels = AtomicInt64(0)
        let seenScans = AtomicReference<Box<String>>(Box<String>(""))
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                let prev = seenScans.load().value
                let line = String.join(a.toArray(), delimiter: "|")
                seenScans.store(Box<String>(prev + (if (prev.size == 0) { "" } else { ";" }) + line))
                let cur = if (a.size > 1) { a[1] } else { "0" }
                if (cur == "0") {
                    scanReply("9", ["a1", "a2"])
                } else {
                    scanReply("0", ["a3"])
                }
            } else if (c == "DEL") {
                dels.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else if (c == "GET") {
                "$2\r\nok\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let pool = regularPool(fake.port)
        try {
            @Assert(3, pool.delKeys(2, "a*"))
            @Assert(2, scans.load())
            @Assert(2, dels.load())
            @Assert(1, fake.accepted.load())
            let seen = seenScans.load().value
            @Assert(true, seen.contains("SCAN|0|MATCH|a*|COUNT|2"))
            @Assert(true, seen.contains("SCAN|9|MATCH|a*|COUNT|2"))
            @Assert(Some("ok"), pool.get("x"))
            @Assert(1, fake.accepted.load())
        } finally {
            pool.close()
            fake.close()
        }
    }

    @TestCase
    public func delKeysSplitsLargePageIntoBoundedBatches(): Unit {
        let scans = AtomicInt64(0)
        let delCalls = AtomicInt64(0)
        let total = AtomicInt64(0)
        let batches = AtomicReference<Box<String>>(Box<String>(""))
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                scanReply("0", numberedKeys("p", 1500))
            } else if (c == "DEL") {
                delCalls.fetchAdd(1)
                let n = a.size - 1
                total.fetchAdd(n)
                let prev = batches.load().value
                batches.store(Box<String>(prev + (if (prev.size == 0) { "" } else { "," }) + n.toString()))
                ":" + n.toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let pool = regularPool(fake.port)
        try {
            @Assert(1500, pool.delKeys(100000, "*"))
            @Assert(1, scans.load())
            @Assert(2, delCalls.load())
            @Assert(1500, total.load())
            @Assert("1000,500", batches.load().value)
        } finally {
            pool.close()
            fake.close()
        }
    }

    @TestCase
    public func delKeysRejectsNonPositiveScanSizeBeforeIo(): Unit {
        let ops = AtomicInt64(0)
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                if (c == "SCAN" || c == "DEL") {
                    ops.fetchAdd(1)
                }
                "+OK\r\n"
            }
        })
        let pool = regularPool(fake.port)
        try {
            var msg = ""
            try {
                pool.delKeys(0, "*")
            } catch (e: RedisErrorException) {
                msg = e.message
            }
            @Assert("scanSize must be positive", msg)
            @Assert(0, ops.load())
        } finally {
            pool.close()
            fake.close()
        }
    }
}
