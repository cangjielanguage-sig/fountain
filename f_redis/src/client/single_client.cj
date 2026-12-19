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
package fountain::f_redis.client

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*


import std.collection.{ArrayList, HashMap, HashSet}
import std.time.*
import fountain::f_redis.command.*
import fountain::f_redis.convert.*
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.value.*
import fountain::f_redis.resp.{Reply, Resp}

public class SingleClient <: Command {
    private let resp: Resp
    private let timeout: ?Duration

    protected init(resp: Resp, timeout!: ?Duration = None) {
        this.resp = resp
        this.timeout = timeout
    }

    public func isClosed(): Bool {
        return resp.isClosed()
    }

    public func close(): Unit {
        resp.close()
    }

    /**
     * 连接是否仍可复用：先看是否已关闭，再发一次 `PING` 要求回 `PONG`；
     * 任何异常都视为不可用（超时/断连/残留响应都会走到这里）。
     */
    public func isAlive(): Bool {
        if (isClosed()) {
            return false
        }
        try {
            return ping() == "PONG"
        } catch (e: Exception) {
            return false
        }
    }

    private func elem(value: String): String { return value }

    private func elem(value: Int64): String { return value.toString() }

    private func elem(value: Float64): String { return value.toString() }

    private func elem(value: Duration): String {
        let totalMs = millis(value)
        let whole = totalMs / 1000
        let frac = totalMs % 1000
        if (frac == 0) { return whole.toString() }
        var f = frac.toString()
        while (f.size < 3) { f = "0" + f }
        return whole.toString() + "." + f
    }

    /** 原样执行一条命令（内部用：多键聚合、裸命令、脚本调用）。 */
    public func rawExecute(command: String, args: Array<String>): Reply {
        return this.dispatch(command, args, false)
    }

    /** 二进制安全逃生口：参数按原始字节编码发送（不做 UTF-8 转换）。 */
    public func rawExecuteBytes(command: String, args: Array<Array<Byte>>): Reply {
        return resp.executeBytes(command, args, timeout: timeout)
    }

    private func dispatch(command: String, args: Array<String>, isWrite: Bool): Reply {
        return resp.execute(command, args, timeout: timeout)
    }

    public func acl(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("ACL", a.toArray(), false)
        return PendingReply(r)
    }

    public func aclCat(category!: ?String = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("CAT")
        if (let Some(x) <- category) { a.add(elem(x)) }
        let r = this.dispatch("ACL", a.toArray(), false)
        return asStringList(r)
    }

    public func aclDeluser(usernames: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add("DELUSER")
        for (x in usernames) { a.add(elem(x)) }
        let r = this.dispatch("ACL", a.toArray(), false)
        return asInt(r)
    }

    public func aclDryrun(username: String, command: String, args!: Array<String> = []): String {
        let a = ArrayList<String>()
        a.add("DRYRUN")
        a.add(elem(username))
        a.add(elem(command))
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("ACL", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func aclGenpass(bits!: ?Int64 = None): String {
        let a = ArrayList<String>()
        a.add("GENPASS")
        if (let Some(x) <- bits) { a.add(elem(x)) }
        let r = this.dispatch("ACL", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func aclGetuser(username: String): ?AclUser {
        let a = ArrayList<String>()
        a.add("GETUSER")
        a.add(elem(username))
        let r = this.dispatch("ACL", a.toArray(), false)
        return asOptAclUser(r)
    }

    public func aclHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("ACL", a.toArray(), false)
        return asStringList(r)
    }

    public func aclList(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("LIST")
        let r = this.dispatch("ACL", a.toArray(), false)
        return asStringList(r)
    }

    public func aclLoad(): Bool {
        let a = ArrayList<String>()
        a.add("LOAD")
        let r = this.dispatch("ACL", a.toArray(), false)
        return asBool(r)
    }

    public func aclLog(count!: ?Int64 = None, reset!: Bool = false): ArrayList<HashMap<String, String>> {
        let a = ArrayList<String>()
        a.add("LOG")
        if (let Some(x) <- count) { a.add(elem(x)) }
        if (reset) { a.add("RESET") }
        let r = this.dispatch("ACL", a.toArray(), false)
        return asFlatMapList(r)
    }

    public func aclSave(): Bool {
        let a = ArrayList<String>()
        a.add("SAVE")
        let r = this.dispatch("ACL", a.toArray(), false)
        return asBool(r)
    }

    public func aclSetuser(username: String, rules!: Array<String> = []): Bool {
        let a = ArrayList<String>()
        a.add("SETUSER")
        a.add(elem(username))
        for (x in rules) { a.add(elem(x)) }
        let r = this.dispatch("ACL", a.toArray(), false)
        return asBool(r)
    }

    public func aclUsers(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("USERS")
        let r = this.dispatch("ACL", a.toArray(), false)
        return asStringList(r)
    }

    public func aclWhoami(): String {
        let a = ArrayList<String>()
        a.add("WHOAMI")
        let r = this.dispatch("ACL", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func append(key: String, value: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(value))
        let r = this.dispatch("APPEND", a.toArray(), true)
        return asInt(r)
    }

    public func arcount(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("ARCOUNT", a.toArray(), false)
        return asInt(r)
    }

    public func ardel(key: String, indexs: Array<Int64>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in indexs) { a.add(elem(x)) }
        let r = this.dispatch("ARDEL", a.toArray(), true)
        return asInt(r)
    }

    public func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (kv in starts) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("ARDELRANGE", a.toArray(), true)
        return asInt(r)
    }

    public func arget(key: String, index: Int64): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(index))
        let r = this.dispatch("ARGET", a.toArray(), false)
        return asString(r)
    }

    public func argetrange(key: String, start: Int64, end: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        let r = this.dispatch("ARGETRANGE", a.toArray(), false)
        return asStringList(r)
    }

    public func argrep(key: String, start: String, end: String, exact!: Bool = false, string!: ?String = None, matchCmd!: Bool = false, string2!: ?String = None, glob!: Bool = false, pattern!: ?String = None, re!: Bool = false, pattern2!: ?String = None, and!: Bool = false, or!: Bool = false, limit!: ?Int64 = None, withvalues!: Bool = false, nocase!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        if (exact) { a.add("EXACT") }
        if (let Some(x) <- string) { a.add(elem(x)) }
        if (matchCmd) { a.add("MATCH") }
        if (let Some(x) <- string2) { a.add(elem(x)) }
        if (glob) { a.add("GLOB") }
        if (let Some(x) <- pattern) { a.add(elem(x)) }
        if (re) { a.add("RE") }
        if (let Some(x) <- pattern2) { a.add(elem(x)) }
        if (and) { a.add("AND") }
        if (or) { a.add("OR") }
        if (let Some(x) <- limit) { a.add("LIMIT"); a.add(elem(x)) }
        if (withvalues) { a.add("WITHVALUES") }
        if (nocase) { a.add("NOCASE") }
        let r = this.dispatch("ARGREP", a.toArray(), false)
        return asInt(r)
    }

    public func arinfo(key: String, full!: Bool = false): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (full) { a.add("FULL") }
        let r = this.dispatch("ARINFO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func arinsert(key: String, values: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in values) { a.add(elem(x)) }
        let r = this.dispatch("ARINSERT", a.toArray(), true)
        return asInt(r)
    }

    public func arlastitems(key: String, count: Int64, rev!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(count))
        if (rev) { a.add("REV") }
        let r = this.dispatch("ARLASTITEMS", a.toArray(), false)
        return asStringList(r)
    }

    public func arlen(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("ARLEN", a.toArray(), false)
        return asInt(r)
    }

    public func armget(key: String, indexs: Array<Int64>): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in indexs) { a.add(elem(x)) }
        let r = this.dispatch("ARMGET", a.toArray(), false)
        return asOptStringList(r)
    }

    public func armset(key: String, indexs: Array<(Int64, String)>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (kv in indexs) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("ARMSET", a.toArray(), true)
        return asInt(r)
    }

    public func arnext(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("ARNEXT", a.toArray(), false)
        return asInt(r)
    }

    public func arop(key: String, start: Int64, end: Int64, sum!: Bool = false, min!: Bool = false, max!: Bool = false, and!: Bool = false, or!: Bool = false, xor!: Bool = false, matchCmd!: Bool = false, value!: ?String = None, used!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        if (sum) { a.add("SUM") }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (and) { a.add("AND") }
        if (or) { a.add("OR") }
        if (xor) { a.add("XOR") }
        if (matchCmd) { a.add("MATCH") }
        if (let Some(x) <- value) { a.add(elem(x)) }
        if (used) { a.add("USED") }
        let r = this.dispatch("AROP", a.toArray(), false)
        return PendingReply(r)
    }

    public func arring(key: String, size: Int64, values: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(size))
        for (x in values) { a.add(elem(x)) }
        let r = this.dispatch("ARRING", a.toArray(), true)
        return asInt(r)
    }

    public func arscan(key: String, start: Int64, end: Int64, limit!: ?Int64 = None): (Int64, ArrayList<String>) {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        if (let Some(x) <- limit) { a.add("LIMIT"); a.add(elem(x)) }
        let r = this.dispatch("ARSCAN", a.toArray(), false)
        return asCursorList(r)
    }

    public func arseek(key: String, index: Int64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(index))
        let r = this.dispatch("ARSEEK", a.toArray(), true)
        return asInt(r)
    }

    public func arset(key: String, index: Int64, values: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(index))
        for (x in values) { a.add(elem(x)) }
        let r = this.dispatch("ARSET", a.toArray(), true)
        return asInt(r)
    }

    public func asking(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("ASKING", a.toArray(), false)
        return asBool(r)
    }

    public func auth(password: String, username!: ?String = None): Bool {
        let a = ArrayList<String>()
        if (let Some(x) <- username) { a.add(elem(x)) }
        a.add(elem(password))
        let r = this.dispatch("AUTH", a.toArray(), false)
        return asBool(r)
    }

    public func backup(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("BACKUP", a.toArray(), false)
        return PendingReply(r)
    }

    public func backupAbort(): Bool {
        let a = ArrayList<String>()
        a.add("ABORT")
        let r = this.dispatch("BACKUP", a.toArray(), false)
        return asBool(r)
    }

    public func backupCleanup(): Bool {
        let a = ArrayList<String>()
        a.add("CLEANUP")
        let r = this.dispatch("BACKUP", a.toArray(), false)
        return asBool(r)
    }

    public func backupHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("BACKUP", a.toArray(), false)
        return asStringList(r)
    }

    public func backupList(): PendingReply {
        let a = ArrayList<String>()
        a.add("LIST")
        let r = this.dispatch("BACKUP", a.toArray(), false)
        return PendingReply(r)
    }

    public func backupSeal(): Bool {
        let a = ArrayList<String>()
        a.add("SEAL")
        let r = this.dispatch("BACKUP", a.toArray(), false)
        return asBool(r)
    }

    public func backupStart(): Bool {
        let a = ArrayList<String>()
        a.add("START")
        let r = this.dispatch("BACKUP", a.toArray(), false)
        return asBool(r)
    }

    public func backupStatus(): PendingReply {
        let a = ArrayList<String>()
        a.add("STATUS")
        let r = this.dispatch("BACKUP", a.toArray(), false)
        return PendingReply(r)
    }

    public func bfAdd(key: String, item: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(item))
        let r = this.dispatch("BF.ADD", a.toArray(), true)
        return asBool(r)
    }

    public func bfCard(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("BF.CARD", a.toArray(), false)
        return asInt(r)
    }

    public func bfDebug(key: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("BF.DEBUG", a.toArray(), false)
        return asFlatMap(r)
    }

    public func bfExists(key: String, item: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(item))
        let r = this.dispatch("BF.EXISTS", a.toArray(), false)
        return asBool(r)
    }

    public func bfInfo(key: String, capacityCapcaity!: Bool = false, sIZE!: Bool = false, fILTERS!: Bool = false, iTEMS!: Bool = false, eXPANSION!: Bool = false): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (capacityCapcaity) { a.add("CAPACITY") }
        if (sIZE) { a.add("SIZE") }
        if (fILTERS) { a.add("FILTERS") }
        if (iTEMS) { a.add("ITEMS") }
        if (eXPANSION) { a.add("EXPANSION") }
        let r = this.dispatch("BF.INFO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func bfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, error!: ?Float64 = None, expansion!: ?Int64 = None, nocreate!: Bool = false, nonscaling!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- capacity) { a.add("CAPACITY"); a.add(elem(x)) }
        if (let Some(x) <- error) { a.add("ERROR"); a.add(elem(x)) }
        if (let Some(x) <- expansion) { a.add("EXPANSION"); a.add(elem(x)) }
        if (nocreate) { a.add("NOCREATE") }
        if (nonscaling) { a.add("NONSCALING") }
        if (items) { a.add("ITEMS") }
        for (x in items2) { a.add(elem(x)) }
        let r = this.dispatch("BF.INSERT", a.toArray(), true)
        return asBoolList(r)
    }

    public func bfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(iterator))
        a.add(elem(data))
        let r = this.dispatch("BF.LOADCHUNK", a.toArray(), true)
        return asBool(r)
    }

    public func bfMadd(key: String, items: Array<String>): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in items) { a.add(elem(x)) }
        let r = this.dispatch("BF.MADD", a.toArray(), true)
        return asBoolList(r)
    }

    public func bfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in items) { a.add(elem(x)) }
        let r = this.dispatch("BF.MEXISTS", a.toArray(), false)
        return asBoolList(r)
    }

    public func bfReserve(key: String, errorRate: Float64, capacity: Int64, expansion!: ?Int64 = None, nonscaling!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(errorRate))
        a.add(elem(capacity))
        if (let Some(x) <- expansion) { a.add("EXPANSION"); a.add(elem(x)) }
        if (nonscaling) { a.add("NONSCALING") }
        let r = this.dispatch("BF.RESERVE", a.toArray(), true)
        return asBool(r)
    }

    public func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(iterator))
        let r = this.dispatch("BF.SCANDUMP", a.toArray(), false)
        return asCursorBytes(r)
    }

    public func bgrewriteaof(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("BGREWRITEAOF", a.toArray(), false)
        return asBool(r)
    }

    public func bgsave(schedule!: Bool = false): Bool {
        let a = ArrayList<String>()
        if (schedule) { a.add("SCHEDULE") }
        let r = this.dispatch("BGSAVE", a.toArray(), false)
        return asBool(r)
    }

    public func bitconvert(key: String): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("BITCONVERT", a.toArray(), false)
        return PendingReply(r)
    }

    public func bitcount(key: String, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- start) { a.add(elem(x)) }
        if (let Some(x) <- end) { a.add(elem(x)) }
        if (byte) { a.add("BYTE") }
        if (bit) { a.add("BIT") }
        let r = this.dispatch("BITCOUNT", a.toArray(), false)
        return asInt(r)
    }

    public func bitfield(key: String, getEncoding!: ?String = None, getOffset!: ?Int64 = None, wrap!: Bool = false, sat!: Bool = false, fail!: Bool = false, setEncoding!: ?String = None, setOffset!: ?Int64 = None, setValue!: ?Int64 = None, incrbyEncoding!: ?String = None, incrbyOffset!: ?Int64 = None, incrbyIncrement!: ?Int64 = None): ArrayList<?Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let __ov = (if (wrap) { 1 } else { 0 }) + (if (sat) { 1 } else { 0 }) + (if (fail) { 1 } else { 0 })
        if (__ov > 1) { throw RedisErrorException("BITFIELD OVERFLOW accepts only one of wrap/sat/fail") }
        if (getEncoding.isSome() != getOffset.isSome()) { throw RedisErrorException("BITFIELD GET requires both encoding and offset") }
        if (setEncoding.isSome() != setOffset.isSome() || setEncoding.isSome() != setValue.isSome()) { throw RedisErrorException("BITFIELD SET requires encoding, offset and value") }
        if (incrbyEncoding.isSome() != incrbyOffset.isSome() || incrbyEncoding.isSome() != incrbyIncrement.isSome()) { throw RedisErrorException("BITFIELD INCRBY requires encoding, offset and increment") }
        if (let Some(x) <- getEncoding) {
            a.add("GET")
            a.add(elem(x))
            a.add(elem(getOffset.getOrThrow()))
        }
        if (wrap) { a.add("WRAP") }
        if (sat) { a.add("SAT") }
        if (fail) { a.add("FAIL") }
        if (let Some(x) <- setEncoding) {
            a.add("SET")
            a.add(elem(x))
            a.add(elem(setOffset.getOrThrow()))
            a.add(elem(setValue.getOrThrow()))
        }
        if (let Some(x) <- incrbyEncoding) {
            a.add("INCRBY")
            a.add(elem(x))
            a.add(elem(incrbyOffset.getOrThrow()))
            a.add(elem(incrbyIncrement.getOrThrow()))
        }
        let r = this.dispatch("BITFIELD", a.toArray(), true)
        return asOptIntList(r)
    }

    public func bitfieldRo(key: String, encodings!: Array<(String, Int64)> = []): ArrayList<?Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (kv in encodings) {
            a.add("GET")
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("BITFIELD_RO", a.toArray(), false)
        return asOptIntList(r)
    }

    public func bitop(destkey: String, keys: Array<String>, and!: Bool = false, or!: Bool = false, xor!: Bool = false, not!: Bool = false, diff!: Bool = false, diff1!: Bool = false, andor!: Bool = false, one!: Bool = false): Int64 {
        let a = ArrayList<String>()
        if (and) { a.add("AND") }
        if (or) { a.add("OR") }
        if (xor) { a.add("XOR") }
        if (not) { a.add("NOT") }
        if (diff) { a.add("DIFF") }
        if (diff1) { a.add("DIFF1") }
        if (andor) { a.add("ANDOR") }
        if (one) { a.add("ONE") }
        a.add(elem(destkey))
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("BITOP", a.toArray(), true)
        return asInt(r)
    }

    public func bitpos(key: String, bit: Int64, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit2!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(bit))
        if (let Some(x) <- start) { a.add(elem(x)) }
        if (let Some(x) <- end) { a.add(elem(x)) }
        if (byte) { a.add("BYTE") }
        if (bit2) { a.add("BIT") }
        let r = this.dispatch("BITPOS", a.toArray(), false)
        return asInt(r)
    }

    public func bitrangeintarray(key: String, start: Int64, end: Int64, byte!: Bool = false, bit!: Bool = false, limitCount!: ?Int64 = None, zeros!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        if (byte) { a.add("BYTE") }
        if (bit) { a.add("BIT") }
        if (let Some(x) <- limitCount) { a.add("LIMIT"); a.add(elem(x)) }
        if (zeros) { a.add("ZEROS") }
        let r = this.dispatch("BITRANGEINTARRAY", a.toArray(), false)
        return PendingReply(r)
    }

    public func bitroarop(op: String, destkey: String, keys: Array<String>): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(op))
        a.add(elem(destkey))
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("BITROAROP", a.toArray(), false)
        return PendingReply(r)
    }

    public func bless(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("BLESS", a.toArray(), false)
        return PendingReply(r)
    }

    public func blessClear(key: String, noEvict!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("CLEAR")
        a.add(elem(key))
        if (noEvict) { a.add("NO-EVICT") }
        let r = this.dispatch("BLESS", a.toArray(), true)
        return asBool(r)
    }

    public func blessGet(key: String): String {
        let a = ArrayList<String>()
        a.add("GET")
        a.add(elem(key))
        let r = this.dispatch("BLESS", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func blessScan(cursor: Int64, noEvict!: Bool = false, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        let a = ArrayList<String>()
        a.add("SCAN")
        a.add(elem(cursor))
        if (noEvict) { a.add("NO-EVICT") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("BLESS", a.toArray(), false)
        return asCursorList(r)
    }

    public func blessSet(key: String, noEvict!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("SET")
        a.add(elem(key))
        if (noEvict) { a.add("NO-EVICT") }
        let r = this.dispatch("BLESS", a.toArray(), true)
        return asBool(r)
    }

    public func blmove(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        if (left) { a.add("LEFT") }
        if (right) { a.add("RIGHT") }
        if (left2) { a.add("LEFT") }
        if (right2) { a.add("RIGHT") }
        a.add(elem(timeout))
        let r = this.dispatch("BLMOVE", a.toArray(), true)
        return asString(r)
    }

    public func blmovem(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        if (left) { a.add("LEFT") }
        if (right) { a.add("RIGHT") }
        if (left2) { a.add("LEFT") }
        if (right2) { a.add("RIGHT") }
        a.add(elem(timeout))
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- exactly) { a.add("EXACTLY"); a.add(elem(x)) }
        if (obo) { a.add("OBO") }
        if (bulk) { a.add("BULK") }
        let r = this.dispatch("BLMOVEM", a.toArray(), true)
        return asOptStringList(r)
    }

    public func blmpop(timeout: Duration, keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        let a = ArrayList<String>()
        a.add(elem(timeout))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (left) { a.add("LEFT") }
        if (right) { a.add("RIGHT") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("BLMPOP", a.toArray(), true)
        return asOptKeyList(r)
    }

    public func blpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        a.add(elem(timeout))
        let r = this.dispatch("BLPOP", a.toArray(), true)
        return asOptStringString(r)
    }

    public func brpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        a.add(elem(timeout))
        let r = this.dispatch("BRPOP", a.toArray(), true)
        return asOptStringString(r)
    }

    public func brpoplpush(source: String, destination: String, timeout: Duration): ?String {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        a.add(elem(timeout))
        let r = this.dispatch("BRPOPLPUSH", a.toArray(), true)
        return asString(r)
    }

    public func bzmove(source: String, destination: String, timeout: Duration, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?String {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        a.add(elem(timeout))
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("BZMOVE", a.toArray(), true)
        return asString(r)
    }

    public func bzmpop(timeout: Duration, keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        let a = ArrayList<String>()
        a.add(elem(timeout))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("BZMPOP", a.toArray(), true)
        return asOptKeyScored(r)
    }

    public func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        a.add(elem(timeout))
        let r = this.dispatch("BZPOPMAX", a.toArray(), true)
        return asOptStringFloat(r)
    }

    public func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        a.add(elem(timeout))
        let r = this.dispatch("BZPOPMIN", a.toArray(), true)
        return asOptStringFloat(r)
    }

    public func cfAdd(key: String, item: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(item))
        let r = this.dispatch("CF.ADD", a.toArray(), true)
        return asBool(r)
    }

    public func cfAddnx(key: String, item: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(item))
        let r = this.dispatch("CF.ADDNX", a.toArray(), true)
        return asBool(r)
    }

    public func cfCompact(key: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("CF.COMPACT", a.toArray(), false)
        return asBool(r)
    }

    public func cfCount(key: String, item: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(item))
        let r = this.dispatch("CF.COUNT", a.toArray(), false)
        return asInt(r)
    }

    public func cfDebug(key: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("CF.DEBUG", a.toArray(), false)
        return asFlatMap(r)
    }

    public func cfDel(key: String, item: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(item))
        let r = this.dispatch("CF.DEL", a.toArray(), true)
        return asBool(r)
    }

    public func cfExists(key: String, item: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(item))
        let r = this.dispatch("CF.EXISTS", a.toArray(), false)
        return asBool(r)
    }

    public func cfInfo(key: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("CF.INFO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func cfInsert(key: String, items2: Array<String>, capacity!: Bool = false, capacity2!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (capacity) { a.add("CAPACITY") }
        if (let Some(x) <- capacity2) { a.add(elem(x)) }
        if (nocreate) { a.add("NOCREATE") }
        if (items) { a.add("ITEMS") }
        for (x in items2) { a.add(elem(x)) }
        let r = this.dispatch("CF.INSERT", a.toArray(), true)
        return asBoolList(r)
    }

    public func cfInsertnx(key: String, items2: Array<String>, capacity!: Bool = false, capacity2!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (capacity) { a.add("CAPACITY") }
        if (let Some(x) <- capacity2) { a.add(elem(x)) }
        if (nocreate) { a.add("NOCREATE") }
        if (items) { a.add("ITEMS") }
        for (x in items2) { a.add(elem(x)) }
        let r = this.dispatch("CF.INSERTNX", a.toArray(), true)
        return asBoolList(r)
    }

    public func cfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(iterator))
        a.add(elem(data))
        let r = this.dispatch("CF.LOADCHUNK", a.toArray(), true)
        return asBool(r)
    }

    public func cfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in items) { a.add(elem(x)) }
        let r = this.dispatch("CF.MEXISTS", a.toArray(), false)
        return asBoolList(r)
    }

    public func cfReserve(key: String, capacity: Int64, bucketsize!: ?Int64 = None, maxiterations!: ?Int64 = None, expansion!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(capacity))
        if (let Some(x) <- bucketsize) { a.add("BUCKETSIZE"); a.add(elem(x)) }
        if (let Some(x) <- maxiterations) { a.add("MAXITERATIONS"); a.add(elem(x)) }
        if (let Some(x) <- expansion) { a.add("EXPANSION"); a.add(elem(x)) }
        let r = this.dispatch("CF.RESERVE", a.toArray(), true)
        return asBool(r)
    }

    public func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(iterator))
        let r = this.dispatch("CF.SCANDUMP", a.toArray(), false)
        return asCursorBytes(r)
    }

    public func client(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return PendingReply(r)
    }

    public func clientCaching(yes!: Bool = false, no!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("CACHING")
        if (yes) { a.add("YES") }
        if (no) { a.add("NO") }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func clientGetname(): ?String {
        let a = ArrayList<String>()
        a.add("GETNAME")
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asString(r)
    }

    public func clientGetredir(): Int64 {
        let a = ArrayList<String>()
        a.add("GETREDIR")
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asInt(r)
    }

    public func clientHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asStringList(r)
    }

    public func clientId(): String {
        let a = ArrayList<String>()
        a.add("ID")
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func clientInfo(): String {
        let a = ArrayList<String>()
        a.add("INFO")
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func clientKill(oldFormat!: ?String = None, idClientId!: ?Int64 = None, normal!: Bool = false, master!: Bool = false, slave!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, username!: ?String = None, addr!: ?String = None, laddr!: ?String = None, yes!: Bool = false, no!: Bool = false, maxage!: ?Int64 = None): Int64 {
        let a = ArrayList<String>()
        a.add("KILL")
        if (let Some(x) <- oldFormat) { a.add(elem(x)) }
        if (let Some(x) <- idClientId) { a.add("ID"); a.add(elem(x)) }
        if (normal) { a.add("NORMAL") }
        if (master) { a.add("MASTER") }
        if (slave) { a.add("SLAVE") }
        if (replica) { a.add("REPLICA") }
        if (pubsub) { a.add("PUBSUB") }
        if (let Some(x) <- username) { a.add("USER"); a.add(elem(x)) }
        if (let Some(x) <- addr) { a.add("ADDR"); a.add(elem(x)) }
        if (let Some(x) <- laddr) { a.add("LADDR"); a.add(elem(x)) }
        if (yes) { a.add("YES") }
        if (no) { a.add("NO") }
        if (let Some(x) <- maxage) { a.add("MAXAGE"); a.add(elem(x)) }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asInt(r)
    }

    public func clientList(normal!: Bool = false, master!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, idClientIds!: Array<Int64> = []): String {
        let a = ArrayList<String>()
        a.add("LIST")
        if (normal) { a.add("NORMAL") }
        if (master) { a.add("MASTER") }
        if (replica) { a.add("REPLICA") }
        if (pubsub) { a.add("PUBSUB") }
        if (idClientIds.size > 0) {
            a.add("ID")
            for (x in idClientIds) { a.add(elem(x)) }
        }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func clientNoEvict(on!: Bool = false, off!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("NO-EVICT")
        if (on) { a.add("ON") }
        if (off) { a.add("OFF") }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func clientNoTouch(on!: Bool = false, off!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("NO-TOUCH")
        if (on) { a.add("ON") }
        if (off) { a.add("OFF") }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func clientPause(timeout: Duration, write!: Bool = false, all!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("PAUSE")
        a.add(elem(timeout))
        if (write) { a.add("WRITE") }
        if (all) { a.add("ALL") }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func clientReply(on!: Bool = false, off!: Bool = false, skip!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("REPLY")
        if (on) { a.add("ON") }
        if (off) { a.add("OFF") }
        if (skip) { a.add("SKIP") }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func clientSetinfo(libname!: ?String = None, libver!: ?String = None): Bool {
        let a = ArrayList<String>()
        a.add("SETINFO")
        if (let Some(x) <- libname) { a.add("LIB-NAME"); a.add(elem(x)) }
        if (let Some(x) <- libver) { a.add("LIB-VER"); a.add(elem(x)) }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func clientSetname(connectionName: String): Bool {
        let a = ArrayList<String>()
        a.add("SETNAME")
        a.add(elem(connectionName))
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func clientTracking(on!: Bool = false, off!: Bool = false, redirectClientId!: ?Int64 = None, prefixs!: Array<String> = [], bcast!: Bool = false, optin!: Bool = false, optout!: Bool = false, noloop!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("TRACKING")
        if (on) { a.add("ON") }
        if (off) { a.add("OFF") }
        if (let Some(x) <- redirectClientId) { a.add("REDIRECT"); a.add(elem(x)) }
        if (prefixs.size > 0) {
            a.add("PREFIX")
            for (x in prefixs) { a.add(elem(x)) }
        }
        if (bcast) { a.add("BCAST") }
        if (optin) { a.add("OPTIN") }
        if (optout) { a.add("OPTOUT") }
        if (noloop) { a.add("NOLOOP") }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func clientTrackinginfo(): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add("TRACKINGINFO")
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asFlatMap(r)
    }

    public func clientUnblock(clientId: Int64, timeout!: ?Duration = None, error!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add("UNBLOCK")
        a.add(elem(clientId))
        if (let Some(x) <- timeout) { a.add("TIMEOUT"); a.add(elem(x)) }
        if (error) { a.add("ERROR") }
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asInt(r)
    }

    public func clientUnpause(): Bool {
        let a = ArrayList<String>()
        a.add("UNPAUSE")
        let r = this.dispatch("CLIENT", a.toArray(), false)
        return asBool(r)
    }

    public func cluster(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return PendingReply(r)
    }

    public func clusterAddslots(slots: Array<Int64>): Bool {
        let a = ArrayList<String>()
        a.add("ADDSLOTS")
        for (x in slots) { a.add(elem(x)) }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        let a = ArrayList<String>()
        a.add("ADDSLOTSRANGE")
        for (kv in startSlots) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterBumpepoch(): Bool {
        let a = ArrayList<String>()
        a.add("BUMPEPOCH")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterCountFailureReports(nodeId: String): Int64 {
        let a = ArrayList<String>()
        a.add("COUNT-FAILURE-REPORTS")
        a.add(elem(nodeId))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asInt(r)
    }

    public func clusterCountkeysinslot(slot: Int64): Int64 {
        let a = ArrayList<String>()
        a.add("COUNTKEYSINSLOT")
        a.add(elem(slot))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asInt(r)
    }

    public func clusterDelslots(slots: Array<Int64>): Bool {
        let a = ArrayList<String>()
        a.add("DELSLOTS")
        for (x in slots) { a.add(elem(x)) }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        let a = ArrayList<String>()
        a.add("DELSLOTSRANGE")
        for (kv in startSlots) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterFailover(force!: Bool = false, takeover!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("FAILOVER")
        if (force) { a.add("FORCE") }
        if (takeover) { a.add("TAKEOVER") }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterFlushslots(): Bool {
        let a = ArrayList<String>()
        a.add("FLUSHSLOTS")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterForget(nodeId: String): Bool {
        let a = ArrayList<String>()
        a.add("FORGET")
        a.add(elem(nodeId))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterGetkeysinslot(slot: Int64, count: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("GETKEYSINSLOT")
        a.add(elem(slot))
        a.add(elem(count))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asStringList(r)
    }

    public func clusterHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asStringList(r)
    }

    public func clusterInfo(): String {
        let a = ArrayList<String>()
        a.add("INFO")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func clusterKeyslot(key: String): String {
        let a = ArrayList<String>()
        a.add("KEYSLOT")
        a.add(elem(key))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func clusterLinks(): PendingReply {
        let a = ArrayList<String>()
        a.add("LINKS")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return PendingReply(r)
    }

    public func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add("MEET")
        a.add(elem(ip))
        a.add(elem(port))
        if (let Some(x) <- clusterBusPort) { a.add(elem(x)) }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterMigration(startSlots!: Array<(Int64, Int64)> = [], idTaskId!: ?String = None, all!: Bool = false, idTaskId2!: ?String = None, all2!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        a.add("MIGRATION")
        for (kv in startSlots) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- idTaskId) { a.add("ID"); a.add(elem(x)) }
        if (all) { a.add("ALL") }
        if (let Some(x) <- idTaskId2) { a.add("ID"); a.add(elem(x)) }
        if (all2) { a.add("ALL") }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return PendingReply(r)
    }

    public func clusterMyid(): String {
        let a = ArrayList<String>()
        a.add("MYID")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func clusterMyshardid(): String {
        let a = ArrayList<String>()
        a.add("MYSHARDID")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func clusterNodes(): String {
        let a = ArrayList<String>()
        a.add("NODES")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func clusterReplicas(nodeId: String): ArrayList<ClusterNode> {
        let a = ArrayList<String>()
        a.add("REPLICAS")
        a.add(elem(nodeId))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asClusterNodes(r)
    }

    public func clusterReplicate(nodeId: String): Bool {
        let a = ArrayList<String>()
        a.add("REPLICATE")
        a.add(elem(nodeId))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterReset(hard!: Bool = false, soft!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("RESET")
        if (hard) { a.add("HARD") }
        if (soft) { a.add("SOFT") }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterSaveconfig(): Bool {
        let a = ArrayList<String>()
        a.add("SAVECONFIG")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterSetConfigEpoch(configEpoch: Int64): Bool {
        let a = ArrayList<String>()
        a.add("SET-CONFIG-EPOCH")
        a.add(elem(configEpoch))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterSetslot(slot: Int64, importing!: ?String = None, migrating!: ?String = None, node!: ?String = None, stable!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("SETSLOT")
        a.add(elem(slot))
        if (let Some(x) <- importing) { a.add("IMPORTING"); a.add(elem(x)) }
        if (let Some(x) <- migrating) { a.add("MIGRATING"); a.add(elem(x)) }
        if (let Some(x) <- node) { a.add("NODE"); a.add(elem(x)) }
        if (stable) { a.add("STABLE") }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func clusterShards(): PendingReply {
        let a = ArrayList<String>()
        a.add("SHARDS")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return PendingReply(r)
    }

    public func clusterSlaves(nodeId: String): ArrayList<ClusterNode> {
        let a = ArrayList<String>()
        a.add("SLAVES")
        a.add(elem(nodeId))
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asClusterNodes(r)
    }

    public func clusterSlotStats(slotsrangeStartSlot!: ?Int64 = None, slotsrangeEndSlot!: ?Int64 = None, orderbyMetric!: ?String = None, orderbyLimit!: ?Int64 = None, orderbyAsc!: Bool = false, orderbyDesc!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        a.add("SLOT-STATS")
        if ((slotsrangeStartSlot.isSome() || slotsrangeEndSlot.isSome())) {
            a.add("SLOTSRANGE")
            if (let Some(x) <- slotsrangeStartSlot) { a.add(elem(x)) }
            if (let Some(x) <- slotsrangeEndSlot) { a.add(elem(x)) }
        }
        if ((orderbyMetric.isSome() || orderbyLimit.isSome() || orderbyAsc || orderbyDesc)) {
            a.add("ORDERBY")
            if (let Some(x) <- orderbyMetric) { a.add(elem(x)) }
            if (let Some(x) <- orderbyLimit) { a.add("LIMIT"); a.add(elem(x)) }
            if (orderbyAsc) { a.add("ASC") }
            if (orderbyDesc) { a.add("DESC") }
        }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return PendingReply(r)
    }

    public func clusterSlots(): ArrayList<ClusterSlot> {
        let a = ArrayList<String>()
        a.add("SLOTS")
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asClusterSlots(r)
    }

    public func clusterSyncslots(taskIds!: Array<(String, String)> = [], rdbchannelTaskId!: ?String = None, snapshotEof!: Bool = false, streamEof!: Bool = false, ackState!: ?String = None, ackOffset!: ?Int64 = None, failError!: ?String = None, confOptions!: Array<String> = [], confValues!: Array<String> = []): Bool {
        let a = ArrayList<String>()
        a.add("SYNCSLOTS")
        for (kv in taskIds) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- rdbchannelTaskId) { a.add("RDBCHANNEL"); a.add(elem(x)) }
        if (snapshotEof) { a.add("SNAPSHOT-EOF") }
        if (streamEof) { a.add("STREAM-EOF") }
        if ((ackState.isSome() || ackOffset.isSome())) {
            a.add("ACK")
            if (let Some(x) <- ackState) { a.add(elem(x)) }
            if (let Some(x) <- ackOffset) { a.add(elem(x)) }
        }
        if (let Some(x) <- failError) { a.add("FAIL"); a.add(elem(x)) }
        if ((confOptions.size > 0 || confValues.size > 0)) {
            a.add("CONF")
            for (x in confOptions) { a.add(elem(x)) }
            for (x in confValues) { a.add(elem(x)) }
        }
        let r = this.dispatch("CLUSTER", a.toArray(), false)
        return asBool(r)
    }

    public func cmsIncrby(key: String, items: Array<(String, Int64)>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (kv in items) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("CMS.INCRBY", a.toArray(), true)
        return asInt(r)
    }

    public func cmsInfo(key: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("CMS.INFO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func cmsInitbydim(key: String, width: Int64, depth: Int64, cellSize!: Bool = false, size!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(width))
        a.add(elem(depth))
        if (cellSize) { a.add("CELL_SIZE") }
        if (let Some(x) <- size) { a.add(elem(x)) }
        let r = this.dispatch("CMS.INITBYDIM", a.toArray(), true)
        return asBool(r)
    }

    public func cmsInitbyprob(key: String, error: Float64, probability: Float64, cellSize!: Bool = false, size!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(error))
        a.add(elem(probability))
        if (cellSize) { a.add("CELL_SIZE") }
        if (let Some(x) <- size) { a.add(elem(x)) }
        let r = this.dispatch("CMS.INITBYPROB", a.toArray(), true)
        return asBool(r)
    }

    public func cmsMerge(key: String, sources: Array<String>, weights!: Bool = false, weights2!: Array<Float64> = []): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(sources.size.toString())
        for (x in sources) { a.add(elem(x)) }
        if (weights) { a.add("WEIGHTS") }
        for (x in weights2) { a.add(elem(x)) }
        let r = this.dispatch("CMS.MERGE", a.toArray(), true)
        return asBool(r)
    }

    public func cmsQuery(key: String, items: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in items) { a.add(elem(x)) }
        let r = this.dispatch("CMS.QUERY", a.toArray(), false)
        return asInt(r)
    }

    public func command(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("COMMAND", a.toArray(), false)
        return PendingReply(r)
    }

    public func commandCount(): Int64 {
        let a = ArrayList<String>()
        a.add("COUNT")
        let r = this.dispatch("COMMAND", a.toArray(), false)
        return asInt(r)
    }

    public func commandDocs(commandNames!: Array<String> = []): PendingReply {
        let a = ArrayList<String>()
        a.add("DOCS")
        for (x in commandNames) { a.add(elem(x)) }
        let r = this.dispatch("COMMAND", a.toArray(), false)
        return PendingReply(r)
    }

    public func commandGetkeys(command: String, args!: Array<String> = []): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("GETKEYS")
        a.add(elem(command))
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("COMMAND", a.toArray(), false)
        return asStringList(r)
    }

    public func commandGetkeysandflags(command: String, args!: Array<String> = []): PendingReply {
        let a = ArrayList<String>()
        a.add("GETKEYSANDFLAGS")
        a.add(elem(command))
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("COMMAND", a.toArray(), false)
        return PendingReply(r)
    }

    public func commandHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("COMMAND", a.toArray(), false)
        return asStringList(r)
    }

    public func commandInfo(commandNames!: Array<String> = []): PendingReply {
        let a = ArrayList<String>()
        a.add("INFO")
        for (x in commandNames) { a.add(elem(x)) }
        let r = this.dispatch("COMMAND", a.toArray(), false)
        return PendingReply(r)
    }

    public func commandList(moduleName!: ?String = None, aclcatCategory!: ?String = None, pattern!: ?String = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("LIST")
        if (let Some(x) <- moduleName) { a.add("MODULE"); a.add(elem(x)) }
        if (let Some(x) <- aclcatCategory) { a.add("ACLCAT"); a.add(elem(x)) }
        if (let Some(x) <- pattern) { a.add("PATTERN"); a.add(elem(x)) }
        let r = this.dispatch("COMMAND", a.toArray(), false)
        return asStringList(r)
    }

    public func config(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("CONFIG", a.toArray(), false)
        return PendingReply(r)
    }

    public func configGet(parameters: Array<String>): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add("GET")
        for (x in parameters) { a.add(elem(x)) }
        let r = this.dispatch("CONFIG", a.toArray(), false)
        return asFlatMap(r)
    }

    public func configHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("CONFIG", a.toArray(), false)
        return asStringList(r)
    }

    public func configResetstat(): Bool {
        let a = ArrayList<String>()
        a.add("RESETSTAT")
        let r = this.dispatch("CONFIG", a.toArray(), false)
        return asBool(r)
    }

    public func configRewrite(): Bool {
        let a = ArrayList<String>()
        a.add("REWRITE")
        let r = this.dispatch("CONFIG", a.toArray(), false)
        return asBool(r)
    }

    public func configSet(parameters: Array<(String, String)>): Bool {
        let a = ArrayList<String>()
        a.add("SET")
        for (kv in parameters) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("CONFIG", a.toArray(), false)
        return asBool(r)
    }

    public func copy(source: String, destination: String, dbDestinationDb!: ?Int64 = None, replace!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        if (let Some(x) <- dbDestinationDb) { a.add("DB"); a.add(elem(x)) }
        if (replace) { a.add("REPLACE") }
        let r = this.dispatch("COPY", a.toArray(), true)
        return asBool(r)
    }

    public func debug(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("DEBUG", a.toArray(), false)
        return PendingReply(r)
    }

    public func decr(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("DECR", a.toArray(), true)
        return asInt(r)
    }

    public func decrby(key: String, decrement: Int64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(decrement))
        let r = this.dispatch("DECRBY", a.toArray(), true)
        return asInt(r)
    }

    public func del(keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("DEL", a.toArray(), true)
        return asInt(r)
    }

    public func delex(key: String, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- ifeqValue) { a.add("IFEQ"); a.add(elem(x)) }
        if (let Some(x) <- ifneValue) { a.add("IFNE"); a.add(elem(x)) }
        if (let Some(x) <- ifdeqDigest) { a.add("IFDEQ"); a.add(elem(x)) }
        if (let Some(x) <- ifdneDigest) { a.add("IFDNE"); a.add(elem(x)) }
        let r = this.dispatch("DELEX", a.toArray(), true)
        return asBool(r)
    }

    public func digest(key: String): String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("DIGEST", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func discard(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("DISCARD", a.toArray(), false)
        return asBool(r)
    }

    public func dump(key: String): String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("DUMP", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func echo(message: String): String {
        let a = ArrayList<String>()
        a.add(elem(message))
        let r = this.dispatch("ECHO", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func eval(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let a = ArrayList<String>()
        a.add(elem(script))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("EVAL", a.toArray(), false)
        return asLuaValue(r)
    }

    public func evalsha(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let a = ArrayList<String>()
        a.add(elem(sha1))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("EVALSHA", a.toArray(), false)
        return asLuaValue(r)
    }

    public func evalshaRo(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let a = ArrayList<String>()
        a.add(elem(sha1))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("EVALSHA_RO", a.toArray(), false)
        return asLuaValue(r)
    }

    public func evalRo(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let a = ArrayList<String>()
        a.add(elem(script))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("EVAL_RO", a.toArray(), false)
        return asLuaValue(r)
    }

    public func exec(): PendingReply {
        let a = ArrayList<String>()
        let r = this.dispatch("EXEC", a.toArray(), false)
        return PendingReply(r)
    }

    public func exists(keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("EXISTS", a.toArray(), false)
        return asInt(r)
    }

    public func expire(key: String, seconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(seconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        let r = this.dispatch("EXPIRE", a.toArray(), true)
        return asBool(r)
    }

    public func expireat(key: String, unixTimeSeconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(unixTimeSeconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        let r = this.dispatch("EXPIREAT", a.toArray(), true)
        return asBool(r)
    }

    public func expiretime(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("EXPIRETIME", a.toArray(), false)
        return asInt(r)
    }

    public func failover(toHost!: ?String = None, toPort!: ?Int64 = None, toForce!: Bool = false, abort!: Bool = false, timeoutMilliseconds!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        if ((toHost.isSome() || toPort.isSome() || toForce)) {
            a.add("TO")
            if (let Some(x) <- toHost) { a.add(elem(x)) }
            if (let Some(x) <- toPort) { a.add(elem(x)) }
            if (toForce) { a.add("FORCE") }
        }
        if (abort) { a.add("ABORT") }
        if (let Some(x) <- timeoutMilliseconds) { a.add("TIMEOUT"); a.add(elem(x)) }
        let r = this.dispatch("FAILOVER", a.toArray(), false)
        return asBool(r)
    }

    public func fcall(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let a = ArrayList<String>()
        a.add(elem(function))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("FCALL", a.toArray(), false)
        return asLuaValue(r)
    }

    public func fcallRo(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let a = ArrayList<String>()
        a.add(elem(function))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("FCALL_RO", a.toArray(), false)
        return asLuaValue(r)
    }

    public func flushdb(async!: Bool = false, sync!: Bool = false): Bool {
        let a = ArrayList<String>()
        if (async) { a.add("ASYNC") }
        if (sync) { a.add("SYNC") }
        let r = this.dispatch("FLUSHDB", a.toArray(), true)
        return asBool(r)
    }

    public func ftAggregate(index: String, query: String, verbatim!: Bool = false, counts!: Array<(String, String)> = [], timeout!: ?Duration = None, loadall!: Bool = false, groupbyNargs!: ?Int64 = None, propertys!: Array<String> = [], reduceToken!: Bool = false, count!: Bool = false, countDistinct!: Bool = false, countDistinctish!: Bool = false, sum!: Bool = false, min!: Bool = false, max!: Bool = false, avg!: Bool = false, stddev!: Bool = false, quantile!: Bool = false, tolist!: Bool = false, firstValue!: Bool = false, randomSample!: Bool = false, nargs!: ?Int64 = None, args!: Array<String> = [], collectToken!: Bool = false, nargs2!: ?Int64 = None, fieldsFields!: Array<String> = [], fieldsall!: Bool = false, sortbyToken!: Bool = false, nargs3!: ?Int64 = None, fields!: Array<(String, String)> = [], limitToken!: Bool = false, offset!: ?Int64 = None, count2!: ?Int64 = None, distinct!: Bool = false, asCmdName!: ?String = None, sortbyNargs!: ?Int64 = None, propertys2!: Array<(String, String)> = [], maxNum!: ?Int64 = None, expressions!: Array<(String, String)> = [], limit!: Bool = false, offset2!: ?Int64 = None, num!: ?Int64 = None, filter!: ?String = None, withcursor!: Bool = false, countReadSize!: ?Int64 = None, maxidleIdleTime!: ?Int64 = None, params!: Bool = false, nargs4!: ?Int64 = None, names!: Array<(String, String)> = [], dialect!: ?Int64 = None): ArrayList<HashMap<String, String>> {
        let a = ArrayList<String>()
        a.add(elem(index))
        a.add(elem(query))
        if (verbatim) { a.add("VERBATIM") }
        for (kv in counts) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- timeout) { a.add("TIMEOUT"); a.add(elem(x)) }
        if (loadall) { a.add("LOAD *") }
        if (let Some(x) <- groupbyNargs) { a.add("GROUPBY"); a.add(elem(x)) }
        for (x in propertys) { a.add(elem(x)) }
        if (reduceToken) { a.add("REDUCE") }
        if (count) { a.add("COUNT") }
        if (countDistinct) { a.add("COUNT_DISTINCT") }
        if (countDistinctish) { a.add("COUNT_DISTINCTISH") }
        if (sum) { a.add("SUM") }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (avg) { a.add("AVG") }
        if (stddev) { a.add("STDDEV") }
        if (quantile) { a.add("QUANTILE") }
        if (tolist) { a.add("TOLIST") }
        if (firstValue) { a.add("FIRST_VALUE") }
        if (randomSample) { a.add("RANDOM_SAMPLE") }
        if (let Some(x) <- nargs) { a.add(elem(x)) }
        for (x in args) { a.add(elem(x)) }
        if (collectToken) { a.add("COLLECT") }
        if (let Some(x) <- nargs2) { a.add(elem(x)) }
        if ((fieldsFields.size > 0 || fieldsFields.size > 0)) {
            a.add("FIELDS")
            a.add(fieldsFields.size.toString())
            for (x in fieldsFields) { a.add(elem(x)) }
        }
        if (fieldsall) { a.add("FIELDS *") }
        if (sortbyToken) { a.add("SORTBY") }
        if (let Some(x) <- nargs3) { a.add(elem(x)) }
        for (kv in fields) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (limitToken) { a.add("LIMIT") }
        if (let Some(x) <- offset) { a.add(elem(x)) }
        if (let Some(x) <- count2) { a.add(elem(x)) }
        if (distinct) { a.add("DISTINCT") }
        if (let Some(x) <- asCmdName) { a.add("AS"); a.add(elem(x)) }
        if (let Some(x) <- sortbyNargs) { a.add("SORTBY"); a.add(elem(x)) }
        for (kv in propertys2) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- maxNum) { a.add("MAX"); a.add(elem(x)) }
        for (kv in expressions) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (limit) { a.add("LIMIT") }
        if (let Some(x) <- offset2) { a.add(elem(x)) }
        if (let Some(x) <- num) { a.add(elem(x)) }
        if (let Some(x) <- filter) { a.add("FILTER"); a.add(elem(x)) }
        if (withcursor) { a.add("WITHCURSOR") }
        if (let Some(x) <- countReadSize) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- maxidleIdleTime) { a.add("MAXIDLE"); a.add(elem(x)) }
        if (params) { a.add("PARAMS") }
        if (let Some(x) <- nargs4) { a.add(elem(x)) }
        for (kv in names) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- dialect) { a.add("DIALECT"); a.add(elem(x)) }
        let r = this.dispatch("FT.AGGREGATE", a.toArray(), false)
        return asFlatMapList(r)
    }

    public func ftAliasadd(alias: String, index: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(alias))
        a.add(elem(index))
        let r = this.dispatch("FT.ALIASADD", a.toArray(), true)
        return asBool(r)
    }

    public func ftAliasdel(alias: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(alias))
        let r = this.dispatch("FT.ALIASDEL", a.toArray(), true)
        return asBool(r)
    }

    public func ftAliaslist(index: String): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(index))
        let r = this.dispatch("FT.ALIASLIST", a.toArray(), false)
        return asStringList(r)
    }

    public func ftAliasupdate(alias: String, index: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(alias))
        a.add(elem(index))
        let r = this.dispatch("FT.ALIASUPDATE", a.toArray(), true)
        return asBool(r)
    }

    public func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(index))
        if (skipinitialscan) { a.add("SKIPINITIALSCAN") }
        if (schema) { a.add("SCHEMA") }
        if (add) { a.add("ADD") }
        a.add(elem(field))
        a.add(elem(options))
        let r = this.dispatch("FT.ALTER", a.toArray(), true)
        return asBool(r)
    }

    public func ftConfigGet(option: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add("GET")
        a.add(elem(option))
        let r = this.dispatch("FT.CONFIG", a.toArray(), false)
        return asFlatMap(r)
    }

    public func ftConfigHelp(option: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add("HELP")
        a.add(elem(option))
        let r = this.dispatch("FT.CONFIG", a.toArray(), false)
        return asFlatMap(r)
    }

    public func ftConfigSet(option: String, value: String): Bool {
        let a = ArrayList<String>()
        a.add("SET")
        a.add(elem(option))
        a.add(elem(value))
        let r = this.dispatch("FT.CONFIG", a.toArray(), true)
        return asBool(r)
    }

    public func ftCreate(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, iNDEXEMPTY!: Bool = false, indexmissing!: Bool = false, sortable!: Bool = false, uNF!: Bool = false, noindex!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(index))
        if (hash) { a.add("HASH") }
        if (json) { a.add("JSON") }
        if (enable) { a.add("ENABLE") }
        if (disable) { a.add("DISABLE") }
        if ((prefixs.size > 0 || prefixs.size > 0)) {
            a.add("PREFIX")
            a.add(prefixs.size.toString())
            for (x in prefixs) { a.add(elem(x)) }
        }
        if (let Some(x) <- filter) { a.add("FILTER"); a.add(elem(x)) }
        if (let Some(x) <- languageDefaultLang) { a.add("LANGUAGE"); a.add(elem(x)) }
        if (let Some(x) <- languageFieldLangAttribute) { a.add("LANGUAGE_FIELD"); a.add(elem(x)) }
        if (let Some(x) <- scoreDefaultScore) { a.add("SCORE"); a.add(elem(x)) }
        if (let Some(x) <- scoreFieldScoreAttribute) { a.add("SCORE_FIELD"); a.add(elem(x)) }
        if (let Some(x) <- payloadFieldPayloadAttribute) { a.add("PAYLOAD_FIELD"); a.add(elem(x)) }
        if (maxtextfields) { a.add("MAXTEXTFIELDS") }
        if (let Some(x) <- temporarySeconds) { a.add("TEMPORARY"); a.add(elem(x)) }
        if (nooffsets) { a.add("NOOFFSETS") }
        if (nohl) { a.add("NOHL") }
        if (nofields) { a.add("NOFIELDS") }
        if (nofreqs) { a.add("NOFREQS") }
        if ((stopwordsStopwords.size > 0 || stopwordsStopwords.size > 0)) {
            a.add("STOPWORDS")
            a.add(stopwordsStopwords.size.toString())
            for (x in stopwordsStopwords) { a.add(elem(x)) }
        }
        if (skipinitialscan) { a.add("SKIPINITIALSCAN") }
        if (schema) { a.add("SCHEMA") }
        a.add(elem(fieldName))
        if (let Some(x) <- asCmdAlias) { a.add("AS"); a.add(elem(x)) }
        if (text) { a.add("TEXT") }
        if (tag) { a.add("TAG") }
        if (numeric) { a.add("NUMERIC") }
        if (geo) { a.add("GEO") }
        if (geoshape) { a.add("GEOSHAPE") }
        if (vector) { a.add("VECTOR") }
        if (withsuffixtrie) { a.add("WITHSUFFIXTRIE") }
        if (iNDEXEMPTY) { a.add("INDEXEMPTY") }
        if (indexmissing) { a.add("INDEXMISSING") }
        if (sortable) { a.add("SORTABLE") }
        if (uNF) { a.add("UNF") }
        if (noindex) { a.add("NOINDEX") }
        let r = this.dispatch("FT.CREATE", a.toArray(), true)
        return asBool(r)
    }

    public func ftCursorDel(index: String, cursorId: Int64): Int64 {
        let a = ArrayList<String>()
        a.add("DEL")
        a.add(elem(index))
        a.add(elem(cursorId))
        let r = this.dispatch("FT.CURSOR", a.toArray(), false)
        return asInt(r)
    }

    public func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64 = None): PendingReply {
        let a = ArrayList<String>()
        a.add("READ")
        a.add(elem(index))
        a.add(elem(cursorId))
        if (let Some(x) <- countReadSize) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("FT.CURSOR", a.toArray(), false)
        return PendingReply(r)
    }

    public func ftDictadd(dict: String, terms: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(dict))
        for (x in terms) { a.add(elem(x)) }
        let r = this.dispatch("FT.DICTADD", a.toArray(), true)
        return asInt(r)
    }

    public func ftDictdel(dict: String, terms: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(dict))
        for (x in terms) { a.add(elem(x)) }
        let r = this.dispatch("FT.DICTDEL", a.toArray(), true)
        return asInt(r)
    }

    public func ftDictdump(dict: String): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(dict))
        let r = this.dispatch("FT.DICTDUMP", a.toArray(), false)
        return asStringList(r)
    }

    public func ftDropindex(index: String, ddDeleteDocs!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(index))
        if (ddDeleteDocs) { a.add("DD") }
        let r = this.dispatch("FT.DROPINDEX", a.toArray(), true)
        return asBool(r)
    }

    public func ftExplain(index: String, query: String, dialect!: ?Int64 = None): String {
        let a = ArrayList<String>()
        a.add(elem(index))
        a.add(elem(query))
        if (let Some(x) <- dialect) { a.add("DIALECT"); a.add(elem(x)) }
        let r = this.dispatch("FT.EXPLAIN", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func ftExplaincli(index: String, query: String, dialect!: ?Int64 = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(index))
        a.add(elem(query))
        if (let Some(x) <- dialect) { a.add("DIALECT"); a.add(elem(x)) }
        let r = this.dispatch("FT.EXPLAINCLI", a.toArray(), false)
        return asStringList(r)
    }

    public func ftHybrid(index: String, query: String, field: String, vector: String, search!: Bool = false, scorer!: ?String = None, yieldScoreAs!: ?String = None, vsim!: Bool = false, knn!: Bool = false, count!: ?Int64 = None, k!: ?Int64 = None, efRuntime!: ?Int64 = None, rerank!: ?String = None, shardKRatio!: ?Float64 = None, yieldScoreAs2!: ?String = None, range!: Bool = false, count2!: ?Int64 = None, radius!: ?Float64 = None, epsilon!: ?Float64 = None, rerank2!: ?String = None, yieldScoreAs3!: ?String = None, filterCount!: ?Int64 = None, filterExpression!: ?String = None, filterAdhoc!: Bool = false, batches!: Bool = false, batchSizeValue!: ?Int64 = None, combine!: Bool = false, rrf!: Bool = false, count3!: ?Int64 = None, constant!: ?Float64 = None, window!: ?Int64 = None, linear!: Bool = false, count4!: ?Int64 = None, alpha!: ?Float64 = None, beta!: ?Float64 = None, window2!: ?Int64 = None, yieldScoreAs4!: ?String = None, limit!: Bool = false, offset!: ?Int64 = None, num!: ?Int64 = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, nosort!: Bool = false, explainscore!: Bool = false, params!: Bool = false, nargs!: ?Int64 = None, names!: Array<(String, String)> = [], timeout!: ?Duration = None, format!: ?String = None, counts!: Array<(String, String)> = [], loadall!: Bool = false, groupby!: Bool = false, nproperties!: ?Int64 = None, propertys!: Array<String> = [], reduceToken!: Bool = false, count5!: Bool = false, countDistinct!: Bool = false, countDistinctish!: Bool = false, sum!: Bool = false, min!: Bool = false, max!: Bool = false, avg!: Bool = false, stddev!: Bool = false, quantile!: Bool = false, tolist!: Bool = false, firstValue!: Bool = false, randomSample!: Bool = false, nargs2!: ?Int64 = None, args!: Array<String> = [], collectToken!: Bool = false, nargs3!: ?Int64 = None, fieldsFields!: Array<String> = [], fieldsall!: Bool = false, sortbyToken!: Bool = false, nargs4!: ?Int64 = None, fields!: Array<(String, String)> = [], limitToken!: Bool = false, offset2!: ?Int64 = None, count6!: ?Int64 = None, distinct!: Bool = false, asCmdName!: ?String = None, expressions!: Array<(String, String)> = [], filter!: ?String = None): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(index))
        if (search) { a.add("SEARCH") }
        a.add(elem(query))
        if (let Some(x) <- scorer) { a.add("SCORER"); a.add(elem(x)) }
        if (let Some(x) <- yieldScoreAs) { a.add("YIELD_SCORE_AS"); a.add(elem(x)) }
        if (vsim) { a.add("VSIM") }
        a.add(elem(field))
        a.add(elem(vector))
        if (knn) { a.add("KNN") }
        if (let Some(x) <- count) { a.add(elem(x)) }
        if (let Some(x) <- k) { a.add("K"); a.add(elem(x)) }
        if (let Some(x) <- efRuntime) { a.add("EF_RUNTIME"); a.add(elem(x)) }
        if (let Some(x) <- rerank) { a.add("RERANK"); a.add(elem(x)) }
        if (let Some(x) <- shardKRatio) { a.add("SHARD_K_RATIO"); a.add(elem(x)) }
        if (let Some(x) <- yieldScoreAs2) { a.add("YIELD_SCORE_AS"); a.add(elem(x)) }
        if (range) { a.add("RANGE") }
        if (let Some(x) <- count2) { a.add(elem(x)) }
        if (let Some(x) <- radius) { a.add("RADIUS"); a.add(elem(x)) }
        if (let Some(x) <- epsilon) { a.add("EPSILON"); a.add(elem(x)) }
        if (let Some(x) <- rerank2) { a.add("RERANK"); a.add(elem(x)) }
        if (let Some(x) <- yieldScoreAs3) { a.add("YIELD_SCORE_AS"); a.add(elem(x)) }
        if ((filterCount.isSome() || filterExpression.isSome() || filterAdhoc || batches || batchSizeValue.isSome())) {
            a.add("FILTER")
            if (let Some(x) <- filterCount) { a.add(elem(x)) }
            if (let Some(x) <- filterExpression) { a.add(elem(x)) }
            if (filterAdhoc) { a.add("ADHOC") }
            if (batches) { a.add("BATCHES") }
            if (let Some(x) <- batchSizeValue) { a.add("BATCH_SIZE"); a.add(elem(x)) }
        }
        if (combine) { a.add("COMBINE") }
        if (rrf) { a.add("RRF") }
        if (let Some(x) <- count3) { a.add(elem(x)) }
        if (let Some(x) <- constant) { a.add("CONSTANT"); a.add(elem(x)) }
        if (let Some(x) <- window) { a.add("WINDOW"); a.add(elem(x)) }
        if (linear) { a.add("LINEAR") }
        if (let Some(x) <- count4) { a.add(elem(x)) }
        if (let Some(x) <- alpha) { a.add("ALPHA"); a.add(elem(x)) }
        if (let Some(x) <- beta) { a.add("BETA"); a.add(elem(x)) }
        if (let Some(x) <- window2) { a.add("WINDOW"); a.add(elem(x)) }
        if (let Some(x) <- yieldScoreAs4) { a.add("YIELD_SCORE_AS"); a.add(elem(x)) }
        if (limit) { a.add("LIMIT") }
        if (let Some(x) <- offset) { a.add(elem(x)) }
        if (let Some(x) <- num) { a.add(elem(x)) }
        if (let Some(x) <- sortby) { a.add("SORTBY"); a.add(elem(x)) }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        if (nosort) { a.add("NOSORT") }
        if (explainscore) { a.add("EXPLAINSCORE") }
        if (params) { a.add("PARAMS") }
        if (let Some(x) <- nargs) { a.add(elem(x)) }
        for (kv in names) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- timeout) { a.add("TIMEOUT"); a.add(elem(x)) }
        if (let Some(x) <- format) { a.add("FORMAT"); a.add(elem(x)) }
        for (kv in counts) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (loadall) { a.add("LOAD *") }
        if (groupby) { a.add("GROUPBY") }
        if (let Some(x) <- nproperties) { a.add(elem(x)) }
        for (x in propertys) { a.add(elem(x)) }
        if (reduceToken) { a.add("REDUCE") }
        if (count5) { a.add("COUNT") }
        if (countDistinct) { a.add("COUNT_DISTINCT") }
        if (countDistinctish) { a.add("COUNT_DISTINCTISH") }
        if (sum) { a.add("SUM") }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (avg) { a.add("AVG") }
        if (stddev) { a.add("STDDEV") }
        if (quantile) { a.add("QUANTILE") }
        if (tolist) { a.add("TOLIST") }
        if (firstValue) { a.add("FIRST_VALUE") }
        if (randomSample) { a.add("RANDOM_SAMPLE") }
        if (let Some(x) <- nargs2) { a.add(elem(x)) }
        for (x in args) { a.add(elem(x)) }
        if (collectToken) { a.add("COLLECT") }
        if (let Some(x) <- nargs3) { a.add(elem(x)) }
        if ((fieldsFields.size > 0 || fieldsFields.size > 0)) {
            a.add("FIELDS")
            a.add(fieldsFields.size.toString())
            for (x in fieldsFields) { a.add(elem(x)) }
        }
        if (fieldsall) { a.add("FIELDS *") }
        if (sortbyToken) { a.add("SORTBY") }
        if (let Some(x) <- nargs4) { a.add(elem(x)) }
        for (kv in fields) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (limitToken) { a.add("LIMIT") }
        if (let Some(x) <- offset2) { a.add(elem(x)) }
        if (let Some(x) <- count6) { a.add(elem(x)) }
        if (distinct) { a.add("DISTINCT") }
        if (let Some(x) <- asCmdName) { a.add("AS"); a.add(elem(x)) }
        for (kv in expressions) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- filter) { a.add("FILTER"); a.add(elem(x)) }
        let r = this.dispatch("FT.HYBRID", a.toArray(), false)
        return PendingReply(r)
    }

    public func ftInfo(index: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(index))
        let r = this.dispatch("FT.INFO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func ftProfile(index: String, query: String, search!: Bool = false, aggregate!: Bool = false, hybrid!: Bool = false, limited!: Bool = false, queryword!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(index))
        if (search) { a.add("SEARCH") }
        if (aggregate) { a.add("AGGREGATE") }
        if (hybrid) { a.add("HYBRID") }
        if (limited) { a.add("LIMITED") }
        if (queryword) { a.add("QUERY") }
        a.add(elem(query))
        let r = this.dispatch("FT.PROFILE", a.toArray(), false)
        return PendingReply(r)
    }

    public func ftSearch(index: String, query: String, nocontent!: Bool = false, verbatim!: Bool = false, nostopwords!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, withsortkeys!: Bool = false, filterNumericField!: ?String = None, min!: ?Float64 = None, max!: ?Float64 = None, geofilterGeoField!: ?String = None, lon!: ?Float64 = None, lat!: ?Float64 = None, radius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, mi!: Bool = false, ft!: Bool = false, counts!: Array<(String, String)> = [], counts2!: Array<(String, String)> = [], counts3!: Array<(String, String)> = [], summarize!: Bool = false, counts4!: Array<(String, String)> = [], fragsNum!: ?Int64 = None, lenFragsize!: ?Int64 = None, separator!: ?String = None, highlight!: Bool = false, counts5!: Array<(String, String)> = [], tags!: Bool = false, openCmd!: ?String = None, close!: ?String = None, slop!: ?Int64 = None, timeout!: ?Duration = None, inorder!: Bool = false, language!: ?String = None, expander!: ?String = None, scorer!: ?String = None, explainscore!: Bool = false, payload!: ?String = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, limit!: Bool = false, offset!: ?Int64 = None, num!: ?Int64 = None, params!: Bool = false, nargs!: ?Int64 = None, names!: Array<(String, String)> = [], dialect!: ?Int64 = None): SearchResult {
        let a = ArrayList<String>()
        a.add(elem(index))
        a.add(elem(query))
        if (nocontent) { a.add("NOCONTENT") }
        if (verbatim) { a.add("VERBATIM") }
        if (nostopwords) { a.add("NOSTOPWORDS") }
        if (withscores) { a.add("WITHSCORES") }
        if (withpayloads) { a.add("WITHPAYLOADS") }
        if (withsortkeys) { a.add("WITHSORTKEYS") }
        if (let Some(x) <- filterNumericField) { a.add("FILTER"); a.add(elem(x)) }
        if (let Some(x) <- min) { a.add(elem(x)) }
        if (let Some(x) <- max) { a.add(elem(x)) }
        if (let Some(x) <- geofilterGeoField) { a.add("GEOFILTER"); a.add(elem(x)) }
        if (let Some(x) <- lon) { a.add(elem(x)) }
        if (let Some(x) <- lat) { a.add(elem(x)) }
        if (let Some(x) <- radius) { a.add(elem(x)) }
        if (m) { a.add("m") }
        if (km) { a.add("km") }
        if (mi) { a.add("mi") }
        if (ft) { a.add("ft") }
        for (kv in counts) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        for (kv in counts2) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        for (kv in counts3) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (summarize) { a.add("SUMMARIZE") }
        for (kv in counts4) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- fragsNum) { a.add("FRAGS"); a.add(elem(x)) }
        if (let Some(x) <- lenFragsize) { a.add("LEN"); a.add(elem(x)) }
        if (let Some(x) <- separator) { a.add("SEPARATOR"); a.add(elem(x)) }
        if (highlight) { a.add("HIGHLIGHT") }
        for (kv in counts5) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (tags) { a.add("TAGS") }
        if (let Some(x) <- openCmd) { a.add(elem(x)) }
        if (let Some(x) <- close) { a.add(elem(x)) }
        if (let Some(x) <- slop) { a.add("SLOP"); a.add(elem(x)) }
        if (let Some(x) <- timeout) { a.add("TIMEOUT"); a.add(elem(x)) }
        if (inorder) { a.add("INORDER") }
        if (let Some(x) <- language) { a.add("LANGUAGE"); a.add(elem(x)) }
        if (let Some(x) <- expander) { a.add("EXPANDER"); a.add(elem(x)) }
        if (let Some(x) <- scorer) { a.add("SCORER"); a.add(elem(x)) }
        if (explainscore) { a.add("EXPLAINSCORE") }
        if (let Some(x) <- payload) { a.add("PAYLOAD"); a.add(elem(x)) }
        if (let Some(x) <- sortby) { a.add("SORTBY"); a.add(elem(x)) }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        if (limit) { a.add("LIMIT") }
        if (let Some(x) <- offset) { a.add(elem(x)) }
        if (let Some(x) <- num) { a.add(elem(x)) }
        if (params) { a.add("PARAMS") }
        if (let Some(x) <- nargs) { a.add(elem(x)) }
        for (kv in names) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (let Some(x) <- dialect) { a.add("DIALECT"); a.add(elem(x)) }
        let r = this.dispatch("FT.SEARCH", a.toArray(), false)
        return asSearchResult(r)
    }

    public func ftSpellcheck(index: String, query: String, distance!: ?Int64 = None, termsInclude!: Bool = false, termsExclude!: Bool = false, termsDictionary!: ?String = None, terms!: Array<String> = [], dialect!: ?Int64 = None): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(index))
        a.add(elem(query))
        if (let Some(x) <- distance) { a.add("DISTANCE"); a.add(elem(x)) }
        if ((termsInclude || termsExclude || termsDictionary.isSome() || terms.size > 0)) {
            a.add("TERMS")
            if (termsInclude) { a.add("INCLUDE") }
            if (termsExclude) { a.add("EXCLUDE") }
            if (let Some(x) <- termsDictionary) { a.add(elem(x)) }
            for (x in terms) { a.add(elem(x)) }
        }
        if (let Some(x) <- dialect) { a.add("DIALECT"); a.add(elem(x)) }
        let r = this.dispatch("FT.SPELLCHECK", a.toArray(), false)
        return PendingReply(r)
    }

    public func ftSugadd(key: String, string: String, score: Float64, incr!: Bool = false, payload!: ?String = None): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(string))
        a.add(elem(score))
        if (incr) { a.add("INCR") }
        if (let Some(x) <- payload) { a.add("PAYLOAD"); a.add(elem(x)) }
        let r = this.dispatch("FT.SUGADD", a.toArray(), true)
        return PendingReply(r)
    }

    public func ftSugdel(key: String, string: String): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(string))
        let r = this.dispatch("FT.SUGDEL", a.toArray(), true)
        return PendingReply(r)
    }

    public func ftSugget(key: String, prefix: String, fuzzy!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, max!: ?Int64 = None): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(prefix))
        if (fuzzy) { a.add("FUZZY") }
        if (withscores) { a.add("WITHSCORES") }
        if (withpayloads) { a.add("WITHPAYLOADS") }
        if (let Some(x) <- max) { a.add("MAX"); a.add(elem(x)) }
        let r = this.dispatch("FT.SUGGET", a.toArray(), false)
        return PendingReply(r)
    }

    public func ftSuglen(key: String): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("FT.SUGLEN", a.toArray(), false)
        return PendingReply(r)
    }

    public func ftSyndump(index: String): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(index))
        let r = this.dispatch("FT.SYNDUMP", a.toArray(), false)
        return PendingReply(r)
    }

    public func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(index))
        a.add(elem(synonymGroupId))
        if (skipinitialscan) { a.add("SKIPINITIALSCAN") }
        for (x in terms) { a.add(elem(x)) }
        let r = this.dispatch("FT.SYNUPDATE", a.toArray(), true)
        return asBool(r)
    }

    public func ftTagvals(index: String, fieldName: String): String {
        let a = ArrayList<String>()
        a.add(elem(index))
        a.add(elem(fieldName))
        let r = this.dispatch("FT.TAGVALS", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func ftAliasaddifnx(alias: String, index: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(alias))
        a.add(elem(index))
        let r = this.dispatch("FT._ALIASADDIFNX", a.toArray(), true)
        return asBool(r)
    }

    public func ftAliasdelifx(alias: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(alias))
        let r = this.dispatch("FT._ALIASDELIFX", a.toArray(), true)
        return asBool(r)
    }

    public func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(index))
        if (skipinitialscan) { a.add("SKIPINITIALSCAN") }
        if (schema) { a.add("SCHEMA") }
        if (add) { a.add("ADD") }
        a.add(elem(field))
        a.add(elem(options))
        let r = this.dispatch("FT._ALTERIFNX", a.toArray(), true)
        return asBool(r)
    }

    public func ftCreateifnx(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, iNDEXEMPTY!: Bool = false, indexmissing!: Bool = false, sortable!: Bool = false, uNF!: Bool = false, noindex!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(index))
        if (hash) { a.add("HASH") }
        if (json) { a.add("JSON") }
        if (enable) { a.add("ENABLE") }
        if (disable) { a.add("DISABLE") }
        if ((prefixs.size > 0 || prefixs.size > 0)) {
            a.add("PREFIX")
            a.add(prefixs.size.toString())
            for (x in prefixs) { a.add(elem(x)) }
        }
        if (let Some(x) <- filter) { a.add("FILTER"); a.add(elem(x)) }
        if (let Some(x) <- languageDefaultLang) { a.add("LANGUAGE"); a.add(elem(x)) }
        if (let Some(x) <- languageFieldLangAttribute) { a.add("LANGUAGE_FIELD"); a.add(elem(x)) }
        if (let Some(x) <- scoreDefaultScore) { a.add("SCORE"); a.add(elem(x)) }
        if (let Some(x) <- scoreFieldScoreAttribute) { a.add("SCORE_FIELD"); a.add(elem(x)) }
        if (let Some(x) <- payloadFieldPayloadAttribute) { a.add("PAYLOAD_FIELD"); a.add(elem(x)) }
        if (maxtextfields) { a.add("MAXTEXTFIELDS") }
        if (let Some(x) <- temporarySeconds) { a.add("TEMPORARY"); a.add(elem(x)) }
        if (nooffsets) { a.add("NOOFFSETS") }
        if (nohl) { a.add("NOHL") }
        if (nofields) { a.add("NOFIELDS") }
        if (nofreqs) { a.add("NOFREQS") }
        if ((stopwordsStopwords.size > 0 || stopwordsStopwords.size > 0)) {
            a.add("STOPWORDS")
            a.add(stopwordsStopwords.size.toString())
            for (x in stopwordsStopwords) { a.add(elem(x)) }
        }
        if (skipinitialscan) { a.add("SKIPINITIALSCAN") }
        if (schema) { a.add("SCHEMA") }
        a.add(elem(fieldName))
        if (let Some(x) <- asCmdAlias) { a.add("AS"); a.add(elem(x)) }
        if (text) { a.add("TEXT") }
        if (tag) { a.add("TAG") }
        if (numeric) { a.add("NUMERIC") }
        if (geo) { a.add("GEO") }
        if (geoshape) { a.add("GEOSHAPE") }
        if (vector) { a.add("VECTOR") }
        if (withsuffixtrie) { a.add("WITHSUFFIXTRIE") }
        if (iNDEXEMPTY) { a.add("INDEXEMPTY") }
        if (indexmissing) { a.add("INDEXMISSING") }
        if (sortable) { a.add("SORTABLE") }
        if (uNF) { a.add("UNF") }
        if (noindex) { a.add("NOINDEX") }
        let r = this.dispatch("FT._CREATEIFNX", a.toArray(), true)
        return asBool(r)
    }

    public func ftDropindexifx(index: String, ddDeleteDocs!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(index))
        if (ddDeleteDocs) { a.add("DD") }
        let r = this.dispatch("FT._DROPINDEXIFX", a.toArray(), true)
        return asBool(r)
    }

    public func ftList(withclusterstate!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        if (withclusterstate) { a.add("WITHCLUSTERSTATE") }
        let r = this.dispatch("FT._LIST", a.toArray(), false)
        return asStringList(r)
    }

    public func function(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("FUNCTION", a.toArray(), false)
        return PendingReply(r)
    }

    public func functionDelete(libraryName: String): Bool {
        let a = ArrayList<String>()
        a.add("DELETE")
        a.add(elem(libraryName))
        let r = this.dispatch("FUNCTION", a.toArray(), true)
        return asBool(r)
    }

    public func functionDump(): Array<Byte> {
        let a = ArrayList<String>()
        a.add("DUMP")
        let r = this.dispatch("FUNCTION", a.toArray(), false)
        return asBytes(r)
    }

    public func functionFlush(async!: Bool = false, sync!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("FLUSH")
        if (async) { a.add("ASYNC") }
        if (sync) { a.add("SYNC") }
        let r = this.dispatch("FUNCTION", a.toArray(), true)
        return asBool(r)
    }

    public func functionHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("FUNCTION", a.toArray(), false)
        return asStringList(r)
    }

    public func functionKill(): Bool {
        let a = ArrayList<String>()
        a.add("KILL")
        let r = this.dispatch("FUNCTION", a.toArray(), false)
        return asBool(r)
    }

    public func functionList(libraryNamePattern!: ?String = None, withcode!: Bool = false): ArrayList<HashMap<String, String>> {
        let a = ArrayList<String>()
        a.add("LIST")
        if (let Some(x) <- libraryNamePattern) { a.add("LIBRARYNAME"); a.add(elem(x)) }
        if (withcode) { a.add("WITHCODE") }
        let r = this.dispatch("FUNCTION", a.toArray(), false)
        return asFlatMapList(r)
    }

    public func functionLoad(functionCode: String, replace!: Bool = false): String {
        let a = ArrayList<String>()
        a.add("LOAD")
        if (replace) { a.add("REPLACE") }
        a.add(elem(functionCode))
        let r = this.dispatch("FUNCTION", a.toArray(), true)
        return asStringOrEmpty(r)
    }

    public func functionRestore(serializedValue: String, flush!: Bool = false, append!: Bool = false, replace!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("RESTORE")
        a.add(elem(serializedValue))
        if (flush) { a.add("FLUSH") }
        if (append) { a.add("APPEND") }
        if (replace) { a.add("REPLACE") }
        let r = this.dispatch("FUNCTION", a.toArray(), true)
        return asBool(r)
    }

    public func functionStats(): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add("STATS")
        let r = this.dispatch("FUNCTION", a.toArray(), false)
        return asFlatMap(r)
    }

    public func geoadd(key: String, longitude: Float64, latitude: Float64, member: String, nx!: Bool = false, xx!: Bool = false, change!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (change) { a.add("CH") }
        a.add(elem(longitude))
        a.add(elem(latitude))
        a.add(elem(member))
        let r = this.dispatch("GEOADD", a.toArray(), true)
        return asInt(r)
    }

    public func geodist(key: String, member1: String, member2: String, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false): ?Float64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member1))
        a.add(elem(member2))
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        let r = this.dispatch("GEODIST", a.toArray(), false)
        return asOptFloat(r)
    }

    public func geohash(key: String, members!: Array<String> = []): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in members) { a.add(elem(x)) }
        let r = this.dispatch("GEOHASH", a.toArray(), false)
        return asOptStringList(r)
    }

    public func geopos(key: String, members!: Array<String> = []): ArrayList<?(Float64, Float64)> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in members) { a.add(elem(x)) }
        let r = this.dispatch("GEOPOS", a.toArray(), false)
        return asOptGeoCoords(r)
    }

    public func georadius(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(longitude))
        a.add(elem(latitude))
        a.add(elem(radius))
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (any) { a.add("ANY") }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        let r = this.dispatch("GEORADIUS", a.toArray(), true)
        return asStringList(r)
    }

    public func georadiusbymember(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member))
        a.add(elem(radius))
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (any) { a.add("ANY") }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        let r = this.dispatch("GEORADIUSBYMEMBER", a.toArray(), true)
        return asStringList(r)
    }

    public func georadiusbymemberRo(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member))
        a.add(elem(radius))
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (any) { a.add("ANY") }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        let r = this.dispatch("GEORADIUSBYMEMBER_RO", a.toArray(), false)
        return asStringList(r)
    }

    public func georadiusRo(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(longitude))
        a.add(elem(latitude))
        a.add(elem(radius))
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (any) { a.add("ANY") }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        let r = this.dispatch("GEORADIUS_RO", a.toArray(), false)
        return asStringList(r)
    }

    public func geosearch(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- frommemberMember) { a.add("FROMMEMBER"); a.add(elem(x)) }
        if ((fromlonlatLongitude.isSome() || fromlonlatLatitude.isSome())) {
            a.add("FROMLONLAT")
            if (let Some(x) <- fromlonlatLongitude) { a.add(elem(x)) }
            if (let Some(x) <- fromlonlatLatitude) { a.add(elem(x)) }
        }
        if (let Some(x) <- byradiusRadius) { a.add("BYRADIUS"); a.add(elem(x)) }
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        if (let Some(x) <- byboxWidth) { a.add("BYBOX"); a.add(elem(x)) }
        if (let Some(x) <- height) { a.add(elem(x)) }
        if (m2) { a.add("M") }
        if (km2) { a.add("KM") }
        if (ft2) { a.add("FT") }
        if (mi2) { a.add("MI") }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (any) { a.add("ANY") }
        let r = this.dispatch("GEOSEARCH", a.toArray(), false)
        return asStringList(r)
    }

    public func geosearchstore(destination: String, source: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false, storedist!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(destination))
        a.add(elem(source))
        if (let Some(x) <- frommemberMember) { a.add("FROMMEMBER"); a.add(elem(x)) }
        if ((fromlonlatLongitude.isSome() || fromlonlatLatitude.isSome())) {
            a.add("FROMLONLAT")
            if (let Some(x) <- fromlonlatLongitude) { a.add(elem(x)) }
            if (let Some(x) <- fromlonlatLatitude) { a.add(elem(x)) }
        }
        if (let Some(x) <- byradiusRadius) { a.add("BYRADIUS"); a.add(elem(x)) }
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        if (let Some(x) <- byboxWidth) { a.add("BYBOX"); a.add(elem(x)) }
        if (let Some(x) <- height) { a.add(elem(x)) }
        if (m2) { a.add("M") }
        if (km2) { a.add("KM") }
        if (ft2) { a.add("FT") }
        if (mi2) { a.add("MI") }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (any) { a.add("ANY") }
        if (storedist) { a.add("STOREDIST") }
        let r = this.dispatch("GEOSEARCHSTORE", a.toArray(), true)
        return asInt(r)
    }

    public func get(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("GET", a.toArray(), false)
        return asString(r)
    }

    public func getbit(key: String, offset: Int64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(offset))
        let r = this.dispatch("GETBIT", a.toArray(), false)
        return asInt(r)
    }

    public func getdel(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("GETDEL", a.toArray(), true)
        return asString(r)
    }

    public func getex(key: String, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- exSeconds) { a.add("EX"); a.add(elem(x)) }
        if (let Some(x) <- pxMilliseconds) { a.add("PX"); a.add(elem(x)) }
        if (let Some(x) <- exatUnixTimeSeconds) { a.add("EXAT"); a.add(elem(x)) }
        if (let Some(x) <- pxatUnixTimeMilliseconds) { a.add("PXAT"); a.add(elem(x)) }
        if (persist) { a.add("PERSIST") }
        let r = this.dispatch("GETEX", a.toArray(), true)
        return asString(r)
    }

    public func getrange(key: String, start: Int64, end: Int64): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        let r = this.dispatch("GETRANGE", a.toArray(), false)
        return asString(r)
    }

    public func getset(key: String, value: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(value))
        let r = this.dispatch("GETSET", a.toArray(), true)
        return asString(r)
    }

    public func hdel(key: String, fields: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in fields) { a.add(elem(x)) }
        let r = this.dispatch("HDEL", a.toArray(), true)
        return asInt(r)
    }

    public func hello(protover!: ?Int64 = None, authUsername!: ?String = None, authPassword!: ?String = None, setnameClientname!: ?String = None): HashMap<String, String> {
        let a = ArrayList<String>()
        if (let Some(x) <- protover) { a.add(elem(x)) }
        if ((authUsername.isSome() || authPassword.isSome())) {
            a.add("AUTH")
            if (let Some(x) <- authUsername) { a.add(elem(x)) }
            if (let Some(x) <- authPassword) { a.add(elem(x)) }
        }
        if (let Some(x) <- setnameClientname) { a.add("SETNAME"); a.add(elem(x)) }
        let r = this.dispatch("HELLO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func hexists(key: String, field: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(field))
        let r = this.dispatch("HEXISTS", a.toArray(), false)
        return asBool(r)
    }

    public func hexpire(key: String, seconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(seconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HEXPIRE", a.toArray(), true)
        return asIntList(r)
    }

    public func hexpireat(key: String, unixTimeSeconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(unixTimeSeconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HEXPIREAT", a.toArray(), true)
        return asIntList(r)
    }

    public func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HEXPIRETIME", a.toArray(), false)
        return asIntList(r)
    }

    public func hget(key: String, field: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(field))
        let r = this.dispatch("HGET", a.toArray(), false)
        return asString(r)
    }

    public func hgetall(key: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("HGETALL", a.toArray(), false)
        return asFlatMap(r)
    }

    public func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HGETDEL", a.toArray(), true)
        return asOptStringList(r)
    }

    public func hgetex(key: String, fieldsFields: Array<String>, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- exSeconds) { a.add("EX"); a.add(elem(x)) }
        if (let Some(x) <- pxMilliseconds) { a.add("PX"); a.add(elem(x)) }
        if (let Some(x) <- exatUnixTimeSeconds) { a.add("EXAT"); a.add(elem(x)) }
        if (let Some(x) <- pxatUnixTimeMilliseconds) { a.add("PXAT"); a.add(elem(x)) }
        if (persist) { a.add("PERSIST") }
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HGETEX", a.toArray(), true)
        return asOptStringList(r)
    }

    public func himport(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("HIMPORT", a.toArray(), false)
        return PendingReply(r)
    }

    public func himportDiscard(fieldsetName: String): PendingReply {
        let a = ArrayList<String>()
        a.add("DISCARD")
        a.add(elem(fieldsetName))
        let r = this.dispatch("HIMPORT", a.toArray(), false)
        return PendingReply(r)
    }

    public func himportDiscardall(): PendingReply {
        let a = ArrayList<String>()
        a.add("DISCARDALL")
        let r = this.dispatch("HIMPORT", a.toArray(), false)
        return PendingReply(r)
    }

    public func himportPrepare(fieldsetName: String, fields: Array<String>): PendingReply {
        let a = ArrayList<String>()
        a.add("PREPARE")
        a.add(elem(fieldsetName))
        for (x in fields) { a.add(elem(x)) }
        let r = this.dispatch("HIMPORT", a.toArray(), false)
        return PendingReply(r)
    }

    public func himportSet(key: String, fieldsetName: String, values: Array<String>): PendingReply {
        let a = ArrayList<String>()
        a.add("SET")
        a.add(elem(key))
        a.add(elem(fieldsetName))
        for (x in values) { a.add(elem(x)) }
        let r = this.dispatch("HIMPORT", a.toArray(), true)
        return PendingReply(r)
    }

    public func hincrby(key: String, field: String, increment: Int64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(field))
        a.add(elem(increment))
        let r = this.dispatch("HINCRBY", a.toArray(), true)
        return asInt(r)
    }

    public func hincrbyfloat(key: String, field: String, increment: Float64): Float64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(field))
        a.add(elem(increment))
        let r = this.dispatch("HINCRBYFLOAT", a.toArray(), true)
        return asFloat(r)
    }

    public func hkeys(key: String): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("HKEYS", a.toArray(), false)
        return asStringList(r)
    }

    public func hlen(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("HLEN", a.toArray(), false)
        return asInt(r)
    }

    public func hmget(key: String, fields: Array<String>): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in fields) { a.add(elem(x)) }
        let r = this.dispatch("HMGET", a.toArray(), false)
        return asOptStringList(r)
    }

    public func hmset(key: String, fields: Array<(String, String)>): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (kv in fields) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("HMSET", a.toArray(), true)
        return asBool(r)
    }

    public func hotkeys(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("HOTKEYS", a.toArray(), false)
        return PendingReply(r)
    }

    public func hotkeysGet(): ArrayList<(String, Int64)> {
        let a = ArrayList<String>()
        a.add("GET")
        let r = this.dispatch("HOTKEYS", a.toArray(), false)
        return asStringIntPairs(r)
    }

    public func hotkeysHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("HOTKEYS", a.toArray(), false)
        return asStringList(r)
    }

    public func hotkeysReset(): Bool {
        let a = ArrayList<String>()
        a.add("RESET")
        let r = this.dispatch("HOTKEYS", a.toArray(), false)
        return asBool(r)
    }

    public func hotkeysStart(metricsCount: Int64, metricsCpu!: Bool = false, metricsNet!: Bool = false, countK!: ?Int64 = None, durationSeconds!: ?Int64 = None, sampleRatio!: ?Int64 = None, slotsSlots!: Array<Int64> = []): Bool {
        let a = ArrayList<String>()
        a.add("START")
        a.add("METRICS")
        a.add(elem(metricsCount))
        if (metricsCpu) { a.add("CPU") }
        if (metricsNet) { a.add("NET") }
        if (let Some(x) <- countK) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- durationSeconds) { a.add("DURATION"); a.add(elem(x)) }
        if (let Some(x) <- sampleRatio) { a.add("SAMPLE"); a.add(elem(x)) }
        if ((slotsSlots.size > 0 || slotsSlots.size > 0)) {
            a.add("SLOTS")
            a.add(slotsSlots.size.toString())
            for (x in slotsSlots) { a.add(elem(x)) }
        }
        let r = this.dispatch("HOTKEYS", a.toArray(), false)
        return asBool(r)
    }

    public func hotkeysStop(): Bool {
        let a = ArrayList<String>()
        a.add("STOP")
        let r = this.dispatch("HOTKEYS", a.toArray(), false)
        return asBool(r)
    }

    public func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HPERSIST", a.toArray(), true)
        return asIntList(r)
    }

    public func hpexpire(key: String, milliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(milliseconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HPEXPIRE", a.toArray(), true)
        return asIntList(r)
    }

    public func hpexpireat(key: String, unixTimeMilliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(unixTimeMilliseconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HPEXPIREAT", a.toArray(), true)
        return asIntList(r)
    }

    public func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HPEXPIRETIME", a.toArray(), false)
        return asIntList(r)
    }

    public func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HPTTL", a.toArray(), false)
        return asIntList(r)
    }

    public func hrandfield(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("HRANDFIELD", a.toArray(), false)
        return asString(r)
    }

    public func hscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, String)>) {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(cursor))
        if (let Some(x) <- matchCmdPattern) { a.add("MATCH"); a.add(elem(x)) }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("HSCAN", a.toArray(), false)
        return asCursorPairs(r)
    }

    public func hset(key: String, fields: Array<(String, String)>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (kv in fields) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("HSET", a.toArray(), true)
        return asInt(r)
    }

    public func hsetex(key: String, fields: Array<(String, String)>, fnx!: Bool = false, fxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (fnx) { a.add("FNX") }
        if (fxx) { a.add("FXX") }
        if (let Some(x) <- exSeconds) { a.add("EX"); a.add(elem(x)) }
        if (let Some(x) <- pxMilliseconds) { a.add("PX"); a.add(elem(x)) }
        if (let Some(x) <- exatUnixTimeSeconds) { a.add("EXAT"); a.add(elem(x)) }
        if (let Some(x) <- pxatUnixTimeMilliseconds) { a.add("PXAT"); a.add(elem(x)) }
        if (keepttl) { a.add("KEEPTTL") }
        a.add("FIELDS")
        a.add(fields.size.toString())
        for (kv in fields) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("HSETEX", a.toArray(), true)
        return asInt(r)
    }

    public func hsetnx(key: String, field: String, value: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(field))
        a.add(elem(value))
        let r = this.dispatch("HSETNX", a.toArray(), true)
        return asBool(r)
    }

    public func hstrlen(key: String, field: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(field))
        let r = this.dispatch("HSTRLEN", a.toArray(), false)
        return asInt(r)
    }

    public func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("FIELDS")
        a.add(fieldsFields.size.toString())
        for (x in fieldsFields) { a.add(elem(x)) }
        let r = this.dispatch("HTTL", a.toArray(), false)
        return asIntList(r)
    }

    public func hvals(key: String): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("HVALS", a.toArray(), false)
        return asStringList(r)
    }

    public func incr(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("INCR", a.toArray(), true)
        return asInt(r)
    }

    public func incrby(key: String, increment: Int64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(increment))
        let r = this.dispatch("INCRBY", a.toArray(), true)
        return asInt(r)
    }

    public func incrbyfloat(key: String, increment: Float64): Float64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(increment))
        let r = this.dispatch("INCRBYFLOAT", a.toArray(), true)
        return asFloat(r)
    }

    public func increx(key: String, byfloatFloat!: ?Float64 = None, byintInteger!: ?Int64 = None, saturate!: Bool = false, lboundLowerbound!: ?String = None, uboundUpperbound!: ?String = None, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false, enx!: Bool = false): ?Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- byfloatFloat) { a.add("BYFLOAT"); a.add(elem(x)) }
        if (let Some(x) <- byintInteger) { a.add("BYINT"); a.add(elem(x)) }
        if (saturate) { a.add("SATURATE") }
        if (let Some(x) <- lboundLowerbound) { a.add("LBOUND"); a.add(elem(x)) }
        if (let Some(x) <- uboundUpperbound) { a.add("UBOUND"); a.add(elem(x)) }
        if (let Some(x) <- exSeconds) { a.add("EX"); a.add(elem(x)) }
        if (let Some(x) <- pxMilliseconds) { a.add("PX"); a.add(elem(x)) }
        if (let Some(x) <- exatUnixTimeSeconds) { a.add("EXAT"); a.add(elem(x)) }
        if (let Some(x) <- pxatUnixTimeMilliseconds) { a.add("PXAT"); a.add(elem(x)) }
        if (persist) { a.add("PERSIST") }
        if (enx) { a.add("ENX") }
        let r = this.dispatch("INCREX", a.toArray(), true)
        return asOptInt(r)
    }

    public func info(sections!: Array<String> = []): String {
        let a = ArrayList<String>()
        for (x in sections) { a.add(elem(x)) }
        let r = this.dispatch("INFO", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func jsonArrappend(key: String, path: String, jsons: Array<String>): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        for (x in jsons) { a.add(elem(x)) }
        let r = this.dispatch("JSON.ARRAPPEND", a.toArray(), true)
        return asJson(r)
    }

    public func jsonArrindex(key: String, path: String, jsonValue: String, start!: ?Int64 = None, stop!: ?Int64 = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(jsonValue))
        if (let Some(x) <- start) { a.add(elem(x)) }
        if (let Some(x) <- stop) { a.add(elem(x)) }
        let r = this.dispatch("JSON.ARRINDEX", a.toArray(), false)
        return asJson(r)
    }

    public func jsonArrinsert(key: String, path: String, index: Int64, jsons: Array<String>): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(index))
        for (x in jsons) { a.add(elem(x)) }
        let r = this.dispatch("JSON.ARRINSERT", a.toArray(), true)
        return asJson(r)
    }

    public func jsonArrlen(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.ARRLEN", a.toArray(), false)
        return asJson(r)
    }

    public func jsonArrpop(key: String, formatSTRINGS!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, path!: ?String = None, index!: ?Int64 = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (formatSTRINGS) { a.add("STRINGS") }
        if (formatEXPAND1) { a.add("EXPAND1") }
        if (formatEXPAND) { a.add("EXPAND") }
        if (let Some(x) <- path) { a.add(elem(x)) }
        if (let Some(x) <- index) { a.add(elem(x)) }
        let r = this.dispatch("JSON.ARRPOP", a.toArray(), true)
        return asJson(r)
    }

    public func jsonArrtrim(key: String, path: String, start: Int64, stop: Int64): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(start))
        a.add(elem(stop))
        let r = this.dispatch("JSON.ARRTRIM", a.toArray(), true)
        return asJson(r)
    }

    public func jsonClear(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.CLEAR", a.toArray(), true)
        return asJson(r)
    }

    public func jsonDebug(memory!: Bool = false, help!: Bool = false, key!: ?String = None, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        if (memory) { a.add("MEMORY") }
        if (help) { a.add("HELP") }
        if (let Some(x) <- key) { a.add(elem(x)) }
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.DEBUG", a.toArray(), false)
        return asJson(r)
    }

    public func jsonDel(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.DEL", a.toArray(), true)
        return asJson(r)
    }

    public func jsonForget(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.FORGET", a.toArray(), true)
        return asJson(r)
    }

    public func jsonGet(key: String, indent!: ?String = None, newline!: ?String = None, space!: ?String = None, formatSTRING!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, paths!: Array<String> = []): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- indent) { a.add("INDENT"); a.add(elem(x)) }
        if (let Some(x) <- newline) { a.add("NEWLINE"); a.add(elem(x)) }
        if (let Some(x) <- space) { a.add("SPACE"); a.add(elem(x)) }
        if (formatSTRING) { a.add("STRING") }
        if (formatEXPAND1) { a.add("EXPAND1") }
        if (formatEXPAND) { a.add("EXPAND") }
        for (x in paths) { a.add(elem(x)) }
        let r = this.dispatch("JSON.GET", a.toArray(), false)
        return asJson(r)
    }

    public func jsonMerge(key: String, path: String, json: String, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(json))
        if (formatSTRING) { a.add("STRING") }
        if (formatJSON) { a.add("JSON") }
        if (formatBSON) { a.add("BSON") }
        let r = this.dispatch("JSON.MERGE", a.toArray(), true)
        return asJson(r)
    }

    public func jsonMget(keys: Array<String>, path: String): ?JsonValue {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        a.add(elem(path))
        let r = this.dispatch("JSON.MGET", a.toArray(), false)
        return asJson(r)
    }

    public func jsonMset(key: String, path: String, json: String): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(json))
        let r = this.dispatch("JSON.MSET", a.toArray(), true)
        return asJson(r)
    }

    public func jsonNumincrby(key: String, path: String, number: Float64): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(number))
        let r = this.dispatch("JSON.NUMINCRBY", a.toArray(), true)
        return asJson(r)
    }

    public func jsonNummultby(key: String, path: String, number: Float64): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(number))
        let r = this.dispatch("JSON.NUMMULTBY", a.toArray(), true)
        return asJson(r)
    }

    public func jsonNumpowby(key: String, path: String, number: Float64): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(number))
        let r = this.dispatch("JSON.NUMPOWBY", a.toArray(), true)
        return asJson(r)
    }

    public func jsonObjkeys(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.OBJKEYS", a.toArray(), false)
        return asJson(r)
    }

    public func jsonObjlen(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.OBJLEN", a.toArray(), false)
        return asJson(r)
    }

    public func jsonResp(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.RESP", a.toArray(), false)
        return asJson(r)
    }

    public func jsonSet(key: String, path: String, json: String, nx!: Bool = false, xx!: Bool = false, fphaBF16!: Bool = false, fphaFP16!: Bool = false, fphaFP32!: Bool = false, fphaFP64!: Bool = false, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        a.add(elem(json))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (fphaBF16) { a.add("BF16") }
        if (fphaFP16) { a.add("FP16") }
        if (fphaFP32) { a.add("FP32") }
        if (fphaFP64) { a.add("FP64") }
        if (formatSTRING) { a.add("STRING") }
        if (formatJSON) { a.add("JSON") }
        if (formatBSON) { a.add("BSON") }
        let r = this.dispatch("JSON.SET", a.toArray(), true)
        return asJson(r)
    }

    public func jsonStrappend(key: String, jsonString: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        a.add(elem(jsonString))
        let r = this.dispatch("JSON.STRAPPEND", a.toArray(), true)
        return asJson(r)
    }

    public func jsonStrlen(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.STRLEN", a.toArray(), false)
        return asJson(r)
    }

    public func jsonToggle(key: String, path: String): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(path))
        let r = this.dispatch("JSON.TOGGLE", a.toArray(), true)
        return asJson(r)
    }

    public func jsonType(key: String, path!: ?String = None): ?JsonValue {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- path) { a.add(elem(x)) }
        let r = this.dispatch("JSON.TYPE", a.toArray(), false)
        return asJson(r)
    }

    public func keys(pattern: String): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(pattern))
        let r = this.dispatch("KEYS", a.toArray(), false)
        return asStringList(r)
    }

    public func lastsave(): Int64 {
        let a = ArrayList<String>()
        let r = this.dispatch("LASTSAVE", a.toArray(), false)
        return asInt(r)
    }

    public func latency(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("LATENCY", a.toArray(), false)
        return PendingReply(r)
    }

    public func latencyDoctor(): String {
        let a = ArrayList<String>()
        a.add("DOCTOR")
        let r = this.dispatch("LATENCY", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func latencyGraph(event: String): String {
        let a = ArrayList<String>()
        a.add("GRAPH")
        a.add(elem(event))
        let r = this.dispatch("LATENCY", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func latencyHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("LATENCY", a.toArray(), false)
        return asStringList(r)
    }

    public func latencyHistogram(commands!: Array<String> = []): PendingReply {
        let a = ArrayList<String>()
        a.add("HISTOGRAM")
        for (x in commands) { a.add(elem(x)) }
        let r = this.dispatch("LATENCY", a.toArray(), false)
        return PendingReply(r)
    }

    public func latencyHistory(event: String): ArrayList<(Int64, Int64)> {
        let a = ArrayList<String>()
        a.add("HISTORY")
        a.add(elem(event))
        let r = this.dispatch("LATENCY", a.toArray(), false)
        return asIntPairList(r)
    }

    public func latencyLatest(): ArrayList<LatencyEvent> {
        let a = ArrayList<String>()
        a.add("LATEST")
        let r = this.dispatch("LATENCY", a.toArray(), false)
        return asLatencyEvents(r)
    }

    public func latencyReset(events!: Array<String> = []): Int64 {
        let a = ArrayList<String>()
        a.add("RESET")
        for (x in events) { a.add(elem(x)) }
        let r = this.dispatch("LATENCY", a.toArray(), false)
        return asInt(r)
    }

    public func lcs(key1: String, key2: String, len!: Bool = false, idx!: Bool = false, minMatchLen!: ?Int64 = None, withmatchlen!: Bool = false): ?String {
        let a = ArrayList<String>()
        a.add(elem(key1))
        a.add(elem(key2))
        if (len) { a.add("LEN") }
        if (idx) { a.add("IDX") }
        if (let Some(x) <- minMatchLen) { a.add("MINMATCHLEN"); a.add(elem(x)) }
        if (withmatchlen) { a.add("WITHMATCHLEN") }
        let r = this.dispatch("LCS", a.toArray(), false)
        return asString(r)
    }

    public func lindex(key: String, index: Int64): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(index))
        let r = this.dispatch("LINDEX", a.toArray(), false)
        return asString(r)
    }

    public func linsert(key: String, pivot: String, element: String, before!: Bool = false, after!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (before) { a.add("BEFORE") }
        if (after) { a.add("AFTER") }
        a.add(elem(pivot))
        a.add(elem(element))
        let r = this.dispatch("LINSERT", a.toArray(), true)
        return asInt(r)
    }

    public func llen(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("LLEN", a.toArray(), false)
        return asInt(r)
    }

    public func lmove(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        if (left) { a.add("LEFT") }
        if (right) { a.add("RIGHT") }
        if (left2) { a.add("LEFT") }
        if (right2) { a.add("RIGHT") }
        let r = this.dispatch("LMOVE", a.toArray(), true)
        return asString(r)
    }

    public func lmovem(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        if (left) { a.add("LEFT") }
        if (right) { a.add("RIGHT") }
        if (left2) { a.add("LEFT") }
        if (right2) { a.add("RIGHT") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- exactly) { a.add("EXACTLY"); a.add(elem(x)) }
        if (obo) { a.add("OBO") }
        if (bulk) { a.add("BULK") }
        let r = this.dispatch("LMOVEM", a.toArray(), true)
        return asOptStringList(r)
    }

    public func lmpop(keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (left) { a.add("LEFT") }
        if (right) { a.add("RIGHT") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("LMPOP", a.toArray(), true)
        return asOptKeyList(r)
    }

    public func lolwut(version!: ?Int64 = None): String {
        let a = ArrayList<String>()
        if (let Some(x) <- version) { a.add("VERSION"); a.add(elem(x)) }
        let r = this.dispatch("LOLWUT", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func lpop(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("LPOP", a.toArray(), true)
        return asString(r)
    }

    public func lpos(key: String, element: String, rank!: ?Int64 = None, maxlenLen!: ?Int64 = None): ?Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(element))
        if (let Some(x) <- rank) { a.add("RANK"); a.add(elem(x)) }
        if (let Some(x) <- maxlenLen) { a.add("MAXLEN"); a.add(elem(x)) }
        let r = this.dispatch("LPOS", a.toArray(), false)
        return asOptInt(r)
    }

    public func lpush(key: String, elements: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in elements) { a.add(elem(x)) }
        let r = this.dispatch("LPUSH", a.toArray(), true)
        return asInt(r)
    }

    public func lpushx(key: String, elements: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in elements) { a.add(elem(x)) }
        let r = this.dispatch("LPUSHX", a.toArray(), true)
        return asInt(r)
    }

    public func lrange(key: String, start: Int64, stop: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(stop))
        let r = this.dispatch("LRANGE", a.toArray(), false)
        return asStringList(r)
    }

    public func lrem(key: String, count: Int64, element: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(count))
        a.add(elem(element))
        let r = this.dispatch("LREM", a.toArray(), true)
        return asInt(r)
    }

    public func lset(key: String, index: Int64, element: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(index))
        a.add(elem(element))
        let r = this.dispatch("LSET", a.toArray(), true)
        return asBool(r)
    }

    public func ltrim(key: String, start: Int64, stop: Int64): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(stop))
        let r = this.dispatch("LTRIM", a.toArray(), true)
        return asBool(r)
    }

    public func memory(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("MEMORY", a.toArray(), false)
        return PendingReply(r)
    }

    public func memoryDoctor(): String {
        let a = ArrayList<String>()
        a.add("DOCTOR")
        let r = this.dispatch("MEMORY", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func memoryHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("MEMORY", a.toArray(), false)
        return asStringList(r)
    }

    public func memoryMallocStats(): String {
        let a = ArrayList<String>()
        a.add("MALLOC-STATS")
        let r = this.dispatch("MEMORY", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func memoryPurge(): Bool {
        let a = ArrayList<String>()
        a.add("PURGE")
        let r = this.dispatch("MEMORY", a.toArray(), false)
        return asBool(r)
    }

    public func memoryStats(): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add("STATS")
        let r = this.dispatch("MEMORY", a.toArray(), false)
        return asFlatMap(r)
    }

    public func memoryUsage(key: String, samplesCount!: ?Int64 = None): Int64 {
        let a = ArrayList<String>()
        a.add("USAGE")
        a.add(elem(key))
        if (let Some(x) <- samplesCount) { a.add("SAMPLES"); a.add(elem(x)) }
        let r = this.dispatch("MEMORY", a.toArray(), false)
        return asInt(r)
    }

    public func mget(keys: Array<String>): ArrayList<?String> {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("MGET", a.toArray(), false)
        return asOptStringList(r)
    }

    public func migrate(host: String, port: Int64, destinationDb: Int64, timeout: Duration, key!: ?String = None, emptyString!: Bool = false, copy!: Bool = false, replace!: Bool = false, auth!: ?String = None, auth2Username!: ?String = None, auth2Password!: ?String = None, keys!: Array<String> = []): Bool {
        let a = ArrayList<String>()
        a.add(elem(host))
        a.add(elem(port))
        if (let Some(x) <- key) { a.add(elem(x)) }
        if (emptyString) { a.add("") }
        a.add(elem(destinationDb))
        a.add(elem(timeout))
        if (copy) { a.add("COPY") }
        if (replace) { a.add("REPLACE") }
        if (let Some(x) <- auth) { a.add("AUTH"); a.add(elem(x)) }
        if ((auth2Username.isSome() || auth2Password.isSome())) {
            a.add("AUTH2")
            if (let Some(x) <- auth2Username) { a.add(elem(x)) }
            if (let Some(x) <- auth2Password) { a.add(elem(x)) }
        }
        if (keys.size > 0) {
            a.add("KEYS")
            for (x in keys) { a.add(elem(x)) }
        }
        let r = this.dispatch("MIGRATE", a.toArray(), true)
        return asBool(r)
    }

    public func module(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("MODULE", a.toArray(), false)
        return PendingReply(r)
    }

    public func moduleHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("MODULE", a.toArray(), false)
        return asStringList(r)
    }

    public func moduleList(): ArrayList<HashMap<String, String>> {
        let a = ArrayList<String>()
        a.add("LIST")
        let r = this.dispatch("MODULE", a.toArray(), false)
        return asFlatMapList(r)
    }

    public func moduleLoad(path: String, args!: Array<String> = []): Bool {
        let a = ArrayList<String>()
        a.add("LOAD")
        a.add(elem(path))
        for (x in args) { a.add(elem(x)) }
        let r = this.dispatch("MODULE", a.toArray(), false)
        return asBool(r)
    }

    public func moduleLoadex(path: String, names!: Array<(String, String)> = [], args!: Array<String> = []): Bool {
        let a = ArrayList<String>()
        a.add("LOADEX")
        a.add(elem(path))
        for (kv in names) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (args.size > 0) {
            a.add("ARGS")
            for (x in args) { a.add(elem(x)) }
        }
        let r = this.dispatch("MODULE", a.toArray(), false)
        return asBool(r)
    }

    public func moduleUnload(name: String): Bool {
        let a = ArrayList<String>()
        a.add("UNLOAD")
        a.add(elem(name))
        let r = this.dispatch("MODULE", a.toArray(), false)
        return asBool(r)
    }

    public func monitor(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("MONITOR", a.toArray(), false)
        return asBool(r)
    }

    public func move(key: String, db: Int64): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(db))
        let r = this.dispatch("MOVE", a.toArray(), true)
        return asBool(r)
    }

    public func mset(keys: Array<(String, String)>): Bool {
        let a = ArrayList<String>()
        for (kv in keys) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("MSET", a.toArray(), true)
        return asBool(r)
    }

    public func msetex(keys: Array<(String, String)>, nx!: Bool = false, xx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (kv in keys) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (let Some(x) <- exSeconds) { a.add("EX"); a.add(elem(x)) }
        if (let Some(x) <- pxMilliseconds) { a.add("PX"); a.add(elem(x)) }
        if (let Some(x) <- exatUnixTimeSeconds) { a.add("EXAT"); a.add(elem(x)) }
        if (let Some(x) <- pxatUnixTimeMilliseconds) { a.add("PXAT"); a.add(elem(x)) }
        if (keepttl) { a.add("KEEPTTL") }
        let r = this.dispatch("MSETEX", a.toArray(), true)
        return asBool(r)
    }

    public func msetnx(keys: Array<(String, String)>): Bool {
        let a = ArrayList<String>()
        for (kv in keys) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("MSETNX", a.toArray(), true)
        return asBool(r)
    }

    public func multi(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("MULTI", a.toArray(), false)
        return asBool(r)
    }

    public func object(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("OBJECT", a.toArray(), false)
        return PendingReply(r)
    }

    public func objectEncoding(key: String): ?String {
        let a = ArrayList<String>()
        a.add("ENCODING")
        a.add(elem(key))
        let r = this.dispatch("OBJECT", a.toArray(), false)
        return asString(r)
    }

    public func objectFreq(key: String): Int64 {
        let a = ArrayList<String>()
        a.add("FREQ")
        a.add(elem(key))
        let r = this.dispatch("OBJECT", a.toArray(), false)
        return asInt(r)
    }

    public func objectHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("OBJECT", a.toArray(), false)
        return asStringList(r)
    }

    public func objectIdletime(key: String): Int64 {
        let a = ArrayList<String>()
        a.add("IDLETIME")
        a.add(elem(key))
        let r = this.dispatch("OBJECT", a.toArray(), false)
        return asInt(r)
    }

    public func objectRefcount(key: String): Int64 {
        let a = ArrayList<String>()
        a.add("REFCOUNT")
        a.add(elem(key))
        let r = this.dispatch("OBJECT", a.toArray(), false)
        return asInt(r)
    }

    public func persist(key: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("PERSIST", a.toArray(), true)
        return asBool(r)
    }

    public func pexpire(key: String, milliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(milliseconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        let r = this.dispatch("PEXPIRE", a.toArray(), true)
        return asBool(r)
    }

    public func pexpireat(key: String, unixTimeMilliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(unixTimeMilliseconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        let r = this.dispatch("PEXPIREAT", a.toArray(), true)
        return asBool(r)
    }

    public func pexpiretime(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("PEXPIRETIME", a.toArray(), false)
        return asInt(r)
    }

    public func pfadd(key: String, elements!: Array<String> = []): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in elements) { a.add(elem(x)) }
        let r = this.dispatch("PFADD", a.toArray(), true)
        return asInt(r)
    }

    public func pfcount(keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("PFCOUNT", a.toArray(), false)
        return asInt(r)
    }

    public func pfdebug(subcommand: String, key: String): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(subcommand))
        a.add(elem(key))
        let r = this.dispatch("PFDEBUG", a.toArray(), true)
        return PendingReply(r)
    }

    public func pfmerge(destkey: String, sourcekeys!: Array<String> = []): Bool {
        let a = ArrayList<String>()
        a.add(elem(destkey))
        for (x in sourcekeys) { a.add(elem(x)) }
        let r = this.dispatch("PFMERGE", a.toArray(), true)
        return asBool(r)
    }

    public func pfselftest(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("PFSELFTEST", a.toArray(), false)
        return asBool(r)
    }

    public func ping(message!: ?String = None): String {
        let a = ArrayList<String>()
        if (let Some(x) <- message) { a.add(elem(x)) }
        let r = this.dispatch("PING", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func psetex(key: String, milliseconds: Int64, value: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(milliseconds))
        a.add(elem(value))
        let r = this.dispatch("PSETEX", a.toArray(), true)
        return asBool(r)
    }

    public func psync(replicationid: String, offset: Int64): String {
        let a = ArrayList<String>()
        a.add(elem(replicationid))
        a.add(elem(offset))
        let r = this.dispatch("PSYNC", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func pttl(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("PTTL", a.toArray(), false)
        return asInt(r)
    }

    public func publish(channel: String, message: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(channel))
        a.add(elem(message))
        let r = this.dispatch("PUBLISH", a.toArray(), false)
        return asInt(r)
    }

    public func pubsub(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("PUBSUB", a.toArray(), false)
        return PendingReply(r)
    }

    public func pubsubChannels(pattern!: ?String = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("CHANNELS")
        if (let Some(x) <- pattern) { a.add(elem(x)) }
        let r = this.dispatch("PUBSUB", a.toArray(), false)
        return asStringList(r)
    }

    public func pubsubHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("PUBSUB", a.toArray(), false)
        return asStringList(r)
    }

    public func pubsubNumpat(): Int64 {
        let a = ArrayList<String>()
        a.add("NUMPAT")
        let r = this.dispatch("PUBSUB", a.toArray(), false)
        return asInt(r)
    }

    public func pubsubNumsub(channels!: Array<String> = []): ArrayList<(String, Int64)> {
        let a = ArrayList<String>()
        a.add("NUMSUB")
        for (x in channels) { a.add(elem(x)) }
        let r = this.dispatch("PUBSUB", a.toArray(), false)
        return asStringIntPairs(r)
    }

    public func pubsubShardchannels(pattern!: ?String = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("SHARDCHANNELS")
        if (let Some(x) <- pattern) { a.add(elem(x)) }
        let r = this.dispatch("PUBSUB", a.toArray(), false)
        return asStringList(r)
    }

    public func pubsubShardnumsub(shardchannels!: Array<String> = []): ArrayList<(String, Int64)> {
        let a = ArrayList<String>()
        a.add("SHARDNUMSUB")
        for (x in shardchannels) { a.add(elem(x)) }
        let r = this.dispatch("PUBSUB", a.toArray(), false)
        return asStringIntPairs(r)
    }

    public func quit(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("QUIT", a.toArray(), false)
        return asBool(r)
    }

    public func randomkey(): ?String {
        let a = ArrayList<String>()
        let r = this.dispatch("RANDOMKEY", a.toArray(), false)
        return asString(r)
    }

    public func readonly(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("READONLY", a.toArray(), false)
        return asBool(r)
    }

    public func readwrite(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("READWRITE", a.toArray(), false)
        return asBool(r)
    }

    public func rename(key: String, newkey: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(newkey))
        let r = this.dispatch("RENAME", a.toArray(), true)
        return asBool(r)
    }

    public func renamenx(key: String, newkey: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(newkey))
        let r = this.dispatch("RENAMENX", a.toArray(), true)
        return asBool(r)
    }

    public func replconf(): String {
        let a = ArrayList<String>()
        let r = this.dispatch("REPLCONF", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func replicaof(host!: ?String = None, port!: ?Int64 = None, no!: Bool = false, one!: Bool = false): Bool {
        let a = ArrayList<String>()
        if (let Some(x) <- host) { a.add(elem(x)) }
        if (let Some(x) <- port) { a.add(elem(x)) }
        if (no) { a.add("NO") }
        if (one) { a.add("ONE") }
        let r = this.dispatch("REPLICAOF", a.toArray(), false)
        return asBool(r)
    }

    public func reset(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("RESET", a.toArray(), false)
        return asBool(r)
    }

    public func restore(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(ttl))
        a.add(elem(serializedValue))
        if (replace) { a.add("REPLACE") }
        if (absttl) { a.add("ABSTTL") }
        if (let Some(x) <- idletimeSeconds) { a.add("IDLETIME"); a.add(elem(x)) }
        if (let Some(x) <- frequency) { a.add("FREQ"); a.add(elem(x)) }
        let r = this.dispatch("RESTORE", a.toArray(), true)
        return asBool(r)
    }

    public func restoreAsking(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(ttl))
        a.add(elem(serializedValue))
        if (replace) { a.add("REPLACE") }
        if (absttl) { a.add("ABSTTL") }
        if (let Some(x) <- idletimeSeconds) { a.add("IDLETIME"); a.add(elem(x)) }
        if (let Some(x) <- frequency) { a.add("FREQ"); a.add(elem(x)) }
        let r = this.dispatch("RESTORE-ASKING", a.toArray(), true)
        return asBool(r)
    }

    public func role(): PendingReply {
        let a = ArrayList<String>()
        let r = this.dispatch("ROLE", a.toArray(), false)
        return PendingReply(r)
    }

    public func rpop(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("RPOP", a.toArray(), true)
        return asString(r)
    }

    public func rpoplpush(source: String, destination: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        let r = this.dispatch("RPOPLPUSH", a.toArray(), true)
        return asString(r)
    }

    public func rpush(key: String, elements: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in elements) { a.add(elem(x)) }
        let r = this.dispatch("RPUSH", a.toArray(), true)
        return asInt(r)
    }

    public func rpushx(key: String, elements: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in elements) { a.add(elem(x)) }
        let r = this.dispatch("RPUSHX", a.toArray(), true)
        return asInt(r)
    }

    public func sadd(key: String, members: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in members) { a.add(elem(x)) }
        let r = this.dispatch("SADD", a.toArray(), true)
        return asInt(r)
    }

    public func saddex(key: String, membersMembers: Array<String>, mnx!: Bool = false, mxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (mnx) { a.add("MNX") }
        if (mxx) { a.add("MXX") }
        if (let Some(x) <- exSeconds) { a.add("EX"); a.add(elem(x)) }
        if (let Some(x) <- pxMilliseconds) { a.add("PX"); a.add(elem(x)) }
        if (let Some(x) <- exatUnixTimeSeconds) { a.add("EXAT"); a.add(elem(x)) }
        if (let Some(x) <- pxatUnixTimeMilliseconds) { a.add("PXAT"); a.add(elem(x)) }
        if (keepttl) { a.add("KEEPTTL") }
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SADDEX", a.toArray(), true)
        return asInt(r)
    }

    public func save(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("SAVE", a.toArray(), false)
        return asBool(r)
    }

    public func scan(cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None, typeCmd!: ?String = None): (Int64, ArrayList<String>) {
        let a = ArrayList<String>()
        a.add(elem(cursor))
        if (let Some(x) <- matchCmdPattern) { a.add("MATCH"); a.add(elem(x)) }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- typeCmd) { a.add("TYPE"); a.add(elem(x)) }
        let r = this.dispatch("SCAN", a.toArray(), false)
        return asCursorList(r)
    }

    public func scard(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("SCARD", a.toArray(), false)
        return asInt(r)
    }

    public func script(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("SCRIPT", a.toArray(), false)
        return PendingReply(r)
    }

    public func scriptDebug(yes!: Bool = false, sync!: Bool = false, no!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("DEBUG")
        if (yes) { a.add("YES") }
        if (sync) { a.add("SYNC") }
        if (no) { a.add("NO") }
        let r = this.dispatch("SCRIPT", a.toArray(), false)
        return asBool(r)
    }

    public func scriptExists(sha1s: Array<String>): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add("EXISTS")
        for (x in sha1s) { a.add(elem(x)) }
        let r = this.dispatch("SCRIPT", a.toArray(), false)
        return asBoolList(r)
    }

    public func scriptFlush(async!: Bool = false, sync!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add("FLUSH")
        if (async) { a.add("ASYNC") }
        if (sync) { a.add("SYNC") }
        let r = this.dispatch("SCRIPT", a.toArray(), false)
        return asBool(r)
    }

    public func scriptHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("SCRIPT", a.toArray(), false)
        return asStringList(r)
    }

    public func scriptKill(): Bool {
        let a = ArrayList<String>()
        a.add("KILL")
        let r = this.dispatch("SCRIPT", a.toArray(), false)
        return asBool(r)
    }

    public func scriptLoad(script: String): String {
        let a = ArrayList<String>()
        a.add("LOAD")
        a.add(elem(script))
        let r = this.dispatch("SCRIPT", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func sdiff(keys: Array<String>): ArrayList<String> {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("SDIFF", a.toArray(), false)
        return asStringList(r)
    }

    public func sdiffcard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (let Some(x) <- limit) { a.add("LIMIT"); a.add(elem(x)) }
        let r = this.dispatch("SDIFFCARD", a.toArray(), false)
        return asInt(r)
    }

    public func sdiffstore(destination: String, keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(destination))
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("SDIFFSTORE", a.toArray(), true)
        return asInt(r)
    }

    public func select(index: Int64): Bool {
        let a = ArrayList<String>()
        a.add(elem(index))
        let r = this.dispatch("SELECT", a.toArray(), false)
        return asBool(r)
    }

    public func set(key: String, value: String, nx!: Bool = false, xx!: Bool = false, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None, get!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(value))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (let Some(x) <- ifeqValue) { a.add("IFEQ"); a.add(elem(x)) }
        if (let Some(x) <- ifneValue) { a.add("IFNE"); a.add(elem(x)) }
        if (let Some(x) <- ifdeqDigest) { a.add("IFDEQ"); a.add(elem(x)) }
        if (let Some(x) <- ifdneDigest) { a.add("IFDNE"); a.add(elem(x)) }
        if (get) { a.add("GET") }
        if (let Some(x) <- exSeconds) { a.add("EX"); a.add(elem(x)) }
        if (let Some(x) <- pxMilliseconds) { a.add("PX"); a.add(elem(x)) }
        if (let Some(x) <- exatUnixTimeSeconds) { a.add("EXAT"); a.add(elem(x)) }
        if (let Some(x) <- pxatUnixTimeMilliseconds) { a.add("PXAT"); a.add(elem(x)) }
        if (keepttl) { a.add("KEEPTTL") }
        let r = this.dispatch("SET", a.toArray(), true)
        return asBool(r)
    }

    public func setbit(key: String, offset: Int64, value: Int64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(offset))
        a.add(elem(value))
        let r = this.dispatch("SETBIT", a.toArray(), true)
        return asInt(r)
    }

    public func setex(key: String, seconds: Int64, value: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(seconds))
        a.add(elem(value))
        let r = this.dispatch("SETEX", a.toArray(), true)
        return asBool(r)
    }

    public func setnx(key: String, value: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(value))
        let r = this.dispatch("SETNX", a.toArray(), true)
        return asBool(r)
    }

    public func setrange(key: String, offset: Int64, value: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(offset))
        a.add(elem(value))
        let r = this.dispatch("SETRANGE", a.toArray(), true)
        return asInt(r)
    }

    public func sexpire(key: String, seconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(seconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SEXPIRE", a.toArray(), true)
        return asIntList(r)
    }

    public func sexpireat(key: String, unixTimeSeconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(unixTimeSeconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SEXPIREAT", a.toArray(), true)
        return asIntList(r)
    }

    public func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SEXPIRETIME", a.toArray(), false)
        return asIntList(r)
    }

    public func shutdown(nosave!: Bool = false, save!: Bool = false, now!: Bool = false, force!: Bool = false, abort!: Bool = false): Bool {
        let a = ArrayList<String>()
        if (nosave) { a.add("NOSAVE") }
        if (save) { a.add("SAVE") }
        if (now) { a.add("NOW") }
        if (force) { a.add("FORCE") }
        if (abort) { a.add("ABORT") }
        let r = this.dispatch("SHUTDOWN", a.toArray(), false)
        return asBool(r)
    }

    public func sinter(keys: Array<String>): ArrayList<String> {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("SINTER", a.toArray(), false)
        return asStringList(r)
    }

    public func sintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (let Some(x) <- limit) { a.add("LIMIT"); a.add(elem(x)) }
        let r = this.dispatch("SINTERCARD", a.toArray(), false)
        return asInt(r)
    }

    public func sinterstore(destination: String, keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(destination))
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("SINTERSTORE", a.toArray(), true)
        return asInt(r)
    }

    public func sismember(key: String, member: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member))
        let r = this.dispatch("SISMEMBER", a.toArray(), false)
        return asBool(r)
    }

    public func slaveof(host!: ?String = None, port!: ?Int64 = None, no!: Bool = false, one!: Bool = false): Bool {
        let a = ArrayList<String>()
        if (let Some(x) <- host) { a.add(elem(x)) }
        if (let Some(x) <- port) { a.add(elem(x)) }
        if (no) { a.add("NO") }
        if (one) { a.add("ONE") }
        let r = this.dispatch("SLAVEOF", a.toArray(), false)
        return asBool(r)
    }

    public func slowlog(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("SLOWLOG", a.toArray(), false)
        return PendingReply(r)
    }

    public func slowlogGet(count!: ?Int64 = None): ArrayList<SlowlogEntry> {
        let a = ArrayList<String>()
        a.add("GET")
        if (let Some(x) <- count) { a.add(elem(x)) }
        let r = this.dispatch("SLOWLOG", a.toArray(), false)
        return asSlowlogEntries(r)
    }

    public func slowlogHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("SLOWLOG", a.toArray(), false)
        return asStringList(r)
    }

    public func slowlogLen(): Int64 {
        let a = ArrayList<String>()
        a.add("LEN")
        let r = this.dispatch("SLOWLOG", a.toArray(), false)
        return asInt(r)
    }

    public func slowlogReset(): Bool {
        let a = ArrayList<String>()
        a.add("RESET")
        let r = this.dispatch("SLOWLOG", a.toArray(), false)
        return asBool(r)
    }

    public func smembers(key: String): HashSet<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("SMEMBERS", a.toArray(), false)
        return asStringSet(r)
    }

    public func smismember(key: String, members: Array<String>): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in members) { a.add(elem(x)) }
        let r = this.dispatch("SMISMEMBER", a.toArray(), false)
        return asBoolList(r)
    }

    public func smove(source: String, destination: String, member: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        a.add(elem(member))
        let r = this.dispatch("SMOVE", a.toArray(), true)
        return asBool(r)
    }

    public func sort(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- byPattern) { a.add("BY"); a.add(elem(x)) }
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        if (getPatterns.size > 0) {
            a.add("GET")
            for (x in getPatterns) { a.add(elem(x)) }
        }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        if (alphaSorting) { a.add("ALPHA") }
        let r = this.dispatch("SORT", a.toArray(), true)
        return asStringList(r)
    }

    public func sortRo(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- byPattern) { a.add("BY"); a.add(elem(x)) }
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        if (getPatterns.size > 0) {
            a.add("GET")
            for (x in getPatterns) { a.add(elem(x)) }
        }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        if (alphaSorting) { a.add("ALPHA") }
        let r = this.dispatch("SORT_RO", a.toArray(), false)
        return asStringList(r)
    }

    public func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SPERSIST", a.toArray(), true)
        return asIntList(r)
    }

    public func spexpire(key: String, milliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(milliseconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SPEXPIRE", a.toArray(), true)
        return asIntList(r)
    }

    public func spexpireat(key: String, unixTimeMilliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(unixTimeMilliseconds))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SPEXPIREAT", a.toArray(), true)
        return asIntList(r)
    }

    public func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SPEXPIRETIME", a.toArray(), false)
        return asIntList(r)
    }

    public func spop(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("SPOP", a.toArray(), true)
        return asString(r)
    }

    public func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("SPTTL", a.toArray(), false)
        return asIntList(r)
    }

    public func spublish(shardchannel: String, message: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(shardchannel))
        a.add(elem(message))
        let r = this.dispatch("SPUBLISH", a.toArray(), false)
        return asInt(r)
    }

    public func srandmember(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("SRANDMEMBER", a.toArray(), false)
        return asString(r)
    }

    public func srem(key: String, members: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in members) { a.add(elem(x)) }
        let r = this.dispatch("SREM", a.toArray(), true)
        return asInt(r)
    }

    public func sscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(cursor))
        if (let Some(x) <- matchCmdPattern) { a.add("MATCH"); a.add(elem(x)) }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("SSCAN", a.toArray(), false)
        return asCursorList(r)
    }

    public func strlen(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("STRLEN", a.toArray(), false)
        return asInt(r)
    }

    public func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("STTL", a.toArray(), false)
        return asIntList(r)
    }

    public func substr(key: String, start: Int64, end: Int64): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        let r = this.dispatch("SUBSTR", a.toArray(), false)
        return asString(r)
    }

    public func sunion(keys: Array<String>): ArrayList<String> {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("SUNION", a.toArray(), false)
        return asStringList(r)
    }

    public func sunioncard(keys: Array<String>, approx!: Bool = false, limit!: ?Int64 = None): Int64 {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (approx) { a.add("APPROX") }
        if (let Some(x) <- limit) { a.add("LIMIT"); a.add(elem(x)) }
        let r = this.dispatch("SUNIONCARD", a.toArray(), false)
        return asInt(r)
    }

    public func sunionstore(destination: String, keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(destination))
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("SUNIONSTORE", a.toArray(), true)
        return asInt(r)
    }

    public func swapdb(index1: Int64, index2: Int64): Bool {
        let a = ArrayList<String>()
        a.add(elem(index1))
        a.add(elem(index2))
        let r = this.dispatch("SWAPDB", a.toArray(), true)
        return asBool(r)
    }

    public func sync(): PendingReply {
        let a = ArrayList<String>()
        let r = this.dispatch("SYNC", a.toArray(), false)
        return PendingReply(r)
    }

    public func tdigestAdd(key: String, values: Array<Float64>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in values) { a.add(elem(x)) }
        let r = this.dispatch("TDIGEST.ADD", a.toArray(), true)
        return asInt(r)
    }

    public func tdigestByrank(key: String, ranks: Array<Float64>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in ranks) { a.add(elem(x)) }
        let r = this.dispatch("TDIGEST.BYRANK", a.toArray(), false)
        return asInt(r)
    }

    public func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in reverseRanks) { a.add(elem(x)) }
        let r = this.dispatch("TDIGEST.BYREVRANK", a.toArray(), false)
        return asInt(r)
    }

    public func tdigestCdf(key: String, values: Array<Float64>): Float64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in values) { a.add(elem(x)) }
        let r = this.dispatch("TDIGEST.CDF", a.toArray(), false)
        return asFloat(r)
    }

    public func tdigestCreate(key: String, compressionToken!: Bool = false, compression!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (compressionToken) { a.add("COMPRESSION") }
        if (let Some(x) <- compression) { a.add(elem(x)) }
        let r = this.dispatch("TDIGEST.CREATE", a.toArray(), true)
        return asBool(r)
    }

    public func tdigestInfo(key: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("TDIGEST.INFO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func tdigestMax(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("TDIGEST.MAX", a.toArray(), false)
        return asInt(r)
    }

    public func tdigestMerge(destinationKey: String, sourceKeys: Array<String>, compressionToken!: Bool = false, compression!: ?Int64 = None, overrideCmd!: Bool = false): Bool {
        let a = ArrayList<String>()
        a.add(elem(destinationKey))
        a.add(sourceKeys.size.toString())
        for (x in sourceKeys) { a.add(elem(x)) }
        if (compressionToken) { a.add("COMPRESSION") }
        if (let Some(x) <- compression) { a.add(elem(x)) }
        if (overrideCmd) { a.add("OVERRIDE") }
        let r = this.dispatch("TDIGEST.MERGE", a.toArray(), true)
        return asBool(r)
    }

    public func tdigestMin(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("TDIGEST.MIN", a.toArray(), false)
        return asInt(r)
    }

    public func tdigestQuantile(key: String, quantiles: Array<Float64>): ArrayList<Float64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in quantiles) { a.add(elem(x)) }
        let r = this.dispatch("TDIGEST.QUANTILE", a.toArray(), false)
        return asFloatList(r)
    }

    public func tdigestRank(key: String, values: Array<Float64>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in values) { a.add(elem(x)) }
        let r = this.dispatch("TDIGEST.RANK", a.toArray(), false)
        return asInt(r)
    }

    public func tdigestReset(key: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("TDIGEST.RESET", a.toArray(), true)
        return asBool(r)
    }

    public func tdigestRevrank(key: String, values: Array<Float64>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in values) { a.add(elem(x)) }
        let r = this.dispatch("TDIGEST.REVRANK", a.toArray(), false)
        return asInt(r)
    }

    public func tdigestTrimmedMean(key: String, lowCutQuantile: Float64, highCutQuantile: Float64): Float64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(lowCutQuantile))
        a.add(elem(highCutQuantile))
        let r = this.dispatch("TDIGEST.TRIMMED_MEAN", a.toArray(), false)
        return asFloat(r)
    }

    public func time(): (Int64, Int64) {
        let a = ArrayList<String>()
        let r = this.dispatch("TIME", a.toArray(), false)
        return asIntPair(r)
    }

    public func topkAdd(key: String, items: Array<String>): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in items) { a.add(elem(x)) }
        let r = this.dispatch("TOPK.ADD", a.toArray(), true)
        return asOptStringList(r)
    }

    public func topkCount(key: String, items: Array<String>): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in items) { a.add(elem(x)) }
        let r = this.dispatch("TOPK.COUNT", a.toArray(), false)
        return asIntList(r)
    }

    public func topkIncrby(key: String, items: Array<(String, Int64)>): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (kv in items) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("TOPK.INCRBY", a.toArray(), true)
        return asOptStringList(r)
    }

    public func topkInfo(key: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("TOPK.INFO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func topkList(key: String, withcount!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (withcount) { a.add("WITHCOUNT") }
        let r = this.dispatch("TOPK.LIST", a.toArray(), false)
        return asStringList(r)
    }

    public func topkQuery(key: String, items: Array<String>): ArrayList<Bool> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in items) { a.add(elem(x)) }
        let r = this.dispatch("TOPK.QUERY", a.toArray(), false)
        return asBoolList(r)
    }

    public func topkReserve(key: String, topk: Int64, width!: ?Int64 = None, depth!: ?Int64 = None, decay!: ?Float64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(topk))
        if (let Some(x) <- width) { a.add(elem(x)) }
        if (let Some(x) <- depth) { a.add(elem(x)) }
        if (let Some(x) <- decay) { a.add(elem(x)) }
        let r = this.dispatch("TOPK.RESERVE", a.toArray(), true)
        return asBool(r)
    }

    public func touch(keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("TOUCH", a.toArray(), false)
        return asInt(r)
    }

    public func trimslots(ranges: Array<(Int64, Int64)>): Bool {
        let a = ArrayList<String>()
        a.add("RANGES")
        a.add(ranges.size.toString())
        for (kv in ranges) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("TRIMSLOTS", a.toArray(), true)
        return asBool(r)
    }

    public func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64 = None, eNCODING!: Bool = false, cOMPRESSED!: Bool = false, uNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, dUPLICATEPOLICY!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, oNDUPLICATE!: Bool = false, bLOCK2!: ?Duration = None, fIRST2!: Bool = false, lAST2!: Bool = false, mIN2!: Bool = false, mAX2!: Bool = false, sUM2!: Bool = false, iGNORE!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, lABELS!: Bool = false, labels!: Array<(String, String)> = []): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(timestamp))
        a.add(elem(value))
        if (let Some(x) <- retentionPeriod) { a.add("RETENTION"); a.add(elem(x)) }
        if (eNCODING) { a.add("ENCODING") }
        if (cOMPRESSED) { a.add("COMPRESSED") }
        if (uNCOMPRESSED) { a.add("UNCOMPRESSED") }
        if (let Some(x) <- chunkSizeSize) { a.add("CHUNK_SIZE"); a.add(elem(x)) }
        if (dUPLICATEPOLICY) { a.add("DUPLICATE_POLICY") }
        if (let Some(x) <- bLOCK) { a.add("BLOCK"); a.add(elem(x)) }
        if (fIRST) { a.add("FIRST") }
        if (lAST) { a.add("LAST") }
        if (mIN) { a.add("MIN") }
        if (mAX) { a.add("MAX") }
        if (sUM) { a.add("SUM") }
        if (oNDUPLICATE) { a.add("ON_DUPLICATE") }
        if (let Some(x) <- bLOCK2) { a.add("BLOCK"); a.add(elem(x)) }
        if (fIRST2) { a.add("FIRST") }
        if (lAST2) { a.add("LAST") }
        if (mIN2) { a.add("MIN") }
        if (mAX2) { a.add("MAX") }
        if (sUM2) { a.add("SUM") }
        if (iGNORE) { a.add("IGNORE") }
        if (let Some(x) <- ignoreMaxTimediff) { a.add(elem(x)) }
        if (let Some(x) <- ignoreMaxValDiff) { a.add(elem(x)) }
        if (lABELS) { a.add("LABELS") }
        for (kv in labels) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("TS.ADD", a.toArray(), true)
        return asInt(r)
    }

    public func tsAlter(key: String, retentionPeriod!: ?Int64 = None, chunkSizeSize!: ?Int64 = None, dUPLICATEPOLICY!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, iGNORE!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, lABELS!: Bool = false, labels!: Array<(String, String)> = []): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- retentionPeriod) { a.add("RETENTION"); a.add(elem(x)) }
        if (let Some(x) <- chunkSizeSize) { a.add("CHUNK_SIZE"); a.add(elem(x)) }
        if (dUPLICATEPOLICY) { a.add("DUPLICATE_POLICY") }
        if (let Some(x) <- bLOCK) { a.add("BLOCK"); a.add(elem(x)) }
        if (fIRST) { a.add("FIRST") }
        if (lAST) { a.add("LAST") }
        if (mIN) { a.add("MIN") }
        if (mAX) { a.add("MAX") }
        if (sUM) { a.add("SUM") }
        if (iGNORE) { a.add("IGNORE") }
        if (let Some(x) <- ignoreMaxTimediff) { a.add(elem(x)) }
        if (let Some(x) <- ignoreMaxValDiff) { a.add(elem(x)) }
        if (lABELS) { a.add("LABELS") }
        for (kv in labels) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("TS.ALTER", a.toArray(), true)
        return asBool(r)
    }

    public func tsCreate(key: String, retentionPeriod!: ?Int64 = None, eNCODING!: Bool = false, cOMPRESSED!: Bool = false, uNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, dUPLICATEPOLICY!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, iGNORE!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, lABELS!: Bool = false, labels!: Array<(String, String)> = []): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- retentionPeriod) { a.add("RETENTION"); a.add(elem(x)) }
        if (eNCODING) { a.add("ENCODING") }
        if (cOMPRESSED) { a.add("COMPRESSED") }
        if (uNCOMPRESSED) { a.add("UNCOMPRESSED") }
        if (let Some(x) <- chunkSizeSize) { a.add("CHUNK_SIZE"); a.add(elem(x)) }
        if (dUPLICATEPOLICY) { a.add("DUPLICATE_POLICY") }
        if (let Some(x) <- bLOCK) { a.add("BLOCK"); a.add(elem(x)) }
        if (fIRST) { a.add("FIRST") }
        if (lAST) { a.add("LAST") }
        if (mIN) { a.add("MIN") }
        if (mAX) { a.add("MAX") }
        if (sUM) { a.add("SUM") }
        if (iGNORE) { a.add("IGNORE") }
        if (let Some(x) <- ignoreMaxTimediff) { a.add(elem(x)) }
        if (let Some(x) <- ignoreMaxValDiff) { a.add(elem(x)) }
        if (lABELS) { a.add("LABELS") }
        for (kv in labels) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("TS.CREATE", a.toArray(), true)
        return asBool(r)
    }

    public func tsCreaterule(sourceKey: String, destKey: String, bucketDuration: Int64, aGGREGATION!: Bool = false, avg!: Bool = false, sum!: Bool = false, min!: Bool = false, max!: Bool = false, range!: Bool = false, count!: Bool = false, first!: Bool = false, last!: Bool = false, stdP!: Bool = false, stdS!: Bool = false, varP!: Bool = false, varS!: Bool = false, twa!: Bool = false, countnan!: Bool = false, countall!: Bool = false, alignTimestamp!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(sourceKey))
        a.add(elem(destKey))
        if (aGGREGATION) { a.add("AGGREGATION") }
        if (avg) { a.add("avg") }
        if (sum) { a.add("sum") }
        if (min) { a.add("min") }
        if (max) { a.add("max") }
        if (range) { a.add("range") }
        if (count) { a.add("count") }
        if (first) { a.add("first") }
        if (last) { a.add("last") }
        if (stdP) { a.add("std.p") }
        if (stdS) { a.add("std.s") }
        if (varP) { a.add("var.p") }
        if (varS) { a.add("var.s") }
        if (twa) { a.add("twa") }
        if (countnan) { a.add("countnan") }
        if (countall) { a.add("countall") }
        a.add(elem(bucketDuration))
        if (let Some(x) <- alignTimestamp) { a.add(elem(x)) }
        let r = this.dispatch("TS.CREATERULE", a.toArray(), true)
        return asBool(r)
    }

    public func tsDecrby(key: String, subtrahend: Float64, timestampToken!: Bool = false, timestamp!: ?String = None, retentionToken!: Bool = false, retentionPeriod!: ?Int64 = None, encodingToken!: Bool = false, compressed!: Bool = false, uncompressed!: Bool = false, chunkSizeToken!: Bool = false, size!: ?Int64 = None, duplicatePolicyToken!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, ignoreToken!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsToken!: Bool = false, labels!: Array<(String, String)> = []): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(subtrahend))
        if (timestampToken) { a.add("TIMESTAMP") }
        if (let Some(x) <- timestamp) { a.add(elem(x)) }
        if (retentionToken) { a.add("RETENTION") }
        if (let Some(x) <- retentionPeriod) { a.add(elem(x)) }
        if (encodingToken) { a.add("ENCODING") }
        if (compressed) { a.add("COMPRESSED") }
        if (uncompressed) { a.add("UNCOMPRESSED") }
        if (chunkSizeToken) { a.add("CHUNK_SIZE") }
        if (let Some(x) <- size) { a.add(elem(x)) }
        if (duplicatePolicyToken) { a.add("DUPLICATE_POLICY") }
        if (let Some(x) <- bLOCK) { a.add("BLOCK"); a.add(elem(x)) }
        if (fIRST) { a.add("FIRST") }
        if (lAST) { a.add("LAST") }
        if (mIN) { a.add("MIN") }
        if (mAX) { a.add("MAX") }
        if (sUM) { a.add("SUM") }
        if (ignoreToken) { a.add("IGNORE") }
        if (let Some(x) <- ignoreMaxTimeDiff) { a.add(elem(x)) }
        if (let Some(x) <- ignoreMaxValDiff) { a.add(elem(x)) }
        if (labelsToken) { a.add("LABELS") }
        for (kv in labels) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("TS.DECRBY", a.toArray(), true)
        return asInt(r)
    }

    public func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(fromTimestamp))
        a.add(elem(toTimestamp))
        let r = this.dispatch("TS.DEL", a.toArray(), true)
        return asInt(r)
    }

    public func tsDeleterule(sourceKey: String, destKey: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(sourceKey))
        a.add(elem(destKey))
        let r = this.dispatch("TS.DELETERULE", a.toArray(), true)
        return asBool(r)
    }

    public func tsGet(key: String, latest!: Bool = false): ?TsSample {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (latest) { a.add("LATEST") }
        let r = this.dispatch("TS.GET", a.toArray(), false)
        return asTsSampleOpt(r)
    }

    public func tsIncrby(key: String, addend: Float64, timestampToken!: Bool = false, timestamp!: ?String = None, retentionToken!: Bool = false, retentionPeriod!: ?Int64 = None, encodingToken!: Bool = false, cOMPRESSED!: Bool = false, uNCOMPRESSED!: Bool = false, chunkSizeToken!: Bool = false, size!: ?Int64 = None, duplicatePolicyToken!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, ignoreToken!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsToken!: Bool = false, labels!: Array<(String, String)> = []): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(addend))
        if (timestampToken) { a.add("TIMESTAMP") }
        if (let Some(x) <- timestamp) { a.add(elem(x)) }
        if (retentionToken) { a.add("RETENTION") }
        if (let Some(x) <- retentionPeriod) { a.add(elem(x)) }
        if (encodingToken) { a.add("ENCODING") }
        if (cOMPRESSED) { a.add("COMPRESSED") }
        if (uNCOMPRESSED) { a.add("UNCOMPRESSED") }
        if (chunkSizeToken) { a.add("CHUNK_SIZE") }
        if (let Some(x) <- size) { a.add(elem(x)) }
        if (duplicatePolicyToken) { a.add("DUPLICATE_POLICY") }
        if (let Some(x) <- bLOCK) { a.add("BLOCK"); a.add(elem(x)) }
        if (fIRST) { a.add("FIRST") }
        if (lAST) { a.add("LAST") }
        if (mIN) { a.add("MIN") }
        if (mAX) { a.add("MAX") }
        if (sUM) { a.add("SUM") }
        if (ignoreToken) { a.add("IGNORE") }
        if (let Some(x) <- ignoreMaxTimeDiff) { a.add(elem(x)) }
        if (let Some(x) <- ignoreMaxValDiff) { a.add(elem(x)) }
        if (labelsToken) { a.add("LABELS") }
        for (kv in labels) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("TS.INCRBY", a.toArray(), true)
        return asInt(r)
    }

    public func tsInfo(key: String, dEBUG!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (dEBUG) { a.add("DEBUG") }
        let r = this.dispatch("TS.INFO", a.toArray(), false)
        return PendingReply(r)
    }

    public func tsMadd(key: String, timestamp: String, value: Float64): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(timestamp))
        a.add(elem(value))
        let r = this.dispatch("TS.MADD", a.toArray(), true)
        return asIntList(r)
    }

    public func tsMget(filterExprs: Array<String>, latest!: Bool = false, withlabels!: Bool = false, selectedLabelsToken!: Bool = false, labels!: Array<String> = [], filterToken!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        if (latest) { a.add("LATEST") }
        if (withlabels) { a.add("WITHLABELS") }
        if (selectedLabelsToken) { a.add("SELECTED_LABELS") }
        for (x in labels) { a.add(elem(x)) }
        if (filterToken) { a.add("FILTER") }
        for (x in filterExprs) { a.add(elem(x)) }
        let r = this.dispatch("TS.MGET", a.toArray(), false)
        return PendingReply(r)
    }

    public func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, lATEST!: Bool = false, fILTERBYTS!: Bool = false, timestamps!: Array<String> = [], fILTERBYVALUE!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, wITHLABELS!: Bool = false, sELECTEDLABELS!: Bool = false, labels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aGGREGATION!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, mid!: Bool = false, start!: Bool = false, end!: Bool = false, arg!: Bool = false, arg2!: Bool = false, arg3!: Bool = false, eMPTY!: Bool = false, fILTER!: Bool = false, gROUPBY!: Bool = false, label!: ?String = None, rEDUCE!: Bool = false, avg!: Bool = false, sum!: Bool = false, min2!: Bool = false, max2!: Bool = false, range!: Bool = false, count2!: Bool = false, first!: Bool = false, last!: Bool = false, stdP!: Bool = false, stdS!: Bool = false, varP!: Bool = false, varS!: Bool = false, twa!: Bool = false, countnan!: Bool = false, countall!: Bool = false, eXCLUDEEMPTY!: Bool = false): ArrayList<TsSample> {
        let a = ArrayList<String>()
        a.add(elem(fromTimestamp))
        a.add(elem(toTimestamp))
        if (lATEST) { a.add("LATEST") }
        if (fILTERBYTS) { a.add("FILTER_BY_TS") }
        for (x in timestamps) { a.add(elem(x)) }
        if (fILTERBYVALUE) { a.add("FILTER_BY_VALUE") }
        if (let Some(x) <- min) { a.add(elem(x)) }
        if (let Some(x) <- max) { a.add(elem(x)) }
        if (wITHLABELS) { a.add("WITHLABELS") }
        if (sELECTEDLABELS) { a.add("SELECTED_LABELS") }
        for (x in labels) { a.add(elem(x)) }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- alignment) { a.add("ALIGN"); a.add(elem(x)) }
        if (aGGREGATION) { a.add("AGGREGATION") }
        if (let Some(x) <- aggregators) { a.add(elem(x)) }
        if (let Some(x) <- bucketDuration) { a.add(elem(x)) }
        if (mid) { a.add("mid") }
        if (start) { a.add("start") }
        if (end) { a.add("end") }
        if (arg) { a.add("+") }
        if (arg2) { a.add("-") }
        if (arg3) { a.add("~") }
        if (eMPTY) { a.add("EMPTY") }
        if (fILTER) { a.add("FILTER") }
        for (x in filterExprs) { a.add(elem(x)) }
        if (gROUPBY) { a.add("GROUPBY") }
        if (let Some(x) <- label) { a.add(elem(x)) }
        if (rEDUCE) { a.add("REDUCE") }
        if (avg) { a.add("avg") }
        if (sum) { a.add("sum") }
        if (min2) { a.add("min") }
        if (max2) { a.add("max") }
        if (range) { a.add("range") }
        if (count2) { a.add("count") }
        if (first) { a.add("first") }
        if (last) { a.add("last") }
        if (stdP) { a.add("std.p") }
        if (stdS) { a.add("std.s") }
        if (varP) { a.add("var.p") }
        if (varS) { a.add("var.s") }
        if (twa) { a.add("twa") }
        if (countnan) { a.add("countnan") }
        if (countall) { a.add("countall") }
        if (eXCLUDEEMPTY) { a.add("EXCLUDEEMPTY") }
        let r = this.dispatch("TS.MRANGE", a.toArray(), false)
        return asTsSamples(r)
    }

    public func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, lATEST!: Bool = false, fILTERBYTS!: Bool = false, timestamps!: Array<String> = [], fILTERBYVALUE!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, wITHLABELS!: Bool = false, sELECTEDLABELS!: Bool = false, labels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aGGREGATION!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, mid!: Bool = false, start!: Bool = false, end!: Bool = false, arg!: Bool = false, arg2!: Bool = false, arg3!: Bool = false, eMPTY!: Bool = false, fILTER!: Bool = false, gROUPBY!: Bool = false, label!: ?String = None, rEDUCE!: Bool = false, avg!: Bool = false, sum!: Bool = false, min2!: Bool = false, max2!: Bool = false, range!: Bool = false, count2!: Bool = false, first!: Bool = false, last!: Bool = false, stdP!: Bool = false, stdS!: Bool = false, varP!: Bool = false, varS!: Bool = false, twa!: Bool = false, countnan!: Bool = false, countall!: Bool = false, eXCLUDEEMPTY!: Bool = false): ArrayList<TsSample> {
        let a = ArrayList<String>()
        a.add(elem(fromTimestamp))
        a.add(elem(toTimestamp))
        if (lATEST) { a.add("LATEST") }
        if (fILTERBYTS) { a.add("FILTER_BY_TS") }
        for (x in timestamps) { a.add(elem(x)) }
        if (fILTERBYVALUE) { a.add("FILTER_BY_VALUE") }
        if (let Some(x) <- min) { a.add(elem(x)) }
        if (let Some(x) <- max) { a.add(elem(x)) }
        if (wITHLABELS) { a.add("WITHLABELS") }
        if (sELECTEDLABELS) { a.add("SELECTED_LABELS") }
        for (x in labels) { a.add(elem(x)) }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- alignment) { a.add("ALIGN"); a.add(elem(x)) }
        if (aGGREGATION) { a.add("AGGREGATION") }
        if (let Some(x) <- aggregators) { a.add(elem(x)) }
        if (let Some(x) <- bucketDuration) { a.add(elem(x)) }
        if (mid) { a.add("mid") }
        if (start) { a.add("start") }
        if (end) { a.add("end") }
        if (arg) { a.add("+") }
        if (arg2) { a.add("-") }
        if (arg3) { a.add("~") }
        if (eMPTY) { a.add("EMPTY") }
        if (fILTER) { a.add("FILTER") }
        for (x in filterExprs) { a.add(elem(x)) }
        if (gROUPBY) { a.add("GROUPBY") }
        if (let Some(x) <- label) { a.add(elem(x)) }
        if (rEDUCE) { a.add("REDUCE") }
        if (avg) { a.add("avg") }
        if (sum) { a.add("sum") }
        if (min2) { a.add("min") }
        if (max2) { a.add("max") }
        if (range) { a.add("range") }
        if (count2) { a.add("count") }
        if (first) { a.add("first") }
        if (last) { a.add("last") }
        if (stdP) { a.add("std.p") }
        if (stdS) { a.add("std.s") }
        if (varP) { a.add("var.p") }
        if (varS) { a.add("var.s") }
        if (twa) { a.add("twa") }
        if (countnan) { a.add("countnan") }
        if (countall) { a.add("countall") }
        if (eXCLUDEEMPTY) { a.add("EXCLUDEEMPTY") }
        let r = this.dispatch("TS.MREVRANGE", a.toArray(), false)
        return asTsSamples(r)
    }

    public func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsToken!: Bool = false, ts!: Array<Int64> = [], filterByValueToken!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, countToken!: Bool = false, count!: ?Int64 = None, alignToken!: Bool = false, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampToken!: Bool = false, start!: Bool = false, start2!: Bool = false, end!: Bool = false, end2!: Bool = false, mid!: Bool = false, mid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        a.add(elem(fromTimestamp))
        a.add(elem(toTimestamp))
        if (latest) { a.add("LATEST") }
        if (filterByTsToken) { a.add("FILTER_BY_TS") }
        for (x in ts) { a.add(elem(x)) }
        if (filterByValueToken) { a.add("FILTER_BY_VALUE") }
        if (let Some(x) <- min) { a.add(elem(x)) }
        if (let Some(x) <- max) { a.add(elem(x)) }
        if (countToken) { a.add("COUNT") }
        if (let Some(x) <- count) { a.add(elem(x)) }
        if (alignToken) { a.add("ALIGN") }
        if (let Some(x) <- align) { a.add(elem(x)) }
        if (aggregation) { a.add("AGGREGATION") }
        if (let Some(x) <- aggregators) { a.add(elem(x)) }
        if (let Some(x) <- bucketDuration) { a.add(elem(x)) }
        if (buckettimestampToken) { a.add("BUCKETTIMESTAMP") }
        if (start) { a.add("start") }
        if (start2) { a.add("-") }
        if (end) { a.add("end") }
        if (end2) { a.add("+") }
        if (mid) { a.add("mid") }
        if (mid2) { a.add("~") }
        if (emptyToken) { a.add("EMPTY") }
        let r = this.dispatch("TS.NRANGE", a.toArray(), false)
        return PendingReply(r)
    }

    public func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsToken!: Bool = false, ts!: Array<Int64> = [], filterByValueToken!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, countToken!: Bool = false, count!: ?Int64 = None, alignToken!: Bool = false, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampToken!: Bool = false, start!: Bool = false, start2!: Bool = false, end!: Bool = false, end2!: Bool = false, mid!: Bool = false, mid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        a.add(elem(fromTimestamp))
        a.add(elem(toTimestamp))
        if (latest) { a.add("LATEST") }
        if (filterByTsToken) { a.add("FILTER_BY_TS") }
        for (x in ts) { a.add(elem(x)) }
        if (filterByValueToken) { a.add("FILTER_BY_VALUE") }
        if (let Some(x) <- min) { a.add(elem(x)) }
        if (let Some(x) <- max) { a.add(elem(x)) }
        if (countToken) { a.add("COUNT") }
        if (let Some(x) <- count) { a.add(elem(x)) }
        if (alignToken) { a.add("ALIGN") }
        if (let Some(x) <- align) { a.add(elem(x)) }
        if (aggregation) { a.add("AGGREGATION") }
        if (let Some(x) <- aggregators) { a.add(elem(x)) }
        if (let Some(x) <- bucketDuration) { a.add(elem(x)) }
        if (buckettimestampToken) { a.add("BUCKETTIMESTAMP") }
        if (start) { a.add("start") }
        if (start2) { a.add("-") }
        if (end) { a.add("end") }
        if (end2) { a.add("+") }
        if (mid) { a.add("mid") }
        if (mid2) { a.add("~") }
        if (emptyToken) { a.add("EMPTY") }
        let r = this.dispatch("TS.NREVRANGE", a.toArray(), false)
        return PendingReply(r)
    }

    public func tsQueryindex(filterExprs: Array<String>): ArrayList<String> {
        let a = ArrayList<String>()
        for (x in filterExprs) { a.add(elem(x)) }
        let r = this.dispatch("TS.QUERYINDEX", a.toArray(), false)
        return asStringList(r)
    }

    public func tsQuerylabels(lABELS!: Bool = false, vALUES!: Bool = false, label!: ?String = None, fILTER!: Bool = false, filterExprs!: Array<String> = []): ArrayList<String> {
        let a = ArrayList<String>()
        if (lABELS) { a.add("LABELS") }
        if (vALUES) { a.add("VALUES") }
        if (let Some(x) <- label) { a.add(elem(x)) }
        if (fILTER) { a.add("FILTER") }
        for (x in filterExprs) { a.add(elem(x)) }
        let r = this.dispatch("TS.QUERYLABELS", a.toArray(), false)
        return asStringList(r)
    }

    public func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsToken!: Bool = false, ts!: Array<Int64> = [], filterByValueToken!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, countToken!: Bool = false, count!: ?Int64 = None, alignToken!: Bool = false, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampToken!: Bool = false, start!: Bool = false, start2!: Bool = false, end!: Bool = false, end2!: Bool = false, mid!: Bool = false, mid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(fromTimestamp))
        a.add(elem(toTimestamp))
        if (latest) { a.add("LATEST") }
        if (filterByTsToken) { a.add("FILTER_BY_TS") }
        for (x in ts) { a.add(elem(x)) }
        if (filterByValueToken) { a.add("FILTER_BY_VALUE") }
        if (let Some(x) <- min) { a.add(elem(x)) }
        if (let Some(x) <- max) { a.add(elem(x)) }
        if (countToken) { a.add("COUNT") }
        if (let Some(x) <- count) { a.add(elem(x)) }
        if (alignToken) { a.add("ALIGN") }
        if (let Some(x) <- align) { a.add(elem(x)) }
        if (aggregation) { a.add("AGGREGATION") }
        if (let Some(x) <- aggregators) { a.add(elem(x)) }
        if (let Some(x) <- bucketDuration) { a.add(elem(x)) }
        if (buckettimestampToken) { a.add("BUCKETTIMESTAMP") }
        if (start) { a.add("start") }
        if (start2) { a.add("-") }
        if (end) { a.add("end") }
        if (end2) { a.add("+") }
        if (mid) { a.add("mid") }
        if (mid2) { a.add("~") }
        if (emptyToken) { a.add("EMPTY") }
        let r = this.dispatch("TS.RANGE", a.toArray(), false)
        return asTsSamples(r)
    }

    public func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64 = None, minCount!: ?Int64 = None, maxCount!: ?Int64 = None): PendingReply {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(timestamp))
        if (let Some(x) <- blockMilliseconds) { a.add("BLOCK"); a.add(elem(x)) }
        if (let Some(x) <- minCount) { a.add(elem(x)) }
        if (let Some(x) <- maxCount) { a.add("MAX_COUNT"); a.add(elem(x)) }
        let r = this.dispatch("TS.READ", a.toArray(), false)
        return PendingReply(r)
    }

    public func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsToken!: Bool = false, ts!: Array<Int64> = [], filterByValueToken!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, countToken!: Bool = false, count!: ?Int64 = None, alignToken!: Bool = false, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampToken!: Bool = false, start!: Bool = false, start2!: Bool = false, end!: Bool = false, end2!: Bool = false, mid!: Bool = false, mid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(fromTimestamp))
        a.add(elem(toTimestamp))
        if (latest) { a.add("LATEST") }
        if (filterByTsToken) { a.add("FILTER_BY_TS") }
        for (x in ts) { a.add(elem(x)) }
        if (filterByValueToken) { a.add("FILTER_BY_VALUE") }
        if (let Some(x) <- min) { a.add(elem(x)) }
        if (let Some(x) <- max) { a.add(elem(x)) }
        if (countToken) { a.add("COUNT") }
        if (let Some(x) <- count) { a.add(elem(x)) }
        if (alignToken) { a.add("ALIGN") }
        if (let Some(x) <- align) { a.add(elem(x)) }
        if (aggregation) { a.add("AGGREGATION") }
        if (let Some(x) <- aggregators) { a.add(elem(x)) }
        if (let Some(x) <- bucketDuration) { a.add(elem(x)) }
        if (buckettimestampToken) { a.add("BUCKETTIMESTAMP") }
        if (start) { a.add("start") }
        if (start2) { a.add("-") }
        if (end) { a.add("end") }
        if (end2) { a.add("+") }
        if (mid) { a.add("mid") }
        if (mid2) { a.add("~") }
        if (emptyToken) { a.add("EMPTY") }
        let r = this.dispatch("TS.REVRANGE", a.toArray(), false)
        return asTsSamples(r)
    }

    public func ttl(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("TTL", a.toArray(), false)
        return asInt(r)
    }

    public func typeCmd(key: String): String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("TYPE", a.toArray(), false)
        return asStringOrEmpty(r)
    }

    public func unlink(keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("UNLINK", a.toArray(), true)
        return asInt(r)
    }

    public func unwatch(): Bool {
        let a = ArrayList<String>()
        let r = this.dispatch("UNWATCH", a.toArray(), false)
        return asBool(r)
    }

    public func vadd(key: String, vector: String, element: String, reduceDim!: ?Int64 = None, fp32!: Bool = false, values!: Bool = false, cas!: Bool = false, noquant!: Bool = false, bin!: Bool = false, q8!: Bool = false, efBuildExplorationFactor!: ?Int64 = None, setattrAttributes!: ?String = None, numlinks!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- reduceDim) { a.add("REDUCE"); a.add(elem(x)) }
        if (fp32) { a.add("FP32") }
        if (values) { a.add("VALUES") }
        a.add(elem(vector))
        a.add(elem(element))
        if (cas) { a.add("CAS") }
        if (noquant) { a.add("NOQUANT") }
        if (bin) { a.add("BIN") }
        if (q8) { a.add("Q8") }
        if (let Some(x) <- efBuildExplorationFactor) { a.add("EF"); a.add(elem(x)) }
        if (let Some(x) <- setattrAttributes) { a.add("SETATTR"); a.add(elem(x)) }
        if (let Some(x) <- numlinks) { a.add("M"); a.add(elem(x)) }
        let r = this.dispatch("VADD", a.toArray(), true)
        return asBool(r)
    }

    public func vcard(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("VCARD", a.toArray(), false)
        return asInt(r)
    }

    public func vdim(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("VDIM", a.toArray(), false)
        return asInt(r)
    }

    public func vemb(key: String, element: String): ArrayList<Float64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(element))
        let r = this.dispatch("VEMB", a.toArray(), false)
        return asFloatList(r)
    }

    public func vgetattr(key: String, element: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(element))
        let r = this.dispatch("VGETATTR", a.toArray(), false)
        return asString(r)
    }

    public func vinfo(key: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("VINFO", a.toArray(), false)
        return asFlatMap(r)
    }

    public func vismember(key: String, element: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(element))
        let r = this.dispatch("VISMEMBER", a.toArray(), false)
        return asBool(r)
    }

    public func vlinks(key: String, element: String): ArrayList<ArrayList<String>> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(element))
        let r = this.dispatch("VLINKS", a.toArray(), false)
        return asStringLists(r)
    }

    public func vrandmember(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("VRANDMEMBER", a.toArray(), false)
        return asString(r)
    }

    public func vrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        if (let Some(x) <- count) { a.add(elem(x)) }
        let r = this.dispatch("VRANGE", a.toArray(), false)
        return asStringList(r)
    }

    public func vrem(key: String, element: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(element))
        let r = this.dispatch("VREM", a.toArray(), true)
        return asBool(r)
    }

    public func vsetattr(key: String, element: String, json: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(element))
        a.add(elem(json))
        let r = this.dispatch("VSETATTR", a.toArray(), true)
        return asBool(r)
    }

    public func vsim(key: String, vectorOrElement: String, ele!: Bool = false, fp32!: Bool = false, values!: Bool = false, count!: ?Int64 = None, epsilonMaxDistance!: ?Float64 = None, efSearchExplorationFactor!: ?Int64 = None, filterExpression!: ?String = None, maxFilteringEffort!: ?Int64 = None, truth!: Bool = false, nothread!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (ele) { a.add("ELE") }
        if (fp32) { a.add("FP32") }
        if (values) { a.add("VALUES") }
        a.add(elem(vectorOrElement))
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- epsilonMaxDistance) { a.add("EPSILON"); a.add(elem(x)) }
        if (let Some(x) <- efSearchExplorationFactor) { a.add("EF"); a.add(elem(x)) }
        if (let Some(x) <- filterExpression) { a.add("FILTER"); a.add(elem(x)) }
        if (let Some(x) <- maxFilteringEffort) { a.add("FILTER-EF"); a.add(elem(x)) }
        if (truth) { a.add("TRUTH") }
        if (nothread) { a.add("NOTHREAD") }
        let r = this.dispatch("VSIM", a.toArray(), false)
        return asStringList(r)
    }

    public func wait(numreplicas: Int64, timeout: Duration): Int64 {
        let a = ArrayList<String>()
        a.add(elem(numreplicas))
        a.add(elem(timeout))
        let r = this.dispatch("WAIT", a.toArray(), false)
        return asInt(r)
    }

    public func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(numlocal))
        a.add(elem(numreplicas))
        a.add(elem(timeout))
        let r = this.dispatch("WAITAOF", a.toArray(), false)
        return asIntList(r)
    }

    public func watch(keys: Array<String>): Bool {
        let a = ArrayList<String>()
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("WATCH", a.toArray(), false)
        return asBool(r)
    }

    public func xack(key: String, group: String, ids: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(group))
        for (x in ids) { a.add(elem(x)) }
        let r = this.dispatch("XACK", a.toArray(), true)
        return asInt(r)
    }

    public func xackdel(key: String, group: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(group))
        if (keepref) { a.add("KEEPREF") }
        if (delref) { a.add("DELREF") }
        if (acked) { a.add("ACKED") }
        a.add("IDS")
        a.add(idsIds.size.toString())
        for (x in idsIds) { a.add(elem(x)) }
        let r = this.dispatch("XACKDEL", a.toArray(), true)
        return asIntList(r)
    }

    public func xadd(key: String, fields: Array<(String, String)>, nomkstream!: Bool = false, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false, idmpautoPid!: ?String = None, idmpPid!: ?String = None, idmpIid!: ?String = None, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, threshold!: ?String = None, limitCount!: ?Int64 = None, autoId!: Bool = false, id!: ?String = None): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (nomkstream) { a.add("NOMKSTREAM") }
        if (keepref) { a.add("KEEPREF") }
        if (delref) { a.add("DELREF") }
        if (acked) { a.add("ACKED") }
        if (let Some(x) <- idmpautoPid) { a.add("IDMPAUTO"); a.add(elem(x)) }
        if ((idmpPid.isSome() || idmpIid.isSome())) {
            a.add("IDMP")
            if (let Some(x) <- idmpPid) { a.add(elem(x)) }
            if (let Some(x) <- idmpIid) { a.add(elem(x)) }
        }
        if (maxlen) { a.add("MAXLEN") }
        if (minid) { a.add("MINID") }
        if (equal) { a.add("=") }
        if (approximately) { a.add("~") }
        if (let Some(x) <- threshold) { a.add(elem(x)) }
        if (let Some(x) <- limitCount) { a.add("LIMIT"); a.add(elem(x)) }
        if (autoId) { a.add("*") }
        if (let Some(x) <- id) { a.add(elem(x)) }
        for (kv in fields) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("XADD", a.toArray(), true)
        return asString(r)
    }

    public func xautoclaim(key: String, group: String, consumer: String, minIdleTime: Int64, start: String, count!: ?Int64 = None): AutoClaimResult {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(group))
        a.add(elem(consumer))
        a.add(elem(minIdleTime))
        a.add(elem(start))
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("XAUTOCLAIM", a.toArray(), true)
        return asAutoClaim(r)
    }

    public func xcfgset(key: String, idmpDuration!: ?Int64 = None, idmpMaxsize!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- idmpDuration) { a.add("IDMP-DURATION"); a.add(elem(x)) }
        if (let Some(x) <- idmpMaxsize) { a.add("IDMP-MAXSIZE"); a.add(elem(x)) }
        let r = this.dispatch("XCFGSET", a.toArray(), true)
        return asBool(r)
    }

    public func xclaim(key: String, group: String, consumer: String, minIdleTime: Int64, ids: Array<String>, idleMs!: ?Int64 = None, timeUnixTimeMilliseconds!: ?Int64 = None, retrycountCount!: ?Int64 = None, force!: Bool = false, lastid!: ?String = None): ArrayList<StreamEntry> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(group))
        a.add(elem(consumer))
        a.add(elem(minIdleTime))
        for (x in ids) { a.add(elem(x)) }
        if (let Some(x) <- idleMs) { a.add("IDLE"); a.add(elem(x)) }
        if (let Some(x) <- timeUnixTimeMilliseconds) { a.add("TIME"); a.add(elem(x)) }
        if (let Some(x) <- retrycountCount) { a.add("RETRYCOUNT"); a.add(elem(x)) }
        if (force) { a.add("FORCE") }
        if (let Some(x) <- lastid) { a.add("LASTID"); a.add(elem(x)) }
        let r = this.dispatch("XCLAIM", a.toArray(), true)
        return asStreamEntries(r)
    }

    public func xdel(key: String, ids: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in ids) { a.add(elem(x)) }
        let r = this.dispatch("XDEL", a.toArray(), true)
        return asInt(r)
    }

    public func xdelex(key: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (keepref) { a.add("KEEPREF") }
        if (delref) { a.add("DELREF") }
        if (acked) { a.add("ACKED") }
        a.add("IDS")
        a.add(idsIds.size.toString())
        for (x in idsIds) { a.add(elem(x)) }
        let r = this.dispatch("XDELEX", a.toArray(), true)
        return asIntList(r)
    }

    public func xgroup(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("XGROUP", a.toArray(), false)
        return PendingReply(r)
    }

    public func xgroupCreate(key: String, group: String, id!: ?String = None, newId!: Bool = false, mkstream!: Bool = false, entriesread!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add("CREATE")
        a.add(elem(key))
        a.add(elem(group))
        if (let Some(x) <- id) { a.add(elem(x)) }
        if (newId) { a.add("$") }
        if (mkstream) { a.add("MKSTREAM") }
        if (let Some(x) <- entriesread) { a.add("ENTRIESREAD"); a.add(elem(x)) }
        let r = this.dispatch("XGROUP", a.toArray(), true)
        return asBool(r)
    }

    public func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64 {
        let a = ArrayList<String>()
        a.add("CREATECONSUMER")
        a.add(elem(key))
        a.add(elem(group))
        a.add(elem(consumer))
        let r = this.dispatch("XGROUP", a.toArray(), true)
        return asInt(r)
    }

    public func xgroupDelconsumer(key: String, group: String, consumer: String): Int64 {
        let a = ArrayList<String>()
        a.add("DELCONSUMER")
        a.add(elem(key))
        a.add(elem(group))
        a.add(elem(consumer))
        let r = this.dispatch("XGROUP", a.toArray(), true)
        return asInt(r)
    }

    public func xgroupDestroy(key: String, group: String): Bool {
        let a = ArrayList<String>()
        a.add("DESTROY")
        a.add(elem(key))
        a.add(elem(group))
        let r = this.dispatch("XGROUP", a.toArray(), true)
        return asBool(r)
    }

    public func xgroupHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("XGROUP", a.toArray(), false)
        return asStringList(r)
    }

    public func xgroupSetid(key: String, group: String, id!: ?String = None, newId!: Bool = false, entriesread!: ?Int64 = None): Bool {
        let a = ArrayList<String>()
        a.add("SETID")
        a.add(elem(key))
        a.add(elem(group))
        if (let Some(x) <- id) { a.add(elem(x)) }
        if (newId) { a.add("$") }
        if (let Some(x) <- entriesread) { a.add("ENTRIESREAD"); a.add(elem(x)) }
        let r = this.dispatch("XGROUP", a.toArray(), true)
        return asBool(r)
    }

    public func xidmprecord(key: String, pid: String, iid: String, streamId: String): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(pid))
        a.add(elem(iid))
        a.add(elem(streamId))
        let r = this.dispatch("XIDMPRECORD", a.toArray(), true)
        return asBool(r)
    }

    public func xinfo(args: Array<String>): PendingReply {
        let a = ArrayList<String>()
        for (x in args) { a.add(x) }
        let r = this.dispatch("XINFO", a.toArray(), false)
        return PendingReply(r)
    }

    public func xinfoConsumers(key: String, group: String): ArrayList<HashMap<String, String>> {
        let a = ArrayList<String>()
        a.add("CONSUMERS")
        a.add(elem(key))
        a.add(elem(group))
        let r = this.dispatch("XINFO", a.toArray(), false)
        return asFlatMapList(r)
    }

    public func xinfoGroups(key: String): ArrayList<HashMap<String, String>> {
        let a = ArrayList<String>()
        a.add("GROUPS")
        a.add(elem(key))
        let r = this.dispatch("XINFO", a.toArray(), false)
        return asFlatMapList(r)
    }

    public func xinfoHelp(): ArrayList<String> {
        let a = ArrayList<String>()
        a.add("HELP")
        let r = this.dispatch("XINFO", a.toArray(), false)
        return asStringList(r)
    }

    public func xinfoStream(key: String, full!: Bool = false, count!: ?Int64 = None): StreamInfo {
        let a = ArrayList<String>()
        a.add("STREAM")
        a.add(elem(key))
        if (full) { a.add("FULL") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("XINFO", a.toArray(), false)
        return asStreamInfo(r)
    }

    public func xlen(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("XLEN", a.toArray(), false)
        return asInt(r)
    }

    public func xnack(key: String, group: String, idsIds: Array<String>, silent!: Bool = false, fail!: Bool = false, fatal!: Bool = false, retrycountCount!: ?Int64 = None, force!: Bool = false): ArrayList<Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(group))
        if (silent) { a.add("SILENT") }
        if (fail) { a.add("FAIL") }
        if (fatal) { a.add("FATAL") }
        a.add("IDS")
        a.add(idsIds.size.toString())
        for (x in idsIds) { a.add(elem(x)) }
        if (let Some(x) <- retrycountCount) { a.add("RETRYCOUNT"); a.add(elem(x)) }
        if (force) { a.add("FORCE") }
        let r = this.dispatch("XNACK", a.toArray(), true)
        return asIntList(r)
    }

    public func xpending(key: String, group: String, idleMinIdleTime!: ?Int64 = None, start!: ?String = None, end!: ?String = None, count!: ?Int64 = None, consumer!: ?String = None): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(group))
        if (let Some(x) <- idleMinIdleTime) { a.add("IDLE"); a.add(elem(x)) }
        if (let Some(x) <- start) { a.add(elem(x)) }
        if (let Some(x) <- end) { a.add(elem(x)) }
        if (let Some(x) <- count) { a.add(elem(x)) }
        if (let Some(x) <- consumer) { a.add(elem(x)) }
        let r = this.dispatch("XPENDING", a.toArray(), false)
        return asFlatMap(r)
    }

    public func xrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(end))
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("XRANGE", a.toArray(), false)
        return asStreamEntries(r)
    }

    public func xread(streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None): ArrayList<StreamRead> {
        let a = ArrayList<String>()
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- maxcount) { a.add("MAXCOUNT"); a.add(elem(x)) }
        if (let Some(x) <- maxsize) { a.add("MAXSIZE"); a.add(elem(x)) }
        if (let Some(x) <- blockMilliseconds) { a.add("BLOCK"); a.add(elem(x)) }
        if ((streamsKeys.size > 0 || streamsIds.size > 0)) {
            a.add("STREAMS")
            for (x in streamsKeys) { a.add(elem(x)) }
            for (x in streamsIds) { a.add(elem(x)) }
        }
        let r = this.dispatch("XREAD", a.toArray(), false)
        return asStreamReads(r)
    }

    public func xreadgroup(group: String, groupConsumer: String, streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None, claimMinIdleTime!: ?Int64 = None, noack!: Bool = false): ArrayList<StreamRead> {
        let a = ArrayList<String>()
        a.add("GROUP")
        a.add(elem(group))
        a.add(elem(groupConsumer))
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (let Some(x) <- maxcount) { a.add("MAXCOUNT"); a.add(elem(x)) }
        if (let Some(x) <- maxsize) { a.add("MAXSIZE"); a.add(elem(x)) }
        if (let Some(x) <- blockMilliseconds) { a.add("BLOCK"); a.add(elem(x)) }
        if (let Some(x) <- claimMinIdleTime) { a.add("CLAIM"); a.add(elem(x)) }
        if (noack) { a.add("NOACK") }
        if ((streamsKeys.size > 0 || streamsIds.size > 0)) {
            a.add("STREAMS")
            for (x in streamsKeys) { a.add(elem(x)) }
            for (x in streamsIds) { a.add(elem(x)) }
        }
        let r = this.dispatch("XREADGROUP", a.toArray(), true)
        return asStreamReads(r)
    }

    public func xrevrange(key: String, end: String, start: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(end))
        a.add(elem(start))
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("XREVRANGE", a.toArray(), false)
        return asStreamEntries(r)
    }

    public func xsetid(key: String, lastId: String, entriesAdded!: ?Int64 = None, maxDeletedId!: ?String = None): Bool {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(lastId))
        if (let Some(x) <- entriesAdded) { a.add("ENTRIESADDED"); a.add(elem(x)) }
        if (let Some(x) <- maxDeletedId) { a.add("MAXDELETEDID"); a.add(elem(x)) }
        let r = this.dispatch("XSETID", a.toArray(), true)
        return asBool(r)
    }

    public func xtrim(key: String, threshold: String, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, limitCount!: ?Int64 = None, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (maxlen) { a.add("MAXLEN") }
        if (minid) { a.add("MINID") }
        if (equal) { a.add("=") }
        if (approximately) { a.add("~") }
        a.add(elem(threshold))
        if (let Some(x) <- limitCount) { a.add("LIMIT"); a.add(elem(x)) }
        if (keepref) { a.add("KEEPREF") }
        if (delref) { a.add("DELREF") }
        if (acked) { a.add("ACKED") }
        let r = this.dispatch("XTRIM", a.toArray(), true)
        return asInt(r)
    }

    public func zadd(key: String, scores: Array<(Float64, String)>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false, change!: Bool = false, increment!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        if (gt) { a.add("GT") }
        if (lt) { a.add("LT") }
        if (change) { a.add("CH") }
        if (increment) { a.add("INCR") }
        for (kv in scores) {
            a.add(elem(kv[0]))
            a.add(elem(kv[1]))
        }
        let r = this.dispatch("ZADD", a.toArray(), true)
        return asInt(r)
    }

    public func zcard(key: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("ZCARD", a.toArray(), false)
        return asInt(r)
    }

    public func zcount(key: String, min: Float64, max: Float64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(min))
        a.add(elem(max))
        let r = this.dispatch("ZCOUNT", a.toArray(), false)
        return asInt(r)
    }

    public func zdiff(keys: Array<String>, withscores!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (withscores) { a.add("WITHSCORES") }
        let r = this.dispatch("ZDIFF", a.toArray(), false)
        return asStringList(r)
    }

    public func zdiffstore(destination: String, keys: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(destination))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        let r = this.dispatch("ZDIFFSTORE", a.toArray(), true)
        return asInt(r)
    }

    public func zincrby(key: String, increment: Int64, member: String): Float64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(increment))
        a.add(elem(member))
        let r = this.dispatch("ZINCRBY", a.toArray(), true)
        return asFloat(r)
    }

    public func zinter(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (weightsWeights.size > 0) {
            a.add("WEIGHTS")
            for (x in weightsWeights) { a.add(elem(x)) }
        }
        if (sum) { a.add("SUM") }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (count) { a.add("COUNT") }
        if (withscores) { a.add("WITHSCORES") }
        let r = this.dispatch("ZINTER", a.toArray(), false)
        return asStringList(r)
    }

    public func zintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (let Some(x) <- limit) { a.add("LIMIT"); a.add(elem(x)) }
        let r = this.dispatch("ZINTERCARD", a.toArray(), false)
        return asInt(r)
    }

    public func zinterstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(destination))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (weightsWeights.size > 0) {
            a.add("WEIGHTS")
            for (x in weightsWeights) { a.add(elem(x)) }
        }
        if (sum) { a.add("SUM") }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (count) { a.add("COUNT") }
        let r = this.dispatch("ZINTERSTORE", a.toArray(), true)
        return asInt(r)
    }

    public func zlexcount(key: String, min: String, max: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(min))
        a.add(elem(max))
        let r = this.dispatch("ZLEXCOUNT", a.toArray(), false)
        return asInt(r)
    }

    public func zmove(source: String, destination: String, min!: Bool = false, max!: Bool = false, byscore!: Bool = false, scoreMin!: ?Float64 = None, scoreMax!: ?Float64 = None, count!: ?Int64 = None): ?String {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (byscore) { a.add("BYSCORE") }
        if (let Some(x) <- scoreMin) { a.add(elem(x)) }
        if (let Some(x) <- scoreMax) { a.add(elem(x)) }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("ZMOVE", a.toArray(), true)
        return asString(r)
    }

    public func zmovemember(source: String, destination: String, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false): ArrayList<?String> {
        let a = ArrayList<String>()
        a.add(elem(source))
        a.add(elem(destination))
        if (nx) { a.add("NX") }
        if (xx) { a.add("XX") }
        a.add("MEMBERS")
        a.add(membersMembers.size.toString())
        for (x in membersMembers) { a.add(elem(x)) }
        let r = this.dispatch("ZMOVEMEMBER", a.toArray(), true)
        return asOptStringList(r)
    }

    public func zmpop(keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("ZMPOP", a.toArray(), true)
        return asOptKeyScored(r)
    }

    public func zmscore(key: String, members: Array<String>): ArrayList<?Float64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in members) { a.add(elem(x)) }
        let r = this.dispatch("ZMSCORE", a.toArray(), false)
        return asOptFloatList(r)
    }

    public func zpopmax(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- count) { a.add(elem(x)) }
        let r = this.dispatch("ZPOPMAX", a.toArray(), true)
        return asScoredPairs(r)
    }

    public func zpopmin(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- count) { a.add(elem(x)) }
        let r = this.dispatch("ZPOPMIN", a.toArray(), true)
        return asScoredPairs(r)
    }

    public func zrandmember(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        let r = this.dispatch("ZRANDMEMBER", a.toArray(), false)
        return asString(r)
    }

    public func zrange(key: String, start: String, stop: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, withscores!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(stop))
        if (byscore) { a.add("BYSCORE") }
        if (bylex) { a.add("BYLEX") }
        if (rev) { a.add("REV") }
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        if (withscores) { a.add("WITHSCORES") }
        let r = this.dispatch("ZRANGE", a.toArray(), false)
        return asStringList(r)
    }

    public func zrangebylex(key: String, min: String, max: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(min))
        a.add(elem(max))
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        let r = this.dispatch("ZRANGEBYLEX", a.toArray(), false)
        return asStringList(r)
    }

    public func zrangebyscore(key: String, min: Float64, max: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(min))
        a.add(elem(max))
        if (withscores) { a.add("WITHSCORES") }
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        let r = this.dispatch("ZRANGEBYSCORE", a.toArray(), false)
        return asStringList(r)
    }

    public func zrangestore(dst: String, src: String, min: String, max: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): Int64 {
        let a = ArrayList<String>()
        a.add(elem(dst))
        a.add(elem(src))
        a.add(elem(min))
        a.add(elem(max))
        if (byscore) { a.add("BYSCORE") }
        if (bylex) { a.add("BYLEX") }
        if (rev) { a.add("REV") }
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        let r = this.dispatch("ZRANGESTORE", a.toArray(), true)
        return asInt(r)
    }

    public func zrank(key: String, member: String): ?Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member))
        let r = this.dispatch("ZRANK", a.toArray(), false)
        return asOptInt(r)
    }

    public func zrem(key: String, members: Array<String>): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (x in members) { a.add(elem(x)) }
        let r = this.dispatch("ZREM", a.toArray(), true)
        return asInt(r)
    }

    public func zremrangebylex(key: String, min: String, max: String): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(min))
        a.add(elem(max))
        let r = this.dispatch("ZREMRANGEBYLEX", a.toArray(), true)
        return asInt(r)
    }

    public func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(stop))
        let r = this.dispatch("ZREMRANGEBYRANK", a.toArray(), true)
        return asInt(r)
    }

    public func zremrangebyscore(key: String, min: Float64, max: Float64): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(min))
        a.add(elem(max))
        let r = this.dispatch("ZREMRANGEBYSCORE", a.toArray(), true)
        return asInt(r)
    }

    public func zrevrange(key: String, start: Int64, stop: Int64, withscores!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(start))
        a.add(elem(stop))
        if (withscores) { a.add("WITHSCORES") }
        let r = this.dispatch("ZREVRANGE", a.toArray(), false)
        return asStringList(r)
    }

    public func zrevrangebylex(key: String, max: String, min: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(max))
        a.add(elem(min))
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        let r = this.dispatch("ZREVRANGEBYLEX", a.toArray(), false)
        return asStringList(r)
    }

    public func zrevrangebyscore(key: String, max: Float64, min: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(max))
        a.add(elem(min))
        if (withscores) { a.add("WITHSCORES") }
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        let r = this.dispatch("ZREVRANGEBYSCORE", a.toArray(), false)
        return asStringList(r)
    }

    public func zrevrank(key: String, member: String): ?Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member))
        let r = this.dispatch("ZREVRANK", a.toArray(), false)
        return asOptInt(r)
    }

    public func zscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, Float64)>) {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(cursor))
        if (let Some(x) <- matchCmdPattern) { a.add("MATCH"); a.add(elem(x)) }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        let r = this.dispatch("ZSCAN", a.toArray(), false)
        return asCursorScored(r)
    }

    public func zscore(key: String, member: String): ?Float64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member))
        let r = this.dispatch("ZSCORE", a.toArray(), false)
        return asOptFloat(r)
    }

    public func zunion(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (weightsWeights.size > 0) {
            a.add("WEIGHTS")
            for (x in weightsWeights) { a.add(elem(x)) }
        }
        if (sum) { a.add("SUM") }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (count) { a.add("COUNT") }
        if (withscores) { a.add("WITHSCORES") }
        let r = this.dispatch("ZUNION", a.toArray(), false)
        return asStringList(r)
    }

    public func zunionstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(destination))
        a.add(keys.size.toString())
        for (x in keys) { a.add(elem(x)) }
        if (weightsWeights.size > 0) {
            a.add("WEIGHTS")
            for (x in weightsWeights) { a.add(elem(x)) }
        }
        if (sum) { a.add("SUM") }
        if (min) { a.add("MIN") }
        if (max) { a.add("MAX") }
        if (count) { a.add("COUNT") }
        let r = this.dispatch("ZUNIONSTORE", a.toArray(), true)
        return asInt(r)
    }

    public func ftConfigGetLegacy(option: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add("GET")
        a.add(elem(option))
        let r = this.dispatch("_FT.CONFIG", a.toArray(), false)
        return asFlatMap(r)
    }

    public func ftConfigHelpLegacy(option: String): HashMap<String, String> {
        let a = ArrayList<String>()
        a.add("HELP")
        a.add(elem(option))
        let r = this.dispatch("_FT.CONFIG", a.toArray(), false)
        return asFlatMap(r)
    }

    public func ftConfigSetLegacy(option: String, value: String): Bool {
        let a = ArrayList<String>()
        a.add("SET")
        a.add(elem(option))
        a.add(elem(value))
        let r = this.dispatch("_FT.CONFIG", a.toArray(), true)
        return asBool(r)
    }

    public func bitfieldOps(key: String, ops: Array<BitfieldOp>): ArrayList<?Int64> {
        let a = ArrayList<String>()
        a.add(elem(key))
        for (op in ops) { op.appendTo(a) }
        let r = this.dispatch("BITFIELD", a.toArray(), true)
        return asOptIntList(r)
    }

    public func sortStore(key: String, destination: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): Int64 {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- byPattern) { a.add("BY"); a.add(elem(x)) }
        if ((limitOffset.isSome() || limitCount.isSome())) {
            a.add("LIMIT")
            if (let Some(x) <- limitOffset) { a.add(elem(x)) }
            if (let Some(x) <- limitCount) { a.add(elem(x)) }
        }
        if (getPatterns.size > 0) {
            a.add("GET")
            for (x in getPatterns) { a.add(elem(x)) }
        }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        if (alphaSorting) { a.add("ALPHA") }
        a.add("STORE")
        a.add(elem(destination))
        let r = this.dispatch("SORT", a.toArray(), true)
        return asInt(r)
    }

    public func georadiusWithDetail(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<GeoResult> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(longitude))
        a.add(elem(latitude))
        a.add(elem(radius))
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (any) { a.add("ANY") }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        a.add("WITHDIST")
        a.add("WITHCOORD")
        let r = this.dispatch("GEORADIUS", a.toArray(), true)
        return asGeoResults(r)
    }

    public func geosearchWithDetail(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<GeoResult> {
        let a = ArrayList<String>()
        a.add(elem(key))
        if (let Some(x) <- frommemberMember) { a.add("FROMMEMBER"); a.add(elem(x)) }
        if ((fromlonlatLongitude.isSome() || fromlonlatLatitude.isSome())) {
            a.add("FROMLONLAT")
            if (let Some(x) <- fromlonlatLongitude) { a.add(elem(x)) }
            if (let Some(x) <- fromlonlatLatitude) { a.add(elem(x)) }
        }
        if (let Some(x) <- byradiusRadius) { a.add("BYRADIUS"); a.add(elem(x)) }
        if (m) { a.add("M") }
        if (km) { a.add("KM") }
        if (ft) { a.add("FT") }
        if (mi) { a.add("MI") }
        if (let Some(x) <- byboxWidth) { a.add("BYBOX"); a.add(elem(x)) }
        if (let Some(x) <- height) { a.add(elem(x)) }
        if (m2) { a.add("M") }
        if (km2) { a.add("KM") }
        if (ft2) { a.add("FT") }
        if (mi2) { a.add("MI") }
        if (asc) { a.add("ASC") }
        if (desc) { a.add("DESC") }
        if (let Some(x) <- count) { a.add("COUNT"); a.add(elem(x)) }
        if (any) { a.add("ANY") }
        a.add("WITHDIST")
        a.add("WITHCOORD")
        let r = this.dispatch("GEOSEARCH", a.toArray(), false)
        return asGeoResults(r)
    }

    public func hrandfieldOne(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        return asString(this.dispatch("HRANDFIELD", a.toArray(), false))
    }

    public func srandmemberOne(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        return asString(this.dispatch("SRANDMEMBER", a.toArray(), false))
    }

    public func zrandmemberOne(key: String): ?String {
        let a = ArrayList<String>()
        a.add(elem(key))
        return asString(this.dispatch("ZRANDMEMBER", a.toArray(), false))
    }

    public func lpopCount(key: String, count: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(count))
        return asStringList(this.dispatch("LPOP", a.toArray(), true))
    }

    public func rpopCount(key: String, count: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(count))
        return asStringList(this.dispatch("RPOP", a.toArray(), true))
    }

    public func spopCount(key: String, count: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(count))
        return asStringList(this.dispatch("SPOP", a.toArray(), true))
    }

    public func srandmemberCount(key: String, count: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(count))
        return asStringList(this.dispatch("SRANDMEMBER", a.toArray(), false))
    }

    public func hrandfieldCount(key: String, count: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(count))
        return asStringList(this.dispatch("HRANDFIELD", a.toArray(), false))
    }

    public func zrandmemberCount(key: String, count: Int64): ArrayList<String> {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(count))
        return asStringList(this.dispatch("ZRANDMEMBER", a.toArray(), false))
    }

    public func zrankWithScore(key: String, member: String): ?(Int64, Float64) {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member))
        a.add("WITHSCORE")
        return asOptIntFloat(this.dispatch("ZRANK", a.toArray(), false))
    }

    public func zrevrankWithScore(key: String, member: String): ?(Int64, Float64) {
        let a = ArrayList<String>()
        a.add(elem(key))
        a.add(elem(member))
        a.add("WITHSCORE")
        return asOptIntFloat(this.dispatch("ZREVRANK", a.toArray(), false))
    }

}
