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
package fountain::f_redis.pool

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*



import fountain::f_redis.command.*
import fountain::f_redis.client.SingleClient
import fountain::f_redis.exception.RedisErrorException

extend MasterSlavePool <: Command {
    /** 借 active 节点执行；成功归还、失败按判活归还。 */
    private func doExecuteMaster<T>(body: (SingleClient) -> T): T {
        let (node, client) = borrow()
        try {
            let r = body(client)
            release(node, client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(node, client)
            throw e
        }
    }

    /** 阻塞命令：走独立阻塞池借还（不占普通池连接）。 */
    private func doExecuteBlocking<T>(body: (SingleClient) -> T): T {
        let (node, client) = borrowBlocking()
        try {
            let r = body(client)
            releaseBlocking(node, client)
            return r
        } catch (e: Exception) {
            releaseBlockingAfterFailure(node, client)
            throw e
        }
    }

    public func acl(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.acl(args) })
    }

    public func aclCat(category!: ?String = None): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.aclCat(category: category) })
    }

    public func aclDeluser(usernames: Array<String>): Int64 {
        return doExecuteMaster({ c: SingleClient => c.aclDeluser(usernames) })
    }

    public func aclDryrun(username: String, command: String, args!: Array<String> = []): String {
        return doExecuteMaster({ c: SingleClient => c.aclDryrun(username, command, args: args) })
    }

    public func aclGenpass(bits!: ?Int64 = None): String {
        return doExecuteMaster({ c: SingleClient => c.aclGenpass(bits: bits) })
    }

    public func aclGetuser(username: String): ?AclUser {
        return doExecuteMaster({ c: SingleClient => c.aclGetuser(username) })
    }

    public func aclHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.aclHelp() })
    }

    public func aclList(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.aclList() })
    }

    public func aclLoad(): Bool {
        return doExecuteMaster({ c: SingleClient => c.aclLoad() })
    }

    public func aclLog(count!: ?Int64 = None, reset!: Bool = false): ArrayList<HashMap<String, String>> {
        return doExecuteMaster({ c: SingleClient => c.aclLog(count: count, reset: reset) })
    }

    public func aclSave(): Bool {
        return doExecuteMaster({ c: SingleClient => c.aclSave() })
    }

    public func aclSetuser(username: String, rules!: Array<String> = []): Bool {
        return doExecuteMaster({ c: SingleClient => c.aclSetuser(username, rules: rules) })
    }

    public func aclUsers(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.aclUsers() })
    }

    public func aclWhoami(): String {
        return doExecuteMaster({ c: SingleClient => c.aclWhoami() })
    }

    public func append(key: String, value: String): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.append(key, value) })
        markWriteKey(key)
        return __r
    }

    public func arcount(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.arcount(key) })
    }

    public func ardel(key: String, indexs: Array<Int64>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.ardel(key, indexs) })
        markWriteKey(key)
        return __r
    }

    public func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.ardelrange(key, starts) })
        markWriteKey(key)
        return __r
    }

    public func arget(key: String, index: Int64): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.arget(key, index) })
    }

    public func argetrange(key: String, start: Int64, end: Int64): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.argetrange(key, start, end) })
    }

    public func argrep(key: String, start: String, end: String, exactString!: ?String = None, matchCmdString!: ?String = None, globPattern!: ?String = None, rePattern!: ?String = None, and!: Bool = false, or!: Bool = false, limit!: ?Int64 = None, withvalues!: Bool = false, nocase!: Bool = false): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.argrep(key, start, end, exactString: exactString, matchCmdString: matchCmdString, globPattern: globPattern, rePattern: rePattern, and: and, or: or, limit: limit, withvalues: withvalues, nocase: nocase) })
    }

    public func arinfo(key: String, full!: Bool = false): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.arinfo(key, full: full) })
    }

    public func arinsert(key: String, values: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.arinsert(key, values) })
        markWriteKey(key)
        return __r
    }

    public func arlastitems(key: String, count: Int64, rev!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.arlastitems(key, count, rev: rev) })
    }

    public func arlen(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.arlen(key) })
    }

    public func armget(key: String, indexs: Array<Int64>): ArrayList<?String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.armget(key, indexs) })
    }

    public func armset(key: String, indexs: Array<(Int64, String)>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.armset(key, indexs) })
        markWriteKey(key)
        return __r
    }

    public func arnext(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.arnext(key) })
    }

    public func arop(key: String, start: Int64, end: Int64, sum!: Bool = false, min!: Bool = false, max!: Bool = false, and!: Bool = false, or!: Bool = false, xor!: Bool = false, matchCmdValue!: ?String = None, used!: Bool = false): PendingReply {
        return doExecuteRead(Some(key), { c: SingleClient => c.arop(key, start, end, sum: sum, min: min, max: max, and: and, or: or, xor: xor, matchCmdValue: matchCmdValue, used: used) })
    }

    public func arring(key: String, size: Int64, values: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.arring(key, size, values) })
        markWriteKey(key)
        return __r
    }

    public func arscan(key: String, start: Int64, end: Int64, limit!: ?Int64 = None): (Int64, ArrayList<String>) {
        return doExecuteRead(Some(key), { c: SingleClient => c.arscan(key, start, end, limit: limit) })
    }

    public func arseek(key: String, index: Int64): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.arseek(key, index) })
        markWriteKey(key)
        return __r
    }

    public func arset(key: String, index: Int64, values: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.arset(key, index, values) })
        markWriteKey(key)
        return __r
    }

    public func asking(): Bool {
        throw RedisErrorException("ASKING is a connection-stateful command and cannot run on a shared pool")
    }

    public func auth(password: String, username!: ?String = None): Bool {
        throw RedisErrorException("AUTH is a connection-stateful command and cannot run on a shared pool")
    }

    public func backup(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.backup(args) })
    }

    public func backupAbort(): Bool {
        return doExecuteMaster({ c: SingleClient => c.backupAbort() })
    }

    public func backupCleanup(): Bool {
        return doExecuteMaster({ c: SingleClient => c.backupCleanup() })
    }

    public func backupHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.backupHelp() })
    }

    public func backupList(): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.backupList() })
    }

    public func backupSeal(): Bool {
        return doExecuteMaster({ c: SingleClient => c.backupSeal() })
    }

    public func backupStart(): Bool {
        return doExecuteMaster({ c: SingleClient => c.backupStart() })
    }

    public func backupStatus(): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.backupStatus() })
    }

    public func bfAdd(key: String, item: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.bfAdd(key, item) })
        markWriteKey(key)
        return __r
    }

    public func bfCard(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.bfCard(key) })
    }

    public func bfDebug(key: String): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.bfDebug(key) })
    }

    public func bfExists(key: String, item: String): Bool {
        return doExecuteRead(Some(key), { c: SingleClient => c.bfExists(key, item) })
    }

    public func bfInfo(key: String, capacityCapcaity!: Bool = false, size!: Bool = false, filters!: Bool = false, items!: Bool = false, expansion!: Bool = false): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.bfInfo(key, capacityCapcaity: capacityCapcaity, size: size, filters: filters, items: items, expansion: expansion) })
    }

    public func bfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, error!: ?Float64 = None, expansion!: ?Int64 = None, nocreate!: Bool = false, nonscaling!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let __r = doExecuteMaster({ c: SingleClient => c.bfInsert(key, items2, capacity: capacity, error: error, expansion: expansion, nocreate: nocreate, nonscaling: nonscaling, items: items) })
        markWriteKey(key)
        return __r
    }

    public func bfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.bfLoadchunk(key, iterator, data) })
        markWriteKey(key)
        return __r
    }

    public func bfMadd(key: String, items: Array<String>): ArrayList<Bool> {
        let __r = doExecuteMaster({ c: SingleClient => c.bfMadd(key, items) })
        markWriteKey(key)
        return __r
    }

    public func bfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecuteRead(Some(key), { c: SingleClient => c.bfMexists(key, items) })
    }

    public func bfReserve(key: String, errorRate: Float64, capacity: Int64, expansion!: ?Int64 = None, nonscaling!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.bfReserve(key, errorRate, capacity, expansion: expansion, nonscaling: nonscaling) })
        markWriteKey(key)
        return __r
    }

    public func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        return doExecuteRead(Some(key), { c: SingleClient => c.bfScandump(key, iterator) })
    }

    public func bgrewriteaof(): Bool {
        return doExecuteMaster({ c: SingleClient => c.bgrewriteaof() })
    }

    public func bgsave(schedule!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.bgsave(schedule: schedule) })
    }

    public func bitconvert(key: String): PendingReply {
        let __r = doExecuteMaster({ c: SingleClient => c.bitconvert(key) })
        markWriteKey(key)
        return __r
    }

    public func bitcount(key: String, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit!: Bool = false): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.bitcount(key, start: start, end: end, byte: byte, bit: bit) })
    }

    public func bitfield(key: String, getEncoding!: ?String = None, getOffset!: ?Int64 = None, wrap!: Bool = false, sat!: Bool = false, fail!: Bool = false, setEncoding!: ?String = None, setOffset!: ?Int64 = None, setValue!: ?Int64 = None, incrbyEncoding!: ?String = None, incrbyOffset!: ?Int64 = None, incrbyIncrement!: ?Int64 = None): ArrayList<?Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.bitfield(key, getEncoding: getEncoding, getOffset: getOffset, wrap: wrap, sat: sat, fail: fail, setEncoding: setEncoding, setOffset: setOffset, setValue: setValue, incrbyEncoding: incrbyEncoding, incrbyOffset: incrbyOffset, incrbyIncrement: incrbyIncrement) })
        markWriteKey(key)
        return __r
    }

    public func bitfieldRo(key: String, encodings!: Array<(String, Int64)> = []): ArrayList<?Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.bitfieldRo(key, encodings: encodings) })
    }

    public func bitop(destkey: String, keys: Array<String>, and!: Bool = false, or!: Bool = false, xor!: Bool = false, not!: Bool = false, diff!: Bool = false, diff1!: Bool = false, andor!: Bool = false, one!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.bitop(destkey, keys, and: and, or: or, xor: xor, not: not, diff: diff, diff1: diff1, andor: andor, one: one) })
        markWriteKey(destkey)
        return __r
    }

    public func bitpos(key: String, bit: Int64, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit2!: Bool = false): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.bitpos(key, bit, start: start, end: end, byte: byte, bit2: bit2) })
    }

    public func bitrangeintarray(key: String, start: Int64, end: Int64, byte!: Bool = false, bit!: Bool = false, limitCount!: ?Int64 = None, zeros!: Bool = false): PendingReply {
        return doExecuteRead(Some(key), { c: SingleClient => c.bitrangeintarray(key, start, end, byte: byte, bit: bit, limitCount: limitCount, zeros: zeros) })
    }

    public func bitroarop(op: String, destkey: String, keys: Array<String>): PendingReply {
        let __r = doExecuteMaster({ c: SingleClient => c.bitroarop(op, destkey, keys) })
        markWriteKey(destkey)
        return __r
    }

    public func bless(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.bless(args) })
    }

    public func blessClear(key: String, noEvict!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.blessClear(key, noEvict: noEvict) })
        markWriteKey(key)
        return __r
    }

    public func blessGet(key: String): String {
        return doExecuteMaster({ c: SingleClient => c.blessGet(key) })
    }

    public func blessScan(cursor: Int64, noEvict!: Bool = false, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        return doExecuteMaster({ c: SingleClient => c.blessScan(cursor, noEvict: noEvict, count: count) })
    }

    public func blessSet(key: String, noEvict!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.blessSet(key, noEvict: noEvict) })
        markWriteKey(key)
        return __r
    }

    public func blmove(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let __r = doExecuteBlocking({ c: SingleClient => c.blmove(source, destination, timeout, left: left, right: right, left2: left2, right2: right2) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func blmovem(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let __r = doExecuteBlocking({ c: SingleClient => c.blmovem(source, destination, timeout, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func blmpop(timeout: Duration, keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        let __r = doExecuteBlocking({ c: SingleClient => c.blmpop(timeout, keys, left: left, right: right, count: count) })
        markWriteKeys(keys)
        return __r
    }

    public func blpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        let __r = doExecuteBlocking({ c: SingleClient => c.blpop(keys, timeout) })
        markWriteKeys(keys)
        return __r
    }

    public func brpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        let __r = doExecuteBlocking({ c: SingleClient => c.brpop(keys, timeout) })
        markWriteKeys(keys)
        return __r
    }

    public func brpoplpush(source: String, destination: String, timeout: Duration): ?String {
        let __r = doExecuteBlocking({ c: SingleClient => c.brpoplpush(source, destination, timeout) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func bzmove(source: String, destination: String, timeout: Duration, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?String {
        let __r = doExecuteBlocking({ c: SingleClient => c.bzmove(source, destination, timeout, min: min, max: max, count: count) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func bzmpop(timeout: Duration, keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        let __r = doExecuteBlocking({ c: SingleClient => c.bzmpop(timeout, keys, min: min, max: max, count: count) })
        markWriteKeys(keys)
        return __r
    }

    public func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        let __r = doExecuteBlocking({ c: SingleClient => c.bzpopmax(keys, timeout) })
        markWriteKeys(keys)
        return __r
    }

    public func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        let __r = doExecuteBlocking({ c: SingleClient => c.bzpopmin(keys, timeout) })
        markWriteKeys(keys)
        return __r
    }

    public func cfAdd(key: String, item: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.cfAdd(key, item) })
        markWriteKey(key)
        return __r
    }

    public func cfAddnx(key: String, item: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.cfAddnx(key, item) })
        markWriteKey(key)
        return __r
    }

    public func cfCompact(key: String): Bool {
        return doExecuteRead(Some(key), { c: SingleClient => c.cfCompact(key) })
    }

    public func cfCount(key: String, item: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.cfCount(key, item) })
    }

    public func cfDebug(key: String): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.cfDebug(key) })
    }

    public func cfDel(key: String, item: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.cfDel(key, item) })
        markWriteKey(key)
        return __r
    }

    public func cfExists(key: String, item: String): Bool {
        return doExecuteRead(Some(key), { c: SingleClient => c.cfExists(key, item) })
    }

    public func cfInfo(key: String): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.cfInfo(key) })
    }

    public func cfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let __r = doExecuteMaster({ c: SingleClient => c.cfInsert(key, items2, capacity: capacity, nocreate: nocreate, items: items) })
        markWriteKey(key)
        return __r
    }

    public func cfInsertnx(key: String, items2: Array<String>, capacity!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let __r = doExecuteMaster({ c: SingleClient => c.cfInsertnx(key, items2, capacity: capacity, nocreate: nocreate, items: items) })
        markWriteKey(key)
        return __r
    }

    public func cfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.cfLoadchunk(key, iterator, data) })
        markWriteKey(key)
        return __r
    }

    public func cfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecuteRead(Some(key), { c: SingleClient => c.cfMexists(key, items) })
    }

    public func cfReserve(key: String, capacity: Int64, bucketsize!: ?Int64 = None, maxiterations!: ?Int64 = None, expansion!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.cfReserve(key, capacity, bucketsize: bucketsize, maxiterations: maxiterations, expansion: expansion) })
        markWriteKey(key)
        return __r
    }

    public func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        return doExecuteRead(Some(key), { c: SingleClient => c.cfScandump(key, iterator) })
    }

    public func client(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.client(args) })
    }

    public func clientCaching(yes!: Bool = false, no!: Bool = false): Bool {
        throw RedisErrorException("CLIENT CACHING is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientGetname(): ?String {
        return doExecuteMaster({ c: SingleClient => c.clientGetname() })
    }

    public func clientGetredir(): Int64 {
        return doExecuteMaster({ c: SingleClient => c.clientGetredir() })
    }

    public func clientHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.clientHelp() })
    }

    public func clientId(): Int64 {
        return doExecuteMaster({ c: SingleClient => c.clientId() })
    }

    public func clientInfo(): String {
        return doExecuteMaster({ c: SingleClient => c.clientInfo() })
    }

    public func clientKill(oldFormat!: ?String = None, idClientId!: ?Int64 = None, normal!: Bool = false, master!: Bool = false, slave!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, username!: ?String = None, addr!: ?String = None, laddr!: ?String = None, yes!: Bool = false, no!: Bool = false, maxage!: ?Int64 = None): Int64 {
        return doExecuteMaster({ c: SingleClient => c.clientKill(oldFormat: oldFormat, idClientId: idClientId, normal: normal, master: master, slave: slave, replica: replica, pubsub: pubsub, username: username, addr: addr, laddr: laddr, yes: yes, no: no, maxage: maxage) })
    }

    public func clientList(normal!: Bool = false, master!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, idClientIds!: Array<Int64> = []): String {
        return doExecuteMaster({ c: SingleClient => c.clientList(normal: normal, master: master, replica: replica, pubsub: pubsub, idClientIds: idClientIds) })
    }

    public func clientNoEvict(on!: Bool = false, off!: Bool = false): Bool {
        throw RedisErrorException("CLIENT NO-EVICT is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientNoTouch(on!: Bool = false, off!: Bool = false): Bool {
        throw RedisErrorException("CLIENT NO-TOUCH is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientPause(timeout: Duration, write!: Bool = false, all!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.clientPause(timeout, write: write, all: all) })
    }

    public func clientReply(on!: Bool = false, off!: Bool = false, skip!: Bool = false): Bool {
        throw RedisErrorException("CLIENT REPLY is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientSetinfo(libname!: ?String = None, libver!: ?String = None): Bool {
        return doExecuteMaster({ c: SingleClient => c.clientSetinfo(libname: libname, libver: libver) })
    }

    public func clientSetname(connectionName: String): Bool {
        throw RedisErrorException("CLIENT SETNAME is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientTracking(on!: Bool = false, off!: Bool = false, redirectClientId!: ?Int64 = None, prefixs!: Array<String> = [], bcast!: Bool = false, optin!: Bool = false, optout!: Bool = false, noloop!: Bool = false): Bool {
        throw RedisErrorException("CLIENT TRACKING is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientTrackinginfo(): HashMap<String, String> {
        return doExecuteMaster({ c: SingleClient => c.clientTrackinginfo() })
    }

    public func clientUnblock(clientId: Int64, timeout!: Bool = false, error!: Bool = false): Int64 {
        return doExecuteMaster({ c: SingleClient => c.clientUnblock(clientId, timeout: timeout, error: error) })
    }

    public func clientUnpause(): Bool {
        return doExecuteMaster({ c: SingleClient => c.clientUnpause() })
    }

    public func cluster(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.cluster(args) })
    }

    public func clusterAddslots(slots: Array<Int64>): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterAddslots(slots) })
    }

    public func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterAddslotsrange(startSlots) })
    }

    public func clusterBumpepoch(): String {
        return doExecuteMaster({ c: SingleClient => c.clusterBumpepoch() })
    }

    public func clusterCountFailureReports(nodeId: String): Int64 {
        return doExecuteMaster({ c: SingleClient => c.clusterCountFailureReports(nodeId) })
    }

    public func clusterCountkeysinslot(slot: Int64): Int64 {
        return doExecuteMaster({ c: SingleClient => c.clusterCountkeysinslot(slot) })
    }

    public func clusterDelslots(slots: Array<Int64>): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterDelslots(slots) })
    }

    public func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterDelslotsrange(startSlots) })
    }

    public func clusterFailover(force!: Bool = false, takeover!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterFailover(force: force, takeover: takeover) })
    }

    public func clusterFlushslots(): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterFlushslots() })
    }

    public func clusterForget(nodeId: String): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterForget(nodeId) })
    }

    public func clusterGetkeysinslot(slot: Int64, count: Int64): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.clusterGetkeysinslot(slot, count) })
    }

    public func clusterHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.clusterHelp() })
    }

    public func clusterInfo(): String {
        return doExecuteMaster({ c: SingleClient => c.clusterInfo() })
    }

    public func clusterKeyslot(key: String): Int64 {
        return doExecuteMaster({ c: SingleClient => c.clusterKeyslot(key) })
    }

    public func clusterLinks(): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.clusterLinks() })
    }

    public func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64 = None): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterMeet(ip, port, clusterBusPort: clusterBusPort) })
    }

    public func clusterMigration(startSlots!: Array<(Int64, Int64)> = [], idTaskId!: ?String = None, all!: Bool = false, idTaskId2!: ?String = None, all2!: Bool = false): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.clusterMigration(startSlots: startSlots, idTaskId: idTaskId, all: all, idTaskId2: idTaskId2, all2: all2) })
    }

    public func clusterMyid(): String {
        return doExecuteMaster({ c: SingleClient => c.clusterMyid() })
    }

    public func clusterMyshardid(): String {
        return doExecuteMaster({ c: SingleClient => c.clusterMyshardid() })
    }

    public func clusterNodes(): String {
        return doExecuteMaster({ c: SingleClient => c.clusterNodes() })
    }

    public func clusterReplicas(nodeId: String): ArrayList<ClusterNode> {
        return doExecuteMaster({ c: SingleClient => c.clusterReplicas(nodeId) })
    }

    public func clusterReplicate(nodeId: String): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterReplicate(nodeId) })
    }

    public func clusterReset(hard!: Bool = false, soft!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterReset(hard: hard, soft: soft) })
    }

    public func clusterSaveconfig(): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterSaveconfig() })
    }

    public func clusterSetConfigEpoch(configEpoch: Int64): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterSetConfigEpoch(configEpoch) })
    }

    public func clusterSetslot(slot: Int64, importing!: ?String = None, migrating!: ?String = None, node!: ?String = None, stable!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterSetslot(slot, importing: importing, migrating: migrating, node: node, stable: stable) })
    }

    public func clusterShards(): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.clusterShards() })
    }

    public func clusterSlaves(nodeId: String): ArrayList<ClusterNode> {
        return doExecuteMaster({ c: SingleClient => c.clusterSlaves(nodeId) })
    }

    public func clusterSlotStats(slotsrangeStartSlot!: ?Int64 = None, slotsrangeEndSlot!: ?Int64 = None, orderbyMetric!: ?String = None, orderbyLimit!: ?Int64 = None, orderbyAsc!: Bool = false, orderbyDesc!: Bool = false): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.clusterSlotStats(slotsrangeStartSlot: slotsrangeStartSlot, slotsrangeEndSlot: slotsrangeEndSlot, orderbyMetric: orderbyMetric, orderbyLimit: orderbyLimit, orderbyAsc: orderbyAsc, orderbyDesc: orderbyDesc) })
    }

    public func clusterSlots(): ArrayList<ClusterSlot> {
        return doExecuteMaster({ c: SingleClient => c.clusterSlots() })
    }

    public func clusterSyncslots(syncTaskId!: ?String = None, syncStartSlots!: Array<(Int64, Int64)> = [], rdbchannelTaskId!: ?String = None, snapshotEof!: Bool = false, streamEof!: Bool = false, ackState!: ?String = None, ackOffset!: ?Int64 = None, failError!: ?String = None, confOptions!: Array<String> = [], confValues!: Array<String> = []): Bool {
        return doExecuteMaster({ c: SingleClient => c.clusterSyncslots(syncTaskId: syncTaskId, syncStartSlots: syncStartSlots, rdbchannelTaskId: rdbchannelTaskId, snapshotEof: snapshotEof, streamEof: streamEof, ackState: ackState, ackOffset: ackOffset, failError: failError, confOptions: confOptions, confValues: confValues) })
    }

    public func cmsIncrby(key: String, items: Array<(String, Int64)>): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.cmsIncrby(key, items) })
        markWriteKey(key)
        return __r
    }

    public func cmsInfo(key: String): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.cmsInfo(key) })
    }

    public func cmsInitbydim(key: String, width: Int64, depth: Int64, cellSizeSize!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.cmsInitbydim(key, width, depth, cellSizeSize: cellSizeSize) })
        markWriteKey(key)
        return __r
    }

    public func cmsInitbyprob(key: String, error: Float64, probability: Float64, cellSizeSize!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.cmsInitbyprob(key, error, probability, cellSizeSize: cellSizeSize) })
        markWriteKey(key)
        return __r
    }

    public func cmsMerge(key: String, sources: Array<String>, weightsWeights!: Array<Float64> = []): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.cmsMerge(key, sources, weightsWeights: weightsWeights) })
        markWriteKey(key)
        return __r
    }

    public func cmsQuery(key: String, items: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.cmsQuery(key, items) })
    }

    public func command(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.command(args) })
    }

    public func commandCount(): Int64 {
        return doExecuteMaster({ c: SingleClient => c.commandCount() })
    }

    public func commandDocs(commandNames!: Array<String> = []): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.commandDocs(commandNames: commandNames) })
    }

    public func commandGetkeys(command: String, args!: Array<String> = []): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.commandGetkeys(command, args: args) })
    }

    public func commandGetkeysandflags(command: String, args!: Array<String> = []): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.commandGetkeysandflags(command, args: args) })
    }

    public func commandHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.commandHelp() })
    }

    public func commandInfo(commandNames!: Array<String> = []): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.commandInfo(commandNames: commandNames) })
    }

    public func commandList(moduleName!: ?String = None, aclcatCategory!: ?String = None, pattern!: ?String = None): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.commandList(moduleName: moduleName, aclcatCategory: aclcatCategory, pattern: pattern) })
    }

    public func config(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.config(args) })
    }

    public func configGet(parameters: Array<String>): HashMap<String, String> {
        return doExecuteMaster({ c: SingleClient => c.configGet(parameters) })
    }

    public func configHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.configHelp() })
    }

    public func configResetstat(): Bool {
        return doExecuteMaster({ c: SingleClient => c.configResetstat() })
    }

    public func configRewrite(): Bool {
        return doExecuteMaster({ c: SingleClient => c.configRewrite() })
    }

    public func configSet(parameters: Array<(String, String)>): Bool {
        return doExecuteMaster({ c: SingleClient => c.configSet(parameters) })
    }

    public func copy(source: String, destination: String, dbDestinationDb!: ?Int64 = None, replace!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.copy(source, destination, dbDestinationDb: dbDestinationDb, replace: replace) })
        markWriteKey(destination)
        return __r
    }

    public func debug(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.debug(args) })
    }

    public func decr(key: String): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.decr(key) })
        markWriteKey(key)
        return __r
    }

    public func decrby(key: String, decrement: Int64): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.decrby(key, decrement) })
        markWriteKey(key)
        return __r
    }

    public func del(keys: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.del(keys) })
        markWriteKeys(keys)
        return __r
    }

    public func delex(key: String, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.delex(key, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest) })
        markWriteKey(key)
        return __r
    }

    public func digest(key: String): String {
        return doExecuteRead(Some(key), { c: SingleClient => c.digest(key) })
    }

    public func discard(): Bool {
        throw RedisErrorException("DISCARD is a connection-stateful command and cannot run on a shared pool")
    }

    public func dump(key: String): String {
        return doExecuteRead(Some(key), { c: SingleClient => c.dump(key) })
    }

    public func echo(message: String): String {
        return doExecuteMaster({ c: SingleClient => c.echo(message) })
    }

    public func eval(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteMaster({ c: SingleClient => c.eval(script, keys: keys, args: args) })
    }

    public func evalsha(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteMaster({ c: SingleClient => c.evalsha(sha1, keys: keys, args: args) })
    }

    public func evalshaRo(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteReadKeys(keys, { c: SingleClient => c.evalshaRo(sha1, keys: keys, args: args) })
    }

    public func evalRo(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteReadKeys(keys, { c: SingleClient => c.evalRo(script, keys: keys, args: args) })
    }

    public func exec(): PendingReply {
        throw RedisErrorException("EXEC is a connection-stateful command and cannot run on a shared pool")
    }

    public func exists(keys: Array<String>): Int64 {
        return doExecuteReadKeys(keys, { c: SingleClient => c.exists(keys) })
    }

    public func expire(key: String, seconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.expire(key, seconds, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func expireat(key: String, unixTimeSeconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.expireat(key, unixTimeSeconds, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func expiretime(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.expiretime(key) })
    }

    public func failover(toHost!: ?String = None, toPort!: ?Int64 = None, toForce!: Bool = false, abort!: Bool = false, timeoutMilliseconds!: ?Int64 = None): Bool {
        return doExecuteMaster({ c: SingleClient => c.failover(toHost: toHost, toPort: toPort, toForce: toForce, abort: abort, timeoutMilliseconds: timeoutMilliseconds) })
    }

    public func fcall(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteMaster({ c: SingleClient => c.fcall(function, keys: keys, args: args) })
    }

    public func fcallRo(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteReadKeys(keys, { c: SingleClient => c.fcallRo(function, keys: keys, args: args) })
    }

    public func flushdb(async!: Bool = false, sync!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.flushdb(async: async, sync: sync) })
        return __r
    }

    public func ftAggregate(index: String, query: String, verbatim!: Bool = false, counts!: Array<(String, String)> = [], timeout!: ?Duration = None, loadall!: Bool = false, groupbyNargs!: ?Int64 = None, propertys!: Array<String> = [], reduceCount!: Bool = false, reduceCountDistinct!: Bool = false, reduceCountDistinctish!: Bool = false, reduceSum!: Bool = false, reduceMin!: Bool = false, reduceMax!: Bool = false, reduceAvg!: Bool = false, reduceStddev!: Bool = false, reduceQuantile!: Bool = false, reduceTolist!: Bool = false, reduceFirstValue!: Bool = false, reduceRandomSample!: Bool = false, reduceNargs!: ?Int64 = None, reduceArgs!: Array<String> = [], collectNargs!: ?Int64 = None, fieldsFields!: Array<String> = [], collectFieldsall!: Bool = false, sortbyNargs!: ?Int64 = None, sortbyField!: ?String = None, sortbyAsc!: Bool = false, sortbyDesc!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, collectDistinct!: Bool = false, reduceAsCmdName!: ?String = None, sortbyNargs2!: ?Int64 = None, property!: ?String = None, asc!: Bool = false, desc!: Bool = false, maxNum!: ?Int64 = None, asCmdName!: ?String = None, limitOffset2!: ?Int64 = None, limitNum!: ?Int64 = None, filter!: ?String = None, withcursorCountReadSize!: ?Int64 = None, withcursorMaxidleIdleTime!: ?Int64 = None, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], dialect!: ?Int64 = None): ArrayList<HashMap<String, String>> {
        return doExecuteRead(None, { c: SingleClient => c.ftAggregate(index, query, verbatim: verbatim, counts: counts, timeout: timeout, loadall: loadall, groupbyNargs: groupbyNargs, propertys: propertys, reduceCount: reduceCount, reduceCountDistinct: reduceCountDistinct, reduceCountDistinctish: reduceCountDistinctish, reduceSum: reduceSum, reduceMin: reduceMin, reduceMax: reduceMax, reduceAvg: reduceAvg, reduceStddev: reduceStddev, reduceQuantile: reduceQuantile, reduceTolist: reduceTolist, reduceFirstValue: reduceFirstValue, reduceRandomSample: reduceRandomSample, reduceNargs: reduceNargs, reduceArgs: reduceArgs, collectNargs: collectNargs, fieldsFields: fieldsFields, collectFieldsall: collectFieldsall, sortbyNargs: sortbyNargs, sortbyField: sortbyField, sortbyAsc: sortbyAsc, sortbyDesc: sortbyDesc, limitOffset: limitOffset, limitCount: limitCount, collectDistinct: collectDistinct, reduceAsCmdName: reduceAsCmdName, sortbyNargs2: sortbyNargs2, property: property, asc: asc, desc: desc, maxNum: maxNum, asCmdName: asCmdName, limitOffset2: limitOffset2, limitNum: limitNum, filter: filter, withcursorCountReadSize: withcursorCountReadSize, withcursorMaxidleIdleTime: withcursorMaxidleIdleTime, paramsNargs: paramsNargs, paramsNames: paramsNames, dialect: dialect) })
    }

    public func ftAliasadd(alias: String, index: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftAliasadd(alias, index) })
        return __r
    }

    public func ftAliasdel(alias: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftAliasdel(alias) })
        return __r
    }

    public func ftAliaslist(index: String): ArrayList<String> {
        return doExecuteRead(None, { c: SingleClient => c.ftAliaslist(index) })
    }

    public func ftAliasupdate(alias: String, index: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftAliasupdate(alias, index) })
        return __r
    }

    public func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftAlter(index, field, options, skipinitialscan: skipinitialscan, schema: schema, add: add) })
        return __r
    }

    public func ftConfigGet(option: String): HashMap<String, String> {
        return doExecuteRead(None, { c: SingleClient => c.ftConfigGet(option) })
    }

    public func ftConfigHelp(option: String): HashMap<String, String> {
        return doExecuteRead(None, { c: SingleClient => c.ftConfigHelp(option) })
    }

    public func ftConfigSet(option: String, value: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftConfigSet(option, value) })
        return __r
    }

    public func ftCreate(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, indexempty!: Bool = false, indexmissing!: Bool = false, sortableUNF!: Bool = false, noindex!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftCreate(index, fieldName, hash: hash, json: json, enable: enable, disable: disable, prefixs: prefixs, filter: filter, languageDefaultLang: languageDefaultLang, languageFieldLangAttribute: languageFieldLangAttribute, scoreDefaultScore: scoreDefaultScore, scoreFieldScoreAttribute: scoreFieldScoreAttribute, payloadFieldPayloadAttribute: payloadFieldPayloadAttribute, maxtextfields: maxtextfields, temporarySeconds: temporarySeconds, nooffsets: nooffsets, nohl: nohl, nofields: nofields, nofreqs: nofreqs, stopwordsStopwords: stopwordsStopwords, skipinitialscan: skipinitialscan, schema: schema, asCmdAlias: asCmdAlias, text: text, tag: tag, numeric: numeric, geo: geo, geoshape: geoshape, vector: vector, withsuffixtrie: withsuffixtrie, indexempty: indexempty, indexmissing: indexmissing, sortableUNF: sortableUNF, noindex: noindex) })
        return __r
    }

    public func ftCursorDel(index: String, cursorId: Int64): Int64 {
        return doExecuteRead(None, { c: SingleClient => c.ftCursorDel(index, cursorId) })
    }

    public func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64 = None): PendingReply {
        return doExecuteRead(None, { c: SingleClient => c.ftCursorRead(index, cursorId, countReadSize: countReadSize) })
    }

    public func ftDictadd(dict: String, terms: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.ftDictadd(dict, terms) })
        return __r
    }

    public func ftDictdel(dict: String, terms: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.ftDictdel(dict, terms) })
        return __r
    }

    public func ftDictdump(dict: String): ArrayList<String> {
        return doExecuteRead(None, { c: SingleClient => c.ftDictdump(dict) })
    }

    public func ftDropindex(index: String, ddDeleteDocs!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftDropindex(index, ddDeleteDocs: ddDeleteDocs) })
        return __r
    }

    public func ftExplain(index: String, query: String, dialect!: ?Int64 = None): String {
        return doExecuteRead(None, { c: SingleClient => c.ftExplain(index, query, dialect: dialect) })
    }

    public func ftExplaincli(index: String, query: String, dialect!: ?Int64 = None): ArrayList<String> {
        return doExecuteRead(None, { c: SingleClient => c.ftExplaincli(index, query, dialect: dialect) })
    }

    public func ftHybrid(index: String, searchQuery: String, vsimField: String, vsimVector: String, searchScorer!: ?String = None, searchYieldScoreAs!: ?String = None, knnCount!: ?Int64 = None, knnK!: ?Int64 = None, knnEfRuntime!: ?Int64 = None, knnRerank!: ?String = None, knnShardKRatio!: ?Float64 = None, knnYieldScoreAs!: ?String = None, rangeCount!: ?Int64 = None, rangeRadius!: ?Float64 = None, rangeEpsilon!: ?Float64 = None, rangeRerank!: ?String = None, rangeYieldScoreAs!: ?String = None, filterCount!: ?Int64 = None, filterExpression!: ?String = None, filterAdhoc!: Bool = false, batchesBatchSizeValue!: ?Int64 = None, rrfCount!: ?Int64 = None, rrfConstant!: ?Float64 = None, rrfWindow!: ?Int64 = None, linearCount!: ?Int64 = None, linearAlpha!: ?Float64 = None, linearBeta!: ?Float64 = None, linearWindow!: ?Int64 = None, combineYieldScoreAs!: ?String = None, limitOffset!: ?Int64 = None, limitNum!: ?Int64 = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, nosort!: Bool = false, explainscore!: Bool = false, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], timeout!: ?Duration = None, format!: ?String = None, counts!: Array<(String, String)> = [], loadall!: Bool = false, groupbyPropertys!: Array<String> = [], reduceCount!: Bool = false, reduceCountDistinct!: Bool = false, reduceCountDistinctish!: Bool = false, reduceSum!: Bool = false, reduceMin!: Bool = false, reduceMax!: Bool = false, reduceAvg!: Bool = false, reduceStddev!: Bool = false, reduceQuantile!: Bool = false, reduceTolist!: Bool = false, reduceFirstValue!: Bool = false, reduceRandomSample!: Bool = false, reduceNargs!: ?Int64 = None, reduceArgs!: Array<String> = [], collectNargs!: ?Int64 = None, fieldsFields!: Array<String> = [], collectFieldsall!: Bool = false, sortbyNargs!: ?Int64 = None, sortbyField!: ?String = None, sortbyAsc!: Bool = false, sortbyDesc!: Bool = false, limitOffset2!: ?Int64 = None, limitCount!: ?Int64 = None, collectDistinct!: Bool = false, reduceAsCmdName!: ?String = None, asCmdName!: ?String = None, filter!: ?String = None): PendingReply {
        return doExecuteRead(None, { c: SingleClient => c.ftHybrid(index, searchQuery, vsimField, vsimVector, searchScorer: searchScorer, searchYieldScoreAs: searchYieldScoreAs, knnCount: knnCount, knnK: knnK, knnEfRuntime: knnEfRuntime, knnRerank: knnRerank, knnShardKRatio: knnShardKRatio, knnYieldScoreAs: knnYieldScoreAs, rangeCount: rangeCount, rangeRadius: rangeRadius, rangeEpsilon: rangeEpsilon, rangeRerank: rangeRerank, rangeYieldScoreAs: rangeYieldScoreAs, filterCount: filterCount, filterExpression: filterExpression, filterAdhoc: filterAdhoc, batchesBatchSizeValue: batchesBatchSizeValue, rrfCount: rrfCount, rrfConstant: rrfConstant, rrfWindow: rrfWindow, linearCount: linearCount, linearAlpha: linearAlpha, linearBeta: linearBeta, linearWindow: linearWindow, combineYieldScoreAs: combineYieldScoreAs, limitOffset: limitOffset, limitNum: limitNum, sortby: sortby, asc: asc, desc: desc, nosort: nosort, explainscore: explainscore, paramsNargs: paramsNargs, paramsNames: paramsNames, timeout: timeout, format: format, counts: counts, loadall: loadall, groupbyPropertys: groupbyPropertys, reduceCount: reduceCount, reduceCountDistinct: reduceCountDistinct, reduceCountDistinctish: reduceCountDistinctish, reduceSum: reduceSum, reduceMin: reduceMin, reduceMax: reduceMax, reduceAvg: reduceAvg, reduceStddev: reduceStddev, reduceQuantile: reduceQuantile, reduceTolist: reduceTolist, reduceFirstValue: reduceFirstValue, reduceRandomSample: reduceRandomSample, reduceNargs: reduceNargs, reduceArgs: reduceArgs, collectNargs: collectNargs, fieldsFields: fieldsFields, collectFieldsall: collectFieldsall, sortbyNargs: sortbyNargs, sortbyField: sortbyField, sortbyAsc: sortbyAsc, sortbyDesc: sortbyDesc, limitOffset2: limitOffset2, limitCount: limitCount, collectDistinct: collectDistinct, reduceAsCmdName: reduceAsCmdName, asCmdName: asCmdName, filter: filter) })
    }

    public func ftInfo(index: String): HashMap<String, String> {
        return doExecuteRead(None, { c: SingleClient => c.ftInfo(index) })
    }

    public func ftProfile(index: String, query: String, search!: Bool = false, aggregate!: Bool = false, hybrid!: Bool = false, limited!: Bool = false, queryword!: Bool = false): PendingReply {
        return doExecuteRead(None, { c: SingleClient => c.ftProfile(index, query, search: search, aggregate: aggregate, hybrid: hybrid, limited: limited, queryword: queryword) })
    }

    public func ftSearch(index: String, query: String, nocontent!: Bool = false, verbatim!: Bool = false, nostopwords!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, withsortkeys!: Bool = false, filters!: Array<(String, Float64, Float64)> = [], geofilterGeoField!: ?String = None, lon!: ?Float64 = None, lat!: ?Float64 = None, radius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, mi!: Bool = false, ft!: Bool = false, counts!: Array<(String, String)> = [], counts2!: Array<(String, String)> = [], returnCmdCount!: ?String = None, identifiers!: Array<(String, String)> = [], summarizeCounts!: Array<(String, String)> = [], summarizeFragsNum!: ?Int64 = None, summarizeLenFragsize!: ?Int64 = None, summarizeSeparator!: ?String = None, highlightCounts!: Array<(String, String)> = [], tagsOpen!: ?String = None, tagsClose!: ?String = None, slop!: ?Int64 = None, timeout!: ?Duration = None, inorder!: Bool = false, language!: ?String = None, expander!: ?String = None, scorer!: ?String = None, explainscore!: Bool = false, payload!: ?String = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, limitOffset!: ?Int64 = None, limitNum!: ?Int64 = None, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], dialect!: ?Int64 = None): SearchResult {
        return doExecuteRead(None, { c: SingleClient => c.ftSearch(index, query, nocontent: nocontent, verbatim: verbatim, nostopwords: nostopwords, withscores: withscores, withpayloads: withpayloads, withsortkeys: withsortkeys, filters: filters, geofilterGeoField: geofilterGeoField, lon: lon, lat: lat, radius: radius, m: m, km: km, mi: mi, ft: ft, counts: counts, counts2: counts2, returnCmdCount: returnCmdCount, identifiers: identifiers, summarizeCounts: summarizeCounts, summarizeFragsNum: summarizeFragsNum, summarizeLenFragsize: summarizeLenFragsize, summarizeSeparator: summarizeSeparator, highlightCounts: highlightCounts, tagsOpen: tagsOpen, tagsClose: tagsClose, slop: slop, timeout: timeout, inorder: inorder, language: language, expander: expander, scorer: scorer, explainscore: explainscore, payload: payload, sortby: sortby, asc: asc, desc: desc, limitOffset: limitOffset, limitNum: limitNum, paramsNargs: paramsNargs, paramsNames: paramsNames, dialect: dialect) })
    }

    public func ftSpellcheck(index: String, query: String, distance!: ?Int64 = None, termsInclude!: Bool = false, termsExclude!: Bool = false, termsDictionary!: ?String = None, terms!: Array<String> = [], dialect!: ?Int64 = None): PendingReply {
        return doExecuteRead(None, { c: SingleClient => c.ftSpellcheck(index, query, distance: distance, termsInclude: termsInclude, termsExclude: termsExclude, termsDictionary: termsDictionary, terms: terms, dialect: dialect) })
    }

    public func ftSugadd(key: String, string: String, score: Float64, incr!: Bool = false, payload!: ?String = None): PendingReply {
        let __r = doExecuteMaster({ c: SingleClient => c.ftSugadd(key, string, score, incr: incr, payload: payload) })
        markWriteKey(key)
        return __r
    }

    public func ftSugdel(key: String, string: String): PendingReply {
        let __r = doExecuteMaster({ c: SingleClient => c.ftSugdel(key, string) })
        markWriteKey(key)
        return __r
    }

    public func ftSugget(key: String, prefix: String, fuzzy!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, max!: ?Int64 = None): PendingReply {
        return doExecuteRead(Some(key), { c: SingleClient => c.ftSugget(key, prefix, fuzzy: fuzzy, withscores: withscores, withpayloads: withpayloads, max: max) })
    }

    public func ftSuglen(key: String): PendingReply {
        return doExecuteRead(Some(key), { c: SingleClient => c.ftSuglen(key) })
    }

    public func ftSyndump(index: String): PendingReply {
        return doExecuteRead(None, { c: SingleClient => c.ftSyndump(index) })
    }

    public func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftSynupdate(index, synonymGroupId, terms, skipinitialscan: skipinitialscan) })
        return __r
    }

    public func ftTagvals(index: String, fieldName: String): ArrayList<String> {
        return doExecuteRead(None, { c: SingleClient => c.ftTagvals(index, fieldName) })
    }

    public func ftAliasaddifnx(alias: String, index: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftAliasaddifnx(alias, index) })
        return __r
    }

    public func ftAliasdelifx(alias: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftAliasdelifx(alias) })
        return __r
    }

    public func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftAlterifnx(index, field, options, skipinitialscan: skipinitialscan, schema: schema, add: add) })
        return __r
    }

    public func ftCreateifnx(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, indexempty!: Bool = false, indexmissing!: Bool = false, sortableUNF!: Bool = false, noindex!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftCreateifnx(index, fieldName, hash: hash, json: json, enable: enable, disable: disable, prefixs: prefixs, filter: filter, languageDefaultLang: languageDefaultLang, languageFieldLangAttribute: languageFieldLangAttribute, scoreDefaultScore: scoreDefaultScore, scoreFieldScoreAttribute: scoreFieldScoreAttribute, payloadFieldPayloadAttribute: payloadFieldPayloadAttribute, maxtextfields: maxtextfields, temporarySeconds: temporarySeconds, nooffsets: nooffsets, nohl: nohl, nofields: nofields, nofreqs: nofreqs, stopwordsStopwords: stopwordsStopwords, skipinitialscan: skipinitialscan, schema: schema, asCmdAlias: asCmdAlias, text: text, tag: tag, numeric: numeric, geo: geo, geoshape: geoshape, vector: vector, withsuffixtrie: withsuffixtrie, indexempty: indexempty, indexmissing: indexmissing, sortableUNF: sortableUNF, noindex: noindex) })
        return __r
    }

    public func ftDropindexifx(index: String, ddDeleteDocs!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftDropindexifx(index, ddDeleteDocs: ddDeleteDocs) })
        return __r
    }

    public func ftList(withclusterstate!: Bool = false): ArrayList<String> {
        return doExecuteRead(None, { c: SingleClient => c.ftList(withclusterstate: withclusterstate) })
    }

    public func function(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.function(args) })
    }

    public func functionDelete(libraryName: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.functionDelete(libraryName) })
        return __r
    }

    public func functionDump(): Array<Byte> {
        return doExecuteMaster({ c: SingleClient => c.functionDump() })
    }

    public func functionFlush(async!: Bool = false, sync!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.functionFlush(async: async, sync: sync) })
        return __r
    }

    public func functionHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.functionHelp() })
    }

    public func functionKill(): Bool {
        return doExecuteMaster({ c: SingleClient => c.functionKill() })
    }

    public func functionList(libraryNamePattern!: ?String = None, withcode!: Bool = false): ArrayList<HashMap<String, String>> {
        return doExecuteMaster({ c: SingleClient => c.functionList(libraryNamePattern: libraryNamePattern, withcode: withcode) })
    }

    public func functionLoad(functionCode: String, replace!: Bool = false): String {
        let __r = doExecuteMaster({ c: SingleClient => c.functionLoad(functionCode, replace: replace) })
        return __r
    }

    public func functionRestore(serializedValue: String, flush!: Bool = false, append!: Bool = false, replace!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.functionRestore(serializedValue, flush: flush, append: append, replace: replace) })
        return __r
    }

    public func functionStats(): HashMap<String, String> {
        return doExecuteMaster({ c: SingleClient => c.functionStats() })
    }

    public func geoadd(key: String, datas: Array<(Float64, Float64, String)>, nx!: Bool = false, xx!: Bool = false, change!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.geoadd(key, datas, nx: nx, xx: xx, change: change) })
        markWriteKey(key)
        return __r
    }

    public func geodist(key: String, member1: String, member2: String, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false): ?Float64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.geodist(key, member1, member2, m: m, km: km, ft: ft, mi: mi) })
    }

    public func geohash(key: String, members!: Array<String> = []): ArrayList<?String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.geohash(key, members: members) })
    }

    public func geopos(key: String, members!: Array<String> = []): ArrayList<?(Float64, Float64)> {
        return doExecuteRead(Some(key), { c: SingleClient => c.geopos(key, members: members) })
    }

    public func georadius(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.georadius(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusbymember(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.georadiusbymember(key, member, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusbymemberRo(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.georadiusbymemberRo(key, member, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusRo(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.georadiusRo(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func geosearch(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.geosearch(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any) })
    }

    public func geosearchstore(destination: String, source: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false, storedist!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.geosearchstore(destination, source, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any, storedist: storedist) })
        markWriteKey(destination)
        return __r
    }

    public func get(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.get(key) })
    }

    public func getbit(key: String, offset: Int64): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.getbit(key, offset) })
    }

    public func getdel(key: String): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.getdel(key) })
        markWriteKey(key)
        return __r
    }

    public func getex(key: String, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.getex(key, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist) })
        markWriteKey(key)
        return __r
    }

    public func getrange(key: String, start: Int64, end: Int64): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.getrange(key, start, end) })
    }

    public func getset(key: String, value: String): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.getset(key, value) })
        markWriteKey(key)
        return __r
    }

    public func hdel(key: String, fields: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.hdel(key, fields) })
        markWriteKey(key)
        return __r
    }

    public func hello(protover!: ?Int64 = None, authUsername!: ?String = None, authPassword!: ?String = None, setnameClientname!: ?String = None): HashMap<String, String> {
        throw RedisErrorException("HELLO is a connection-stateful command and cannot run on a shared pool")
    }

    public func hexists(key: String, field: String): Bool {
        return doExecuteRead(Some(key), { c: SingleClient => c.hexists(key, field) })
    }

    public func hexpire(key: String, seconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.hexpire(key, seconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func hexpireat(key: String, unixTimeSeconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.hexpireat(key, unixTimeSeconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.hexpiretime(key, fieldsFields) })
    }

    public func hget(key: String, field: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.hget(key, field) })
    }

    public func hgetall(key: String): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.hgetall(key) })
    }

    public func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String> {
        let __r = doExecuteMaster({ c: SingleClient => c.hgetdel(key, fieldsFields) })
        markWriteKey(key)
        return __r
    }

    public func hgetex(key: String, fieldsFields: Array<String>, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ArrayList<?String> {
        let __r = doExecuteMaster({ c: SingleClient => c.hgetex(key, fieldsFields, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist) })
        markWriteKey(key)
        return __r
    }

    public func himport(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.himport(args) })
    }

    public func himportDiscard(fieldsetName: String): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.himportDiscard(fieldsetName) })
    }

    public func himportDiscardall(): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.himportDiscardall() })
    }

    public func himportPrepare(fieldsetName: String, fields: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.himportPrepare(fieldsetName, fields) })
    }

    public func himportSet(key: String, fieldsetName: String, values: Array<String>): PendingReply {
        let __r = doExecuteMaster({ c: SingleClient => c.himportSet(key, fieldsetName, values) })
        markWriteKey(key)
        return __r
    }

    public func hincrby(key: String, field: String, increment: Int64): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.hincrby(key, field, increment) })
        markWriteKey(key)
        return __r
    }

    public func hincrbyfloat(key: String, field: String, increment: Float64): Float64 {
        let __r = doExecuteMaster({ c: SingleClient => c.hincrbyfloat(key, field, increment) })
        markWriteKey(key)
        return __r
    }

    public func hkeys(key: String): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.hkeys(key) })
    }

    public func hlen(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.hlen(key) })
    }

    public func hmget(key: String, fields: Array<String>): ArrayList<?String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.hmget(key, fields) })
    }

    public func hmset(key: String, fields: Array<(String, String)>): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.hmset(key, fields) })
        markWriteKey(key)
        return __r
    }

    public func hotkeys(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.hotkeys(args) })
    }

    public func hotkeysGet(): ArrayList<(String, Int64)> {
        return doExecuteMaster({ c: SingleClient => c.hotkeysGet() })
    }

    public func hotkeysHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.hotkeysHelp() })
    }

    public func hotkeysReset(): Bool {
        return doExecuteMaster({ c: SingleClient => c.hotkeysReset() })
    }

    public func hotkeysStart(metricsCount: Int64, metricsCpu!: Bool = false, metricsNet!: Bool = false, countK!: ?Int64 = None, durationSeconds!: ?Int64 = None, sampleRatio!: ?Int64 = None, slotsSlots!: Array<Int64> = []): Bool {
        return doExecuteMaster({ c: SingleClient => c.hotkeysStart(metricsCount, metricsCpu: metricsCpu, metricsNet: metricsNet, countK: countK, durationSeconds: durationSeconds, sampleRatio: sampleRatio, slotsSlots: slotsSlots) })
    }

    public func hotkeysStop(): Bool {
        return doExecuteMaster({ c: SingleClient => c.hotkeysStop() })
    }

    public func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.hpersist(key, fieldsFields) })
        markWriteKey(key)
        return __r
    }

    public func hpexpire(key: String, milliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.hpexpire(key, milliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func hpexpireat(key: String, unixTimeMilliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.hpexpireat(key, unixTimeMilliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.hpexpiretime(key, fieldsFields) })
    }

    public func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.hpttl(key, fieldsFields) })
    }

    public func hrandfield(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.hrandfield(key) })
    }

    public func hscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, String)>) {
        return doExecuteRead(Some(key), { c: SingleClient => c.hscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func hset(key: String, fields: Array<(String, String)>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.hset(key, fields) })
        markWriteKey(key)
        return __r
    }

    public func hsetex(key: String, fields: Array<(String, String)>, fnx!: Bool = false, fxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.hsetex(key, fields, fnx: fnx, fxx: fxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
        markWriteKey(key)
        return __r
    }

    public func hsetnx(key: String, field: String, value: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.hsetnx(key, field, value) })
        markWriteKey(key)
        return __r
    }

    public func hstrlen(key: String, field: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.hstrlen(key, field) })
    }

    public func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.httl(key, fieldsFields) })
    }

    public func hvals(key: String): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.hvals(key) })
    }

    public func incr(key: String): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.incr(key) })
        markWriteKey(key)
        return __r
    }

    public func incrby(key: String, increment: Int64): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.incrby(key, increment) })
        markWriteKey(key)
        return __r
    }

    public func incrbyfloat(key: String, increment: Float64): Float64 {
        let __r = doExecuteMaster({ c: SingleClient => c.incrbyfloat(key, increment) })
        markWriteKey(key)
        return __r
    }

    public func increx(key: String, byfloatFloat!: ?Float64 = None, byintInteger!: ?Int64 = None, saturate!: Bool = false, lboundLowerbound!: ?String = None, uboundUpperbound!: ?String = None, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false, enx!: Bool = false): ?Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.increx(key, byfloatFloat: byfloatFloat, byintInteger: byintInteger, saturate: saturate, lboundLowerbound: lboundLowerbound, uboundUpperbound: uboundUpperbound, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist, enx: enx) })
        markWriteKey(key)
        return __r
    }

    public func info(sections!: Array<String> = []): String {
        return doExecuteMaster({ c: SingleClient => c.info(sections: sections) })
    }

    public func jsonArrappend(key: String, path: String, jsons: Array<String>): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonArrappend(key, path, jsons) })
        markWriteKey(key)
        return __r
    }

    public func jsonArrindex(key: String, path: String, jsonValue: String, start!: ?Int64 = None, stop!: ?Int64 = None): ?JsonValue {
        return doExecuteRead(Some(key), { c: SingleClient => c.jsonArrindex(key, path, jsonValue, start: start, stop: stop) })
    }

    public func jsonArrinsert(key: String, path: String, index: Int64, jsons: Array<String>): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonArrinsert(key, path, index, jsons) })
        markWriteKey(key)
        return __r
    }

    public func jsonArrlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteRead(Some(key), { c: SingleClient => c.jsonArrlen(key, path: path) })
    }

    public func jsonArrpop(key: String, formatSTRINGS!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, path!: ?String = None, index!: ?Int64 = None): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonArrpop(key, formatSTRINGS: formatSTRINGS, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, path: path, index: index) })
        markWriteKey(key)
        return __r
    }

    public func jsonArrtrim(key: String, path: String, start: Int64, stop: Int64): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonArrtrim(key, path, start, stop) })
        markWriteKey(key)
        return __r
    }

    public func jsonClear(key: String, path!: ?String = None): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonClear(key, path: path) })
        markWriteKey(key)
        return __r
    }

    public func jsonDebug(memory!: Bool = false, help!: Bool = false, key!: ?String = None, path!: ?String = None): ?JsonValue {
        return doExecuteRead(key, { c: SingleClient => c.jsonDebug(memory: memory, help: help, key: key, path: path) })
    }

    public func jsonDel(key: String, path!: ?String = None): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonDel(key, path: path) })
        markWriteKey(key)
        return __r
    }

    public func jsonForget(key: String, path!: ?String = None): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonForget(key, path: path) })
        markWriteKey(key)
        return __r
    }

    public func jsonGet(key: String, indent!: ?String = None, newline!: ?String = None, space!: ?String = None, formatSTRING!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, paths!: Array<String> = []): ?JsonValue {
        return doExecuteRead(Some(key), { c: SingleClient => c.jsonGet(key, indent: indent, newline: newline, space: space, formatSTRING: formatSTRING, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, paths: paths) })
    }

    public func jsonMerge(key: String, path: String, json: String, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonMerge(key, path, json, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON) })
        markWriteKey(key)
        return __r
    }

    public func jsonMget(keys: Array<String>, path: String): ?JsonValue {
        return doExecuteReadKeys(keys, { c: SingleClient => c.jsonMget(keys, path) })
    }

    public func jsonMset(triplets: Array<(String, String, String)>): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonMset(triplets) })
        for ((__k, _, _) in triplets) { markWriteKey(__k) }
        return __r
    }

    public func jsonNumincrby(key: String, path: String, number: Float64): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonNumincrby(key, path, number) })
        markWriteKey(key)
        return __r
    }

    public func jsonNummultby(key: String, path: String, number: Float64): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonNummultby(key, path, number) })
        markWriteKey(key)
        return __r
    }

    public func jsonNumpowby(key: String, path: String, number: Float64): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonNumpowby(key, path, number) })
        markWriteKey(key)
        return __r
    }

    public func jsonObjkeys(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteRead(Some(key), { c: SingleClient => c.jsonObjkeys(key, path: path) })
    }

    public func jsonObjlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteRead(Some(key), { c: SingleClient => c.jsonObjlen(key, path: path) })
    }

    public func jsonResp(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteRead(Some(key), { c: SingleClient => c.jsonResp(key, path: path) })
    }

    public func jsonSet(key: String, path: String, json: String, nx!: Bool = false, xx!: Bool = false, fphaBF16!: Bool = false, fphaFP16!: Bool = false, fphaFP32!: Bool = false, fphaFP64!: Bool = false, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonSet(key, path, json, nx: nx, xx: xx, fphaBF16: fphaBF16, fphaFP16: fphaFP16, fphaFP32: fphaFP32, fphaFP64: fphaFP64, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON) })
        markWriteKey(key)
        return __r
    }

    public func jsonStrappend(key: String, jsonString: String, path!: ?String = None): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonStrappend(key, jsonString, path: path) })
        markWriteKey(key)
        return __r
    }

    public func jsonStrlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteRead(Some(key), { c: SingleClient => c.jsonStrlen(key, path: path) })
    }

    public func jsonToggle(key: String, path: String): ?JsonValue {
        let __r = doExecuteMaster({ c: SingleClient => c.jsonToggle(key, path) })
        markWriteKey(key)
        return __r
    }

    public func jsonType(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteRead(Some(key), { c: SingleClient => c.jsonType(key, path: path) })
    }

    public func keys(pattern: String): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.keys(pattern) })
    }

    public func lastsave(): Int64 {
        return doExecuteMaster({ c: SingleClient => c.lastsave() })
    }

    public func latency(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.latency(args) })
    }

    public func latencyDoctor(): String {
        return doExecuteMaster({ c: SingleClient => c.latencyDoctor() })
    }

    public func latencyGraph(event: String): String {
        return doExecuteMaster({ c: SingleClient => c.latencyGraph(event) })
    }

    public func latencyHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.latencyHelp() })
    }

    public func latencyHistogram(commands!: Array<String> = []): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.latencyHistogram(commands: commands) })
    }

    public func latencyHistory(event: String): ArrayList<(Int64, Int64)> {
        return doExecuteMaster({ c: SingleClient => c.latencyHistory(event) })
    }

    public func latencyLatest(): ArrayList<LatencyEvent> {
        return doExecuteMaster({ c: SingleClient => c.latencyLatest() })
    }

    public func latencyReset(events!: Array<String> = []): Int64 {
        return doExecuteMaster({ c: SingleClient => c.latencyReset(events: events) })
    }

    public func lcs(key1: String, key2: String, len!: Bool = false, idx!: Bool = false, minMatchLen!: ?Int64 = None, withmatchlen!: Bool = false): PendingReply {
        let __readKeys = ArrayList<String>()
        __readKeys.add(key1)
        __readKeys.add(key2)
        return doExecuteReadKeys(__readKeys.toArray(), { c: SingleClient => c.lcs(key1, key2, len: len, idx: idx, minMatchLen: minMatchLen, withmatchlen: withmatchlen) })
    }

    public func lindex(key: String, index: Int64): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.lindex(key, index) })
    }

    public func linsert(key: String, pivot: String, element: String, before!: Bool = false, after!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.linsert(key, pivot, element, before: before, after: after) })
        markWriteKey(key)
        return __r
    }

    public func llen(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.llen(key) })
    }

    public func lmove(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.lmove(source, destination, left: left, right: right, left2: left2, right2: right2) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func lmovem(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let __r = doExecuteMaster({ c: SingleClient => c.lmovem(source, destination, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func lmpop(keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        let __r = doExecuteMaster({ c: SingleClient => c.lmpop(keys, left: left, right: right, count: count) })
        markWriteKeys(keys)
        return __r
    }

    public func lolwut(version!: ?Int64 = None): String {
        return doExecuteRead(None, { c: SingleClient => c.lolwut(version: version) })
    }

    public func lpop(key: String): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.lpop(key) })
        markWriteKey(key)
        return __r
    }

    public func lpos(key: String, element: String, rank!: ?Int64 = None, maxlenLen!: ?Int64 = None): ?Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.lpos(key, element, rank: rank, maxlenLen: maxlenLen) })
    }

    public func lpush(key: String, elements: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.lpush(key, elements) })
        markWriteKey(key)
        return __r
    }

    public func lpushx(key: String, elements: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.lpushx(key, elements) })
        markWriteKey(key)
        return __r
    }

    public func lrange(key: String, start: Int64, stop: Int64): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.lrange(key, start, stop) })
    }

    public func lrem(key: String, count: Int64, element: String): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.lrem(key, count, element) })
        markWriteKey(key)
        return __r
    }

    public func lset(key: String, index: Int64, element: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.lset(key, index, element) })
        markWriteKey(key)
        return __r
    }

    public func ltrim(key: String, start: Int64, stop: Int64): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ltrim(key, start, stop) })
        markWriteKey(key)
        return __r
    }

    public func memory(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.memory(args) })
    }

    public func memoryDoctor(): String {
        return doExecuteMaster({ c: SingleClient => c.memoryDoctor() })
    }

    public func memoryHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.memoryHelp() })
    }

    public func memoryMallocStats(): String {
        return doExecuteMaster({ c: SingleClient => c.memoryMallocStats() })
    }

    public func memoryPurge(): Bool {
        return doExecuteMaster({ c: SingleClient => c.memoryPurge() })
    }

    public func memoryStats(): HashMap<String, String> {
        return doExecuteMaster({ c: SingleClient => c.memoryStats() })
    }

    public func memoryUsage(key: String, samplesCount!: ?Int64 = None): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.memoryUsage(key, samplesCount: samplesCount) })
    }

    public func mget(keys: Array<String>): ArrayList<?String> {
        return doExecuteReadKeys(keys, { c: SingleClient => c.mget(keys) })
    }

    public func migrate(host: String, port: Int64, destinationDb: Int64, timeout: Duration, key!: ?String = None, emptyString!: Bool = false, copy!: Bool = false, replace!: Bool = false, auth!: ?String = None, auth2Username!: ?String = None, auth2Password!: ?String = None, keys!: Array<String> = []): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.migrate(host, port, destinationDb, timeout, key: key, emptyString: emptyString, copy: copy, replace: replace, auth: auth, auth2Username: auth2Username, auth2Password: auth2Password, keys: keys) })
        markWriteKeys(keys)
        if (let Some(__k) <- key) { markWriteKey(__k) }
        return __r
    }

    public func module(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.module(args) })
    }

    public func moduleHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.moduleHelp() })
    }

    public func moduleList(): ArrayList<HashMap<String, String>> {
        return doExecuteMaster({ c: SingleClient => c.moduleList() })
    }

    public func moduleLoad(path: String, args!: Array<String> = []): Bool {
        return doExecuteMaster({ c: SingleClient => c.moduleLoad(path, args: args) })
    }

    public func moduleLoadex(path: String, names!: Array<(String, String)> = [], args!: Array<String> = []): Bool {
        return doExecuteMaster({ c: SingleClient => c.moduleLoadex(path, names: names, args: args) })
    }

    public func moduleUnload(name: String): Bool {
        return doExecuteMaster({ c: SingleClient => c.moduleUnload(name) })
    }

    public func monitor(): Bool {
        throw RedisErrorException("MONITOR is a connection-stateful command and cannot run on a shared pool")
    }

    public func move(key: String, db: Int64): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.move(key, db) })
        markWriteKey(key)
        return __r
    }

    public func mset(keys: Array<(String, String)>): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.mset(keys) })
        for ((__k, _) in keys) { markWriteKey(__k) }
        return __r
    }

    public func msetex(keys: Array<(String, String)>, nx!: Bool = false, xx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.msetex(keys, nx: nx, xx: xx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
        for ((__k, _) in keys) { markWriteKey(__k) }
        return __r
    }

    public func msetnx(keys: Array<(String, String)>): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.msetnx(keys) })
        for ((__k, _) in keys) { markWriteKey(__k) }
        return __r
    }

    public func multi(): Bool {
        throw RedisErrorException("MULTI is a connection-stateful command and cannot run on a shared pool")
    }

    public func object(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.object(args) })
    }

    public func objectEncoding(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.objectEncoding(key) })
    }

    public func objectFreq(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.objectFreq(key) })
    }

    public func objectHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.objectHelp() })
    }

    public func objectIdletime(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.objectIdletime(key) })
    }

    public func objectRefcount(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.objectRefcount(key) })
    }

    public func persist(key: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.persist(key) })
        markWriteKey(key)
        return __r
    }

    public func pexpire(key: String, milliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.pexpire(key, milliseconds, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func pexpireat(key: String, unixTimeMilliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.pexpireat(key, unixTimeMilliseconds, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func pexpiretime(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.pexpiretime(key) })
    }

    public func pfadd(key: String, elements!: Array<String> = []): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.pfadd(key, elements: elements) })
        markWriteKey(key)
        return __r
    }

    public func pfcount(keys: Array<String>): Int64 {
        return doExecuteReadKeys(keys, { c: SingleClient => c.pfcount(keys) })
    }

    public func pfdebug(subcommand: String, key: String): PendingReply {
        let __r = doExecuteMaster({ c: SingleClient => c.pfdebug(subcommand, key) })
        markWriteKey(key)
        return __r
    }

    public func pfmerge(destkey: String, sourcekeys!: Array<String> = []): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.pfmerge(destkey, sourcekeys: sourcekeys) })
        markWriteKey(destkey)
        return __r
    }

    public func pfselftest(): Bool {
        return doExecuteMaster({ c: SingleClient => c.pfselftest() })
    }

    public func ping(message!: ?String = None): String {
        return doExecuteMaster({ c: SingleClient => c.ping(message: message) })
    }

    public func psetex(key: String, milliseconds: Int64, value: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.psetex(key, milliseconds, value) })
        markWriteKey(key)
        return __r
    }

    public func psync(replicationid: String, offset: Int64): String {
        throw RedisErrorException("PSYNC is a connection-stateful command and cannot run on a shared pool")
    }

    public func pttl(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.pttl(key) })
    }

    public func publish(channel: String, message: String): Int64 {
        return doExecuteMaster({ c: SingleClient => c.publish(channel, message) })
    }

    public func pubsub(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.pubsub(args) })
    }

    public func pubsubChannels(pattern!: ?String = None): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.pubsubChannels(pattern: pattern) })
    }

    public func pubsubHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.pubsubHelp() })
    }

    public func pubsubNumpat(): Int64 {
        return doExecuteMaster({ c: SingleClient => c.pubsubNumpat() })
    }

    public func pubsubNumsub(channels!: Array<String> = []): HashMap<String, Int64> {
        return doExecuteMaster({ c: SingleClient => c.pubsubNumsub(channels: channels) })
    }

    public func pubsubShardchannels(pattern!: ?String = None): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.pubsubShardchannels(pattern: pattern) })
    }

    public func pubsubShardnumsub(shardchannels!: Array<String> = []): HashMap<String, Int64> {
        return doExecuteMaster({ c: SingleClient => c.pubsubShardnumsub(shardchannels: shardchannels) })
    }

    public func quit(): Bool {
        throw RedisErrorException("QUIT is a connection-stateful command and cannot run on a shared pool")
    }

    public func randomkey(): ?String {
        return doExecuteRead(None, { c: SingleClient => c.randomkey() })
    }

    public func readonly(): Bool {
        throw RedisErrorException("READONLY is a connection-stateful command and cannot run on a shared pool")
    }

    public func readwrite(): Bool {
        throw RedisErrorException("READWRITE is a connection-stateful command and cannot run on a shared pool")
    }

    public func rename(key: String, newkey: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.rename(key, newkey) })
        markWriteKey(key)
        markWriteKey(newkey)
        return __r
    }

    public func renamenx(key: String, newkey: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.renamenx(key, newkey) })
        markWriteKey(key)
        markWriteKey(newkey)
        return __r
    }

    public func replconf(): String {
        return doExecuteMaster({ c: SingleClient => c.replconf() })
    }

    public func replicaof(host!: ?String = None, port!: ?Int64 = None, noOne!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.replicaof(host: host, port: port, noOne: noOne) })
    }

    public func reset(): Bool {
        throw RedisErrorException("RESET is a connection-stateful command and cannot run on a shared pool")
    }

    public func restore(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.restore(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency) })
        markWriteKey(key)
        return __r
    }

    public func restoreAsking(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.restoreAsking(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency) })
        markWriteKey(key)
        return __r
    }

    public func role(): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.role() })
    }

    public func rpop(key: String): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.rpop(key) })
        markWriteKey(key)
        return __r
    }

    public func rpoplpush(source: String, destination: String): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.rpoplpush(source, destination) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func rpush(key: String, elements: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.rpush(key, elements) })
        markWriteKey(key)
        return __r
    }

    public func rpushx(key: String, elements: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.rpushx(key, elements) })
        markWriteKey(key)
        return __r
    }

    public func sadd(key: String, members: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.sadd(key, members) })
        markWriteKey(key)
        return __r
    }

    public func saddex(key: String, membersMembers: Array<String>, mnx!: Bool = false, mxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.saddex(key, membersMembers, mnx: mnx, mxx: mxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
        markWriteKey(key)
        return __r
    }

    public func save(): Bool {
        return doExecuteMaster({ c: SingleClient => c.save() })
    }

    public func scan(cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None, typeCmd!: ?String = None): (Int64, ArrayList<String>) {
        return doExecuteMaster({ c: SingleClient => c.scan(cursor, matchCmdPattern: matchCmdPattern, count: count, typeCmd: typeCmd) })
    }

    public func scard(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.scard(key) })
    }

    public func script(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.script(args) })
    }

    public func scriptDebug(yes!: Bool = false, sync!: Bool = false, no!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.scriptDebug(yes: yes, sync: sync, no: no) })
    }

    public func scriptExists(sha1s: Array<String>): ArrayList<Bool> {
        return doExecuteMaster({ c: SingleClient => c.scriptExists(sha1s) })
    }

    public func scriptFlush(async!: Bool = false, sync!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.scriptFlush(async: async, sync: sync) })
    }

    public func scriptHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.scriptHelp() })
    }

    public func scriptKill(): Bool {
        return doExecuteMaster({ c: SingleClient => c.scriptKill() })
    }

    public func scriptLoad(script: String): String {
        return doExecuteMaster({ c: SingleClient => c.scriptLoad(script) })
    }

    public func sdiff(keys: Array<String>): ArrayList<String> {
        return doExecuteReadKeys(keys, { c: SingleClient => c.sdiff(keys) })
    }

    public func sdiffcard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecuteReadKeys(keys, { c: SingleClient => c.sdiffcard(keys, limit: limit) })
    }

    public func sdiffstore(destination: String, keys: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.sdiffstore(destination, keys) })
        markWriteKey(destination)
        return __r
    }

    public func select(index: Int64): Bool {
        throw RedisErrorException("SELECT is a connection-stateful command and cannot run on a shared pool")
    }

    public func set(key: String, value: String, nx!: Bool = false, xx!: Bool = false, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None, get!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.set(key, value, nx: nx, xx: xx, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest, get: get, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
        markWriteKey(key)
        return __r
    }

    public func setbit(key: String, offset: Int64, value: Int64): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.setbit(key, offset, value) })
        markWriteKey(key)
        return __r
    }

    public func setex(key: String, seconds: Int64, value: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.setex(key, seconds, value) })
        markWriteKey(key)
        return __r
    }

    public func setnx(key: String, value: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.setnx(key, value) })
        markWriteKey(key)
        return __r
    }

    public func setrange(key: String, offset: Int64, value: String): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.setrange(key, offset, value) })
        markWriteKey(key)
        return __r
    }

    public func sexpire(key: String, seconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.sexpire(key, seconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func sexpireat(key: String, unixTimeSeconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.sexpireat(key, unixTimeSeconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.sexpiretime(key, membersMembers) })
    }

    public func shutdown(nosave!: Bool = false, save!: Bool = false, now!: Bool = false, force!: Bool = false, abort!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.shutdown(nosave: nosave, save: save, now: now, force: force, abort: abort) })
    }

    public func sinter(keys: Array<String>): ArrayList<String> {
        return doExecuteReadKeys(keys, { c: SingleClient => c.sinter(keys) })
    }

    public func sintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecuteReadKeys(keys, { c: SingleClient => c.sintercard(keys, limit: limit) })
    }

    public func sinterstore(destination: String, keys: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.sinterstore(destination, keys) })
        markWriteKey(destination)
        return __r
    }

    public func sismember(key: String, member: String): Bool {
        return doExecuteRead(Some(key), { c: SingleClient => c.sismember(key, member) })
    }

    public func slaveof(host!: ?String = None, port!: ?Int64 = None, noOne!: Bool = false): Bool {
        return doExecuteMaster({ c: SingleClient => c.slaveof(host: host, port: port, noOne: noOne) })
    }

    public func slowlog(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.slowlog(args) })
    }

    public func slowlogGet(count!: ?Int64 = None): ArrayList<SlowlogEntry> {
        return doExecuteMaster({ c: SingleClient => c.slowlogGet(count: count) })
    }

    public func slowlogHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.slowlogHelp() })
    }

    public func slowlogLen(): Int64 {
        return doExecuteMaster({ c: SingleClient => c.slowlogLen() })
    }

    public func slowlogReset(): Bool {
        return doExecuteMaster({ c: SingleClient => c.slowlogReset() })
    }

    public func smembers(key: String): HashSet<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.smembers(key) })
    }

    public func smismember(key: String, members: Array<String>): ArrayList<Bool> {
        return doExecuteRead(Some(key), { c: SingleClient => c.smismember(key, members) })
    }

    public func smove(source: String, destination: String, member: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.smove(source, destination, member) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func sort(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.sort(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func sortRo(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.sortRo(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.spersist(key, membersMembers) })
        markWriteKey(key)
        return __r
    }

    public func spexpire(key: String, milliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.spexpire(key, milliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func spexpireat(key: String, unixTimeMilliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.spexpireat(key, unixTimeMilliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKey(key)
        return __r
    }

    public func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.spexpiretime(key, membersMembers) })
    }

    public func spop(key: String): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.spop(key) })
        markWriteKey(key)
        return __r
    }

    public func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.spttl(key, membersMembers) })
    }

    public func spublish(shardchannel: String, message: String): Int64 {
        return doExecuteMaster({ c: SingleClient => c.spublish(shardchannel, message) })
    }

    public func srandmember(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.srandmember(key) })
    }

    public func srem(key: String, members: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.srem(key, members) })
        markWriteKey(key)
        return __r
    }

    public func sscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        return doExecuteRead(Some(key), { c: SingleClient => c.sscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func strlen(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.strlen(key) })
    }

    public func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.sttl(key, membersMembers) })
    }

    public func substr(key: String, start: Int64, end: Int64): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.substr(key, start, end) })
    }

    public func sunion(keys: Array<String>): ArrayList<String> {
        return doExecuteReadKeys(keys, { c: SingleClient => c.sunion(keys) })
    }

    public func sunioncard(keys: Array<String>, approx!: Bool = false, limit!: ?Int64 = None): Int64 {
        return doExecuteReadKeys(keys, { c: SingleClient => c.sunioncard(keys, approx: approx, limit: limit) })
    }

    public func sunionstore(destination: String, keys: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.sunionstore(destination, keys) })
        markWriteKey(destination)
        return __r
    }

    public func swapdb(index1: Int64, index2: Int64): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.swapdb(index1, index2) })
        return __r
    }

    public func sync(): PendingReply {
        throw RedisErrorException("SYNC is a connection-stateful command and cannot run on a shared pool")
    }

    public func tdigestAdd(key: String, values: Array<Float64>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.tdigestAdd(key, values) })
        markWriteKey(key)
        return __r
    }

    public func tdigestByrank(key: String, ranks: Array<Float64>): ArrayList<Float64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestByrank(key, ranks) })
    }

    public func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): ArrayList<Float64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestByrevrank(key, reverseRanks) })
    }

    public func tdigestCdf(key: String, values: Array<Float64>): ArrayList<Float64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestCdf(key, values) })
    }

    public func tdigestCreate(key: String, compression!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.tdigestCreate(key, compression: compression) })
        markWriteKey(key)
        return __r
    }

    public func tdigestInfo(key: String): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestInfo(key) })
    }

    public func tdigestMax(key: String): Float64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestMax(key) })
    }

    public func tdigestMerge(destinationKey: String, sourceKeys: Array<String>, compression!: ?Int64 = None, overrideCmd!: Bool = false): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.tdigestMerge(destinationKey, sourceKeys, compression: compression, overrideCmd: overrideCmd) })
        markWriteKey(destinationKey)
        return __r
    }

    public func tdigestMin(key: String): Float64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestMin(key) })
    }

    public func tdigestQuantile(key: String, quantiles: Array<Float64>): ArrayList<Float64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestQuantile(key, quantiles) })
    }

    public func tdigestRank(key: String, values: Array<Float64>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestRank(key, values) })
    }

    public func tdigestReset(key: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.tdigestReset(key) })
        markWriteKey(key)
        return __r
    }

    public func tdigestRevrank(key: String, values: Array<Float64>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestRevrank(key, values) })
    }

    public func tdigestTrimmedMean(key: String, lowCutQuantile: Float64, highCutQuantile: Float64): Float64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.tdigestTrimmedMean(key, lowCutQuantile, highCutQuantile) })
    }

    public func time(): (Int64, Int64) {
        return doExecuteMaster({ c: SingleClient => c.time() })
    }

    public func topkAdd(key: String, items: Array<String>): ArrayList<?String> {
        let __r = doExecuteMaster({ c: SingleClient => c.topkAdd(key, items) })
        markWriteKey(key)
        return __r
    }

    public func topkCount(key: String, items: Array<String>): ArrayList<Int64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.topkCount(key, items) })
    }

    public func topkIncrby(key: String, items: Array<(String, Int64)>): ArrayList<?String> {
        let __r = doExecuteMaster({ c: SingleClient => c.topkIncrby(key, items) })
        markWriteKey(key)
        return __r
    }

    public func topkInfo(key: String): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.topkInfo(key) })
    }

    public func topkList(key: String, withcount!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.topkList(key, withcount: withcount) })
    }

    public func topkQuery(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecuteRead(Some(key), { c: SingleClient => c.topkQuery(key, items) })
    }

    public func topkReserve(key: String, topk: Int64, width!: ?Int64 = None, depth!: ?Int64 = None, decay!: ?Float64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.topkReserve(key, topk, width: width, depth: depth, decay: decay) })
        markWriteKey(key)
        return __r
    }

    public func touch(keys: Array<String>): Int64 {
        return doExecuteReadKeys(keys, { c: SingleClient => c.touch(keys) })
    }

    public func trimslots(ranges: Array<(Int64, Int64)>): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.trimslots(ranges) })
        return __r
    }

    public func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, onDuplicateBLOCK!: Bool = false, onDuplicateFIRST!: Bool = false, onDuplicateLAST!: Bool = false, onDuplicateMIN!: Bool = false, onDuplicateMAX!: Bool = false, onDuplicateSUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.tsAdd(key, timestamp, value, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, onDuplicateBLOCK: onDuplicateBLOCK, onDuplicateFIRST: onDuplicateFIRST, onDuplicateLAST: onDuplicateLAST, onDuplicateMIN: onDuplicateMIN, onDuplicateMAX: onDuplicateMAX, onDuplicateSUM: onDuplicateSUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKey(key)
        return __r
    }

    public func tsAlter(key: String, retentionPeriod!: ?Int64 = None, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.tsAlter(key, retentionPeriod: retentionPeriod, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKey(key)
        return __r
    }

    public func tsCreate(key: String, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.tsCreate(key, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKey(key)
        return __r
    }

    public func tsCreaterule(sourceKey: String, destKey: String, aggregationBucketDuration: Int64, aggregationAvg!: Bool = false, aggregationSum!: Bool = false, aggregationMin!: Bool = false, aggregationMax!: Bool = false, aggregationRange!: Bool = false, aggregationCount!: Bool = false, aggregationFirst!: Bool = false, aggregationLast!: Bool = false, aggregationStdP!: Bool = false, aggregationStdS!: Bool = false, aggregationVarP!: Bool = false, aggregationVarS!: Bool = false, aggregationTwa!: Bool = false, aggregationCountnan!: Bool = false, aggregationCountall!: Bool = false, alignTimestamp!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.tsCreaterule(sourceKey, destKey, aggregationBucketDuration, aggregationAvg: aggregationAvg, aggregationSum: aggregationSum, aggregationMin: aggregationMin, aggregationMax: aggregationMax, aggregationRange: aggregationRange, aggregationCount: aggregationCount, aggregationFirst: aggregationFirst, aggregationLast: aggregationLast, aggregationStdP: aggregationStdP, aggregationStdS: aggregationStdS, aggregationVarP: aggregationVarP, aggregationVarS: aggregationVarS, aggregationTwa: aggregationTwa, aggregationCountnan: aggregationCountnan, aggregationCountall: aggregationCountall, alignTimestamp: alignTimestamp) })
        markWriteKey(destKey)
        return __r
    }

    public func tsDecrby(key: String, subtrahend: Float64, timestamp!: ?String = None, retentionPeriod!: ?Int64 = None, encodingCompressed!: Bool = false, encodingUncompressed!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.tsDecrby(key, subtrahend, timestamp: timestamp, retentionPeriod: retentionPeriod, encodingCompressed: encodingCompressed, encodingUncompressed: encodingUncompressed, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKey(key)
        return __r
    }

    public func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.tsDel(key, fromTimestamp, toTimestamp) })
        markWriteKey(key)
        return __r
    }

    public func tsDeleterule(sourceKey: String, destKey: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.tsDeleterule(sourceKey, destKey) })
        markWriteKey(destKey)
        return __r
    }

    public func tsGet(key: String, latest!: Bool = false): ?TsSample {
        return doExecuteRead(Some(key), { c: SingleClient => c.tsGet(key, latest: latest) })
    }

    public func tsIncrby(key: String, addend: Float64, timestamp!: ?String = None, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.tsIncrby(key, addend, timestamp: timestamp, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKey(key)
        return __r
    }

    public func tsInfo(key: String, debug!: Bool = false): PendingReply {
        return doExecuteRead(Some(key), { c: SingleClient => c.tsInfo(key, debug: debug) })
    }

    public func tsMadd(ktvs: Array<(String, String, Float64)>): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.tsMadd(ktvs) })
        return __r
    }

    public func tsMget(filterExprs: Array<String>, latest!: Bool = false, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], filterToken!: Bool = false): PendingReply {
        return doExecuteRead(None, { c: SingleClient => c.tsMget(filterExprs, latest: latest, withlabels: withlabels, selectedLabelsLabels: selectedLabelsLabels, filterToken: filterToken) })
    }

    public func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool = false, filterByTsTimestamps!: Array<String> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aggregationAggregators!: ?String = None, aggregationBucketDuration!: ?Int64 = None, aggregationMid!: Bool = false, aggregationStart!: Bool = false, aggregationEnd!: Bool = false, aggregation!: Bool = false, aggregation2!: Bool = false, aggregation3!: Bool = false, aggregationEMPTY!: Bool = false, groupbyLabel!: ?String = None, groupbyREDUCE!: Bool = false, groupbyAvg!: Bool = false, groupbySum!: Bool = false, groupbyMin!: Bool = false, groupbyMax!: Bool = false, groupbyRange!: Bool = false, groupbyCount!: Bool = false, groupbyFirst!: Bool = false, groupbyLast!: Bool = false, groupbyStdP!: Bool = false, groupbyStdS!: Bool = false, groupbyVarP!: Bool = false, groupbyVarS!: Bool = false, groupbyTwa!: Bool = false, groupbyCountnan!: Bool = false, groupbyCountall!: Bool = false, excludeempty!: Bool = false): ArrayList<TsSample> {
        return doExecuteRead(None, { c: SingleClient => c.tsMrange(fromTimestamp, toTimestamp, filterExprs, latest: latest, filterByTsTimestamps: filterByTsTimestamps, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, withlabels: withlabels, selectedLabelsLabels: selectedLabelsLabels, count: count, alignment: alignment, aggregationAggregators: aggregationAggregators, aggregationBucketDuration: aggregationBucketDuration, aggregationMid: aggregationMid, aggregationStart: aggregationStart, aggregationEnd: aggregationEnd, aggregation: aggregation, aggregation2: aggregation2, aggregation3: aggregation3, aggregationEMPTY: aggregationEMPTY, groupbyLabel: groupbyLabel, groupbyREDUCE: groupbyREDUCE, groupbyAvg: groupbyAvg, groupbySum: groupbySum, groupbyMin: groupbyMin, groupbyMax: groupbyMax, groupbyRange: groupbyRange, groupbyCount: groupbyCount, groupbyFirst: groupbyFirst, groupbyLast: groupbyLast, groupbyStdP: groupbyStdP, groupbyStdS: groupbyStdS, groupbyVarP: groupbyVarP, groupbyVarS: groupbyVarS, groupbyTwa: groupbyTwa, groupbyCountnan: groupbyCountnan, groupbyCountall: groupbyCountall, excludeempty: excludeempty) })
    }

    public func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool = false, filterByTsTimestamps!: Array<String> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aggregationAggregators!: ?String = None, aggregationBucketDuration!: ?Int64 = None, aggregationMid!: Bool = false, aggregationStart!: Bool = false, aggregationEnd!: Bool = false, aggregation!: Bool = false, aggregation2!: Bool = false, aggregation3!: Bool = false, aggregationEMPTY!: Bool = false, groupbyLabel!: ?String = None, groupbyREDUCE!: Bool = false, groupbyAvg!: Bool = false, groupbySum!: Bool = false, groupbyMin!: Bool = false, groupbyMax!: Bool = false, groupbyRange!: Bool = false, groupbyCount!: Bool = false, groupbyFirst!: Bool = false, groupbyLast!: Bool = false, groupbyStdP!: Bool = false, groupbyStdS!: Bool = false, groupbyVarP!: Bool = false, groupbyVarS!: Bool = false, groupbyTwa!: Bool = false, groupbyCountnan!: Bool = false, groupbyCountall!: Bool = false, excludeempty!: Bool = false): ArrayList<TsSample> {
        return doExecuteRead(None, { c: SingleClient => c.tsMrevrange(fromTimestamp, toTimestamp, filterExprs, latest: latest, filterByTsTimestamps: filterByTsTimestamps, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, withlabels: withlabels, selectedLabelsLabels: selectedLabelsLabels, count: count, alignment: alignment, aggregationAggregators: aggregationAggregators, aggregationBucketDuration: aggregationBucketDuration, aggregationMid: aggregationMid, aggregationStart: aggregationStart, aggregationEnd: aggregationEnd, aggregation: aggregation, aggregation2: aggregation2, aggregation3: aggregation3, aggregationEMPTY: aggregationEMPTY, groupbyLabel: groupbyLabel, groupbyREDUCE: groupbyREDUCE, groupbyAvg: groupbyAvg, groupbySum: groupbySum, groupbyMin: groupbyMin, groupbyMax: groupbyMax, groupbyRange: groupbyRange, groupbyCount: groupbyCount, groupbyFirst: groupbyFirst, groupbyLast: groupbyLast, groupbyStdP: groupbyStdP, groupbyStdS: groupbyStdS, groupbyVarP: groupbyVarP, groupbyVarS: groupbyVarS, groupbyTwa: groupbyTwa, groupbyCountnan: groupbyCountnan, groupbyCountall: groupbyCountall, excludeempty: excludeempty) })
    }

    public func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        return doExecuteReadKeys(keys, { c: SingleClient => c.tsNrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        return doExecuteReadKeys(keys, { c: SingleClient => c.tsNrevrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsQueryindex(filterExprs: Array<String>): ArrayList<String> {
        return doExecuteRead(None, { c: SingleClient => c.tsQueryindex(filterExprs) })
    }

    public func tsQuerylabels(labels!: Bool = false, valuesLabel!: ?String = None, filterExprs!: Array<String> = []): ArrayList<String> {
        return doExecuteRead(None, { c: SingleClient => c.tsQuerylabels(labels: labels, valuesLabel: valuesLabel, filterExprs: filterExprs) })
    }

    public func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tsRange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64 = None, minCount!: ?Int64 = None, maxCount!: ?Int64 = None): PendingReply {
        if (blockMilliseconds.isSome()) {
            return doExecuteBlocking({ c: SingleClient => c.tsRead(key, timestamp, blockMilliseconds: blockMilliseconds, minCount: minCount, maxCount: maxCount) })
        }
        return doExecuteRead(Some(key), { c: SingleClient => c.tsRead(key, timestamp, blockMilliseconds: blockMilliseconds, minCount: minCount, maxCount: maxCount) })
    }

    public func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        return doExecuteRead(Some(key), { c: SingleClient => c.tsRevrange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func ttl(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.ttl(key) })
    }

    public func typeCmd(key: String): String {
        return doExecuteRead(Some(key), { c: SingleClient => c.typeCmd(key) })
    }

    public func unlink(keys: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.unlink(keys) })
        markWriteKeys(keys)
        return __r
    }

    public func unwatch(): Bool {
        throw RedisErrorException("UNWATCH is a connection-stateful command and cannot run on a shared pool")
    }

    public func vadd(key: String, vector: String, element: String, reduceDim!: ?Int64 = None, fp32!: Bool = false, values!: Bool = false, cas!: Bool = false, noquant!: Bool = false, bin!: Bool = false, q8!: Bool = false, efBuildExplorationFactor!: ?Int64 = None, setattrAttributes!: ?String = None, numlinks!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.vadd(key, vector, element, reduceDim: reduceDim, fp32: fp32, values: values, cas: cas, noquant: noquant, bin: bin, q8: q8, efBuildExplorationFactor: efBuildExplorationFactor, setattrAttributes: setattrAttributes, numlinks: numlinks) })
        markWriteKey(key)
        return __r
    }

    public func vcard(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.vcard(key) })
    }

    public func vdim(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.vdim(key) })
    }

    public func vemb(key: String, element: String): ArrayList<Float64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.vemb(key, element) })
    }

    public func vgetattr(key: String, element: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.vgetattr(key, element) })
    }

    public func vinfo(key: String): HashMap<String, String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.vinfo(key) })
    }

    public func vismember(key: String, element: String): Bool {
        return doExecuteRead(Some(key), { c: SingleClient => c.vismember(key, element) })
    }

    public func vlinks(key: String, element: String): ArrayList<ArrayList<String>> {
        return doExecuteRead(Some(key), { c: SingleClient => c.vlinks(key, element) })
    }

    public func vrandmember(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.vrandmember(key) })
    }

    public func vrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.vrange(key, start, end, count: count) })
    }

    public func vrem(key: String, element: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.vrem(key, element) })
        markWriteKey(key)
        return __r
    }

    public func vsetattr(key: String, element: String, json: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.vsetattr(key, element, json) })
        markWriteKey(key)
        return __r
    }

    public func vsim(key: String, vectorOrElement: String, ele!: Bool = false, fp32!: Bool = false, values!: Bool = false, count!: ?Int64 = None, epsilonMaxDistance!: ?Float64 = None, efSearchExplorationFactor!: ?Int64 = None, filterExpression!: ?String = None, maxFilteringEffort!: ?Int64 = None, truth!: Bool = false, nothread!: Bool = false): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.vsim(key, vectorOrElement, ele: ele, fp32: fp32, values: values, count: count, epsilonMaxDistance: epsilonMaxDistance, efSearchExplorationFactor: efSearchExplorationFactor, filterExpression: filterExpression, maxFilteringEffort: maxFilteringEffort, truth: truth, nothread: nothread) })
    }

    public func wait(numreplicas: Int64, timeout: Duration): Int64 {
        return doExecuteBlocking({ c: SingleClient => c.wait(numreplicas, timeout) })
    }

    public func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64> {
        return doExecuteBlocking({ c: SingleClient => c.waitaof(numlocal, numreplicas, timeout) })
    }

    public func watch(keys: Array<String>): Bool {
        throw RedisErrorException("WATCH is a connection-stateful command and cannot run on a shared pool")
    }

    public func xack(key: String, group: String, ids: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.xack(key, group, ids) })
        markWriteKey(key)
        return __r
    }

    public func xackdel(key: String, group: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.xackdel(key, group, idsIds, keepref: keepref, delref: delref, acked: acked) })
        markWriteKey(key)
        return __r
    }

    public func xadd(key: String, fields: Array<(String, String)>, nomkstream!: Bool = false, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false, idmpautoPid!: ?String = None, idmpPid!: ?String = None, idmpIid!: ?String = None, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, threshold!: ?String = None, limitCount!: ?Int64 = None, autoId!: Bool = false, id!: ?String = None): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.xadd(key, fields, nomkstream: nomkstream, keepref: keepref, delref: delref, acked: acked, idmpautoPid: idmpautoPid, idmpPid: idmpPid, idmpIid: idmpIid, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, threshold: threshold, limitCount: limitCount, autoId: autoId, id: id) })
        markWriteKey(key)
        return __r
    }

    public func xautoclaim(key: String, group: String, consumer: String, minIdleTime: Int64, start: String, count!: ?Int64 = None): AutoClaimResult {
        let __r = doExecuteMaster({ c: SingleClient => c.xautoclaim(key, group, consumer, minIdleTime, start, count: count) })
        markWriteKey(key)
        return __r
    }

    public func xcfgset(key: String, idmpDuration!: ?Int64 = None, idmpMaxsize!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.xcfgset(key, idmpDuration: idmpDuration, idmpMaxsize: idmpMaxsize) })
        markWriteKey(key)
        return __r
    }

    public func xclaim(key: String, group: String, consumer: String, minIdleTime: Int64, ids: Array<String>, idleMs!: ?Int64 = None, timeUnixTimeMilliseconds!: ?Int64 = None, retrycountCount!: ?Int64 = None, force!: Bool = false, lastid!: ?String = None): ArrayList<StreamEntry> {
        let __r = doExecuteMaster({ c: SingleClient => c.xclaim(key, group, consumer, minIdleTime, ids, idleMs: idleMs, timeUnixTimeMilliseconds: timeUnixTimeMilliseconds, retrycountCount: retrycountCount, force: force, lastid: lastid) })
        markWriteKey(key)
        return __r
    }

    public func xdel(key: String, ids: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.xdel(key, ids) })
        markWriteKey(key)
        return __r
    }

    public func xdelex(key: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.xdelex(key, idsIds, keepref: keepref, delref: delref, acked: acked) })
        markWriteKey(key)
        return __r
    }

    public func xgroup(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.xgroup(args) })
    }

    public func xgroupCreate(key: String, group: String, id!: ?String = None, newId!: Bool = false, mkstream!: Bool = false, entriesread!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.xgroupCreate(key, group, id: id, newId: newId, mkstream: mkstream, entriesread: entriesread) })
        markWriteKey(key)
        return __r
    }

    public func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.xgroupCreateconsumer(key, group, consumer) })
        markWriteKey(key)
        return __r
    }

    public func xgroupDelconsumer(key: String, group: String, consumer: String): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.xgroupDelconsumer(key, group, consumer) })
        markWriteKey(key)
        return __r
    }

    public func xgroupDestroy(key: String, group: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.xgroupDestroy(key, group) })
        markWriteKey(key)
        return __r
    }

    public func xgroupHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.xgroupHelp() })
    }

    public func xgroupSetid(key: String, group: String, id!: ?String = None, newId!: Bool = false, entriesread!: ?Int64 = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.xgroupSetid(key, group, id: id, newId: newId, entriesread: entriesread) })
        markWriteKey(key)
        return __r
    }

    public func xidmprecord(key: String, pid: String, iid: String, streamId: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.xidmprecord(key, pid, iid, streamId) })
        markWriteKey(key)
        return __r
    }

    public func xinfo(args: Array<String>): PendingReply {
        return doExecuteMaster({ c: SingleClient => c.xinfo(args) })
    }

    public func xinfoConsumers(key: String, group: String): ArrayList<HashMap<String, String>> {
        return doExecuteRead(Some(key), { c: SingleClient => c.xinfoConsumers(key, group) })
    }

    public func xinfoGroups(key: String): ArrayList<HashMap<String, String>> {
        return doExecuteRead(Some(key), { c: SingleClient => c.xinfoGroups(key) })
    }

    public func xinfoHelp(): ArrayList<String> {
        return doExecuteMaster({ c: SingleClient => c.xinfoHelp() })
    }

    public func xinfoStream(key: String, fullCount!: ?Int64 = None): StreamInfo {
        return doExecuteRead(Some(key), { c: SingleClient => c.xinfoStream(key, fullCount: fullCount) })
    }

    public func xlen(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.xlen(key) })
    }

    public func xnack(key: String, group: String, idsIds: Array<String>, silent!: Bool = false, fail!: Bool = false, fatal!: Bool = false, retrycountCount!: ?Int64 = None, force!: Bool = false): ArrayList<Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.xnack(key, group, idsIds, silent: silent, fail: fail, fatal: fatal, retrycountCount: retrycountCount, force: force) })
        markWriteKey(key)
        return __r
    }

    public func xpending(key: String, group: String, idleMinIdleTime!: ?Int64 = None, start!: ?String = None, end!: ?String = None, count!: ?Int64 = None, consumer!: ?String = None): XPendingResult {
        return doExecuteRead(Some(key), { c: SingleClient => c.xpending(key, group, idleMinIdleTime: idleMinIdleTime, start: start, end: end, count: count, consumer: consumer) })
    }

    public func xrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        return doExecuteRead(Some(key), { c: SingleClient => c.xrange(key, start, end, count: count) })
    }

    public func xread(streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None): ?ArrayList<StreamRead> {
        if (blockMilliseconds.isSome()) {
            return doExecuteBlocking({ c: SingleClient => c.xread(streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds) })
        }
        return doExecuteReadKeys(streamsKeys, { c: SingleClient => c.xread(streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds) })
    }

    public func xreadgroup(group: String, groupConsumer: String, streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None, claimMinIdleTime!: ?Int64 = None, noack!: Bool = false): ?ArrayList<StreamRead> {
        if (blockMilliseconds.isSome()) {
            let __r = doExecuteBlocking({ c: SingleClient => c.xreadgroup(group, groupConsumer, streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds, claimMinIdleTime: claimMinIdleTime, noack: noack) })
            markWriteKeys(streamsKeys)
            return __r
        }
        let __r = doExecuteMaster({ c: SingleClient => c.xreadgroup(group, groupConsumer, streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds, claimMinIdleTime: claimMinIdleTime, noack: noack) })
        markWriteKeys(streamsKeys)
        return __r
    }

    public func xrevrange(key: String, end: String, start: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        return doExecuteRead(Some(key), { c: SingleClient => c.xrevrange(key, end, start, count: count) })
    }

    public func xsetid(key: String, lastId: String, entriesAdded!: ?Int64 = None, maxDeletedId!: ?String = None): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.xsetid(key, lastId, entriesAdded: entriesAdded, maxDeletedId: maxDeletedId) })
        markWriteKey(key)
        return __r
    }

    public func xtrim(key: String, threshold: String, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, limitCount!: ?Int64 = None, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.xtrim(key, threshold, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, limitCount: limitCount, keepref: keepref, delref: delref, acked: acked) })
        markWriteKey(key)
        return __r
    }

    public func zadd(key: String, scores: Array<(Float64, String)>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false, change!: Bool = false, increment!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zadd(key, scores, nx: nx, xx: xx, gt: gt, lt: lt, change: change, increment: increment) })
        markWriteKey(key)
        return __r
    }

    public func zcard(key: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.zcard(key) })
    }

    public func zcount(key: String, min: Float64, max: Float64): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.zcount(key, min, max) })
    }

    public func zdiff(keys: Array<String>, withscores!: Bool = false): ArrayList<String> {
        return doExecuteReadKeys(keys, { c: SingleClient => c.zdiff(keys, withscores: withscores) })
    }

    public func zdiffstore(destination: String, keys: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zdiffstore(destination, keys) })
        markWriteKey(destination)
        return __r
    }

    public func zincrby(key: String, increment: Float64, member: String): Float64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zincrby(key, increment, member) })
        markWriteKey(key)
        return __r
    }

    public func zinter(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        return doExecuteReadKeys(keys, { c: SingleClient => c.zinter(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores) })
    }

    public func zintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecuteReadKeys(keys, { c: SingleClient => c.zintercard(keys, limit: limit) })
    }

    public func zinterstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zinterstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count) })
        markWriteKey(destination)
        return __r
    }

    public func zlexcount(key: String, min: String, max: String): Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.zlexcount(key, min, max) })
    }

    public func zmove(source: String, destination: String, min!: Bool = false, max!: Bool = false, byscoreScoreMin!: ?Float64 = None, byscoreScoreMax!: ?Float64 = None, count!: ?Int64 = None): ?String {
        let __r = doExecuteMaster({ c: SingleClient => c.zmove(source, destination, min: min, max: max, byscoreScoreMin: byscoreScoreMin, byscoreScoreMax: byscoreScoreMax, count: count) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func zmovemember(source: String, destination: String, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false): ArrayList<?String> {
        let __r = doExecuteMaster({ c: SingleClient => c.zmovemember(source, destination, membersMembers, nx: nx, xx: xx) })
        markWriteKey(source)
        markWriteKey(destination)
        return __r
    }

    public func zmpop(keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        let __r = doExecuteMaster({ c: SingleClient => c.zmpop(keys, min: min, max: max, count: count) })
        markWriteKeys(keys)
        return __r
    }

    public func zmscore(key: String, members: Array<String>): ArrayList<?Float64> {
        return doExecuteRead(Some(key), { c: SingleClient => c.zmscore(key, members) })
    }

    public func zpopmax(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        let __r = doExecuteMaster({ c: SingleClient => c.zpopmax(key, count: count) })
        markWriteKey(key)
        return __r
    }

    public func zpopmin(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        let __r = doExecuteMaster({ c: SingleClient => c.zpopmin(key, count: count) })
        markWriteKey(key)
        return __r
    }

    public func zrandmember(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrandmember(key) })
    }

    public func zrange(key: String, start: String, stop: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, withscores!: Bool = false): ArrayList<(String, Float64)> {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrange(key, start, stop, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount, withscores: withscores) })
    }

    public func zrangebylex(key: String, min: String, max: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrangebylex(key, min, max, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrangebyscore(key: String, min: Float64, max: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrangebyscore(key, min, max, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrangestore(dst: String, src: String, min: String, max: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zrangestore(dst, src, min, max, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount) })
        markWriteKey(dst)
        return __r
    }

    public func zrank(key: String, member: String): ?Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrank(key, member) })
    }

    public func zrem(key: String, members: Array<String>): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zrem(key, members) })
        markWriteKey(key)
        return __r
    }

    public func zremrangebylex(key: String, min: String, max: String): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zremrangebylex(key, min, max) })
        markWriteKey(key)
        return __r
    }

    public func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zremrangebyrank(key, start, stop) })
        markWriteKey(key)
        return __r
    }

    public func zremrangebyscore(key: String, min: Float64, max: Float64): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zremrangebyscore(key, min, max) })
        markWriteKey(key)
        return __r
    }

    public func zrevrange(key: String, start: Int64, stop: Int64, withscores!: Bool = false): ArrayList<(String, Float64)> {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrevrange(key, start, stop, withscores: withscores) })
    }

    public func zrevrangebylex(key: String, max: String, min: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrevrangebylex(key, max, min, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrevrangebyscore(key: String, max: Float64, min: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrevrangebyscore(key, max, min, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrevrank(key: String, member: String): ?Int64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrevrank(key, member) })
    }

    public func zscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, Float64)>) {
        return doExecuteRead(Some(key), { c: SingleClient => c.zscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func zscore(key: String, member: String): ?Float64 {
        return doExecuteRead(Some(key), { c: SingleClient => c.zscore(key, member) })
    }

    public func zunion(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        return doExecuteReadKeys(keys, { c: SingleClient => c.zunion(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores) })
    }

    public func zunionstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.zunionstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count) })
        markWriteKey(destination)
        return __r
    }

    public func ftConfigGetLegacy(option: String): HashMap<String, String> {
        return doExecuteRead(None, { c: SingleClient => c.ftConfigGetLegacy(option) })
    }

    public func ftConfigHelpLegacy(option: String): HashMap<String, String> {
        return doExecuteRead(None, { c: SingleClient => c.ftConfigHelpLegacy(option) })
    }

    public func ftConfigSetLegacy(option: String, value: String): Bool {
        let __r = doExecuteMaster({ c: SingleClient => c.ftConfigSetLegacy(option, value) })
        return __r
    }

    public func sortStore(key: String, destination: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): Int64 {
        let __r = doExecuteMaster({ c: SingleClient => c.sortStore(key, destination, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
        markWriteKey(destination)
        return __r
    }

    public func georadiusWithDetail(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<GeoResult> {
        return doExecuteRead(Some(key), { c: SingleClient => c.georadiusWithDetail(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func geosearchWithDetail(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<GeoResult> {
        return doExecuteRead(Some(key), { c: SingleClient => c.geosearchWithDetail(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any) })
    }

    public func hrandfieldOne(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.hrandfieldOne(key) })
    }

    public func srandmemberOne(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.srandmemberOne(key) })
    }

    public func zrandmemberOne(key: String): ?String {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrandmemberOne(key) })
    }

    public func lpopCount(key: String, count: Int64): ArrayList<String> {
        let __r = doExecuteMaster({ c: SingleClient => c.lpopCount(key, count) })
        markWriteKey(key)
        return __r
    }

    public func rpopCount(key: String, count: Int64): ArrayList<String> {
        let __r = doExecuteMaster({ c: SingleClient => c.rpopCount(key, count) })
        markWriteKey(key)
        return __r
    }

    public func spopCount(key: String, count: Int64): ArrayList<String> {
        let __r = doExecuteMaster({ c: SingleClient => c.spopCount(key, count) })
        markWriteKey(key)
        return __r
    }

    public func srandmemberCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.srandmemberCount(key, count) })
    }

    public func hrandfieldCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.hrandfieldCount(key, count) })
    }

    public func zrandmemberCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrandmemberCount(key, count) })
    }

    public func zrankWithScore(key: String, member: String): ?(Int64, Float64) {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrankWithScore(key, member) })
    }

    public func zrevrankWithScore(key: String, member: String): ?(Int64, Float64) {
        return doExecuteRead(Some(key), { c: SingleClient => c.zrevrankWithScore(key, member) })
    }

    public func bitfieldOps(key: String, ops: Array<BitfieldOp>): ArrayList<?Int64> {
        let __r = doExecuteMaster({ c: SingleClient => c.bitfieldOps(key, ops) })
        markWriteKey(key)
        return __r
    }

}
