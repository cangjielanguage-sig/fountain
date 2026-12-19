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
package fountain::f_redis.value

import std.collection.{ArrayList, HashMap}
import fountain::f_data.json.JsonValue
import fountain::f_redis.convert.{asFloat, asInt, asOptInt, asString, asStringList, itemsOf}
import fountain::f_redis.exception.RedisErrorException
import std.convert.*
import fountain::f_redis.resp.*

private func parseStreamEntry(reply: Reply): StreamEntry {
    let parts = itemsOf(reply)
    if (parts.size != 2) {
        throw RedisErrorException("stream entry must have 2 elements, got ${parts.size}")
    }
    let id = asString(parts[0]) ?? ""
    let flat = itemsOf(parts[1])
    if (flat.size % 2 != 0) {
        throw RedisErrorException("stream entry fields must be pairs, got ${flat.size} elements")
    }
    let fields = ArrayList<(String, String)>()
    var i = 0
    while (i + 1 < flat.size) {
        fields.add((asString(flat[i]) ?? "", asString(flat[i + 1]) ?? ""))
        i += 2
    }
    return StreamEntry(id, fields, reply)
}

/** `XRANGE`/`XREVRANGE`：条目列表。 */
protected func asStreamEntries(reply: Reply): ArrayList<StreamEntry> {
    let out = ArrayList<StreamEntry>()
    for (item in itemsOf(reply)) {
        out.add(parseStreamEntry(item))
    }
    return out
}

/** 单条目（部分命令只回一条）。 */
protected func asStreamEntryOpt(reply: Reply): Option<StreamEntry> {
    if (reply.isNull()) {
        return None
    }
    return Some(parseStreamEntry(reply))
}

private func parseTsSample(reply: Reply): TsSample {
    let parts = itemsOf(reply)
    if (parts.size != 2) {
        throw RedisErrorException("ts sample must have 2 elements, got ${parts.size}")
    }
    return TsSample(asInt(parts[0]), asFloat(parts[1]), reply)
}

/** `TS.RANGE`/`TS.MRANGE` 等：采样点列表。 */
protected func asTsSamples(reply: Reply): ArrayList<TsSample> {
    let out = ArrayList<TsSample>()
    for (item in itemsOf(reply)) {
        out.add(parseTsSample(item))
    }
    return out
}

/** `TS.GET`：单采样点，键不存在时 `None`。 */
protected func asTsSampleOpt(reply: Reply): Option<TsSample> {
    if (reply.isNull()) {
        return None
    }
    let parts = itemsOf(reply)
    if (parts.size == 0) {
        return None
    }
    return Some(parseTsSample(reply))
}

/** 批量字符串里的 JSON 文本 → `JsonValue`。 */
protected func asJson(reply: Reply): Option<JsonValue> {
    match (asString(reply)) {
        case Some(text) => return Some(JsonValue.fromStr(text))
        case None => return None
    }
}

private func parseClusterNode(reply: Reply): ClusterNode {
    // 节点描述： [host, port, id, ...]；老版本可能不带 id
    let parts = itemsOf(reply)
    if (parts.size < 2) {
        throw RedisErrorException("cluster node must have at least host and port")
    }
    let host = asString(parts[0]) ?? ""
    let port = asInt(parts[1])
    let id = if (parts.size >= 3) { asString(parts[2]) ?? "" } else { "" }
    return ClusterNode(id, host, port, reply)
}

/** `CLUSTER SLOTS`：槽区间列表（每个区间含主节点与从节点数组）。 */
protected func asClusterSlots(reply: Reply): ArrayList<ClusterSlot> {
    let out = ArrayList<ClusterSlot>()
    for (item in itemsOf(reply)) {
        let parts = itemsOf(item)
        if (parts.size < 3) {
            throw RedisErrorException("cluster slot must have start, end and master, got ${parts.size}")
        }
        let start = asInt(parts[0])
        let end = asInt(parts[1])
        let master = parseClusterNode(parts[2])
        let replicas = ArrayList<ClusterNode>()
        for (i in 3..parts.size) {
            replicas.add(parseClusterNode(parts[i]))
        }
        out.add(ClusterSlot(start, end, master, replicas, item))
    }
    return out
}

/** `CLUSTER REPLICAS`/`CLUSTER SLAVES`：节点列表。 */
protected func asClusterNodes(reply: Reply): ArrayList<ClusterNode> {
    let out = ArrayList<ClusterNode>()
    for (item in itemsOf(reply)) {
        out.add(parseClusterNode(item))
    }
    return out
}

protected func lenientText(reply: Reply): String {
    match (reply) {
        case b: ReplyBulk => return String.fromUtf8(b.bytes)
        case v: ReplyVerbatim => return v.text
        case s: ReplySimple => return s.text
        case i: ReplyInteger => return i.value.toString()
        case d: ReplyDouble => return d.value.toString()
        case b: ReplyBool => return if (b.value) { "1" } else { "0" }
        case _ => return ""
    }
}

protected func lenientFloat(reply: Reply): Option<Float64> {
    match (reply) {
        case d: ReplyDouble => return Some(d.value)
        case i: ReplyInteger => return Some(Float64(i.value))
        case b: ReplyBulk => return b.bytes |> String.fromUtf8 |> Float64.tryParse
        case _ => return None
    }
}

protected func isArrayReply(reply: Reply): Bool {
    match (reply) {
        case _: ReplyArray => return true
        case _: ReplySet => return true
        case _ => return false
    }
}

/** `FT.SEARCH`：`[总数, id1, [字段...], id2, ...]`；`NOCONTENT` 时只有 id，没有字段数组。 */
protected func asSearchResult(reply: Reply): SearchResult {
    let parts = itemsOf(reply)
    if (parts.size == 0) {
        return SearchResult(0, ArrayList<SearchDoc>(), reply)
    }
    let total = asInt(parts[0])
    let docs = ArrayList<SearchDoc>()
    var i = 1
    while (i < parts.size) {
        let id = asString(parts[i]) ?? ""
        let fields = ArrayList<(String, String)>()
        var score: ?Float64 = None
        var payload: ?String = None
        if (i + 1 < parts.size && isArrayReply(parts[i + 1])) {
            let flat = itemsOf(parts[i + 1])
            if (flat.size % 2 != 0) {
                throw RedisErrorException("search doc fields must be pairs, got ${flat.size}")
            }
            var j = 0
            while (j + 1 < flat.size) {
                let k = lenientText(flat[j])
                let v = lenientText(flat[j + 1])
                fields.add((k, v))
                if (k == "__score") {
                    score = lenientFloat(flat[j + 1])
                }
                if (k == "__payload") {
                    payload = Some(v)
                }
                j += 2
            }
            i += 2
        } else {
            i += 1
        }
        docs.add(SearchDoc(id, fields, score, payload, parts[i - 1]))
    }
    return SearchResult(total, docs, reply)
}

/** `GEOSEARCH`/`GEORADIUS` 带 `WITH*`：每项为 `[member, (dist), (coords)]`，按形状逐项识别。 */
protected func asGeoResults(reply: Reply): ArrayList<GeoResult> {
    let out = ArrayList<GeoResult>()
    for (item in itemsOf(reply)) {
        let parts = itemsOf(item)
        if (parts.size == 0) {
            continue
        }
        let member = lenientText(parts[0])
        var dist: ?Float64 = None
        var coords: ?(Float64, Float64) = None
        for (i in 1..parts.size) {
            if (isArrayReply(parts[i])) {
                let pair = itemsOf(parts[i])
                if (pair.size == 2) {
                    coords = Some((lenientFloat(pair[0]) ?? 0.0, lenientFloat(pair[1]) ?? 0.0))
                }
            } else if (dist.isNone()) {
                dist = lenientFloat(parts[i])
            }
        }
        out.add(GeoResult(member, dist, coords, item))
    }
    return out
}

/** 数组 → `ArrayList<?Int64>`：`BITFIELD` 每个子指令一个结果，nil 表示该子指令无返回。 */
protected func asOptIntList(reply: Reply): ArrayList<Option<Int64>> {
    let out = ArrayList<Option<Int64>>()
    for (item in itemsOf(reply)) {
        out.add(asOptInt(item))
    }
    return out
}

/** `EVAL`/`EVALSHA`/`FCALL`：任意嵌套回复统一包装为 `LuaValue`。 */
protected func asLuaValue(reply: Reply): LuaValue {
    return LuaValue(reply)
}

/** `SLOWLOG GET`：每条为 `[id, 时间戳, 耗时(微秒), [命令...], (客户端地址), (客户端名)]`。 */
protected func asSlowlogEntries(reply: Reply): ArrayList<SlowlogEntry> {
    let out = ArrayList<SlowlogEntry>()
    for (item in itemsOf(reply)) {
        let parts = itemsOf(item)
        if (parts.size < 3) {
            throw RedisErrorException("slowlog entry must have at least 3 elements, got ${parts.size}")
        }
        let commands = if (parts.size >= 4 && isArrayReply(parts[3])) { asStringList(parts[3]) } else { ArrayList<String>() }
        let addr: ?String = if (parts.size >= 5) { asString(parts[4]) } else { None }
        let name: ?String = if (parts.size >= 6) { asString(parts[5]) } else { None }
        out.add(SlowlogEntry(asInt(parts[0]), asInt(parts[1]), asInt(parts[2]), commands, addr, name, item))
    }
    return out
}

/** `MODULE LIST`：每条为 `{name: ..., ver: ...}` 的扁平键值对 → 映射列表。 */
protected func asFlatMapList(reply: Reply): ArrayList<HashMap<String, String>> {
    let out = ArrayList<HashMap<String, String>>()
    for (item in itemsOf(reply)) {
        let flat = itemsOf(item)
        let m = HashMap<String, String>()
        var i = 0
        while (i + 1 < flat.size) {
            m[lenientText(flat[i])] = lenientText(flat[i + 1])
            i += 2
        }
        out.add(m)
    }
    return out
}

/** 扁平键值对数组 → `HashMap`（`XINFO STREAM`、`FT.INFO` 等）。 */
protected func asFlatMap(reply: Reply): HashMap<String, String> {
    let flat = itemsOf(reply)
    let m = HashMap<String, String>()
    var i = 0
    while (i + 1 < flat.size) {
        m[lenientText(flat[i])] = lenientText(flat[i + 1])
        i += 2
    }
    return m
}

/** 扁平 `[名字, 计数, ...]` → `HashMap<String, Int64>`（`PUBSUB NUMSUB`）。 */
protected func asStringIntMap(reply: Reply): HashMap<String, Int64> {
    let flat = itemsOf(reply)
    let m = HashMap<String, Int64>()
    var i = 0
    while (i + 1 < flat.size) {
        m[lenientText(flat[i])] = asInt(flat[i + 1])
        i += 2
    }
    return m
}

/** `GEOPOS`：每个成员一项，`[lon, lat]` 或空值 → `ArrayList<?(Float64, Float64)>`（经度、纬度）。 */
protected func asOptGeoCoords(reply: Reply): ArrayList<?(Float64, Float64)> {
    let out = ArrayList<?(Float64, Float64)>()
    for (item in itemsOf(reply)) {
        if (item.isNull()) {
            out.add(None)
            continue
        }
        let parts = itemsOf(item)
        if (parts.size != 2) {
            throw RedisErrorException("GEOPOS entry must have 2 elements, got ${parts.size}")
        }
        out.add(Some((asFloat(parts[0]), asFloat(parts[1]))))
    }
    return out
}

/**
 * `XREAD`/`XREADGROUP`：`{stream: entries}`。
 * RESP3 为 map（`itemsOf` 已展平为 `[stream, entries, ...]`）；RESP2 为 `[[stream, entries], ...]`。
 * 空回复（超时 nil）→ 空列表。
 */
protected func asStreamReads(reply: Reply): ArrayList<StreamRead> {
    let out = ArrayList<StreamRead>()
    if (reply.isNull()) {
        return out
    }
    let flat = itemsOf(reply)
    if (flat.size == 0) {
        return out
    }
    // RESP2：数组元素本身是二元组 [stream, entries]
    if (isArrayReply(flat[0])) {
        for (item in flat) {
            let pair = itemsOf(item)
            if (pair.size != 2) {
                throw RedisErrorException("XREAD stream entry must be [stream, entries], got ${pair.size} elements")
            }
            out.add(StreamRead(asString(pair[0]) ?? "", asStreamEntries(pair[1]), reply))
        }
        return out
    }
    // RESP3 map：展平后的 k, v, k, v ...
    if (flat.size % 2 != 0) {
        throw RedisErrorException("XREAD map reply must have even flat length, got ${flat.size}")
    }
    var i = 0
    while (i + 1 < flat.size) {
        out.add(StreamRead(lenientText(flat[i]), asStreamEntries(flat[i + 1]), reply))
        i += 2
    }
    return out
}

/** `XINFO STREAM`：标量字段取 length/groups，嵌套的 first-entry/last-entry 解析为 StreamEntry。 */
protected func asStreamInfo(reply: Reply): StreamInfo {
    let flat = itemsOf(reply)
    var length: Int64 = 0
    var groups: Int64 = 0
    var first: ?StreamEntry = None
    var last: ?StreamEntry = None
    var i = 0
    while (i + 1 < flat.size) {
        let key = lenientText(flat[i])
        let v = flat[i + 1]
        if (key == "length") {
            length = asInt(v)
        } else if (key == "groups") {
            groups = asInt(v)
        } else if (key == "first-entry") {
            if (!v.isNull()) {
                first = Some(parseStreamEntry(v))
            }
        } else if (key == "last-entry") {
            if (!v.isNull()) {
                last = Some(parseStreamEntry(v))
            }
        }
        i += 2
    }
    return StreamInfo(length, groups, first, last, reply)
}

/** `XAUTOCLAIM`：`[next-id, entries, deleted-ids]`。 */
protected func asAutoClaim(reply: Reply): AutoClaimResult {
    let parts = itemsOf(reply)
    if (parts.size != 3) {
        throw RedisErrorException("XAUTOCLAIM reply must have 3 elements, got ${parts.size}")
    }
    let nextId = asString(parts[0]) ?? ""
    let entries = asStreamEntries(parts[1])
    let deleted = asStringList(parts[2])
    return AutoClaimResult(nextId, entries, deleted, reply)
}

/** `ACL GETUSER`：用户不存在时回复 `_
` → `None`；否则解析 map 的标量与数组字段。 */
protected func asOptAclUser(reply: Reply): ?AclUser {
    if (reply.isNull()) {
        return None
    }
    let flat = itemsOf(reply)
    var flags = ArrayList<String>()
    var passwords = ArrayList<String>()
    var commands = ""
    var keys = ""
    var channels = ""
    var i = 0
    while (i + 1 < flat.size) {
        let field = lenientText(flat[i])
        let v = flat[i + 1]
        if (field == "flags") {
            flags = asStringList(v)
        } else if (field == "passwords") {
            passwords = asStringList(v)
        } else if (field == "commands") {
            commands = lenientText(v)
        } else if (field == "keys") {
            keys = lenientText(v)
        } else if (field == "channels") {
            channels = lenientText(v)
        }
        i += 2
    }
    return Some(AclUser(flags, passwords, commands, keys, channels, reply))
}

/** `LATENCY LATEST`：每个事件为 `[name, timestamp, latest, max]` 四元组。 */
protected func asLatencyEvents(reply: Reply): ArrayList<LatencyEvent> {
    let out = ArrayList<LatencyEvent>()
    for (item in itemsOf(reply)) {
        let parts = itemsOf(item)
        if (parts.size != 4) {
            throw RedisErrorException("LATENCY LATEST event must have 4 elements, got ${parts.size}")
        }
        out.add(LatencyEvent(lenientText(parts[0]), asInt(parts[1]), asInt(parts[2]), asInt(parts[3]), item))
    }
    return out
}

/**
 * `VLINKS`（不含 WITHSCORES）：外层为层数组，每层是邻居元素名列表 → 嵌套列表。
 * 如 HNSW 只有一层时形如 `[["b"]]`。
 */
protected func asStringLists(reply: Reply): ArrayList<ArrayList<String>> {
    let out = ArrayList<ArrayList<String>>()
    for (item in itemsOf(reply)) {
        out.add(asStringList(item))
    }
    return out
}
