package fountain::f_redis.pool

import fountain::f_redis.config.EndpointConfig
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** 用可编程假服务端验证：判活通过则复用连接；判活失败则丢弃重建。 */
@Test
public class IsAliveChecker_test {
    private func handler(command: String, args: ArrayList<String>): String {
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "GET") {
            if (args.size > 1 && args[1] == "bad") {
                return "-ERR bad\r\n"
            }
            return "$2\r\nok\r\n"
        }
        return "+OK\r\n"
    }

    @TestCase
    public func aliveConnectionIsReusedAfterServerError(): Unit {
        let fake = TestFakeRedis(handler)
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 1, minSize: 1,
                                      maxSize: 1, commandTimeout: Some(1 * Duration.second))
        let c1 = pool.borrowRaw()
        @Assert(Some("ok"), c1.get("x"))
        var thrown = false
        try {
            c1.get("bad")
        } catch (e: Exception) {
            thrown = true
        }
        @Assert(true, thrown)
        @Assert(true, c1.isAlive())
        pool.releaseClientAfterFailure(c1)
        let c2 = pool.borrowRaw()
        @Assert(Some("ok"), c2.get("y"))
        @Assert(1, fake.accepted.load())
        pool.releaseClient(c2)
        pool.close()
        fake.close()
    }

    @TestCase
    public func closedConnectionIsReplacedOnNextBorrow(): Unit {
        let fake = TestFakeRedis(handler)
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 1, minSize: 1,
                                      maxSize: 1, commandTimeout: Some(1 * Duration.second))
        let c1 = pool.borrowRaw()
        @Assert(Some("ok"), c1.get("x"))
        c1.close()
        // 归还后借出检查（isAlive）会判死并重建
        pool.releaseClient(c1)
        let c2 = pool.borrowRaw()
        @Assert(Some("ok"), c2.get("y"))
        @Assert(true, fake.accepted.load() >= 2)
        pool.releaseClient(c2)
        pool.close()
        fake.close()
    }
}
