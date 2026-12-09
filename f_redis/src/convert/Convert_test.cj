package fountain::f_redis.convert

import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.*
import std.collection.{ArrayList, HashMap, HashSet}
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Convert_test {
    private func bulk(s: String): Reply {
        return ReplyBulk(s.toArray())
    }

    private func arr(items: Array<Reply>): Reply {
        let list = ArrayList<Reply>()
        for (i in items) {
            list.add(i)
        }
        return ReplyArray(list)
    }

    @TestCase
    public func stringFromBulk(): Unit {
        @Assert(Some("v"), asString(bulk("v")))
        @Assert(None, asString(ReplyNull()))
    }

    @TestCase
    public func stringFromSimple(): Unit {
        @Assert(Some("OK"), asString(ReplySimple("OK")))
    }

    @TestCase
    public func stringRejectsInteger(): Unit {
        try {
            asString(ReplyInteger(1))
            @Fail("expected RedisErrorException")
        } catch (e: RedisErrorException) {}
    }

    @TestCase
    public func intFromInteger(): Unit {
        @Assert(42, asInt(ReplyInteger(42)))
        @Assert(0, asInt(ReplyNull()))
    }

    @TestCase
    public func intFromStringDigits(): Unit {
        @Assert(7, asInt(bulk("7")))
    }

    @TestCase
    public func floatFromDoubleAndString(): Unit {
        @Assert(1.5, asFloat(ReplyDouble(1.5)))
        @Assert(2.25, asFloat(bulk("2.25")))
        @Assert(0.0, asFloat(ReplyNull()))
    }

    @TestCase
    public func boolFromStatusAndInteger(): Unit {
        @Assert(true, asBool(ReplySimple("OK")))
        @Assert(false, asBool(ReplyNull()))
        @Assert(true, asBool(ReplyInteger(1)))
        @Assert(false, asBool(ReplyInteger(0)))
    }

    @TestCase
    public func boolFromResp3Boolean(): Unit {
        @Assert(true, asBool(ReplyBool(true)))
    }

    @TestCase
    public func stringListSkipsNulls(): Unit {
        let r = arr([bulk("a"), ReplyNull(), bulk("c")])
        let out = asStringList(r)
        @Assert(2, out.size)
        @Assert("a", out[0])
        @Assert("c", out[1])
    }

    @TestCase
    public func stringListFromSet(): Unit {
        let items = ArrayList<Reply>()
        items.add(bulk("x"))
        items.add(bulk("y"))
        let out = asStringList(ReplySet(items))
        @Assert(2, out.size)
    }

    @TestCase
    public func stringMapFromMap(): Unit {
        let pairs = ArrayList<(Reply, Reply)>()
        pairs.add((bulk("k"), bulk("v")))
        let m = asStringMap(ReplyMap(pairs))
        @Assert(1, m.size)
        @Assert(Some("v"), m.get("k"))
    }

    @TestCase
    public func stringSetFromArray(): Unit {
        let s = asStringSet(arr([bulk("a"), bulk("b"), bulk("a")]))
        @Assert(2, s.size)
        @Assert(true, s.contains("a"))
    }

    @TestCase
    public func pairsFromNestedArray(): Unit {
        let inner = ArrayList<Reply>()
        inner.add(bulk("m1"))
        inner.add(bulk("1.5"))
        let outer = ArrayList<Reply>()
        outer.add(ReplyArray(inner))
        let pairs = asScoredPairs(ReplyArray(outer))
        @Assert(1, pairs.size)
        @Assert("m1", pairs[0][0])
        @Assert(1.5, pairs[0][1])
    }

    @TestCase
    public func scoredPairsRejectsFlatArray(): Unit {
        try {
            asScoredPairs(arr([bulk("m1"), bulk("1.5")]))
            @Fail("扁平数组应被拒绝（先经 normalizeReply 归一）")
        } catch (e: RedisErrorException) {}
    }

    @TestCase
    public func wrongShapeRejected(): Unit {
        try {
            asStringList(ReplyInteger(3))
            @Fail("expected RedisErrorException")
        } catch (e: RedisErrorException) {}
    }
}
