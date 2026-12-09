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

/**
 * RESP3 解码器：增量喂字节，`next()` 返回下一个完整帧（不完整时返回 None）。
 *
 * 相比 RESP2 增加 map/set/double/boolean/big number/verbatim/null/push/blob error/attribute。
 * 属性帧（`|`）不单独返回，而是挂到紧随其后的帧上。
 */
internal class Resp3Decoder {
    private var buf = ArrayList<Byte>()
    private var pos: Int64 = 0

    init() {}

    func feed(bytes: Array<Byte>): Unit {
        for (b in bytes) {
            buf.add(b)
        }
    }

    func next(): ?Reply {
        let save = pos
        try {
            let reply = parse()
            compact()
            return reply
        } catch (e: IncompleteFrame) {
            pos = save
            return None
        }
    }

    private func compact(): Unit {
        if (pos == 0) {
            return
        }
        let rest = ArrayList<Byte>()
        for (i in pos..buf.size) {
            rest.add(buf[i])
        }
        buf = rest
        pos = 0
    }

    private func parse(): Reply {
        if (pos >= buf.size) {
            throw IncompleteFrame()
        }
        let prefix = Int64(buf[pos])
        pos += 1
        match (prefix) {
            case 43 => ReplySimple(readLine())          // '+'
            case 45 => ReplyError(readLine())           // '-'
            case 58 => ReplyInteger(parseInteger(readLine())) // ':'
            case 40 => ReplyBigNumber(readLine())       // '('
            case 95 => ReplyNull()                      // '_'
            case 36 => parseBulk()                      // '$'
            case 61 => parseVerbatim()                  // '='
            case 33 => parseBlobError()                 // '!'
            case 44 => ReplyDouble(parseFloat(readLine())) // ','
            case 35 => parseBool()                      // '#'
            case 42 => parseAggregate(42)               // '*'
            case 37 => parseAggregate(37)               // '%'
            case 126 => parseAggregate(126)             // '~'
            case 62 => parseAggregate(62)               // '>'
            case 124 => parseAttribute()                // '|'
            case _ => throw RedisErrorException("unsupported RESP3 prefix: ${prefix}")
        }
    }

    private func parseBool(): Reply {
        // '#' 后紧跟 t/f，再接 CRLF
        let text = readLine()
        if (text == "t") {
            return ReplyBool(true)
        }
        if (text == "f") {
            return ReplyBool(false)
        }
        throw RedisErrorException("invalid boolean in RESP frame: ${text}")
    }

    private func readLine(): String {
        var i = pos
        while (i + 1 < buf.size) {
            if (buf[i] == 13 && buf[i + 1] == 10) {
                let bytes = slice(pos, i)
                pos = i + 2
                return String.fromUtf8(bytes)
            }
            i += 1
        }
        throw IncompleteFrame()
    }

    private func slice(start: Int64, end: Int64): Array<Byte> {
        let out = ArrayList<Byte>()
        for (i in start..end) {
            out.add(buf[i])
        }
        return out.toArray()
    }

    private func parseInteger(text: String): Int64 {
        let bytes = text.toArray()
        var i = 0
        var sign: Int64 = 1
        if (bytes.size > 0 && bytes[0] == 45) {
            sign = -1
            i = 1
        }
        if (i >= bytes.size) {
            throw RedisErrorException("invalid integer in RESP frame: ${text}")
        }
        var value: Int64 = 0
        while (i < bytes.size) {
            let c = Int64(bytes[i])
            if (c < 48 || c > 57) {
                throw RedisErrorException("invalid integer in RESP frame: ${text}")
            }
            value = value * 10 + (c - 48)
            i += 1
        }
        return value * sign
    }

    /** 手写浮点解析：支持符号、整数部分、小数部分与指数部分。 */
    private func parseFloat(text: String): Float64 {
        let bytes = text.toArray()
        var i = 0
        var sign: Float64 = 1.0
        if (i < bytes.size && bytes[i] == 45) {
            sign = -1.0
            i += 1
        } else if (i < bytes.size && bytes[i] == 43) {
            i += 1
        }
        var mantissa: Float64 = 0.0
        var digits = 0
        while (i < bytes.size && bytes[i] >= 48 && bytes[i] <= 57) {
            mantissa = mantissa * 10.0 + Float64(Int64(bytes[i]) - 48)
            digits += 1
            i += 1
        }
        if (i < bytes.size && bytes[i] == 46) {
            i += 1
            var scale: Float64 = 0.1
            while (i < bytes.size && bytes[i] >= 48 && bytes[i] <= 57) {
                mantissa = mantissa + Float64(Int64(bytes[i]) - 48) * scale
                scale = scale / 10.0
                digits += 1
                i += 1
            }
        }
        if (digits == 0) {
            throw RedisErrorException("invalid double in RESP frame: ${text}")
        }
        if (i < bytes.size && (bytes[i] == 101 || bytes[i] == 69)) {
            i += 1
            var expSign: Int64 = 1
            if (i < bytes.size && bytes[i] == 45) {
                expSign = -1
                i += 1
            } else if (i < bytes.size && bytes[i] == 43) {
                i += 1
            }
            var exp: Int64 = 0
            while (i < bytes.size && bytes[i] >= 48 && bytes[i] <= 57) {
                exp = exp * 10 + (Int64(bytes[i]) - 48)
                i += 1
            }
            var factor: Float64 = 1.0
            for (_ in 0..exp) {
                factor = if (expSign > 0) { factor * 10.0 } else { factor / 10.0 }
            }
            mantissa = mantissa * factor
        }
        return sign * mantissa
    }

    private func parseBulk(): Reply {
        let len = parseInteger(readLine())
        if (len < 0) {
            return ReplyNull()
        }
        return ReplyBulk(readBody(len))
    }

    private func parseVerbatim(): Reply {
        let len = parseInteger(readLine())
        if (len < 0) {
            return ReplyNull()
        }
        let body = readBody(len)
        // 前 4 字节是格式标记（如 "txt:"），对外只保留内容
        if (body.size <= 4) {
            return ReplyVerbatim("")
        }
        return ReplyVerbatim(String.fromUtf8(sliceOf(body, 4, body.size)))
    }

    private func parseBlobError(): Reply {
        let len = parseInteger(readLine())
        if (len < 0) {
            return ReplyNull()
        }
        return ReplyError(String.fromUtf8(readBody(len)))
    }

    private func readBody(len: Int64): Array<Byte> {
        if (pos + len + 2 > buf.size) {
            throw IncompleteFrame()
        }
        let body = slice(pos, pos + len)
        pos = pos + len + 2
        return body
    }

    private func sliceOf(bytes: Array<Byte>, start: Int64, end: Int64): Array<Byte> {
        let out = ArrayList<Byte>()
        for (i in start..end) {
            out.add(bytes[i])
        }
        return out.toArray()
    }

    private func parseAggregate(prefix: Int64): Reply {
        let n = parseInteger(readLine())
        if (n < 0) {
            return ReplyNull()
        }
        if (prefix == 37) { // '%'
            let pairs = ArrayList<(Reply, Reply)>()
            for (_ in 0..n) {
                let k = parse()
                let v = parse()
                pairs.add((k, v))
            }
            return ReplyMap(pairs)
        }
        let items = ArrayList<Reply>()
        for (_ in 0..n) {
            items.add(parse())
        }
        if (prefix == 126) { // '~'
            return ReplySet(items)
        }
        if (prefix == 62) { // '>'
            return ReplyPush(items)
        }
        return ReplyArray(items)
    }

    private func parseAttribute(): Reply {
        let n = parseInteger(readLine())
        let pairs = ArrayList<(Reply, Reply)>()
        for (_ in 0..n) {
            let k = parse()
            let v = parse()
            pairs.add((k, v))
        }
        let frame = parse()
        frame.attachAttributes(pairs)
        return frame
    }
}
