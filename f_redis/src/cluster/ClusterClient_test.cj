package fountain::f_redis.cluster

import fountain::f_redis.config.EndpointConfig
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
        let reply = client.executeByKey("foo", "GET", ["foo"])
        @Assert(false, reply.isError())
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
        let reply = client.executeByKey("bar", "GET", ["bar"])
        @Assert(false, reply.isError())
        @Assert(true, fakeB.accepted.load() >= 1)
        // 刷新后 bar 的槽由 B 承载：再次访问不应再打到 A 的业务命令
        let before = fakeA.accepted.load()
        client.executeByKey("bar", "GET", ["bar"])
        @Assert(before, fakeA.accepted.load())
        client.close()
        fakeA.close()
        fakeB.close()
    }
}
