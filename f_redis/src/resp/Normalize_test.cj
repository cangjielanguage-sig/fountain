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
package fountain::f_redis.resp

import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Normalize_test {
    private func bulk(text: String): Reply {
        return ReplyBulk(text.toArray())
    }

    private func noArgs(): Array<String> {
        return Array<String>()
    }

    private func argv(a: String): Array<String> {
        return [a]
    }

    private func argv2(a: String, b: String): Array<String> {
        return [a, b]
    }

    private func argv3(a: String, b: String, c: String): Array<String> {
        return [a, b, c]
    }

    private func argv4(a: String, b: String, c: String, d: String): Array<String> {
        return [a, b, c, d]
    }

    private func arr(items: Array<Reply>): Reply {
        let list = ArrayList<Reply>()
        for (i in items) {
            list.add(i)
        }
        return ReplyArray(list)
    }

    @TestCase
    public func hgetallFlatBecomesMap(): Unit {
        let raw = arr([bulk("name"), bulk("ab"), bulk("age"), bulk("1")])
        let r = normalizeReply("HGETALL", noArgs(), raw)
        if (let m: ReplyMap <- r) {
            @Assert(2, m.pairs.size)
        } else {
            @Fail("expected ReplyMap")
        }
    }

    @TestCase
    public func hgetallMapIsIdempotent(): Unit {
        let pairs = ArrayList<(Reply, Reply)>()
        pairs.add((bulk("a"), bulk("1")))
        let raw = ReplyMap(pairs)
        let r = normalizeReply("HGETALL", noArgs(), raw)
        if (let m: ReplyMap <- r) {
            @Assert(1, m.pairs.size)
        } else {
            @Fail("expected ReplyMap")
        }
    }

    @TestCase
    public func configGetFlatBecomesMap(): Unit {
        let raw = arr([bulk("maxmemory"), bulk("0")])
        let r = normalizeReply("CONFIG GET", argv("maxmemory"), raw)
        if (let m: ReplyMap <- r) {
            @Assert(1, m.pairs.size)
        } else {
            @Fail("expected ReplyMap")
        }
    }

    @TestCase
    public func smembersBecomesSet(): Unit {
        let raw = arr([bulk("a"), bulk("b"), bulk("c")])
        let r = normalizeReply("SMEMBERS", noArgs(), raw)
        if (let s: ReplySet <- r) {
            @Assert(3, s.items.size)
        } else {
            @Fail("expected ReplySet")
        }
    }

    @TestCase
    public func sinterstoreIsNotNormalized(): Unit {
        let raw = arr([bulk("a")])
        let r = normalizeReply("SINTERSTORE", noArgs(), raw)
        if (let a: ReplyArray <- r) {
            @Assert(1, a.items.size)
        } else {
            @Fail("SINTERSTORE 不应归一为 set")
        }
    }

    @TestCase
    public func zrangeWithScoresBecomesPairs(): Unit {
        let raw = arr([bulk("m1"), bulk("1.5"), bulk("m2"), bulk("2.5")])
        let r = normalizeReply("ZRANGE", argv4("k", "0", "-1", "WITHSCORES"), raw)
        if (let a: ReplyArray <- r) {
            @Assert(2, a.items.size)
            if (let first: ReplyArray <- a.items[0]) {
                @Assert(2, first.items.size)
            } else {
                @Fail("expected pair array")
            }
        } else {
            @Fail("expected ReplyArray")
        }
    }

    @TestCase
    public func zrangeWithoutScoresStaysArray(): Unit {
        let raw = arr([bulk("m1"), bulk("m2")])
        let r = normalizeReply("ZRANGE", argv3("k", "0", "-1"), raw)
        if (let a: ReplyArray <- r) {
            @Assert(2, a.items.size)
            if (let item: ReplyBulk <- a.items[0]) {
                @Assert("m1", String.fromUtf8(item.bytes))
            } else {
                @Fail("expected flat array（不应折成 pair）")
            }
        } else {
            @Fail("expected ReplyArray")
        }
    }

    @TestCase
    public func zpopminBecomesPairs(): Unit {
        let raw = arr([bulk("m1"), bulk("1.5")])
        let r = normalizeReply("ZPOPMIN", noArgs(), raw)
        if (let a: ReplyArray <- r) {
            @Assert(1, a.items.size)
        } else {
            @Fail("expected ReplyArray")
        }
    }

    @TestCase
    public func nullPassesThrough(): Unit {
        let r = normalizeReply("HGETALL", noArgs(), ReplyNull())
        @Assert(true, r.isNull())
    }

    @TestCase
    public func oddLengthMapIsLeftAsIs(): Unit {
        let raw = arr([bulk("only-key")])
        let r = normalizeReply("HGETALL", noArgs(), raw)
        if (let a: ReplyArray <- r) {
            @Assert(1, a.items.size)
        } else {
            @Fail("奇数长度的扁平数组应原样返回")
        }
    }
}
