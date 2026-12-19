package fountain::f_redis.pool

import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.UnavailableNodeException

/**
 * T5.3b 读分流：
 * - 只读带键命令默认读从（主返回 M、从返回 R → 得 R）；
 * - 同线程写后读同一键回主（读己之写 → M）；换线程读仍从（R）；
 * - SCAN/KEYS（固定走主）即使读过也不走从（KEYS 得 M）。
 */
@Test
public class MasterSlaveReadSplit_test {
    private func serve(tag: String, keysTag: String): TestFakeRedis {
        return TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$1\r\n" + tag + "\r\n" }
            else if (c == "SET") { "+OK\r\n" }
            else if (c == "KEYS") { "*1\r\n$1\r\n" + keysTag + "\r\n" }
            else { "+OK\r\n" }
        })
    }

    @TestCase
    public func readsGoToReplicaWriteGoesToMasterAndReadYourWrites(): Unit {
        let master = serve("M", "M")
        let replica = serve("R", "R")
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", master.port),
                                   [EndpointConfig("127.0.0.1", replica.port)],
                                   initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        @Assert(Some("R"), pool.get("k"))
        // 写走主并打标；同线程再读同键回主
        @Assert(true, pool.set("k", "v"))
        @Assert(Some("M"), pool.get("k"))
        // KEYS 固定走主（不读从）
        let ks = pool.keys("*")
        @Assert(1, ks.size)
        @Assert("M", ks[0])
        // 换一个线程：无本线程写标记 → 读从 R
        let holder = AtomicReference<Box<String>>(Box<String>(""))
        spawn { holder.store(Box<String>(pool.get("k") ?? "")) }
        for (_ in 0..60) {
            if (holder.load().value.size > 0) { break }
            sleep(20 * Duration.millisecond)
        }
        @Assert("R", holder.load().value)
        pool.close()
        master.close()
        replica.close()
    }

    @TestCase
    public func primaryUnavailableDegradesReadsAndFailsWrites(): Unit {
        let master = serve("M", "M")
        let replica = serve("R", "R")
        let mp = "127.0.0.1:" + master.port.toString()
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", master.port),
                                   [EndpointConfig("127.0.0.1", replica.port)],
                                   initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second))
        @Assert(true, pool.set("k", "v"))
        // 标记主不可用：写立即失败（指明节点），读降级到从（忽略读己之写）
        pool.markUnavailable(mp)
        @Assert(true, pool.isUnavailable(mp))
        var writeFailed = false
        try {
            pool.set("k", "v2")
        } catch (e: UnavailableNodeException) {
            writeFailed = true
        }
        @Assert(true, writeFailed)
        var blockFailed = false
        try {
            pool.blpop(["l"], 10 * Duration.millisecond)
        } catch (e: UnavailableNodeException) {
            blockFailed = true
        }
        @Assert(true, blockFailed)
        @Assert(Some("R"), pool.get("k"))
        // SCAN/KEYS 固定走主：主不可用时同样失败而非改走从
        var keysFailed = false
        try {
            pool.keys("*")
        } catch (e: UnavailableNodeException) {
            keysFailed = true
        }
        @Assert(true, keysFailed)
        // 恢复：写可用，同线程读己之写回主，KEYS 回主
        pool.markUnavailable(mp, unavailable: false)
        @Assert(false, pool.isUnavailable(mp))
        @Assert(true, pool.set("k", "v3"))
        @Assert(Some("M"), pool.get("k"))
        let ks = pool.keys("*")
        @Assert(1, ks.size)
        @Assert("M", ks[0])
        pool.close()
        master.close()
        replica.close()
    }

    @TestCase
    public func readFallsThroughToNextReplicaWhenCommandConnectionFails(): Unit {
        let master = serve("M", "M")
        let deadReplica = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "" }   // 不回包：读超时 → ConnectionException
            else { "+OK\r\n" }
        })
        let liveReplica = serve("L", "L")
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", master.port),
                                   [EndpointConfig("127.0.0.1", deadReplica.port),
                                    EndpointConfig("127.0.0.1", liveReplica.port)],
                                   initSize: 1, minSize: 1, maxSize: 2,
                                   commandTimeout: Some(250 * Duration.millisecond),
                                   checkOnBorrowing: false)
        @Assert(Some("L"), pool.get("k"))
        pool.close()
        master.close()
        deadReplica.close()
        liveReplica.close()
    }

    /** 规格「主从并发度」：从池懒建（初始零连接）；并发读后只为实际访问的从节点建池，连接数 ≤ M×(1+从节点数)。 */
    @TestCase
    public func concurrentReadsLazilyBuildReplicaWithinBudget(): Unit {
        let master = serve("M", "M")
        let replica = serve("R", "R")
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", master.port),
                                   [EndpointConfig("127.0.0.1", replica.port)],
                                   initSize: 0, minSize: 0, maxSize: 2,
                                   commandTimeout: Some(2 * Duration.second),
                                   checkOnBorrowing: false)
        @Assert(0, master.accepted.load())
        @Assert(0, replica.accepted.load())
        let done = AtomicInt64(0)
        let failures = AtomicInt64(0)
        for (_ in 0..4) {
            spawn {
                for (_ in 0..3) {
                    try {
                        if (pool.get("k") != Some("R")) {
                            failures.fetchAdd(1)
                        }
                    } catch (e: Exception) {
                        failures.fetchAdd(1)
                    }
                }
                done.fetchAdd(1)
            }
        }
        for (_ in 0..400) {
            if (done.load() == 4) {
                break
            }
            sleep(10 * Duration.millisecond)
        }
        @Assert(4, done.load())
        @Assert(0, failures.load())
        @Assert(0, master.accepted.load())
        @Assert(true, replica.accepted.load() >= 1 && replica.accepted.load() <= 2)
        @Assert(true, master.accepted.load() + replica.accepted.load() <= 2 * 2)
        pool.close()
        master.close()
        replica.close()
    }
}
