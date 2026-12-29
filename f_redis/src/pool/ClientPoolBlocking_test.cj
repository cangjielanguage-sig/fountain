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

import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig}
import fountain::f_redis.client.SingleClient
import fountain::f_redis.exception.{ConnectionException, PoolExhaustedException}
import std.collection.ArrayList
import std.sync.*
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
        if (command == "WAIT") {
            return ":0\r\n"
        }
        if (command == "XREAD") {
            return "%0\r\n"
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
        try {
            @Assert(0, fake.accepted.load())
            let (node, c) = p.borrowBlocking()
            @Assert(true, fake.accepted.load() >= 1)
            p.releaseBlocking(node, c)
        } finally {
            p.close()
            fake.close()
        }
    }

    @TestCase
    public func blockIngPoolRejectsAfterClose(): Unit {
        let fake = TestFakeRedis(handler)
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false)
        try {
            p.close()
            var thrown = false
            try {
                p.borrowBlocking()
            } catch (e: Exception) {
                thrown = true
            }
            @Assert(true, thrown)
        } finally {
            p.close()
            fake.close()
        }
    }

    /** 新增阻塞命令（WAIT/XREAD 带 block）走独立阻塞池：普通池被占满时仍可立即执行。 */
    @TestCase
    public func additionalBlockingCommandsUseDedicatedPool(): Unit {
        let fake = TestFakeRedis(handler)
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 1, borrowTimeout: 300 * Duration.millisecond,
                                   commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false)
        try {
            // 占满普通池唯一连接
            let held = p.borrowRaw()
            @Assert(0, p.wait(0, 1 * Duration.millisecond))
            let stream = ArrayList<String>()
            stream.add("s")
            let xs = ArrayList<String>()
            xs.add("0")
            let empty = p.xread(stream.toArray(), xs.toArray(), blockMilliseconds: Some(1))
            @Assert(true, empty.isNone())
            p.releaseClient(held)
        } finally {
            p.close()
            fake.close()
        }
    }

    /** 正常返回归还后复用；死连接在下次借出时销毁重建；容量满时快速失败（背压）。 */
    @TestCase
    public func blockingReturnReuseDeadReplacementAndCapacity(): Unit {
        let fake = TestFakeRedis(handler)
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false)
        try {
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
        } finally {
            p.close()
            fake.close()
        }
    }

    /** 规格：归还前检查默认对普通池关闭、对阻塞池开启（归还时 PING 一次）。 */
    @TestCase
    public func blockingPoolChecksHealthOnReturn(): Unit {
        let pings = AtomicInt64(0)
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                pings.fetchAdd(1)
                "+PONG\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false)
        try {
            let (node, c) = p.borrowBlocking()
            let before = pings.load()
            p.releaseBlocking(node, c)
            for (_ in 0..50) {
                if (pings.load() > before) {
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert(true, pings.load() > before)
        } finally {
            p.close()
            fake.close()
        }
    }

    /** 规格「超时不归还」：阻塞命令读超时后连接判死并经失败归还销毁，下次借出重建。 */
    @TestCase
    public func blockingTimeoutDiscardsConnection(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "BLPOP") { "" }   // 不回包 → 读超时
            else { "+OK\r\n" }
        })
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(150 * Duration.millisecond),
                                   checkOnBorrowing: false)
        try {
            let (node, c) = p.borrowBlocking()
            var timedOut = false
            try {
                let _v = c.blpop(["l"], 1 * Duration.millisecond)
            } catch (e: Exception) {
                timedOut = true
            }
            @Assert(true, timedOut)
            p.releaseBlockingAfterFailure(node, c)
            @Assert(true, c.isClosed())
            let (node2, c2) = p.borrowBlocking()
            @Assert(node, node2)
            @Assert(true, fake.accepted.load() >= 2)
            p.releaseBlocking(node2, c2)
        } finally {
            p.close()
            fake.close()
        }
    }

    @TestCase
    public func customBlockingCapacityAndBorrowTimeoutApply(): Unit {
        let fake = TestFakeRedis(handler)
        let blocking = BlockingPoolOptions(maxSize: 2, borrowTimeout: 200 * Duration.millisecond,
                                           checkOnBorrowing: false, checkOnReturning: false)
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false, blocking: blocking)
        try {
            let (n1, c1) = p.borrowBlocking()
            let (n2, c2) = p.borrowBlocking()
            @Assert(n1, n2)
            var message = ""
            var rejected = false
            let start = MonoTime.now()
            try {
                p.borrowBlocking()
            } catch (e: PoolExhaustedException) {
                rejected = true
                message = e.message
            }
            let elapsed = MonoTime.now() - start
            @Assert(true, rejected)
            @Assert(true, message.contains("max 2"))
            @Assert(true, message.contains("200ms"))
            @Assert(true, elapsed >= 150 * Duration.millisecond)
            p.releaseBlocking(n1, c1)
            p.releaseBlocking(n2, c2)
        } finally {
            p.close()
            fake.close()
        }
    }

    @TestCase
    public func customBlockingCommandTimeoutOverridesRegularTimeout(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "BLPOP") { "" }
            else { "+OK\r\n" }
        })
        let blocking = BlockingPoolOptions(commandTimeout: Some(120 * Duration.millisecond),
                                           checkOnBorrowing: false, checkOnReturning: false)
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(5 * Duration.second),
                                   checkOnBorrowing: false, blocking: blocking)
        try {
            let (node, c) = p.borrowBlocking()
            var timedOut = false
            let start = MonoTime.now()
            try {
                let _v = c.blpop(["l"], 5 * Duration.second)
            } catch (e: Exception) {
                timedOut = true
            }
            let elapsed = MonoTime.now() - start
            @Assert(true, timedOut)
            @Assert(true, elapsed < 2 * Duration.second)
            p.releaseBlockingAfterFailure(node, c)
        } finally {
            p.close()
            fake.close()
        }
    }

    @TestCase
    public func blockingCommandTimeoutInheritsRegularPoolTimeout(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "BLPOP") { "" }
            else { "+OK\r\n" }
        })
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(120 * Duration.millisecond),
                                   checkOnBorrowing: false)
        try {
            let (node, c) = p.borrowBlocking()
            var timedOut = false
            let start = MonoTime.now()
            try {
                let _v = c.blpop(["l"], 5 * Duration.second)
            } catch (e: Exception) {
                timedOut = true
            }
            let elapsed = MonoTime.now() - start
            @Assert(true, timedOut)
            @Assert(true, elapsed < 2 * Duration.second)
            p.releaseBlockingAfterFailure(node, c)
        } finally {
            p.close()
            fake.close()
        }
    }

    @TestCase
    public func customBlockingCheckOnReturningFalseSkipsReturnPing(): Unit {
        let pings = AtomicInt64(0)
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") {
                pings.fetchAdd(1)
                "+PONG\r\n"
            } else { "+OK\r\n" }
        })
        let blocking = BlockingPoolOptions(checkOnCreation: false, checkOnBorrowing: false,
                                           checkOnReturning: false)
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false, blocking: blocking)
        try {
            let (node, c) = p.borrowBlocking()
            let before = pings.load()
            p.releaseBlocking(node, c)
            sleep(50 * Duration.millisecond)
            @Assert(before, pings.load())
        } finally {
            p.close()
            fake.close()
        }
    }

    /** 规格「检查失败」：归还前 PING 失败销毁连接，但本次命令结果照常返回，池由容量重建。 */
    @TestCase
    public func returnCheckFailureDestroysConnectionAndKeepsResult(): Unit {
        let failPing = AtomicBool(false)
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") {
                if (failPing.load()) { "" } else { "+PONG\r\n" }
            } else if (c == "GET") { "$2\r\nok\r\n" }
            else { "+OK\r\n" }
        })
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 4, commandTimeout: Some(150 * Duration.millisecond),
                                   checkOnBorrowing: false)
        try {
            let (node, c) = p.borrowBlocking()
            let v = c.get("k")
            // 本次命令结果在归还检查之前已取得，不受检查失败影响
            @Assert(Some("ok"), v)
            failPing.store(true)
            p.releaseBlocking(node, c)
            @Assert(true, c.isClosed())
            failPing.store(false)
            let (node2, c2) = p.borrowBlocking()
            @Assert(true, fake.accepted.load() >= 2)
            p.releaseBlocking(node2, c2)
        } finally {
            p.close()
            fake.close()
        }
    }
}
