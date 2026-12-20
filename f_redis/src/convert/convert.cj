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
    if (let n: ReplyBigNumber <- reply) {
        return Some(n.text)
    }
    throw unexpected("string", reply)
}

/** 严格取字符串：空值或非字符串一律抛错（不得静默降级为空串）。 */
private func stringOf(reply: Reply, what: String): String {
    match (asString(reply)) {
        case Some(s) => return s
        case None => throw RedisErrorException("${what} must not be null")
    }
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
        let text = String.fromUtf8(b.bytes)
        match (parseRespInt(text)) {
            case Some(v) => return v
            case None => throw RedisErrorException("invalid integer: ${text}")
        }
    }
    if (let b: ReplyBigNumber <- reply) {
        match (parseRespInt(b.text)) {
            case Some(v) => return v
            case None => throw RedisErrorException("invalid integer: ${b.text}")
        }
    }
    if (let s: ReplySimple <- reply) {
        match (parseRespInt(s.text)) {
            case Some(v) => return v
            case None => throw RedisErrorException("invalid integer: ${s.text}")
        }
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
    var text = ""
    var hasText = false
    if (let b: ReplyBulk <- reply) {
        text = String.fromUtf8(b.bytes)
        hasText = true
    } else if (let s: ReplySimple <- reply) {
        text = s.text
        hasText = true
    } else if (let n: ReplyBigNumber <- reply) {
        text = n.text
        hasText = true
    } else if (let v: ReplyVerbatim <- reply) {
        text = v.text
        hasText = true
    }
    if (hasText) {
        match (parseRespDouble(text)) {
            case Some(v) => return v
            case None => throw RedisErrorException("invalid double: ${text}")
        }
    }
    throw unexpected("double", reply)
}

/** 状态/整数 → `Bool`：`OK`、`1`、`true` 为真；空值、`0`、`NO`、`false` 为假。 */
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
        return truthyText(s.text)
    }
    if (let b: ReplyBulk <- reply) {
        return truthyText(String.fromUtf8(b.bytes))
    }
    if (let v: ReplyVerbatim <- reply) {
        return truthyText(v.text)
    }
    if (let n: ReplyBigNumber <- reply) {
        return truthyText(n.text)
    }
    throw unexpected("boolean", reply)
}

private func truthyText(text: String): Bool {
    let t = text.trimAscii().toAsciiUpper()
    if (t == "" || t == "0" || t == "FALSE" || t == "NO" || t == "NIL") {
        return false
    }
    match (parseRespInt(t)) {
        case Some(v) => return v != 0
        case None => ()
    }
    return true
}

/** 数组/集合 → `ArrayList<String>`；空值元素违反契约（可空数组用 `asOptStringList`）。 */
protected func asStringList(reply: Reply): ArrayList<String> {
    let out = ArrayList<String>()
    for (item in itemsOf(reply)) {
        if (let b: ReplyBulk <- item) {
            out.add(String.fromUtf8(b.bytes))
        } else if (let s: ReplySimple <- item) {
            out.add(s.text)
        } else if (let v: ReplyVerbatim <- item) {
            out.add(v.text)
        } else if (let n: ReplyBigNumber <- item) {
            out.add(n.text)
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
            let key = stringOf(kv[0], "map key")
            let value = stringOf(kv[1], "map value")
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
            out.add((stringOf(pair.items[0], "scored member"), asFloat(pair.items[1])))
        } else {
            throw unexpected("scored pair", item)
        }
    }
    return out
}

/** `CLIENT KILL`：旧格式返回 Simple `OK`，新格式返回整数；统一转成计数。 */
protected func asClientKill(reply: Reply): Int64 {
    if (let s: ReplySimple <- reply) {
        if (s.text.toAsciiUpper() == "OK") {
            return 1
        }
    }
    return asInt(reply)
}

/** `SET`：普通返回 `OK`，带 `GET` 返回旧值或 nil；非空值视为真。 */
protected func asSetResult(reply: Reply): Bool {
    if (reply.isNull()) {
        return false
    }
    if (let b: ReplyBool <- reply) {
        return b.value
    }
    if (let i: ReplyInteger <- reply) {
        return i.value != 0
    }
    return true
}

/**
 * `ZRANGE*`：带 `WITHSCORES` 时回复已归一为成对序列；不带时是纯成员数组。
 * 后者按成员名 + 0.0 分值表示，保持返回类型统一且不静默丢弃成员。
 */
protected func asZRange(reply: Reply): ArrayList<(String, Float64)> {
    let items = itemsOf(reply)
    if (items.size == 0) {
        return ArrayList<(String, Float64)>()
    }
    var nested = false
    if (let _: ReplyArray <- items[0]) {
        nested = true
    }
    if (nested) {
        return asScoredPairs(reply)
    }
    let out = ArrayList<(String, Float64)>()
    for (item in items) {
        out.add((stringOf(item, "zrange member"), 0.0))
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

private func requireTwo(reply: Reply, what: String): ArrayList<Reply> {
    let items = itemsOf(reply)
    if (items.size != 2) {
        throw RedisErrorException("${what} must have 2 elements, got ${items.size}")
    }
    return items
}

/** `[cursor, [key...]]` → `(Int64, ArrayList<String>)`（`SCAN`/`SSCAN`/`HSCAN`）。 */
protected func asCursorList(reply: Reply): (Int64, ArrayList<String>) {
    let items = requireTwo(reply, "cursor reply")
    return (asInt(items[0]), asStringList(items[1]))
}

/** `[cursor, [[member, score]...]]` → `(Int64, ArrayList<(String, Float64)>)`（`ZSCAN`）。 */
protected func asCursorScored(reply: Reply): (Int64, ArrayList<(String, Float64)>) {
    let items = requireTwo(reply, "cursor reply")
    return (asInt(items[0]), asScoredPairs(items[1]))
}

/** `[cursor, bytes]` → `(Int64, Array<Byte>)`（`BF.SCANDUMP`/`CF.SCANDUMP` 的游标+字节对形态）。 */
protected func asCursorBytes(reply: Reply): (Int64, Array<Byte>) {
    let items = requireTwo(reply, "cursor reply")
    return (asInt(items[0]), asBytes(items[1]))
}

/** 两个整数 → `(Int64, Int64)`。 */
protected func asIntPair(reply: Reply): (Int64, Int64) {
    let items = requireTwo(reply, "pair reply")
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
        out.add((stringOf(pair[0], "pair key"), asInt(pair[1])))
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
    let items = requireTwo(reply, "pair reply")
    return Some((stringOf(items[0], "pair first"), stringOf(items[1], "pair second")))
}

/** `(String, Float64)` 可空组。 */
protected func asOptStringFloat(reply: Reply): Option<(String, Float64)> {
    if (reply.isNull()) {
        return None
    }
    let items = requireTwo(reply, "pair reply")
    return Some((stringOf(items[0], "pair first"), asFloat(items[1])))
}

/** `HSCAN`：`[cursor, [field, value, ...]]` → `(Int64, ArrayList<(String, String)>)`。 */
protected func asCursorPairs(reply: Reply): (Int64, ArrayList<(String, String)>) {
    let items = requireTwo(reply, "cursor reply")
    let arr = itemsOf(items[1])
    if (arr.size % 2 != 0) {
        throw RedisErrorException("HSCAN element list must have even length, got ${arr.size}")
    }
    let out = ArrayList<(String, String)>()
    var i = 0
    while (i + 1 < arr.size) {
        out.add((stringOf(arr[i], "HSCAN field"), stringOf(arr[i + 1], "HSCAN value")))
        i += 2
    }
    return (asInt(items[0]), out)
}

/** `LMPOP`/`BLMPOP`：nil → `None`；`[key, [element...]]` → `Some`。 */
protected func asOptKeyList(reply: Reply): ?(String, ArrayList<String>) {
    if (reply.isNull()) {
        return None
    }
    let items = requireTwo(reply, "LMPOP reply")
    return Some((stringOf(items[0], "LMPOP key"), asStringList(items[1])))
}

/** `ZMPOP`/`BZMPOP`：nil → `None`；`[key, [[member, score]...]]` → `Some`。 */
protected func asOptKeyScored(reply: Reply): ?(String, ArrayList<(String, Float64)>) {
    if (reply.isNull()) {
        return None
    }
    let items = requireTwo(reply, "ZMPOP reply")
    return Some((stringOf(items[0], "ZMPOP key"), asScoredPairs(items[1])))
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
