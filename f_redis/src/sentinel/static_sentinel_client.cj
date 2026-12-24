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
package fountain::f_redis.sentinel

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*


import fountain::f_redis.command.*
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.pool.UnavailableSwitch

/**
 * 静态拓扑哨兵客户端：不建立 Sentinel 控制连接，仅按调用方给定拓扑持有数据池
 * （ClientPool / MasterSlavePool / MultiPool / MultiMasterSlavePool 之一）。
 *
 * 全部命令委派给内部池；同时对外暴露手动可用性开关（markUnavailable/isUnavailable），
 * 单主、主从、多主与多主多从四种静态拓扑均有意义。
 */
public class StaticSentinelClient <: Command & UnavailableSwitch {
    private let inner: Command

    public init(inner: Command) {
        this.inner = inner
    }

    /** 内部数据池（供广播等组合入口解包）。 */
    public func innerCommand(): Command {
        return inner
    }

    /** 全部命令委派给内部数据池。 */
    private func doExecute<T>(body: (Command) -> T): T {
        return body(inner)
    }

    public func markUnavailable(peer: String, unavailable!: Bool = true): Unit {
        if (let sw: UnavailableSwitch <- inner) {
            sw.markUnavailable(peer, unavailable: unavailable)
            return
        }
        throw RedisErrorException("static sentinel topology does not support markUnavailable")
    }

    public func isUnavailable(peer: String): Bool {
        if (let sw: UnavailableSwitch <- inner) {
            return sw.isUnavailable(peer)
        }
        throw RedisErrorException("static sentinel topology does not support isUnavailable")
    }

    public func isClosed(): Bool {
        if (let r: Resource <- inner) {
            return r.isClosed()
        }
        return false
    }

    public func close(): Unit {
        if (let r: Resource <- inner) {
            r.close()
        }
    }

    /** 按 pattern 批量删除：委派给内部拓扑池（单节点扫描循环或逐主汇总）。 */
    public func delKeys(scanSize: Int64, pattern: String): Int64 {
        return doExecute({ shard: Command => shard.delKeys(scanSize, pattern) })
    }

    public func acl(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.acl(args) })
    }

    public func aclCat(category!: ?String = None): ArrayList<String> {
        return doExecute({ shard: Command => shard.aclCat(category: category) })
    }

    public func aclDeluser(usernames: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.aclDeluser(usernames) })
    }

    public func aclDryrun(username: String, command: String, args!: Array<String> = []): String {
        return doExecute({ shard: Command => shard.aclDryrun(username, command, args: args) })
    }

    public func aclGenpass(bits!: ?Int64 = None): String {
        return doExecute({ shard: Command => shard.aclGenpass(bits: bits) })
    }

    public func aclGetuser(username: String): ?AclUser {
        return doExecute({ shard: Command => shard.aclGetuser(username) })
    }

    public func aclHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.aclHelp() })
    }

    public func aclList(): ArrayList<String> {
        return doExecute({ shard: Command => shard.aclList() })
    }

    public func aclLoad(): Bool {
        return doExecute({ shard: Command => shard.aclLoad() })
    }

    public func aclLog(count!: ?Int64 = None, reset!: Bool = false): ArrayList<HashMap<String, String>> {
        return doExecute({ shard: Command => shard.aclLog(count: count, reset: reset) })
    }

    public func aclSave(): Bool {
        return doExecute({ shard: Command => shard.aclSave() })
    }

    public func aclSetuser(username: String, rules!: Array<String> = []): Bool {
        return doExecute({ shard: Command => shard.aclSetuser(username, rules: rules) })
    }

    public func aclUsers(): ArrayList<String> {
        return doExecute({ shard: Command => shard.aclUsers() })
    }

    public func aclWhoami(): String {
        return doExecute({ shard: Command => shard.aclWhoami() })
    }

    public func append(key: String, value: String): Int64 {
        return doExecute({ shard: Command => shard.append(key, value) })
    }

    public func arcount(key: String): Int64 {
        return doExecute({ shard: Command => shard.arcount(key) })
    }

    public func ardel(key: String, indexs: Array<Int64>): Int64 {
        return doExecute({ shard: Command => shard.ardel(key, indexs) })
    }

    public func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64 {
        return doExecute({ shard: Command => shard.ardelrange(key, starts) })
    }

    public func arget(key: String, index: Int64): ?String {
        return doExecute({ shard: Command => shard.arget(key, index) })
    }

    public func argetrange(key: String, start: Int64, end: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.argetrange(key, start, end) })
    }

    public func argrep(key: String, start: String, end: String, exactString!: ?String = None, matchCmdString!: ?String = None, globPattern!: ?String = None, rePattern!: ?String = None, and!: Bool = false, or!: Bool = false, limit!: ?Int64 = None, withvalues!: Bool = false, nocase!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.argrep(key, start, end, exactString: exactString, matchCmdString: matchCmdString, globPattern: globPattern, rePattern: rePattern, and: and, or: or, limit: limit, withvalues: withvalues, nocase: nocase) })
    }

    public func arinfo(key: String, full!: Bool = false): HashMap<String, String> {
        return doExecute({ shard: Command => shard.arinfo(key, full: full) })
    }

    public func arinsert(key: String, values: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.arinsert(key, values) })
    }

    public func arlastitems(key: String, count: Int64, rev!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.arlastitems(key, count, rev: rev) })
    }

    public func arlen(key: String): Int64 {
        return doExecute({ shard: Command => shard.arlen(key) })
    }

    public func armget(key: String, indexs: Array<Int64>): ArrayList<?String> {
        return doExecute({ shard: Command => shard.armget(key, indexs) })
    }

    public func armset(key: String, indexs: Array<(Int64, String)>): Int64 {
        return doExecute({ shard: Command => shard.armset(key, indexs) })
    }

    public func arnext(key: String): Int64 {
        return doExecute({ shard: Command => shard.arnext(key) })
    }

    public func arop(key: String, start: Int64, end: Int64, sum!: Bool = false, min!: Bool = false, max!: Bool = false, and!: Bool = false, or!: Bool = false, xor!: Bool = false, matchCmdValue!: ?String = None, used!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.arop(key, start, end, sum: sum, min: min, max: max, and: and, or: or, xor: xor, matchCmdValue: matchCmdValue, used: used) })
    }

    public func arring(key: String, size: Int64, values: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.arring(key, size, values) })
    }

    public func arscan(key: String, start: Int64, end: Int64, limit!: ?Int64 = None): (Int64, ArrayList<String>) {
        return doExecute({ shard: Command => shard.arscan(key, start, end, limit: limit) })
    }

    public func arseek(key: String, index: Int64): Int64 {
        return doExecute({ shard: Command => shard.arseek(key, index) })
    }

    public func arset(key: String, index: Int64, values: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.arset(key, index, values) })
    }

    public func asking(): Bool {
        return doExecute({ shard: Command => shard.asking() })
    }

    public func auth(password: String, username!: ?String = None): Bool {
        return doExecute({ shard: Command => shard.auth(password, username: username) })
    }

    public func backup(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.backup(args) })
    }

    public func backupAbort(): Bool {
        return doExecute({ shard: Command => shard.backupAbort() })
    }

    public func backupCleanup(): Bool {
        return doExecute({ shard: Command => shard.backupCleanup() })
    }

    public func backupHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.backupHelp() })
    }

    public func backupList(): PendingReply {
        return doExecute({ shard: Command => shard.backupList() })
    }

    public func backupSeal(): Bool {
        return doExecute({ shard: Command => shard.backupSeal() })
    }

    public func backupStart(): Bool {
        return doExecute({ shard: Command => shard.backupStart() })
    }

    public func backupStatus(): PendingReply {
        return doExecute({ shard: Command => shard.backupStatus() })
    }

    public func bfAdd(key: String, item: String): Bool {
        return doExecute({ shard: Command => shard.bfAdd(key, item) })
    }

    public func bfCard(key: String): Int64 {
        return doExecute({ shard: Command => shard.bfCard(key) })
    }

    public func bfDebug(key: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.bfDebug(key) })
    }

    public func bfExists(key: String, item: String): Bool {
        return doExecute({ shard: Command => shard.bfExists(key, item) })
    }

    public func bfInfo(key: String, capacityCapcaity!: Bool = false, size!: Bool = false, filters!: Bool = false, items!: Bool = false, expansion!: Bool = false): HashMap<String, String> {
        return doExecute({ shard: Command => shard.bfInfo(key, capacityCapcaity: capacityCapcaity, size: size, filters: filters, items: items, expansion: expansion) })
    }

    public func bfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, error!: ?Float64 = None, expansion!: ?Int64 = None, nocreate!: Bool = false, nonscaling!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.bfInsert(key, items2, capacity: capacity, error: error, expansion: expansion, nocreate: nocreate, nonscaling: nonscaling, items: items) })
    }

    public func bfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        return doExecute({ shard: Command => shard.bfLoadchunk(key, iterator, data) })
    }

    public func bfMadd(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.bfMadd(key, items) })
    }

    public func bfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.bfMexists(key, items) })
    }

    public func bfReserve(key: String, errorRate: Float64, capacity: Int64, expansion!: ?Int64 = None, nonscaling!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.bfReserve(key, errorRate, capacity, expansion: expansion, nonscaling: nonscaling) })
    }

    public func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        return doExecute({ shard: Command => shard.bfScandump(key, iterator) })
    }

    public func bgrewriteaof(): Bool {
        return doExecute({ shard: Command => shard.bgrewriteaof() })
    }

    public func bgsave(schedule!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.bgsave(schedule: schedule) })
    }

    public func bitconvert(key: String): PendingReply {
        return doExecute({ shard: Command => shard.bitconvert(key) })
    }

    public func bitcount(key: String, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.bitcount(key, start: start, end: end, byte: byte, bit: bit) })
    }

    public func bitfield(key: String, getEncoding!: ?String = None, getOffset!: ?Int64 = None, wrap!: Bool = false, sat!: Bool = false, fail!: Bool = false, setEncoding!: ?String = None, setOffset!: ?Int64 = None, setValue!: ?Int64 = None, incrbyEncoding!: ?String = None, incrbyOffset!: ?Int64 = None, incrbyIncrement!: ?Int64 = None): ArrayList<?Int64> {
        return doExecute({ shard: Command => shard.bitfield(key, getEncoding: getEncoding, getOffset: getOffset, wrap: wrap, sat: sat, fail: fail, setEncoding: setEncoding, setOffset: setOffset, setValue: setValue, incrbyEncoding: incrbyEncoding, incrbyOffset: incrbyOffset, incrbyIncrement: incrbyIncrement) })
    }

    public func bitfieldRo(key: String, encodings!: Array<(String, Int64)> = []): ArrayList<?Int64> {
        return doExecute({ shard: Command => shard.bitfieldRo(key, encodings: encodings) })
    }

    public func bitop(destkey: String, keys: Array<String>, and!: Bool = false, or!: Bool = false, xor!: Bool = false, not!: Bool = false, diff!: Bool = false, diff1!: Bool = false, andor!: Bool = false, one!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.bitop(destkey, keys, and: and, or: or, xor: xor, not: not, diff: diff, diff1: diff1, andor: andor, one: one) })
    }

    public func bitpos(key: String, bit: Int64, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit2!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.bitpos(key, bit, start: start, end: end, byte: byte, bit2: bit2) })
    }

    public func bitrangeintarray(key: String, start: Int64, end: Int64, byte!: Bool = false, bit!: Bool = false, limitCount!: ?Int64 = None, zeros!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.bitrangeintarray(key, start, end, byte: byte, bit: bit, limitCount: limitCount, zeros: zeros) })
    }

    public func bitroarop(op: String, destkey: String, keys: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.bitroarop(op, destkey, keys) })
    }

    public func bless(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.bless(args) })
    }

    public func blessClear(key: String, noEvict!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.blessClear(key, noEvict: noEvict) })
    }

    public func blessGet(key: String): String {
        return doExecute({ shard: Command => shard.blessGet(key) })
    }

    public func blessScan(cursor: Int64, noEvict!: Bool = false, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        return doExecute({ shard: Command => shard.blessScan(cursor, noEvict: noEvict, count: count) })
    }

    public func blessSet(key: String, noEvict!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.blessSet(key, noEvict: noEvict) })
    }

    public func blmove(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        return doExecute({ shard: Command => shard.blmove(source, destination, timeout, left: left, right: right, left2: left2, right2: right2) })
    }

    public func blmovem(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        return doExecute({ shard: Command => shard.blmovem(source, destination, timeout, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk) })
    }

    public func blmpop(timeout: Duration, keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        return doExecute({ shard: Command => shard.blmpop(timeout, keys, left: left, right: right, count: count) })
    }

    public func blpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        return doExecute({ shard: Command => shard.blpop(keys, timeout) })
    }

    public func brpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        return doExecute({ shard: Command => shard.brpop(keys, timeout) })
    }

    public func brpoplpush(source: String, destination: String, timeout: Duration): ?String {
        return doExecute({ shard: Command => shard.brpoplpush(source, destination, timeout) })
    }

    public func bzmove(source: String, destination: String, timeout: Duration, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?String {
        return doExecute({ shard: Command => shard.bzmove(source, destination, timeout, min: min, max: max, count: count) })
    }

    public func bzmpop(timeout: Duration, keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        return doExecute({ shard: Command => shard.bzmpop(timeout, keys, min: min, max: max, count: count) })
    }

    public func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        return doExecute({ shard: Command => shard.bzpopmax(keys, timeout) })
    }

    public func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        return doExecute({ shard: Command => shard.bzpopmin(keys, timeout) })
    }

    public func cfAdd(key: String, item: String): Bool {
        return doExecute({ shard: Command => shard.cfAdd(key, item) })
    }

    public func cfAddnx(key: String, item: String): Bool {
        return doExecute({ shard: Command => shard.cfAddnx(key, item) })
    }

    public func cfCompact(key: String): Bool {
        return doExecute({ shard: Command => shard.cfCompact(key) })
    }

    public func cfCount(key: String, item: String): Int64 {
        return doExecute({ shard: Command => shard.cfCount(key, item) })
    }

    public func cfDebug(key: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.cfDebug(key) })
    }

    public func cfDel(key: String, item: String): Bool {
        return doExecute({ shard: Command => shard.cfDel(key, item) })
    }

    public func cfExists(key: String, item: String): Bool {
        return doExecute({ shard: Command => shard.cfExists(key, item) })
    }

    public func cfInfo(key: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.cfInfo(key) })
    }

    public func cfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.cfInsert(key, items2, capacity: capacity, nocreate: nocreate, items: items) })
    }

    public func cfInsertnx(key: String, items2: Array<String>, capacity!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.cfInsertnx(key, items2, capacity: capacity, nocreate: nocreate, items: items) })
    }

    public func cfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        return doExecute({ shard: Command => shard.cfLoadchunk(key, iterator, data) })
    }

    public func cfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.cfMexists(key, items) })
    }

    public func cfReserve(key: String, capacity: Int64, bucketsize!: ?Int64 = None, maxiterations!: ?Int64 = None, expansion!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.cfReserve(key, capacity, bucketsize: bucketsize, maxiterations: maxiterations, expansion: expansion) })
    }

    public func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        return doExecute({ shard: Command => shard.cfScandump(key, iterator) })
    }

    public func client(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.client(args) })
    }

    public func clientCaching(yes!: Bool = false, no!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clientCaching(yes: yes, no: no) })
    }

    public func clientGetname(): ?String {
        return doExecute({ shard: Command => shard.clientGetname() })
    }

    public func clientGetredir(): Int64 {
        return doExecute({ shard: Command => shard.clientGetredir() })
    }

    public func clientHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.clientHelp() })
    }

    public func clientId(): Int64 {
        return doExecute({ shard: Command => shard.clientId() })
    }

    public func clientInfo(): String {
        return doExecute({ shard: Command => shard.clientInfo() })
    }

    public func clientKill(oldFormat!: ?String = None, idClientId!: ?Int64 = None, normal!: Bool = false, master!: Bool = false, slave!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, username!: ?String = None, addr!: ?String = None, laddr!: ?String = None, yes!: Bool = false, no!: Bool = false, maxage!: ?Int64 = None): Int64 {
        return doExecute({ shard: Command => shard.clientKill(oldFormat: oldFormat, idClientId: idClientId, normal: normal, master: master, slave: slave, replica: replica, pubsub: pubsub, username: username, addr: addr, laddr: laddr, yes: yes, no: no, maxage: maxage) })
    }

    public func clientList(normal!: Bool = false, master!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, idClientIds!: Array<Int64> = []): String {
        return doExecute({ shard: Command => shard.clientList(normal: normal, master: master, replica: replica, pubsub: pubsub, idClientIds: idClientIds) })
    }

    public func clientNoEvict(on!: Bool = false, off!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clientNoEvict(on: on, off: off) })
    }

    public func clientNoTouch(on!: Bool = false, off!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clientNoTouch(on: on, off: off) })
    }

    public func clientPause(timeout: Duration, write!: Bool = false, all!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clientPause(timeout, write: write, all: all) })
    }

    public func clientReply(on!: Bool = false, off!: Bool = false, skip!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clientReply(on: on, off: off, skip: skip) })
    }

    public func clientSetinfo(libname!: ?String = None, libver!: ?String = None): Bool {
        return doExecute({ shard: Command => shard.clientSetinfo(libname: libname, libver: libver) })
    }

    public func clientSetname(connectionName: String): Bool {
        return doExecute({ shard: Command => shard.clientSetname(connectionName) })
    }

    public func clientTracking(on!: Bool = false, off!: Bool = false, redirectClientId!: ?Int64 = None, prefixs!: Array<String> = [], bcast!: Bool = false, optin!: Bool = false, optout!: Bool = false, noloop!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clientTracking(on: on, off: off, redirectClientId: redirectClientId, prefixs: prefixs, bcast: bcast, optin: optin, optout: optout, noloop: noloop) })
    }

    public func clientTrackinginfo(): HashMap<String, String> {
        return doExecute({ shard: Command => shard.clientTrackinginfo() })
    }

    public func clientUnblock(clientId: Int64, timeout!: Bool = false, error!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.clientUnblock(clientId, timeout: timeout, error: error) })
    }

    public func clientUnpause(): Bool {
        return doExecute({ shard: Command => shard.clientUnpause() })
    }

    public func cluster(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.cluster(args) })
    }

    public func clusterAddslots(slots: Array<Int64>): Bool {
        return doExecute({ shard: Command => shard.clusterAddslots(slots) })
    }

    public func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        return doExecute({ shard: Command => shard.clusterAddslotsrange(startSlots) })
    }

    public func clusterBumpepoch(): String {
        return doExecute({ shard: Command => shard.clusterBumpepoch() })
    }

    public func clusterCountFailureReports(nodeId: String): Int64 {
        return doExecute({ shard: Command => shard.clusterCountFailureReports(nodeId) })
    }

    public func clusterCountkeysinslot(slot: Int64): Int64 {
        return doExecute({ shard: Command => shard.clusterCountkeysinslot(slot) })
    }

    public func clusterDelslots(slots: Array<Int64>): Bool {
        return doExecute({ shard: Command => shard.clusterDelslots(slots) })
    }

    public func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        return doExecute({ shard: Command => shard.clusterDelslotsrange(startSlots) })
    }

    public func clusterFailover(force!: Bool = false, takeover!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clusterFailover(force: force, takeover: takeover) })
    }

    public func clusterFlushslots(): Bool {
        return doExecute({ shard: Command => shard.clusterFlushslots() })
    }

    public func clusterForget(nodeId: String): Bool {
        return doExecute({ shard: Command => shard.clusterForget(nodeId) })
    }

    public func clusterGetkeysinslot(slot: Int64, count: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.clusterGetkeysinslot(slot, count) })
    }

    public func clusterHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.clusterHelp() })
    }

    public func clusterInfo(): String {
        return doExecute({ shard: Command => shard.clusterInfo() })
    }

    public func clusterKeyslot(key: String): Int64 {
        return doExecute({ shard: Command => shard.clusterKeyslot(key) })
    }

    public func clusterLinks(): PendingReply {
        return doExecute({ shard: Command => shard.clusterLinks() })
    }

    public func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.clusterMeet(ip, port, clusterBusPort: clusterBusPort) })
    }

    public func clusterMigration(startSlots!: Array<(Int64, Int64)> = [], idTaskId!: ?String = None, all!: Bool = false, idTaskId2!: ?String = None, all2!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.clusterMigration(startSlots: startSlots, idTaskId: idTaskId, all: all, idTaskId2: idTaskId2, all2: all2) })
    }

    public func clusterMyid(): String {
        return doExecute({ shard: Command => shard.clusterMyid() })
    }

    public func clusterMyshardid(): String {
        return doExecute({ shard: Command => shard.clusterMyshardid() })
    }

    public func clusterNodes(): String {
        return doExecute({ shard: Command => shard.clusterNodes() })
    }

    public func clusterReplicas(nodeId: String): ArrayList<ClusterNode> {
        return doExecute({ shard: Command => shard.clusterReplicas(nodeId) })
    }

    public func clusterReplicate(nodeId: String): Bool {
        return doExecute({ shard: Command => shard.clusterReplicate(nodeId) })
    }

    public func clusterReset(hard!: Bool = false, soft!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clusterReset(hard: hard, soft: soft) })
    }

    public func clusterSaveconfig(): Bool {
        return doExecute({ shard: Command => shard.clusterSaveconfig() })
    }

    public func clusterSetConfigEpoch(configEpoch: Int64): Bool {
        return doExecute({ shard: Command => shard.clusterSetConfigEpoch(configEpoch) })
    }

    public func clusterSetslot(slot: Int64, importing!: ?String = None, migrating!: ?String = None, node!: ?String = None, stable!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.clusterSetslot(slot, importing: importing, migrating: migrating, node: node, stable: stable) })
    }

    public func clusterShards(): PendingReply {
        return doExecute({ shard: Command => shard.clusterShards() })
    }

    public func clusterSlaves(nodeId: String): ArrayList<ClusterNode> {
        return doExecute({ shard: Command => shard.clusterSlaves(nodeId) })
    }

    public func clusterSlotStats(slotsrangeStartSlot!: ?Int64 = None, slotsrangeEndSlot!: ?Int64 = None, orderbyMetric!: ?String = None, orderbyLimit!: ?Int64 = None, orderbyAsc!: Bool = false, orderbyDesc!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.clusterSlotStats(slotsrangeStartSlot: slotsrangeStartSlot, slotsrangeEndSlot: slotsrangeEndSlot, orderbyMetric: orderbyMetric, orderbyLimit: orderbyLimit, orderbyAsc: orderbyAsc, orderbyDesc: orderbyDesc) })
    }

    public func clusterSlots(): ArrayList<ClusterSlot> {
        return doExecute({ shard: Command => shard.clusterSlots() })
    }

    public func clusterSyncslots(syncTaskId!: ?String = None, syncStartSlots!: Array<(Int64, Int64)> = [], rdbchannelTaskId!: ?String = None, snapshotEof!: Bool = false, streamEof!: Bool = false, ackState!: ?String = None, ackOffset!: ?Int64 = None, failError!: ?String = None, confOptions!: Array<String> = [], confValues!: Array<String> = []): Bool {
        return doExecute({ shard: Command => shard.clusterSyncslots(syncTaskId: syncTaskId, syncStartSlots: syncStartSlots, rdbchannelTaskId: rdbchannelTaskId, snapshotEof: snapshotEof, streamEof: streamEof, ackState: ackState, ackOffset: ackOffset, failError: failError, confOptions: confOptions, confValues: confValues) })
    }

    public func cmsIncrby(key: String, items: Array<(String, Int64)>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.cmsIncrby(key, items) })
    }

    public func cmsInfo(key: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.cmsInfo(key) })
    }

    public func cmsInitbydim(key: String, width: Int64, depth: Int64, cellSizeSize!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.cmsInitbydim(key, width, depth, cellSizeSize: cellSizeSize) })
    }

    public func cmsInitbyprob(key: String, error: Float64, probability: Float64, cellSizeSize!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.cmsInitbyprob(key, error, probability, cellSizeSize: cellSizeSize) })
    }

    public func cmsMerge(key: String, sources: Array<String>, weightsWeights!: Array<Float64> = []): Bool {
        return doExecute({ shard: Command => shard.cmsMerge(key, sources, weightsWeights: weightsWeights) })
    }

    public func cmsQuery(key: String, items: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.cmsQuery(key, items) })
    }

    public func command(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.command(args) })
    }

    public func commandCount(): Int64 {
        return doExecute({ shard: Command => shard.commandCount() })
    }

    public func commandDocs(commandNames!: Array<String> = []): PendingReply {
        return doExecute({ shard: Command => shard.commandDocs(commandNames: commandNames) })
    }

    public func commandGetkeys(command: String, args!: Array<String> = []): ArrayList<String> {
        return doExecute({ shard: Command => shard.commandGetkeys(command, args: args) })
    }

    public func commandGetkeysandflags(command: String, args!: Array<String> = []): PendingReply {
        return doExecute({ shard: Command => shard.commandGetkeysandflags(command, args: args) })
    }

    public func commandHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.commandHelp() })
    }

    public func commandInfo(commandNames!: Array<String> = []): PendingReply {
        return doExecute({ shard: Command => shard.commandInfo(commandNames: commandNames) })
    }

    public func commandList(moduleName!: ?String = None, aclcatCategory!: ?String = None, pattern!: ?String = None): ArrayList<String> {
        return doExecute({ shard: Command => shard.commandList(moduleName: moduleName, aclcatCategory: aclcatCategory, pattern: pattern) })
    }

    public func config(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.config(args) })
    }

    public func configGet(parameters: Array<String>): HashMap<String, String> {
        return doExecute({ shard: Command => shard.configGet(parameters) })
    }

    public func configHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.configHelp() })
    }

    public func configResetstat(): Bool {
        return doExecute({ shard: Command => shard.configResetstat() })
    }

    public func configRewrite(): Bool {
        return doExecute({ shard: Command => shard.configRewrite() })
    }

    public func configSet(parameters: Array<(String, String)>): Bool {
        return doExecute({ shard: Command => shard.configSet(parameters) })
    }

    public func copy(source: String, destination: String, dbDestinationDb!: ?Int64 = None, replace!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.copy(source, destination, dbDestinationDb: dbDestinationDb, replace: replace) })
    }

    public func debug(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.debug(args) })
    }

    public func decr(key: String): Int64 {
        return doExecute({ shard: Command => shard.decr(key) })
    }

    public func decrby(key: String, decrement: Int64): Int64 {
        return doExecute({ shard: Command => shard.decrby(key, decrement) })
    }

    public func del(keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.del(keys) })
    }

    public func delex(key: String, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None): Bool {
        return doExecute({ shard: Command => shard.delex(key, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest) })
    }

    public func digest(key: String): String {
        return doExecute({ shard: Command => shard.digest(key) })
    }

    public func discard(): Bool {
        return doExecute({ shard: Command => shard.discard() })
    }

    public func dump(key: String): String {
        return doExecute({ shard: Command => shard.dump(key) })
    }

    public func echo(message: String): String {
        return doExecute({ shard: Command => shard.echo(message) })
    }

    public func eval(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecute({ shard: Command => shard.eval(script, keys: keys, args: args) })
    }

    public func evalsha(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecute({ shard: Command => shard.evalsha(sha1, keys: keys, args: args) })
    }

    public func evalshaRo(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecute({ shard: Command => shard.evalshaRo(sha1, keys: keys, args: args) })
    }

    public func evalRo(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecute({ shard: Command => shard.evalRo(script, keys: keys, args: args) })
    }

    public func exec(): PendingReply {
        return doExecute({ shard: Command => shard.exec() })
    }

    public func exists(keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.exists(keys) })
    }

    public func expire(key: String, seconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.expire(key, seconds, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func expireat(key: String, unixTimeSeconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.expireat(key, unixTimeSeconds, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func expiretime(key: String): Int64 {
        return doExecute({ shard: Command => shard.expiretime(key) })
    }

    public func failover(toHost!: ?String = None, toPort!: ?Int64 = None, toForce!: Bool = false, abort!: Bool = false, timeoutMilliseconds!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.failover(toHost: toHost, toPort: toPort, toForce: toForce, abort: abort, timeoutMilliseconds: timeoutMilliseconds) })
    }

    public func fcall(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecute({ shard: Command => shard.fcall(function, keys: keys, args: args) })
    }

    public func fcallRo(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecute({ shard: Command => shard.fcallRo(function, keys: keys, args: args) })
    }

    public func flushdb(async!: Bool = false, sync!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.flushdb(async: async, sync: sync) })
    }

    public func ftAggregate(index: String, query: String, verbatim!: Bool = false, counts!: Array<(String, String)> = [], timeout!: ?Duration = None, loadall!: Bool = false, groupbyNargs!: ?Int64 = None, propertys!: Array<String> = [], reduceCount!: Bool = false, reduceCountDistinct!: Bool = false, reduceCountDistinctish!: Bool = false, reduceSum!: Bool = false, reduceMin!: Bool = false, reduceMax!: Bool = false, reduceAvg!: Bool = false, reduceStddev!: Bool = false, reduceQuantile!: Bool = false, reduceTolist!: Bool = false, reduceFirstValue!: Bool = false, reduceRandomSample!: Bool = false, reduceNargs!: ?Int64 = None, reduceArgs!: Array<String> = [], collectNargs!: ?Int64 = None, fieldsFields!: Array<String> = [], collectFieldsall!: Bool = false, sortbyNargs!: ?Int64 = None, sortbyField!: ?String = None, sortbyAsc!: Bool = false, sortbyDesc!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, collectDistinct!: Bool = false, reduceAsCmdName!: ?String = None, sortbyNargs2!: ?Int64 = None, property!: ?String = None, asc!: Bool = false, desc!: Bool = false, maxNum!: ?Int64 = None, asCmdName!: ?String = None, limitOffset2!: ?Int64 = None, limitNum!: ?Int64 = None, filter!: ?String = None, withcursorCountReadSize!: ?Int64 = None, withcursorMaxidleIdleTime!: ?Int64 = None, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], dialect!: ?Int64 = None): ArrayList<HashMap<String, String>> {
        return doExecute({ shard: Command => shard.ftAggregate(index, query, verbatim: verbatim, counts: counts, timeout: timeout, loadall: loadall, groupbyNargs: groupbyNargs, propertys: propertys, reduceCount: reduceCount, reduceCountDistinct: reduceCountDistinct, reduceCountDistinctish: reduceCountDistinctish, reduceSum: reduceSum, reduceMin: reduceMin, reduceMax: reduceMax, reduceAvg: reduceAvg, reduceStddev: reduceStddev, reduceQuantile: reduceQuantile, reduceTolist: reduceTolist, reduceFirstValue: reduceFirstValue, reduceRandomSample: reduceRandomSample, reduceNargs: reduceNargs, reduceArgs: reduceArgs, collectNargs: collectNargs, fieldsFields: fieldsFields, collectFieldsall: collectFieldsall, sortbyNargs: sortbyNargs, sortbyField: sortbyField, sortbyAsc: sortbyAsc, sortbyDesc: sortbyDesc, limitOffset: limitOffset, limitCount: limitCount, collectDistinct: collectDistinct, reduceAsCmdName: reduceAsCmdName, sortbyNargs2: sortbyNargs2, property: property, asc: asc, desc: desc, maxNum: maxNum, asCmdName: asCmdName, limitOffset2: limitOffset2, limitNum: limitNum, filter: filter, withcursorCountReadSize: withcursorCountReadSize, withcursorMaxidleIdleTime: withcursorMaxidleIdleTime, paramsNargs: paramsNargs, paramsNames: paramsNames, dialect: dialect) })
    }

    public func ftAliasadd(alias: String, index: String): Bool {
        return doExecute({ shard: Command => shard.ftAliasadd(alias, index) })
    }

    public func ftAliasdel(alias: String): Bool {
        return doExecute({ shard: Command => shard.ftAliasdel(alias) })
    }

    public func ftAliaslist(index: String): ArrayList<String> {
        return doExecute({ shard: Command => shard.ftAliaslist(index) })
    }

    public func ftAliasupdate(alias: String, index: String): Bool {
        return doExecute({ shard: Command => shard.ftAliasupdate(alias, index) })
    }

    public func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.ftAlter(index, field, options, skipinitialscan: skipinitialscan, schema: schema, add: add) })
    }

    public func ftConfigGet(option: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.ftConfigGet(option) })
    }

    public func ftConfigHelp(option: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.ftConfigHelp(option) })
    }

    public func ftConfigSet(option: String, value: String): Bool {
        return doExecute({ shard: Command => shard.ftConfigSet(option, value) })
    }

    public func ftCreate(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, indexempty!: Bool = false, indexmissing!: Bool = false, sortableUNF!: Bool = false, noindex!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.ftCreate(index, fieldName, hash: hash, json: json, enable: enable, disable: disable, prefixs: prefixs, filter: filter, languageDefaultLang: languageDefaultLang, languageFieldLangAttribute: languageFieldLangAttribute, scoreDefaultScore: scoreDefaultScore, scoreFieldScoreAttribute: scoreFieldScoreAttribute, payloadFieldPayloadAttribute: payloadFieldPayloadAttribute, maxtextfields: maxtextfields, temporarySeconds: temporarySeconds, nooffsets: nooffsets, nohl: nohl, nofields: nofields, nofreqs: nofreqs, stopwordsStopwords: stopwordsStopwords, skipinitialscan: skipinitialscan, schema: schema, asCmdAlias: asCmdAlias, text: text, tag: tag, numeric: numeric, geo: geo, geoshape: geoshape, vector: vector, withsuffixtrie: withsuffixtrie, indexempty: indexempty, indexmissing: indexmissing, sortableUNF: sortableUNF, noindex: noindex) })
    }

    public func ftCursorDel(index: String, cursorId: Int64): Int64 {
        return doExecute({ shard: Command => shard.ftCursorDel(index, cursorId) })
    }

    public func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64 = None): PendingReply {
        return doExecute({ shard: Command => shard.ftCursorRead(index, cursorId, countReadSize: countReadSize) })
    }

    public func ftDictadd(dict: String, terms: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.ftDictadd(dict, terms) })
    }

    public func ftDictdel(dict: String, terms: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.ftDictdel(dict, terms) })
    }

    public func ftDictdump(dict: String): ArrayList<String> {
        return doExecute({ shard: Command => shard.ftDictdump(dict) })
    }

    public func ftDropindex(index: String, ddDeleteDocs!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.ftDropindex(index, ddDeleteDocs: ddDeleteDocs) })
    }

    public func ftExplain(index: String, query: String, dialect!: ?Int64 = None): String {
        return doExecute({ shard: Command => shard.ftExplain(index, query, dialect: dialect) })
    }

    public func ftExplaincli(index: String, query: String, dialect!: ?Int64 = None): ArrayList<String> {
        return doExecute({ shard: Command => shard.ftExplaincli(index, query, dialect: dialect) })
    }

    public func ftHybrid(index: String, searchQuery: String, vsimField: String, vsimVector: String, searchScorer!: ?String = None, searchYieldScoreAs!: ?String = None, knnCount!: ?Int64 = None, knnK!: ?Int64 = None, knnEfRuntime!: ?Int64 = None, knnRerank!: ?String = None, knnShardKRatio!: ?Float64 = None, knnYieldScoreAs!: ?String = None, rangeCount!: ?Int64 = None, rangeRadius!: ?Float64 = None, rangeEpsilon!: ?Float64 = None, rangeRerank!: ?String = None, rangeYieldScoreAs!: ?String = None, filterCount!: ?Int64 = None, filterExpression!: ?String = None, filterAdhoc!: Bool = false, batchesBatchSizeValue!: ?Int64 = None, rrfCount!: ?Int64 = None, rrfConstant!: ?Float64 = None, rrfWindow!: ?Int64 = None, linearCount!: ?Int64 = None, linearAlpha!: ?Float64 = None, linearBeta!: ?Float64 = None, linearWindow!: ?Int64 = None, combineYieldScoreAs!: ?String = None, limitOffset!: ?Int64 = None, limitNum!: ?Int64 = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, nosort!: Bool = false, explainscore!: Bool = false, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], timeout!: ?Duration = None, format!: ?String = None, counts!: Array<(String, String)> = [], loadall!: Bool = false, groupbyPropertys!: Array<String> = [], reduceCount!: Bool = false, reduceCountDistinct!: Bool = false, reduceCountDistinctish!: Bool = false, reduceSum!: Bool = false, reduceMin!: Bool = false, reduceMax!: Bool = false, reduceAvg!: Bool = false, reduceStddev!: Bool = false, reduceQuantile!: Bool = false, reduceTolist!: Bool = false, reduceFirstValue!: Bool = false, reduceRandomSample!: Bool = false, reduceNargs!: ?Int64 = None, reduceArgs!: Array<String> = [], collectNargs!: ?Int64 = None, fieldsFields!: Array<String> = [], collectFieldsall!: Bool = false, sortbyNargs!: ?Int64 = None, sortbyField!: ?String = None, sortbyAsc!: Bool = false, sortbyDesc!: Bool = false, limitOffset2!: ?Int64 = None, limitCount!: ?Int64 = None, collectDistinct!: Bool = false, reduceAsCmdName!: ?String = None, asCmdName!: ?String = None, filter!: ?String = None): PendingReply {
        return doExecute({ shard: Command => shard.ftHybrid(index, searchQuery, vsimField, vsimVector, searchScorer: searchScorer, searchYieldScoreAs: searchYieldScoreAs, knnCount: knnCount, knnK: knnK, knnEfRuntime: knnEfRuntime, knnRerank: knnRerank, knnShardKRatio: knnShardKRatio, knnYieldScoreAs: knnYieldScoreAs, rangeCount: rangeCount, rangeRadius: rangeRadius, rangeEpsilon: rangeEpsilon, rangeRerank: rangeRerank, rangeYieldScoreAs: rangeYieldScoreAs, filterCount: filterCount, filterExpression: filterExpression, filterAdhoc: filterAdhoc, batchesBatchSizeValue: batchesBatchSizeValue, rrfCount: rrfCount, rrfConstant: rrfConstant, rrfWindow: rrfWindow, linearCount: linearCount, linearAlpha: linearAlpha, linearBeta: linearBeta, linearWindow: linearWindow, combineYieldScoreAs: combineYieldScoreAs, limitOffset: limitOffset, limitNum: limitNum, sortby: sortby, asc: asc, desc: desc, nosort: nosort, explainscore: explainscore, paramsNargs: paramsNargs, paramsNames: paramsNames, timeout: timeout, format: format, counts: counts, loadall: loadall, groupbyPropertys: groupbyPropertys, reduceCount: reduceCount, reduceCountDistinct: reduceCountDistinct, reduceCountDistinctish: reduceCountDistinctish, reduceSum: reduceSum, reduceMin: reduceMin, reduceMax: reduceMax, reduceAvg: reduceAvg, reduceStddev: reduceStddev, reduceQuantile: reduceQuantile, reduceTolist: reduceTolist, reduceFirstValue: reduceFirstValue, reduceRandomSample: reduceRandomSample, reduceNargs: reduceNargs, reduceArgs: reduceArgs, collectNargs: collectNargs, fieldsFields: fieldsFields, collectFieldsall: collectFieldsall, sortbyNargs: sortbyNargs, sortbyField: sortbyField, sortbyAsc: sortbyAsc, sortbyDesc: sortbyDesc, limitOffset2: limitOffset2, limitCount: limitCount, collectDistinct: collectDistinct, reduceAsCmdName: reduceAsCmdName, asCmdName: asCmdName, filter: filter) })
    }

    public func ftInfo(index: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.ftInfo(index) })
    }

    public func ftProfile(index: String, query: String, search!: Bool = false, aggregate!: Bool = false, hybrid!: Bool = false, limited!: Bool = false, queryword!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.ftProfile(index, query, search: search, aggregate: aggregate, hybrid: hybrid, limited: limited, queryword: queryword) })
    }

    public func ftSearch(index: String, query: String, nocontent!: Bool = false, verbatim!: Bool = false, nostopwords!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, withsortkeys!: Bool = false, filters!: Array<(String, Float64, Float64)> = [], geofilterGeoField!: ?String = None, lon!: ?Float64 = None, lat!: ?Float64 = None, radius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, mi!: Bool = false, ft!: Bool = false, counts!: Array<(String, String)> = [], counts2!: Array<(String, String)> = [], returnCmdCount!: ?String = None, identifiers!: Array<(String, String)> = [], summarizeCounts!: Array<(String, String)> = [], summarizeFragsNum!: ?Int64 = None, summarizeLenFragsize!: ?Int64 = None, summarizeSeparator!: ?String = None, highlightCounts!: Array<(String, String)> = [], tagsOpen!: ?String = None, tagsClose!: ?String = None, slop!: ?Int64 = None, timeout!: ?Duration = None, inorder!: Bool = false, language!: ?String = None, expander!: ?String = None, scorer!: ?String = None, explainscore!: Bool = false, payload!: ?String = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, limitOffset!: ?Int64 = None, limitNum!: ?Int64 = None, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], dialect!: ?Int64 = None): SearchResult {
        return doExecute({ shard: Command => shard.ftSearch(index, query, nocontent: nocontent, verbatim: verbatim, nostopwords: nostopwords, withscores: withscores, withpayloads: withpayloads, withsortkeys: withsortkeys, filters: filters, geofilterGeoField: geofilterGeoField, lon: lon, lat: lat, radius: radius, m: m, km: km, mi: mi, ft: ft, counts: counts, counts2: counts2, returnCmdCount: returnCmdCount, identifiers: identifiers, summarizeCounts: summarizeCounts, summarizeFragsNum: summarizeFragsNum, summarizeLenFragsize: summarizeLenFragsize, summarizeSeparator: summarizeSeparator, highlightCounts: highlightCounts, tagsOpen: tagsOpen, tagsClose: tagsClose, slop: slop, timeout: timeout, inorder: inorder, language: language, expander: expander, scorer: scorer, explainscore: explainscore, payload: payload, sortby: sortby, asc: asc, desc: desc, limitOffset: limitOffset, limitNum: limitNum, paramsNargs: paramsNargs, paramsNames: paramsNames, dialect: dialect) })
    }

    public func ftSpellcheck(index: String, query: String, distance!: ?Int64 = None, termsInclude!: Bool = false, termsExclude!: Bool = false, termsDictionary!: ?String = None, terms!: Array<String> = [], dialect!: ?Int64 = None): PendingReply {
        return doExecute({ shard: Command => shard.ftSpellcheck(index, query, distance: distance, termsInclude: termsInclude, termsExclude: termsExclude, termsDictionary: termsDictionary, terms: terms, dialect: dialect) })
    }

    public func ftSugadd(key: String, string: String, score: Float64, incr!: Bool = false, payload!: ?String = None): PendingReply {
        return doExecute({ shard: Command => shard.ftSugadd(key, string, score, incr: incr, payload: payload) })
    }

    public func ftSugdel(key: String, string: String): PendingReply {
        return doExecute({ shard: Command => shard.ftSugdel(key, string) })
    }

    public func ftSugget(key: String, prefix: String, fuzzy!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, max!: ?Int64 = None): PendingReply {
        return doExecute({ shard: Command => shard.ftSugget(key, prefix, fuzzy: fuzzy, withscores: withscores, withpayloads: withpayloads, max: max) })
    }

    public func ftSuglen(key: String): PendingReply {
        return doExecute({ shard: Command => shard.ftSuglen(key) })
    }

    public func ftSyndump(index: String): PendingReply {
        return doExecute({ shard: Command => shard.ftSyndump(index) })
    }

    public func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.ftSynupdate(index, synonymGroupId, terms, skipinitialscan: skipinitialscan) })
    }

    public func ftTagvals(index: String, fieldName: String): ArrayList<String> {
        return doExecute({ shard: Command => shard.ftTagvals(index, fieldName) })
    }

    public func ftAliasaddifnx(alias: String, index: String): Bool {
        return doExecute({ shard: Command => shard.ftAliasaddifnx(alias, index) })
    }

    public func ftAliasdelifx(alias: String): Bool {
        return doExecute({ shard: Command => shard.ftAliasdelifx(alias) })
    }

    public func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.ftAlterifnx(index, field, options, skipinitialscan: skipinitialscan, schema: schema, add: add) })
    }

    public func ftCreateifnx(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, indexempty!: Bool = false, indexmissing!: Bool = false, sortableUNF!: Bool = false, noindex!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.ftCreateifnx(index, fieldName, hash: hash, json: json, enable: enable, disable: disable, prefixs: prefixs, filter: filter, languageDefaultLang: languageDefaultLang, languageFieldLangAttribute: languageFieldLangAttribute, scoreDefaultScore: scoreDefaultScore, scoreFieldScoreAttribute: scoreFieldScoreAttribute, payloadFieldPayloadAttribute: payloadFieldPayloadAttribute, maxtextfields: maxtextfields, temporarySeconds: temporarySeconds, nooffsets: nooffsets, nohl: nohl, nofields: nofields, nofreqs: nofreqs, stopwordsStopwords: stopwordsStopwords, skipinitialscan: skipinitialscan, schema: schema, asCmdAlias: asCmdAlias, text: text, tag: tag, numeric: numeric, geo: geo, geoshape: geoshape, vector: vector, withsuffixtrie: withsuffixtrie, indexempty: indexempty, indexmissing: indexmissing, sortableUNF: sortableUNF, noindex: noindex) })
    }

    public func ftDropindexifx(index: String, ddDeleteDocs!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.ftDropindexifx(index, ddDeleteDocs: ddDeleteDocs) })
    }

    public func ftList(withclusterstate!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.ftList(withclusterstate: withclusterstate) })
    }

    public func function(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.function(args) })
    }

    public func functionDelete(libraryName: String): Bool {
        return doExecute({ shard: Command => shard.functionDelete(libraryName) })
    }

    public func functionDump(): Array<Byte> {
        return doExecute({ shard: Command => shard.functionDump() })
    }

    public func functionFlush(async!: Bool = false, sync!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.functionFlush(async: async, sync: sync) })
    }

    public func functionHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.functionHelp() })
    }

    public func functionKill(): Bool {
        return doExecute({ shard: Command => shard.functionKill() })
    }

    public func functionList(libraryNamePattern!: ?String = None, withcode!: Bool = false): ArrayList<HashMap<String, String>> {
        return doExecute({ shard: Command => shard.functionList(libraryNamePattern: libraryNamePattern, withcode: withcode) })
    }

    public func functionLoad(functionCode: String, replace!: Bool = false): String {
        return doExecute({ shard: Command => shard.functionLoad(functionCode, replace: replace) })
    }

    public func functionRestore(serializedValue: String, flush!: Bool = false, append!: Bool = false, replace!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.functionRestore(serializedValue, flush: flush, append: append, replace: replace) })
    }

    public func functionStats(): HashMap<String, String> {
        return doExecute({ shard: Command => shard.functionStats() })
    }

    public func geoadd(key: String, datas: Array<(Float64, Float64, String)>, nx!: Bool = false, xx!: Bool = false, change!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.geoadd(key, datas, nx: nx, xx: xx, change: change) })
    }

    public func geodist(key: String, member1: String, member2: String, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false): ?Float64 {
        return doExecute({ shard: Command => shard.geodist(key, member1, member2, m: m, km: km, ft: ft, mi: mi) })
    }

    public func geohash(key: String, members!: Array<String> = []): ArrayList<?String> {
        return doExecute({ shard: Command => shard.geohash(key, members: members) })
    }

    public func geopos(key: String, members!: Array<String> = []): ArrayList<?(Float64, Float64)> {
        return doExecute({ shard: Command => shard.geopos(key, members: members) })
    }

    public func georadius(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.georadius(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusbymember(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.georadiusbymember(key, member, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusbymemberRo(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.georadiusbymemberRo(key, member, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusRo(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.georadiusRo(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func geosearch(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.geosearch(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any) })
    }

    public func geosearchstore(destination: String, source: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false, storedist!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.geosearchstore(destination, source, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any, storedist: storedist) })
    }

    public func get(key: String): ?String {
        return doExecute({ shard: Command => shard.get(key) })
    }

    public func getbit(key: String, offset: Int64): Int64 {
        return doExecute({ shard: Command => shard.getbit(key, offset) })
    }

    public func getdel(key: String): ?String {
        return doExecute({ shard: Command => shard.getdel(key) })
    }

    public func getex(key: String, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ?String {
        return doExecute({ shard: Command => shard.getex(key, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist) })
    }

    public func getrange(key: String, start: Int64, end: Int64): ?String {
        return doExecute({ shard: Command => shard.getrange(key, start, end) })
    }

    public func getset(key: String, value: String): ?String {
        return doExecute({ shard: Command => shard.getset(key, value) })
    }

    public func hdel(key: String, fields: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.hdel(key, fields) })
    }

    public func hello(protover!: ?Int64 = None, authUsername!: ?String = None, authPassword!: ?String = None, setnameClientname!: ?String = None): HashMap<String, String> {
        return doExecute({ shard: Command => shard.hello(protover: protover, authUsername: authUsername, authPassword: authPassword, setnameClientname: setnameClientname) })
    }

    public func hexists(key: String, field: String): Bool {
        return doExecute({ shard: Command => shard.hexists(key, field) })
    }

    public func hexpire(key: String, seconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.hexpire(key, seconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func hexpireat(key: String, unixTimeSeconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.hexpireat(key, unixTimeSeconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.hexpiretime(key, fieldsFields) })
    }

    public func hget(key: String, field: String): ?String {
        return doExecute({ shard: Command => shard.hget(key, field) })
    }

    public func hgetall(key: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.hgetall(key) })
    }

    public func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String> {
        return doExecute({ shard: Command => shard.hgetdel(key, fieldsFields) })
    }

    public func hgetex(key: String, fieldsFields: Array<String>, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ArrayList<?String> {
        return doExecute({ shard: Command => shard.hgetex(key, fieldsFields, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist) })
    }

    public func himport(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.himport(args) })
    }

    public func himportDiscard(fieldsetName: String): PendingReply {
        return doExecute({ shard: Command => shard.himportDiscard(fieldsetName) })
    }

    public func himportDiscardall(): PendingReply {
        return doExecute({ shard: Command => shard.himportDiscardall() })
    }

    public func himportPrepare(fieldsetName: String, fields: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.himportPrepare(fieldsetName, fields) })
    }

    public func himportSet(key: String, fieldsetName: String, values: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.himportSet(key, fieldsetName, values) })
    }

    public func hincrby(key: String, field: String, increment: Int64): Int64 {
        return doExecute({ shard: Command => shard.hincrby(key, field, increment) })
    }

    public func hincrbyfloat(key: String, field: String, increment: Float64): Float64 {
        return doExecute({ shard: Command => shard.hincrbyfloat(key, field, increment) })
    }

    public func hkeys(key: String): ArrayList<String> {
        return doExecute({ shard: Command => shard.hkeys(key) })
    }

    public func hlen(key: String): Int64 {
        return doExecute({ shard: Command => shard.hlen(key) })
    }

    public func hmget(key: String, fields: Array<String>): ArrayList<?String> {
        return doExecute({ shard: Command => shard.hmget(key, fields) })
    }

    public func hmset(key: String, fields: Array<(String, String)>): Bool {
        return doExecute({ shard: Command => shard.hmset(key, fields) })
    }

    public func hotkeys(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.hotkeys(args) })
    }

    public func hotkeysGet(): ArrayList<(String, Int64)> {
        return doExecute({ shard: Command => shard.hotkeysGet() })
    }

    public func hotkeysHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.hotkeysHelp() })
    }

    public func hotkeysReset(): Bool {
        return doExecute({ shard: Command => shard.hotkeysReset() })
    }

    public func hotkeysStart(metricsCount: Int64, metricsCpu!: Bool = false, metricsNet!: Bool = false, countK!: ?Int64 = None, durationSeconds!: ?Int64 = None, sampleRatio!: ?Int64 = None, slotsSlots!: Array<Int64> = []): Bool {
        return doExecute({ shard: Command => shard.hotkeysStart(metricsCount, metricsCpu: metricsCpu, metricsNet: metricsNet, countK: countK, durationSeconds: durationSeconds, sampleRatio: sampleRatio, slotsSlots: slotsSlots) })
    }

    public func hotkeysStop(): Bool {
        return doExecute({ shard: Command => shard.hotkeysStop() })
    }

    public func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.hpersist(key, fieldsFields) })
    }

    public func hpexpire(key: String, milliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.hpexpire(key, milliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func hpexpireat(key: String, unixTimeMilliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.hpexpireat(key, unixTimeMilliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.hpexpiretime(key, fieldsFields) })
    }

    public func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.hpttl(key, fieldsFields) })
    }

    public func hrandfield(key: String): ?String {
        return doExecute({ shard: Command => shard.hrandfield(key) })
    }

    public func hscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, String)>) {
        return doExecute({ shard: Command => shard.hscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func hset(key: String, fields: Array<(String, String)>): Int64 {
        return doExecute({ shard: Command => shard.hset(key, fields) })
    }

    public func hsetex(key: String, fields: Array<(String, String)>, fnx!: Bool = false, fxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.hsetex(key, fields, fnx: fnx, fxx: fxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
    }

    public func hsetnx(key: String, field: String, value: String): Bool {
        return doExecute({ shard: Command => shard.hsetnx(key, field, value) })
    }

    public func hstrlen(key: String, field: String): Int64 {
        return doExecute({ shard: Command => shard.hstrlen(key, field) })
    }

    public func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.httl(key, fieldsFields) })
    }

    public func hvals(key: String): ArrayList<String> {
        return doExecute({ shard: Command => shard.hvals(key) })
    }

    public func incr(key: String): Int64 {
        return doExecute({ shard: Command => shard.incr(key) })
    }

    public func incrby(key: String, increment: Int64): Int64 {
        return doExecute({ shard: Command => shard.incrby(key, increment) })
    }

    public func incrbyfloat(key: String, increment: Float64): Float64 {
        return doExecute({ shard: Command => shard.incrbyfloat(key, increment) })
    }

    public func increx(key: String, byfloatFloat!: ?Float64 = None, byintInteger!: ?Int64 = None, saturate!: Bool = false, lboundLowerbound!: ?String = None, uboundUpperbound!: ?String = None, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false, enx!: Bool = false): ?Int64 {
        return doExecute({ shard: Command => shard.increx(key, byfloatFloat: byfloatFloat, byintInteger: byintInteger, saturate: saturate, lboundLowerbound: lboundLowerbound, uboundUpperbound: uboundUpperbound, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist, enx: enx) })
    }

    public func info(sections!: Array<String> = []): String {
        return doExecute({ shard: Command => shard.info(sections: sections) })
    }

    public func jsonArrappend(key: String, path: String, jsons: Array<String>): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonArrappend(key, path, jsons) })
    }

    public func jsonArrindex(key: String, path: String, jsonValue: String, start!: ?Int64 = None, stop!: ?Int64 = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonArrindex(key, path, jsonValue, start: start, stop: stop) })
    }

    public func jsonArrinsert(key: String, path: String, index: Int64, jsons: Array<String>): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonArrinsert(key, path, index, jsons) })
    }

    public func jsonArrlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonArrlen(key, path: path) })
    }

    public func jsonArrpop(key: String, formatSTRINGS!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, path!: ?String = None, index!: ?Int64 = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonArrpop(key, formatSTRINGS: formatSTRINGS, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, path: path, index: index) })
    }

    public func jsonArrtrim(key: String, path: String, start: Int64, stop: Int64): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonArrtrim(key, path, start, stop) })
    }

    public func jsonClear(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonClear(key, path: path) })
    }

    public func jsonDebug(memory!: Bool = false, help!: Bool = false, key!: ?String = None, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonDebug(memory: memory, help: help, key: key, path: path) })
    }

    public func jsonDel(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonDel(key, path: path) })
    }

    public func jsonForget(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonForget(key, path: path) })
    }

    public func jsonGet(key: String, indent!: ?String = None, newline!: ?String = None, space!: ?String = None, formatSTRING!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, paths!: Array<String> = []): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonGet(key, indent: indent, newline: newline, space: space, formatSTRING: formatSTRING, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, paths: paths) })
    }

    public func jsonMerge(key: String, path: String, json: String, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonMerge(key, path, json, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON) })
    }

    public func jsonMget(keys: Array<String>, path: String): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonMget(keys, path) })
    }

    public func jsonMset(triplets: Array<(String, String, String)>): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonMset(triplets) })
    }

    public func jsonNumincrby(key: String, path: String, number: Float64): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonNumincrby(key, path, number) })
    }

    public func jsonNummultby(key: String, path: String, number: Float64): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonNummultby(key, path, number) })
    }

    public func jsonNumpowby(key: String, path: String, number: Float64): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonNumpowby(key, path, number) })
    }

    public func jsonObjkeys(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonObjkeys(key, path: path) })
    }

    public func jsonObjlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonObjlen(key, path: path) })
    }

    public func jsonResp(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonResp(key, path: path) })
    }

    public func jsonSet(key: String, path: String, json: String, nx!: Bool = false, xx!: Bool = false, fphaBF16!: Bool = false, fphaFP16!: Bool = false, fphaFP32!: Bool = false, fphaFP64!: Bool = false, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonSet(key, path, json, nx: nx, xx: xx, fphaBF16: fphaBF16, fphaFP16: fphaFP16, fphaFP32: fphaFP32, fphaFP64: fphaFP64, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON) })
    }

    public func jsonStrappend(key: String, jsonString: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonStrappend(key, jsonString, path: path) })
    }

    public func jsonStrlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonStrlen(key, path: path) })
    }

    public func jsonToggle(key: String, path: String): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonToggle(key, path) })
    }

    public func jsonType(key: String, path!: ?String = None): ?JsonValue {
        return doExecute({ shard: Command => shard.jsonType(key, path: path) })
    }

    public func keys(pattern: String): ArrayList<String> {
        return doExecute({ shard: Command => shard.keys(pattern) })
    }

    public func lastsave(): Int64 {
        return doExecute({ shard: Command => shard.lastsave() })
    }

    public func latency(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.latency(args) })
    }

    public func latencyDoctor(): String {
        return doExecute({ shard: Command => shard.latencyDoctor() })
    }

    public func latencyGraph(event: String): String {
        return doExecute({ shard: Command => shard.latencyGraph(event) })
    }

    public func latencyHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.latencyHelp() })
    }

    public func latencyHistogram(commands!: Array<String> = []): PendingReply {
        return doExecute({ shard: Command => shard.latencyHistogram(commands: commands) })
    }

    public func latencyHistory(event: String): ArrayList<(Int64, Int64)> {
        return doExecute({ shard: Command => shard.latencyHistory(event) })
    }

    public func latencyLatest(): ArrayList<LatencyEvent> {
        return doExecute({ shard: Command => shard.latencyLatest() })
    }

    public func latencyReset(events!: Array<String> = []): Int64 {
        return doExecute({ shard: Command => shard.latencyReset(events: events) })
    }

    public func lcs(key1: String, key2: String, len!: Bool = false, idx!: Bool = false, minMatchLen!: ?Int64 = None, withmatchlen!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.lcs(key1, key2, len: len, idx: idx, minMatchLen: minMatchLen, withmatchlen: withmatchlen) })
    }

    public func lindex(key: String, index: Int64): ?String {
        return doExecute({ shard: Command => shard.lindex(key, index) })
    }

    public func linsert(key: String, pivot: String, element: String, before!: Bool = false, after!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.linsert(key, pivot, element, before: before, after: after) })
    }

    public func llen(key: String): Int64 {
        return doExecute({ shard: Command => shard.llen(key) })
    }

    public func lmove(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        return doExecute({ shard: Command => shard.lmove(source, destination, left: left, right: right, left2: left2, right2: right2) })
    }

    public func lmovem(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        return doExecute({ shard: Command => shard.lmovem(source, destination, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk) })
    }

    public func lmpop(keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        return doExecute({ shard: Command => shard.lmpop(keys, left: left, right: right, count: count) })
    }

    public func lolwut(version!: ?Int64 = None): String {
        return doExecute({ shard: Command => shard.lolwut(version: version) })
    }

    public func lpop(key: String): ?String {
        return doExecute({ shard: Command => shard.lpop(key) })
    }

    public func lpos(key: String, element: String, rank!: ?Int64 = None, maxlenLen!: ?Int64 = None): ?Int64 {
        return doExecute({ shard: Command => shard.lpos(key, element, rank: rank, maxlenLen: maxlenLen) })
    }

    public func lpush(key: String, elements: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.lpush(key, elements) })
    }

    public func lpushx(key: String, elements: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.lpushx(key, elements) })
    }

    public func lrange(key: String, start: Int64, stop: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.lrange(key, start, stop) })
    }

    public func lrem(key: String, count: Int64, element: String): Int64 {
        return doExecute({ shard: Command => shard.lrem(key, count, element) })
    }

    public func lset(key: String, index: Int64, element: String): Bool {
        return doExecute({ shard: Command => shard.lset(key, index, element) })
    }

    public func ltrim(key: String, start: Int64, stop: Int64): Bool {
        return doExecute({ shard: Command => shard.ltrim(key, start, stop) })
    }

    public func memory(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.memory(args) })
    }

    public func memoryDoctor(): String {
        return doExecute({ shard: Command => shard.memoryDoctor() })
    }

    public func memoryHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.memoryHelp() })
    }

    public func memoryMallocStats(): String {
        return doExecute({ shard: Command => shard.memoryMallocStats() })
    }

    public func memoryPurge(): Bool {
        return doExecute({ shard: Command => shard.memoryPurge() })
    }

    public func memoryStats(): HashMap<String, String> {
        return doExecute({ shard: Command => shard.memoryStats() })
    }

    public func memoryUsage(key: String, samplesCount!: ?Int64 = None): Int64 {
        return doExecute({ shard: Command => shard.memoryUsage(key, samplesCount: samplesCount) })
    }

    public func mget(keys: Array<String>): ArrayList<?String> {
        return doExecute({ shard: Command => shard.mget(keys) })
    }

    public func migrate(host: String, port: Int64, destinationDb: Int64, timeout: Duration, key!: ?String = None, emptyString!: Bool = false, copy!: Bool = false, replace!: Bool = false, auth!: ?String = None, auth2Username!: ?String = None, auth2Password!: ?String = None, keys!: Array<String> = []): Bool {
        return doExecute({ shard: Command => shard.migrate(host, port, destinationDb, timeout, key: key, emptyString: emptyString, copy: copy, replace: replace, auth: auth, auth2Username: auth2Username, auth2Password: auth2Password, keys: keys) })
    }

    public func module(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.module(args) })
    }

    public func moduleHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.moduleHelp() })
    }

    public func moduleList(): ArrayList<HashMap<String, String>> {
        return doExecute({ shard: Command => shard.moduleList() })
    }

    public func moduleLoad(path: String, args!: Array<String> = []): Bool {
        return doExecute({ shard: Command => shard.moduleLoad(path, args: args) })
    }

    public func moduleLoadex(path: String, names!: Array<(String, String)> = [], args!: Array<String> = []): Bool {
        return doExecute({ shard: Command => shard.moduleLoadex(path, names: names, args: args) })
    }

    public func moduleUnload(name: String): Bool {
        return doExecute({ shard: Command => shard.moduleUnload(name) })
    }

    public func monitor(): Bool {
        return doExecute({ shard: Command => shard.monitor() })
    }

    public func move(key: String, db: Int64): Bool {
        return doExecute({ shard: Command => shard.move(key, db) })
    }

    public func mset(keys: Array<(String, String)>): Bool {
        return doExecute({ shard: Command => shard.mset(keys) })
    }

    public func msetex(keys: Array<(String, String)>, nx!: Bool = false, xx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.msetex(keys, nx: nx, xx: xx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
    }

    public func msetnx(keys: Array<(String, String)>): Bool {
        return doExecute({ shard: Command => shard.msetnx(keys) })
    }

    public func multi(): Bool {
        return doExecute({ shard: Command => shard.multi() })
    }

    public func object(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.object(args) })
    }

    public func objectEncoding(key: String): ?String {
        return doExecute({ shard: Command => shard.objectEncoding(key) })
    }

    public func objectFreq(key: String): Int64 {
        return doExecute({ shard: Command => shard.objectFreq(key) })
    }

    public func objectHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.objectHelp() })
    }

    public func objectIdletime(key: String): Int64 {
        return doExecute({ shard: Command => shard.objectIdletime(key) })
    }

    public func objectRefcount(key: String): Int64 {
        return doExecute({ shard: Command => shard.objectRefcount(key) })
    }

    public func persist(key: String): Bool {
        return doExecute({ shard: Command => shard.persist(key) })
    }

    public func pexpire(key: String, milliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.pexpire(key, milliseconds, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func pexpireat(key: String, unixTimeMilliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.pexpireat(key, unixTimeMilliseconds, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func pexpiretime(key: String): Int64 {
        return doExecute({ shard: Command => shard.pexpiretime(key) })
    }

    public func pfadd(key: String, elements!: Array<String> = []): Int64 {
        return doExecute({ shard: Command => shard.pfadd(key, elements: elements) })
    }

    public func pfcount(keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.pfcount(keys) })
    }

    public func pfdebug(subcommand: String, key: String): PendingReply {
        return doExecute({ shard: Command => shard.pfdebug(subcommand, key) })
    }

    public func pfmerge(destkey: String, sourcekeys!: Array<String> = []): Bool {
        return doExecute({ shard: Command => shard.pfmerge(destkey, sourcekeys: sourcekeys) })
    }

    public func pfselftest(): Bool {
        return doExecute({ shard: Command => shard.pfselftest() })
    }

    public func ping(message!: ?String = None): String {
        return doExecute({ shard: Command => shard.ping(message: message) })
    }

    public func psetex(key: String, milliseconds: Int64, value: String): Bool {
        return doExecute({ shard: Command => shard.psetex(key, milliseconds, value) })
    }

    public func psync(replicationid: String, offset: Int64): String {
        return doExecute({ shard: Command => shard.psync(replicationid, offset) })
    }

    public func pttl(key: String): Int64 {
        return doExecute({ shard: Command => shard.pttl(key) })
    }

    public func publish(channel: String, message: String): Int64 {
        return doExecute({ shard: Command => shard.publish(channel, message) })
    }

    public func pubsub(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.pubsub(args) })
    }

    public func pubsubChannels(pattern!: ?String = None): ArrayList<String> {
        return doExecute({ shard: Command => shard.pubsubChannels(pattern: pattern) })
    }

    public func pubsubHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.pubsubHelp() })
    }

    public func pubsubNumpat(): Int64 {
        return doExecute({ shard: Command => shard.pubsubNumpat() })
    }

    public func pubsubNumsub(channels!: Array<String> = []): HashMap<String, Int64> {
        return doExecute({ shard: Command => shard.pubsubNumsub(channels: channels) })
    }

    public func pubsubShardchannels(pattern!: ?String = None): ArrayList<String> {
        return doExecute({ shard: Command => shard.pubsubShardchannels(pattern: pattern) })
    }

    public func pubsubShardnumsub(shardchannels!: Array<String> = []): HashMap<String, Int64> {
        return doExecute({ shard: Command => shard.pubsubShardnumsub(shardchannels: shardchannels) })
    }

    public func quit(): Bool {
        return doExecute({ shard: Command => shard.quit() })
    }

    public func randomkey(): ?String {
        return doExecute({ shard: Command => shard.randomkey() })
    }

    public func readonly(): Bool {
        return doExecute({ shard: Command => shard.readonly() })
    }

    public func readwrite(): Bool {
        return doExecute({ shard: Command => shard.readwrite() })
    }

    public func rename(key: String, newkey: String): Bool {
        return doExecute({ shard: Command => shard.rename(key, newkey) })
    }

    public func renamenx(key: String, newkey: String): Bool {
        return doExecute({ shard: Command => shard.renamenx(key, newkey) })
    }

    public func replconf(): String {
        return doExecute({ shard: Command => shard.replconf() })
    }

    public func replicaof(host!: ?String = None, port!: ?Int64 = None, noOne!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.replicaof(host: host, port: port, noOne: noOne) })
    }

    public func reset(): Bool {
        return doExecute({ shard: Command => shard.reset() })
    }

    public func restore(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.restore(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency) })
    }

    public func restoreAsking(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.restoreAsking(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency) })
    }

    public func role(): PendingReply {
        return doExecute({ shard: Command => shard.role() })
    }

    public func rpop(key: String): ?String {
        return doExecute({ shard: Command => shard.rpop(key) })
    }

    public func rpoplpush(source: String, destination: String): ?String {
        return doExecute({ shard: Command => shard.rpoplpush(source, destination) })
    }

    public func rpush(key: String, elements: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.rpush(key, elements) })
    }

    public func rpushx(key: String, elements: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.rpushx(key, elements) })
    }

    public func sadd(key: String, members: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.sadd(key, members) })
    }

    public func saddex(key: String, membersMembers: Array<String>, mnx!: Bool = false, mxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.saddex(key, membersMembers, mnx: mnx, mxx: mxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
    }

    public func save(): Bool {
        return doExecute({ shard: Command => shard.save() })
    }

    public func scan(cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None, typeCmd!: ?String = None): (Int64, ArrayList<String>) {
        return doExecute({ shard: Command => shard.scan(cursor, matchCmdPattern: matchCmdPattern, count: count, typeCmd: typeCmd) })
    }

    public func scard(key: String): Int64 {
        return doExecute({ shard: Command => shard.scard(key) })
    }

    public func script(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.script(args) })
    }

    public func scriptDebug(yes!: Bool = false, sync!: Bool = false, no!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.scriptDebug(yes: yes, sync: sync, no: no) })
    }

    public func scriptExists(sha1s: Array<String>): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.scriptExists(sha1s) })
    }

    public func scriptFlush(async!: Bool = false, sync!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.scriptFlush(async: async, sync: sync) })
    }

    public func scriptHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.scriptHelp() })
    }

    public func scriptKill(): Bool {
        return doExecute({ shard: Command => shard.scriptKill() })
    }

    public func scriptLoad(script: String): String {
        return doExecute({ shard: Command => shard.scriptLoad(script) })
    }

    public func sdiff(keys: Array<String>): ArrayList<String> {
        return doExecute({ shard: Command => shard.sdiff(keys) })
    }

    public func sdiffcard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecute({ shard: Command => shard.sdiffcard(keys, limit: limit) })
    }

    public func sdiffstore(destination: String, keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.sdiffstore(destination, keys) })
    }

    public func select(index: Int64): Bool {
        return doExecute({ shard: Command => shard.select(index) })
    }

    public func set(key: String, value: String, nx!: Bool = false, xx!: Bool = false, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None, get!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.set(key, value, nx: nx, xx: xx, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest, get: get, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
    }

    public func setbit(key: String, offset: Int64, value: Int64): Int64 {
        return doExecute({ shard: Command => shard.setbit(key, offset, value) })
    }

    public func setex(key: String, seconds: Int64, value: String): Bool {
        return doExecute({ shard: Command => shard.setex(key, seconds, value) })
    }

    public func setnx(key: String, value: String): Bool {
        return doExecute({ shard: Command => shard.setnx(key, value) })
    }

    public func setrange(key: String, offset: Int64, value: String): Int64 {
        return doExecute({ shard: Command => shard.setrange(key, offset, value) })
    }

    public func sexpire(key: String, seconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.sexpire(key, seconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func sexpireat(key: String, unixTimeSeconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.sexpireat(key, unixTimeSeconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.sexpiretime(key, membersMembers) })
    }

    public func shutdown(nosave!: Bool = false, save!: Bool = false, now!: Bool = false, force!: Bool = false, abort!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.shutdown(nosave: nosave, save: save, now: now, force: force, abort: abort) })
    }

    public func sinter(keys: Array<String>): ArrayList<String> {
        return doExecute({ shard: Command => shard.sinter(keys) })
    }

    public func sintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecute({ shard: Command => shard.sintercard(keys, limit: limit) })
    }

    public func sinterstore(destination: String, keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.sinterstore(destination, keys) })
    }

    public func sismember(key: String, member: String): Bool {
        return doExecute({ shard: Command => shard.sismember(key, member) })
    }

    public func slaveof(host!: ?String = None, port!: ?Int64 = None, noOne!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.slaveof(host: host, port: port, noOne: noOne) })
    }

    public func slowlog(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.slowlog(args) })
    }

    public func slowlogGet(count!: ?Int64 = None): ArrayList<SlowlogEntry> {
        return doExecute({ shard: Command => shard.slowlogGet(count: count) })
    }

    public func slowlogHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.slowlogHelp() })
    }

    public func slowlogLen(): Int64 {
        return doExecute({ shard: Command => shard.slowlogLen() })
    }

    public func slowlogReset(): Bool {
        return doExecute({ shard: Command => shard.slowlogReset() })
    }

    public func smembers(key: String): HashSet<String> {
        return doExecute({ shard: Command => shard.smembers(key) })
    }

    public func smismember(key: String, members: Array<String>): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.smismember(key, members) })
    }

    public func smove(source: String, destination: String, member: String): Bool {
        return doExecute({ shard: Command => shard.smove(source, destination, member) })
    }

    public func sort(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.sort(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func sortRo(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.sortRo(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.spersist(key, membersMembers) })
    }

    public func spexpire(key: String, milliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.spexpire(key, milliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func spexpireat(key: String, unixTimeMilliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.spexpireat(key, unixTimeMilliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.spexpiretime(key, membersMembers) })
    }

    public func spop(key: String): ?String {
        return doExecute({ shard: Command => shard.spop(key) })
    }

    public func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.spttl(key, membersMembers) })
    }

    public func spublish(shardchannel: String, message: String): Int64 {
        return doExecute({ shard: Command => shard.spublish(shardchannel, message) })
    }

    public func srandmember(key: String): ?String {
        return doExecute({ shard: Command => shard.srandmember(key) })
    }

    public func srem(key: String, members: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.srem(key, members) })
    }

    public func sscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        return doExecute({ shard: Command => shard.sscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func strlen(key: String): Int64 {
        return doExecute({ shard: Command => shard.strlen(key) })
    }

    public func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.sttl(key, membersMembers) })
    }

    public func substr(key: String, start: Int64, end: Int64): ?String {
        return doExecute({ shard: Command => shard.substr(key, start, end) })
    }

    public func sunion(keys: Array<String>): ArrayList<String> {
        return doExecute({ shard: Command => shard.sunion(keys) })
    }

    public func sunioncard(keys: Array<String>, approx!: Bool = false, limit!: ?Int64 = None): Int64 {
        return doExecute({ shard: Command => shard.sunioncard(keys, approx: approx, limit: limit) })
    }

    public func sunionstore(destination: String, keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.sunionstore(destination, keys) })
    }

    public func swapdb(index1: Int64, index2: Int64): Bool {
        return doExecute({ shard: Command => shard.swapdb(index1, index2) })
    }

    public func sync(): PendingReply {
        return doExecute({ shard: Command => shard.sync() })
    }

    public func tdigestAdd(key: String, values: Array<Float64>): Int64 {
        return doExecute({ shard: Command => shard.tdigestAdd(key, values) })
    }

    public func tdigestByrank(key: String, ranks: Array<Float64>): ArrayList<Float64> {
        return doExecute({ shard: Command => shard.tdigestByrank(key, ranks) })
    }

    public func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): ArrayList<Float64> {
        return doExecute({ shard: Command => shard.tdigestByrevrank(key, reverseRanks) })
    }

    public func tdigestCdf(key: String, values: Array<Float64>): ArrayList<Float64> {
        return doExecute({ shard: Command => shard.tdigestCdf(key, values) })
    }

    public func tdigestCreate(key: String, compression!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.tdigestCreate(key, compression: compression) })
    }

    public func tdigestInfo(key: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.tdigestInfo(key) })
    }

    public func tdigestMax(key: String): Float64 {
        return doExecute({ shard: Command => shard.tdigestMax(key) })
    }

    public func tdigestMerge(destinationKey: String, sourceKeys: Array<String>, compression!: ?Int64 = None, overrideCmd!: Bool = false): Bool {
        return doExecute({ shard: Command => shard.tdigestMerge(destinationKey, sourceKeys, compression: compression, overrideCmd: overrideCmd) })
    }

    public func tdigestMin(key: String): Float64 {
        return doExecute({ shard: Command => shard.tdigestMin(key) })
    }

    public func tdigestQuantile(key: String, quantiles: Array<Float64>): ArrayList<Float64> {
        return doExecute({ shard: Command => shard.tdigestQuantile(key, quantiles) })
    }

    public func tdigestRank(key: String, values: Array<Float64>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.tdigestRank(key, values) })
    }

    public func tdigestReset(key: String): Bool {
        return doExecute({ shard: Command => shard.tdigestReset(key) })
    }

    public func tdigestRevrank(key: String, values: Array<Float64>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.tdigestRevrank(key, values) })
    }

    public func tdigestTrimmedMean(key: String, lowCutQuantile: Float64, highCutQuantile: Float64): Float64 {
        return doExecute({ shard: Command => shard.tdigestTrimmedMean(key, lowCutQuantile, highCutQuantile) })
    }

    public func time(): (Int64, Int64) {
        return doExecute({ shard: Command => shard.time() })
    }

    public func topkAdd(key: String, items: Array<String>): ArrayList<?String> {
        return doExecute({ shard: Command => shard.topkAdd(key, items) })
    }

    public func topkCount(key: String, items: Array<String>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.topkCount(key, items) })
    }

    public func topkIncrby(key: String, items: Array<(String, Int64)>): ArrayList<?String> {
        return doExecute({ shard: Command => shard.topkIncrby(key, items) })
    }

    public func topkInfo(key: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.topkInfo(key) })
    }

    public func topkList(key: String, withcount!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.topkList(key, withcount: withcount) })
    }

    public func topkQuery(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecute({ shard: Command => shard.topkQuery(key, items) })
    }

    public func topkReserve(key: String, topk: Int64, width!: ?Int64 = None, depth!: ?Int64 = None, decay!: ?Float64 = None): Bool {
        return doExecute({ shard: Command => shard.topkReserve(key, topk, width: width, depth: depth, decay: decay) })
    }

    public func touch(keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.touch(keys) })
    }

    public func trimslots(ranges: Array<(Int64, Int64)>): Bool {
        return doExecute({ shard: Command => shard.trimslots(ranges) })
    }

    public func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, onDuplicateBLOCK!: Bool = false, onDuplicateFIRST!: Bool = false, onDuplicateLAST!: Bool = false, onDuplicateMIN!: Bool = false, onDuplicateMAX!: Bool = false, onDuplicateSUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        return doExecute({ shard: Command => shard.tsAdd(key, timestamp, value, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, onDuplicateBLOCK: onDuplicateBLOCK, onDuplicateFIRST: onDuplicateFIRST, onDuplicateLAST: onDuplicateLAST, onDuplicateMIN: onDuplicateMIN, onDuplicateMAX: onDuplicateMAX, onDuplicateSUM: onDuplicateSUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsAlter(key: String, retentionPeriod!: ?Int64 = None, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Bool {
        return doExecute({ shard: Command => shard.tsAlter(key, retentionPeriod: retentionPeriod, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsCreate(key: String, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Bool {
        return doExecute({ shard: Command => shard.tsCreate(key, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsCreaterule(sourceKey: String, destKey: String, aggregationBucketDuration: Int64, aggregationAvg!: Bool = false, aggregationSum!: Bool = false, aggregationMin!: Bool = false, aggregationMax!: Bool = false, aggregationRange!: Bool = false, aggregationCount!: Bool = false, aggregationFirst!: Bool = false, aggregationLast!: Bool = false, aggregationStdP!: Bool = false, aggregationStdS!: Bool = false, aggregationVarP!: Bool = false, aggregationVarS!: Bool = false, aggregationTwa!: Bool = false, aggregationCountnan!: Bool = false, aggregationCountall!: Bool = false, alignTimestamp!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.tsCreaterule(sourceKey, destKey, aggregationBucketDuration, aggregationAvg: aggregationAvg, aggregationSum: aggregationSum, aggregationMin: aggregationMin, aggregationMax: aggregationMax, aggregationRange: aggregationRange, aggregationCount: aggregationCount, aggregationFirst: aggregationFirst, aggregationLast: aggregationLast, aggregationStdP: aggregationStdP, aggregationStdS: aggregationStdS, aggregationVarP: aggregationVarP, aggregationVarS: aggregationVarS, aggregationTwa: aggregationTwa, aggregationCountnan: aggregationCountnan, aggregationCountall: aggregationCountall, alignTimestamp: alignTimestamp) })
    }

    public func tsDecrby(key: String, subtrahend: Float64, timestamp!: ?String = None, retentionPeriod!: ?Int64 = None, encodingCompressed!: Bool = false, encodingUncompressed!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        return doExecute({ shard: Command => shard.tsDecrby(key, subtrahend, timestamp: timestamp, retentionPeriod: retentionPeriod, encodingCompressed: encodingCompressed, encodingUncompressed: encodingUncompressed, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64 {
        return doExecute({ shard: Command => shard.tsDel(key, fromTimestamp, toTimestamp) })
    }

    public func tsDeleterule(sourceKey: String, destKey: String): Bool {
        return doExecute({ shard: Command => shard.tsDeleterule(sourceKey, destKey) })
    }

    public func tsGet(key: String, latest!: Bool = false): ?TsSample {
        return doExecute({ shard: Command => shard.tsGet(key, latest: latest) })
    }

    public func tsIncrby(key: String, addend: Float64, timestamp!: ?String = None, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        return doExecute({ shard: Command => shard.tsIncrby(key, addend, timestamp: timestamp, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsInfo(key: String, debug!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.tsInfo(key, debug: debug) })
    }

    public func tsMadd(ktvs: Array<(String, String, Float64)>): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.tsMadd(ktvs) })
    }

    public func tsMget(filterExprs: Array<String>, latest!: Bool = false, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], filterToken!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.tsMget(filterExprs, latest: latest, withlabels: withlabels, selectedLabelsLabels: selectedLabelsLabels, filterToken: filterToken) })
    }

    public func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool = false, filterByTsTimestamps!: Array<String> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aggregationAggregators!: ?String = None, aggregationBucketDuration!: ?Int64 = None, aggregationMid!: Bool = false, aggregationStart!: Bool = false, aggregationEnd!: Bool = false, aggregation!: Bool = false, aggregation2!: Bool = false, aggregation3!: Bool = false, aggregationEMPTY!: Bool = false, groupbyLabel!: ?String = None, groupbyREDUCE!: Bool = false, groupbyAvg!: Bool = false, groupbySum!: Bool = false, groupbyMin!: Bool = false, groupbyMax!: Bool = false, groupbyRange!: Bool = false, groupbyCount!: Bool = false, groupbyFirst!: Bool = false, groupbyLast!: Bool = false, groupbyStdP!: Bool = false, groupbyStdS!: Bool = false, groupbyVarP!: Bool = false, groupbyVarS!: Bool = false, groupbyTwa!: Bool = false, groupbyCountnan!: Bool = false, groupbyCountall!: Bool = false, excludeempty!: Bool = false): ArrayList<TsSample> {
        return doExecute({ shard: Command => shard.tsMrange(fromTimestamp, toTimestamp, filterExprs, latest: latest, filterByTsTimestamps: filterByTsTimestamps, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, withlabels: withlabels, selectedLabelsLabels: selectedLabelsLabels, count: count, alignment: alignment, aggregationAggregators: aggregationAggregators, aggregationBucketDuration: aggregationBucketDuration, aggregationMid: aggregationMid, aggregationStart: aggregationStart, aggregationEnd: aggregationEnd, aggregation: aggregation, aggregation2: aggregation2, aggregation3: aggregation3, aggregationEMPTY: aggregationEMPTY, groupbyLabel: groupbyLabel, groupbyREDUCE: groupbyREDUCE, groupbyAvg: groupbyAvg, groupbySum: groupbySum, groupbyMin: groupbyMin, groupbyMax: groupbyMax, groupbyRange: groupbyRange, groupbyCount: groupbyCount, groupbyFirst: groupbyFirst, groupbyLast: groupbyLast, groupbyStdP: groupbyStdP, groupbyStdS: groupbyStdS, groupbyVarP: groupbyVarP, groupbyVarS: groupbyVarS, groupbyTwa: groupbyTwa, groupbyCountnan: groupbyCountnan, groupbyCountall: groupbyCountall, excludeempty: excludeempty) })
    }

    public func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool = false, filterByTsTimestamps!: Array<String> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aggregationAggregators!: ?String = None, aggregationBucketDuration!: ?Int64 = None, aggregationMid!: Bool = false, aggregationStart!: Bool = false, aggregationEnd!: Bool = false, aggregation!: Bool = false, aggregation2!: Bool = false, aggregation3!: Bool = false, aggregationEMPTY!: Bool = false, groupbyLabel!: ?String = None, groupbyREDUCE!: Bool = false, groupbyAvg!: Bool = false, groupbySum!: Bool = false, groupbyMin!: Bool = false, groupbyMax!: Bool = false, groupbyRange!: Bool = false, groupbyCount!: Bool = false, groupbyFirst!: Bool = false, groupbyLast!: Bool = false, groupbyStdP!: Bool = false, groupbyStdS!: Bool = false, groupbyVarP!: Bool = false, groupbyVarS!: Bool = false, groupbyTwa!: Bool = false, groupbyCountnan!: Bool = false, groupbyCountall!: Bool = false, excludeempty!: Bool = false): ArrayList<TsSample> {
        return doExecute({ shard: Command => shard.tsMrevrange(fromTimestamp, toTimestamp, filterExprs, latest: latest, filterByTsTimestamps: filterByTsTimestamps, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, withlabels: withlabels, selectedLabelsLabels: selectedLabelsLabels, count: count, alignment: alignment, aggregationAggregators: aggregationAggregators, aggregationBucketDuration: aggregationBucketDuration, aggregationMid: aggregationMid, aggregationStart: aggregationStart, aggregationEnd: aggregationEnd, aggregation: aggregation, aggregation2: aggregation2, aggregation3: aggregation3, aggregationEMPTY: aggregationEMPTY, groupbyLabel: groupbyLabel, groupbyREDUCE: groupbyREDUCE, groupbyAvg: groupbyAvg, groupbySum: groupbySum, groupbyMin: groupbyMin, groupbyMax: groupbyMax, groupbyRange: groupbyRange, groupbyCount: groupbyCount, groupbyFirst: groupbyFirst, groupbyLast: groupbyLast, groupbyStdP: groupbyStdP, groupbyStdS: groupbyStdS, groupbyVarP: groupbyVarP, groupbyVarS: groupbyVarS, groupbyTwa: groupbyTwa, groupbyCountnan: groupbyCountnan, groupbyCountall: groupbyCountall, excludeempty: excludeempty) })
    }

    public func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.tsNrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        return doExecute({ shard: Command => shard.tsNrevrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsQueryindex(filterExprs: Array<String>): ArrayList<String> {
        return doExecute({ shard: Command => shard.tsQueryindex(filterExprs) })
    }

    public func tsQuerylabels(labels!: Bool = false, valuesLabel!: ?String = None, filterExprs!: Array<String> = []): ArrayList<String> {
        return doExecute({ shard: Command => shard.tsQuerylabels(labels: labels, valuesLabel: valuesLabel, filterExprs: filterExprs) })
    }

    public func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        return doExecute({ shard: Command => shard.tsRange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64 = None, minCount!: ?Int64 = None, maxCount!: ?Int64 = None): PendingReply {
        return doExecute({ shard: Command => shard.tsRead(key, timestamp, blockMilliseconds: blockMilliseconds, minCount: minCount, maxCount: maxCount) })
    }

    public func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        return doExecute({ shard: Command => shard.tsRevrange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func ttl(key: String): Int64 {
        return doExecute({ shard: Command => shard.ttl(key) })
    }

    public func typeCmd(key: String): String {
        return doExecute({ shard: Command => shard.typeCmd(key) })
    }

    public func unlink(keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.unlink(keys) })
    }

    public func unwatch(): Bool {
        return doExecute({ shard: Command => shard.unwatch() })
    }

    public func vadd(key: String, vector: String, element: String, reduceDim!: ?Int64 = None, fp32!: Bool = false, values!: Bool = false, cas!: Bool = false, noquant!: Bool = false, bin!: Bool = false, q8!: Bool = false, efBuildExplorationFactor!: ?Int64 = None, setattrAttributes!: ?String = None, numlinks!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.vadd(key, vector, element, reduceDim: reduceDim, fp32: fp32, values: values, cas: cas, noquant: noquant, bin: bin, q8: q8, efBuildExplorationFactor: efBuildExplorationFactor, setattrAttributes: setattrAttributes, numlinks: numlinks) })
    }

    public func vcard(key: String): Int64 {
        return doExecute({ shard: Command => shard.vcard(key) })
    }

    public func vdim(key: String): Int64 {
        return doExecute({ shard: Command => shard.vdim(key) })
    }

    public func vemb(key: String, element: String): ArrayList<Float64> {
        return doExecute({ shard: Command => shard.vemb(key, element) })
    }

    public func vgetattr(key: String, element: String): ?String {
        return doExecute({ shard: Command => shard.vgetattr(key, element) })
    }

    public func vinfo(key: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.vinfo(key) })
    }

    public func vismember(key: String, element: String): Bool {
        return doExecute({ shard: Command => shard.vismember(key, element) })
    }

    public func vlinks(key: String, element: String): ArrayList<ArrayList<String>> {
        return doExecute({ shard: Command => shard.vlinks(key, element) })
    }

    public func vrandmember(key: String): ?String {
        return doExecute({ shard: Command => shard.vrandmember(key) })
    }

    public func vrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<String> {
        return doExecute({ shard: Command => shard.vrange(key, start, end, count: count) })
    }

    public func vrem(key: String, element: String): Bool {
        return doExecute({ shard: Command => shard.vrem(key, element) })
    }

    public func vsetattr(key: String, element: String, json: String): Bool {
        return doExecute({ shard: Command => shard.vsetattr(key, element, json) })
    }

    public func vsim(key: String, vectorOrElement: String, ele!: Bool = false, fp32!: Bool = false, values!: Bool = false, count!: ?Int64 = None, epsilonMaxDistance!: ?Float64 = None, efSearchExplorationFactor!: ?Int64 = None, filterExpression!: ?String = None, maxFilteringEffort!: ?Int64 = None, truth!: Bool = false, nothread!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.vsim(key, vectorOrElement, ele: ele, fp32: fp32, values: values, count: count, epsilonMaxDistance: epsilonMaxDistance, efSearchExplorationFactor: efSearchExplorationFactor, filterExpression: filterExpression, maxFilteringEffort: maxFilteringEffort, truth: truth, nothread: nothread) })
    }

    public func wait(numreplicas: Int64, timeout: Duration): Int64 {
        return doExecute({ shard: Command => shard.wait(numreplicas, timeout) })
    }

    public func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.waitaof(numlocal, numreplicas, timeout) })
    }

    public func watch(keys: Array<String>): Bool {
        return doExecute({ shard: Command => shard.watch(keys) })
    }

    public func xack(key: String, group: String, ids: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.xack(key, group, ids) })
    }

    public func xackdel(key: String, group: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.xackdel(key, group, idsIds, keepref: keepref, delref: delref, acked: acked) })
    }

    public func xadd(key: String, fields: Array<(String, String)>, nomkstream!: Bool = false, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false, idmpautoPid!: ?String = None, idmpPid!: ?String = None, idmpIid!: ?String = None, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, threshold!: ?String = None, limitCount!: ?Int64 = None, autoId!: Bool = false, id!: ?String = None): ?String {
        return doExecute({ shard: Command => shard.xadd(key, fields, nomkstream: nomkstream, keepref: keepref, delref: delref, acked: acked, idmpautoPid: idmpautoPid, idmpPid: idmpPid, idmpIid: idmpIid, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, threshold: threshold, limitCount: limitCount, autoId: autoId, id: id) })
    }

    public func xautoclaim(key: String, group: String, consumer: String, minIdleTime: Int64, start: String, count!: ?Int64 = None): AutoClaimResult {
        return doExecute({ shard: Command => shard.xautoclaim(key, group, consumer, minIdleTime, start, count: count) })
    }

    public func xcfgset(key: String, idmpDuration!: ?Int64 = None, idmpMaxsize!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.xcfgset(key, idmpDuration: idmpDuration, idmpMaxsize: idmpMaxsize) })
    }

    public func xclaim(key: String, group: String, consumer: String, minIdleTime: Int64, ids: Array<String>, idleMs!: ?Int64 = None, timeUnixTimeMilliseconds!: ?Int64 = None, retrycountCount!: ?Int64 = None, force!: Bool = false, lastid!: ?String = None): ArrayList<StreamEntry> {
        return doExecute({ shard: Command => shard.xclaim(key, group, consumer, minIdleTime, ids, idleMs: idleMs, timeUnixTimeMilliseconds: timeUnixTimeMilliseconds, retrycountCount: retrycountCount, force: force, lastid: lastid) })
    }

    public func xdel(key: String, ids: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.xdel(key, ids) })
    }

    public func xdelex(key: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.xdelex(key, idsIds, keepref: keepref, delref: delref, acked: acked) })
    }

    public func xgroup(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.xgroup(args) })
    }

    public func xgroupCreate(key: String, group: String, id!: ?String = None, newId!: Bool = false, mkstream!: Bool = false, entriesread!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.xgroupCreate(key, group, id: id, newId: newId, mkstream: mkstream, entriesread: entriesread) })
    }

    public func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64 {
        return doExecute({ shard: Command => shard.xgroupCreateconsumer(key, group, consumer) })
    }

    public func xgroupDelconsumer(key: String, group: String, consumer: String): Int64 {
        return doExecute({ shard: Command => shard.xgroupDelconsumer(key, group, consumer) })
    }

    public func xgroupDestroy(key: String, group: String): Bool {
        return doExecute({ shard: Command => shard.xgroupDestroy(key, group) })
    }

    public func xgroupHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.xgroupHelp() })
    }

    public func xgroupSetid(key: String, group: String, id!: ?String = None, newId!: Bool = false, entriesread!: ?Int64 = None): Bool {
        return doExecute({ shard: Command => shard.xgroupSetid(key, group, id: id, newId: newId, entriesread: entriesread) })
    }

    public func xidmprecord(key: String, pid: String, iid: String, streamId: String): Bool {
        return doExecute({ shard: Command => shard.xidmprecord(key, pid, iid, streamId) })
    }

    public func xinfo(args: Array<String>): PendingReply {
        return doExecute({ shard: Command => shard.xinfo(args) })
    }

    public func xinfoConsumers(key: String, group: String): ArrayList<HashMap<String, String>> {
        return doExecute({ shard: Command => shard.xinfoConsumers(key, group) })
    }

    public func xinfoGroups(key: String): ArrayList<HashMap<String, String>> {
        return doExecute({ shard: Command => shard.xinfoGroups(key) })
    }

    public func xinfoHelp(): ArrayList<String> {
        return doExecute({ shard: Command => shard.xinfoHelp() })
    }

    public func xinfoStream(key: String, fullCount!: ?Int64 = None): StreamInfo {
        return doExecute({ shard: Command => shard.xinfoStream(key, fullCount: fullCount) })
    }

    public func xlen(key: String): Int64 {
        return doExecute({ shard: Command => shard.xlen(key) })
    }

    public func xnack(key: String, group: String, idsIds: Array<String>, silent!: Bool = false, fail!: Bool = false, fatal!: Bool = false, retrycountCount!: ?Int64 = None, force!: Bool = false): ArrayList<Int64> {
        return doExecute({ shard: Command => shard.xnack(key, group, idsIds, silent: silent, fail: fail, fatal: fatal, retrycountCount: retrycountCount, force: force) })
    }

    public func xpending(key: String, group: String, idleMinIdleTime!: ?Int64 = None, start!: ?String = None, end!: ?String = None, count!: ?Int64 = None, consumer!: ?String = None): XPendingResult {
        return doExecute({ shard: Command => shard.xpending(key, group, idleMinIdleTime: idleMinIdleTime, start: start, end: end, count: count, consumer: consumer) })
    }

    public func xrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        return doExecute({ shard: Command => shard.xrange(key, start, end, count: count) })
    }

    public func xread(streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None): ?ArrayList<StreamRead> {
        return doExecute({ shard: Command => shard.xread(streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds) })
    }

    public func xreadgroup(group: String, groupConsumer: String, streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None, claimMinIdleTime!: ?Int64 = None, noack!: Bool = false): ?ArrayList<StreamRead> {
        return doExecute({ shard: Command => shard.xreadgroup(group, groupConsumer, streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds, claimMinIdleTime: claimMinIdleTime, noack: noack) })
    }

    public func xrevrange(key: String, end: String, start: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        return doExecute({ shard: Command => shard.xrevrange(key, end, start, count: count) })
    }

    public func xsetid(key: String, lastId: String, entriesAdded!: ?Int64 = None, maxDeletedId!: ?String = None): Bool {
        return doExecute({ shard: Command => shard.xsetid(key, lastId, entriesAdded: entriesAdded, maxDeletedId: maxDeletedId) })
    }

    public func xtrim(key: String, threshold: String, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, limitCount!: ?Int64 = None, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.xtrim(key, threshold, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, limitCount: limitCount, keepref: keepref, delref: delref, acked: acked) })
    }

    public func zadd(key: String, scores: Array<(Float64, String)>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false, change!: Bool = false, increment!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.zadd(key, scores, nx: nx, xx: xx, gt: gt, lt: lt, change: change, increment: increment) })
    }

    public func zcard(key: String): Int64 {
        return doExecute({ shard: Command => shard.zcard(key) })
    }

    public func zcount(key: String, min: Float64, max: Float64): Int64 {
        return doExecute({ shard: Command => shard.zcount(key, min, max) })
    }

    public func zdiff(keys: Array<String>, withscores!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.zdiff(keys, withscores: withscores) })
    }

    public func zdiffstore(destination: String, keys: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.zdiffstore(destination, keys) })
    }

    public func zincrby(key: String, increment: Float64, member: String): Float64 {
        return doExecute({ shard: Command => shard.zincrby(key, increment, member) })
    }

    public func zinter(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.zinter(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores) })
    }

    public func zintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecute({ shard: Command => shard.zintercard(keys, limit: limit) })
    }

    public func zinterstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.zinterstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count) })
    }

    public func zlexcount(key: String, min: String, max: String): Int64 {
        return doExecute({ shard: Command => shard.zlexcount(key, min, max) })
    }

    public func zmove(source: String, destination: String, min!: Bool = false, max!: Bool = false, byscoreScoreMin!: ?Float64 = None, byscoreScoreMax!: ?Float64 = None, count!: ?Int64 = None): ?String {
        return doExecute({ shard: Command => shard.zmove(source, destination, min: min, max: max, byscoreScoreMin: byscoreScoreMin, byscoreScoreMax: byscoreScoreMax, count: count) })
    }

    public func zmovemember(source: String, destination: String, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false): ArrayList<?String> {
        return doExecute({ shard: Command => shard.zmovemember(source, destination, membersMembers, nx: nx, xx: xx) })
    }

    public func zmpop(keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        return doExecute({ shard: Command => shard.zmpop(keys, min: min, max: max, count: count) })
    }

    public func zmscore(key: String, members: Array<String>): ArrayList<?Float64> {
        return doExecute({ shard: Command => shard.zmscore(key, members) })
    }

    public func zpopmax(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecute({ shard: Command => shard.zpopmax(key, count: count) })
    }

    public func zpopmin(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecute({ shard: Command => shard.zpopmin(key, count: count) })
    }

    public func zrandmember(key: String): ?String {
        return doExecute({ shard: Command => shard.zrandmember(key) })
    }

    public func zrange(key: String, start: String, stop: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, withscores!: Bool = false): ArrayList<(String, Float64)> {
        return doExecute({ shard: Command => shard.zrange(key, start, stop, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount, withscores: withscores) })
    }

    public func zrangebylex(key: String, min: String, max: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        return doExecute({ shard: Command => shard.zrangebylex(key, min, max, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrangebyscore(key: String, min: Float64, max: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecute({ shard: Command => shard.zrangebyscore(key, min, max, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrangestore(dst: String, src: String, min: String, max: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): Int64 {
        return doExecute({ shard: Command => shard.zrangestore(dst, src, min, max, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrank(key: String, member: String): ?Int64 {
        return doExecute({ shard: Command => shard.zrank(key, member) })
    }

    public func zrem(key: String, members: Array<String>): Int64 {
        return doExecute({ shard: Command => shard.zrem(key, members) })
    }

    public func zremrangebylex(key: String, min: String, max: String): Int64 {
        return doExecute({ shard: Command => shard.zremrangebylex(key, min, max) })
    }

    public func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64 {
        return doExecute({ shard: Command => shard.zremrangebyrank(key, start, stop) })
    }

    public func zremrangebyscore(key: String, min: Float64, max: Float64): Int64 {
        return doExecute({ shard: Command => shard.zremrangebyscore(key, min, max) })
    }

    public func zrevrange(key: String, start: Int64, stop: Int64, withscores!: Bool = false): ArrayList<(String, Float64)> {
        return doExecute({ shard: Command => shard.zrevrange(key, start, stop, withscores: withscores) })
    }

    public func zrevrangebylex(key: String, max: String, min: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        return doExecute({ shard: Command => shard.zrevrangebylex(key, max, min, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrevrangebyscore(key: String, max: Float64, min: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecute({ shard: Command => shard.zrevrangebyscore(key, max, min, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrevrank(key: String, member: String): ?Int64 {
        return doExecute({ shard: Command => shard.zrevrank(key, member) })
    }

    public func zscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, Float64)>) {
        return doExecute({ shard: Command => shard.zscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func zscore(key: String, member: String): ?Float64 {
        return doExecute({ shard: Command => shard.zscore(key, member) })
    }

    public func zunion(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        return doExecute({ shard: Command => shard.zunion(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores) })
    }

    public func zunionstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.zunionstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count) })
    }

    public func ftConfigGetLegacy(option: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.ftConfigGetLegacy(option) })
    }

    public func ftConfigHelpLegacy(option: String): HashMap<String, String> {
        return doExecute({ shard: Command => shard.ftConfigHelpLegacy(option) })
    }

    public func ftConfigSetLegacy(option: String, value: String): Bool {
        return doExecute({ shard: Command => shard.ftConfigSetLegacy(option, value) })
    }

    public func sortStore(key: String, destination: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): Int64 {
        return doExecute({ shard: Command => shard.sortStore(key, destination, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func georadiusWithDetail(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<GeoResult> {
        return doExecute({ shard: Command => shard.georadiusWithDetail(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func geosearchWithDetail(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<GeoResult> {
        return doExecute({ shard: Command => shard.geosearchWithDetail(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any) })
    }

    public func hrandfieldOne(key: String): ?String {
        return doExecute({ shard: Command => shard.hrandfieldOne(key) })
    }

    public func srandmemberOne(key: String): ?String {
        return doExecute({ shard: Command => shard.srandmemberOne(key) })
    }

    public func zrandmemberOne(key: String): ?String {
        return doExecute({ shard: Command => shard.zrandmemberOne(key) })
    }

    public func lpopCount(key: String, count: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.lpopCount(key, count) })
    }

    public func rpopCount(key: String, count: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.rpopCount(key, count) })
    }

    public func spopCount(key: String, count: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.spopCount(key, count) })
    }

    public func srandmemberCount(key: String, count: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.srandmemberCount(key, count) })
    }

    public func hrandfieldCount(key: String, count: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.hrandfieldCount(key, count) })
    }

    public func zrandmemberCount(key: String, count: Int64): ArrayList<String> {
        return doExecute({ shard: Command => shard.zrandmemberCount(key, count) })
    }

    public func zrankWithScore(key: String, member: String): ?(Int64, Float64) {
        return doExecute({ shard: Command => shard.zrankWithScore(key, member) })
    }

    public func zrevrankWithScore(key: String, member: String): ?(Int64, Float64) {
        return doExecute({ shard: Command => shard.zrevrankWithScore(key, member) })
    }

    public func bitfieldOps(key: String, ops: Array<BitfieldOp>): ArrayList<?Int64> {
        return doExecute({ shard: Command => shard.bitfieldOps(key, ops) })
    }

}
