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


public interface SortedSetCommand {
    func bzmove(source: String, destination: String, timeout: Duration, min!: Bool, max!: Bool, count!: ?Int64): ?String
    func bzmpop(timeout: Duration, keys: Array<String>, min!: Bool, max!: Bool, count!: ?Int64): ?(String, ArrayList<(String, Float64)>)
    func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64)
    func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64)
    func zadd(key: String, scores: Array<(Float64, String)>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool, change!: Bool, increment!: Bool): Int64
    func zcard(key: String): Int64
    func zcount(key: String, min: Float64, max: Float64): Int64
    func zdiff(keys: Array<String>, withscores!: Bool): ArrayList<String>
    func zdiffstore(destination: String, keys: Array<String>): Int64
    func zincrby(key: String, increment: Float64, member: String): Float64
    func zinter(keys: Array<String>, weightsWeights!: Array<Int64>, sum!: Bool, min!: Bool, max!: Bool, count!: Bool, withscores!: Bool): ArrayList<String>
    func zintercard(keys: Array<String>, limit!: ?Int64): Int64
    func zinterstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64>, sum!: Bool, min!: Bool, max!: Bool, count!: Bool): Int64
    func zlexcount(key: String, min: String, max: String): Int64
    func zmove(source: String, destination: String, min!: Bool, max!: Bool, byscoreScoreMin!: ?Float64, byscoreScoreMax!: ?Float64, count!: ?Int64): ?String
    func zmovemember(source: String, destination: String, membersMembers: Array<String>, nx!: Bool, xx!: Bool): ArrayList<?String>
    func zmpop(keys: Array<String>, min!: Bool, max!: Bool, count!: ?Int64): ?(String, ArrayList<(String, Float64)>)
    func zmscore(key: String, members: Array<String>): ArrayList<?Float64>
    func zpopmax(key: String, count!: ?Int64): ArrayList<(String, Float64)>
    func zpopmin(key: String, count!: ?Int64): ArrayList<(String, Float64)>
    func zrandmember(key: String): ?String
    func zrange(key: String, start: String, stop: String, byscore!: Bool, bylex!: Bool, rev!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64, withscores!: Bool): ArrayList<(String, Float64)>
    func zrangebylex(key: String, min: String, max: String, limitOffset!: ?Int64, limitCount!: ?Int64): ArrayList<String>
    func zrangebyscore(key: String, min: Float64, max: Float64, withscores!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64): ArrayList<(String, Float64)>
    func zrangestore(dst: String, src: String, min: String, max: String, byscore!: Bool, bylex!: Bool, rev!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64): Int64
    func zrank(key: String, member: String): ?Int64
    func zrem(key: String, members: Array<String>): Int64
    func zremrangebylex(key: String, min: String, max: String): Int64
    func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64
    func zremrangebyscore(key: String, min: Float64, max: Float64): Int64
    func zrevrange(key: String, start: Int64, stop: Int64, withscores!: Bool): ArrayList<(String, Float64)>
    func zrevrangebylex(key: String, max: String, min: String, limitOffset!: ?Int64, limitCount!: ?Int64): ArrayList<String>
    func zrevrangebyscore(key: String, max: Float64, min: Float64, withscores!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64): ArrayList<(String, Float64)>
    func zrevrank(key: String, member: String): ?Int64
    func zscan(key: String, cursor: Int64, matchCmdPattern!: ?String, count!: ?Int64): (Int64, ArrayList<(String, Float64)>)
    func zscore(key: String, member: String): ?Float64
    func zunion(keys: Array<String>, weightsWeights!: Array<Int64>, sum!: Bool, min!: Bool, max!: Bool, count!: Bool, withscores!: Bool): ArrayList<String>
    func zunionstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64>, sum!: Bool, min!: Bool, max!: Bool, count!: Bool): Int64
    func zrandmemberOne(key: String): ?String
    func zrandmemberCount(key: String, count: Int64): ArrayList<String>
    func zrankWithScore(key: String, member: String): ?(Int64, Float64)
    func zrevrankWithScore(key: String, member: String): ?(Int64, Float64)
}
