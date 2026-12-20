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
package fountain::f_redis.sentinel

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{ConnectionException, RedisErrorException, UnavailableNodeException}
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
        if (command == "SELECT" || command == "AUTH" || command == "CLIENT") {
            return "+OK\r\n"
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

    /** 显式主开关：单主 ClientPool 不可用 → 占位替换；恢复后重建；主从池转发 markUnavailable。 */
    @TestCase
    public func sentinelMarkUnavailableSingleAndMasterSlave(): Unit {
        // 单主无从
        let node = TagNode("M")
        let fn = TestFakeRedis({ c: String, ar: ArrayList<String> => node.handle(c, ar) })
        node.port = fn.port
        let script = Script()
        script.withReplica = false
        script.masterPort = fn.port
        let fs = TestFakeRedis({ c: String, ar: ArrayList<String> => script.handle(c, ar) })
        script.port = fs.port
        let sc = SentinelClient(EndpointConfig("127.0.0.1", fs.port), "mymaster",
                                timeout: Some(1 * Duration.second))
        @Assert(Some("M"), sc.get("k"))
        let masterPeer = "127.0.0.1:" + fn.port.toString()
        sc.markUnavailable(masterPeer)
        @Assert(true, sc.isUnavailable(masterPeer))
        var unavailable = false
        try {
            sc.get("k")
        } catch (e: UnavailableNodeException) {
            unavailable = true
        }
        @Assert(true, unavailable)
        sc.markUnavailable(masterPeer, unavailable: false)
        @Assert(false, sc.isUnavailable(masterPeer))
        @Assert(Some("M"), sc.get("k"))
        sc.close()
        fs.close()
        fn.close()

        // 主从池转发
        let m = TagNode("M2")
        let fm = TestFakeRedis({ c: String, ar: ArrayList<String> => m.handle(c, ar) })
        m.port = fm.port
        let r = TagNode("R2")
        let fr = TestFakeRedis({ c: String, ar: ArrayList<String> => r.handle(c, ar) })
        r.port = fr.port
        let script2 = Script()
        script2.withReplica = true
        script2.masterPort = fm.port
        script2.replicaPort = fr.port
        let fs2 = TestFakeRedis({ c: String, ar: ArrayList<String> => script2.handle(c, ar) })
        script2.port = fs2.port
        let sc2 = SentinelClient(EndpointConfig("127.0.0.1", fs2.port), "mymaster",
                                  timeout: Some(1 * Duration.second))
        @Assert(Some("R2"), sc2.get("k"))
        let peer2 = "127.0.0.1:" + fm.port.toString()
        sc2.markUnavailable(peer2)
        @Assert(true, sc2.isUnavailable(peer2))
        var writeFailed = false
        try {
            sc2.set("k", "v")
        } catch (e: UnavailableNodeException) {
            writeFailed = true
        }
        @Assert(true, writeFailed)
        sc2.markUnavailable(peer2, unavailable: false)
        @Assert(false, sc2.isUnavailable(peer2))
        @Assert(true, sc2.set("k", "v"))
        sc2.close()
        fs2.close()
        fm.close()
        fr.close()
    }

    /** 门面参数透传与 Sentinel 数据节点配置继承（认证/DB/名称/连接超时）。 */
    @TestCase
    public func sentinelDataNodesInheritCredentialsAndDbFromSeedConfig(): Unit {
        let node = ConfigProbeNode()
        let fn = TestFakeRedis({ c: String, ar: ArrayList<String> => node.handle(c, ar) })
        node.port = fn.port
        let script = Script()
        script.withReplica = false
        script.masterPort = fn.port
        let fs = TestFakeRedis({ c: String, ar: ArrayList<String> => script.handle(c, ar) })
        script.port = fs.port
        let seed = EndpointConfig("127.0.0.1", fs.port, user: Some("u"), password: Some("p"),
                                  db: 5, clientName: Some("cli"),
                                  connectTimeout: 300 * Duration.millisecond)
        let sc = SentinelClient(seed, "mymaster", timeout: Some(1 * Duration.second),
                                initSize: 0, minSize: 0, maxSize: 2,
                                checkOnCreation: true, checkOnBorrowing: false)
        @Assert(Some("M"), sc.get("k"))
        @Assert("5", node.selectedDb)
        @Assert(true, node.helloArgs.contains("AUTH"))
        @Assert(true, node.helloArgs.contains("cli"))
        sc.close()
        fs.close()
        fn.close()
    }

    /** T8.4：事件监听——连接后全量刷新，收到 pmessage 拓扑事件再次触发刷新；stop 后不再刷新。 */
    @TestCase
    public func listenerRefreshesOnSentinelEventAndStopsCleanly(): Unit {
        let script = EventSentinel()
        let fs = TestFakeRedis({ c: String, ar: ArrayList<String> => script.handle(c, ar) })
        script.port = fs.port
        let client = SentinelClient(EndpointConfig("127.0.0.1", fs.port), "mymaster",
                                    timeout: Some(1 * Duration.second),
                                    debounceWindow: 50 * Duration.millisecond)
        client.startEventListener()
        var refreshed = false
        for (_ in 0..80) {
            if (script.calls >= 4) {
                refreshed = true
                break
            }
            sleep(25 * Duration.millisecond)
        }
        @Assert(true, refreshed)
        client.stopEventListener()
        sleep(250 * Duration.millisecond)
        let afterStop = script.calls
        sleep(250 * Duration.millisecond)
        @Assert(afterStop, script.calls)
        client.close()
        fs.close()
    }

    /** T8.3：从节点列表变化（+slave/-slave）经 syncMaster 检测并重建池。 */
    @TestCase
    public func syncMasterDetectsReplicaListChangeAndRebuilds(): Unit {
        let master = TagNode("M")
        let fm = TestFakeRedis({ c: String, ar: ArrayList<String> => master.handle(c, ar) })
        master.port = fm.port
        let r1 = TagNode("R1")
        let fr1 = TestFakeRedis({ c: String, ar: ArrayList<String> => r1.handle(c, ar) })
        r1.port = fr1.port
        let r2 = TagNode("R2")
        let fr2 = TestFakeRedis({ c: String, ar: ArrayList<String> => r2.handle(c, ar) })
        r2.port = fr2.port
        let script = Script()
        script.withReplica = true
        script.masterPort = fm.port
        script.replicaPort = fr1.port
        let fs = TestFakeRedis({ c: String, ar: ArrayList<String> => script.handle(c, ar) })
        script.port = fs.port
        let sc = SentinelClient(EndpointConfig("127.0.0.1", fs.port), "mymaster",
                                timeout: Some(1 * Duration.second))
        @Assert(Some("R1"), sc.get("k"))
        // 从节点替换为 R2：同主地址下 syncMaster 检测签名变化并重建
        script.replicaPort = fr2.port
        @Assert(true, sc.syncMaster())
        @Assert(false, sc.syncMaster())
        @Assert(Some("R2"), sc.get("k"))
        sc.close()
        fs.close()
        fm.close()
        fr1.close()
        fr2.close()
    }

    /** T8.2：多 masterName——无副本 → MultiPool；有副本 → MultiMasterSlavePool；写入分布到各主。 */
    @TestCase
    public func multiMasterCreationPicksMultiPoolOrMultiMasterSlavePool(): Unit {
        for (withReplica in [false, true]) {
            let m1 = TagNode("M1")
            let fm1 = TestFakeRedis({ c: String, ar: ArrayList<String> => m1.handle(c, ar) })
            m1.port = fm1.port
            let m2 = TagNode("M2")
            let fm2 = TestFakeRedis({ c: String, ar: ArrayList<String> => m2.handle(c, ar) })
            m2.port = fm2.port
            let r1 = TagNode("R1")
            let fr1 = TestFakeRedis({ c: String, ar: ArrayList<String> => r1.handle(c, ar) })
            r1.port = fr1.port
            let ms = MultiMasterSentinel()
            let fs = TestFakeRedis({ c: String, ar: ArrayList<String> => ms.handle(c, ar) })
            ms.port = fs.port
            ms.m1Port = fm1.port
            ms.m2Port = fm2.port
            ms.r1Port = fr1.port
            ms.m1HasReplica = withReplica
            let client = SentinelClient([EndpointConfig("127.0.0.1", fs.port)], ["m1", "m2"],
                                        timeout: Some(1 * Duration.second))
            for (i in 0..40) {
                @Assert(true, client.set("mm:" + i.toString(), "v"))
            }
            @Assert(true, m1.sets > 0)
            @Assert(true, m2.sets > 0)
            client.close()
            fs.close()
            fm1.close()
            fm2.close()
            fr1.close()
        }
    }

    /** T8.2：同拓扑重复刷新在去抖窗口内不重建池（不新建探测连接）；窗口外才重建。 */
    @TestCase
    public func sameTopologyRefreshIsDebounced(): Unit {
        let script = CountSentinel()
        let fs = TestFakeRedis({ c: String, ar: ArrayList<String> => script.handle(c, ar) })
        script.port = fs.port
        let client = SentinelClient(EndpointConfig("127.0.0.1", fs.port), "mymaster",
                                    timeout: Some(1 * Duration.second),
                                    debounceWindow: 300 * Duration.millisecond)
        @Assert(Some("ok"), client.get("k"))
        let c0 = script.calls
        client.refreshShard()
        @Assert(2, script.calls - c0)   // 只做签名比对（masterAddr+replicas），未重建池
        sleep(350 * Duration.millisecond)
        let c1 = script.calls
        client.refreshShard()
        @Assert(4, script.calls - c1)   // 签名比对 + 重新探测建池
        client.close()
        fs.close()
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
    /** V7：periodicRefreshInterval 可由构造参数与门面配置。 */
    @TestCase
    public func periodicRefreshIntervalIsConfigurableAndForwarded(): Unit {
        let script = Script()
        script.withReplica = false
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> => script.handle(c, a) })
        script.port = fake.port
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port), "mymaster",
                                    timeout: Some(1 * Duration.second),
                                    periodicRefreshInterval: 75 * Duration.millisecond)
        try {
            @Assert(75000000, client.periodicRefreshInterval.toNanoseconds())
        } finally {
            client.close()
            fake.close()
        }
    }

    /** V4：事件通道无推送时仍按周期触发全量刷新。 */
    @TestCase
    public func listenerPerformsPeriodicRefreshWithoutEvents(): Unit {
        let calls = AtomicInt64(0)
        let fakePort = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "GET") {
                "$2\r\nok\r\n"
            } else if (c == "SET") {
                "+OK\r\n"
            } else if (c == "SENTINEL") {
                calls.fetchAdd(1)
                if (a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                    let ps = fakePort.load().value
                    let p = ps.toString()
                    "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
                } else {
                    "*0\r\n"
                }
            } else if (c == "PSUBSCRIBE") {
                ""
            } else {
                "+OK\r\n"
            }
        })
        fakePort.store(Box<UInt16>(fake.port))
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port), "mymaster",
                                    timeout: Some(1 * Duration.second),
                                    debounceWindow: 10 * Duration.millisecond,
                                    periodicRefreshInterval: 60 * Duration.millisecond)
        try {
            @Assert(Some("ok"), client.get("k"))
            client.startEventListener()
            let before = calls.load()
            var refreshed = false
            for (_ in 0..120) {
                if (calls.load() >= before + 2) {
                    refreshed = true
                    break
                }
                sleep(25 * Duration.millisecond)
            }
            @Assert(true, refreshed)
        } finally {
            client.stopEventListener()
            client.close()
            fake.close()
        }
    }

    /** V4：并发刷新与关闭安全终态，关闭后不再建池。 */
    @TestCase
    public func concurrentRefreshAndCloseIsSafe(): Unit {
        let script = Script()
        script.withReplica = false
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> => script.handle(c, a) })
        script.port = fake.port
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port), "mymaster",
                                    timeout: Some(1 * Duration.second),
                                    initSize: 0, minSize: 0, maxSize: 2,
                                    checkOnBorrowing: false)
        try {
            @Assert(Some("ok"), client.get("k"))
            let done = AtomicInt64(0)
            for (i in 0..6) {
                let idx = i
                spawn {
                    try {
                        if (idx % 2 == 0) {
                            try { client.refreshShard() } catch (e: Exception) {}
                        } else {
                            client.close()
                        }
                    } catch (e: Exception) {}
                    done.fetchAdd(1)
                }
            }
            var waited = 0
            while (done.load() < 6 && waited < 400) {
                sleep(5 * Duration.millisecond)
                waited += 1
            }
            @Assert(6, done.load())
            @Assert(true, client.isClosed())
            var rejected = false
            try {
                let _ = client.get("k")
            } catch (e: ConnectionException) {
                rejected = true
            }
            @Assert(true, rejected)
        } finally {
            client.close()
            fake.close()
        }
    }

    /** V4：刷新持重建锁期间的数据快路径不被 poolMutex 内的网络探活阻塞。 */
    @TestCase
    public func refreshNetworkDoesNotBlockDataPath(): Unit {
        let slow = AtomicBool(false)
        let portBox = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fake = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SENTINEL") {
                if (slow.load()) {
                    sleep(350 * Duration.millisecond)
                }
                if (a.size > 1 && a[1] == "GET-MASTER-ADDR-BY-NAME") {
                    let p = portBox.load().value.toString()
                    "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
                } else {
                    "*0\r\n"
                }
            } else if (c == "GET") {
                "$2\r\nok\r\n"
            } else {
                "+OK\r\n"
            }
        })
        portBox.store(Box<UInt16>(fake.port))
        let client = SentinelClient(EndpointConfig("127.0.0.1", fake.port), "mymaster",
                                    timeout: Some(1 * Duration.second),
                                    debounceWindow: 0 * Duration.millisecond,
                                    initSize: 0, minSize: 0, maxSize: 2,
                                    checkOnBorrowing: false)
        try {
            @Assert(Some("ok"), client.get("k"))
            slow.store(true)
            let done = AtomicInt64(0)
            spawn {
                try { client.refreshShard() } catch (e: Exception) {}
                done.fetchAdd(1)
            }
            sleep(50 * Duration.millisecond)
            let started = MonoTime.now()
            @Assert(Some("ok"), client.get("k"))
            let elapsed = MonoTime.now() - started
            @Assert(true, elapsed < 200 * Duration.millisecond)
            var waited = 0
            while (done.load() == 0 && waited < 200) {
                sleep(20 * Duration.millisecond)
                waited += 1
            }
        } finally {
            slow.store(false)
            client.close()
            fake.close()
        }
    }

    /** W8：Sentinel 控制面假死（接受连接但不回 SENTINEL）在超时内失败并轮转到下一个 Sentinel。 */
    @TestCase
    public func deadSentinelTimesOutAndRotatesToNext(): Unit {
        let fakeDead = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                ""    // 握手后假死：SENTINEL 控制命令永不回复
            }
        })
        let script = Script()
        script.withReplica = false
        let live = TestFakeRedis({ c: String, a: ArrayList<String> => script.handle(c, a) })
        script.port = live.port
        let client = SentinelClient([EndpointConfig("127.0.0.1", fakeDead.port),
                                     EndpointConfig("127.0.0.1", live.port)],
                                    "mymaster", timeout: Some(250 * Duration.millisecond))
        try {
            let started = MonoTime.now()
            let addr = client.masterAddr()
            let elapsed = MonoTime.now() - started
            @Assert(true, addr[0].size > 0)
            @Assert(live.port, addr[1])
            @Assert(true, elapsed < 2 * Duration.second)
            @Assert(1, fakeDead.accepted.load())
            @Assert(true, live.accepted.load() >= 1)
        } finally {
            client.close()
            fakeDead.close()
            live.close()
        }
    }

    /** W8：多主拓扑中失联分片在 kickUnavailable=false 时保留环位置，命中命令失败而非迁键。 */
    @TestCase
    public func multiMasterKickUnavailableFalseKeepsUnreachableShard(): Unit {
        let m2 = TagNode("M2")
        let fm2 = TestFakeRedis({ c: String, ar: ArrayList<String> => m2.handle(c, ar) })
        m2.port = fm2.port
        let ms = MultiMasterSentinel()
        let fs = TestFakeRedis({ c: String, ar: ArrayList<String> => ms.handle(c, ar) })
        ms.port = fs.port
        // 先绑定存活端口，再取不可达端口，避免临时端口复用
        let dead = deadPort()
        ms.m1Port = dead
        ms.m2Port = fm2.port
        let client = SentinelClient([EndpointConfig("127.0.0.1", fs.port)], ["m1", "m2"],
                                    timeout: Some(1 * Duration.second),
                                    kickUnavailable: false,
                                    initSize: 0, minSize: 0, maxSize: 2,
                                    checkOnBorrowing: false)
        try {
            let deadPeer = "127.0.0.1:" + dead.toString()
            var okOnLive = false
            var failedOnDead = false
            for (i in 0..400) {
                let key = "shard:" + i.toString()
                try {
                    if (client.set(key, "v")) {
                        okOnLive = true
                    }
                } catch (e: UnavailableNodeException) {
                    if (e.message == deadPeer) {
                        failedOnDead = true
                    }
                }
                if (okOnLive && failedOnDead) {
                    break
                }
            }
            // 存活分片可写；失联分片仍占据环位并失败（未被摘环把键迁到 M2）
            @Assert(true, okOnLive)
            @Assert(true, failedOnDead)
            @Assert(true, client.isUnavailable(deadPeer))
        } finally {
            client.close()
            fs.close()
            fm2.close()
        }
    }

}

class TagNode {
    public let tag: String
    public var port: UInt16 = 0
    public var sets: Int64 = 0
    public var gets: Int64 = 0

    public init(tag: String) {
        this.tag = tag
    }

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "SET") {
            sets += 1
            return "+OK\r\n"
        }
        if (command == "GET") {
            gets += 1
            return "$" + tag.size.toString() + "\r\n" + tag + "\r\n"
        }
        return "+OK\r\n"
    }
}

class MultiMasterSentinel {
    public var port: UInt16 = 0
    public var m1Port: UInt16 = 0
    public var m2Port: UInt16 = 0
    public var r1Port: UInt16 = 0
    public var m1HasReplica = false

    private func addrReply(p: UInt16): String {
        let ps = p.toString()
        return "*2\r\n$9\r\n127.0.0.1\r\n$" + ps.size.toString() + "\r\n" + ps + "\r\n"
    }

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "SENTINEL" && args.size > 2 && args[1] == "GET-MASTER-ADDR-BY-NAME") {
            if (args[2] == "m1") {
                return addrReply(m1Port)
            }
            if (args[2] == "m2") {
                return addrReply(m2Port)
            }
            return addrReply(m1Port)
        }
        if (command == "SENTINEL" && args.size > 2 && args[1] == "REPLICAS") {
            if (args[2] == "m1" && m1HasReplica) {
                let ps = r1Port.toString()
                return "*1\r\n*4\r\n$2\r\nip\r\n$9\r\n127.0.0.1\r\n$4\r\nport\r\n$" + ps.size.toString() + "\r\n" + ps + "\r\n"
            }
            return "*0\r\n"
        }
        return "*0\r\n"
    }
}

class CountSentinel {
    public var port: UInt16 = 0
    public var calls: Int64 = 0

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "SENTINEL") {
            calls += 1
        }
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "GET") {
            return "$2\r\nok\r\n"
        }
        if (command == "SET") {
            return "+OK\r\n"
        }
        if (command == "SENTINEL" && args.size > 1 && args[1] == "GET-MASTER-ADDR-BY-NAME") {
            let ps = port.toString()
            return "*2\r\n$9\r\n127.0.0.1\r\n$" + ps.size.toString() + "\r\n" + ps + "\r\n"
        }
        return "*0\r\n"
    }
}

class EventSentinel {
    public var port: UInt16 = 0
    public var calls: Int64 = 0

    private func push(items: Array<String>): String {
        var out = ">" + items.size.toString() + "\r\n"
        for (it in items) {
            out += "$" + it.size.toString() + "\r\n" + it + "\r\n"
        }
        return out
    }

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "GET") {
            return "$2\r\nok\r\n"
        }
        if (command == "SET") {
            return "+OK\r\n"
        }
        if (command == "SENTINEL") {
            calls += 1
            if (args.size > 1 && args[1] == "GET-MASTER-ADDR-BY-NAME") {
                let ps = port.toString()
                return "*2\r\n$9\r\n127.0.0.1\r\n$" + ps.size.toString() + "\r\n" + ps + "\r\n"
            }
            return "*0\r\n"
        }
        if (command == "PSUBSCRIBE") {
            return push(["psubscribe", "*", "1"]) +
                   push(["pmessage", "*", "+switch-master", "mymaster 127.0.0.1 1 127.0.0.1 2"])
        }
        return "*0\r\n"
    }
}

class ConfigProbeNode {
    public var port: UInt16 = 0
    public var selectedDb = ""
    public var helloArgs = ""

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            var parts = ArrayList<String>()
            for (a in args) {
                parts.add(a)
            }
            helloArgs = String.join(parts.toArray(), delimiter: " ")
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "SELECT") {
            if (args.size > 1) {
                selectedDb = args[1]
            }
            return "+OK\r\n"
        }
        if (command == "AUTH" || command == "CLIENT") {
            return "+OK\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "GET") {
            return "$1\r\nM\r\n"
        }
        if (command == "SET") {
            return "+OK\r\n"
        }
        return "+OK\r\n"
    }
}
