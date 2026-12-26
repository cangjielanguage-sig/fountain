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
package fountain::f_redis.command

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*

import std.time.DateTime
import fountain::f_data.base.{DataFields, THROWING_ON_INT_OVERFLOW}
import fountain::f_data.json.{fromJson, toJson}
import fountain::f_redis.exception.RedisErrorException

public interface Command <: Resource & StringCommand & HashCommand & ListCommand & SetCommand & SortedSetCommand & StreamCommand & BitmapCommand & ArrayCommand & HyperLogLogCommand & GeospatialCommand & JsonCommand & SearchCommand & TimeSeriesCommand & VectorSetCommand & PubSubCommand & TransactionCommand & ScriptingCommand & ConnectionCommand & ServerCommand & ClusterCommand & GenericCommand & BloomCommand {
    /** 按 pattern 扫描并分批删除匹配键，返回实际删除键数。 */
    func delKeys(scanSize: Int64, pattern: String): Int64

    /** 等价于 delKeys(100000, pattern)。 */
    func delKeys(pattern: String): Int64 {
        delKeys(100000, pattern)
    }

    /** 读取 JSON 对象；键不存在或无法还原时分别返回 None / 抛异常。 */
    func getObjectFromJson<T>(key: String): ?T where T <: DataFields<T> {
        return readObjectFromJson<T>(this, key, None<Int64>, None<Int64>)
    }

    /** 读取 JSON 对象并把键的过期时间刷新为 expire 秒。 */
    func getObjectFromJson<T>(key: String, expire: Int64): ?T where T <: DataFields<T> {
        return readObjectFromJson<T>(this, key, Some(expire), None<Int64>)
    }

    /** 读取 JSON 对象并把键的过期时间刷新为 expireAt 对应的 Unix 秒。 */
    func getObjectFromJson<T>(key: String, expireAt: DateTime): ?T where T <: DataFields<T> {
        return readObjectFromJson<T>(this, key, None<Int64>, Some(unixSeconds(expireAt)))
    }

    /** 读取 JSON 对象；未命中时调用 supplier 写入并返回其结果。 */
    func getObjectFromJson<T>(key: String, supplier: () -> T): T where T <: DataFields<T> {
        return getOrCreateObjectFromJson<T>(this, key, None<Int64>, None<Int64>, supplier)
    }

    /** 读取 JSON 对象并刷新 expire 秒 TTL；未命中时调用 supplier 并以该 TTL 写入。 */
    func getObjectFromJson<T>(key: String, expire: Int64, supplier: () -> T): T where T <: DataFields<T> {
        return getOrCreateObjectFromJson<T>(this, key, Some(expire), None<Int64>, supplier)
    }

    /** 读取 JSON 对象并刷新 expireAt 对应 TTL；未命中时调用 supplier 并以该 TTL 写入。 */
    func getObjectFromJson<T>(key: String, expireAt: DateTime, supplier: () -> T): T where T <: DataFields<T> {
        return getOrCreateObjectFromJson<T>(this, key, None<Int64>, Some(unixSeconds(expireAt)), supplier)
    }
}

private func unixSeconds(time: DateTime): Int64 {
    return time.toUnixTimeStamp().toSeconds()
}

private func isUnknownJsonCommand(e: RedisErrorException, command: String): Bool {
    let message = e.message.toAsciiLower()
    return message.contains("unknown command") && message.contains(command.toAsciiLower())
}

private func refreshExpire(cmd: Command, key: String, expireSeconds: ?Int64, expireAtUnixSeconds: ?Int64): Unit {
    if (let Some(seconds) <- expireSeconds) {
        cmd.expire(key, seconds, nx: false, xx: false, gt: false, lt: false)
    } else if (let Some(unix) <- expireAtUnixSeconds) {
        cmd.expireat(key, unix, nx: false, xx: false, gt: false, lt: false)
    }
}

private func decodeObject<T>(text: String, key: String): ?T where T <: DataFields<T> {
    let value: ?T = fromJson<T>(text, flag: THROWING_ON_INT_OVERFLOW)
    match (value) {
        case Some(obj) => return Some<T>(obj)
        case None => throw RedisErrorException("stored JSON for key '" + key + "' cannot be converted")
    }
}

private func readStringObject<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                 expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    let text: ?String = if (expireSeconds.isSome() || expireAtUnixSeconds.isSome()) {
        cmd.getex(key, exSeconds: expireSeconds, pxMilliseconds: None,
                  exatUnixTimeSeconds: expireAtUnixSeconds, pxatUnixTimeMilliseconds: None, persist: false)
    } else {
        cmd.get(key)
    }
    match (text) {
        case Some(value) => return decodeObject<T>(value, key)
        case None => return None<T>
    }
}

private func readObjectFromJson<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                   expireAtUnixSeconds: ?Int64): ?T where T <: DataFields<T> {
    var jsonValue: ?JsonValue = None<JsonValue>
    var useStringPath = false
    try {
        jsonValue = cmd.jsonGet(key, indent: None, newline: None, space: None,
                                formatSTRING: false, formatEXPAND1: false, formatEXPAND: false, paths: [])
    } catch (e: RedisErrorException) {
        if (!isUnknownJsonCommand(e, "JSON.GET")) {
            throw e
        }
        useStringPath = true
    }
    if (useStringPath) {
        return readStringObject<T>(cmd, key, expireSeconds, expireAtUnixSeconds)
    }
    match (jsonValue) {
        case Some(value) =>
            refreshExpire(cmd, key, expireSeconds, expireAtUnixSeconds)
            return decodeObject<T>(value.toJsonString(false), key)
        case None => return None<T>
    }
}

private func writeObjectFromJson<T>(cmd: Command, key: String, value: T, expireSeconds: ?Int64,
                                    expireAtUnixSeconds: ?Int64): Unit where T <: DataFields<T> {
    let text = toJson<T>(value)
    var storedByJson = false
    try {
        cmd.jsonSet(key, "$", text, nx: false, xx: false,
                    fphaBF16: false, fphaFP16: false, fphaFP32: false, fphaFP64: false,
                    formatSTRING: false, formatJSON: false, formatBSON: false)
        storedByJson = true
    } catch (e: RedisErrorException) {
        if (!isUnknownJsonCommand(e, "JSON.SET")) {
            throw e
        }
    }
    if (storedByJson) {
        refreshExpire(cmd, key, expireSeconds, expireAtUnixSeconds)
    } else {
        cmd.set(key, text, nx: false, xx: false, ifeqValue: None, ifneValue: None,
                ifdeqDigest: None, ifdneDigest: None, get: false,
                exSeconds: expireSeconds, pxMilliseconds: None,
                exatUnixTimeSeconds: expireAtUnixSeconds, pxatUnixTimeMilliseconds: None,
                keepttl: false)
    }
}

private func getOrCreateObjectFromJson<T>(cmd: Command, key: String, expireSeconds: ?Int64,
                                          expireAtUnixSeconds: ?Int64, supplier: () -> T): T where T <: DataFields<T> {
    match (readObjectFromJson<T>(cmd, key, expireSeconds, expireAtUnixSeconds)) {
        case Some(value) => return value
        case None =>
            let value = supplier()
            writeObjectFromJson<T>(cmd, key, value, expireSeconds, expireAtUnixSeconds)
            return value
    }
}
