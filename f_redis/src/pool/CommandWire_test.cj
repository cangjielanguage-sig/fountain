package fountain::f_redis.pool

import fountain::f_redis.config.EndpointConfig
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
        pool.close()
        fake.close()
    }
}
