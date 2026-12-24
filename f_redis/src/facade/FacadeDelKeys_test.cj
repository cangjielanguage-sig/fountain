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
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class FacadeDelKeys_test {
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

    private func node(key: String, scans: AtomicInt64, dels: AtomicInt64): TestFakeRedis {
        return TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                scanReply("0", [key])
            } else if (c == "DEL") {
                dels.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
    }

    @TestCase
    public func singleEntryExposesDelKeysViaCommand(): Unit {
        let scans = AtomicInt64(0)
        let dels = AtomicInt64(0)
        let fake = node("s1", scans, dels)
        let client: Command = Redis.single(EndpointConfig("127.0.0.1", fake.port),
                                           initSize: 1, minSize: 1, maxSize: 1,
                                           commandTimeout: Some(1 * Duration.second))
        try {
            @Assert(1, client.delKeys(10, "s*"))
            @Assert(1, scans.load())
            @Assert(1, dels.load())
        } finally {
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func staticSentinelDelegatesSingleAndMultiShards(): Unit {
        let scansA = AtomicInt64(0)
        let delsA = AtomicInt64(0)
        let fakeA = node("a1", scansA, delsA)
        let shardsA: Array<MasterSlaves> = [MasterSlaves(EndpointConfig("127.0.0.1", fakeA.port))]
        let single = Redis.sentinel(shardsA)
        try {
            @Assert(1, single.delKeys(10, "a*"))
            @Assert(1, scansA.load())
            @Assert(1, delsA.load())
        } finally {
            single.close()
            fakeA.close()
        }

        let scansB = AtomicInt64(0)
        let delsB = AtomicInt64(0)
        let scansC = AtomicInt64(0)
        let delsC = AtomicInt64(0)
        let fakeB = node("b1", scansB, delsB)
        let fakeC = node("c1", scansC, delsC)
        let shardsBC: Array<MasterSlaves> = [
            MasterSlaves(EndpointConfig("127.0.0.1", fakeB.port)),
            MasterSlaves(EndpointConfig("127.0.0.1", fakeC.port))
        ]
        let multi = Redis.sentinel(shardsBC)
        try {
            @Assert(2, multi.delKeys(10, "*"))
            @Assert(1, scansB.load())
            @Assert(1, delsB.load())
            @Assert(1, scansC.load())
            @Assert(1, delsC.load())
        } finally {
            multi.close()
            fakeB.close()
            fakeC.close()
        }
    }
}
