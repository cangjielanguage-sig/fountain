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
import fountain::f_base.UnsafeBytes
import fountain::f_redis.exception.RedisErrorException

/**
 * RESP3 解码器：增量喂字节，`next()` 返回下一个完整帧（不完整时返回 None）。
 *
 * 相比 RESP2 增加 map/set/double/boolean/big number/verbatim/null/push/blob error/attribute。
 * 属性帧（`|`）不单独返回，而是挂到紧随其后的帧上。
 */
internal class Resp3Decoder <: FrameDecoder {
    private var buf = ArrayList<Byte>()
    private var pos: Int64 = 0
    private var depth: Int64 = 0

    init() {}

    public func feed(bytes: Array<Byte>): Unit {
        if (Int64(buf.size) + Int64(bytes.size) > MAX_RESP_BUFFER) {
            throw RedisErrorException("RESP buffer exceeds limit")
        }
        buf.add(all: bytes)
    }

    public func next(): ?Reply {
        let save = pos
        try {
            let reply = parse()
            compact()
            return reply
        } catch (e: IncompleteFrame) {
            pos = save
            return None
        } catch (e: Exception) {
            pos = save
            throw e
        }
    }

    private func compact(): Unit {
        if (pos == 0) {
            return
        }
        buf = ArrayList<Byte>(buf[pos..])
        pos = 0
    }

    private func parse(): Reply {
        if (pos >= buf.size) {
            throw IncompleteFrame()
        }
        if (depth >= MAX_RESP_DEPTH) {
            throw RedisErrorException("RESP nesting depth exceeds limit")
        }
        depth += 1
        try {
            let prefix = Int64(buf[pos])
            pos += 1
            match (prefix) {
                case 43 => ReplySimple(readLine())          // '+'
                case 45 => ReplyError(readLine())           // '-'
                case 58 => ReplyInteger(parseInteger(readLine())) // ':'
                case 40 => ReplyBigNumber(readLine())       // '('
                case 95 => parseNull()                      // '_'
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
        } finally {
            depth -= 1
        }
    }

    /** RESP3 null 形如 `_\r\n`：前缀后的 CRLF 必须一起消费，否则下一帧从 `\r` 开始解析。 */
    private func parseNull(): Reply {
        let line = readLine()
        if (line.size != 0) {
            throw RedisErrorException("invalid null frame: ${line}")
        }
        return ReplyNull()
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
        let limit = pos + MAX_RESP_LINE
        while (i + 1 < buf.size) {
            if (i > limit) {
                throw RedisErrorException("RESP line exceeds limit")
            }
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
        return buf[start..end].toArray()
    }

    private func parseInteger(text: String): Int64 {
        match (parseRespInt(text)) {
            case Some(v) => return v
            case None => throw RedisErrorException("invalid integer in RESP frame: ${text}")
        }
    }

    /** 浮点解析复用共享严格实现：支持指数/inf/nan，拒绝尾随字符与超大指数。 */
    private func parseFloat(text: String): Float64 {
        match (parseRespDouble(text)) {
            case Some(v) => return v
            case None => throw RedisErrorException("invalid double in RESP frame: ${text}")
        }
    }

    private func parseBulk(): Reply {
        let len = parseInteger(readLine())
        if (len == -1) {
            return ReplyNull()
        }
        if (len < -1) {
            throw RedisErrorException("invalid bulk length: ${len}")
        }
        return ReplyBulk(readBody(len))
    }

    private func parseVerbatim(): Reply {
        let len = parseInteger(readLine())
        if (len == -1) {
            return ReplyNull()
        }
        if (len < -1) {
            throw RedisErrorException("invalid verbatim length: ${len}")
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
        if (len == -1) {
            return ReplyNull()
        }
        if (len < -1) {
            throw RedisErrorException("invalid blob error length: ${len}")
        }
        return ReplyError(String.fromUtf8(readBody(len)))
    }

    private func readBody(len: Int64): Array<Byte> {
        if (len > MAX_RESP_BUFFER) {
            throw RedisErrorException("RESP bulk length exceeds limit: ${len}")
        }
        if (pos + len + 2 > buf.size) {
            throw IncompleteFrame()
        }
        if (Int64(buf[pos + len]) != 13 || Int64(buf[pos + len + 1]) != 10) {
            throw RedisErrorException("RESP bulk body missing CRLF")
        }
        let body = slice(pos, pos + len)
        pos = pos + len + 2
        return body
    }

    private func sliceOf(bytes: Array<Byte>, start: Int64, end: Int64): Array<Byte> {
        return bytes[start..end]
    }

    private func parseAggregate(prefix: Int64): Reply {
        let n = parseInteger(readLine())
        if (n == -1) {
            return ReplyNull()
        }
        if (n < -1) {
            throw RedisErrorException("invalid aggregate length: ${n}")
        }
        if (n > MAX_RESP_AGGREGATE) {
            throw RedisErrorException("RESP aggregate length exceeds limit: ${n}")
        }
        if (prefix == 37) { // '%'
            let pairs = ArrayList<(Reply, Reply)>()
            for (_ in 0..n) {
                pairs.add((parse(), parse()))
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
        if (n < 0 || n > MAX_RESP_AGGREGATE) {
            throw RedisErrorException("invalid attribute length: ${n}")
        }
        let pairs = ArrayList<(Reply, Reply)>()
        for (_ in 0..n) {
            pairs.add((parse(), parse()))
        }
        let frame = parse()
        frame.attachAttributes(pairs)
        return frame
    }
}
