package fountain::f_redis.sentinel

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{RedisErrorException, UnavailableNodeException}
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

private class Script {
    var port: UInt16 = 0
    var withReplica = false
    var masterPort: UInt16 = 0
    var replicaPort: UInt16 = 7001

    func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "GET") {
            return "$2\r\nok\r\n"
        }
        if (command == "SENTINEL" && args.size > 1) {
            if (args[1] == "GET-MASTER-ADDR-BY-NAME") {
                let p = (if (masterPort == 0) { port } else { masterPort }).toString()
                return "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
            }
            if (args[1] == "REPLICAS") {
                if (!withReplica) {
                    return "*0\r\n"
                }
                let rp = replicaPort.toString()
                return "*1\r\n*4\r\n$2\r\nip\r\n$9\r\n127.0.0.1\r\n$4\r\nport\r\n$" + rp.size.toString() + "\r\n" + rp + "\r\n"
            }
            return "*0\r\n"
        }
        return "-ERR unknown\r\n"
    }
}

@Test
public class SentinelClient_test {
    private func start(withReplica: Bool): (SentinelClient, TestFakeRedis) {
        let sc = Script()
        sc.withReplica = withReplica
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> => sc.handle(c, a) })
        sc.port = fake.port
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port), "mymaster")
        return (client, fake)
    }

    @TestCase
    public func masterAddressIsParsed(): Unit {
        let (client, fake) = start(false)
        let addr = client.masterAddr()
        @Assert("127.0.0.1", addr[0])
        @Assert(fake.port, addr[1])
        client.close()
        fake.close()
    }

    @TestCase
    public func replicasTakeIpAndPortFields(): Unit {
        let (client, fake) = start(true)
        let replicas = client.replicas()
        @Assert(1, replicas.size)
        @Assert("127.0.0.1", replicas[0][0])
        @Assert(7001, replicas[0][1])
        client.close()
        fake.close()
    }

    @TestCase
    public func resp3MapReplicaReplyIsParsed(): Unit {
        // 真实 Redis 8 + RESP3：SENTINEL REPLICAS 返回「map 数组」而非扁平数组
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                "*1\r\n%2\r\n$2\r\nip\r\n$9\r\n127.0.0.2\r\n$4\r\nport\r\n$4\r\n7001\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                "*2\r\n$9\r\n127.0.0.1\r\n$4\r\n7000\r\n"
            } else { "*0\r\n" }
        })
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port), "mymaster", timeout: Some(2 * Duration.second))
        let reps = client.replicas()
        @Assert(1, reps.size)
        @Assert("127.0.0.2", reps[0][0])
        @Assert(7001, reps[0][1])
        client.close()
        fake.close()
    }

    @TestCase
    public func emptySentinelListIsNotError(): Unit {
        let (client, fake) = start(false)
        @Assert(0, client.sentinels().size)
        client.close()
        fake.close()
    }

    @TestCase
    public func commandsDelegateToDiscoveredShard(): Unit {
        let (client, fake) = start(false)
        // 一主无从 → ClientPool；懒创建：首次命令才建
        @Assert(Some("ok"), client.get("k"))
        @Assert("PONG", client.ping())
        @Assert(true, fake.accepted.load() >= 2)   // 控制连接 + 数据连接
        client.close()
        fake.close()
    }

    @TestCase
    public func syncMasterSwitchesActiveToPromotedReplica(): Unit {
        let sc0 = Script()
        sc0.withReplica = true
        let fakeS = TestFakeRedis({ c: String, a: ArrayList<String> => sc0.handle(c, a) })
        sc0.port = fakeS.port
        let fakeM1 = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" }
            else if (c == "SET") { "+OK\r\n" } else { "$2\r\nM1\r\n" }
        })
        let fakeM2 = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else if (c == "PING") { "+PONG\r\n" }
            else if (c == "SET") { "+OK\r\n" } else { "$2\r\nM2\r\n" }
        })
        sc0.masterPort = fakeM1.port
        sc0.replicaPort = fakeM2.port
        let sc = SentinelClient(EndpointConfig("127.0.0.1", fakeS.port), "mymaster", timeout: Some(2 * Duration.second))
        // 读分流：无写标记的读走从节点 M2（未切换 active 前）
        @Assert(Some("M2"), sc.get("k"))
        // 写走主 M1；主地址未变：syncMaster 返回 false 不重建
        @Assert(true, sc.set("k", "v"))
        @Assert(false, sc.syncMaster())
        // 从节点被提升为主：切换 active（切到 M2），后续写不再命令 M1
        sc0.masterPort = fakeM2.port
        @Assert(true, sc.syncMaster())
        @Assert(false, sc.syncMaster())
        let m1Before = fakeM1.accepted.load()
        @Assert(true, sc.set("k", "v"))
        @Assert(m1Before, fakeM1.accepted.load())
        sc.close()
        fakeS.close()
        fakeM1.close()
        fakeM2.close()
    }

    private func deadPort(): UInt16 {
        let tmp = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" } else { "+OK\r\n" }
        })
        let p = tmp.port
        tmp.close()
        sleep(80 * Duration.millisecond)
        return p
    }

    private func sentinelReply(masterPort: UInt16, replicaPorts: Array<UInt16>): (String, ArrayList<String>) -> String {
        return { c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                let p = masterPort.toString()
                "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "REPLICAS") {
                var buf = "*" + replicaPorts.size.toString() + "\r\n"
                for (rp in replicaPorts) {
                    let ps = rp.toString()
                    buf += "*4\r\n$2\r\nip\r\n$9\r\n127.0.0.1\r\n$4\r\nport\r\n$" + ps.size.toString() + "\r\n" + ps + "\r\n"
                }
                buf
            } else {
                "*0\r\n"
            }
        }
    }

    /** T9.4d：主不可达、从可达 → 读降级从节点；写立即 UnavailableNodeException(主地址)；不为不可达主建连接。 */
    @TestCase
    public func masterDownReplicaUpDegradesReadsAndFailsWrites(): Unit {
        let dead = deadPort()
        let replica = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "GET") {
                "$1\r\nR\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let fakeS = TestFakeRedis(sentinelReply(dead, [replica.port]))
        let sc = SentinelClient(EndpointConfig("127.0.0.1", fakeS.port), "mymaster", timeout: Some(1 * Duration.second))
        @Assert(Some("R"), sc.get("k"))
        var failed = false
        try {
            sc.set("k", "v")
        } catch (e: UnavailableNodeException) {
            failed = e.message == ("127.0.0.1:" + dead.toString())
        }
        @Assert(true, failed)
        sc.close()
        fakeS.close()
        replica.close()
    }

    /** T9.4d：主从全不可达 → UnavailableNodeCommand 占位（消息=master 地址）；refreshShard 后探测可达重建池。 */
    @TestCase
    public func allNodesDownInstallsPlaceholderAndRefreshRecovers(): Unit {
        let deadMaster = deadPort()
        let currentMaster = AtomicReference<Box<UInt16>>(Box<UInt16>(deadMaster))
        let fakeS = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL" && a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                let p = currentMaster.load().value.toString()
                "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
            } else {
                "*0\r\n"
            }
        })
        let sc = SentinelClient(EndpointConfig("127.0.0.1", fakeS.port), "mymaster", timeout: Some(1 * Duration.second))
        var unavailable = false
        try {
            sc.get("k")
        } catch (e: UnavailableNodeException) {
            unavailable = e.message == ("127.0.0.1:" + deadMaster.toString())
        }
        @Assert(true, unavailable)
        @Assert(false, sc.isClosed())
        let live = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "GET") {
                "$4\r\nback\r\n"
            } else {
                "+OK\r\n"
            }
        })
        currentMaster.store(Box<UInt16>(live.port))
        sc.refreshShard()
        @Assert(Some("back"), sc.get("k"))
        @Assert(true, sc.set("k", "v"))
        sc.close()
        fakeS.close()
        live.close()
    }

    /** T9.4d：Sentinel 返回空主地址 → 抛异常，不装占位。 */
    @TestCase
    public func noMasterAddressThrowsWithoutPlaceholder(): Unit {
        let fakeS = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL") {
                "*2\r\n$0\r\n\r\n$1\r\n0\r\n"
            } else {
                "*0\r\n"
            }
        })
        let sc = SentinelClient(EndpointConfig("127.0.0.1", fakeS.port), "mymaster", timeout: Some(1 * Duration.second))
        var rejected = false
        try {
            sc.get("k")
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
        sc.close()
        fakeS.close()
    }

    /** T9.4d：主可达但从不可达 → 不可达从被排除在池外，命令直接走主成功。 */
    @TestCase
    public func unreachableReplicaIsExcludedFromPool(): Unit {
        let deadReplica = deadPort()
        let master = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "GET") {
                "$1\r\nM\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let fakeS = TestFakeRedis(sentinelReply(master.port, [deadReplica]))
        let sc = SentinelClient(EndpointConfig("127.0.0.1", fakeS.port), "mymaster", timeout: Some(1 * Duration.second))
        @Assert(Some("M"), sc.get("k"))
        @Assert(true, sc.set("k", "v"))
        sc.close()
        fakeS.close()
        master.close()
    }

    /** T8.1：多 Sentinel 地址——构造时跳过不可达地址；全部不可达抛异常。 */
    @TestCase
    public func multipleSentinelsFailOverAndAllDeadThrows(): Unit {
        let dead = deadPort()
        let sc0 = Script()
        sc0.withReplica = false
        let fake = TestFakeRedis({ c: String, ar: ArrayList<String> => sc0.handle(c, ar) })
        sc0.port = fake.port
        let sc = SentinelClient([EndpointConfig("127.0.0.1", dead),
                                 EndpointConfig("127.0.0.1", fake.port)],
                                "mymaster", timeout: Some(1 * Duration.second))
        let addr = sc.masterAddr()
        @Assert(fake.port, addr[1])
        sc.close()
        fake.close()
        let d1 = deadPort()
        let d2 = deadPort()
        var thrown = false
        try {
            let _ = SentinelClient([EndpointConfig("127.0.0.1", d1), EndpointConfig("127.0.0.1", d2)],
                                   "mymaster", timeout: Some(500 * Duration.millisecond))
        } catch (e: Exception) {
            thrown = true
        }
        @Assert(true, thrown)
    }
}
