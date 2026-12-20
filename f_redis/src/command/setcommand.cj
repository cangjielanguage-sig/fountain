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


public interface SetCommand {
    func sadd(key: String, members: Array<String>): Int64
    func saddex(key: String, membersMembers: Array<String>, mnx!: Bool, mxx!: Bool, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, keepttl!: Bool): Int64
    func scard(key: String): Int64
    func sdiff(keys: Array<String>): ArrayList<String>
    func sdiffcard(keys: Array<String>, limit!: ?Int64): Int64
    func sdiffstore(destination: String, keys: Array<String>): Int64
    func sexpire(key: String, seconds: Int64, membersMembers: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64>
    func sexpireat(key: String, unixTimeSeconds: Int64, membersMembers: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64>
    func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func sinter(keys: Array<String>): ArrayList<String>
    func sintercard(keys: Array<String>, limit!: ?Int64): Int64
    func sinterstore(destination: String, keys: Array<String>): Int64
    func sismember(key: String, member: String): Bool
    func smembers(key: String): HashSet<String>
    func smismember(key: String, members: Array<String>): ArrayList<Bool>
    func smove(source: String, destination: String, member: String): Bool
    func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func spexpire(key: String, milliseconds: Int64, membersMembers: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64>
    func spexpireat(key: String, unixTimeMilliseconds: Int64, membersMembers: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64>
    func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func spop(key: String): ?String
    func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func srandmember(key: String): ?String
    func srem(key: String, members: Array<String>): Int64
    func sscan(key: String, cursor: Int64, matchCmdPattern!: ?String, count!: ?Int64): (Int64, ArrayList<String>)
    func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64>
    func sunion(keys: Array<String>): ArrayList<String>
    func sunioncard(keys: Array<String>, approx!: Bool, limit!: ?Int64): Int64
    func sunionstore(destination: String, keys: Array<String>): Int64
    func srandmemberOne(key: String): ?String
    func spopCount(key: String, count: Int64): ArrayList<String>
    func srandmemberCount(key: String, count: Int64): ArrayList<String>
}
