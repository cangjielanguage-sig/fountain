package fountain::f_redis.sentinel

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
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
}
