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

internal const MAX_RESP_LINE: Int64 = 1024 * 1024
internal const MAX_RESP_AGGREGATE: Int64 = 1024 * 1024
internal const MAX_RESP_DEPTH: Int64 = 128
internal const MAX_RESP_BUFFER: Int64 = 512 * 1024 * 1024
internal const MAX_RESP_BULK: Int64 = 64 * 1024 * 1024

/** 帧尚未收完整：内部信号，不对外抛出。 */
internal class IncompleteFrame <: Exception {
    init() {
        super("incomplete frame")
    }
}

/**
 * RESP2 解码器：增量喂字节，`next()` 返回下一个完整帧（不完整时返回 None）。
 *
 * 只支持 RESP2 的 5 种前缀；`%`/`~`/`,`/`#`/`_`/`>` 等 RESP3 前缀一律报协议错误。
 */
internal class Resp2Decoder <: FrameDecoder {
    private var buf = ArrayList<Byte>()
    private var pos: Int64 = 0
    private var depth: Int64 = 0

    init() {}

    /** 追加字节（可多次调用以模拟分片到达）。 */
    public func feed(bytes: Array<Byte>): Unit {
        if (Int64(buf.size) + Int64(bytes.size) > MAX_RESP_BUFFER) {
            throw RedisErrorException("RESP buffer exceeds limit")
        }
        buf.add(all: bytes)
    }

    /** 取下一个完整帧；缓冲区不足时返回 None 且不消耗任何字节；协议错误回滚位置并抛出。 */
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
            if (prefix == 43) { // '+'
                return ReplySimple(readLine())
            }
            if (prefix == 45) { // '-'
                return ReplyError(readLine())
            }
            if (prefix == 58) { // ':'
                return ReplyInteger(parseNumber(readLine()))
            }
            if (prefix == 36) { // '$'
                return parseBulk()
            }
            if (prefix == 42) { // '*'
                return parseArray()
            }
            throw RedisErrorException("unsupported RESP2 prefix: ${prefix}")
        } finally {
            depth -= 1
        }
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

    private func parseNumber(text: String): Int64 {
        match (parseRespInt(text)) {
            case Some(v) => return v
            case None => throw RedisErrorException("invalid integer in RESP frame: ${text}")
        }
    }

    private func parseBulk(): Reply {
        let len = parseNumber(readLine())
        if (len == -1) {
            return ReplyNull()
        }
        if (len < -1) {
            throw RedisErrorException("invalid bulk length: ${len}")
        }
        if (len > MAX_RESP_BULK) {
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
        return ReplyBulk(body)
    }

    private func parseArray(): Reply {
        let n = parseNumber(readLine())
        if (n == -1) {
            return ReplyNull()
        }
        if (n < -1) {
            throw RedisErrorException("invalid array length: ${n}")
        }
        if (n > MAX_RESP_AGGREGATE) {
            throw RedisErrorException("RESP array length exceeds limit: ${n}")
        }
        let items = ArrayList<Reply>()
        for (_ in 0..n) {
            items.add(parse())
        }
        return ReplyArray(items)
    }
}
