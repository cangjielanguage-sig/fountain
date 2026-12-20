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
package fountain::f_redis.value

import fountain::f_base.UnsafeBytes
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.{Reply, ReplyArray, ReplyBulk, ReplyDouble, ReplyInteger, ReplyNull}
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

    @TestCase
    public func clusterSlotsParseMasterAndReplicas(): Unit {
        let nodeA = arr([bulk("127.0.0.1"), ReplyInteger(7000), bulk("id-a")])
        let nodeB = arr([bulk("127.0.0.1"), ReplyInteger(7001), bulk("id-b")])
        let nodeC = arr([bulk("127.0.0.2"), ReplyInteger(7002), bulk("id-c")])
        let slots = arr([
            arr([ReplyInteger(0), ReplyInteger(5460), nodeA, nodeB]),
            arr([ReplyInteger(5461), ReplyInteger(10922), nodeC])
        ])
        let parsed = asClusterSlots(slots)
        @Assert(2, parsed.size)
        @Assert(0, parsed[0].start)
        @Assert(5460, parsed[0].end)
        @Assert(7000, parsed[0].master.port)
        @Assert("id-a", parsed[0].master.id)
        @Assert("127.0.0.1:7000", parsed[0].master.endpoint())
        @Assert(1, parsed[0].replicas.size)
        @Assert(7001, parsed[0].replicas[0].port)
        @Assert(true, parsed[0].contains(100))
        @Assert(false, parsed[0].contains(6000))
        @Assert(0, parsed[1].replicas.size)
    }

    @TestCase
    public func searchResultParsesDocsAndOptionalFields(): Unit {
        let doc1 = arr([bulk("title"), bulk("hello"), bulk("__score"), ReplyDouble(0.75)])
        let reply = arr([ReplyInteger(2), bulk("doc:1"), doc1, bulk("doc:2")])
        let r = asSearchResult(reply)
        @Assert(2, r.total)
        @Assert(2, r.docs.size)
        @Assert("doc:1", r.docs[0].id)
        @Assert(Some("hello"), r.docs[0].field("title"))
        @Assert(Some(0.75), r.docs[0].score)
        @Assert(true, r.docs[0].payload.isNone())
        // NOCONTENT：第二个文档没有字段数组
        @Assert("doc:2", r.docs[1].id)
        @Assert(0, r.docs[1].fields.size)
        @Assert(true, r.docs[1].score.isNone())
    }

    @TestCase
    public func scoreAsBulkTextParsesToFloat(): Unit {
        // RESP2 下 WITHSCORES 的分数以批量串返回
        let doc = arr([bulk("title"), bulk("t"), bulk("__score"), bulk("0.5")])
        let r = asSearchResult(arr([ReplyInteger(1), bulk("d1"), doc]))
        @Assert(Some(0.5), r.docs[0].score)
    }

    @TestCase
    public func geoResultsParseDistanceAndCoords(): Unit {
        let detailed = arr([bulk("a"), bulk("1.5"), arr([bulk("13.36"), bulk("38.11")])])
        let plain = arr([bulk("b")])
        let list = asGeoResults(arr([detailed, plain]))
        @Assert(2, list.size)
        @Assert("a", list[0].member)
        @Assert(Some(1.5), list[0].dist)
        match (list[0].coords) {
            case Some(c) => @Assert(13.36, c[0])
            case None => @Fail("应有坐标")
        }
        @Assert("b", list[1].member)
        @Assert(true, list[1].dist.isNone())
        @Assert(true, list[1].coords.isNone())
    }

    @TestCase
    public func bitfieldOpBuildsArgs(): Unit {
        @Assert("GET u8 0", BitfieldOp.get("u8", 0).text())
        @Assert("SET u8 0 255", BitfieldOp.set("u8", 0, 255).text())
        @Assert("INCRBY u8 8 3", BitfieldOp.incrBy("u8", 8, 3).text())
        @Assert("OVERFLOW SAT", BitfieldOp.overflow("SAT").text())
    }

    @TestCase
    public func bitfieldResultsMayContainNull(): Unit {
        // BITFIELD 的 nil 结果用 ReplyNull 表达
        let r = asOptIntList(arr([ReplyInteger(1), ReplyNull(), ReplyInteger(2)]))
        @Assert(3, r.size)
        @Assert(Some(1), r[0])
        @Assert(true, r[1].isNone())
        @Assert(Some(2), r[2])
    }

    @TestCase
    public func luaValueNestsArrays(): Unit {
        let inner = arr([ReplyInteger(1), bulk("two")])
        let v = asLuaValue(arr([inner, ReplyInteger(3)]))
        @Assert(false, v.isNull())
        match (v.items()) {
            case Some(list) =>
                @Assert(2, list.size)
                @Assert(Some(3), list[1].integer())
                match (list[0].items()) {
                    case Some(deep) => @Assert(Some("two"), deep[1].str())
                    case None => @Fail("应可递归取子数组")
                }
            case None => @Fail("应识别为数组")
        }
    }

    @TestCase
    public func luaValueNullAndScalars(): Unit {
        let n = asLuaValue(ReplyNull())
        @Assert(true, n.isNull())
        @Assert(true, n.integer().isNone())
        let s = asLuaValue(bulk("hello"))
        @Assert(Some("hello"), s.str())
        @Assert(true, s.items().isNone())
    }

    @TestCase
    public func slowlogEntryParsesSixTupleAndOldFourTuple(): Unit {
        let modern = arr([ReplyInteger(1), ReplyInteger(1700000000), ReplyInteger(42),
                          arr([bulk("GET"), bulk("k")]), bulk("127.0.0.1:5000"), bulk("app")])
        let legacy = arr([ReplyInteger(2), ReplyInteger(1700000001), ReplyInteger(7), arr([bulk("SET")])])
        let list = asSlowlogEntries(arr([modern, legacy]))
        @Assert(2, list.size)
        @Assert(42, list[0].durationMicros)
        @Assert(2, list[0].commands.size)
        @Assert(Some("app"), list[0].clientName)
        @Assert(true, list[1].clientAddr.isNone())
        @Assert(true, list[1].clientName.isNone())
    }

    @TestCase
    public func moduleListParsesFlatMaps(): Unit {
        let m = arr([bulk("name"), bulk("search"), bulk("ver"), bulk("20800")])
        let list = asFlatMapList(arr([m]))
        @Assert(1, list.size)
        @Assert(Some("search"), list[0].get("name"))
        @Assert(Some("20800"), list[0].get("ver"))
    }
    @TestCase
    public func luaScalarIsNotArrayAndStrReturnsNone(): Unit {
        let n = asLuaValue(ReplyInteger(1))
        @Assert(false, n.isArray())
        @Assert(true, n.str().isNone())
        let m = asLuaValue(ReplyNull())
        @Assert(false, m.isArray())
    }

    @TestCase
    public func flatMapRejectsNullKeyOddLengthAndSkipsUnexpressibleValues(): Unit {
        var rejected = false
        try {
            asFlatMap(arr([ReplyNull(), bulk("v")]))
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
        rejected = false
        try {
            asFlatMap(arr([bulk("dangling")]))
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
        // null / 嵌套数组在扁平 Map<String,String> 中无对应表达：跳过而非伪造空串
        let m = asFlatMap(arr([bulk("ok"), bulk("v"), bulk("nil"), ReplyNull(),
                              bulk("nested"), arr([bulk("inner")])]))
        @Assert(1, m.size)
        @Assert(Some("v"), m.get("ok"))
        @Assert(true, m.get("nil").isNone())
        @Assert(true, m.get("nested").isNone())
    }

    @TestCase
    public func stringIntMapRejectsNullKeyValueAndOddLength(): Unit {
        var rejected = false
        try {
            asStringIntMap(arr([ReplyNull(), ReplyInteger(1)]))
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
        rejected = false
        try {
            asStringIntMap(arr([bulk("ch"), ReplyNull()]))
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
        rejected = false
        try {
            asStringIntMap(arr([bulk("ch")]))
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
    }

    @TestCase
    public func xpendingSummaryAndEntriesParse(): Unit {
        let consumers = arr([arr([bulk("c1"), ReplyInteger(2)])])
        let summary = arr([ReplyInteger(5), bulk("1-0"), bulk("9-0"), consumers])
        let r = asXPending(summary)
        @Assert(5, r.count)
        @Assert(Some("1-0"), r.minId)
        @Assert(1, r.consumers.size)
        @Assert("c1", r.consumers[0][0])
        let entries = arr([arr([bulk("1-0"), bulk("c1"), ReplyInteger(10), ReplyInteger(3)])])
        let e = asXPending(entries)
        @Assert(1, e.entries.size)
        @Assert(Some("c1"), Some(e.entries[0].consumer))
    }

}
