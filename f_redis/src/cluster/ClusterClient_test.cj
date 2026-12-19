package fountain::f_redis.cluster

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{AskRedirectException, CrossSlotException, MovedRedirectException, RedisErrorException}
import std.time.*
import std.sync.*
import fountain::f_redis.pool.TestFakeRedis
import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

/** 一个"节点"的可编程行为：可返回 MOVED，也可让 CLUSTER SLOTS 指向别的节点。 */
class NodeScript {
    public var port: UInt16 = 0
    public var ownerPort: UInt16 = 0
    public var movedSlot: Int64 = -1
    public var movedTo: String = ""

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "CLUSTER") {
            let owner = if (ownerPort == 0) { port } else { ownerPort }
            return "*1\r\n*3\r\n:0\r\n:16383\r\n" +
                   "*3\r\n$9\r\n127.0.0.1\r\n$" + owner.toString().size.toString() + "\r\n" +
                   owner.toString() + "\r\n$5\r\nid-a1\r\n"
        }
        if (command == "GET") {
            if (movedSlot >= 0 && args.size > 1 && slotOf(args[1]) == movedSlot) {
                return "-MOVED " + movedSlot.toString() + " " + movedTo + "\r\n"
            }
            return "$2\r\nbb\r\n"
        }
        return "+OK\r\n"
    }
}

@Test
public class ClusterClient_test {
    private func build(): (ClusterClient, TestFakeRedis, TestFakeRedis, NodeScript, NodeScript) {
        let a = NodeScript()
        let b = NodeScript()
        let fakeA = TestFakeRedis({ c: String, ar: ArrayList<String> => a.handle(c, ar) })
        a.port = fakeA.port
        let fakeB = TestFakeRedis({ c: String, ar: ArrayList<String> => b.handle(c, ar) })
        b.port = fakeB.port
        let client = ClusterClient([EndpointConfig("127.0.0.1", a.port)])
        return (client, fakeA, fakeB, a, b)
    }

    @TestCase
    public func routesBySlotToOwner(): Unit {
        let (client, fakeA, fakeB, _, _) = build()
        @Assert(Some("bb"), client.get("foo"))
        @Assert(true, fakeA.accepted.load() >= 1)
        @Assert(0, fakeB.accepted.load())
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func movedRedirectsAndRefreshesTable(): Unit {
        let (client, fakeA, fakeB, a, b) = build()
        // 先让 A 对 bar 报 MOVED，槽表刷新后指向 B
        a.movedSlot = slotOf("bar")
        a.movedTo = "127.0.0.1:" + b.port.toString()
        a.ownerPort = b.port
        @Assert(Some("bb"), client.get("bar"))
        @Assert(true, fakeB.accepted.load() >= 1)
        // 刷新后 bar 的槽由 B 承载：再次访问不应再打到 A 的业务命令
        let before = fakeA.accepted.load()
        @Assert(Some("bb"), client.get("bar"))
        @Assert(before, fakeA.accepted.load())
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func multiKeyDestinationCommandsValidateAllSlotKeys(): Unit {
        let (client, fakeA, fakeB, _, _) = build()
        var pair: Array<String> = []
        for (i in 0..100) {
            for (j in i + 1..100) {
                let a = "mk:a" + i.toString()
                let b = "mk:b" + j.toString()
                if (slotOf(a) != slotOf(b)) {
                    pair = [a, b]
                    break
                }
            }
            if (pair.size == 2) {
                break
            }
        }
        @Assert(2, pair.size)
        var renameRejected = false
        try {
            client.rename(pair[0], pair[1])
        } catch (e: CrossSlotException) {
            renameRejected = true
        }
        @Assert(true, renameRejected)
        var bitopRejected = false
        try {
            client.bitop(pair[0], [pair[1]])
        } catch (e: CrossSlotException) {
            bitopRejected = true
        }
        @Assert(true, bitopRejected)
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func clusterRejectsTransactionsAndScripts(): Unit {
        let (client, fakeA, fakeB, _, _) = build()
        var multiRejected = false
        try {
            let _ = client.multi()
        } catch (e: RedisErrorException) {
            multiRejected = true
        }
        @Assert(true, multiRejected)
        var execRejected = false
        try {
            let _ = client.exec()
        } catch (e: RedisErrorException) {
            execRejected = true
        }
        @Assert(true, execRejected)
        var evalRejected = false
        try {
            let _ = client.eval("return 1")
        } catch (e: RedisErrorException) {
            evalRejected = true
        }
        @Assert(true, evalRejected)
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func crossSlotMultiKeyRejectedBeforeSending(): Unit {
        let (client, fakeA, fakeB, _, _) = build()
        var pair: Array<String> = []
        for (i in 0..100) {
            for (j in i + 1..100) {
                let a = "cs:a" + i.toString()
                let b = "cs:b" + j.toString()
                if (slotOf(a) != slotOf(b)) {
                    pair = [a, b]
                    break
                }
            }
            if (pair.size == 2) {
                break
            }
        }
        @Assert(2, pair.size)
        var rejected = false
        try {
            client.mget(pair)
        } catch (e: CrossSlotException) {
            rejected = true
        }
        @Assert(true, rejected)
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func askUsesAskingOnSameConnectionWithoutChangingTable(): Unit {
        let target = AskTargetScript()
        let fakeB = TestFakeRedis({ c: String, ar: ArrayList<String> => target.handle(c, ar) })
        target.port = fakeB.port
        let source = AskSourceScript()
        let fakeA = TestFakeRedis({ c: String, ar: ArrayList<String> => source.handle(c, ar) })
        source.port = fakeA.port
        source.targetPort = fakeB.port
        let client = ClusterClient([EndpointConfig("127.0.0.1", fakeA.port)],
                                   commandTimeout: Some(1 * Duration.second))
        @Assert(Some("ask"), client.get("foo"))
        @Assert(1, source.getCount)
        var seenAsking = false
        var orderOk = false
        for (c in target.seen) {
            if (c == "ASKING") {
                seenAsking = true
            } else if (c == "GET" && seenAsking) {
                orderOk = true
            }
        }
        @Assert(true, orderOk)
        @Assert(true, fakeB.accepted.load() >= 1)
        // 槽表未改：再次访问仍先到 A（再由 A 回 ASK），不是直接路由 B
        @Assert(Some("ask"), client.get("foo"))
        @Assert(2, source.getCount)
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func clusterDownRefreshesSlotsAndRetries(): Unit {
        let b = NodeScript()
        let fakeB = TestFakeRedis({ c: String, ar: ArrayList<String> => b.handle(c, ar) })
        b.port = fakeB.port
        let down = ClusterDownScript()
        let fakeA = TestFakeRedis({ c: String, ar: ArrayList<String> => down.handle(c, ar) })
        down.port = fakeA.port
        down.recoveryPort = b.port
        let client = ClusterClient([EndpointConfig("127.0.0.1", fakeA.port)],
                                   commandTimeout: Some(1 * Duration.second))
        @Assert(Some("bb"), client.get("foo"))
        @Assert(true, down.clusterCalls >= 2)
        @Assert(true, fakeB.accepted.load() >= 1)
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func disappearingNodePoolClosedAndPeriodicRefreshReroutes(): Unit {
        let b = TopoScript("B")
        let fakeB = TestFakeRedis({ c: String, ar: ArrayList<String> => b.handle(c, ar) })
        b.port = fakeB.port
        let a = TopoScript("A")
        let fakeA = TestFakeRedis({ c: String, ar: ArrayList<String> => a.handle(c, ar) })
        a.port = fakeA.port
        a.otherPort = fakeB.port
        let client = ClusterClient([EndpointConfig("127.0.0.1", fakeA.port)],
                                   commandTimeout: Some(1 * Duration.second),
                                   refreshInterval: Some(40 * Duration.millisecond))
        let peerB = "127.0.0.1:" + fakeB.port.toString()
        var keyB = ""
        for (i in 0..1000) {
            let k = "tp:" + i.toString()
            if (slotOf(k) >= 8192) {
                keyB = k
                break
            }
        }
        @Assert(true, keyB.size > 0)
        @Assert(Some("B"), client.get(keyB))
        // 拓扑收敛为只剩 A：刷新后 B 池被关闭并从池表移除
        a.onlySelf = true
        client.refreshSlots()
        @Assert(true, client.pools.contains(peerB) == false)
        @Assert(Some("A"), client.get(keyB))
        // 周期刷新：把 A 恢复为双节点表后等 > interval，再由 B 池重建；随后再收敛 A 验证自动刷新
        a.onlySelf = false
        client.refreshSlots()
        @Assert(Some("B"), client.get(keyB))
        a.onlySelf = true
        sleep(70 * Duration.millisecond)
        @Assert(Some("A"), client.get(keyB))
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func msetFamilySameSlotAcceptedAndCrossSlotRejected(): Unit {
        let (client, fakeA, fakeB, _, _) = build()
        let k1 = "ms:{tag}1"
        let k2 = "ms:{tag}2"
        @Assert(true, client.mset([(k1, "a"), (k2, "b")]))
        @Assert(true, client.msetnx([(k1, "a"), (k2, "b")]))
        @Assert(true, client.msetex([(k1, "a"), (k2, "b")]))
        var pair: Array<String> = []
        for (i in 0..100) {
            for (j in i + 1..100) {
                let a = "cs2:a" + i.toString()
                let b = "cs2:b" + j.toString()
                if (slotOf(a) != slotOf(b)) {
                    pair = [a, b]
                    break
                }
            }
            if (pair.size == 2) {
                break
            }
        }
        @Assert(2, pair.size)
        var rejected = false
        try {
            client.mset([(pair[0], "v1"), (pair[1], "v2")])
        } catch (e: CrossSlotException) {
            rejected = true
        }
        @Assert(true, rejected)
        client.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func redirectLimitsThrowDedicatedExceptions(): Unit {
        let script = NodeScript()
        let fake = TestFakeRedis({ c: String, ar: ArrayList<String> => script.handle(c, ar) })
        script.port = fake.port
        script.movedSlot = slotOf("foo")
        script.movedTo = "127.0.0.1:" + fake.port.toString()
        let client = ClusterClient([EndpointConfig("127.0.0.1", fake.port)], maxRedirects: 1,
                                   commandTimeout: Some(1 * Duration.second))
        var movedHit = false
        try {
            let _v = client.get("foo")
        } catch (e: MovedRedirectException) {
            movedHit = true
        }
        @Assert(true, movedHit)
        client.close()
        fake.close()
        let target = AskTargetScript()
        let fakeB = TestFakeRedis({ c: String, ar: ArrayList<String> => target.handle(c, ar) })
        target.port = fakeB.port
        let source = AskSourceScript()
        let fakeA = TestFakeRedis({ c: String, ar: ArrayList<String> => source.handle(c, ar) })
        source.port = fakeA.port
        source.targetPort = fakeB.port
        let c2 = ClusterClient([EndpointConfig("127.0.0.1", fakeA.port)], maxRedirects: 0,
                               commandTimeout: Some(1 * Duration.second))
        var askHit = false
        try {
            let _v = c2.get("foo")
        } catch (e: AskRedirectException) {
            askHit = true
        }
        @Assert(true, askHit)
        c2.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func concurrentRefreshSlotsIsCoalesced(): Unit {
        let calls = AtomicInt64(0)
        let portRef = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "CLUSTER") {
                calls.fetchAdd(1)
                sleep(300 * Duration.millisecond)
                let p = portRef.load().value.toString()
                "*1\r\n*3\r\n:0\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" +
                    p.size.toString() + "\r\n" + p + "\r\n$5\r\nid-a1\r\n"
            } else {
                "+OK\r\n"
            }
        })
        portRef.store(Box<UInt16>(fake.port))
        let client = ClusterClient([EndpointConfig("127.0.0.1", fake.port)],
                                   commandTimeout: Some(2 * Duration.second))
        let before = calls.load()
        let ready = AtomicInt64(0)
        let done = AtomicInt64(0)
        for (_ in 0..4) {
            spawn {
                ready.fetchAdd(1)
                client.refreshSlots()
                done.fetchAdd(1)
            }
        }
        while (ready.load() < 4) {
            sleep(1 * Duration.millisecond)
        }
        while (done.load() < 4) {
            sleep(5 * Duration.millisecond)
        }
        @Assert(before + 1, calls.load())
        client.close()
        fake.close()
    }


    @TestCase
    public func readCommandsGoToReplicaAfterReadonlyAndWritesStayOnMaster(): Unit {
        let replicaReadonly = AtomicInt64(0)
        let replicaSawSet = AtomicBool(false)
        let masterSawSet = AtomicBool(false)
        let masterPortRef = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let replicaPortRef = AtomicReference<Box<UInt16>>(Box<UInt16>(0))
        let master = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "CLUSTER") {
                let mp = masterPortRef.load().value.toString()
                let rp = replicaPortRef.load().value.toString()
                "*1\r\n*4\r\n:0\r\n:16383\r\n" +
                    "*3\r\n$9\r\n127.0.0.1\r\n$" + mp.size.toString() + "\r\n" + mp + "\r\n$5\r\nid-a1\r\n" +
                    "*3\r\n$9\r\n127.0.0.1\r\n$" + rp.size.toString() + "\r\n" + rp + "\r\n$5\r\nid-b1\r\n"
            } else if (c == "SET") {
                masterSawSet.store(true)
                "+OK\r\n"
            } else if (c == "GET") {
                "$1\r\nM\r\n"
            } else {
                "+OK\r\n"
            }
        })
        masterPortRef.store(Box<UInt16>(master.port))
        let replica = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "READONLY") {
                replicaReadonly.fetchAdd(1)
                "+OK\r\n"
            } else if (c == "SET") {
                replicaSawSet.store(true)
                "+OK\r\n"
            } else if (c == "GET") {
                "$1\r\nR\r\n"
            } else {
                "+OK\r\n"
            }
        })
        replicaPortRef.store(Box<UInt16>(replica.port))
        let client = ClusterClient([EndpointConfig("127.0.0.1", master.port)],
                                   commandTimeout: Some(1 * Duration.second))
        @Assert(Some("R"), client.get("foo"))
        @Assert(true, replicaReadonly.load() >= 1)
        @Assert(true, client.set("foo", "v"))
        @Assert(true, masterSawSet.load())
        @Assert(false, replicaSawSet.load())
        client.close()
        master.close()
        replica.close()
    }

}

class AskTargetScript {
    public var port: UInt16 = 0
    public let seen = ArrayList<String>()

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        seen.add(command)
        if (command == "ASKING") {
            return "+OK\r\n"
        }
        if (command == "GET") {
            return "$3\r\nask\r\n"
        }
        return "+OK\r\n"
    }
}

class AskSourceScript {
    public var port: UInt16 = 0
    public var targetPort: UInt16 = 0
    public var getCount: Int64 = 0

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "CLUSTER") {
            let p = port.toString()
            return "*1\r\n*3\r\n:0\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n$5\r\nid-a1\r\n"
        }
        if (command == "GET") {
            getCount += 1
            if (args.size > 1) {
                return "-ASK " + slotOf(args[1]).toString() + " 127.0.0.1:" + targetPort.toString() + "\r\n"
            }
        }
        return "+OK\r\n"
    }
}

class ClusterDownScript {
    public var port: UInt16 = 0
    public var recoveryPort: UInt16 = 0
    public var ownerPort: UInt16 = 0
    public var failOnce = true
    public var clusterCalls: Int64 = 0

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "CLUSTER") {
            clusterCalls += 1
            let owner = if (ownerPort == 0) { port } else { ownerPort }
            return "*1\r\n*3\r\n:0\r\n:16383\r\n*3\r\n$9\r\n127.0.0.1\r\n$" + owner.toString().size.toString() + "\r\n" + owner.toString() + "\r\n$5\r\nid-a1\r\n"
        }
        if (command == "GET") {
            if (failOnce) {
                failOnce = false
                ownerPort = recoveryPort
                return "-CLUSTERDOWN The cluster is down\r\n"
            }
            return "$2\r\nbb\r\n"
        }
        return "+OK\r\n"
    }
}

class TopoScript {
    public let tag: String
    public var port: UInt16 = 0
    public var otherPort: UInt16 = 0
    public var onlySelf = false

    public init(tag: String) {
        this.tag = tag
    }

    private func slotsEntry(port: UInt16): String {
        return "*3\r\n$9\r\n127.0.0.1\r\n$" + port.toString().size.toString() + "\r\n" + port.toString() + "\r\n$5\r\nid-x1\r\n"
    }

    public func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "CLUSTER") {
            if (onlySelf || otherPort == 0) {
                return "*1\r\n*3\r\n:0\r\n:16383\r\n" + slotsEntry(port)
            }
            return "*2\r\n*3\r\n:0\r\n:8191\r\n" + slotsEntry(port) +
                   "*3\r\n:8192\r\n:16383\r\n" + slotsEntry(otherPort)
        }
        if (command == "GET") {
            return "$" + tag.size.toString() + "\r\n" + tag + "\r\n"
        }
        return "+OK\r\n"
    }
}
