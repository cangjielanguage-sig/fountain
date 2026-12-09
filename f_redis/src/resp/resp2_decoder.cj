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
internal class Resp2Decoder {
    private var buf = ArrayList<Byte>()
    private var pos: Int64 = 0

    init() {}

    /** 追加字节（可多次调用以模拟分片到达）。 */
    func feed(bytes: Array<Byte>): Unit {
        for (b in bytes) {
            buf.add(b)
        }
    }

    /** 取下一个完整帧；缓冲区不足时返回 None 且不消耗任何字节。 */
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

    /** 十进制解析：RESP 的整数/长度都是纯十进制，手写解析避免依赖 std 的转换入口。 */
    private func parseNumber(text: String): Int64 {
        let bytes = text.toArray()
        var i = 0
        var sign: Int64 = 1
        if (bytes.size > 0 && bytes[0] == 45) { // '-'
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

    private func parseBulk(): Reply {
        let len = parseNumber(readLine())
        if (len < 0) {
            return ReplyNull()
        }
        if (pos + len + 2 > buf.size) {
            throw IncompleteFrame()
        }
        let body = slice(pos, pos + len)
        pos = pos + len + 2
        return ReplyBulk(body)
    }

    private func parseArray(): Reply {
        let n = parseNumber(readLine())
        if (n < 0) {
            return ReplyNull()
        }
        let items = ArrayList<Reply>()
        for (_ in 0..n) {
            items.add(parse())
        }
        return ReplyArray(items)
    }
}
