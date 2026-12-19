package fountain::f_redis.pool

import fountain::f_redis.config.EndpointConfig
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** MultiPool 实现 Command：有键按哈希路由到子池；多键要求同节点；无键显式不支持。 */
@Test
public class MultiPoolCommand_test {
    private func handlerFor(tag: String): (String, ArrayList<String>) -> String {
        return { command: String, args: ArrayList<String> =>
            if (command == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (command == "PING") {
                "+PONG\r\n"
            } else if (command == "GET") {
                "$1\r\n" + tag + "\r\n"
            } else {
                "+OK\r\n"
            }
        }
    }

    @TestCase
    public func keyedCommandRoutesToOwningNode(): Unit {
        let fakeA = TestFakeRedis(handlerFor("A"))
        let fakeB = TestFakeRedis(handlerFor("B"))
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", fakeA.port))
        cfgs.add(EndpointConfig("127.0.0.1", fakeB.port))
        let pool = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 2,
                             commandTimeout: Some(1 * Duration.second))
        // 找到分属两个节点的键
        var keyA = ""
        var keyB = ""
        let peerA = pool.peerOf("k0")
        for (i in 1..200) {
            let k = "k" + i.toString()
            if (pool.peerOf(k) != peerA) {
                keyA = "k0"
                keyB = k
                break
            }
        }
        @Assert(true, keyB.size > 0)
        let va = pool.get(keyA)
        let vb = pool.get(keyB)
        @Assert(true, va != vb)
        @Assert(true, (va == Some("A") && vb == Some("B")) || (va == Some("B") && vb == Some("A")))
        pool.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func keylessCommandThrowsOnMultiNodePool(): Unit {
        let fakeA = TestFakeRedis(handlerFor("A"))
        let fakeB = TestFakeRedis(handlerFor("B"))
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", fakeA.port))
        cfgs.add(EndpointConfig("127.0.0.1", fakeB.port))
        let pool = MultiPool(cfgs, initSize: 0, minSize: 0, maxSize: 1,
                             commandTimeout: Some(1 * Duration.second))
        var thrown = false
        var message = ""
        try {
            pool.ping()
        } catch (e: Exception) {
            thrown = true
            message = e.message
        }
        @Assert(true, thrown)
        @Assert(true, message.contains("not supported on a multi-node pool"))
        pool.close()
        fakeA.close()
        fakeB.close()
    }
}
