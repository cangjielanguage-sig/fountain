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
import fountain::f_data.json.JsonValue
import fountain::f_redis.value.*

extend MasterSlavePool <: Command {
    public func acl(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.acl(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclCat(category!: ?String = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclCat(category: category)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclDeluser(usernames: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclDeluser(usernames)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclDryrun(username: String, command: String, args!: Array<String> = []): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclDryrun(username, command, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclGenpass(bits!: ?Int64 = None): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclGenpass(bits: bits)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclGetuser(username: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclGetuser(username)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclList(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclList()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclLoad(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclLoad()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclLog(count!: ?Int64 = None, reset!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclLog(count: count, reset: reset)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclSave(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclSave()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclSetuser(username: String, rules!: Array<String> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclSetuser(username, rules: rules)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclUsers(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclUsers()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func aclWhoami(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.aclWhoami()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func append(key: String, value: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.append(key, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arcount(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.arcount(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ardel(key: String, indexs: Array<Int64>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.ardel(key, indexs)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.ardelrange(key, starts)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arget(key: String, index: Int64): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.arget(key, index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func argetrange(key: String, start: Int64, end: Int64): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.argetrange(key, start, end)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func argrep(key: String, start: String, end: String, exact!: Bool = false, string!: ?String = None, matchCmd!: Bool = false, string2!: ?String = None, glob!: Bool = false, pattern!: ?String = None, re!: Bool = false, pattern2!: ?String = None, and!: Bool = false, or!: Bool = false, limit!: ?Int64 = None, withvalues!: Bool = false, nocase!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.argrep(key, start, end, exact: exact, string: string, matchCmd: matchCmd, string2: string2, glob: glob, pattern: pattern, re: re, pattern2: pattern2, and: and, or: or, limit: limit, withvalues: withvalues, nocase: nocase)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arinfo(key: String, full!: Bool = false): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.arinfo(key, full: full)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arinsert(key: String, values: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.arinsert(key, values)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arlastitems(key: String, count: Int64, rev!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.arlastitems(key, count, rev: rev)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arlen(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.arlen(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func armget(key: String, indexs: Array<Int64>): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.armget(key, indexs)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func armset(key: String, indexs: Array<(Int64, String)>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.armset(key, indexs)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arnext(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.arnext(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arop(key: String, start: Int64, end: Int64, sum!: Bool = false, min!: Bool = false, max!: Bool = false, and!: Bool = false, or!: Bool = false, xor!: Bool = false, matchCmd!: Bool = false, value!: ?String = None, used!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.arop(key, start, end, sum: sum, min: min, max: max, and: and, or: or, xor: xor, matchCmd: matchCmd, value: value, used: used)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arring(key: String, size: Int64, values: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.arring(key, size, values)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arscan(key: String, start: Int64, end: Int64, limit!: ?Int64 = None): (Int64, ArrayList<String>) {
        let (__node, __client) = borrow()
        try {
            let r = __client.arscan(key, start, end, limit: limit)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arseek(key: String, index: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.arseek(key, index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func arset(key: String, index: Int64, values: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.arset(key, index, values)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func asking(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.asking()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func auth(password: String, username!: ?String = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.auth(password, username: username)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func backup(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.backup(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func backupAbort(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.backupAbort()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func backupCleanup(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.backupCleanup()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func backupHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.backupHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func backupList(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.backupList()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func backupSeal(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.backupSeal()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func backupStart(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.backupStart()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func backupStatus(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.backupStatus()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfAdd(key: String, item: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfAdd(key, item)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfCard(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfCard(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfDebug(key: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfDebug(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfExists(key: String, item: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfExists(key, item)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfInfo(key: String, capacityCapcaity!: Bool = false, sIZE!: Bool = false, fILTERS!: Bool = false, iTEMS!: Bool = false, eXPANSION!: Bool = false): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfInfo(key, capacityCapcaity: capacityCapcaity, sIZE: sIZE, fILTERS: fILTERS, iTEMS: iTEMS, eXPANSION: eXPANSION)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, error!: ?Float64 = None, expansion!: ?Int64 = None, nocreate!: Bool = false, nonscaling!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfInsert(key, items2, capacity: capacity, error: error, expansion: expansion, nocreate: nocreate, nonscaling: nonscaling, items: items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfLoadchunk(key, iterator, data)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfMadd(key: String, items: Array<String>): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfMadd(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfMexists(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfReserve(key: String, errorRate: Float64, capacity: Int64, expansion!: ?Int64 = None, nonscaling!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfReserve(key, errorRate, capacity, expansion: expansion, nonscaling: nonscaling)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        let (__node, __client) = borrow()
        try {
            let r = __client.bfScandump(key, iterator)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bgrewriteaof(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.bgrewriteaof()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bgsave(schedule!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.bgsave(schedule: schedule)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bitconvert(key: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.bitconvert(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bitcount(key: String, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.bitcount(key, start: start, end: end, byte: byte, bit: bit)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bitfield(key: String, getEncoding!: ?String = None, getOffset!: ?Int64 = None, wrap!: Bool = false, sat!: Bool = false, fail!: Bool = false, setEncoding!: ?String = None, setOffset!: ?Int64 = None, setValue!: ?Int64 = None, incrbyEncoding!: ?String = None, incrbyOffset!: ?Int64 = None, incrbyIncrement!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.bitfield(key, getEncoding: getEncoding, getOffset: getOffset, wrap: wrap, sat: sat, fail: fail, setEncoding: setEncoding, setOffset: setOffset, setValue: setValue, incrbyEncoding: incrbyEncoding, incrbyOffset: incrbyOffset, incrbyIncrement: incrbyIncrement)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bitfieldRo(key: String, encodings!: Array<(String, Int64)> = []): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.bitfieldRo(key, encodings: encodings)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bitop(destkey: String, keys: Array<String>, and!: Bool = false, or!: Bool = false, xor!: Bool = false, not!: Bool = false, diff!: Bool = false, diff1!: Bool = false, andor!: Bool = false, one!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.bitop(destkey, keys, and: and, or: or, xor: xor, not: not, diff: diff, diff1: diff1, andor: andor, one: one)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bitpos(key: String, bit: Int64, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit2!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.bitpos(key, bit, start: start, end: end, byte: byte, bit2: bit2)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bitrangeintarray(key: String, start: Int64, end: Int64, byte!: Bool = false, bit!: Bool = false, limitCount!: ?Int64 = None, zeros!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.bitrangeintarray(key, start, end, byte: byte, bit: bit, limitCount: limitCount, zeros: zeros)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bitroarop(op: String, destkey: String, keys: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.bitroarop(op, destkey, keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bless(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.bless(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func blessClear(key: String, noEvict!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.blessClear(key, noEvict: noEvict)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func blessGet(key: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.blessGet(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func blessScan(cursor: Int64, noEvict!: Bool = false, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        let (__node, __client) = borrow()
        try {
            let r = __client.blessScan(cursor, noEvict: noEvict, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func blessSet(key: String, noEvict!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.blessSet(key, noEvict: noEvict)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func blmove(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.blmove(source, destination, timeout, left: left, right: right, left2: left2, right2: right2)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func blmovem(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.blmovem(source, destination, timeout, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func blmpop(timeout: Duration, keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.blmpop(timeout, keys, left: left, right: right, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func blpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        let (__node, __client) = borrow()
        try {
            let r = __client.blpop(keys, timeout)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func brpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        let (__node, __client) = borrow()
        try {
            let r = __client.brpop(keys, timeout)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func brpoplpush(source: String, destination: String, timeout: Duration): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.brpoplpush(source, destination, timeout)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bzmove(source: String, destination: String, timeout: Duration, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.bzmove(source, destination, timeout, min: min, max: max, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bzmpop(timeout: Duration, keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.bzmpop(timeout, keys, min: min, max: max, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        let (__node, __client) = borrow()
        try {
            let r = __client.bzpopmax(keys, timeout)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        let (__node, __client) = borrow()
        try {
            let r = __client.bzpopmin(keys, timeout)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfAdd(key: String, item: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfAdd(key, item)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfAddnx(key: String, item: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfAddnx(key, item)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfCompact(key: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfCompact(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfCount(key: String, item: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfCount(key, item)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfDebug(key: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfDebug(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfDel(key: String, item: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfDel(key, item)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfExists(key: String, item: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfExists(key, item)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfInfo(key: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfInfo(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfInsert(key: String, items2: Array<String>, capacity!: Bool = false, capacity2!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfInsert(key, items2, capacity: capacity, capacity2: capacity2, nocreate: nocreate, items: items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfInsertnx(key: String, items2: Array<String>, capacity!: Bool = false, capacity2!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfInsertnx(key, items2, capacity: capacity, capacity2: capacity2, nocreate: nocreate, items: items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfLoadchunk(key, iterator, data)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfMexists(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfReserve(key: String, capacity: Int64, bucketsize!: ?Int64 = None, maxiterations!: ?Int64 = None, expansion!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfReserve(key, capacity, bucketsize: bucketsize, maxiterations: maxiterations, expansion: expansion)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        let (__node, __client) = borrow()
        try {
            let r = __client.cfScandump(key, iterator)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func client(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.client(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientCaching(yes!: Bool = false, no!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientCaching(yes: yes, no: no)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientGetname(): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientGetname()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientGetredir(): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientGetredir()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientId(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientId()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientInfo(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientInfo()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientKill(oldFormat!: ?String = None, idClientId!: ?Int64 = None, normal!: Bool = false, master!: Bool = false, slave!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, username!: ?String = None, addr!: ?String = None, laddr!: ?String = None, yes!: Bool = false, no!: Bool = false, maxage!: ?Int64 = None): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientKill(oldFormat: oldFormat, idClientId: idClientId, normal: normal, master: master, slave: slave, replica: replica, pubsub: pubsub, username: username, addr: addr, laddr: laddr, yes: yes, no: no, maxage: maxage)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientList(normal!: Bool = false, master!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, idClientIds!: Array<Int64> = []): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientList(normal: normal, master: master, replica: replica, pubsub: pubsub, idClientIds: idClientIds)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientNoEvict(on!: Bool = false, off!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientNoEvict(on: on, off: off)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientNoTouch(on!: Bool = false, off!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientNoTouch(on: on, off: off)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientPause(timeout: Duration, write!: Bool = false, all!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientPause(timeout, write: write, all: all)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientReply(on!: Bool = false, off!: Bool = false, skip!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientReply(on: on, off: off, skip: skip)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientSetinfo(libname!: ?String = None, libver!: ?String = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientSetinfo(libname: libname, libver: libver)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientSetname(connectionName: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientSetname(connectionName)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientTracking(on!: Bool = false, off!: Bool = false, redirectClientId!: ?Int64 = None, prefixs!: Array<String> = [], bcast!: Bool = false, optin!: Bool = false, optout!: Bool = false, noloop!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientTracking(on: on, off: off, redirectClientId: redirectClientId, prefixs: prefixs, bcast: bcast, optin: optin, optout: optout, noloop: noloop)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientTrackinginfo(): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientTrackinginfo()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientUnblock(clientId: Int64, timeout!: ?Duration = None, error!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientUnblock(clientId, timeout: timeout, error: error)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clientUnpause(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clientUnpause()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cluster(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.cluster(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterAddslots(slots: Array<Int64>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterAddslots(slots)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterAddslotsrange(startSlots)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterBumpepoch(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterBumpepoch()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterCountFailureReports(nodeId: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterCountFailureReports(nodeId)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterCountkeysinslot(slot: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterCountkeysinslot(slot)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterDelslots(slots: Array<Int64>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterDelslots(slots)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterDelslotsrange(startSlots)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterFailover(force!: Bool = false, takeover!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterFailover(force: force, takeover: takeover)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterFlushslots(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterFlushslots()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterForget(nodeId: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterForget(nodeId)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterGetkeysinslot(slot: Int64, count: Int64): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterGetkeysinslot(slot, count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterInfo(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterInfo()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterKeyslot(key: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterKeyslot(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterLinks(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterLinks()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterMeet(ip, port, clusterBusPort: clusterBusPort)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterMigration(startSlots!: Array<(Int64, Int64)> = [], idTaskId!: ?String = None, all!: Bool = false, idTaskId2!: ?String = None, all2!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterMigration(startSlots: startSlots, idTaskId: idTaskId, all: all, idTaskId2: idTaskId2, all2: all2)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterMyid(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterMyid()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterMyshardid(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterMyshardid()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterNodes(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterNodes()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterReplicas(nodeId: String): ArrayList<ClusterNode> {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterReplicas(nodeId)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterReplicate(nodeId: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterReplicate(nodeId)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterReset(hard!: Bool = false, soft!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterReset(hard: hard, soft: soft)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterSaveconfig(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterSaveconfig()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterSetConfigEpoch(configEpoch: Int64): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterSetConfigEpoch(configEpoch)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterSetslot(slot: Int64, importing!: ?String = None, migrating!: ?String = None, node!: ?String = None, stable!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterSetslot(slot, importing: importing, migrating: migrating, node: node, stable: stable)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterShards(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterShards()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterSlaves(nodeId: String): ArrayList<ClusterNode> {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterSlaves(nodeId)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterSlotStats(slotsrangeStartSlot!: ?Int64 = None, slotsrangeEndSlot!: ?Int64 = None, orderbyMetric!: ?String = None, orderbyLimit!: ?Int64 = None, orderbyAsc!: Bool = false, orderbyDesc!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterSlotStats(slotsrangeStartSlot: slotsrangeStartSlot, slotsrangeEndSlot: slotsrangeEndSlot, orderbyMetric: orderbyMetric, orderbyLimit: orderbyLimit, orderbyAsc: orderbyAsc, orderbyDesc: orderbyDesc)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterSlots(): ArrayList<ClusterSlot> {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterSlots()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func clusterSyncslots(taskIds!: Array<(String, String)> = [], rdbchannelTaskId!: ?String = None, snapshotEof!: Bool = false, streamEof!: Bool = false, ackState!: ?String = None, ackOffset!: ?Int64 = None, failError!: ?String = None, confOptions!: Array<String> = [], confValues!: Array<String> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.clusterSyncslots(taskIds: taskIds, rdbchannelTaskId: rdbchannelTaskId, snapshotEof: snapshotEof, streamEof: streamEof, ackState: ackState, ackOffset: ackOffset, failError: failError, confOptions: confOptions, confValues: confValues)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cmsIncrby(key: String, items: Array<(String, Int64)>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.cmsIncrby(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cmsInfo(key: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.cmsInfo(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cmsInitbydim(key: String, width: Int64, depth: Int64, cellSize!: Bool = false, size!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cmsInitbydim(key, width, depth, cellSize: cellSize, size: size)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cmsInitbyprob(key: String, error: Float64, probability: Float64, cellSize!: Bool = false, size!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cmsInitbyprob(key, error, probability, cellSize: cellSize, size: size)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cmsMerge(key: String, sources: Array<String>, weights!: Bool = false, weights2!: Array<Float64> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.cmsMerge(key, sources, weights: weights, weights2: weights2)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func cmsQuery(key: String, items: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.cmsQuery(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func command(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.command(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func commandCount(): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.commandCount()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func commandDocs(commandNames!: Array<String> = []): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.commandDocs(commandNames: commandNames)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func commandGetkeys(command: String, args!: Array<String> = []): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.commandGetkeys(command, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func commandGetkeysandflags(command: String, args!: Array<String> = []): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.commandGetkeysandflags(command, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func commandHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.commandHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func commandInfo(commandNames!: Array<String> = []): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.commandInfo(commandNames: commandNames)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func commandList(moduleName!: ?String = None, aclcatCategory!: ?String = None, pattern!: ?String = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.commandList(moduleName: moduleName, aclcatCategory: aclcatCategory, pattern: pattern)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func config(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.config(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func configGet(parameters: Array<String>): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.configGet(parameters)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func configHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.configHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func configResetstat(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.configResetstat()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func configRewrite(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.configRewrite()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func configSet(parameters: Array<(String, String)>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.configSet(parameters)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func copy(source: String, destination: String, dbDestinationDb!: ?Int64 = None, replace!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.copy(source, destination, dbDestinationDb: dbDestinationDb, replace: replace)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func dbsize(): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.dbsize()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func debug(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.debug(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func decr(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.decr(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func decrby(key: String, decrement: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.decrby(key, decrement)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func del(keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.del(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func delex(key: String, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.delex(key, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func digest(key: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.digest(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func discard(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.discard()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func dump(key: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.dump(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func echo(message: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.echo(message)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func eval(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.eval(script, keys: keys, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func evalsha(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.evalsha(sha1, keys: keys, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func evalshaRo(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.evalshaRo(sha1, keys: keys, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func evalRo(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.evalRo(script, keys: keys, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func exec(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.exec()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func exists(keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.exists(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func expire(key: String, seconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.expire(key, seconds, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func expireat(key: String, unixTimeSeconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.expireat(key, unixTimeSeconds, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func expiretime(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.expiretime(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func failover(toHost!: ?String = None, toPort!: ?Int64 = None, toForce!: Bool = false, abort!: Bool = false, timeoutMilliseconds!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.failover(toHost: toHost, toPort: toPort, toForce: toForce, abort: abort, timeoutMilliseconds: timeoutMilliseconds)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func fcall(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.fcall(function, keys: keys, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func fcallRo(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.fcallRo(function, keys: keys, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func flushall(async!: Bool = false, sync!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.flushall(async: async, sync: sync)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func flushdb(async!: Bool = false, sync!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.flushdb(async: async, sync: sync)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAggregate(index: String, query: String, verbatim!: Bool = false, counts!: Array<(String, String)> = [], timeout!: ?Duration = None, loadall!: Bool = false, groupbyNargs!: ?Int64 = None, propertys!: Array<String> = [], reduceToken!: Bool = false, count!: Bool = false, countDistinct!: Bool = false, countDistinctish!: Bool = false, sum!: Bool = false, min!: Bool = false, max!: Bool = false, avg!: Bool = false, stddev!: Bool = false, quantile!: Bool = false, tolist!: Bool = false, firstValue!: Bool = false, randomSample!: Bool = false, nargs!: ?Int64 = None, args!: Array<String> = [], collectToken!: Bool = false, nargs2!: ?Int64 = None, fields!: Array<String> = [], fieldsall!: Bool = false, sortbyToken!: Bool = false, nargs3!: ?Int64 = None, fields2!: Array<(String, String)> = [], limitToken!: Bool = false, offset!: ?Int64 = None, count2!: ?Int64 = None, distinct!: Bool = false, asCmdName!: ?String = None, sortbyNargs!: ?Int64 = None, propertys2!: Array<(String, String)> = [], maxNum!: ?Int64 = None, expressions!: Array<(String, String)> = [], limit!: Bool = false, offset2!: ?Int64 = None, num!: ?Int64 = None, filter!: ?String = None, withcursor!: Bool = false, countReadSize!: ?Int64 = None, maxidleIdleTime!: ?Int64 = None, params!: Bool = false, nargs4!: ?Int64 = None, names!: Array<(String, String)> = [], dialect!: ?Int64 = None): ArrayList<HashMap<String, String>> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAggregate(index, query, verbatim: verbatim, counts: counts, timeout: timeout, loadall: loadall, groupbyNargs: groupbyNargs, propertys: propertys, reduceToken: reduceToken, count: count, countDistinct: countDistinct, countDistinctish: countDistinctish, sum: sum, min: min, max: max, avg: avg, stddev: stddev, quantile: quantile, tolist: tolist, firstValue: firstValue, randomSample: randomSample, nargs: nargs, args: args, collectToken: collectToken, nargs2: nargs2, fields: fields, fieldsall: fieldsall, sortbyToken: sortbyToken, nargs3: nargs3, fields2: fields2, limitToken: limitToken, offset: offset, count2: count2, distinct: distinct, asCmdName: asCmdName, sortbyNargs: sortbyNargs, propertys2: propertys2, maxNum: maxNum, expressions: expressions, limit: limit, offset2: offset2, num: num, filter: filter, withcursor: withcursor, countReadSize: countReadSize, maxidleIdleTime: maxidleIdleTime, params: params, nargs4: nargs4, names: names, dialect: dialect)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAliasadd(alias: String, index: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAliasadd(alias, index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAliasdel(alias: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAliasdel(alias)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAliaslist(index: String): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAliaslist(index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAliasupdate(alias: String, index: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAliasupdate(alias, index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAlter(index, field, options, skipinitialscan: skipinitialscan, schema: schema, add: add)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftConfigGet(option: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftConfigGet(option)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftConfigHelp(option: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftConfigHelp(option)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftConfigSet(option: String, value: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftConfigSet(option, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftCreate(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, iNDEXEMPTY!: Bool = false, indexmissing!: Bool = false, sortable!: Bool = false, uNF!: Bool = false, noindex!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftCreate(index, fieldName, hash: hash, json: json, enable: enable, disable: disable, prefixs: prefixs, filter: filter, languageDefaultLang: languageDefaultLang, languageFieldLangAttribute: languageFieldLangAttribute, scoreDefaultScore: scoreDefaultScore, scoreFieldScoreAttribute: scoreFieldScoreAttribute, payloadFieldPayloadAttribute: payloadFieldPayloadAttribute, maxtextfields: maxtextfields, temporarySeconds: temporarySeconds, nooffsets: nooffsets, nohl: nohl, nofields: nofields, nofreqs: nofreqs, stopwordsStopwords: stopwordsStopwords, skipinitialscan: skipinitialscan, schema: schema, asCmdAlias: asCmdAlias, text: text, tag: tag, numeric: numeric, geo: geo, geoshape: geoshape, vector: vector, withsuffixtrie: withsuffixtrie, iNDEXEMPTY: iNDEXEMPTY, indexmissing: indexmissing, sortable: sortable, uNF: uNF, noindex: noindex)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftCursorDel(index: String, cursorId: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftCursorDel(index, cursorId)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftCursorRead(index, cursorId, countReadSize: countReadSize)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftDictadd(dict: String, terms: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftDictadd(dict, terms)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftDictdel(dict: String, terms: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftDictdel(dict, terms)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftDictdump(dict: String): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftDictdump(dict)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftDropindex(index: String, ddDeleteDocs!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftDropindex(index, ddDeleteDocs: ddDeleteDocs)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftExplain(index: String, query: String, dialect!: ?Int64 = None): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftExplain(index, query, dialect: dialect)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftExplaincli(index: String, query: String, dialect!: ?Int64 = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftExplaincli(index, query, dialect: dialect)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftHybrid(index: String, query: String, field: String, vector: String, search!: Bool = false, scorer!: ?String = None, yieldScoreAs!: ?String = None, vsim!: Bool = false, knn!: Bool = false, count!: ?Int64 = None, k!: ?Int64 = None, efRuntime!: ?Int64 = None, rerank!: ?String = None, shardKRatio!: ?Float64 = None, yieldScoreAs2!: ?String = None, range!: Bool = false, count2!: ?Int64 = None, radius!: ?Float64 = None, epsilon!: ?Float64 = None, rerank2!: ?String = None, yieldScoreAs3!: ?String = None, filterCount!: ?Int64 = None, filterExpression!: ?String = None, filterAdhoc!: Bool = false, batches!: Bool = false, batchSizeValue!: ?Int64 = None, combine!: Bool = false, rrf!: Bool = false, count3!: ?Int64 = None, constant!: ?Float64 = None, window!: ?Int64 = None, linear!: Bool = false, count4!: ?Int64 = None, alpha!: ?Float64 = None, beta!: ?Float64 = None, window2!: ?Int64 = None, yieldScoreAs4!: ?String = None, limit!: Bool = false, offset!: ?Int64 = None, num!: ?Int64 = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, nosort!: Bool = false, explainscore!: Bool = false, params!: Bool = false, nargs!: ?Int64 = None, names!: Array<(String, String)> = [], timeout!: ?Duration = None, format!: ?String = None, counts!: Array<(String, String)> = [], loadall!: Bool = false, groupby!: Bool = false, nproperties!: ?Int64 = None, propertys!: Array<String> = [], reduceToken!: Bool = false, count5!: Bool = false, countDistinct!: Bool = false, countDistinctish!: Bool = false, sum!: Bool = false, min!: Bool = false, max!: Bool = false, avg!: Bool = false, stddev!: Bool = false, quantile!: Bool = false, tolist!: Bool = false, firstValue!: Bool = false, randomSample!: Bool = false, nargs2!: ?Int64 = None, args!: Array<String> = [], collectToken!: Bool = false, nargs3!: ?Int64 = None, fields!: Array<String> = [], fieldsall!: Bool = false, sortbyToken!: Bool = false, nargs4!: ?Int64 = None, fields2!: Array<(String, String)> = [], limitToken!: Bool = false, offset2!: ?Int64 = None, count6!: ?Int64 = None, distinct!: Bool = false, asCmdName!: ?String = None, expressions!: Array<(String, String)> = [], filter!: ?String = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftHybrid(index, query, field, vector, search: search, scorer: scorer, yieldScoreAs: yieldScoreAs, vsim: vsim, knn: knn, count: count, k: k, efRuntime: efRuntime, rerank: rerank, shardKRatio: shardKRatio, yieldScoreAs2: yieldScoreAs2, range: range, count2: count2, radius: radius, epsilon: epsilon, rerank2: rerank2, yieldScoreAs3: yieldScoreAs3, filterCount: filterCount, filterExpression: filterExpression, filterAdhoc: filterAdhoc, batches: batches, batchSizeValue: batchSizeValue, combine: combine, rrf: rrf, count3: count3, constant: constant, window: window, linear: linear, count4: count4, alpha: alpha, beta: beta, window2: window2, yieldScoreAs4: yieldScoreAs4, limit: limit, offset: offset, num: num, sortby: sortby, asc: asc, desc: desc, nosort: nosort, explainscore: explainscore, params: params, nargs: nargs, names: names, timeout: timeout, format: format, counts: counts, loadall: loadall, groupby: groupby, nproperties: nproperties, propertys: propertys, reduceToken: reduceToken, count5: count5, countDistinct: countDistinct, countDistinctish: countDistinctish, sum: sum, min: min, max: max, avg: avg, stddev: stddev, quantile: quantile, tolist: tolist, firstValue: firstValue, randomSample: randomSample, nargs2: nargs2, args: args, collectToken: collectToken, nargs3: nargs3, fields: fields, fieldsall: fieldsall, sortbyToken: sortbyToken, nargs4: nargs4, fields2: fields2, limitToken: limitToken, offset2: offset2, count6: count6, distinct: distinct, asCmdName: asCmdName, expressions: expressions, filter: filter)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftInfo(index: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftInfo(index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftProfile(index: String, query: String, search!: Bool = false, aggregate!: Bool = false, hybrid!: Bool = false, limited!: Bool = false, queryword!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftProfile(index, query, search: search, aggregate: aggregate, hybrid: hybrid, limited: limited, queryword: queryword)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftSearch(index: String, query: String, nocontent!: Bool = false, verbatim!: Bool = false, nostopwords!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, withsortkeys!: Bool = false, filterNumericField!: ?String = None, min!: ?Float64 = None, max!: ?Float64 = None, geofilterGeoField!: ?String = None, lon!: ?Float64 = None, lat!: ?Float64 = None, radius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, mi!: Bool = false, ft!: Bool = false, counts!: Array<(String, String)> = [], counts2!: Array<(String, String)> = [], counts3!: Array<(String, String)> = [], summarize!: Bool = false, counts4!: Array<(String, String)> = [], fragsNum!: ?Int64 = None, lenFragsize!: ?Int64 = None, separator!: ?String = None, highlight!: Bool = false, counts5!: Array<(String, String)> = [], tags!: Bool = false, openCmd!: ?String = None, close!: ?String = None, slop!: ?Int64 = None, timeout!: ?Duration = None, inorder!: Bool = false, language!: ?String = None, expander!: ?String = None, scorer!: ?String = None, explainscore!: Bool = false, payload!: ?String = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, limit!: Bool = false, offset!: ?Int64 = None, num!: ?Int64 = None, params!: Bool = false, nargs!: ?Int64 = None, names!: Array<(String, String)> = [], dialect!: ?Int64 = None): SearchResult {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftSearch(index, query, nocontent: nocontent, verbatim: verbatim, nostopwords: nostopwords, withscores: withscores, withpayloads: withpayloads, withsortkeys: withsortkeys, filterNumericField: filterNumericField, min: min, max: max, geofilterGeoField: geofilterGeoField, lon: lon, lat: lat, radius: radius, m: m, km: km, mi: mi, ft: ft, counts: counts, counts2: counts2, counts3: counts3, summarize: summarize, counts4: counts4, fragsNum: fragsNum, lenFragsize: lenFragsize, separator: separator, highlight: highlight, counts5: counts5, tags: tags, openCmd: openCmd, close: close, slop: slop, timeout: timeout, inorder: inorder, language: language, expander: expander, scorer: scorer, explainscore: explainscore, payload: payload, sortby: sortby, asc: asc, desc: desc, limit: limit, offset: offset, num: num, params: params, nargs: nargs, names: names, dialect: dialect)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftSpellcheck(index: String, query: String, distance!: ?Int64 = None, termsInclude!: Bool = false, termsExclude!: Bool = false, termsDictionary!: ?String = None, terms!: Array<String> = [], dialect!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftSpellcheck(index, query, distance: distance, termsInclude: termsInclude, termsExclude: termsExclude, termsDictionary: termsDictionary, terms: terms, dialect: dialect)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftSugadd(key: String, string: String, score: Float64, incr!: Bool = false, payload!: ?String = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftSugadd(key, string, score, incr: incr, payload: payload)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftSugdel(key: String, string: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftSugdel(key, string)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftSugget(key: String, prefix: String, fuzzy!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, max!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftSugget(key, prefix, fuzzy: fuzzy, withscores: withscores, withpayloads: withpayloads, max: max)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftSuglen(key: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftSuglen(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftSyndump(index: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftSyndump(index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftSynupdate(index, synonymGroupId, terms, skipinitialscan: skipinitialscan)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftTagvals(index: String, fieldName: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftTagvals(index, fieldName)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAliasaddifnx(alias: String, index: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAliasaddifnx(alias, index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAliasdelifx(alias: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAliasdelifx(alias)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftAlterifnx(index, field, options, skipinitialscan: skipinitialscan, schema: schema, add: add)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftCreateifnx(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, iNDEXEMPTY!: Bool = false, indexmissing!: Bool = false, sortable!: Bool = false, uNF!: Bool = false, noindex!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftCreateifnx(index, fieldName, hash: hash, json: json, enable: enable, disable: disable, prefixs: prefixs, filter: filter, languageDefaultLang: languageDefaultLang, languageFieldLangAttribute: languageFieldLangAttribute, scoreDefaultScore: scoreDefaultScore, scoreFieldScoreAttribute: scoreFieldScoreAttribute, payloadFieldPayloadAttribute: payloadFieldPayloadAttribute, maxtextfields: maxtextfields, temporarySeconds: temporarySeconds, nooffsets: nooffsets, nohl: nohl, nofields: nofields, nofreqs: nofreqs, stopwordsStopwords: stopwordsStopwords, skipinitialscan: skipinitialscan, schema: schema, asCmdAlias: asCmdAlias, text: text, tag: tag, numeric: numeric, geo: geo, geoshape: geoshape, vector: vector, withsuffixtrie: withsuffixtrie, iNDEXEMPTY: iNDEXEMPTY, indexmissing: indexmissing, sortable: sortable, uNF: uNF, noindex: noindex)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftDropindexifx(index: String, ddDeleteDocs!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftDropindexifx(index, ddDeleteDocs: ddDeleteDocs)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftList(withclusterstate!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftList(withclusterstate: withclusterstate)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func function(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.function(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionDelete(libraryName: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionDelete(libraryName)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionDump(): Array<Byte> {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionDump()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionFlush(async!: Bool = false, sync!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionFlush(async: async, sync: sync)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionKill(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionKill()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionList(libraryNamePattern!: ?String = None, withcode!: Bool = false): ArrayList<HashMap<String, String>> {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionList(libraryNamePattern: libraryNamePattern, withcode: withcode)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionLoad(functionCode: String, replace!: Bool = false): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionLoad(functionCode, replace: replace)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionRestore(serializedValue: String, flush!: Bool = false, append!: Bool = false, replace!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionRestore(serializedValue, flush: flush, append: append, replace: replace)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func functionStats(): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.functionStats()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func geoadd(key: String, longitude: Float64, latitude: Float64, member: String, nx!: Bool = false, xx!: Bool = false, change!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.geoadd(key, longitude, latitude, member, nx: nx, xx: xx, change: change)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func geodist(key: String, member1: String, member2: String, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false): ?Float64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.geodist(key, member1, member2, m: m, km: km, ft: ft, mi: mi)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func geohash(key: String, members!: Array<String> = []): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.geohash(key, members: members)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func geopos(key: String, members!: Array<String> = []): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.geopos(key, members: members)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func georadius(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false, storekey!: ?String = None, storedistkey!: ?String = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.georadius(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc, storekey: storekey, storedistkey: storedistkey)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func georadiusbymember(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, withcoord!: Bool = false, withdist!: Bool = false, withhash!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false, storekey!: ?String = None, storedistkey!: ?String = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.georadiusbymember(key, member, radius, m: m, km: km, ft: ft, mi: mi, withcoord: withcoord, withdist: withdist, withhash: withhash, count: count, any: any, asc: asc, desc: desc, storekey: storekey, storedistkey: storedistkey)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func georadiusbymemberRo(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, withcoord!: Bool = false, withdist!: Bool = false, withhash!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.georadiusbymemberRo(key, member, radius, m: m, km: km, ft: ft, mi: mi, withcoord: withcoord, withdist: withdist, withhash: withhash, count: count, any: any, asc: asc, desc: desc)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func georadiusRo(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, withcoord!: Bool = false, withdist!: Bool = false, withhash!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.georadiusRo(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, withcoord: withcoord, withdist: withdist, withhash: withhash, count: count, any: any, asc: asc, desc: desc)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func geosearch(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.geosearch(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func geosearchstore(destination: String, source: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false, storedist!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.geosearchstore(destination, source, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any, storedist: storedist)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func get(key: String): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.get(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func getbit(key: String, offset: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.getbit(key, offset)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func getdel(key: String): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.getdel(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func getex(key: String, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.getex(key, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func getrange(key: String, start: Int64, end: Int64): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.getrange(key, start, end)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func getset(key: String, value: String): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.getset(key, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hdel(key: String, fields: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.hdel(key, fields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hello(protover!: ?Int64 = None, authUsername!: ?String = None, authPassword!: ?String = None, setnameClientname!: ?String = None): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hello(protover: protover, authUsername: authUsername, authPassword: authPassword, setnameClientname: setnameClientname)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hexists(key: String, field: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.hexists(key, field)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hexpire(key: String, seconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hexpire(key, seconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hexpireat(key: String, unixTimeSeconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hexpireat(key, unixTimeSeconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hexpiretime(key, fieldsFields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hget(key: String, field: String): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.hget(key, field)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hgetall(key: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hgetall(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hgetdel(key, fieldsFields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hgetex(key: String, fieldsFields: Array<String>, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hgetex(key, fieldsFields, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func himport(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.himport(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func himportDiscard(fieldsetName: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.himportDiscard(fieldsetName)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func himportDiscardall(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.himportDiscardall()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func himportPrepare(fieldsetName: String, fields: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.himportPrepare(fieldsetName, fields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func himportSet(key: String, fieldsetName: String, values: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.himportSet(key, fieldsetName, values)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hincrby(key: String, field: String, increment: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.hincrby(key, field, increment)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hincrbyfloat(key: String, field: String, increment: Float64): Float64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.hincrbyfloat(key, field, increment)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hkeys(key: String): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hkeys(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hlen(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.hlen(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hmget(key: String, fields: Array<String>): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hmget(key, fields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hmset(key: String, fields: Array<(String, String)>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.hmset(key, fields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hotkeys(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.hotkeys(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hotkeysGet(): ArrayList<(String, Int64)> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hotkeysGet()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hotkeysHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hotkeysHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hotkeysReset(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.hotkeysReset()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hotkeysStart(metricsCount: Int64, metricsCpu!: Bool = false, metricsNet!: Bool = false, countK!: ?Int64 = None, durationSeconds!: ?Int64 = None, sampleRatio!: ?Int64 = None, counts!: Array<(Int64, Int64)> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.hotkeysStart(metricsCount, metricsCpu: metricsCpu, metricsNet: metricsNet, countK: countK, durationSeconds: durationSeconds, sampleRatio: sampleRatio, counts: counts)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hotkeysStop(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.hotkeysStop()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hpersist(key, fieldsFields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hpexpire(key: String, milliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hpexpire(key, milliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hpexpireat(key: String, unixTimeMilliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hpexpireat(key, unixTimeMilliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hpexpiretime(key, fieldsFields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hpttl(key, fieldsFields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hrandfield(key: String, count!: ?Int64 = None, withvalues!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.hrandfield(key, count: count, withvalues: withvalues)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None, novalues!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.hscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count, novalues: novalues)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hset(key: String, fields: Array<(String, String)>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.hset(key, fields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hsetex(key: String, numfields: Array<(Int64, String)>, fnx!: Bool = false, fxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.hsetex(key, numfields, fnx: fnx, fxx: fxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hsetnx(key: String, field: String, value: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.hsetnx(key, field, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hstrlen(key: String, field: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.hstrlen(key, field)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.httl(key, fieldsFields)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func hvals(key: String): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.hvals(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func incr(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.incr(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func incrby(key: String, increment: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.incrby(key, increment)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func incrbyfloat(key: String, increment: Float64): Float64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.incrbyfloat(key, increment)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func increx(key: String, byfloatFloat!: ?Float64 = None, byintInteger!: ?Int64 = None, saturate!: Bool = false, lboundLowerbound!: ?String = None, uboundUpperbound!: ?String = None, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false, enx!: Bool = false): ?Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.increx(key, byfloatFloat: byfloatFloat, byintInteger: byintInteger, saturate: saturate, lboundLowerbound: lboundLowerbound, uboundUpperbound: uboundUpperbound, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist, enx: enx)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func info(sections!: Array<String> = []): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.info(sections: sections)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonArrappend(key: String, path: String, jsons: Array<String>): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonArrappend(key, path, jsons)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonArrindex(key: String, path: String, jsonValue: String, start!: ?Int64 = None, stop!: ?Int64 = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonArrindex(key, path, jsonValue, start: start, stop: stop)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonArrinsert(key: String, path: String, index: Int64, jsons: Array<String>): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonArrinsert(key, path, index, jsons)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonArrlen(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonArrlen(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonArrpop(key: String, formatSTRINGS!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, path!: ?String = None, index!: ?Int64 = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonArrpop(key, formatSTRINGS: formatSTRINGS, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, path: path, index: index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonArrtrim(key: String, path: String, start: Int64, stop: Int64): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonArrtrim(key, path, start, stop)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonClear(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonClear(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonDebug(memory!: Bool = false, help!: Bool = false, key!: ?String = None, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonDebug(memory: memory, help: help, key: key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonDel(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonDel(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonForget(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonForget(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonGet(key: String, indent!: ?String = None, newline!: ?String = None, space!: ?String = None, formatSTRING!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, paths!: Array<String> = []): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonGet(key, indent: indent, newline: newline, space: space, formatSTRING: formatSTRING, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, paths: paths)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonMerge(key: String, path: String, json: String, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonMerge(key, path, json, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonMget(keys: Array<String>, path: String): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonMget(keys, path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonMset(key: String, path: String, json: String): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonMset(key, path, json)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonNumincrby(key: String, path: String, number: Float64): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonNumincrby(key, path, number)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonNummultby(key: String, path: String, number: Float64): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonNummultby(key, path, number)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonNumpowby(key: String, path: String, number: Float64): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonNumpowby(key, path, number)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonObjkeys(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonObjkeys(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonObjlen(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonObjlen(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonResp(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonResp(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonSet(key: String, path: String, json: String, nx!: Bool = false, xx!: Bool = false, fphaBF16!: Bool = false, fphaFP16!: Bool = false, fphaFP32!: Bool = false, fphaFP64!: Bool = false, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonSet(key, path, json, nx: nx, xx: xx, fphaBF16: fphaBF16, fphaFP16: fphaFP16, fphaFP32: fphaFP32, fphaFP64: fphaFP64, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonStrappend(key: String, jsonString: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonStrappend(key, jsonString, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonStrlen(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonStrlen(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonToggle(key: String, path: String): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonToggle(key, path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func jsonType(key: String, path!: ?String = None): ?JsonValue {
        let (__node, __client) = borrow()
        try {
            let r = __client.jsonType(key, path: path)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func keys(pattern: String): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.keys(pattern)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lastsave(): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.lastsave()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func latency(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.latency(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func latencyDoctor(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.latencyDoctor()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func latencyGraph(event: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.latencyGraph(event)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func latencyHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.latencyHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func latencyHistogram(commands!: Array<String> = []): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.latencyHistogram(commands: commands)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func latencyHistory(event: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.latencyHistory(event)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func latencyLatest(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.latencyLatest()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func latencyReset(events!: Array<String> = []): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.latencyReset(events: events)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lcs(key1: String, key2: String, len!: Bool = false, idx!: Bool = false, minMatchLen!: ?Int64 = None, withmatchlen!: Bool = false): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.lcs(key1, key2, len: len, idx: idx, minMatchLen: minMatchLen, withmatchlen: withmatchlen)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lindex(key: String, index: Int64): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.lindex(key, index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func linsert(key: String, pivot: String, element: String, before!: Bool = false, after!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.linsert(key, pivot, element, before: before, after: after)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func llen(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.llen(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lmove(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.lmove(source, destination, left: left, right: right, left2: left2, right2: right2)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lmovem(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.lmovem(source, destination, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lmpop(keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.lmpop(keys, left: left, right: right, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lolwut(version!: ?Int64 = None): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.lolwut(version: version)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lpop(key: String, count!: ?Int64 = None): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.lpop(key, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lpos(key: String, element: String, rank!: ?Int64 = None, countNumMatches!: ?Int64 = None, maxlenLen!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.lpos(key, element, rank: rank, countNumMatches: countNumMatches, maxlenLen: maxlenLen)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lpush(key: String, elements: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.lpush(key, elements)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lpushx(key: String, elements: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.lpushx(key, elements)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lrange(key: String, start: Int64, stop: Int64): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.lrange(key, start, stop)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lrem(key: String, count: Int64, element: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.lrem(key, count, element)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func lset(key: String, index: Int64, element: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.lset(key, index, element)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ltrim(key: String, start: Int64, stop: Int64): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ltrim(key, start, stop)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func memory(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.memory(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func memoryDoctor(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.memoryDoctor()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func memoryHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.memoryHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func memoryMallocStats(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.memoryMallocStats()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func memoryPurge(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.memoryPurge()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func memoryStats(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.memoryStats()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func memoryUsage(key: String, samplesCount!: ?Int64 = None): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.memoryUsage(key, samplesCount: samplesCount)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func mget(keys: Array<String>): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.mget(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func migrate(host: String, port: Int64, destinationDb: Int64, timeout: Duration, key!: ?String = None, emptyString!: Bool = false, copy!: Bool = false, replace!: Bool = false, auth!: ?String = None, auth2Username!: ?String = None, auth2Password!: ?String = None, keys!: Array<String> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.migrate(host, port, destinationDb, timeout, key: key, emptyString: emptyString, copy: copy, replace: replace, auth: auth, auth2Username: auth2Username, auth2Password: auth2Password, keys: keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func module(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.module(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func moduleHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.moduleHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func moduleList(): ArrayList<HashMap<String, String>> {
        let (__node, __client) = borrow()
        try {
            let r = __client.moduleList()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func moduleLoad(path: String, args!: Array<String> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.moduleLoad(path, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func moduleLoadex(path: String, names!: Array<(String, String)> = [], args!: Array<String> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.moduleLoadex(path, names: names, args: args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func moduleUnload(name: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.moduleUnload(name)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func monitor(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.monitor()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func move(key: String, db: Int64): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.move(key, db)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func mset(keys: Array<(String, String)>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.mset(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func msetex(numkeys: Int64, keys: Array<(String, String)>, nx!: Bool = false, xx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.msetex(numkeys, keys, nx: nx, xx: xx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func msetnx(keys: Array<(String, String)>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.msetnx(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func multi(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.multi()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func object(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.object(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func objectEncoding(key: String): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.objectEncoding(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func objectFreq(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.objectFreq(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func objectHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.objectHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func objectIdletime(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.objectIdletime(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func objectRefcount(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.objectRefcount(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func persist(key: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.persist(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pexpire(key: String, milliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.pexpire(key, milliseconds, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pexpireat(key: String, unixTimeMilliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.pexpireat(key, unixTimeMilliseconds, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pexpiretime(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.pexpiretime(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pfadd(key: String, elements!: Array<String> = []): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.pfadd(key, elements: elements)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pfcount(keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.pfcount(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pfdebug(subcommand: String, key: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.pfdebug(subcommand, key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pfmerge(destkey: String, sourcekeys!: Array<String> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.pfmerge(destkey, sourcekeys: sourcekeys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pfselftest(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.pfselftest()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ping(message!: ?String = None): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.ping(message: message)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func psetex(key: String, milliseconds: Int64, value: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.psetex(key, milliseconds, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func psubscribe(patterns: Array<String>): Unit {
        let (__node, __client) = borrow()
        try {
            let r = __client.psubscribe(patterns)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func psync(replicationid: String, offset: Int64): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.psync(replicationid, offset)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pttl(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.pttl(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func publish(channel: String, message: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.publish(channel, message)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pubsub(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.pubsub(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pubsubChannels(pattern!: ?String = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.pubsubChannels(pattern: pattern)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pubsubHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.pubsubHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pubsubNumpat(): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.pubsubNumpat()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pubsubNumsub(channels!: Array<String> = []): ArrayList<(String, Int64)> {
        let (__node, __client) = borrow()
        try {
            let r = __client.pubsubNumsub(channels: channels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pubsubShardchannels(pattern!: ?String = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.pubsubShardchannels(pattern: pattern)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func pubsubShardnumsub(shardchannels!: Array<String> = []): ArrayList<(String, Int64)> {
        let (__node, __client) = borrow()
        try {
            let r = __client.pubsubShardnumsub(shardchannels: shardchannels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func punsubscribe(patterns!: Array<String> = []): Unit {
        let (__node, __client) = borrow()
        try {
            let r = __client.punsubscribe(patterns: patterns)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func quit(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.quit()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func randomkey(): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.randomkey()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func readonly(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.readonly()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func readwrite(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.readwrite()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func rename(key: String, newkey: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.rename(key, newkey)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func renamenx(key: String, newkey: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.renamenx(key, newkey)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func replconf(): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.replconf()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func replicaof(host!: ?String = None, port!: ?Int64 = None, no!: Bool = false, one!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.replicaof(host: host, port: port, no: no, one: one)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func reset(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.reset()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func restore(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.restore(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func restoreAsking(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.restoreAsking(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func role(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.role()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func rpop(key: String, count!: ?Int64 = None): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.rpop(key, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func rpoplpush(source: String, destination: String): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.rpoplpush(source, destination)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func rpush(key: String, elements: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.rpush(key, elements)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func rpushx(key: String, elements: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.rpushx(key, elements)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sadd(key: String, members: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.sadd(key, members)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func saddex(key: String, membersMembers: Array<String>, mnx!: Bool = false, mxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.saddex(key, membersMembers, mnx: mnx, mxx: mxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func save(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.save()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func scan(cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None, typeCmd!: ?String = None): (Int64, ArrayList<String>) {
        let (__node, __client) = borrow()
        try {
            let r = __client.scan(cursor, matchCmdPattern: matchCmdPattern, count: count, typeCmd: typeCmd)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func scard(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.scard(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func script(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.script(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func scriptDebug(yes!: Bool = false, sync!: Bool = false, no!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.scriptDebug(yes: yes, sync: sync, no: no)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func scriptExists(sha1s: Array<String>): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.scriptExists(sha1s)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func scriptFlush(async!: Bool = false, sync!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.scriptFlush(async: async, sync: sync)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func scriptHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.scriptHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func scriptKill(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.scriptKill()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func scriptLoad(script: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.scriptLoad(script)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sdiff(keys: Array<String>): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.sdiff(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sdiffcard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.sdiffcard(keys, limit: limit)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sdiffstore(destination: String, keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.sdiffstore(destination, keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func select(index: Int64): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.select(index)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func set(key: String, value: String, nx!: Bool = false, xx!: Bool = false, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None, get!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.set(key, value, nx: nx, xx: xx, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest, get: get, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func setbit(key: String, offset: Int64, value: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.setbit(key, offset, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func setex(key: String, seconds: Int64, value: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.setex(key, seconds, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func setnx(key: String, value: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.setnx(key, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func setrange(key: String, offset: Int64, value: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.setrange(key, offset, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sexpire(key: String, seconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.sexpire(key, seconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sexpireat(key: String, unixTimeSeconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.sexpireat(key, unixTimeSeconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.sexpiretime(key, membersMembers)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func shutdown(nosave!: Bool = false, save!: Bool = false, now!: Bool = false, force!: Bool = false, abort!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.shutdown(nosave: nosave, save: save, now: now, force: force, abort: abort)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sinter(keys: Array<String>): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.sinter(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.sintercard(keys, limit: limit)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sinterstore(destination: String, keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.sinterstore(destination, keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sismember(key: String, member: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.sismember(key, member)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func slaveof(host!: ?String = None, port!: ?Int64 = None, no!: Bool = false, one!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.slaveof(host: host, port: port, no: no, one: one)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func slowlog(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.slowlog(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func slowlogGet(count!: ?Int64 = None): ArrayList<SlowlogEntry> {
        let (__node, __client) = borrow()
        try {
            let r = __client.slowlogGet(count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func slowlogHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.slowlogHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func slowlogLen(): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.slowlogLen()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func slowlogReset(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.slowlogReset()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func smembers(key: String): HashSet<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.smembers(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func smismember(key: String, members: Array<String>): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.smismember(key, members)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func smove(source: String, destination: String, member: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.smove(source, destination, member)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sort(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.sort(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sortRo(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.sortRo(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.spersist(key, membersMembers)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func spexpire(key: String, milliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.spexpire(key, milliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func spexpireat(key: String, unixTimeMilliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.spexpireat(key, unixTimeMilliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.spexpiretime(key, membersMembers)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func spop(key: String, count!: ?Int64 = None): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.spop(key, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.spttl(key, membersMembers)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func spublish(shardchannel: String, message: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.spublish(shardchannel, message)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func srandmember(key: String, count!: ?Int64 = None): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.srandmember(key, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func srem(key: String, members: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.srem(key, members)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        let (__node, __client) = borrow()
        try {
            let r = __client.sscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ssubscribe(shardchannels: Array<String>): Unit {
        let (__node, __client) = borrow()
        try {
            let r = __client.ssubscribe(shardchannels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func strlen(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.strlen(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.sttl(key, membersMembers)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func subscribe(channels: Array<String>): Unit {
        let (__node, __client) = borrow()
        try {
            let r = __client.subscribe(channels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func substr(key: String, start: Int64, end: Int64): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.substr(key, start, end)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sunion(keys: Array<String>): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.sunion(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sunioncard(keys: Array<String>, approx!: Bool = false, limit!: ?Int64 = None): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.sunioncard(keys, approx: approx, limit: limit)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sunionstore(destination: String, keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.sunionstore(destination, keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sunsubscribe(shardchannels!: Array<String> = []): Unit {
        let (__node, __client) = borrow()
        try {
            let r = __client.sunsubscribe(shardchannels: shardchannels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func swapdb(index1: Int64, index2: Int64): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.swapdb(index1, index2)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func sync(): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.sync()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestAdd(key: String, values: Array<Float64>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestAdd(key, values)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestByrank(key: String, ranks: Array<Float64>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestByrank(key, ranks)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestByrevrank(key, reverseRanks)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestCdf(key: String, values: Array<Float64>): Float64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestCdf(key, values)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestCreate(key: String, compressionToken!: Bool = false, compression!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestCreate(key, compressionToken: compressionToken, compression: compression)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestInfo(key: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestInfo(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestMax(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestMax(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestMerge(destinationKey: String, sourceKeys: Array<String>, compressionToken!: Bool = false, compression!: ?Int64 = None, overrideCmd!: Bool = false): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestMerge(destinationKey, sourceKeys, compressionToken: compressionToken, compression: compression, overrideCmd: overrideCmd)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestMin(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestMin(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestQuantile(key: String, quantiles: Array<Float64>): ArrayList<Float64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestQuantile(key, quantiles)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestRank(key: String, values: Array<Float64>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestRank(key, values)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestReset(key: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestReset(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestRevrank(key: String, values: Array<Float64>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestRevrank(key, values)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tdigestTrimmedMean(key: String, lowCutQuantile: Float64, highCutQuantile: Float64): Float64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tdigestTrimmedMean(key, lowCutQuantile, highCutQuantile)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func time(): (Int64, Int64) {
        let (__node, __client) = borrow()
        try {
            let r = __client.time()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func topkAdd(key: String, items: Array<String>): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.topkAdd(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func topkCount(key: String, items: Array<String>): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.topkCount(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func topkIncrby(key: String, items: Array<(String, Int64)>): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.topkIncrby(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func topkInfo(key: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.topkInfo(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func topkList(key: String, withcount!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.topkList(key, withcount: withcount)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func topkQuery(key: String, items: Array<String>): ArrayList<Bool> {
        let (__node, __client) = borrow()
        try {
            let r = __client.topkQuery(key, items)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func topkReserve(key: String, topk: Int64, width!: ?Int64 = None, depth!: ?Int64 = None, decay!: ?Float64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.topkReserve(key, topk, width: width, depth: depth, decay: decay)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func touch(keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.touch(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func trimslots(numranges: Array<(Int64, String)>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.trimslots(numranges)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64 = None, eNCODING!: Bool = false, cOMPRESSED!: Bool = false, uNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, dUPLICATEPOLICY!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, oNDUPLICATE!: Bool = false, bLOCK2!: ?Duration = None, fIRST2!: Bool = false, lAST2!: Bool = false, mIN2!: Bool = false, mAX2!: Bool = false, sUM2!: Bool = false, iGNORE!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, lABELS!: Bool = false, labels!: Array<(String, String)> = []): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsAdd(key, timestamp, value, retentionPeriod: retentionPeriod, eNCODING: eNCODING, cOMPRESSED: cOMPRESSED, uNCOMPRESSED: uNCOMPRESSED, chunkSizeSize: chunkSizeSize, dUPLICATEPOLICY: dUPLICATEPOLICY, bLOCK: bLOCK, fIRST: fIRST, lAST: lAST, mIN: mIN, mAX: mAX, sUM: sUM, oNDUPLICATE: oNDUPLICATE, bLOCK2: bLOCK2, fIRST2: fIRST2, lAST2: lAST2, mIN2: mIN2, mAX2: mAX2, sUM2: sUM2, iGNORE: iGNORE, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, lABELS: lABELS, labels: labels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsAlter(key: String, retentionPeriod!: ?Int64 = None, chunkSizeSize!: ?Int64 = None, dUPLICATEPOLICY!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, iGNORE!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, lABELS!: Bool = false, labels!: Array<(String, String)> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsAlter(key, retentionPeriod: retentionPeriod, chunkSizeSize: chunkSizeSize, dUPLICATEPOLICY: dUPLICATEPOLICY, bLOCK: bLOCK, fIRST: fIRST, lAST: lAST, mIN: mIN, mAX: mAX, sUM: sUM, iGNORE: iGNORE, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, lABELS: lABELS, labels: labels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsCreate(key: String, retentionPeriod!: ?Int64 = None, eNCODING!: Bool = false, cOMPRESSED!: Bool = false, uNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, dUPLICATEPOLICY!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, iGNORE!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, lABELS!: Bool = false, labels!: Array<(String, String)> = []): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsCreate(key, retentionPeriod: retentionPeriod, eNCODING: eNCODING, cOMPRESSED: cOMPRESSED, uNCOMPRESSED: uNCOMPRESSED, chunkSizeSize: chunkSizeSize, dUPLICATEPOLICY: dUPLICATEPOLICY, bLOCK: bLOCK, fIRST: fIRST, lAST: lAST, mIN: mIN, mAX: mAX, sUM: sUM, iGNORE: iGNORE, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, lABELS: lABELS, labels: labels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsCreaterule(sourceKey: String, destKey: String, bucketDuration: Int64, aGGREGATION!: Bool = false, avg!: Bool = false, sum!: Bool = false, min!: Bool = false, max!: Bool = false, range!: Bool = false, count!: Bool = false, first!: Bool = false, last!: Bool = false, stdP!: Bool = false, stdS!: Bool = false, varP!: Bool = false, varS!: Bool = false, twa!: Bool = false, countnan!: Bool = false, countall!: Bool = false, alignTimestamp!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsCreaterule(sourceKey, destKey, bucketDuration, aGGREGATION: aGGREGATION, avg: avg, sum: sum, min: min, max: max, range: range, count: count, first: first, last: last, stdP: stdP, stdS: stdS, varP: varP, varS: varS, twa: twa, countnan: countnan, countall: countall, alignTimestamp: alignTimestamp)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsDecrby(key: String, subtrahend: Float64, timestampToken!: Bool = false, timestamp!: ?String = None, retentionToken!: Bool = false, retentionPeriod!: ?Int64 = None, encodingToken!: Bool = false, compressed!: Bool = false, uncompressed!: Bool = false, chunkSizeToken!: Bool = false, size!: ?Int64 = None, duplicatePolicyToken!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, ignoreToken!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsToken!: Bool = false, labels!: Array<(String, String)> = []): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsDecrby(key, subtrahend, timestampToken: timestampToken, timestamp: timestamp, retentionToken: retentionToken, retentionPeriod: retentionPeriod, encodingToken: encodingToken, compressed: compressed, uncompressed: uncompressed, chunkSizeToken: chunkSizeToken, size: size, duplicatePolicyToken: duplicatePolicyToken, bLOCK: bLOCK, fIRST: fIRST, lAST: lAST, mIN: mIN, mAX: mAX, sUM: sUM, ignoreToken: ignoreToken, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsToken: labelsToken, labels: labels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsDel(key, fromTimestamp, toTimestamp)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsDeleterule(sourceKey: String, destKey: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsDeleterule(sourceKey, destKey)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsGet(key: String, latest!: Bool = false): ?TsSample {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsGet(key, latest: latest)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsIncrby(key: String, addend: Float64, timestampToken!: Bool = false, timestamp!: ?String = None, retentionToken!: Bool = false, retentionPeriod!: ?Int64 = None, encodingToken!: Bool = false, cOMPRESSED!: Bool = false, uNCOMPRESSED!: Bool = false, chunkSizeToken!: Bool = false, size!: ?Int64 = None, duplicatePolicyToken!: Bool = false, bLOCK!: ?Duration = None, fIRST!: Bool = false, lAST!: Bool = false, mIN!: Bool = false, mAX!: Bool = false, sUM!: Bool = false, ignoreToken!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsToken!: Bool = false, labels!: Array<(String, String)> = []): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsIncrby(key, addend, timestampToken: timestampToken, timestamp: timestamp, retentionToken: retentionToken, retentionPeriod: retentionPeriod, encodingToken: encodingToken, cOMPRESSED: cOMPRESSED, uNCOMPRESSED: uNCOMPRESSED, chunkSizeToken: chunkSizeToken, size: size, duplicatePolicyToken: duplicatePolicyToken, bLOCK: bLOCK, fIRST: fIRST, lAST: lAST, mIN: mIN, mAX: mAX, sUM: sUM, ignoreToken: ignoreToken, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsToken: labelsToken, labels: labels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsInfo(key: String, dEBUG!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsInfo(key, dEBUG: dEBUG)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsMadd(key: String, timestamp: String, value: Float64): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsMadd(key, timestamp, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsMget(filterExprs: Array<String>, latest!: Bool = false, withlabels!: Bool = false, selectedLabelsToken!: Bool = false, labels!: Array<String> = [], filterToken!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsMget(filterExprs, latest: latest, withlabels: withlabels, selectedLabelsToken: selectedLabelsToken, labels: labels, filterToken: filterToken)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, lATEST!: Bool = false, fILTERBYTS!: Bool = false, timestamps!: Array<String> = [], fILTERBYVALUE!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, wITHLABELS!: Bool = false, sELECTEDLABELS!: Bool = false, labels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aGGREGATION!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, mid!: Bool = false, start!: Bool = false, end!: Bool = false, arg!: Bool = false, arg2!: Bool = false, arg3!: Bool = false, eMPTY!: Bool = false, fILTER!: Bool = false, gROUPBY!: Bool = false, label!: ?String = None, rEDUCE!: Bool = false, avg!: Bool = false, sum!: Bool = false, min2!: Bool = false, max2!: Bool = false, range!: Bool = false, count2!: Bool = false, first!: Bool = false, last!: Bool = false, stdP!: Bool = false, stdS!: Bool = false, varP!: Bool = false, varS!: Bool = false, twa!: Bool = false, countnan!: Bool = false, countall!: Bool = false, eXCLUDEEMPTY!: Bool = false): ArrayList<TsSample> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsMrange(fromTimestamp, toTimestamp, filterExprs, lATEST: lATEST, fILTERBYTS: fILTERBYTS, timestamps: timestamps, fILTERBYVALUE: fILTERBYVALUE, min: min, max: max, wITHLABELS: wITHLABELS, sELECTEDLABELS: sELECTEDLABELS, labels: labels, count: count, alignment: alignment, aGGREGATION: aGGREGATION, aggregators: aggregators, bucketDuration: bucketDuration, mid: mid, start: start, end: end, arg: arg, arg2: arg2, arg3: arg3, eMPTY: eMPTY, fILTER: fILTER, gROUPBY: gROUPBY, label: label, rEDUCE: rEDUCE, avg: avg, sum: sum, min2: min2, max2: max2, range: range, count2: count2, first: first, last: last, stdP: stdP, stdS: stdS, varP: varP, varS: varS, twa: twa, countnan: countnan, countall: countall, eXCLUDEEMPTY: eXCLUDEEMPTY)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, lATEST!: Bool = false, fILTERBYTS!: Bool = false, timestamps!: Array<String> = [], fILTERBYVALUE!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, wITHLABELS!: Bool = false, sELECTEDLABELS!: Bool = false, labels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aGGREGATION!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, mid!: Bool = false, start!: Bool = false, end!: Bool = false, arg!: Bool = false, arg2!: Bool = false, arg3!: Bool = false, eMPTY!: Bool = false, fILTER!: Bool = false, gROUPBY!: Bool = false, label!: ?String = None, rEDUCE!: Bool = false, avg!: Bool = false, sum!: Bool = false, min2!: Bool = false, max2!: Bool = false, range!: Bool = false, count2!: Bool = false, first!: Bool = false, last!: Bool = false, stdP!: Bool = false, stdS!: Bool = false, varP!: Bool = false, varS!: Bool = false, twa!: Bool = false, countnan!: Bool = false, countall!: Bool = false, eXCLUDEEMPTY!: Bool = false): ArrayList<TsSample> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsMrevrange(fromTimestamp, toTimestamp, filterExprs, lATEST: lATEST, fILTERBYTS: fILTERBYTS, timestamps: timestamps, fILTERBYVALUE: fILTERBYVALUE, min: min, max: max, wITHLABELS: wITHLABELS, sELECTEDLABELS: sELECTEDLABELS, labels: labels, count: count, alignment: alignment, aGGREGATION: aGGREGATION, aggregators: aggregators, bucketDuration: bucketDuration, mid: mid, start: start, end: end, arg: arg, arg2: arg2, arg3: arg3, eMPTY: eMPTY, fILTER: fILTER, gROUPBY: gROUPBY, label: label, rEDUCE: rEDUCE, avg: avg, sum: sum, min2: min2, max2: max2, range: range, count2: count2, first: first, last: last, stdP: stdP, stdS: stdS, varP: varP, varS: varS, twa: twa, countnan: countnan, countall: countall, eXCLUDEEMPTY: eXCLUDEEMPTY)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsToken!: Bool = false, ts!: Array<Int64> = [], filterByValueToken!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, countToken!: Bool = false, count!: ?Int64 = None, alignToken!: Bool = false, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampToken!: Bool = false, start!: Bool = false, start2!: Bool = false, end!: Bool = false, end2!: Bool = false, mid!: Bool = false, mid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsNrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsToken: filterByTsToken, ts: ts, filterByValueToken: filterByValueToken, min: min, max: max, countToken: countToken, count: count, alignToken: alignToken, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampToken: buckettimestampToken, start: start, start2: start2, end: end, end2: end2, mid: mid, mid2: mid2, emptyToken: emptyToken)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsToken!: Bool = false, ts!: Array<Int64> = [], filterByValueToken!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, countToken!: Bool = false, count!: ?Int64 = None, alignToken!: Bool = false, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampToken!: Bool = false, start!: Bool = false, start2!: Bool = false, end!: Bool = false, end2!: Bool = false, mid!: Bool = false, mid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsNrevrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsToken: filterByTsToken, ts: ts, filterByValueToken: filterByValueToken, min: min, max: max, countToken: countToken, count: count, alignToken: alignToken, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampToken: buckettimestampToken, start: start, start2: start2, end: end, end2: end2, mid: mid, mid2: mid2, emptyToken: emptyToken)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsQueryindex(filterExprs: Array<String>): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsQueryindex(filterExprs)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsQuerylabels(lABELS!: Bool = false, vALUES!: Bool = false, label!: ?String = None, fILTER!: Bool = false, filterExprs!: Array<String> = []): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsQuerylabels(lABELS: lABELS, vALUES: vALUES, label: label, fILTER: fILTER, filterExprs: filterExprs)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsToken!: Bool = false, ts!: Array<Int64> = [], filterByValueToken!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, countToken!: Bool = false, count!: ?Int64 = None, alignToken!: Bool = false, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampToken!: Bool = false, start!: Bool = false, start2!: Bool = false, end!: Bool = false, end2!: Bool = false, mid!: Bool = false, mid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsRange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsToken: filterByTsToken, ts: ts, filterByValueToken: filterByValueToken, min: min, max: max, countToken: countToken, count: count, alignToken: alignToken, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampToken: buckettimestampToken, start: start, start2: start2, end: end, end2: end2, mid: mid, mid2: mid2, emptyToken: emptyToken)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64 = None, minCount!: ?Int64 = None, maxCount!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsRead(key, timestamp, blockMilliseconds: blockMilliseconds, minCount: minCount, maxCount: maxCount)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsToken!: Bool = false, ts!: Array<Int64> = [], filterByValueToken!: Bool = false, min!: ?Float64 = None, max!: ?Float64 = None, countToken!: Bool = false, count!: ?Int64 = None, alignToken!: Bool = false, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampToken!: Bool = false, start!: Bool = false, start2!: Bool = false, end!: Bool = false, end2!: Bool = false, mid!: Bool = false, mid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        let (__node, __client) = borrow()
        try {
            let r = __client.tsRevrange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsToken: filterByTsToken, ts: ts, filterByValueToken: filterByValueToken, min: min, max: max, countToken: countToken, count: count, alignToken: alignToken, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampToken: buckettimestampToken, start: start, start2: start2, end: end, end2: end2, mid: mid, mid2: mid2, emptyToken: emptyToken)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ttl(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.ttl(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func typeCmd(key: String): String {
        let (__node, __client) = borrow()
        try {
            let r = __client.typeCmd(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func unlink(keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.unlink(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func unsubscribe(channels!: Array<String> = []): Unit {
        let (__node, __client) = borrow()
        try {
            let r = __client.unsubscribe(channels: channels)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func unwatch(): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.unwatch()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vadd(key: String, vector: String, element: String, reduceDim!: ?Int64 = None, fp32!: Bool = false, values!: Bool = false, cas!: Bool = false, noquant!: Bool = false, bin!: Bool = false, q8!: Bool = false, efBuildExplorationFactor!: ?Int64 = None, setattrAttributes!: ?String = None, numlinks!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.vadd(key, vector, element, reduceDim: reduceDim, fp32: fp32, values: values, cas: cas, noquant: noquant, bin: bin, q8: q8, efBuildExplorationFactor: efBuildExplorationFactor, setattrAttributes: setattrAttributes, numlinks: numlinks)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vcard(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.vcard(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vdim(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.vdim(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vemb(key: String, element: String, raw!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.vemb(key, element, raw: raw)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vgetattr(key: String, element: String): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.vgetattr(key, element)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vinfo(key: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.vinfo(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vismember(key: String, element: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.vismember(key, element)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vlinks(key: String, element: String, withscores!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.vlinks(key, element, withscores: withscores)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vrandmember(key: String, count!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.vrandmember(key, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.vrange(key, start, end, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vrem(key: String, element: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.vrem(key, element)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vsetattr(key: String, element: String, json: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.vsetattr(key, element, json)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func vsim(key: String, vectorOrElement: String, ele!: Bool = false, fp32!: Bool = false, values!: Bool = false, withscores!: Bool = false, withattribs!: Bool = false, count!: ?Int64 = None, epsilonMaxDistance!: ?Float64 = None, efSearchExplorationFactor!: ?Int64 = None, filterExpression!: ?String = None, maxFilteringEffort!: ?Int64 = None, truth!: Bool = false, nothread!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.vsim(key, vectorOrElement, ele: ele, fp32: fp32, values: values, withscores: withscores, withattribs: withattribs, count: count, epsilonMaxDistance: epsilonMaxDistance, efSearchExplorationFactor: efSearchExplorationFactor, filterExpression: filterExpression, maxFilteringEffort: maxFilteringEffort, truth: truth, nothread: nothread)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func wait(numreplicas: Int64, timeout: Duration): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.wait(numreplicas, timeout)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.waitaof(numlocal, numreplicas, timeout)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func watch(keys: Array<String>): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.watch(keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xack(key: String, group: String, ids: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.xack(key, group, ids)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xackdel(key: String, group: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.xackdel(key, group, idsIds, keepref: keepref, delref: delref, acked: acked)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xadd(key: String, fields: Array<(String, String)>, nomkstream!: Bool = false, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false, idmpautoPid!: ?String = None, idmpPid!: ?String = None, idmpIid!: ?String = None, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, threshold!: ?String = None, limitCount!: ?Int64 = None, autoId!: Bool = false, id!: ?String = None): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.xadd(key, fields, nomkstream: nomkstream, keepref: keepref, delref: delref, acked: acked, idmpautoPid: idmpautoPid, idmpPid: idmpPid, idmpIid: idmpIid, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, threshold: threshold, limitCount: limitCount, autoId: autoId, id: id)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xautoclaim(key: String, group: String, consumer: String, minIdleTime: Int64, start: String, count!: ?Int64 = None, justid!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xautoclaim(key, group, consumer, minIdleTime, start, count: count, justid: justid)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xcfgset(key: String, idmpDuration!: ?Int64 = None, idmpMaxsize!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.xcfgset(key, idmpDuration: idmpDuration, idmpMaxsize: idmpMaxsize)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xclaim(key: String, group: String, consumer: String, minIdleTime: Int64, ids: Array<String>, idleMs!: ?Int64 = None, timeUnixTimeMilliseconds!: ?Int64 = None, retrycountCount!: ?Int64 = None, force!: Bool = false, justid!: Bool = false, lastid!: ?String = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xclaim(key, group, consumer, minIdleTime, ids, idleMs: idleMs, timeUnixTimeMilliseconds: timeUnixTimeMilliseconds, retrycountCount: retrycountCount, force: force, justid: justid, lastid: lastid)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xdel(key: String, ids: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.xdel(key, ids)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xdelex(key: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.xdelex(key, idsIds, keepref: keepref, delref: delref, acked: acked)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xgroup(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xgroup(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xgroupCreate(key: String, group: String, id!: ?String = None, newId!: Bool = false, mkstream!: Bool = false, entriesread!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.xgroupCreate(key, group, id: id, newId: newId, mkstream: mkstream, entriesread: entriesread)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.xgroupCreateconsumer(key, group, consumer)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xgroupDelconsumer(key: String, group: String, consumer: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.xgroupDelconsumer(key, group, consumer)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xgroupDestroy(key: String, group: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.xgroupDestroy(key, group)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xgroupHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.xgroupHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xgroupSetid(key: String, group: String, id!: ?String = None, newId!: Bool = false, entriesread!: ?Int64 = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.xgroupSetid(key, group, id: id, newId: newId, entriesread: entriesread)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xidmprecord(key: String, pid: String, iid: String, streamId: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.xidmprecord(key, pid, iid, streamId)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xinfo(args: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xinfo(args)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xinfoConsumers(key: String, group: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xinfoConsumers(key, group)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xinfoGroups(key: String): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xinfoGroups(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xinfoHelp(): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.xinfoHelp()
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xinfoStream(key: String, full!: Bool = false, count!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xinfoStream(key, full: full, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xlen(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.xlen(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xnack(key: String, group: String, idsIds: Array<String>, silent!: Bool = false, fail!: Bool = false, fatal!: Bool = false, retrycountCount!: ?Int64 = None, force!: Bool = false): ArrayList<Int64> {
        let (__node, __client) = borrow()
        try {
            let r = __client.xnack(key, group, idsIds, silent: silent, fail: fail, fatal: fatal, retrycountCount: retrycountCount, force: force)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xpending(key: String, group: String, idleMinIdleTime!: ?Int64 = None, start!: ?String = None, end!: ?String = None, count!: ?Int64 = None, consumer!: ?String = None): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.xpending(key, group, idleMinIdleTime: idleMinIdleTime, start: start, end: end, count: count, consumer: consumer)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        let (__node, __client) = borrow()
        try {
            let r = __client.xrange(key, start, end, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xread(streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xread(streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xreadgroup(group: String, groupConsumer: String, streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None, claimMinIdleTime!: ?Int64 = None, noack!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.xreadgroup(group, groupConsumer, streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds, claimMinIdleTime: claimMinIdleTime, noack: noack)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xrevrange(key: String, end: String, start: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        let (__node, __client) = borrow()
        try {
            let r = __client.xrevrange(key, end, start, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xsetid(key: String, lastId: String, entriesAdded!: ?Int64 = None, maxDeletedId!: ?String = None): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.xsetid(key, lastId, entriesAdded: entriesAdded, maxDeletedId: maxDeletedId)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func xtrim(key: String, threshold: String, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, limitCount!: ?Int64 = None, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.xtrim(key, threshold, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, limitCount: limitCount, keepref: keepref, delref: delref, acked: acked)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zadd(key: String, scores: Array<(Float64, String)>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false, change!: Bool = false, increment!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zadd(key, scores, nx: nx, xx: xx, gt: gt, lt: lt, change: change, increment: increment)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zcard(key: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zcard(key)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zcount(key: String, min: Float64, max: Float64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zcount(key, min, max)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zdiff(keys: Array<String>, withscores!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zdiff(keys, withscores: withscores)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zdiffstore(destination: String, keys: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zdiffstore(destination, keys)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zincrby(key: String, increment: Int64, member: String): Float64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zincrby(key, increment, member)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zinter(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zinter(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zintercard(keys, limit: limit)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zinterstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zinterstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zlexcount(key: String, min: String, max: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zlexcount(key, min, max)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zmove(source: String, destination: String, min!: Bool = false, max!: Bool = false, byscore!: Bool = false, scoreMin!: ?Float64 = None, scoreMax!: ?Float64 = None, count!: ?Int64 = None): ?String {
        let (__node, __client) = borrow()
        try {
            let r = __client.zmove(source, destination, min: min, max: max, byscore: byscore, scoreMin: scoreMin, scoreMax: scoreMax, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zmovemember(source: String, destination: String, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false): ArrayList<?String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zmovemember(source, destination, membersMembers, nx: nx, xx: xx)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zmpop(keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.zmpop(keys, min: min, max: max, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zmscore(key: String, members: Array<String>): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.zmscore(key, members)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zpopmax(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zpopmax(key, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zpopmin(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zpopmin(key, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrandmember(key: String, count!: ?Int64 = None, withscores!: Bool = false): PendingReply {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrandmember(key, count: count, withscores: withscores)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrange(key: String, start: String, stop: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, withscores!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrange(key, start, stop, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount, withscores: withscores)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrangebylex(key: String, min: String, max: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrangebylex(key, min, max, limitOffset: limitOffset, limitCount: limitCount)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrangebyscore(key: String, min: Float64, max: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrangebyscore(key, min, max, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrangestore(dst: String, src: String, min: String, max: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrangestore(dst, src, min, max, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrank(key: String, member: String, withscore!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrank(key, member, withscore: withscore)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrem(key: String, members: Array<String>): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrem(key, members)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zremrangebylex(key: String, min: String, max: String): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zremrangebylex(key, min, max)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zremrangebyrank(key, start, stop)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zremrangebyscore(key: String, min: Float64, max: Float64): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zremrangebyscore(key, min, max)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrevrange(key: String, start: Int64, stop: Int64, withscores!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrevrange(key, start, stop, withscores: withscores)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrevrangebylex(key: String, max: String, min: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrevrangebylex(key, max, min, limitOffset: limitOffset, limitCount: limitCount)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrevrangebyscore(key: String, max: Float64, min: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrevrangebyscore(key, max, min, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zrevrank(key: String, member: String, withscore!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zrevrank(key, member, withscore: withscore)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, Float64)>) {
        let (__node, __client) = borrow()
        try {
            let r = __client.zscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zscore(key: String, member: String): Float64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zscore(key, member)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zunion(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.zunion(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func zunionstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let (__node, __client) = borrow()
        try {
            let r = __client.zunionstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftConfigGetLegacy(option: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftConfigGetLegacy(option)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftConfigHelpLegacy(option: String): HashMap<String, String> {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftConfigHelpLegacy(option)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

    public func ftConfigSetLegacy(option: String, value: String): Bool {
        let (__node, __client) = borrow()
        try {
            let r = __client.ftConfigSetLegacy(option, value)
            release(__node, __client)
            return r
        } catch (e: Exception) {
            releaseAfterFailure(__node, __client)
            throw e
        }
    }

}
