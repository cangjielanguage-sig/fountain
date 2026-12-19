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
package fountain::f_redis.convert

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_redis.exception.RedisErrorException
import std.time.*
import fountain::f_redis.resp.*

/**
 * `Reply`（协议中间表示）→ 仓颉侧类型。
 *
 * 这里是"对外 API 只用仓颉类型"（约束 C16）的落地层：所有类型判定与拒绝都发生在此，
 * 上层命令接口只负责调用对应的 `asXxx`。
 *
 * 转换失败一律抛 `RedisErrorException`——拿到意料之外的形状说明协议解码或归一有 bug，
 * 静默给默认值会把问题推到业务侧。
 */

/** 批量串/简单串 → `?String`；空值返回 None。 */
protected func asString(reply: Reply): ?String {
    if (reply.isNull()) {
        return None
    }
    if (let b: ReplyBulk <- reply) {
        return Some(String.fromUtf8(b.bytes))
    }
    if (let s: ReplySimple <- reply) {
        return Some(s.text)
    }
    if (let v: ReplyVerbatim <- reply) {
        return Some(v.text)
    }
    throw unexpected("string", reply)
}

/** 同 `asString`，但空值给空串（少数命令把"无值"视作空串上报）。 */
protected func asStringOrEmpty(reply: Reply): String {
    return asString(reply) ?? ""
}

/** 阻塞时长转毫秒整数（Redis 的 BLOCK/timeout 参数单位是毫秒）。 */
protected func millis(d: Duration): Int64 {
    return d.toNanoseconds() / 1000000
}

/** 整数 → `Int64`；空值按 0 处理（计数类命令的语义）。 */
protected func asInt(reply: Reply): Int64 {
    if (reply.isNull()) {
        return 0
    }
    if (let i: ReplyInteger <- reply) {
        return i.value
    }
    if (let b: ReplyBulk <- reply) {
        return parseI64(String.fromUtf8(b.bytes))
    }
    throw unexpected("integer", reply)
}

/** 双精度 → `Float64`；空值按 0.0 处理。 */
protected func asFloat(reply: Reply): Float64 {
    if (reply.isNull()) {
        return 0.0
    }
    if (let d: ReplyDouble <- reply) {
        return d.value
    }
    if (let b: ReplyBulk <- reply) {
        return parseF64(String.fromUtf8(b.bytes))
    }
    throw unexpected("double", reply)
}

/** 状态/整数 → `Bool`：`OK`、1 为真；空值与 0 为假。 */
protected func asBool(reply: Reply): Bool {
    if (reply.isNull()) {
        return false
    }
    if (let b: ReplyBool <- reply) {
        return b.value
    }
    if (let i: ReplyInteger <- reply) {
        return i.value != 0
    }
    if (let s: ReplySimple <- reply) {
        return s.text != ""
    }
    throw unexpected("boolean", reply)
}

/** 数组/集合 → `ArrayList<String>`，跳过空值元素。 */
protected func asStringList(reply: Reply): ArrayList<String> {
    let out = ArrayList<String>()
    for (item in itemsOf(reply)) {
        if (item.isNull()) {
            continue
        }
        if (let b: ReplyBulk <- item) {
            out.add(String.fromUtf8(b.bytes))
        } else if (let s: ReplySimple <- item) {
            out.add(s.text)
        } else {
            throw unexpected("string element", item)
        }
    }
    return out
}

/** 映射 → `HashMap<String, String>`。 */
protected func asStringMap(reply: Reply): HashMap<String, String> {
    let out = HashMap<String, String>()
    if (let m: ReplyMap <- reply) {
        for (kv in m.pairs) {
            let key = asString(kv[0]) ?? ""
            let value = asString(kv[1]) ?? ""
            out[key] = value
        }
        return out
    }
    throw unexpected("map", reply)
}

/** 数组/集合 → `HashSet<String>`（重复元素自动去重）。 */
protected func asStringSet(reply: Reply): HashSet<String> {
    let out = HashSet<String>()
    for (s in asStringList(reply)) {
        out.add(s)
    }
    return out
}

/** 成对序列 `[[m,s],…]` → `ArrayList<(String, Float64)>`；只接受已归一的嵌套形状。 */
protected func asScoredPairs(reply: Reply): ArrayList<(String, Float64)> {
    let out = ArrayList<(String, Float64)>()
    for (item in itemsOf(reply)) {
        if (let pair: ReplyArray <- item) {
            if (pair.items.size != 2) {
                throw RedisErrorException("scored pair must have 2 elements, got ${pair.items.size}")
            }
            out.add((asString(pair.items[0]) ?? "", asFloat(pair.items[1])))
        } else {
            throw unexpected("scored pair", item)
        }
    }
    return out
}

protected func itemsOf(reply: Reply): ArrayList<Reply> {
    if (let a: ReplyArray <- reply) {
        return a.items
    }
    if (let s: ReplySet <- reply) {
        return s.items
    }
    if (let m: ReplyMap <- reply) {
        // RESP3 map：展平成 [k1, v1, k2, v2, ...]，与 RESP2 的扁平键值对数组同形
        let flat = ArrayList<Reply>()
        for ((k, v) in m.pairs) {
            flat.add(k)
            flat.add(v)
        }
        return flat
    }
    if (reply.isNull()) {
        return ArrayList<Reply>()
    }
    throw unexpected("array/set/map", reply)
}

private func unexpected(expected: String, actual: Reply): RedisErrorException {
    return RedisErrorException("expected ${expected} reply, got ${typeName(actual)}")
}

private func typeName(reply: Reply): String {
    match (reply) {
        case _: ReplyNull => return "null"
        case _: ReplySimple => return "simple string"
        case _: ReplyError => return "error"
        case _: ReplyInteger => return "integer"
        case _: ReplyDouble => return "double"
        case _: ReplyBool => return "boolean"
        case _: ReplyBulk => return "bulk string"
        case _: ReplyVerbatim => return "verbatim string"
        case _: ReplyBigNumber => return "big number"
        case _: ReplyArray => return "array"
        case _: ReplySet => return "set"
        case _: ReplyMap => return "map"
        case _: ReplyPush => return "push"
        case _ => return "unknown"
    }
}

private func parseI64(text: String): Int64 {
    let bytes = text.toArray()
    var i = 0
    var sign: Int64 = 1
    if (bytes.size > 0 && bytes[0] == 45) {
        sign = -1
        i = 1
    }
    if (i >= bytes.size) {
        throw RedisErrorException("invalid integer: ${text}")
    }
    var v: Int64 = 0
    while (i < bytes.size) {
        let c = Int64(bytes[i])
        if (c < 48 || c > 57) {
            throw RedisErrorException("invalid integer: ${text}")
        }
        v = v * 10 + (c - 48)
        i += 1
    }
    return v * sign
}

private func parseF64(text: String): Float64 {
    let bytes = text.toArray()
    var i = 0
    var sign: Float64 = 1.0
    if (i < bytes.size && bytes[i] == 45) {
        sign = -1.0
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
        throw RedisErrorException("invalid double: ${text}")
    }
    return sign * mantissa
}

/** 数组 → `ArrayList<Int64>`（`LRANGE` 的索引类、`BITCOUNT` 批量等）。 */
protected func asIntList(reply: Reply): ArrayList<Int64> {
    let out = ArrayList<Int64>()
    for (item in itemsOf(reply)) {
        out.add(asInt(item))
    }
    return out
}

/** 数组 → `ArrayList<Bool>`（`SCRIPT EXISTS`、`BF.MEXISTS` 等）。 */
protected func asBoolList(reply: Reply): ArrayList<Bool> {
    let out = ArrayList<Bool>()
    for (item in itemsOf(reply)) {
        out.add(asBool(item))
    }
    return out
}

/** 数组 → `ArrayList<Float64>`。 */
protected func asFloatList(reply: Reply): ArrayList<Float64> {
    let out = ArrayList<Float64>()
    for (item in itemsOf(reply)) {
        out.add(asFloat(item))
    }
    return out
}

/** 数组 → `ArrayList<?String>`（保留空位：`HMGET` 缺失字段语义）。 */
protected func asOptStringList(reply: Reply): ArrayList<Option<String>> {
    let out = ArrayList<Option<String>>()
    for (item in itemsOf(reply)) {
        out.add(asString(item))
    }
    return out
}

/** 可空整数。 */
protected func asOptInt(reply: Reply): Option<Int64> {
    if (reply.isNull()) {
        return None
    }
    return Some(asInt(reply))
}

/** 可空浮点。 */
protected func asOptFloat(reply: Reply): Option<Float64> {
    if (reply.isNull()) {
        return None
    }
    return Some(asFloat(reply))
}

/** 可空 `(Int64, Float64)` 对（`ZRANK ... WITHSCORE`）。 */
protected func asOptIntFloat(reply: Reply): Option<(Int64, Float64)> {
    if (reply.isNull()) {
        return None
    }
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("rank/score reply must have 2 elements, got ${items.size}")
    }
    return Some((asInt(items[0]), asFloat(items[1])))
}

/** 二进制安全取值（`DUMP`/`GET` 原始字节）。 */
protected func asBytes(reply: Reply): Array<Byte> {
    if (let b: ReplyBulk <- reply) {
        return b.bytes
    }
    throw unexpected("bulk string", reply)
}

/** `[cursor, [key...]]` → `(Int64, ArrayList<String>)`（`SCAN`/`SSCAN`/`HSCAN`）。 */
protected func asCursorList(reply: Reply): (Int64, ArrayList<String>) {
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("cursor reply must have 2 elements, got ${items.size}")
    }
    return (asInt(items[0]), asStringList(items[1]))
}

/** `[cursor, [[member, score]...]]` → `(Int64, ArrayList<(String, Float64)>)`（`ZSCAN`）。 */
protected func asCursorScored(reply: Reply): (Int64, ArrayList<(String, Float64)>) {
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("cursor reply must have 2 elements, got ${items.size}")
    }
    return (asInt(items[0]), asScoredPairs(items[1]))
}

/** `[cursor, bytes]` → `(Int64, Array<Byte>)`（`BITPOS` 的游标+字节对形态）。 */
protected func asCursorBytes(reply: Reply): (Int64, Array<Byte>) {
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("cursor reply must have 2 elements, got ${items.size}")
    }
    return (asInt(items[0]), asBytes(items[1]))
}

/** 两个整数 → `(Int64, Int64)`。 */
protected func asIntPair(reply: Reply): (Int64, Int64) {
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("pair reply must have 2 elements, got ${items.size}")
    }
    return (asInt(items[0]), asInt(items[1]))
}

/** `[[a, b]...]` → `ArrayList<(String, Int64)>`。 */
protected func asStringIntPairs(reply: Reply): ArrayList<(String, Int64)> {
    let out = ArrayList<(String, Int64)>()
    for (item in itemsOf(reply)) {
        let pair = itemsOf(item)
        if (pair.size != 2) {
            throw RedisErrorException("pair element must have 2 elements")
        }
        out.add((asString(pair[0]) ?? "", asInt(pair[1])))
    }
    return out
}

/** `[[a, b]...]` → `ArrayList<(Int64, Float64)>`。 */
protected func asIntFloatPairs(reply: Reply): ArrayList<(Int64, Float64)> {
    let out = ArrayList<(Int64, Float64)>()
    for (item in itemsOf(reply)) {
        let pair = itemsOf(item)
        if (pair.size != 2) {
            throw RedisErrorException("pair element must have 2 elements")
        }
        out.add((asInt(pair[0]), asFloat(pair[1])))
    }
    return out
}

/** 二元字符串组。 */
protected func asOptStringString(reply: Reply): Option<(String, String)> {
    if (reply.isNull()) {
        return None
    }
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("pair reply must have 2 elements, got ${items.size}")
    }
    return Some((asString(items[0]) ?? "", asString(items[1]) ?? ""))
}

/** `(String, Float64)` 可空组。 */
protected func asOptStringFloat(reply: Reply): Option<(String, Float64)> {
    if (reply.isNull()) {
        return None
    }
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("pair reply must have 2 elements, got ${items.size}")
    }
    return Some((asString(items[0]) ?? "", asFloat(items[1])))
}

/** `HSCAN`：`[cursor, [field, value, ...]]` → `(Int64, ArrayList<(String, String)>)`。 */
protected func asCursorPairs(reply: Reply): (Int64, ArrayList<(String, String)>) {
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("cursor reply must have 2 elements, got ${items.size}")
    }
    let arr = itemsOf(items[1])
    if (arr.size % 2 != 0) {
        throw RedisErrorException("HSCAN element list must have even length, got ${arr.size}")
    }
    let out = ArrayList<(String, String)>()
    var i = 0
    while (i + 1 < arr.size) {
        out.add((asString(arr[i]) ?? "", asString(arr[i + 1]) ?? ""))
        i += 2
    }
    return (asInt(items[0]), out)
}

/** `LMPOP`/`BLMPOP`：nil → `None`；`[key, [element...]]` → `Some`。 */
protected func asOptKeyList(reply: Reply): ?(String, ArrayList<String>) {
    if (reply.isNull()) {
        return None
    }
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("LMPOP reply must have 2 elements, got ${items.size}")
    }
    return Some((asString(items[0]) ?? "", asStringList(items[1])))
}

/** `ZMPOP`/`BZMPOP`：nil → `None`；`[key, [[member, score]...]]` → `Some`。 */
protected func asOptKeyScored(reply: Reply): ?(String, ArrayList<(String, Float64)>) {
    if (reply.isNull()) {
        return None
    }
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("ZMPOP reply must have 2 elements, got ${items.size}")
    }
    return Some((asString(items[0]) ?? "", asScoredPairs(items[1])))
}

/** `ZMSCORE`：每个成员一个分数或 nil。 */
protected func asOptFloatList(reply: Reply): ArrayList<Option<Float64>> {
    let out = ArrayList<Option<Float64>>()
    for (item in itemsOf(reply)) {
        out.add(asOptFloat(item))
    }
    return out
}

/** `[[timestamp, latency]...]` → 整数对列表（`LATENCY HISTORY`）。 */
protected func asIntPairList(reply: Reply): ArrayList<(Int64, Int64)> {
    let out = ArrayList<(Int64, Int64)>()
    for (item in itemsOf(reply)) {
        let parts = itemsOf(item)
        if (parts.size != 2) {
            throw RedisErrorException("int pair must have 2 elements, got ${parts.size}")
        }
        out.add((asInt(parts[0]), asInt(parts[1])))
    }
    return out
}
