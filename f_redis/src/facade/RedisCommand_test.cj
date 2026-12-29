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
import fountain::f_config.Config
import fountain::f_redis.cluster.ClusterClient
import fountain::f_redis.config.RedisConfig
import fountain::f_redis.exception.{PoolExhaustedException, RedisErrorException}
import fountain::f_redis.pool.{ClientPool, MultiPool, TestFakeRedis}
import fountain::f_redis.sentinel.SentinelClient

private let redisCommandKeys: Array<String> = [
    RedisConfig.redisMode, RedisConfig.redisHost, RedisConfig.redisAuth, RedisConfig.redisUser,
    RedisConfig.redisMasterName, RedisConfig.redisDb, RedisConfig.redisClientName,
    RedisConfig.redisConnectTimeout, RedisConfig.redisKickUnavailable,
    RedisConfig.redisPeriodicRefreshInterval, RedisConfig.redisDebounceWindow,
    RedisConfig.redisRegularInitSize, RedisConfig.redisRegularMinSize, RedisConfig.redisRegularMaxSize,
    RedisConfig.redisRegularBorrowTimeout, RedisConfig.redisRegularCommandTimeout,
    RedisConfig.redisRegularCheckOnCreation, RedisConfig.redisRegularCheckOnBorrowing,
    RedisConfig.redisRegularCheckOnReturning,
    RedisConfig.redisBlockingInitSize, RedisConfig.redisBlockingMinSize, RedisConfig.redisBlockingMaxSize,
    RedisConfig.redisBlockingBorrowTimeout, RedisConfig.redisBlockingCommandTimeout,
    RedisConfig.redisBlockingCheckOnCreation, RedisConfig.redisBlockingCheckOnBorrowing,
    RedisConfig.redisBlockingCheckOnReturning
]

private func withCleanCommandConfig(body: () -> Unit): Unit {
    let saved = ArrayList<?String>()
    for (k in redisCommandKeys) {
        saved.add(Config.getString(k))
    }
    for (k in redisCommandKeys) {
        Config.remove(k)
    }
    try {
        body()
    } finally {
        for (i in 0..redisCommandKeys.size) {
            let k = redisCommandKeys[i]
            match (saved[i]) {
                case Some(v) => Config.set([(k, v)])
                case None => Config.remove(k)
            }
        }
    }
}

private func tagNode(tag: String): TestFakeRedis {
    return TestFakeRedis({ c: String, _: ArrayList<String> =>
        if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
        else if (c == "PING") { "+PONG\r\n" }
        else if (c == "GET") { "$" + tag.size.toString() + "\r\n" + tag + "\r\n" }
        else { "+OK\r\n" }
    })
}

private class CaptureNode {
    var port: UInt16 = 0
    var helloArgs = ""
    var selectedDb = ""

    func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            helloArgs = String.join(args.toArray(), delimiter: " ")
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "SELECT") {
            if (args.size > 1) {
                selectedDb = args[1]
            }
            return "+OK\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "GET") {
            return "$2\r\nok\r\n"
        }
        return "+OK\r\n"
    }
}

@Test
public class RedisCommand_test {
    @TestCase
    public func defaultConfigCreatesSingleNodeClient(): Unit {
        withCleanCommandConfig({ =>
            let cmd = Redis.command
            var isSingle = false
            if (let cp: ClientPool <- cmd) {
                isSingle = true
            }
            @Assert(true, isSingle)
            cmd.close()
        })
    }

    @TestCase
    public func sentinelModeRequiresMasterName(): Unit {
        withCleanCommandConfig({ =>
            Config.set([(RedisConfig.redisMode, "sentinel"), (RedisConfig.redisHost, "127.0.0.1:6379")])
            var message = ""
            var rejected = false
            try {
                let _cmd = Redis.command
            } catch (e: RedisErrorException) {
                rejected = true
                message = e.message
            }
            @Assert(true, rejected)
            @Assert(true, message.contains("redisMasterName"))
        })
    }

    @TestCase
    public func eachAccessBuildsFreshClientAndUsesLatestConfig(): Unit {
        withCleanCommandConfig({ =>
            let a = tagNode("A")
            let b = tagNode("B")
            Config.set([
                (RedisConfig.redisHost, "127.0.0.1:" + a.port.toString()),
                (RedisConfig.redisRegularInitSize, "0"),
                (RedisConfig.redisRegularMinSize, "0"),
                (RedisConfig.redisRegularMaxSize, "2"),
                (RedisConfig.redisRegularCommandTimeout, "1s")
            ])
            let c1 = Redis.command
            let c2 = Redis.command
            try {
                @Assert(Some("A"), c1.get("k"))
                c1.close()
                // c1 已关闭仍能用，说明 c2 不共享其连接/池
                @Assert(Some("A"), c2.get("k"))
                Config.set([(RedisConfig.redisHost, "127.0.0.1:" + b.port.toString())])
                let c3 = Redis.command
                try {
                    @Assert(Some("B"), c3.get("k"))
                    // c2 仍按旧配置连接 A
                    @Assert(Some("A"), c2.get("k"))
                } finally {
                    c3.close()
                }
            } finally {
                c2.close()
                c1.close()
                a.close()
                b.close()
            }
        })
    }

    @TestCase
    public func multiModeCreatesMultiPoolUsingAllHosts(): Unit {
        withCleanCommandConfig({ =>
            let a = tagNode("A")
            let b = tagNode("B")
            Config.set([
                (RedisConfig.redisMode, "multi"),
                (RedisConfig.redisHost, "127.0.0.1:" + a.port.toString() + ",127.0.0.1:" + b.port.toString()),
                (RedisConfig.redisRegularInitSize, "0"),
                (RedisConfig.redisRegularMinSize, "0"),
                (RedisConfig.redisRegularMaxSize, "2"),
                (RedisConfig.redisRegularCommandTimeout, "1s")
            ])
            let cmd = Redis.command
            try {
                var isMulti = false
                if (let mp: MultiPool <- cmd) {
                    isMulti = true
                }
                @Assert(true, isMulti)
                var sawA = false
                var sawB = false
                for (i in 0..100) {
                    match (cmd.get("k" + i.toString())) {
                        case Some(v) =>
                            if (v == "A") { sawA = true }
                            if (v == "B") { sawB = true }
                        case None => ()
                    }
                    if (sawA && sawB) {
                        break
                    }
                }
                @Assert(true, sawA)
                @Assert(true, sawB)
            } finally {
                cmd.close()
                a.close()
                b.close()
            }
        })
    }

    @TestCase
    public func singleModeUsesFirstHostOnly(): Unit {
        withCleanCommandConfig({ =>
            let a = tagNode("A")
            let b = tagNode("B")
            Config.set([
                (RedisConfig.redisMode, "single"),
                (RedisConfig.redisHost, "127.0.0.1:" + a.port.toString() + ",127.0.0.1:" + b.port.toString()),
                (RedisConfig.redisRegularInitSize, "0"),
                (RedisConfig.redisRegularMinSize, "0"),
                (RedisConfig.redisRegularMaxSize, "2"),
                (RedisConfig.redisRegularCommandTimeout, "1s")
            ])
            let cmd = Redis.command
            try {
                @Assert(Some("A"), cmd.get("k"))
                @Assert(0, b.accepted.load())
            } finally {
                cmd.close()
                a.close()
                b.close()
            }
        })
    }

    @TestCase
    public func sentinelModeUsesMasterNameAndDebounceWindow(): Unit {
        withCleanCommandConfig({ =>
            let data = tagNode("S")
            let sentinelFake = TestFakeRedis({ c: String, a: ArrayList<String> =>
                if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
                else if (c == "PING") { "+PONG\r\n" }
                else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                    let p = data.port.toString()
                    "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
                } else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                    "*0\r\n"
                } else { "+OK\r\n" }
            })
            Config.set([
                (RedisConfig.redisMode, "sentinel"),
                (RedisConfig.redisHost, "127.0.0.1:" + sentinelFake.port.toString()),
                (RedisConfig.redisMasterName, "mymaster"),
                (RedisConfig.redisPeriodicRefreshInterval, "75ms"),
                (RedisConfig.redisDebounceWindow, "0s"),
                (RedisConfig.redisRegularInitSize, "0"),
                (RedisConfig.redisRegularMinSize, "0"),
                (RedisConfig.redisRegularMaxSize, "2"),
                (RedisConfig.redisRegularCommandTimeout, "1s"),
                (RedisConfig.redisRegularCheckOnBorrowing, "false")
            ])
            let cmd = Redis.command
            try {
                var client: ?SentinelClient = None
                if (let sc: SentinelClient <- cmd) {
                    client = Some(sc)
                }
                @Assert(true, client.isSome())
                let sc = client.getOrThrow()
                @Assert(75 * Duration.millisecond, sc.periodicRefreshInterval)
                @Assert(Some("S"), sc.get("k"))
                let afterBuild = data.accepted.load()
                sc.refreshShard()
                @Assert(true, data.accepted.load() > afterBuild)
            } finally {
                cmd.close()
                sentinelFake.close()
                data.close()
            }
        })
    }

    @TestCase
    public func clusterModeUsesAllSeedsAndPeriodicRefreshInterval(): Unit {
        withCleanCommandConfig({ =>
            let clusterCalls = AtomicInt64(0)
            let portBox = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
            let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
                if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
                else if (c == "PING") { "+PONG\r\n" }
                else if (c == "GET") { "$2\r\nok\r\n" }
                else if (c == "CLUSTER") {
                    clusterCalls.fetchAdd(1)
                    let p = portBox.load().value.toString()
                    "*1\r\n*3\r\n:0\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" +
                        p.size.toString() + "\r\n" + p + "\r\n$5\r\nid-a1\r\n"
                } else { "+OK\r\n" }
            })
            portBox.store(Box<UInt16>(fake.port))
            Config.set([
                (RedisConfig.redisMode, "cluster"),
                (RedisConfig.redisHost, "127.0.0.1:" + fake.port.toString()),
                (RedisConfig.redisPeriodicRefreshInterval, "50ms"),
                (RedisConfig.redisRegularInitSize, "0"),
                (RedisConfig.redisRegularMinSize, "0"),
                (RedisConfig.redisRegularMaxSize, "2"),
                (RedisConfig.redisRegularCommandTimeout, "1s"),
                (RedisConfig.redisRegularCheckOnBorrowing, "false")
            ])
            let cmd = Redis.command
            try {
                var isCluster = false
                if (let cc: ClusterClient <- cmd) {
                    isCluster = true
                }
                @Assert(true, isCluster)
                @Assert(1, clusterCalls.load())
                sleep(80 * Duration.millisecond)
                @Assert(Some("ok"), cmd.get("foo"))
                @Assert(true, clusterCalls.load() >= 2)
            } finally {
                cmd.close()
                fake.close()
            }
        })
    }

    @TestCase
    public func authDbClientNameAndConnectTimeoutAreForwarded(): Unit {
        withCleanCommandConfig({ =>
            let node = CaptureNode()
            let fake = TestFakeRedis({ c: String, a: ArrayList<String> => node.handle(c, a) })
            node.port = fake.port
            Config.set([
                (RedisConfig.redisHost, "127.0.0.1:" + fake.port.toString()),
                (RedisConfig.redisUser, "user-x"),
                (RedisConfig.redisAuth, "pass-x"),
                (RedisConfig.redisDb, "3"),
                (RedisConfig.redisClientName, "client-x"),
                (RedisConfig.redisConnectTimeout, "200ms"),
                (RedisConfig.redisRegularInitSize, "0"),
                (RedisConfig.redisRegularMinSize, "0"),
                (RedisConfig.redisRegularMaxSize, "1"),
                (RedisConfig.redisRegularCommandTimeout, "1s"),
                (RedisConfig.redisRegularCheckOnBorrowing, "false")
            ])
            let cmd = Redis.command
            try {
                @Assert(Some("ok"), cmd.get("k"))
                @Assert(true, node.helloArgs.contains("AUTH"))
                @Assert(true, node.helloArgs.contains("user-x"))
                @Assert(true, node.helloArgs.contains("pass-x"))
                @Assert(true, node.helloArgs.contains("SETNAME"))
                @Assert(true, node.helloArgs.contains("client-x"))
                @Assert("3", node.selectedDb)
            } finally {
                cmd.close()
                fake.close()
            }
        })
    }

    @TestCase
    public func connectTimeoutIsAppliedFromConfig(): Unit {
        withCleanCommandConfig({ =>
            let silent = TestFakeRedis({ _c: String, _a: ArrayList<String> => "" })
            Config.set([
                (RedisConfig.redisHost, "127.0.0.1:" + silent.port.toString()),
                (RedisConfig.redisConnectTimeout, "150ms"),
                (RedisConfig.redisRegularInitSize, "0"),
                (RedisConfig.redisRegularMinSize, "0"),
                (RedisConfig.redisRegularMaxSize, "1"),
                (RedisConfig.redisRegularCommandTimeout, "1s"),
                (RedisConfig.redisRegularBorrowTimeout, "500ms"),
                (RedisConfig.redisRegularCheckOnBorrowing, "false")
            ])
            let cmd = Redis.command
            try {
                var failed = false
                let start = MonoTime.now()
                try {
                    let _v = cmd.get("k")
                } catch (e: Exception) {
                    failed = true
                }
                let elapsed = MonoTime.now() - start
                @Assert(true, failed)
                @Assert(true, elapsed < 1500 * Duration.millisecond)
                @Assert(true, silent.accepted.load() >= 2)
            } finally {
                cmd.close()
                silent.close()
            }
        })
    }

    @TestCase
    public func regularAndBlockingPoolOptionsAreDrivenByConfig(): Unit {
        withCleanCommandConfig({ =>
            let fake = tagNode("P")
            Config.set([
                (RedisConfig.redisHost, "127.0.0.1:" + fake.port.toString()),
                (RedisConfig.redisRegularInitSize, "0"),
                (RedisConfig.redisRegularMinSize, "0"),
                (RedisConfig.redisRegularMaxSize, "1"),
                (RedisConfig.redisRegularBorrowTimeout, "50ms"),
                (RedisConfig.redisRegularCommandTimeout, "1s"),
                (RedisConfig.redisRegularCheckOnBorrowing, "false"),
                (RedisConfig.redisBlockingMaxSize, "1"),
                (RedisConfig.redisBlockingBorrowTimeout, "50ms"),
                (RedisConfig.redisBlockingCommandTimeout, "1s"),
                (RedisConfig.redisBlockingCheckOnBorrowing, "false"),
                (RedisConfig.redisBlockingCheckOnReturning, "false")
            ])
            let cmd = Redis.command
            var pool: ?ClientPool = None
            if (let cp: ClientPool <- cmd) {
                pool = Some(cp)
            }
            @Assert(true, pool.isSome())
            let cp = pool.getOrThrow()
            try {
                // 普通池 maxSize=1：占满后第二次借出在 50ms 内失败
                let held = cp.borrowRaw()
                var regularRejected = false
                let regularStart = MonoTime.now()
                try {
                    cp.borrowRaw()
                } catch (e: PoolExhaustedException) {
                    regularRejected = true
                }
                @Assert(true, regularRejected)
                @Assert(true, MonoTime.now() - regularStart < 1 * Duration.second)
                cp.releaseClient(held)

                // 阻塞池 maxSize=1、borrowTimeout=50ms：配置值进入耗尽消息
                let (node, client) = cp.borrowBlocking()
                var message = ""
                var blockingRejected = false
                try {
                    cp.borrowBlocking()
                } catch (e: PoolExhaustedException) {
                    blockingRejected = true
                    message = e.message
                }
                @Assert(true, blockingRejected)
                @Assert(true, message.contains("max 1"))
                @Assert(true, message.contains("50ms"))
                cp.releaseBlocking(node, client)
            } finally {
                cmd.close()
                fake.close()
            }
        })
    }
}
