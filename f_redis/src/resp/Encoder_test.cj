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

import fountain::f_redis.exception.RedisErrorException
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Encoder_test {
    private func text(a: Array<Byte>): String {
        return String.fromUtf8(a)
    }

    @TestCase
    public func encodesCommandAndArgs(): Unit {
        let a: Array<String> = ["k"]
        @Assert("*2\r\n$3\r\nGET\r\n$1\r\nk\r\n", text(encodeCommand("GET", a)))
    }

    @TestCase
    public func encodesWithoutArgs(): Unit {
        @Assert("*1\r\n$4\r\nPING\r\n", text(encodeCommand("PING", Array<String>())))
    }

    @TestCase
    public func emptyStringArgIsLengthZero(): Unit {
        let a: Array<String> = [""]
        @Assert("*2\r\n$3\r\nSET\r\n$0\r\n\r\n", text(encodeCommand("SET", a)))
    }

    @TestCase
    public func preservesBinaryBytes(): Unit {
        let arg: Array<Byte> = [UInt8(0), UInt8(255), UInt8(13), UInt8(10), UInt8(65)]
        let args: Array<Array<Byte>> = [arg]
        let out = encodeCommandBytes("SET", args)
        // "*2\r\n$3\r\nSET\r\n$5\r\n" 共 17 字节，随后是原样 5 字节内容 + CRLF
        @Assert(24, Int64(out.size))
        let body = out[17..22]
        @Assert(0, Int64(body[0]))
        @Assert(255, Int64(body[1]))
        @Assert(13, Int64(body[2]))
        @Assert(10, Int64(body[3]))
        @Assert(65, Int64(body[4]))
    }

    @TestCase
    public func crlfInsideValueIsNotEscaped(): Unit {
        let a: Array<String> = ["a\r\nb"]
        let out = text(encodeCommand("SET", a))
        @Assert("*2\r\n$3\r\nSET\r\n$4\r\na\r\nb\r\n", out)
    }

    @TestCase
    public func oversizedArgIsRejected(): Unit {
        var bigValue = ""
        for (_ in 0..64) {
            bigValue = bigValue + "x"
        }
        let big: Array<String> = [bigValue]
        try {
            encodeCommand("SET", big, maxBulk: 32)
            @Fail("expected RedisErrorException")
        } catch (e: RedisErrorException) {
            @Assert(true, e.message.size > 0)
        }
    }

    @TestCase
    public func emptyCommandNameIsRejected(): Unit {
        try {
            encodeCommand("", Array<String>())
            @Fail("expected RedisErrorException")
        } catch (e: RedisErrorException) {
            @Assert(true, e.message.size > 0)
        }
    }

    @TestCase
    public func whitespaceInCommandNameIsRejected(): Unit {
        try {
            encodeCommand("GET KEY", Array<String>())
            @Fail("expected RedisErrorException")
        } catch (e: RedisErrorException) {
            @Assert(true, e.message.size > 0)
        }
    }
}
