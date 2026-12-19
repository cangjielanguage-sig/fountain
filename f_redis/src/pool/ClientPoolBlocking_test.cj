package fountain::f_redis.pool

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.client.SingleClient
import fountain::f_redis.exception.PoolExhaustedException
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

    /** 正常返回归还后复用；死连接在下次借出时销毁重建；容量满时快速失败（背压）。 */
    @TestCase
    public func blockingReturnReuseDeadReplacementAndCapacity(): Unit {
        let fake = TestFakeRedis(handler)
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false)
        let (node1, c1) = p.borrowBlocking()
        p.releaseBlocking(node1, c1)
        let (node2, c2) = p.borrowBlocking()
        @Assert(1, fake.accepted.load())  // 归还后复用同一条
        p.releaseBlocking(node2, c2)
        // 关闭连接后归还：下次借出判活失败并重建
        let (node3, c3) = p.borrowBlocking()
        @Assert(node1, node3)
        c3.close()
        p.releaseBlocking(node3, c3)
        let (node4, c4) = p.borrowBlocking()
        @Assert(node1, node4)
        @Assert(true, fake.accepted.load() >= 2)
        p.releaseBlocking(node4, c4)
        // 容量背压：占满 4 条后第 5 次借出快速失败
        let held = ArrayList<SingleClient>()
        for (_ in 0..4) {
            let (n, c) = p.borrowBlocking()
            @Assert(node1, n)
            held.add(c)
        }
        var rejected = false
        try {
            p.borrowBlocking()
        } catch (e: PoolExhaustedException) {
            rejected = true
        }
        @Assert(true, rejected)
        for (c in held) {
            p.releaseBlocking(node1, c)
        }
        p.close()
        fake.close()
    }
}
