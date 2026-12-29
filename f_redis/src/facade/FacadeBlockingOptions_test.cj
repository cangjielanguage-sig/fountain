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

import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_redis.client.SingleClient
import fountain::f_redis.command.Command
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig}
import fountain::f_redis.exception.PoolExhaustedException
import fountain::f_redis.pool.{ClientPool, TestFakeRedis}
import fountain::f_redis.sentinel.SentinelClient

private func defaultExtra(_: String, _: ArrayList<String>): ?String {
    return None<String>
}

private func probeHandler(entered: AtomicBool, release: AtomicBool,
                          extra: (String, ArrayList<String>) -> ?String): (String, ArrayList<String>) -> String {
    return { c: String, a: ArrayList<String> =>
        match (extra(c, a)) {
            case Some(reply) => reply
            case None =>
                if (c == "HELLO") {
                    "%1\r\n+proto\r\n:3\r\n"
                } else if (c == "PING") {
                    "+PONG\r\n"
                } else if (c == "GET") {
                    "$2\r\nok\r\n"
                } else if (c == "BLPOP") {
                    entered.store(true)
                    while (!release.load()) {
                        sleep(10 * Duration.millisecond)
                    }
                    "*-1\r\n"
                } else {
                    "+OK\r\n"
                }
        }
    }
}

private func customBlockingOptions(): BlockingPoolOptions {
    return BlockingPoolOptions(maxSize: 1, borrowTimeout: 50 * Duration.millisecond,
                               commandTimeout: Some(1 * Duration.second),
                               checkOnBorrowing: false, checkOnReturning: false)
}

private func expectBlockingExhausted(cmd: Command, entered: AtomicBool, release: AtomicBool,
                                     maxText: String, waitText: String): Unit {
    entered.store(false)
    release.store(false)
    let done = AtomicBool(false)
    spawn {
        try {
            let _v = cmd.blpop(["l"], 5 * Duration.second)
        } catch (e: Exception) {}
        done.store(true)
    }
    for (_ in 0..200) {
        if (entered.load()) {
            break
        }
        sleep(5 * Duration.millisecond)
    }
    @Assert(true, entered.load())
    var message = ""
    var rejected = false
    try {
        let _v = cmd.blpop(["l"], 5 * Duration.second)
    } catch (e: PoolExhaustedException) {
        rejected = true
        message = e.message
    }
    @Assert(true, rejected)
    @Assert(true, message.contains(maxText))
    @Assert(true, message.contains(waitText))
    release.store(true)
    for (_ in 0..200) {
        if (done.load()) {
            break
        }
        sleep(5 * Duration.millisecond)
    }
    @Assert(true, done.load())
}

@Test
public class FacadeBlockingOptions_test {
    @TestCase
    public func defaultBlockingOptionsUnchanged(): Unit {
        let fake = TestFakeRedis(probeHandler(AtomicBool(false), AtomicBool(true), defaultExtra))
        let cfg = EndpointConfig("127.0.0.1", fake.port, connectTimeout: 300 * Duration.millisecond)
        let cmd = Redis.single(cfg, initSize: 0, minSize: 0, maxSize: 2,
                               commandTimeout: Some(1 * Duration.second),
                               checkOnBorrowing: false)
        var castPool: ?ClientPool = None
        if (let pool: ClientPool <- cmd) {
            castPool = Some(pool)
        }
        @Assert(true, castPool.isSome())
        let pool = castPool.getOrThrow()
        let held = ArrayList<(String, SingleClient)>()
        try {
            for (_ in 0..4) {
                held.add(pool.borrowBlocking())
            }
            var message = ""
            var rejected = false
            try {
                pool.borrowBlocking()
            } catch (e: PoolExhaustedException) {
                rejected = true
                message = e.message
            }
            @Assert(true, rejected)
            @Assert(true, message.contains("max 4"))
            @Assert(true, message.contains("100ms"))
        } finally {
            for ((node, client) in held) {
                pool.releaseBlocking(node, client)
            }
            cmd.close()
            fake.close()
        }
    }

    @TestCase
    public func singleAndMasterSlaveForwardCustomBlockingOptions(): Unit {
        let entered1 = AtomicBool(false)
        let release1 = AtomicBool(false)
        let fake1 = TestFakeRedis(probeHandler(entered1, release1, defaultExtra))
        let cfg1 = EndpointConfig("127.0.0.1", fake1.port, connectTimeout: 300 * Duration.millisecond)
        let single = Redis.single(cfg1, initSize: 0, minSize: 0, maxSize: 2,
                                  commandTimeout: Some(1 * Duration.second),
                                  checkOnBorrowing: false, blocking: customBlockingOptions())
        try {
            expectBlockingExhausted(single, entered1, release1, "max 1", "50ms")
        } finally {
            single.close()
            fake1.close()
        }

        let entered2 = AtomicBool(false)
        let release2 = AtomicBool(false)
        let fake2 = TestFakeRedis(probeHandler(entered2, release2, defaultExtra))
        let cfg2 = EndpointConfig("127.0.0.1", fake2.port, connectTimeout: 300 * Duration.millisecond)
        let ms = Redis.masterSlave(cfg2, initSize: 0, minSize: 0, maxSize: 2,
                                   commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false, blocking: customBlockingOptions())
        try {
            expectBlockingExhausted(ms, entered2, release2, "max 1", "50ms")
        } finally {
            ms.close()
            fake2.close()
        }
    }

    @TestCase
    public func multiAndMultiMasterSlaveForwardCustomBlockingOptions(): Unit {
        let entered1 = AtomicBool(false)
        let release1 = AtomicBool(false)
        let fakeA = TestFakeRedis(probeHandler(entered1, release1, defaultExtra))
        let fakeB = TestFakeRedis(probeHandler(entered1, release1, defaultExtra))
        let a = EndpointConfig("127.0.0.1", fakeA.port, connectTimeout: 300 * Duration.millisecond)
        let b = EndpointConfig("127.0.0.1", fakeB.port, connectTimeout: 300 * Duration.millisecond)
        let mp = Redis.multi([a, b], initSize: 0, minSize: 0, maxSize: 2,
                             commandTimeout: Some(1 * Duration.second),
                             checkOnBorrowing: false, blocking: customBlockingOptions())
        try {
            expectBlockingExhausted(mp, entered1, release1, "max 1", "50ms")
        } finally {
            mp.close()
            fakeA.close()
            fakeB.close()
        }

        let entered2 = AtomicBool(false)
        let release2 = AtomicBool(false)
        let fakeC = TestFakeRedis(probeHandler(entered2, release2, defaultExtra))
        let fakeD = TestFakeRedis(probeHandler(entered2, release2, defaultExtra))
        let c = EndpointConfig("127.0.0.1", fakeC.port, connectTimeout: 300 * Duration.millisecond)
        let d = EndpointConfig("127.0.0.1", fakeD.port, connectTimeout: 300 * Duration.millisecond)
        let mms = Redis.multiMasterSlave([MasterSlaves(c), MasterSlaves(d)],
                                         initSize: 0, minSize: 0, maxSize: 2,
                                         commandTimeout: Some(1 * Duration.second),
                                         checkOnBorrowing: false, blocking: customBlockingOptions())
        try {
            expectBlockingExhausted(mms, entered2, release2, "max 1", "50ms")
        } finally {
            mms.close()
            fakeC.close()
            fakeD.close()
        }
    }

    @TestCase
    public func sentinelFactoriesForwardCustomBlockingOptions(): Unit {
        let entered1 = AtomicBool(false)
        let release1 = AtomicBool(false)
        let data1 = TestFakeRedis(probeHandler(entered1, release1, defaultExtra))
        let staticClient = Redis.sentinel([MasterSlaves(EndpointConfig("127.0.0.1", data1.port))],
                                          commandTimeout: Some(1 * Duration.second),
                                          initSize: 0, minSize: 0, maxSize: 2,
                                          checkOnBorrowing: false, blocking: customBlockingOptions())
        try {
            expectBlockingExhausted(staticClient, entered1, release1, "max 1", "50ms")
        } finally {
            staticClient.close()
            data1.close()
        }

        let entered2 = AtomicBool(false)
        let release2 = AtomicBool(false)
        let data2 = TestFakeRedis(probeHandler(entered2, release2, defaultExtra))
        let sentinelFake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                let p = data2.port.toString()
                "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                "*0\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let dynamicClient = Redis.sentinel(EndpointConfig("127.0.0.1", sentinelFake.port), "mymaster",
                                           commandTimeout: Some(1 * Duration.second),
                                           initSize: 0, minSize: 0, maxSize: 2,
                                           checkOnBorrowing: false, blocking: customBlockingOptions())
        try {
            expectBlockingExhausted(dynamicClient, entered2, release2, "max 1", "50ms")
        } finally {
            dynamicClient.close()
            sentinelFake.close()
            data2.close()
        }
    }

    @TestCase
    public func clusterFactoryForwardsCustomBlockingOptions(): Unit {
        let entered = AtomicBool(false)
        let release = AtomicBool(false)
        let portBox = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let extra = { c: String, _: ArrayList<String> =>
            if (c == "CLUSTER") {
                let p = portBox.load().value.toString()
                Some("*1\r\n*3\r\n:0\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" +
                     p.size.toString() + "\r\n" + p + "\r\n$5\r\nid-a1\r\n")
            } else {
                None<String>
            }
        }
        let fake = TestFakeRedis(probeHandler(entered, release, extra))
        portBox.store(Box<UInt16>(fake.port))
        let client = Redis.cluster([EndpointConfig("127.0.0.1", fake.port)],
                                   commandTimeout: Some(1 * Duration.second),
                                   initSize: 0, minSize: 0, maxSize: 2,
                                   checkOnBorrowing: false, blocking: customBlockingOptions())
        try {
            expectBlockingExhausted(client, entered, release, "max 1", "50ms")
        } finally {
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func sentinelDebounceWindowForwarded(): Unit {
        let data = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$2\r\nok\r\n" }
            else { "+OK\r\n" }
        })
        let sentinelFake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                let p = data.port.toString()
                "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                "*0\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let fast = Redis.sentinel(EndpointConfig("127.0.0.1", sentinelFake.port), "mymaster",
                                  commandTimeout: Some(1 * Duration.second),
                                  debounceWindow: Duration.Zero,
                                  initSize: 0, minSize: 0, maxSize: 2,
                                  checkOnBorrowing: false)
        try {
            @Assert(Some("ok"), fast.get("k"))
            let afterBuild = data.accepted.load()
            fast.refreshShard()
            @Assert(true, data.accepted.load() > afterBuild)
        } finally {
            fast.close()
        }
        let defaulted = Redis.sentinel(EndpointConfig("127.0.0.1", sentinelFake.port), "mymaster",
                                       commandTimeout: Some(1 * Duration.second),
                                       initSize: 0, minSize: 0, maxSize: 2,
                                       checkOnBorrowing: false)
        try {
            @Assert(Some("ok"), defaulted.get("k"))
            let afterBuild = data.accepted.load()
            defaulted.refreshShard()
            @Assert(afterBuild, data.accepted.load())
        } finally {
            defaulted.close()
            sentinelFake.close()
            data.close()
        }
    }

    @TestCase
    public func clusterPeriodicRefreshIntervalForwarded(): Unit {
        let fastCalls = AtomicInt64(0)
        let portBox = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fastFake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$2\r\nok\r\n" }
            else if (c == "CLUSTER") {
                fastCalls.fetchAdd(1)
                let p = portBox.load().value.toString()
                "*1\r\n*3\r\n:0\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" +
                    p.size.toString() + "\r\n" + p + "\r\n$5\r\nid-a1\r\n"
            } else { "+OK\r\n" }
        })
        portBox.store(Box<UInt16>(fastFake.port))
        let fast = Redis.cluster([EndpointConfig("127.0.0.1", fastFake.port)],
                                 commandTimeout: Some(1 * Duration.second),
                                 periodicRefreshInterval: Some(50 * Duration.millisecond),
                                 initSize: 0, minSize: 0, maxSize: 2, checkOnBorrowing: false)
        try {
            @Assert(1, fastCalls.load())
            sleep(80 * Duration.millisecond)
            @Assert(Some("ok"), fast.get("foo"))
            @Assert(true, fastCalls.load() >= 2)
        } finally {
            fast.close()
            fastFake.close()
        }

        let defaultCalls = AtomicInt64(0)
        let defaultPortBox = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let defaultFake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$2\r\nok\r\n" }
            else if (c == "CLUSTER") {
                defaultCalls.fetchAdd(1)
                let p = defaultPortBox.load().value.toString()
                "*1\r\n*3\r\n:0\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" +
                    p.size.toString() + "\r\n" + p + "\r\n$5\r\nid-a1\r\n"
            } else { "+OK\r\n" }
        })
        defaultPortBox.store(Box<UInt16>(defaultFake.port))
        let defaulted = Redis.cluster([EndpointConfig("127.0.0.1", defaultFake.port)],
                                      commandTimeout: Some(1 * Duration.second),
                                      initSize: 0, minSize: 0, maxSize: 2, checkOnBorrowing: false)
        try {
            @Assert(1, defaultCalls.load())
            sleep(80 * Duration.millisecond)
            @Assert(Some("ok"), defaulted.get("foo"))
            @Assert(1, defaultCalls.load())
        } finally {
            defaulted.close()
            defaultFake.close()
        }
    }
}
