package fountain::f_redis.resp

import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class RespTypes_test {
    @TestCase
    public func nullReplyIsNull(): Unit {
        @Assert(true, ReplyNull().isNull())
        @Assert(false, ReplySimple("OK").isNull())
    }

    @TestCase
    public func scalarRepliesCarryValue(): Unit {
        @Assert("OK", ReplySimple("OK").text)
        @Assert(42, ReplyInteger(42).value)
        @Assert(1.5, ReplyDouble(1.5).value)
        @Assert(true, ReplyBool(true).value)
        @Assert("ERR bad", ReplyError("ERR bad").message)
    }

    @TestCase
    public func aggregateRepliesCarryItems(): Unit {
        let items = ArrayList<Reply>()
        items.add(ReplyInteger(1))
        items.add(ReplyInteger(2))
        @Assert(2, ReplyArray(items).items.size)

        let pairs = ArrayList<(Reply, Reply)>()
        pairs.add((ReplySimple("k"), ReplySimple("v")))
        @Assert(1, ReplyMap(pairs).pairs.size)

        @Assert(2, ReplySet(items).items.size)
    }

    @TestCase
    public func protocolHasTwoValues(): Unit {
        @Assert(false, RespProtocol.Resp2 == RespProtocol.Resp3)
    }
}
