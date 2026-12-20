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
import fountain::f_redis.exception.RedisErrorException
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
        var rejected = false
        var message = ""
        try {
            let _ = d.next()
        } catch (e: RedisErrorException) {
            rejected = true
            message = e.message
        }
        @Assert(true, rejected)
        @Assert("unsupported RESP2 prefix: 37", message)
    }

    /** V6：RESP2 bulk 声明超限时在等待数据前立即拒绝。 */
    @TestCase
    public func oversizedBulkLengthRejectedBeforeData(): Unit {
        let d = Resp2Decoder()
        d.feed(("$" + (MAX_RESP_BULK + 1).toString() + "\r\n").toArray())
        var rejected = false
        try {
            let _ = d.next()
        } catch (e: RedisErrorException) {
            rejected = e.message.contains("bulk length exceeds limit")
        }
        @Assert(true, rejected)
    }
}
