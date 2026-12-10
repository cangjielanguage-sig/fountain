package fountain::f_redis.pool

import fountain::f_redis.config.EndpointConfig
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** 阻塞池改为"随 ClientPool 懒创建"后的行为。 */
@Test
public class ClientPoolBlocking_test {
    private func handler(command: String, args: ArrayList<String>): String {
        if (command == "PING") {
            return "+PONG\r\n"
        }
        return "+OK\r\n"
    }

    @TestCase
    public func blockingPoolDoesNotPrewarm(): Unit {
        let fake = TestFakeRedis(handler)
        // 普通池不预热（initSize 0），阻塞池更不应在构造时建连接
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false)
        @Assert(0, fake.accepted.load())
        let (node, c) = p.borrowBlocking()
        @Assert(true, fake.accepted.load() >= 1)
        p.releaseBlocking(node, c)
        p.close()
        fake.close()
    }

    @TestCase
    public func blockIngPoolRejectsAfterClose(): Unit {
        let fake = TestFakeRedis(handler)
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false)
        p.close()
        var thrown = false
        try {
            p.borrowBlocking()
        } catch (e: Exception) {
            thrown = true
        }
        @Assert(true, thrown)
        fake.close()
    }
}
