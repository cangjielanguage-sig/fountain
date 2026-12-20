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
package fountain::f_redis.pool

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException
import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/**
 * 命令层线协议拼装回归：
 * - 计数前缀（numkeys/numfields/nummembers/numranges）由集合长度推导并真正发到参数里；
 * - 多态命令变体方法纳入 Command 后经池委派仍打到 SingleClient 并拼出正确参数。
 */
@Test
public class CommandWire_test {
    private func joined(last: AtomicReference<Box<ArrayList<String>>>): String {
        let arr = last.load().value
        var out = ""
        for (i in 0..arr.size) {
            if (i > 0) {
                out += "|"
            }
            out += arr[i]
        }
        return out
    }

    @TestCase
    public func countPrefixesAndVariantDelegation(): Unit {
        let last = AtomicReference<Box<ArrayList<String>>>(Box<ArrayList<String>>(ArrayList<String>()))
        let fake = TestFakeRedis({ c: String, args: ArrayList<String> =>
            let snap = ArrayList<String>()
            for (a in args) {
                snap.add(a)
            }
            last.store(Box<ArrayList<String>>(snap))
            let reply: String = if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "LMPOP") {
                "*2\r\n$1\r\nk\r\n*1\r\n$1\r\nv\r\n"
            } else if (c == "ZINTER") {
                "*0\r\n"
            } else if (c == "SINTERCARD") {
                ":1\r\n"
            } else if (c == "HEXPIRE") {
                "*1\r\n:1\r\n"
            } else if (c == "SADDEX") {
                ":1\r\n"
            } else if (c == "HGETDEL") {
                "*1\r\n$1\r\nv\r\n"
            } else if (c == "HSETEX") {
                ":1\r\n"
            } else if (c == "MSETEX") {
                ":1\r\n"
            } else if (c == "TRIMSLOTS") {
                ":1\r\n"
            } else if (c == "SORT") {
                ":1\r\n"
            } else if (c == "BITFIELD") {
                "*0\r\n"
            } else if (c == "LPOP") {
                "*1\r\n$1\r\na\r\n"
            } else if (c == "ZRANDMEMBER") {
                "$1\r\nz\r\n"
            } else {
                "+OK\r\n"
            }
            reply
        })
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port),
                                      initSize: 1, minSize: 1, maxSize: 1,
                                      commandTimeout: Some(2 * Duration.second))
        try {
        let popped = pool.lmpop(["a", "b"], left: true)
        @Assert(true, popped.isSome())
        @Assert("LMPOP|2|a|b|LEFT", joined(last))
        @Assert(0, pool.zinter(["z1", "z2"]).size)
        @Assert("ZINTER|2|z1|z2", joined(last))
        @Assert(1, pool.sintercard(["s1", "s2"], limit: Some(3)))
        @Assert("SINTERCARD|2|s1|s2|LIMIT|3", joined(last))
        @Assert(1, pool.hexpire("h", 100, ["f1", "f2"]).size)
        @Assert("HEXPIRE|h|100|FIELDS|2|f1|f2", joined(last))
        @Assert(1, pool.saddex("s", ["m1", "m2"]))
        @Assert("SADDEX|s|MEMBERS|2|m1|m2", joined(last))
        @Assert(1, pool.hgetdel("h", ["f1", "f2"]).size)
        @Assert("HGETDEL|h|FIELDS|2|f1|f2", joined(last))
        @Assert(1, pool.hsetex("h", [("f1", "v1"), ("f2", "v2")]))
        @Assert("HSETEX|h|FIELDS|2|f1|v1|f2|v2", joined(last))
        @Assert(true, pool.msetex([("k1", "v1"), ("k2", "v2")]))
        @Assert("MSETEX|2|k1|v1|k2|v2", joined(last))
        @Assert(true, pool.trimslots([(0, 100)]))
        @Assert("TRIMSLOTS|RANGES|1|0|100", joined(last))
        // 多态变体方法（已进入 Command）经池委派
        @Assert(1, pool.sortStore("k", "dst", alphaSorting: true))
        @Assert("SORT|k|ALPHA|STORE|dst", joined(last))
        @Assert(0, pool.bitfieldOps("k", []).size)
        @Assert("BITFIELD|k", joined(last))
        @Assert(1, pool.lpopCount("l", 2).size)
        @Assert("LPOP|l|2", joined(last))
        @Assert(Some("z"), pool.zrandmemberOne("z"))
        @Assert("ZRANDMEMBER|z", joined(last))
        } finally {
            pool.close()
            fake.close()
        }
    }
    @TestCase
    public func optionGroupsMillisAndMutualExclusion(): Unit {
        let last = AtomicReference<Box<ArrayList<String>>>(Box<ArrayList<String>>(ArrayList<String>()))
        let fake = TestFakeRedis({ c: String, args: ArrayList<String> =>
            let snap = ArrayList<String>()
            for (a in args) { snap.add(a) }
            last.store(Box<ArrayList<String>>(snap))
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "ZINTER") { "*0\r\n" }
            else if (c == "CLIENT" && args.size > 1 && args[1] == "UNBLOCK") { ":0\r\n" }
            else if (c == "JSON.GET") { "$7\r\n{\"a\":1}\r\n" }
            else if (c == "JSON.ARRLEN") { ":3\r\n" }
            else { "+OK\r\n" }
        })
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port),
                                      initSize: 1, minSize: 1, maxSize: 1,
                                      commandTimeout: Some(2 * Duration.second))
        try {
        @Assert(0, pool.zinter(["z1", "z2"], min: true).size)
        @Assert(true, joined(last).contains("AGGREGATE|MIN"))
        var rejected = false
        try {
            let _ = pool.zinter(["z1", "z2"], sum: true, min: true)
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
        @Assert(true, pool.clientPause(2 * Duration.second))
        @Assert("CLIENT|PAUSE|2000", joined(last))
        @Assert(true, pool.clientUnblock(7, timeout: true) >= 0)
        @Assert("CLIENT|UNBLOCK|7|TIMEOUT", joined(last))
        @Assert(true, pool.ftCreate("idx", "f", hash: true, enable: true))
        @Assert(true, joined(last).contains("ON|HASH"))
        @Assert(true, joined(last).contains("INDEXALL|ENABLE"))
        let js = pool.jsonSet("k", "$", "{}")
        @Assert(true, js.isSome())
        let jl = pool.jsonArrlen("k")
        @Assert(true, jl.isSome())
        @Assert("3", jl.getOrThrow().toString())
        let jg = pool.jsonGet("k")
        @Assert(true, jg.isSome())
        @Assert("{\"a\":1}", jg.getOrThrow().toString())
        } finally {
            pool.close()
            fake.close()
        }
    }

    /** T8.1：可重复参数一次携带全部组（GEOADD / JSON.MSET / TS.MADD）。 */
    @TestCase
    public func multiGroupRepeatedParametersSendAllGroups(): Unit {
        let last = AtomicReference<Box<ArrayList<String>>>(Box<ArrayList<String>>(ArrayList<String>()))
        let fake = TestFakeRedis({ c: String, args: ArrayList<String> =>
            let snap = ArrayList<String>()
            for (a in args) { snap.add(a) }
            last.store(Box<ArrayList<String>>(snap))
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GEOADD") { ":2\r\n" }
            else if (c == "JSON.MSET") { "+OK\r\n" }
            else if (c == "TS.MADD") { "*3\r\n:1\r\n:2\r\n:3\r\n" }
            else { "+OK\r\n" }
        })
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port),
                                      initSize: 1, minSize: 1, maxSize: 1,
                                      commandTimeout: Some(2 * Duration.second))
        try {
            @Assert(2, pool.geoadd("g", [(13.5, 38.25, "Palermo"), (15.25, 37.75, "Catania")]))
            @Assert("GEOADD|g|13.500000|38.250000|Palermo|15.250000|37.750000|Catania", joined(last))
            let js = pool.jsonMset([("k1", "$.a", "1"), ("k2", "$.b", "2")])
            @Assert(true, js.isSome())
            @Assert("JSON.MSET|k1|$.a|1|k2|$.b|2", joined(last))
            @Assert(3, pool.tsMadd([("ts1", "1000", 1.5), ("ts2", "2000", 2.5), ("ts3", "3000", 3.5)]).size)
            @Assert("TS.MADD|ts1|1000|1.500000|ts2|2000|2.500000|ts3|3000|3.500000", joined(last))
        } finally {
            pool.close()
            fake.close()
        }
    }

    /** T8.2：互斥选项在发送前拒绝（SET NX/XX、BLMOVE LEFT/RIGHT、BITOP 多操作符）。 */
    @TestCase
    public func mutuallyExclusiveOptionsAreRejected(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else { "+OK\r\n" }
        })
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port),
                                      initSize: 1, minSize: 1, maxSize: 1,
                                      commandTimeout: Some(2 * Duration.second))
        try {
            var rejected = 0
            try {
                let _ = pool.set("k", "v", nx: true, xx: true)
            } catch (e: RedisErrorException) {
                rejected += 1
            }
            try {
                let _ = pool.blmove("src", "dst", 1 * Duration.second, left: true, right: true)
            } catch (e: RedisErrorException) {
                rejected += 1
            }
            try {
                let _ = pool.bitop("dst", ["a", "b"], and: true, or: true)
            } catch (e: RedisErrorException) {
                rejected += 1
            }
            @Assert(3, rejected)
        } finally {
            pool.close()
            fake.close()
        }
    }

    /** T8.3：毫秒超时与特殊令牌编码（WAIT/WAITAOF/MIGRATE/FT.AGGREGATE TIMEOUT/TS.ADD BLOCK）。 */
    @TestCase
    public func millisecondTimeoutsAndSpecialTokensEncoding(): Unit {
        let last = AtomicReference<Box<ArrayList<String>>>(Box<ArrayList<String>>(ArrayList<String>()))
        let fake = TestFakeRedis({ c: String, args: ArrayList<String> =>
            if (c != "HELLO" && c != "PING") {
                let snap = ArrayList<String>()
                for (a in args) { snap.add(a) }
                last.store(Box<ArrayList<String>>(snap))
            }
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "WAIT") { ":1\r\n" }
            else if (c == "WAITAOF") { "*2\r\n:1\r\n:1\r\n" }
            else if (c == "MIGRATE") { "+OK\r\n" }
            else if (c == "FT.AGGREGATE") { "*0\r\n" }
            else if (c == "TS.ADD") { ":1\r\n" }
            else if (c == "TS.READ") { "*0\r\n" }
            else { "+OK\r\n" }
        })
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port),
                                      initSize: 1, minSize: 1, maxSize: 1,
                                      commandTimeout: Some(2 * Duration.second))
        try {
            @Assert(1, pool.wait(2, 1500 * Duration.millisecond))
            @Assert("WAIT|2|1500", joined(last))
            @Assert(2, pool.waitaof(1, 2, 250 * Duration.millisecond).size)
            @Assert("WAITAOF|1|2|250", joined(last))
            @Assert(true, pool.migrate("127.0.0.1", 6380, 0, 500 * Duration.millisecond, key: Some("k")))
            @Assert("MIGRATE|127.0.0.1|6380|k|0|500", joined(last))
            @Assert(0, pool.ftAggregate("idx", "*", timeout: 75 * Duration.millisecond).size)
            @Assert("FT.AGGREGATE|idx|*|TIMEOUT|75", joined(last))
            @Assert(1, pool.tsAdd("ts", "1700000000000", 1.5, duplicatePolicyBLOCK: true))
            @Assert("TS.ADD|ts|1700000000000|1.500000|DUPLICATE_POLICY|BLOCK", joined(last))
            let tsr = pool.tsRead("ts", "*", blockMilliseconds: Some(1200))
            @Assert(false, tsr.isError())
            @Assert("TS.READ|ts|*|BLOCK|1200", joined(last))
        } finally {
            pool.close()
            fake.close()
        }
    }

    /** T8.4：LCS 默认/LEN/IDX 回复经 PendingReply 正确读取。 */
    @TestCase
    public func lcsRepliesAreReadableThroughPendingReply(): Unit {
        let fake = TestFakeRedis({ c: String, args: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "LCS") {
                if (args.contains("IDX")) {
                    "%2\r\n" +
                    "$7\r\nmatches\r\n" +
                    "*2\r\n" +
                    "*2\r\n*2\r\n:4\r\n:7\r\n*2\r\n:5\r\n:8\r\n" +
                    "*2\r\n*2\r\n:2\r\n:3\r\n*2\r\n:0\r\n:1\r\n" +
                    "$3\r\nlen\r\n" +
                    ":6\r\n"
                } else if (args.contains("LEN")) {
                    ":6\r\n"
                } else {
                    "$6\r\nmytext\r\n"
                }
            } else { "+OK\r\n" }
        })
        let pool = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port),
                                      initSize: 1, minSize: 1, maxSize: 1,
                                      commandTimeout: Some(2 * Duration.second))
        try {
            let plain = pool.lcs("k1", "k2")
            @Assert(false, plain.isError())
            @Assert(Some("mytext"), plain.text())
            let len = pool.lcs("k1", "k2", len: true)
            @Assert(false, len.isError())
            @Assert(6, len.number())
            let idx = pool.lcs("k1", "k2", idx: true)
            @Assert(false, idx.isError())
            @Assert(false, idx.isNull())
            let top = idx.elements()
            @Assert(4, top.size)
            @Assert(Some("matches"), top[0].text())
            let matches = top[1].elements()
            @Assert(2, matches.size)
            let first = matches[0].elements()
            @Assert(2, first.size)
            let seg0 = first[0].elements()
            @Assert(2, seg0.size)
            @Assert(4, seg0[0].number())
            @Assert(7, seg0[1].number())
            let seg1 = first[1].elements()
            @Assert(5, seg1[0].number())
            @Assert(8, seg1[1].number())
            @Assert(Some("len"), top[2].text())
            @Assert(6, top[3].number())
        } finally {
            pool.close()
            fake.close()
        }
    }

}
