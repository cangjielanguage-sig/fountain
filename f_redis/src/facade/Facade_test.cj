package fountain::f_redis.facade

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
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
        @Assert(Some("s"), single.get("k"))
        @Assert("PONG", single.ping(message: None))
        single.close()
        fake.close()
    }

    @TestCase
    public func masterSlaveGet(): Unit {
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" } else { "$2\r\nms\r\n" }
        })
        let ms = Redis.masterSlave(EndpointConfig("127.0.0.1", fake.port), initSize: 1, minSize: 1, maxSize: 4,
                                   commandTimeout: Some(1 * Duration.second))
        @Assert(Some("ms"), ms.get("k"))
        ms.close()
        fake.close()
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
        @Assert(true, !multi.get("k1").isNone())
        @Assert(true, !multi.get("k2").isNone())
        var thrown = false
        try {
            multi.ping(message: None)
        } catch (e: Exception) {
            thrown = true
        }
        @Assert(true, thrown)
        multi.close()
        a.close()
        b.close()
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
        pool.close()
        a.close()
        b.close()
    }
}
