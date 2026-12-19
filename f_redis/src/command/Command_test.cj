package fountain::f_redis.command

import fountain::f_redis.exception.UnavailableNodeException
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Command_test {
    @TestCase
    public func unavailableThrowsWithNodeMessage(): Unit {
        let c = UnavailableNodeCommand("10.0.0.1:6379")
        try {
            c.get("k")
            @Fail("expected UnavailableNodeException")
        } catch (e: UnavailableNodeException) {
            @Assert("10.0.0.1:6379", e.message)
        }
    }

    @TestCase
    public func unavailableCoversOtherGroups(): Unit {
        let c = UnavailableNodeCommand("h:1")
        var hit = 0
        try {
            c.bfAdd("k", "item")
        } catch (e: UnavailableNodeException) {
            hit += 1
        }
        try {
            c.zcard("k")
        } catch (e: UnavailableNodeException) {
            hit += 1
        }
        try {
            c.publish("ch", "m")
        } catch (e: UnavailableNodeException) {
            hit += 1
        }
        @Assert(3, hit)
    }

    @TestCase
    public func unavailableIsAssignableToCommand(): Unit {
        let c: Command = UnavailableNodeCommand("h:2")
        @Assert(false, c.isClosed())
    }

    @TestCase
    public func closeOnUnavailableIsNoOp(): Unit {
        let c = UnavailableNodeCommand("h:3")
        @Assert(false, c.isClosed())
        c.close()
        @Assert(false, c.isClosed())
    }

    @TestCase
    public func unavailableCoverVariantMethods(): Unit {
        let c: Command = UnavailableNodeCommand("h:4")
        var hit = 0
        try { c.sortStore("k", "dst", byPattern: None, limitOffset: None, limitCount: None, getPatterns: [], asc: false, desc: false, alphaSorting: false); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.bitfieldOps("k", []); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.zrandmemberOne("k"); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.lpopCount("k", 2); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.hrandfieldCount("k", 2); } catch (e: UnavailableNodeException) { hit += 1 }
        try { c.zrankWithScore("k", "m"); } catch (e: UnavailableNodeException) { hit += 1 }
        @Assert(6, hit)
    }
}
