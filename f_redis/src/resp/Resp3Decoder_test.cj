package fountain::f_redis.resp

import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Resp3Decoder_test {
    private func decodeOne(text: String): ?Reply {
        let d = Resp3Decoder()
        d.feed(text.toArray())
        return d.next()
    }

    @TestCase
    public func double(): Unit {
        let r = decodeOne(",1.5\r\n")
        if (let Some(x) <- r) {
            if (let v: ReplyDouble <- x) {
                @Assert(1.5, v.value)
            } else {
                @Fail("expected ReplyDouble")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func boolean(): Unit {
        let rt = decodeOne("#t\r\n")
        let rf = decodeOne("#f\r\n")
        if (let Some(x) <- rt) {
            if (let v: ReplyBool <- x) {
                @Assert(true, v.value)
            } else {
                @Fail("expected ReplyBool")
            }
        } else {
            @Fail("expected a reply")
        }
        if (let Some(x) <- rf) {
            if (let v: ReplyBool <- x) {
                @Assert(false, v.value)
            } else {
                @Fail("expected ReplyBool")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func nullValue(): Unit {
        let r = decodeOne("_\r\n")
        if (let Some(x) <- r) {
            @Assert(true, x.isNull())
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func bigNumberAndVerbatim(): Unit {
        let b = decodeOne("(12345678901234567890\r\n")
        if (let Some(x) <- b) {
            if (let v: ReplyBigNumber <- x) {
                @Assert("12345678901234567890", v.text)
            } else {
                @Fail("expected ReplyBigNumber")
            }
        } else {
            @Fail("expected a reply")
        }
        let v = decodeOne("=8\r\ntxt:helo\r\n")
        if (let Some(x) <- v) {
            if (let s: ReplyVerbatim <- x) {
                @Assert(4, s.text.size)
            } else {
                @Fail("expected ReplyVerbatim")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func blobError(): Unit {
        let r = decodeOne("!21\r\nSYNTAX invalid syntax\r\n")
        if (let Some(x) <- r) {
            if (let e: ReplyError <- x) {
                @Assert(true, e.message.size > 0)
            } else {
                @Fail("expected ReplyError")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func mapReply(): Unit {
        let r = decodeOne("%2\r\n+a\r\n:1\r\n+b\r\n:2\r\n")
        if (let Some(x) <- r) {
            if (let m: ReplyMap <- x) {
                @Assert(2, m.pairs.size)
                // 键值顺序必须是 key 在前：构造式初始化里 (parse(), parse()) 依赖求值顺序
                if (let k: ReplySimple <- m.pairs[0][0]) {
                    @Assert("a", k.text)
                } else {
                    @Fail("键应为简单串 a")
                }
                if (let v: ReplyInteger <- m.pairs[0][1]) {
                    @Assert(1, v.value)
                } else {
                    @Fail("值应为整数 1")
                }
            } else {
                @Fail("expected ReplyMap")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func setReply(): Unit {
        let r = decodeOne("~2\r\n+a\r\n+b\r\n")
        if (let Some(x) <- r) {
            if (let s: ReplySet <- x) {
                @Assert(2, s.items.size)
            } else {
                @Fail("expected ReplySet")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func pushReply(): Unit {
        let r = decodeOne(">2\r\n+message\r\n+x\r\n")
        if (let Some(x) <- r) {
            if (let p: ReplyPush <- x) {
                @Assert(2, p.items.size)
            } else {
                @Fail("expected ReplyPush")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func attributeAttachesToNextFrame(): Unit {
        let r = decodeOne("|1\r\n+key\r\n+val\r\n:5\r\n")
        if (let Some(x) <- r) {
            if (let i: ReplyInteger <- x) {
                @Assert(5, i.value)
                @Assert(1, x.attributes().size)
                // 属性键值顺序同样依赖求值顺序
                if (let k: ReplySimple <- x.attributes()[0][0]) {
                    @Assert("key", k.text)
                } else {
                    @Fail("属性键应为简单串 key")
                }
            } else {
                @Fail("expected ReplyInteger after attribute")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func unknownPrefixRejected(): Unit {
        let d = Resp3Decoder()
        d.feed("Q1\r\n".toArray())
        try {
            d.next()
            @Fail("expected an exception for unknown prefix")
        } catch (e: Exception) {
            @Assert(true, e is Exception)
        }
    }

    @TestCase
    public func fragmentedArrival(): Unit {
        let d = Resp3Decoder()
        let text = "%1\r\n+k\r\n,2.5\r\n"
        for (i in 0..text.size) {
            d.feed(text[i..i + 1].toArray())
            let r = d.next()
            if (i < text.size - 1) {
                @Assert(true, r.isNone())
            } else {
                @Assert(false, r.isNone())
            }
        }
    }
}
