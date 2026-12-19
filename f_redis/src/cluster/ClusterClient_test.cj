package fountain::f_redis.cluster

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{CrossSlotException, RedisErrorException}
import std.time.*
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
