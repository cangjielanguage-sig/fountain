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
    public func stringListRejectsNulls(): Unit {
        let r = arr([bulk("a"), ReplyNull(), bulk("c")])
        var rejected = false
        try {
            let _ = asStringList(r)
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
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

    @TestCase
    public func cursorPairsAndOptKeyList(): Unit {
        let flat = arr([bulk("f1"), bulk("v1"), bulk("f2"), bulk("v2")])
        let (cur, pairs) = asCursorPairs(arr([bulk("0"), flat]))
        @Assert(0, cur)
        @Assert(2, pairs.size)
        @Assert("f1", pairs[0][0])
        @Assert("v2", pairs[1][1])
        @Assert(true, asOptKeyList(ReplyNull()).isNone())
        let some = asOptKeyList(arr([bulk("lk"), arr([bulk("a"), bulk("b")])]))
        @Assert(true, some.isSome())
        @Assert("lk", some.getOrThrow()[0])
        @Assert(2, some.getOrThrow()[1].size)
    }

    @TestCase
    public func optKeyScoredAndOptFloatListAndIntPairs(): Unit {
        let scored = ArrayList<Reply>()
        scored.add(arr([bulk("m1"), bulk("1.5")]))
        scored.add(arr([bulk("m2"), bulk("2.5")]))
        let z = asOptKeyScored(arr([bulk("zk"), ReplyArray(scored)]))
        @Assert(true, z.isSome())
        @Assert("zk", z.getOrThrow()[0])
        @Assert(1.5, z.getOrThrow()[1][0][1])
        @Assert(true, asOptKeyScored(ReplyNull()).isNone())
        let scores = asOptFloatList(arr([bulk("1.5"), ReplyNull(), bulk("2.5")]))
        @Assert(3, scores.size)
        @Assert(Some(1.5), scores[0])
        @Assert(true, scores[1].isNone())
        let hist = asIntPairList(arr([arr([ReplyInteger(100), ReplyInteger(3)]),
                                      arr([ReplyInteger(200), ReplyInteger(9)])]))
        @Assert(2, hist.size)
        @Assert(200, hist[1][0])
        @Assert(9, hist[1][1])
    }

    @TestCase
    public func optIntFloatAndOptStringListPreserveNulls(): Unit {
        @Assert(true, asOptIntFloat(ReplyNull()).isNone())
        let rs = asOptIntFloat(arr([ReplyInteger(2), bulk("1.25")]))
        @Assert(true, rs.isSome())
        @Assert(2, rs.getOrThrow()[0])
        @Assert(1.25, rs.getOrThrow()[1])
        let list = asOptStringList(arr([bulk("a"), ReplyNull(), bulk("c")]))
        @Assert(3, list.size)
        @Assert(Some("a"), list[0])
        @Assert(true, list[1].isNone())
        @Assert(Some("c"), list[2])
    }
    @TestCase
    public func strictFloatAndMapNullContracts(): Unit {
        @Assert(1e-5, asFloat(bulk("1e-05")))
        @Assert(1.5e10, asFloat(bulk("1.5e+10")))
        @Assert(true, asFloat(bulk("inf")) > 1e300)
        @Assert(true, asFloat(bulk("-inf")) < -1e300)
        @Assert(true, asFloat(bulk("nan")).isNaN())
        var bad = false
        try { asFloat(bulk("1.5abc")) } catch (e: RedisErrorException) { bad = true }
        @Assert(true, bad)
        var mapNullRejected = false
        let pairs = ArrayList<(Reply, Reply)>()
        pairs.add((ReplyNull(), bulk("v")))
        try { asStringMap(ReplyMap(pairs)) } catch (e: RedisErrorException) { mapNullRejected = true }
        @Assert(true, mapNullRejected)
        var oddRejected = false
        try { asStringIntPairs(arr([bulk("k")])) } catch (e: RedisErrorException) { oddRejected = true }
        @Assert(true, oddRejected)
    }

}
