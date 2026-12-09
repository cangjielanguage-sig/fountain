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

import std.collection.ArrayList
import fountain::f_data.json.JsonValue
import fountain::f_redis.convert.{asFloat, asInt, asString, itemsOf}
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.Reply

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
