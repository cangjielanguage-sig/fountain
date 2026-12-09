package fountain::f_redis.resp

import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Resp2Decoder_test {
    private func decodeOne(text: String): ?Reply {
        let d = Resp2Decoder()
        d.feed(text.toArray())
        return d.next()
    }

    @TestCase
    public func simpleString(): Unit {
        let r = decodeOne("+OK\r\n")
        if (let Some(x) <- r) {
            if (let s: ReplySimple <- x) {
                @Assert("OK", s.text)
            } else {
                @Fail("expected ReplySimple")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func errorLine(): Unit {
        let r = decodeOne("-ERR unknown command 'foo'\r\n")
        if (let Some(x) <- r) {
            if (let e: ReplyError <- x) {
                @Assert("ERR unknown command 'foo'", e.message)
            } else {
                @Fail("expected ReplyError")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func integer(): Unit {
        let r = decodeOne(":-42\r\n")
        if (let Some(x) <- r) {
            if (let i: ReplyInteger <- x) {
                @Assert(-42, i.value)
            } else {
                @Fail("expected ReplyInteger")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func bulkString(): Unit {
        let r = decodeOne("$5\r\nhello\r\n")
        if (let Some(x) <- r) {
            if (let b: ReplyBulk <- x) {
                @Assert("hello", String.fromUtf8(b.bytes))
            } else {
                @Fail("expected ReplyBulk")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func nullBulkIsNull(): Unit {
        let r = decodeOne("$-1\r\n")
        if (let Some(x) <- r) {
            @Assert(true, x.isNull())
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func emptyBulkIsNotNull(): Unit {
        let r = decodeOne("$0\r\n\r\n")
        if (let Some(x) <- r) {
            @Assert(false, x.isNull())
            if (let b: ReplyBulk <- x) {
                @Assert(0, b.bytes.size)
            } else {
                @Fail("expected ReplyBulk")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func arrayOfIntegers(): Unit {
        let r = decodeOne("*3\r\n:1\r\n:2\r\n:3\r\n")
        if (let Some(x) <- r) {
            if (let a: ReplyArray <- x) {
                @Assert(3, a.items.size)
            } else {
                @Fail("expected ReplyArray")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func nullArrayIsNull(): Unit {
        let r = decodeOne("*-1\r\n")
        if (let Some(x) <- r) {
            @Assert(true, x.isNull())
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func nestedArray(): Unit {
        let r = decodeOne("*2\r\n*1\r\n$3\r\nfoo\r\n:7\r\n")
        if (let Some(x) <- r) {
            if (let a: ReplyArray <- x) {
                @Assert(2, a.items.size)
                if (let inner: ReplyArray <- a.items[0]) {
                    @Assert(1, inner.items.size)
                } else {
                    @Fail("expected inner array")
                }
            } else {
                @Fail("expected ReplyArray")
            }
        } else {
            @Fail("expected a reply")
        }
    }

    @TestCase
    public func fragmentedArrival(): Unit {
        let d = Resp2Decoder()
        let text = "+OK\r\n"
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

    @TestCase
    public func twoFramesInOneFeed(): Unit {
        let d = Resp2Decoder()
        d.feed("+OK\r\n:7\r\n".toArray())
        @Assert(false, d.next().isNone())
        @Assert(false, d.next().isNone())
        @Assert(true, d.next().isNone())
    }

    @TestCase
    public func invalidPrefixIsRejected(): Unit {
        let d = Resp2Decoder()
        d.feed("%2\r\n".toArray())
        try {
            d.next()
            @Fail("expected an exception for RESP3-only prefix")
        } catch (e: Exception) {
            @Assert(true, e is Exception)
        }
    }
}
