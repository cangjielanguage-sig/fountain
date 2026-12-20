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

/** 单个参数的上限，默认 512 MB（与服务端默认 `proto-max-bulk-len` 一致）。 */
internal const DEFAULT_MAX_BULK: Int64 = 512 * 1024 * 1024

/**
 * 把一条命令编码成 RESP 数组：`*N\r\n$len\r\nARG\r\n…`。
 *
 * - 命令名与参数均为字符串时走 [encodeCommand]；二进制参数走 [encodeCommandBytes]。
 * - RESP 是长度前缀协议，参数里出现 `\r\n` 无需转义。
 * - 超过 `maxBulk` 的参数在发送前就拒绝，不把非法包发到服务端。
 * - 字符串转字节用 `f_base` 的 `unsafeBytes()`（零拷贝视图）：只在函数内立即拷入输出缓冲，
 *   不得把该视图存进任何跨调用存活的结构。
 */
internal func encodeCommand(command: String, args: Array<String>, maxBulk!: Int64 = DEFAULT_MAX_BULK): Array<Byte> {
    let raw = ArrayList<Array<Byte>>()
    raw.add(command.unsafeBytes())
    for (a in args) {
        raw.add(a.unsafeBytes())
    }
    return encodeParts(raw, maxBulk)
}

/** 二进制安全版本：参数按原始字节编码，不做任何字符集转换。 */
internal func encodeCommandBytes(command: String, args: Array<Array<Byte>>, maxBulk!: Int64 = DEFAULT_MAX_BULK): Array<Byte> {
    let raw = ArrayList<Array<Byte>>()
    raw.add(command.unsafeBytes())
    for (a in args) {
        raw.add(a)
    }
    return encodeParts(raw, maxBulk)
}

private func encodeParts(parts: ArrayList<Array<Byte>>, maxBulk: Int64): Array<Byte> {
    if (parts.size == 0) {
        throw RedisErrorException("empty command")
    }
    let name = parts[0]
    if (name.size == 0) {
        throw RedisErrorException("empty command name")
    }
    for (b in name) {
        // 命令名不得含空白或任意 ASCII 控制字符
        if (b <= 32 || b == 127) {
            throw RedisErrorException("invalid command name: contains whitespace or control character")
        }
    }
    let out = ArrayList<Byte>()
    writeLine(out, "*" + parts.size.toString())
    for (p in parts) {
        if (Int64(p.size) > maxBulk) {
            throw RedisErrorException("argument too large: ${p.size} bytes (max ${maxBulk})")
        }
        writeLine(out, "$" + p.size.toString())
        out.add(all: p)
        out.add(13)
        out.add(10)
    }
    return out.toArray()
}

private func writeLine(out: ArrayList<Byte>, line: String): Unit {
    out.add(all: line.unsafeBytes())
    out.add(13)
    out.add(10)
}
