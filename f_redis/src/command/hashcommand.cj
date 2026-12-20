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


public interface HashCommand {
    func hdel(key: String, fields: Array<String>): Int64
    func hexists(key: String, field: String): Bool
    func hexpire(key: String, seconds: Int64, fieldsFields: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64>
    func hexpireat(key: String, unixTimeSeconds: Int64, fieldsFields: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64>
    func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hget(key: String, field: String): ?String
    func hgetall(key: String): HashMap<String, String>
    func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String>
    func hgetex(key: String, fieldsFields: Array<String>, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, persist!: Bool): ArrayList<?String>
    func himport(args: Array<String>): PendingReply
    func himportDiscard(fieldsetName: String): PendingReply
    func himportDiscardall(): PendingReply
    func himportPrepare(fieldsetName: String, fields: Array<String>): PendingReply
    func himportSet(key: String, fieldsetName: String, values: Array<String>): PendingReply
    func hincrby(key: String, field: String, increment: Int64): Int64
    func hincrbyfloat(key: String, field: String, increment: Float64): Float64
    func hkeys(key: String): ArrayList<String>
    func hlen(key: String): Int64
    func hmget(key: String, fields: Array<String>): ArrayList<?String>
    func hmset(key: String, fields: Array<(String, String)>): Bool
    func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hpexpire(key: String, milliseconds: Int64, fieldsFields: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64>
    func hpexpireat(key: String, unixTimeMilliseconds: Int64, fieldsFields: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64>
    func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hrandfield(key: String): ?String
    func hscan(key: String, cursor: Int64, matchCmdPattern!: ?String, count!: ?Int64): (Int64, ArrayList<(String, String)>)
    func hset(key: String, fields: Array<(String, String)>): Int64
    func hsetex(key: String, fields: Array<(String, String)>, fnx!: Bool, fxx!: Bool, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, keepttl!: Bool): Int64
    func hsetnx(key: String, field: String, value: String): Bool
    func hstrlen(key: String, field: String): Int64
    func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64>
    func hvals(key: String): ArrayList<String>
    func hrandfieldOne(key: String): ?String
    func hrandfieldCount(key: String, count: Int64): ArrayList<String>
}
