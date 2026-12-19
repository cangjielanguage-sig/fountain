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


public interface ListCommand {
    func blmove(source: String, destination: String, timeout: Duration, left!: Bool, right!: Bool, left2!: Bool, right2!: Bool): ?String
    func blmovem(source: String, destination: String, timeout: Duration, left!: Bool, right!: Bool, left2!: Bool, right2!: Bool, count!: ?Int64, exactly!: ?Int64, obo!: Bool, bulk!: Bool): ArrayList<?String>
    func blmpop(timeout: Duration, keys: Array<String>, left!: Bool, right!: Bool, count!: ?Int64): ?(String, ArrayList<String>)
    func blpop(keys: Array<String>, timeout: Duration): ?(String, String)
    func brpop(keys: Array<String>, timeout: Duration): ?(String, String)
    func brpoplpush(source: String, destination: String, timeout: Duration): ?String
    func lindex(key: String, index: Int64): ?String
    func linsert(key: String, pivot: String, element: String, before!: Bool, after!: Bool): Int64
    func llen(key: String): Int64
    func lmove(source: String, destination: String, left!: Bool, right!: Bool, left2!: Bool, right2!: Bool): ?String
    func lmovem(source: String, destination: String, left!: Bool, right!: Bool, left2!: Bool, right2!: Bool, count!: ?Int64, exactly!: ?Int64, obo!: Bool, bulk!: Bool): ArrayList<?String>
    func lmpop(keys: Array<String>, left!: Bool, right!: Bool, count!: ?Int64): ?(String, ArrayList<String>)
    func lpop(key: String): ?String
    func lpos(key: String, element: String, rank!: ?Int64, maxlenLen!: ?Int64): ?Int64
    func lpush(key: String, elements: Array<String>): Int64
    func lpushx(key: String, elements: Array<String>): Int64
    func lrange(key: String, start: Int64, stop: Int64): ArrayList<String>
    func lrem(key: String, count: Int64, element: String): Int64
    func lset(key: String, index: Int64, element: String): Bool
    func ltrim(key: String, start: Int64, stop: Int64): Bool
    func rpop(key: String): ?String
    func rpoplpush(source: String, destination: String): ?String
    func rpush(key: String, elements: Array<String>): Int64
    func rpushx(key: String, elements: Array<String>): Int64
    func lpopCount(key: String, count: Int64): ArrayList<String>
    func rpopCount(key: String, count: Int64): ArrayList<String>
}
