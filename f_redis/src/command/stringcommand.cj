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


public interface StringCommand {
    func append(key: String, value: String): Int64
    func decr(key: String): Int64
    func decrby(key: String, decrement: Int64): Int64
    func delex(key: String, ifeqValue!: ?String, ifneValue!: ?String, ifdeqDigest!: ?String, ifdneDigest!: ?String): Bool
    func digest(key: String): String
    func get(key: String): ?String
    func getdel(key: String): ?String
    func getex(key: String, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, persist!: Bool): ?String
    func getrange(key: String, start: Int64, end: Int64): ?String
    func getset(key: String, value: String): ?String
    func incr(key: String): Int64
    func incrby(key: String, increment: Int64): Int64
    func incrbyfloat(key: String, increment: Float64): Float64
    func increx(key: String, byfloatFloat!: ?Float64, byintInteger!: ?Int64, saturate!: Bool, lboundLowerbound!: ?String, uboundUpperbound!: ?String, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, persist!: Bool, enx!: Bool): ?Int64
    func lcs(key1: String, key2: String, len!: Bool, idx!: Bool, minMatchLen!: ?Int64, withmatchlen!: Bool): ?String
    func mget(keys: Array<String>): ArrayList<String>
    func mset(keys: Array<(String, String)>): Bool
    func msetex(numkeys: Int64, keys: Array<(String, String)>, nx!: Bool, xx!: Bool, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, keepttl!: Bool): Bool
    func msetnx(keys: Array<(String, String)>): Bool
    func psetex(key: String, milliseconds: Int64, value: String): Bool
    func set(key: String, value: String, nx!: Bool, xx!: Bool, ifeqValue!: ?String, ifneValue!: ?String, ifdeqDigest!: ?String, ifdneDigest!: ?String, get!: Bool, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, keepttl!: Bool): Bool
    func setex(key: String, seconds: Int64, value: String): Bool
    func setnx(key: String, value: String): Bool
    func setrange(key: String, offset: Int64, value: String): Int64
    func strlen(key: String): Int64
    func substr(key: String, start: Int64, end: Int64): ?String
}
