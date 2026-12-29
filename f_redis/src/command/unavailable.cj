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


public class UnavailableNodeCommand <: Command {
    private let peer: String

    protected init(host: String, port: UInt16) {
        this.peer = host + ":" + port.toString()
    }

    public func isClosed(): Bool {
        return false
    }

    public func close(): Unit {}

    public func delKeys(scanSize: Int64, pattern: String): Int64 {
        throw UnavailableNodeException(peer)
    }

    public func append(key: String, value: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func decr(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func decrby(key: String, decrement: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func delex(key: String, ifeqValue!: ?String, ifneValue!: ?String, ifdeqDigest!: ?String, ifdneDigest!: ?String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func digest(key: String): String {
        throw UnavailableNodeException(peer)
    }
    public func get(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func getdel(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func getex(key: String, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, persist!: Bool): ?String {
        throw UnavailableNodeException(peer)
    }
    public func getrange(key: String, start: Int64, end: Int64): ?String {
        throw UnavailableNodeException(peer)
    }
    public func getset(key: String, value: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func incr(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func incrby(key: String, increment: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func incrbyfloat(key: String, increment: Float64): Float64 {
        throw UnavailableNodeException(peer)
    }
    public func increx(key: String, byfloatFloat!: ?Float64, byintInteger!: ?Int64, saturate!: Bool, lboundLowerbound!: ?String, uboundUpperbound!: ?String, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, persist!: Bool, enx!: Bool): ?Int64 {
        throw UnavailableNodeException(peer)
    }
    public func lcs(key1: String, key2: String, len!: Bool, idx!: Bool, minMatchLen!: ?Int64, withmatchlen!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func mget(keys: Array<String>): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func mset(keys: Array<(String, String)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func msetex(keys: Array<(String, String)>, nx!: Bool, xx!: Bool, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, keepttl!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func msetnx(keys: Array<(String, String)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func psetex(key: String, milliseconds: Int64, value: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func set(key: String, value: String, nx!: Bool, xx!: Bool, ifeqValue!: ?String, ifneValue!: ?String, ifdeqDigest!: ?String, ifdneDigest!: ?String, get!: Bool, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, keepttl!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func setex(key: String, seconds: Int64, value: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func setnx(key: String, value: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func setrange(key: String, offset: Int64, value: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func strlen(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func substr(key: String, start: Int64, end: Int64): ?String {
        throw UnavailableNodeException(peer)
    }
    public func hdel(key: String, fields: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func hexists(key: String, field: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func hexpire(key: String, seconds: Int64, fieldsFields: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hexpireat(key: String, unixTimeSeconds: Int64, fieldsFields: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hget(key: String, field: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func hgetall(key: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func hgetex(key: String, fieldsFields: Array<String>, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, persist!: Bool): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func himport(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func himportDiscard(fieldsetName: String): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func himportDiscardall(): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func himportPrepare(fieldsetName: String, fields: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func himportSet(key: String, fieldsetName: String, values: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func hincrby(key: String, field: String, increment: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func hincrbyfloat(key: String, field: String, increment: Float64): Float64 {
        throw UnavailableNodeException(peer)
    }
    public func hkeys(key: String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func hlen(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func hmget(key: String, fields: Array<String>): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func hmset(key: String, fields: Array<(String, String)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hpexpire(key: String, milliseconds: Int64, fieldsFields: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hpexpireat(key: String, unixTimeMilliseconds: Int64, fieldsFields: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hrandfield(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func hscan(key: String, cursor: Int64, matchCmdPattern!: ?String, count!: ?Int64): (Int64, ArrayList<(String, String)>) {
        throw UnavailableNodeException(peer)
    }
    public func hset(key: String, fields: Array<(String, String)>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func hsetex(key: String, fields: Array<(String, String)>, fnx!: Bool, fxx!: Bool, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, keepttl!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func hsetnx(key: String, field: String, value: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func hstrlen(key: String, field: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func hvals(key: String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func blmove(source: String, destination: String, timeout: Duration, left!: Bool, right!: Bool, left2!: Bool, right2!: Bool): ?String {
        throw UnavailableNodeException(peer)
    }
    public func blmovem(source: String, destination: String, timeout: Duration, left!: Bool, right!: Bool, left2!: Bool, right2!: Bool, count!: ?Int64, exactly!: ?Int64, obo!: Bool, bulk!: Bool): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func blmpop(timeout: Duration, keys: Array<String>, left!: Bool, right!: Bool, count!: ?Int64): ?(String, ArrayList<String>) {
        throw UnavailableNodeException(peer)
    }
    public func blpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        throw UnavailableNodeException(peer)
    }
    public func brpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        throw UnavailableNodeException(peer)
    }
    public func brpoplpush(source: String, destination: String, timeout: Duration): ?String {
        throw UnavailableNodeException(peer)
    }
    public func lindex(key: String, index: Int64): ?String {
        throw UnavailableNodeException(peer)
    }
    public func linsert(key: String, pivot: String, element: String, before!: Bool, after!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func llen(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func lmove(source: String, destination: String, left!: Bool, right!: Bool, left2!: Bool, right2!: Bool): ?String {
        throw UnavailableNodeException(peer)
    }
    public func lmovem(source: String, destination: String, left!: Bool, right!: Bool, left2!: Bool, right2!: Bool, count!: ?Int64, exactly!: ?Int64, obo!: Bool, bulk!: Bool): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func lmpop(keys: Array<String>, left!: Bool, right!: Bool, count!: ?Int64): ?(String, ArrayList<String>) {
        throw UnavailableNodeException(peer)
    }
    public func lpop(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func lpos(key: String, element: String, rank!: ?Int64, maxlenLen!: ?Int64): ?Int64 {
        throw UnavailableNodeException(peer)
    }
    public func lpush(key: String, elements: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func lpushx(key: String, elements: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func lrange(key: String, start: Int64, stop: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func lrem(key: String, count: Int64, element: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func lset(key: String, index: Int64, element: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ltrim(key: String, start: Int64, stop: Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func rpop(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func rpoplpush(source: String, destination: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func rpush(key: String, elements: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func rpushx(key: String, elements: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func sadd(key: String, members: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func saddex(key: String, membersMembers: Array<String>, mnx!: Bool, mxx!: Bool, exSeconds!: ?Int64, pxMilliseconds!: ?Int64, exatUnixTimeSeconds!: ?Int64, pxatUnixTimeMilliseconds!: ?Int64, keepttl!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func scard(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func sdiff(keys: Array<String>): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func sdiffcard(keys: Array<String>, limit!: ?Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func sdiffstore(destination: String, keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func sexpire(key: String, seconds: Int64, membersMembers: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func sexpireat(key: String, unixTimeSeconds: Int64, membersMembers: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func sinter(keys: Array<String>): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func sintercard(keys: Array<String>, limit!: ?Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func sinterstore(destination: String, keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func sismember(key: String, member: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func smembers(key: String): HashSet<String> {
        throw UnavailableNodeException(peer)
    }
    public func smismember(key: String, members: Array<String>): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func smove(source: String, destination: String, member: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func spexpire(key: String, milliseconds: Int64, membersMembers: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func spexpireat(key: String, unixTimeMilliseconds: Int64, membersMembers: Array<String>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func spop(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func srandmember(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func srem(key: String, members: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func sscan(key: String, cursor: Int64, matchCmdPattern!: ?String, count!: ?Int64): (Int64, ArrayList<String>) {
        throw UnavailableNodeException(peer)
    }
    public func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func sunion(keys: Array<String>): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func sunioncard(keys: Array<String>, approx!: Bool, limit!: ?Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func sunionstore(destination: String, keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func bzmove(source: String, destination: String, timeout: Duration, min!: Bool, max!: Bool, count!: ?Int64): ?String {
        throw UnavailableNodeException(peer)
    }
    public func bzmpop(timeout: Duration, keys: Array<String>, min!: Bool, max!: Bool, count!: ?Int64): ?(String, ArrayList<(String, Float64)>) {
        throw UnavailableNodeException(peer)
    }
    public func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        throw UnavailableNodeException(peer)
    }
    public func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        throw UnavailableNodeException(peer)
    }
    public func zadd(key: String, scores: Array<(Float64, String)>, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool, change!: Bool, increment!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zcard(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zcount(key: String, min: Float64, max: Float64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zdiff(keys: Array<String>, withscores!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func zdiffstore(destination: String, keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zincrby(key: String, increment: Float64, member: String): Float64 {
        throw UnavailableNodeException(peer)
    }
    public func zinter(keys: Array<String>, weightsWeights!: Array<Int64>, sum!: Bool, min!: Bool, max!: Bool, count!: Bool, withscores!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func zintercard(keys: Array<String>, limit!: ?Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zinterstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64>, sum!: Bool, min!: Bool, max!: Bool, count!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zlexcount(key: String, min: String, max: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zmove(source: String, destination: String, min!: Bool, max!: Bool, byscoreScoreMin!: ?Float64, byscoreScoreMax!: ?Float64, count!: ?Int64): ?String {
        throw UnavailableNodeException(peer)
    }
    public func zmovemember(source: String, destination: String, membersMembers: Array<String>, nx!: Bool, xx!: Bool): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func zmpop(keys: Array<String>, min!: Bool, max!: Bool, count!: ?Int64): ?(String, ArrayList<(String, Float64)>) {
        throw UnavailableNodeException(peer)
    }
    public func zmscore(key: String, members: Array<String>): ArrayList<?Float64> {
        throw UnavailableNodeException(peer)
    }
    public func zpopmax(key: String, count!: ?Int64): ArrayList<(String, Float64)> {
        throw UnavailableNodeException(peer)
    }
    public func zpopmin(key: String, count!: ?Int64): ArrayList<(String, Float64)> {
        throw UnavailableNodeException(peer)
    }
    public func zrandmember(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func zrange(key: String, start: String, stop: String, byscore!: Bool, bylex!: Bool, rev!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64, withscores!: Bool): ArrayList<(String, Float64)> {
        throw UnavailableNodeException(peer)
    }
    public func zrangebylex(key: String, min: String, max: String, limitOffset!: ?Int64, limitCount!: ?Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func zrangebyscore(key: String, min: Float64, max: Float64, withscores!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64): ArrayList<(String, Float64)> {
        throw UnavailableNodeException(peer)
    }
    public func zrangestore(dst: String, src: String, min: String, max: String, byscore!: Bool, bylex!: Bool, rev!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zrank(key: String, member: String): ?Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zrem(key: String, members: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zremrangebylex(key: String, min: String, max: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zremrangebyscore(key: String, min: Float64, max: Float64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zrevrange(key: String, start: Int64, stop: Int64, withscores!: Bool): ArrayList<(String, Float64)> {
        throw UnavailableNodeException(peer)
    }
    public func zrevrangebylex(key: String, max: String, min: String, limitOffset!: ?Int64, limitCount!: ?Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func zrevrangebyscore(key: String, max: Float64, min: Float64, withscores!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64): ArrayList<(String, Float64)> {
        throw UnavailableNodeException(peer)
    }
    public func zrevrank(key: String, member: String): ?Int64 {
        throw UnavailableNodeException(peer)
    }
    public func zscan(key: String, cursor: Int64, matchCmdPattern!: ?String, count!: ?Int64): (Int64, ArrayList<(String, Float64)>) {
        throw UnavailableNodeException(peer)
    }
    public func zscore(key: String, member: String): ?Float64 {
        throw UnavailableNodeException(peer)
    }
    public func zunion(keys: Array<String>, weightsWeights!: Array<Int64>, sum!: Bool, min!: Bool, max!: Bool, count!: Bool, withscores!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func zunionstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64>, sum!: Bool, min!: Bool, max!: Bool, count!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func xack(key: String, group: String, ids: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func xackdel(key: String, group: String, idsIds: Array<String>, keepref!: Bool, delref!: Bool, acked!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func xadd(key: String, fields: Array<(String, String)>, nomkstream!: Bool, keepref!: Bool, delref!: Bool, acked!: Bool, idmpautoPid!: ?String, idmpPid!: ?String, idmpIid!: ?String, maxlen!: Bool, minid!: Bool, equal!: Bool, approximately!: Bool, threshold!: ?String, limitCount!: ?Int64, autoId!: Bool, id!: ?String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func xautoclaim(key: String, group: String, consumer: String, minIdleTime: Int64, start: String, count!: ?Int64): AutoClaimResult {
        throw UnavailableNodeException(peer)
    }
    public func xcfgset(key: String, idmpDuration!: ?Int64, idmpMaxsize!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func xclaim(key: String, group: String, consumer: String, minIdleTime: Int64, ids: Array<String>, idleMs!: ?Int64, timeUnixTimeMilliseconds!: ?Int64, retrycountCount!: ?Int64, force!: Bool, lastid!: ?String): ArrayList<StreamEntry> {
        throw UnavailableNodeException(peer)
    }
    public func xdel(key: String, ids: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func xdelex(key: String, idsIds: Array<String>, keepref!: Bool, delref!: Bool, acked!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func xgroup(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func xgroupCreate(key: String, group: String, id!: ?String, newId!: Bool, mkstream!: Bool, entriesread!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func xgroupDelconsumer(key: String, group: String, consumer: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func xgroupDestroy(key: String, group: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func xgroupHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func xgroupSetid(key: String, group: String, id!: ?String, newId!: Bool, entriesread!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func xidmprecord(key: String, pid: String, iid: String, streamId: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func xinfo(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func xinfoConsumers(key: String, group: String): ArrayList<HashMap<String, String>> {
        throw UnavailableNodeException(peer)
    }
    public func xinfoGroups(key: String): ArrayList<HashMap<String, String>> {
        throw UnavailableNodeException(peer)
    }
    public func xinfoHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func xinfoStream(key: String, fullCount!: ?Int64): StreamInfo {
        throw UnavailableNodeException(peer)
    }
    public func xlen(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func xnack(key: String, group: String, idsIds: Array<String>, silent!: Bool, fail!: Bool, fatal!: Bool, retrycountCount!: ?Int64, force!: Bool): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func xpending(key: String, group: String, idleMinIdleTime!: ?Int64, start!: ?String, end!: ?String, count!: ?Int64, consumer!: ?String): XPendingResult {
        throw UnavailableNodeException(peer)
    }
    public func xrange(key: String, start: String, end: String, count!: ?Int64): ArrayList<StreamEntry> {
        throw UnavailableNodeException(peer)
    }
    public func xread(streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64, maxcount!: ?Int64, maxsize!: ?Int64, blockMilliseconds!: ?Int64): ?ArrayList<StreamRead> {
        throw UnavailableNodeException(peer)
    }
    public func xreadgroup(group: String, groupConsumer: String, streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64, maxcount!: ?Int64, maxsize!: ?Int64, blockMilliseconds!: ?Int64, claimMinIdleTime!: ?Int64, noack!: Bool): ?ArrayList<StreamRead> {
        throw UnavailableNodeException(peer)
    }
    public func xrevrange(key: String, end: String, start: String, count!: ?Int64): ArrayList<StreamEntry> {
        throw UnavailableNodeException(peer)
    }
    public func xsetid(key: String, lastId: String, entriesAdded!: ?Int64, maxDeletedId!: ?String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func xtrim(key: String, threshold: String, maxlen!: Bool, minid!: Bool, equal!: Bool, approximately!: Bool, limitCount!: ?Int64, keepref!: Bool, delref!: Bool, acked!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func bitconvert(key: String): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func bitcount(key: String, start!: ?Int64, end!: ?Int64, byte!: Bool, bit!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func bitfield(key: String, getEncoding!: ?String, getOffset!: ?Int64, wrap!: Bool, sat!: Bool, fail!: Bool, setEncoding!: ?String, setOffset!: ?Int64, setValue!: ?Int64, incrbyEncoding!: ?String, incrbyOffset!: ?Int64, incrbyIncrement!: ?Int64): ArrayList<?Int64> {
        throw UnavailableNodeException(peer)
    }
    public func bitfieldRo(key: String, encodings!: Array<(String, Int64)>): ArrayList<?Int64> {
        throw UnavailableNodeException(peer)
    }
    public func bitop(destkey: String, keys: Array<String>, and!: Bool, or!: Bool, xor!: Bool, not!: Bool, diff!: Bool, diff1!: Bool, andor!: Bool, one!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func bitpos(key: String, bit: Int64, start!: ?Int64, end!: ?Int64, byte!: Bool, bit2!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func bitrangeintarray(key: String, start: Int64, end: Int64, byte!: Bool, bit!: Bool, limitCount!: ?Int64, zeros!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func bitroarop(op: String, destkey: String, keys: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func getbit(key: String, offset: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func setbit(key: String, offset: Int64, value: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func arcount(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func ardel(key: String, indexs: Array<Int64>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func arget(key: String, index: Int64): ?String {
        throw UnavailableNodeException(peer)
    }
    public func argetrange(key: String, start: Int64, end: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func argrep(key: String, start: String, end: String, exactString!: ?String, matchCmdString!: ?String, globPattern!: ?String, rePattern!: ?String, and!: Bool, or!: Bool, limit!: ?Int64, withvalues!: Bool, nocase!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func arinfo(key: String, full!: Bool): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func arinsert(key: String, values: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func arlastitems(key: String, count: Int64, rev!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func arlen(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func armget(key: String, indexs: Array<Int64>): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func armset(key: String, indexs: Array<(Int64, String)>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func arnext(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func arop(key: String, start: Int64, end: Int64, sum!: Bool, min!: Bool, max!: Bool, and!: Bool, or!: Bool, xor!: Bool, matchCmdValue!: ?String, used!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func arring(key: String, size: Int64, values: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func arscan(key: String, start: Int64, end: Int64, limit!: ?Int64): (Int64, ArrayList<String>) {
        throw UnavailableNodeException(peer)
    }
    public func arseek(key: String, index: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func arset(key: String, index: Int64, values: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func pfadd(key: String, elements!: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func pfcount(keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func pfdebug(subcommand: String, key: String): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func pfmerge(destkey: String, sourcekeys!: Array<String>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func pfselftest(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func geoadd(key: String, datas: Array<(Float64, Float64, String)>, nx!: Bool, xx!: Bool, change!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func geodist(key: String, member1: String, member2: String, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool): ?Float64 {
        throw UnavailableNodeException(peer)
    }
    public func geohash(key: String, members!: Array<String>): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func geopos(key: String, members!: Array<String>): ArrayList<?(Float64, Float64)> {
        throw UnavailableNodeException(peer)
    }
    public func georadius(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func georadiusbymember(key: String, member: String, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func georadiusbymemberRo(key: String, member: String, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func georadiusRo(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func geosearch(key: String, frommemberMember!: ?String, fromlonlatLongitude!: ?Float64, fromlonlatLatitude!: ?Float64, byradiusRadius!: ?Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, byboxWidth!: ?Float64, height!: ?Float64, m2!: Bool, km2!: Bool, ft2!: Bool, mi2!: Bool, asc!: Bool, desc!: Bool, count!: ?Int64, any!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func geosearchstore(destination: String, source: String, frommemberMember!: ?String, fromlonlatLongitude!: ?Float64, fromlonlatLatitude!: ?Float64, byradiusRadius!: ?Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, byboxWidth!: ?Float64, height!: ?Float64, m2!: Bool, km2!: Bool, ft2!: Bool, mi2!: Bool, asc!: Bool, desc!: Bool, count!: ?Int64, any!: Bool, storedist!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func jsonArrappend(key: String, path: String, jsons: Array<String>): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonArrindex(key: String, path: String, jsonValue: String, start!: ?Int64, stop!: ?Int64): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonArrinsert(key: String, path: String, index: Int64, jsons: Array<String>): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonArrlen(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonArrpop(key: String, formatSTRINGS!: Bool, formatEXPAND1!: Bool, formatEXPAND!: Bool, path!: ?String, index!: ?Int64): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonArrtrim(key: String, path: String, start: Int64, stop: Int64): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonClear(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonDebug(memory!: Bool, help!: Bool, key!: ?String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonDel(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonForget(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonGet(key: String, indent!: ?String, newline!: ?String, space!: ?String, formatSTRING!: Bool, formatEXPAND1!: Bool, formatEXPAND!: Bool, paths!: Array<String>): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonMerge(key: String, path: String, json: String, formatSTRING!: Bool, formatJSON!: Bool, formatBSON!: Bool): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonMget(keys: Array<String>, path: String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonMset(triplets: Array<(String, String, String)>): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonNumincrby(key: String, path: String, number: Float64): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonNummultby(key: String, path: String, number: Float64): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonNumpowby(key: String, path: String, number: Float64): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonObjkeys(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonObjlen(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonResp(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonSet(key: String, path: String, json: String, nx!: Bool, xx!: Bool, fphaBF16!: Bool, fphaFP16!: Bool, fphaFP32!: Bool, fphaFP64!: Bool, formatSTRING!: Bool, formatJSON!: Bool, formatBSON!: Bool): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonStrappend(key: String, jsonString: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonStrlen(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonToggle(key: String, path: String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func jsonType(key: String, path!: ?String): ?JsonValue {
        throw UnavailableNodeException(peer)
    }
    public func ftAggregate(index: String, query: String, verbatim!: Bool, counts!: Array<(String, String)>, timeout!: ?Duration, loadall!: Bool, groupbyNargs!: ?Int64, propertys!: Array<String>, reduceCount!: Bool, reduceCountDistinct!: Bool, reduceCountDistinctish!: Bool, reduceSum!: Bool, reduceMin!: Bool, reduceMax!: Bool, reduceAvg!: Bool, reduceStddev!: Bool, reduceQuantile!: Bool, reduceTolist!: Bool, reduceFirstValue!: Bool, reduceRandomSample!: Bool, reduceNargs!: ?Int64, reduceArgs!: Array<String>, collectNargs!: ?Int64, fieldsFields!: Array<String>, collectFieldsall!: Bool, sortbyNargs!: ?Int64, sortbyField!: ?String, sortbyAsc!: Bool, sortbyDesc!: Bool, limitOffset!: ?Int64, limitCount!: ?Int64, collectDistinct!: Bool, reduceAsCmdName!: ?String, sortbyNargs2!: ?Int64, property!: ?String, asc!: Bool, desc!: Bool, maxNum!: ?Int64, asCmdName!: ?String, limitOffset2!: ?Int64, limitNum!: ?Int64, filter!: ?String, withcursorCountReadSize!: ?Int64, withcursorMaxidleIdleTime!: ?Int64, paramsNargs!: ?Int64, paramsNames!: Array<(String, String)>, dialect!: ?Int64): ArrayList<HashMap<String, String>> {
        throw UnavailableNodeException(peer)
    }
    public func ftAliasadd(alias: String, index: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftAliasdel(alias: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftAliaslist(index: String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func ftAliasupdate(alias: String, index: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool, schema!: Bool, add!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftConfigGet(option: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func ftConfigHelp(option: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func ftConfigSet(option: String, value: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftCreate(index: String, fieldName: String, hash!: Bool, json!: Bool, enable!: Bool, disable!: Bool, prefixs!: Array<String>, filter!: ?String, languageDefaultLang!: ?String, languageFieldLangAttribute!: ?String, scoreDefaultScore!: ?Float64, scoreFieldScoreAttribute!: ?String, payloadFieldPayloadAttribute!: ?String, maxtextfields!: Bool, temporarySeconds!: ?Float64, nooffsets!: Bool, nohl!: Bool, nofields!: Bool, nofreqs!: Bool, stopwordsStopwords!: Array<String>, skipinitialscan!: Bool, schema!: Bool, asCmdAlias!: ?String, text!: Bool, tag!: Bool, numeric!: Bool, geo!: Bool, geoshape!: Bool, vector!: Bool, withsuffixtrie!: Bool, indexempty!: Bool, indexmissing!: Bool, sortableUNF!: Bool, noindex!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftCursorDel(index: String, cursorId: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftDictadd(dict: String, terms: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func ftDictdel(dict: String, terms: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func ftDictdump(dict: String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func ftDropindex(index: String, ddDeleteDocs!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftExplain(index: String, query: String, dialect!: ?Int64): String {
        throw UnavailableNodeException(peer)
    }
    public func ftExplaincli(index: String, query: String, dialect!: ?Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func ftHybrid(index: String, searchQuery: String, vsimField: String, vsimVector: String, searchScorer!: ?String, searchYieldScoreAs!: ?String, knnCount!: ?Int64, knnK!: ?Int64, knnEfRuntime!: ?Int64, knnRerank!: ?String, knnShardKRatio!: ?Float64, knnYieldScoreAs!: ?String, rangeCount!: ?Int64, rangeRadius!: ?Float64, rangeEpsilon!: ?Float64, rangeRerank!: ?String, rangeYieldScoreAs!: ?String, filterCount!: ?Int64, filterExpression!: ?String, filterAdhoc!: Bool, batchesBatchSizeValue!: ?Int64, rrfCount!: ?Int64, rrfConstant!: ?Float64, rrfWindow!: ?Int64, linearCount!: ?Int64, linearAlpha!: ?Float64, linearBeta!: ?Float64, linearWindow!: ?Int64, combineYieldScoreAs!: ?String, limitOffset!: ?Int64, limitNum!: ?Int64, sortby!: ?String, asc!: Bool, desc!: Bool, nosort!: Bool, explainscore!: Bool, paramsNargs!: ?Int64, paramsNames!: Array<(String, String)>, timeout!: ?Duration, format!: ?String, counts!: Array<(String, String)>, loadall!: Bool, groupbyPropertys!: Array<String>, reduceCount!: Bool, reduceCountDistinct!: Bool, reduceCountDistinctish!: Bool, reduceSum!: Bool, reduceMin!: Bool, reduceMax!: Bool, reduceAvg!: Bool, reduceStddev!: Bool, reduceQuantile!: Bool, reduceTolist!: Bool, reduceFirstValue!: Bool, reduceRandomSample!: Bool, reduceNargs!: ?Int64, reduceArgs!: Array<String>, collectNargs!: ?Int64, fieldsFields!: Array<String>, collectFieldsall!: Bool, sortbyNargs!: ?Int64, sortbyField!: ?String, sortbyAsc!: Bool, sortbyDesc!: Bool, limitOffset2!: ?Int64, limitCount!: ?Int64, collectDistinct!: Bool, reduceAsCmdName!: ?String, asCmdName!: ?String, filter!: ?String): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftInfo(index: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func ftProfile(index: String, query: String, search!: Bool, aggregate!: Bool, hybrid!: Bool, limited!: Bool, queryword!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftSearch(index: String, query: String, nocontent!: Bool, verbatim!: Bool, nostopwords!: Bool, withscores!: Bool, withpayloads!: Bool, withsortkeys!: Bool, filters!: Array<(String, Float64, Float64)>, geofilterGeoField!: ?String, lon!: ?Float64, lat!: ?Float64, radius!: ?Float64, m!: Bool, km!: Bool, mi!: Bool, ft!: Bool, counts!: Array<(String, String)>, counts2!: Array<(String, String)>, returnCmdCount!: ?String, identifiers!: Array<(String, String)>, summarizeCounts!: Array<(String, String)>, summarizeFragsNum!: ?Int64, summarizeLenFragsize!: ?Int64, summarizeSeparator!: ?String, highlightCounts!: Array<(String, String)>, tagsOpen!: ?String, tagsClose!: ?String, slop!: ?Int64, timeout!: ?Duration, inorder!: Bool, language!: ?String, expander!: ?String, scorer!: ?String, explainscore!: Bool, payload!: ?String, sortby!: ?String, asc!: Bool, desc!: Bool, limitOffset!: ?Int64, limitNum!: ?Int64, paramsNargs!: ?Int64, paramsNames!: Array<(String, String)>, dialect!: ?Int64): SearchResult {
        throw UnavailableNodeException(peer)
    }
    public func ftSpellcheck(index: String, query: String, distance!: ?Int64, termsInclude!: Bool, termsExclude!: Bool, termsDictionary!: ?String, terms!: Array<String>, dialect!: ?Int64): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftSugadd(key: String, string: String, score: Float64, incr!: Bool, payload!: ?String): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftSugdel(key: String, string: String): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftSugget(key: String, prefix: String, fuzzy!: Bool, withscores!: Bool, withpayloads!: Bool, max!: ?Int64): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftSuglen(key: String): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftSyndump(index: String): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftTagvals(index: String, fieldName: String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func ftAliasaddifnx(alias: String, index: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftAliasdelifx(alias: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool, schema!: Bool, add!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftCreateifnx(index: String, fieldName: String, hash!: Bool, json!: Bool, enable!: Bool, disable!: Bool, prefixs!: Array<String>, filter!: ?String, languageDefaultLang!: ?String, languageFieldLangAttribute!: ?String, scoreDefaultScore!: ?Float64, scoreFieldScoreAttribute!: ?String, payloadFieldPayloadAttribute!: ?String, maxtextfields!: Bool, temporarySeconds!: ?Float64, nooffsets!: Bool, nohl!: Bool, nofields!: Bool, nofreqs!: Bool, stopwordsStopwords!: Array<String>, skipinitialscan!: Bool, schema!: Bool, asCmdAlias!: ?String, text!: Bool, tag!: Bool, numeric!: Bool, geo!: Bool, geoshape!: Bool, vector!: Bool, withsuffixtrie!: Bool, indexempty!: Bool, indexmissing!: Bool, sortableUNF!: Bool, noindex!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftDropindexifx(index: String, ddDeleteDocs!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func ftList(withclusterstate!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func ftConfigGetLegacy(option: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func ftConfigHelpLegacy(option: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func ftConfigSetLegacy(option: String, value: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64, encodingCOMPRESSED!: Bool, encodingUNCOMPRESSED!: Bool, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, onDuplicateBLOCK!: Bool, onDuplicateFIRST!: Bool, onDuplicateLAST!: Bool, onDuplicateMIN!: Bool, onDuplicateMAX!: Bool, onDuplicateSUM!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func tsAlter(key: String, retentionPeriod!: ?Int64, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func tsCreate(key: String, retentionPeriod!: ?Int64, encodingCOMPRESSED!: Bool, encodingUNCOMPRESSED!: Bool, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, ignoreMaxTimediff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func tsCreaterule(sourceKey: String, destKey: String, aggregationBucketDuration: Int64, aggregationAvg!: Bool, aggregationSum!: Bool, aggregationMin!: Bool, aggregationMax!: Bool, aggregationRange!: Bool, aggregationCount!: Bool, aggregationFirst!: Bool, aggregationLast!: Bool, aggregationStdP!: Bool, aggregationStdS!: Bool, aggregationVarP!: Bool, aggregationVarS!: Bool, aggregationTwa!: Bool, aggregationCountnan!: Bool, aggregationCountall!: Bool, alignTimestamp!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func tsDecrby(key: String, subtrahend: Float64, timestamp!: ?String, retentionPeriod!: ?Int64, encodingCompressed!: Bool, encodingUncompressed!: Bool, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, ignoreMaxTimeDiff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func tsDeleterule(sourceKey: String, destKey: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func tsGet(key: String, latest!: Bool): ?TsSample {
        throw UnavailableNodeException(peer)
    }
    public func tsIncrby(key: String, addend: Float64, timestamp!: ?String, retentionPeriod!: ?Int64, encodingCOMPRESSED!: Bool, encodingUNCOMPRESSED!: Bool, chunkSizeSize!: ?Int64, duplicatePolicyBLOCK!: Bool, duplicatePolicyFIRST!: Bool, duplicatePolicyLAST!: Bool, duplicatePolicyMIN!: Bool, duplicatePolicyMAX!: Bool, duplicatePolicySUM!: Bool, ignoreMaxTimeDiff!: ?Int64, ignoreMaxValDiff!: ?Float64, labelsLabels!: Array<(String, String)>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func tsInfo(key: String, debug!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func tsMadd(ktvs: Array<(String, String, Float64)>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func tsMget(filterExprs: Array<String>, latest!: Bool, withlabels!: Bool, selectedLabelsLabels!: Array<String>, filterToken!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool, filterByTsTimestamps!: Array<String>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, withlabels!: Bool, selectedLabelsLabels!: Array<String>, count!: ?Int64, alignment!: ?String, aggregationAggregators!: ?String, aggregationBucketDuration!: ?Int64, aggregationMid!: Bool, aggregationStart!: Bool, aggregationEnd!: Bool, aggregation!: Bool, aggregation2!: Bool, aggregation3!: Bool, aggregationEMPTY!: Bool, groupbyLabel!: ?String, groupbyREDUCE!: Bool, groupbyAvg!: Bool, groupbySum!: Bool, groupbyMin!: Bool, groupbyMax!: Bool, groupbyRange!: Bool, groupbyCount!: Bool, groupbyFirst!: Bool, groupbyLast!: Bool, groupbyStdP!: Bool, groupbyStdS!: Bool, groupbyVarP!: Bool, groupbyVarS!: Bool, groupbyTwa!: Bool, groupbyCountnan!: Bool, groupbyCountall!: Bool, excludeempty!: Bool): ArrayList<TsSample> {
        throw UnavailableNodeException(peer)
    }
    public func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool, filterByTsTimestamps!: Array<String>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, withlabels!: Bool, selectedLabelsLabels!: Array<String>, count!: ?Int64, alignment!: ?String, aggregationAggregators!: ?String, aggregationBucketDuration!: ?Int64, aggregationMid!: Bool, aggregationStart!: Bool, aggregationEnd!: Bool, aggregation!: Bool, aggregation2!: Bool, aggregation3!: Bool, aggregationEMPTY!: Bool, groupbyLabel!: ?String, groupbyREDUCE!: Bool, groupbyAvg!: Bool, groupbySum!: Bool, groupbyMin!: Bool, groupbyMax!: Bool, groupbyRange!: Bool, groupbyCount!: Bool, groupbyFirst!: Bool, groupbyLast!: Bool, groupbyStdP!: Bool, groupbyStdS!: Bool, groupbyVarP!: Bool, groupbyVarS!: Bool, groupbyTwa!: Bool, groupbyCountnan!: Bool, groupbyCountall!: Bool, excludeempty!: Bool): ArrayList<TsSample> {
        throw UnavailableNodeException(peer)
    }
    public func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsTs!: Array<Int64>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, count!: ?Int64, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampStart!: Bool, buckettimestampStart2!: Bool, buckettimestampEnd!: Bool, buckettimestampEnd2!: Bool, buckettimestampMid!: Bool, buckettimestampMid2!: Bool, emptyToken!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsTs!: Array<Int64>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, count!: ?Int64, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampStart!: Bool, buckettimestampStart2!: Bool, buckettimestampEnd!: Bool, buckettimestampEnd2!: Bool, buckettimestampMid!: Bool, buckettimestampMid2!: Bool, emptyToken!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func tsQueryindex(filterExprs: Array<String>): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func tsQuerylabels(labels!: Bool, valuesLabel!: ?String, filterExprs!: Array<String>): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsTs!: Array<Int64>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, count!: ?Int64, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampStart!: Bool, buckettimestampStart2!: Bool, buckettimestampEnd!: Bool, buckettimestampEnd2!: Bool, buckettimestampMid!: Bool, buckettimestampMid2!: Bool, emptyToken!: Bool): ArrayList<TsSample> {
        throw UnavailableNodeException(peer)
    }
    public func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64, minCount!: ?Int64, maxCount!: ?Int64): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool, filterByTsTs!: Array<Int64>, filterByValueMin!: ?Float64, filterByValueMax!: ?Float64, count!: ?Int64, align!: ?String, aggregation!: Bool, aggregators!: ?String, bucketDuration!: ?Int64, buckettimestampStart!: Bool, buckettimestampStart2!: Bool, buckettimestampEnd!: Bool, buckettimestampEnd2!: Bool, buckettimestampMid!: Bool, buckettimestampMid2!: Bool, emptyToken!: Bool): ArrayList<TsSample> {
        throw UnavailableNodeException(peer)
    }
    public func vadd(key: String, vector: String, element: String, reduceDim!: ?Int64, fp32!: Bool, values!: Bool, cas!: Bool, noquant!: Bool, bin!: Bool, q8!: Bool, efBuildExplorationFactor!: ?Int64, setattrAttributes!: ?String, numlinks!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func vcard(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func vdim(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func vemb(key: String, element: String): ArrayList<Float64> {
        throw UnavailableNodeException(peer)
    }
    public func vgetattr(key: String, element: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func vinfo(key: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func vismember(key: String, element: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func vlinks(key: String, element: String): ArrayList<ArrayList<String>> {
        throw UnavailableNodeException(peer)
    }
    public func vrandmember(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func vrange(key: String, start: String, end: String, count!: ?Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func vrem(key: String, element: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func vsetattr(key: String, element: String, json: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func vsim(key: String, vectorOrElement: String, ele!: Bool, fp32!: Bool, values!: Bool, count!: ?Int64, epsilonMaxDistance!: ?Float64, efSearchExplorationFactor!: ?Int64, filterExpression!: ?String, maxFilteringEffort!: ?Int64, truth!: Bool, nothread!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func publish(channel: String, message: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func pubsub(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func pubsubChannels(pattern!: ?String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func pubsubHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func pubsubNumpat(): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func pubsubNumsub(channels!: Array<String>): HashMap<String, Int64> {
        throw UnavailableNodeException(peer)
    }
    public func pubsubShardchannels(pattern!: ?String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func pubsubShardnumsub(shardchannels!: Array<String>): HashMap<String, Int64> {
        throw UnavailableNodeException(peer)
    }
    public func spublish(shardchannel: String, message: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func discard(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func exec(): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func multi(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func unwatch(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func watch(keys: Array<String>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func eval(script: String, keys!: Array<String>, args!: Array<String>): LuaValue {
        throw UnavailableNodeException(peer)
    }
    public func evalsha(sha1: String, keys!: Array<String>, args!: Array<String>): LuaValue {
        throw UnavailableNodeException(peer)
    }
    public func evalshaRo(sha1: String, keys!: Array<String>, args!: Array<String>): LuaValue {
        throw UnavailableNodeException(peer)
    }
    public func evalRo(script: String, keys!: Array<String>, args!: Array<String>): LuaValue {
        throw UnavailableNodeException(peer)
    }
    public func fcall(function: String, keys!: Array<String>, args!: Array<String>): LuaValue {
        throw UnavailableNodeException(peer)
    }
    public func fcallRo(function: String, keys!: Array<String>, args!: Array<String>): LuaValue {
        throw UnavailableNodeException(peer)
    }
    public func function(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func functionDelete(libraryName: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func functionDump(): Array<Byte> {
        throw UnavailableNodeException(peer)
    }
    public func functionFlush(async!: Bool, sync!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func functionHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func functionKill(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func functionList(libraryNamePattern!: ?String, withcode!: Bool): ArrayList<HashMap<String, String>> {
        throw UnavailableNodeException(peer)
    }
    public func functionLoad(functionCode: String, replace!: Bool): String {
        throw UnavailableNodeException(peer)
    }
    public func functionRestore(serializedValue: String, flush!: Bool, append!: Bool, replace!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func functionStats(): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func script(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func scriptDebug(yes!: Bool, sync!: Bool, no!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func scriptExists(sha1s: Array<String>): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func scriptFlush(async!: Bool, sync!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func scriptHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func scriptKill(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func scriptLoad(script: String): String {
        throw UnavailableNodeException(peer)
    }
    public func auth(password: String, username!: ?String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func client(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func clientCaching(yes!: Bool, no!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clientGetname(): ?String {
        throw UnavailableNodeException(peer)
    }
    public func clientGetredir(): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func clientHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func clientId(): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func clientInfo(): String {
        throw UnavailableNodeException(peer)
    }
    public func clientKill(oldFormat!: ?String, idClientId!: ?Int64, normal!: Bool, master!: Bool, slave!: Bool, replica!: Bool, pubsub!: Bool, username!: ?String, addr!: ?String, laddr!: ?String, yes!: Bool, no!: Bool, maxage!: ?Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func clientList(normal!: Bool, master!: Bool, replica!: Bool, pubsub!: Bool, idClientIds!: Array<Int64>): String {
        throw UnavailableNodeException(peer)
    }
    public func clientNoEvict(on!: Bool, off!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clientNoTouch(on!: Bool, off!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clientPause(timeout: Duration, write!: Bool, all!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clientReply(on!: Bool, off!: Bool, skip!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clientSetinfo(libname!: ?String, libver!: ?String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clientSetname(connectionName: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clientTracking(on!: Bool, off!: Bool, redirectClientId!: ?Int64, prefixs!: Array<String>, bcast!: Bool, optin!: Bool, optout!: Bool, noloop!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clientTrackinginfo(): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func clientUnblock(clientId: Int64, timeout!: Bool, error!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func clientUnpause(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func echo(message: String): String {
        throw UnavailableNodeException(peer)
    }
    public func hello(protover!: ?Int64, authUsername!: ?String, authPassword!: ?String, setnameClientname!: ?String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func ping(message!: ?String): String {
        throw UnavailableNodeException(peer)
    }
    public func quit(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func reset(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func select(index: Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func acl(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func aclCat(category!: ?String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func aclDeluser(usernames: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func aclDryrun(username: String, command: String, args!: Array<String>): String {
        throw UnavailableNodeException(peer)
    }
    public func aclGenpass(bits!: ?Int64): String {
        throw UnavailableNodeException(peer)
    }
    public func aclGetuser(username: String): ?AclUser {
        throw UnavailableNodeException(peer)
    }
    public func aclHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func aclList(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func aclLoad(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func aclLog(count!: ?Int64, reset!: Bool): ArrayList<HashMap<String, String>> {
        throw UnavailableNodeException(peer)
    }
    public func aclSave(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func aclSetuser(username: String, rules!: Array<String>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func aclUsers(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func aclWhoami(): String {
        throw UnavailableNodeException(peer)
    }
    public func backup(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func backupAbort(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func backupCleanup(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func backupHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func backupList(): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func backupSeal(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func backupStart(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func backupStatus(): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func bgrewriteaof(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func bgsave(schedule!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func command(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func commandCount(): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func commandDocs(commandNames!: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func commandGetkeys(command: String, args!: Array<String>): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func commandGetkeysandflags(command: String, args!: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func commandHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func commandInfo(commandNames!: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func commandList(moduleName!: ?String, aclcatCategory!: ?String, pattern!: ?String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func config(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func configGet(parameters: Array<String>): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func configHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func configResetstat(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func configRewrite(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func configSet(parameters: Array<(String, String)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func debug(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func failover(toHost!: ?String, toPort!: ?Int64, toForce!: Bool, abort!: Bool, timeoutMilliseconds!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func flushdb(async!: Bool, sync!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func hotkeys(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func hotkeysGet(): ArrayList<(String, Int64)> {
        throw UnavailableNodeException(peer)
    }
    public func hotkeysHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func hotkeysReset(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func hotkeysStart(metricsCount: Int64, metricsCpu!: Bool, metricsNet!: Bool, countK!: ?Int64, durationSeconds!: ?Int64, sampleRatio!: ?Int64, slotsSlots!: Array<Int64>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func hotkeysStop(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func info(sections!: Array<String>): String {
        throw UnavailableNodeException(peer)
    }
    public func lastsave(): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func latency(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func latencyDoctor(): String {
        throw UnavailableNodeException(peer)
    }
    public func latencyGraph(event: String): String {
        throw UnavailableNodeException(peer)
    }
    public func latencyHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func latencyHistogram(commands!: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func latencyHistory(event: String): ArrayList<(Int64, Int64)> {
        throw UnavailableNodeException(peer)
    }
    public func latencyLatest(): ArrayList<LatencyEvent> {
        throw UnavailableNodeException(peer)
    }
    public func latencyReset(events!: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func lolwut(version!: ?Int64): String {
        throw UnavailableNodeException(peer)
    }
    public func memory(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func memoryDoctor(): String {
        throw UnavailableNodeException(peer)
    }
    public func memoryHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func memoryMallocStats(): String {
        throw UnavailableNodeException(peer)
    }
    public func memoryPurge(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func memoryStats(): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func memoryUsage(key: String, samplesCount!: ?Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func module(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func moduleHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func moduleList(): ArrayList<HashMap<String, String>> {
        throw UnavailableNodeException(peer)
    }
    public func moduleLoad(path: String, args!: Array<String>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func moduleLoadex(path: String, names!: Array<(String, String)>, args!: Array<String>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func moduleUnload(name: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func monitor(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func psync(replicationid: String, offset: Int64): String {
        throw UnavailableNodeException(peer)
    }
    public func replconf(): String {
        throw UnavailableNodeException(peer)
    }
    public func replicaof(host!: ?String, port!: ?Int64, noOne!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func restoreAsking(key: String, ttl: Int64, serializedValue: String, replace!: Bool, absttl!: Bool, idletimeSeconds!: ?Int64, frequency!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func role(): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func save(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func shutdown(nosave!: Bool, save!: Bool, now!: Bool, force!: Bool, abort!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func slaveof(host!: ?String, port!: ?Int64, noOne!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func slowlog(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func slowlogGet(count!: ?Int64): ArrayList<SlowlogEntry> {
        throw UnavailableNodeException(peer)
    }
    public func slowlogHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func slowlogLen(): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func slowlogReset(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func swapdb(index1: Int64, index2: Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func sync(): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func time(): (Int64, Int64) {
        throw UnavailableNodeException(peer)
    }
    public func trimslots(ranges: Array<(Int64, Int64)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func asking(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cluster(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func clusterAddslots(slots: Array<Int64>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterBumpepoch(): String {
        throw UnavailableNodeException(peer)
    }
    public func clusterCountFailureReports(nodeId: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func clusterCountkeysinslot(slot: Int64): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func clusterDelslots(slots: Array<Int64>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterFailover(force!: Bool, takeover!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterFlushslots(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterForget(nodeId: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterGetkeysinslot(slot: Int64, count: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func clusterHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func clusterInfo(): String {
        throw UnavailableNodeException(peer)
    }
    public func clusterKeyslot(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func clusterLinks(): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterMigration(startSlots!: Array<(Int64, Int64)>, idTaskId!: ?String, all!: Bool, idTaskId2!: ?String, all2!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func clusterMyid(): String {
        throw UnavailableNodeException(peer)
    }
    public func clusterMyshardid(): String {
        throw UnavailableNodeException(peer)
    }
    public func clusterNodes(): String {
        throw UnavailableNodeException(peer)
    }
    public func clusterReplicas(nodeId: String): ArrayList<ClusterNode> {
        throw UnavailableNodeException(peer)
    }
    public func clusterReplicate(nodeId: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterReset(hard!: Bool, soft!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterSaveconfig(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterSetConfigEpoch(configEpoch: Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterSetslot(slot: Int64, importing!: ?String, migrating!: ?String, node!: ?String, stable!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func clusterShards(): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func clusterSlaves(nodeId: String): ArrayList<ClusterNode> {
        throw UnavailableNodeException(peer)
    }
    public func clusterSlotStats(slotsrangeStartSlot!: ?Int64, slotsrangeEndSlot!: ?Int64, orderbyMetric!: ?String, orderbyLimit!: ?Int64, orderbyAsc!: Bool, orderbyDesc!: Bool): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func clusterSlots(): ArrayList<ClusterSlot> {
        throw UnavailableNodeException(peer)
    }
    public func clusterSyncslots(syncTaskId!: ?String, syncStartSlots!: Array<(Int64, Int64)>, rdbchannelTaskId!: ?String, snapshotEof!: Bool, streamEof!: Bool, ackState!: ?String, ackOffset!: ?Int64, failError!: ?String, confOptions!: Array<String>, confValues!: Array<String>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func readonly(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func readwrite(): Bool {
        throw UnavailableNodeException(peer)
    }
    public func bless(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func blessClear(key: String, noEvict!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func blessGet(key: String): String {
        throw UnavailableNodeException(peer)
    }
    public func blessScan(cursor: Int64, noEvict!: Bool, count!: ?Int64): (Int64, ArrayList<String>) {
        throw UnavailableNodeException(peer)
    }
    public func blessSet(key: String, noEvict!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func copy(source: String, destination: String, dbDestinationDb!: ?Int64, replace!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func del(keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func dump(key: String): String {
        throw UnavailableNodeException(peer)
    }
    public func exists(keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func expire(key: String, seconds: Int64, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func expireat(key: String, unixTimeSeconds: Int64, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func expiretime(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func keys(pattern: String): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func migrate(host: String, port: Int64, destinationDb: Int64, timeout: Duration, key!: ?String, emptyString!: Bool, copy!: Bool, replace!: Bool, auth!: ?String, auth2Username!: ?String, auth2Password!: ?String, keys!: Array<String>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func move(key: String, db: Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func object(args: Array<String>): PendingReply {
        throw UnavailableNodeException(peer)
    }
    public func objectEncoding(key: String): ?String {
        throw UnavailableNodeException(peer)
    }
    public func objectFreq(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func objectHelp(): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func objectIdletime(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func objectRefcount(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func persist(key: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func pexpire(key: String, milliseconds: Int64, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func pexpireat(key: String, unixTimeMilliseconds: Int64, nx!: Bool, xx!: Bool, gt!: Bool, lt!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func pexpiretime(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func pttl(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func randomkey(): ?String {
        throw UnavailableNodeException(peer)
    }
    public func rename(key: String, newkey: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func renamenx(key: String, newkey: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func restore(key: String, ttl: Int64, serializedValue: String, replace!: Bool, absttl!: Bool, idletimeSeconds!: ?Int64, frequency!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func scan(cursor: Int64, matchCmdPattern!: ?String, count!: ?Int64, typeCmd!: ?String): (Int64, ArrayList<String>) {
        throw UnavailableNodeException(peer)
    }
    public func sort(key: String, byPattern!: ?String, limitOffset!: ?Int64, limitCount!: ?Int64, getPatterns!: Array<String>, asc!: Bool, desc!: Bool, alphaSorting!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func sortRo(key: String, byPattern!: ?String, limitOffset!: ?Int64, limitCount!: ?Int64, getPatterns!: Array<String>, asc!: Bool, desc!: Bool, alphaSorting!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func touch(keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func ttl(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func typeCmd(key: String): String {
        throw UnavailableNodeException(peer)
    }
    public func unlink(keys: Array<String>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func wait(numreplicas: Int64, timeout: Duration): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func bfAdd(key: String, item: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func bfCard(key: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func bfDebug(key: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func bfExists(key: String, item: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func bfInfo(key: String, capacityCapcaity!: Bool, size!: Bool, filters!: Bool, items!: Bool, expansion!: Bool): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func bfInsert(key: String, items2: Array<String>, capacity!: ?Int64, error!: ?Float64, expansion!: ?Int64, nocreate!: Bool, nonscaling!: Bool, items!: Bool): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func bfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func bfMadd(key: String, items: Array<String>): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func bfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func bfReserve(key: String, errorRate: Float64, capacity: Int64, expansion!: ?Int64, nonscaling!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        throw UnavailableNodeException(peer)
    }
    public func cfAdd(key: String, item: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cfAddnx(key: String, item: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cfCompact(key: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cfCount(key: String, item: String): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func cfDebug(key: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func cfDel(key: String, item: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cfExists(key: String, item: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cfInfo(key: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func cfInsert(key: String, items2: Array<String>, capacity!: ?Int64, nocreate!: Bool, items!: Bool): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func cfInsertnx(key: String, items2: Array<String>, capacity!: ?Int64, nocreate!: Bool, items!: Bool): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func cfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func cfReserve(key: String, capacity: Int64, bucketsize!: ?Int64, maxiterations!: ?Int64, expansion!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        throw UnavailableNodeException(peer)
    }
    public func cmsIncrby(key: String, items: Array<(String, Int64)>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func cmsInfo(key: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func cmsInitbydim(key: String, width: Int64, depth: Int64, cellSizeSize!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cmsInitbyprob(key: String, error: Float64, probability: Float64, cellSizeSize!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cmsMerge(key: String, sources: Array<String>, weightsWeights!: Array<Float64>): Bool {
        throw UnavailableNodeException(peer)
    }
    public func cmsQuery(key: String, items: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func tdigestAdd(key: String, values: Array<Float64>): Int64 {
        throw UnavailableNodeException(peer)
    }
    public func tdigestByrank(key: String, ranks: Array<Float64>): ArrayList<Float64> {
        throw UnavailableNodeException(peer)
    }
    public func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): ArrayList<Float64> {
        throw UnavailableNodeException(peer)
    }
    public func tdigestCdf(key: String, values: Array<Float64>): ArrayList<Float64> {
        throw UnavailableNodeException(peer)
    }
    public func tdigestCreate(key: String, compression!: ?Int64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func tdigestInfo(key: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func tdigestMax(key: String): Float64 {
        throw UnavailableNodeException(peer)
    }
    public func tdigestMerge(destinationKey: String, sourceKeys: Array<String>, compression!: ?Int64, overrideCmd!: Bool): Bool {
        throw UnavailableNodeException(peer)
    }
    public func tdigestMin(key: String): Float64 {
        throw UnavailableNodeException(peer)
    }
    public func tdigestQuantile(key: String, quantiles: Array<Float64>): ArrayList<Float64> {
        throw UnavailableNodeException(peer)
    }
    public func tdigestRank(key: String, values: Array<Float64>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func tdigestReset(key: String): Bool {
        throw UnavailableNodeException(peer)
    }
    public func tdigestRevrank(key: String, values: Array<Float64>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func tdigestTrimmedMean(key: String, lowCutQuantile: Float64, highCutQuantile: Float64): Float64 {
        throw UnavailableNodeException(peer)
    }
    public func topkAdd(key: String, items: Array<String>): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func topkCount(key: String, items: Array<String>): ArrayList<Int64> {
        throw UnavailableNodeException(peer)
    }
    public func topkIncrby(key: String, items: Array<(String, Int64)>): ArrayList<?String> {
        throw UnavailableNodeException(peer)
    }
    public func topkInfo(key: String): HashMap<String, String> {
        throw UnavailableNodeException(peer)
    }
    public func topkList(key: String, withcount!: Bool): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }
    public func topkQuery(key: String, items: Array<String>): ArrayList<Bool> {
        throw UnavailableNodeException(peer)
    }
    public func topkReserve(key: String, topk: Int64, width!: ?Int64, depth!: ?Int64, decay!: ?Float64): Bool {
        throw UnavailableNodeException(peer)
    }
    public func sortStore(key: String, destination: String, byPattern!: ?String, limitOffset!: ?Int64, limitCount!: ?Int64, getPatterns!: Array<String>, asc!: Bool, desc!: Bool, alphaSorting!: Bool): Int64 {
        throw UnavailableNodeException(peer)
    }

    public func georadiusWithDetail(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, count!: ?Int64, any!: Bool, asc!: Bool, desc!: Bool): ArrayList<GeoResult> {
        throw UnavailableNodeException(peer)
    }

    public func geosearchWithDetail(key: String, frommemberMember!: ?String, fromlonlatLongitude!: ?Float64, fromlonlatLatitude!: ?Float64, byradiusRadius!: ?Float64, m!: Bool, km!: Bool, ft!: Bool, mi!: Bool, byboxWidth!: ?Float64, height!: ?Float64, m2!: Bool, km2!: Bool, ft2!: Bool, mi2!: Bool, asc!: Bool, desc!: Bool, count!: ?Int64, any!: Bool): ArrayList<GeoResult> {
        throw UnavailableNodeException(peer)
    }

    public func hrandfieldOne(key: String): ?String {
        throw UnavailableNodeException(peer)
    }

    public func srandmemberOne(key: String): ?String {
        throw UnavailableNodeException(peer)
    }

    public func zrandmemberOne(key: String): ?String {
        throw UnavailableNodeException(peer)
    }

    public func lpopCount(key: String, count: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }

    public func rpopCount(key: String, count: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }

    public func spopCount(key: String, count: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }

    public func srandmemberCount(key: String, count: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }

    public func hrandfieldCount(key: String, count: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }

    public func zrandmemberCount(key: String, count: Int64): ArrayList<String> {
        throw UnavailableNodeException(peer)
    }

    public func zrankWithScore(key: String, member: String): ?(Int64, Float64) {
        throw UnavailableNodeException(peer)
    }

    public func zrevrankWithScore(key: String, member: String): ?(Int64, Float64) {
        throw UnavailableNodeException(peer)
    }

    public func bitfieldOps(key: String, ops: Array<BitfieldOp>): ArrayList<?Int64> {
        throw UnavailableNodeException(peer)
    }

}
