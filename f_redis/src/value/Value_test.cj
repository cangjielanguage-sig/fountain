package fountain::f_redis.value

import fountain::f_base.UnsafeBytes
import fountain::f_redis.resp.{Reply, ReplyArray, ReplyBulk, ReplyDouble, ReplyInteger}
import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Value_test {
    private func bulk(s: String): Reply {
        return ReplyBulk(s.unsafeBytes())
    }

    private func arr(items: Array<Reply>): Reply {
        let list = ArrayList<Reply>()
        for (i in items) {
            list.add(i)
        }
        return ReplyArray(list)
    }

    @TestCase
    public func streamEntryParsesIdAndOrderedFields(): Unit {
        let entry = arr([bulk("1-0"), arr([bulk("f1"), bulk("v1"), bulk("f2"), bulk("v2")])])
        let list = asStreamEntries(arr([entry]))
        @Assert(1, list.size)
        @Assert("1-0", list[0].id)
        @Assert(2, list[0].fields.size)
        @Assert("f1", list[0].fields[0][0])
        @Assert("v2", list[0].fields[1][1])
        @Assert(Some("v1"), list[0].field("f1"))
        @Assert(true, list[0].field("nope").isNone())
    }

    @TestCase
    public func streamEntryRejectsOddFieldCount(): Unit {
        let bad = arr([bulk("1-0"), arr([bulk("f1"), bulk("v1"), bulk("dangling")])])
        var failed = false
        try {
            asStreamEntries(arr([bad]))
        } catch (e: Exception) {
            failed = true
        }
        @Assert(true, failed)
    }

    @TestCase
    public func tsSampleParsesPair(): Unit {
        let sample = arr([ReplyInteger(1700000000000), ReplyDouble(3.25)])
        let list = asTsSamples(arr([sample]))
        @Assert(1, list.size)
        @Assert(1700000000000, list[0].timestamp)
        @Assert(3.25, list[0].value)
    }

    @TestCase
    public func rawEscapeHatchIsAvailable(): Unit {
        let entry = arr([bulk("2-0"), arr([bulk("k"), bulk("v")])])
        let list = asStreamEntries(arr([entry]))
        @Assert(false, list[0].raw().isError())
    }

    @TestCase
    public func jsonTextParsesToValue(): Unit {
        let parsed = asJson(bulk("{\"a\":1,\"b\":[true,null]}"))
        @Assert(false, parsed.isNone())
        match (parsed) {
            case Some(v) =>
                @Assert("{\"a\":1,\"b\":[true,null]}", v.toString())
            case None => @Fail("应为 JsonValue")
        }
    }
}
