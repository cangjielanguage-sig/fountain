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


public interface ArrayCommand {
    func arcount(key: String): Int64
    func ardel(key: String, indexs: Array<Int64>): Int64
    func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64
    func arget(key: String, index: Int64): ?String
    func argetrange(key: String, start: Int64, end: Int64): ArrayList<String>
    func argrep(key: String, start: String, end: String, exact!: Bool, string!: ?String, matchCmd!: Bool, string2!: ?String, glob!: Bool, pattern!: ?String, re!: Bool, pattern2!: ?String, and!: Bool, or!: Bool, limit!: ?Int64, withvalues!: Bool, nocase!: Bool): Int64
    func arinfo(key: String, full!: Bool): HashMap<String, String>
    func arinsert(key: String, values: Array<String>): Int64
    func arlastitems(key: String, count: Int64, rev!: Bool): ArrayList<String>
    func arlen(key: String): Int64
    func armget(key: String, indexs: Array<Int64>): ArrayList<?String>
    func armset(key: String, indexs: Array<(Int64, String)>): Int64
    func arnext(key: String): Int64
    func arop(key: String, start: Int64, end: Int64, sum!: Bool, min!: Bool, max!: Bool, and!: Bool, or!: Bool, xor!: Bool, matchCmd!: Bool, value!: ?String, used!: Bool): PendingReply
    func arring(key: String, size: Int64, values: Array<String>): Int64
    func arscan(key: String, start: Int64, end: Int64, limit!: ?Int64): (Int64, ArrayList<String>)
    func arseek(key: String, index: Int64): Int64
    func arset(key: String, index: Int64, values: Array<String>): Int64
}
