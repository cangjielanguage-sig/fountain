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
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** T9 门面入口验证（子包 facade 内、显式 1s 超时）。 */
@Test
public class Facade_test {
    @TestCase
    public func singleGetAndPing(): Unit {
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" } else { "$1\r\ns\r\n" }
        })
        let single = Redis.single(EndpointConfig("127.0.0.1", fake.port), initSize: 1, minSize: 1, maxSize: 4,
                                  commandTimeout: Some(1 * Duration.second))
        try {
            @Assert(Some("s"), single.get("k"))
            @Assert("PONG", single.ping(message: None))
        } finally {
            single.close()
            fake.close()
        }
    }

    @TestCase
    public func masterSlaveGet(): Unit {
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" } else { "$2\r\nms\r\n" }
        })
        let ms = Redis.masterSlave(EndpointConfig("127.0.0.1", fake.port), initSize: 1, minSize: 1, maxSize: 4,
                                   commandTimeout: Some(1 * Duration.second))
        try {
            @Assert(Some("ms"), ms.get("k"))
        } finally {
            ms.close()
            fake.close()
        }
    }

    @TestCase
    public func multiRoutesAndRejectsKeyless(): Unit {
        let a = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" } else { "$1\r\nA\r\n" }
        })
        let b = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" } else { "$1\r\nB\r\n" }
        })
        let multi = Redis.multi([EndpointConfig("127.0.0.1", a.port), EndpointConfig("127.0.0.1", b.port)],
                                initSize: 1, minSize: 1, maxSize: 4, commandTimeout: Some(1 * Duration.second))
        try {
            @Assert(true, !multi.get("k1").isNone())
            @Assert(true, !multi.get("k2").isNone())
            var thrown = false
            try {
                multi.ping(message: None)
            } catch (e: Exception) {
                thrown = true
            }
            @Assert(true, thrown)
        } finally {
            multi.close()
            a.close()
            b.close()
        }
    }

    @TestCase
    public func multiMasterSlaveAndMasterSlavesOrder(): Unit {
        let a = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" } else { "$1\r\nA\r\n" }
        })
        let b = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" } else { "$1\r\nB\r\n" }
        })
        let shards = [
            MasterSlaves(EndpointConfig("127.0.0.1", a.port)),
            MasterSlaves(EndpointConfig("127.0.0.1", b.port))
        ]
        let pool = Redis.multiMasterSlave(shards, initSize: 1, minSize: 1, maxSize: 4,
                                          commandTimeout: Some(1 * Duration.second))
        try {
            let v = pool.get("k")
            @Assert(true, v == Some("A") || v == Some("B"))
            let ms = MasterSlaves(EndpointConfig("127.0.0.1", 1),
                                  replicas: [EndpointConfig("127.0.0.1", 2), EndpointConfig("127.0.0.1", 3)])
            @Assert(2, ms.replicas.size)
            @Assert(2, ms.replicas[0].port)
            // 值语义：修改取出的副本不影响对象内部列表
            let copy = ms.replicas
            copy.add(EndpointConfig("127.0.0.1", 4))
            @Assert(2, ms.replicas.size)
        } finally {
            pool.close()
            a.close()
            b.close()
        }
    }

    /** V8/V10：README/docs09 示例经 Command 接口显式传全部命名参数可编译调用。 */
    @TestCase
    public func commandInterfaceSetWithExplicitNamedArgs(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "SET") { "+OK\r\n" }
            else { "+OK\r\n" }
        })
        let single: Command = Redis.single(EndpointConfig("127.0.0.1", fake.port),
                                           initSize: 0, minSize: 0, maxSize: 2,
                                           commandTimeout: Some(1 * Duration.second),
                                           checkOnBorrowing: false)
        try {
            let ok = single.set("k", "v", nx: false, xx: false, ifeqValue: None,
                                ifneValue: None, ifdeqDigest: None, ifdneDigest: None,
                                get: false, exSeconds: None, pxMilliseconds: None,
                                exatUnixTimeSeconds: None, pxatUnixTimeMilliseconds: None,
                                keepttl: false)
            @Assert(true, ok)
        } finally {
            single.close()
            fake.close()
        }
    }

    /** V7：门面 sentinel 入口透传 periodicRefreshInterval。 */
    @TestCase
    public func sentinelPeriodicRefreshIntervalForwarded(): Unit {
        let fakePort = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                let p = fakePort.load().value.toString()
                "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
            } else if (c == "SENTINEL") {
                "*0\r\n"
            } else { "+OK\r\n" }
        })
        fakePort.store(Box<UInt16>(fake.port))
        let sentinel = Redis.sentinel(EndpointConfig("127.0.0.1", fake.port), "mymaster",
                                      commandTimeout: Some(1 * Duration.second),
                                      periodicRefreshInterval: 125 * Duration.millisecond)
        try {
            @Assert(125000000, sentinel.periodicRefreshInterval.toNanoseconds())
        } finally {
            sentinel.close()
            fake.close()
        }
    }
}
