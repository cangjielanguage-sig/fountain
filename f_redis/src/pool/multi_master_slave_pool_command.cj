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
import fountain::f_redis.ring.externalKeyOfPattern

extend MultiMasterSlavePool <: Command {
    /** 有键命令：按 key 哈希定位到分片后执行；分片在借出前快照一次，归还不再查表。 */
    private func doExecuteKeyed<T>(key: String, body: (SingleClient) -> T): T {
        return doExecuteOn(peerOf(key), body)
    }

    private func doExecuteOn<T>(peer: String, body: (SingleClient) -> T): T {
        let __mp = shardOf(peer)
        let (__node, __client) = __mp.borrow()
        var ok = false
        try {
            let r = body(__client)
            ok = true
            return r
        } finally {
            if (ok) {
                try { __mp.release(__node, __client) } catch (e: Exception) { __client.close() }
            } else {
                try { __mp.releaseAfterFailure(__node, __client) } catch (e: Exception) { __client.close() }
            }
        }
        throw RedisErrorException("unreachable")
    }

    private func doExecuteReadOn<T>(peer: String, key: ?String, body: (SingleClient) -> T): T {
        return shardOf(peer).doExecuteRead(key, body)
    }

    private func doExecuteReadKeysOn<T>(peer: String, keys: Array<String>, body: (SingleClient) -> T): T {
        return shardOf(peer).doExecuteReadKeys(keys, body)
    }

    private func doExecuteBlockingKeyed<T>(key: String, body: (SingleClient) -> T): T {
        return doExecuteBlockingOn(peerOf(key), body)
    }

    private func doExecuteBlockingOn<T>(peer: String, body: (SingleClient) -> T): T {
        let __mp = shardOf(peer)
        let (node, client) = __mp.borrowBlocking()
        var ok = false
        try {
            let r = body(client)
            ok = true
            return r
        } finally {
            try {
                if (ok) { __mp.releaseBlocking(node, client) } else { __mp.releaseBlockingAfterFailure(node, client) }
            } catch (e: Exception) {
                client.close()
            }
        }
        throw RedisErrorException("unreachable")
    }

    public func acl(args: Array<String>): PendingReply {
        throw RedisErrorException("ACL is not supported on a multi-node pool")
    }

    public func aclCat(category!: ?String = None): ArrayList<String> {
        throw RedisErrorException("ACL CAT is not supported on a multi-node pool")
    }

    public func aclDeluser(usernames: Array<String>): Int64 {
        throw RedisErrorException("ACL DELUSER is not supported on a multi-node pool")
    }

    public func aclDryrun(username: String, command: String, args!: Array<String> = []): String {
        throw RedisErrorException("ACL DRYRUN is not supported on a multi-node pool")
    }

    public func aclGenpass(bits!: ?Int64 = None): String {
        throw RedisErrorException("ACL GENPASS is not supported on a multi-node pool")
    }

    public func aclGetuser(username: String): ?AclUser {
        throw RedisErrorException("ACL GETUSER is not supported on a multi-node pool")
    }

    public func aclHelp(): ArrayList<String> {
        throw RedisErrorException("ACL HELP is not supported on a multi-node pool")
    }

    public func aclList(): ArrayList<String> {
        throw RedisErrorException("ACL LIST is not supported on a multi-node pool")
    }

    public func aclLoad(): Bool {
        throw RedisErrorException("ACL LOAD is not supported on a multi-node pool")
    }

    public func aclLog(count!: ?Int64 = None, reset!: Bool = false): ArrayList<HashMap<String, String>> {
        throw RedisErrorException("ACL LOG is not supported on a multi-node pool")
    }

    public func aclSave(): Bool {
        throw RedisErrorException("ACL SAVE is not supported on a multi-node pool")
    }

    public func aclSetuser(username: String, rules!: Array<String> = []): Bool {
        throw RedisErrorException("ACL SETUSER is not supported on a multi-node pool")
    }

    public func aclUsers(): ArrayList<String> {
        throw RedisErrorException("ACL USERS is not supported on a multi-node pool")
    }

    public func aclWhoami(): String {
        throw RedisErrorException("ACL WHOAMI is not supported on a multi-node pool")
    }

    public func append(key: String, value: String): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.append(key, value) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func arcount(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.arcount(key) })
    }

    public func ardel(key: String, indexs: Array<Int64>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.ardel(key, indexs) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.ardelrange(key, starts) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func arget(key: String, index: Int64): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.arget(key, index) })
    }

    public func argetrange(key: String, start: Int64, end: Int64): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.argetrange(key, start, end) })
    }

    public func argrep(key: String, start: String, end: String, exactString!: ?String = None, matchCmdString!: ?String = None, globPattern!: ?String = None, rePattern!: ?String = None, and!: Bool = false, or!: Bool = false, limit!: ?Int64 = None, withvalues!: Bool = false, nocase!: Bool = false): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.argrep(key, start, end, exactString: exactString, matchCmdString: matchCmdString, globPattern: globPattern, rePattern: rePattern, and: and, or: or, limit: limit, withvalues: withvalues, nocase: nocase) })
    }

    public func arinfo(key: String, full!: Bool = false): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.arinfo(key, full: full) })
    }

    public func arinsert(key: String, values: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.arinsert(key, values) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func arlastitems(key: String, count: Int64, rev!: Bool = false): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.arlastitems(key, count, rev: rev) })
    }

    public func arlen(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.arlen(key) })
    }

    public func armget(key: String, indexs: Array<Int64>): ArrayList<?String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.armget(key, indexs) })
    }

    public func armset(key: String, indexs: Array<(Int64, String)>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.armset(key, indexs) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func arnext(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.arnext(key) })
    }

    public func arop(key: String, start: Int64, end: Int64, sum!: Bool = false, min!: Bool = false, max!: Bool = false, and!: Bool = false, or!: Bool = false, xor!: Bool = false, matchCmdValue!: ?String = None, used!: Bool = false): PendingReply {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.arop(key, start, end, sum: sum, min: min, max: max, and: and, or: or, xor: xor, matchCmdValue: matchCmdValue, used: used) })
    }

    public func arring(key: String, size: Int64, values: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.arring(key, size, values) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func arscan(key: String, start: Int64, end: Int64, limit!: ?Int64 = None): (Int64, ArrayList<String>) {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.arscan(key, start, end, limit: limit) })
    }

    public func arseek(key: String, index: Int64): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.arseek(key, index) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func arset(key: String, index: Int64, values: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.arset(key, index, values) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func asking(): Bool {
        throw RedisErrorException("ASKING is a connection-stateful command and cannot run on a shared pool")
    }

    public func auth(password: String, username!: ?String = None): Bool {
        throw RedisErrorException("AUTH is a connection-stateful command and cannot run on a shared pool")
    }

    public func backup(args: Array<String>): PendingReply {
        throw RedisErrorException("BACKUP is not supported on a multi-node pool")
    }

    public func backupAbort(): Bool {
        throw RedisErrorException("BACKUP ABORT is not supported on a multi-node pool")
    }

    public func backupCleanup(): Bool {
        throw RedisErrorException("BACKUP CLEANUP is not supported on a multi-node pool")
    }

    public func backupHelp(): ArrayList<String> {
        throw RedisErrorException("BACKUP HELP is not supported on a multi-node pool")
    }

    public func backupList(): PendingReply {
        throw RedisErrorException("BACKUP LIST is not supported on a multi-node pool")
    }

    public func backupSeal(): Bool {
        throw RedisErrorException("BACKUP SEAL is not supported on a multi-node pool")
    }

    public func backupStart(): Bool {
        throw RedisErrorException("BACKUP START is not supported on a multi-node pool")
    }

    public func backupStatus(): PendingReply {
        throw RedisErrorException("BACKUP STATUS is not supported on a multi-node pool")
    }

    public func bfAdd(key: String, item: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bfAdd(key, item) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func bfCard(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bfCard(key) })
    }

    public func bfDebug(key: String): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bfDebug(key) })
    }

    public func bfExists(key: String, item: String): Bool {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bfExists(key, item) })
    }

    public func bfInfo(key: String, capacityCapcaity!: Bool = false, size!: Bool = false, filters!: Bool = false, items!: Bool = false, expansion!: Bool = false): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bfInfo(key, capacityCapcaity: capacityCapcaity, size: size, filters: filters, items: items, expansion: expansion) })
    }

    public func bfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, error!: ?Float64 = None, expansion!: ?Int64 = None, nocreate!: Bool = false, nonscaling!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bfInsert(key, items2, capacity: capacity, error: error, expansion: expansion, nocreate: nocreate, nonscaling: nonscaling, items: items) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func bfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bfLoadchunk(key, iterator, data) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func bfMadd(key: String, items: Array<String>): ArrayList<Bool> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bfMadd(key, items) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func bfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bfMexists(key, items) })
    }

    public func bfReserve(key: String, errorRate: Float64, capacity: Int64, expansion!: ?Int64 = None, nonscaling!: Bool = false): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bfReserve(key, errorRate, capacity, expansion: expansion, nonscaling: nonscaling) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bfScandump(key, iterator) })
    }

    public func bgrewriteaof(): Bool {
        throw RedisErrorException("BGREWRITEAOF is not supported on a multi-node pool")
    }

    public func bgsave(schedule!: Bool = false): Bool {
        throw RedisErrorException("BGSAVE is not supported on a multi-node pool")
    }

    public func bitconvert(key: String): PendingReply {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bitconvert(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func bitcount(key: String, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit!: Bool = false): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bitcount(key, start: start, end: end, byte: byte, bit: bit) })
    }

    public func bitfield(key: String, getEncoding!: ?String = None, getOffset!: ?Int64 = None, wrap!: Bool = false, sat!: Bool = false, fail!: Bool = false, setEncoding!: ?String = None, setOffset!: ?Int64 = None, setValue!: ?Int64 = None, incrbyEncoding!: ?String = None, incrbyOffset!: ?Int64 = None, incrbyIncrement!: ?Int64 = None): ArrayList<?Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bitfield(key, getEncoding: getEncoding, getOffset: getOffset, wrap: wrap, sat: sat, fail: fail, setEncoding: setEncoding, setOffset: setOffset, setValue: setValue, incrbyEncoding: incrbyEncoding, incrbyOffset: incrbyOffset, incrbyIncrement: incrbyIncrement) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func bitfieldRo(key: String, encodings!: Array<(String, Int64)> = []): ArrayList<?Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bitfieldRo(key, encodings: encodings) })
    }

    public func bitop(destkey: String, keys: Array<String>, and!: Bool = false, or!: Bool = false, xor!: Bool = false, not!: Bool = false, diff!: Bool = false, diff1!: Bool = false, andor!: Bool = false, one!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destkey)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bitop(destkey, keys, and: and, or: or, xor: xor, not: not, diff: diff, diff1: diff1, andor: andor, one: one) })
        markWriteKeyOn(__peer, destkey)
        return __r
    }

    public func bitpos(key: String, bit: Int64, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit2!: Bool = false): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bitpos(key, bit, start: start, end: end, byte: byte, bit2: bit2) })
    }

    public func bitrangeintarray(key: String, start: Int64, end: Int64, byte!: Bool = false, bit!: Bool = false, limitCount!: ?Int64 = None, zeros!: Bool = false): PendingReply {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.bitrangeintarray(key, start, end, byte: byte, bit: bit, limitCount: limitCount, zeros: zeros) })
    }

    public func bitroarop(op: String, destkey: String, keys: Array<String>): PendingReply {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destkey)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bitroarop(op, destkey, keys) })
        markWriteKeyOn(__peer, destkey)
        return __r
    }

    public func bless(args: Array<String>): PendingReply {
        throw RedisErrorException("BLESS is not supported on a multi-node pool")
    }

    public func blessClear(key: String, noEvict!: Bool = false): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.blessClear(key, noEvict: noEvict) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func blessGet(key: String): String {
        let __peer = peerOf(key)
        return doExecuteOn(__peer, { c: SingleClient => c.blessGet(key) })
    }

    public func blessScan(cursor: Int64, noEvict!: Bool = false, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        throw RedisErrorException("BLESS SCAN is not supported on a multi-node pool")
    }

    public func blessSet(key: String, noEvict!: Bool = false): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.blessSet(key, noEvict: noEvict) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func blmove(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.blmove(source, destination, timeout, left: left, right: right, left2: left2, right2: right2) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func blmovem(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.blmovem(source, destination, timeout, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func blmpop(timeout: Duration, keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.blmpop(timeout, keys, left: left, right: right, count: count) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func blpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.blpop(keys, timeout) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func brpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.brpop(keys, timeout) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func brpoplpush(source: String, destination: String, timeout: Duration): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.brpoplpush(source, destination, timeout) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func bzmove(source: String, destination: String, timeout: Duration, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.bzmove(source, destination, timeout, min: min, max: max, count: count) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func bzmpop(timeout: Duration, keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.bzmpop(timeout, keys, min: min, max: max, count: count) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.bzpopmax(keys, timeout) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.bzpopmin(keys, timeout) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func cfAdd(key: String, item: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cfAdd(key, item) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cfAddnx(key: String, item: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cfAddnx(key, item) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cfCompact(key: String): Bool {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cfCompact(key) })
    }

    public func cfCount(key: String, item: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cfCount(key, item) })
    }

    public func cfDebug(key: String): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cfDebug(key) })
    }

    public func cfDel(key: String, item: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cfDel(key, item) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cfExists(key: String, item: String): Bool {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cfExists(key, item) })
    }

    public func cfInfo(key: String): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cfInfo(key) })
    }

    public func cfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cfInsert(key, items2, capacity: capacity, nocreate: nocreate, items: items) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cfInsertnx(key: String, items2: Array<String>, capacity!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cfInsertnx(key, items2, capacity: capacity, nocreate: nocreate, items: items) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cfLoadchunk(key, iterator, data) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cfMexists(key, items) })
    }

    public func cfReserve(key: String, capacity: Int64, bucketsize!: ?Int64 = None, maxiterations!: ?Int64 = None, expansion!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cfReserve(key, capacity, bucketsize: bucketsize, maxiterations: maxiterations, expansion: expansion) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cfScandump(key, iterator) })
    }

    public func client(args: Array<String>): PendingReply {
        throw RedisErrorException("CLIENT is not supported on a multi-node pool")
    }

    public func clientCaching(yes!: Bool = false, no!: Bool = false): Bool {
        throw RedisErrorException("CLIENT CACHING is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientGetname(): ?String {
        throw RedisErrorException("CLIENT GETNAME is not supported on a multi-node pool")
    }

    public func clientGetredir(): Int64 {
        throw RedisErrorException("CLIENT GETREDIR is not supported on a multi-node pool")
    }

    public func clientHelp(): ArrayList<String> {
        throw RedisErrorException("CLIENT HELP is not supported on a multi-node pool")
    }

    public func clientId(): Int64 {
        throw RedisErrorException("CLIENT ID is not supported on a multi-node pool")
    }

    public func clientInfo(): String {
        throw RedisErrorException("CLIENT INFO is not supported on a multi-node pool")
    }

    public func clientKill(oldFormat!: ?String = None, idClientId!: ?Int64 = None, normal!: Bool = false, master!: Bool = false, slave!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, username!: ?String = None, addr!: ?String = None, laddr!: ?String = None, yes!: Bool = false, no!: Bool = false, maxage!: ?Int64 = None): Int64 {
        throw RedisErrorException("CLIENT KILL is not supported on a multi-node pool")
    }

    public func clientList(normal!: Bool = false, master!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, idClientIds!: Array<Int64> = []): String {
        throw RedisErrorException("CLIENT LIST is not supported on a multi-node pool")
    }

    public func clientNoEvict(on!: Bool = false, off!: Bool = false): Bool {
        throw RedisErrorException("CLIENT NO-EVICT is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientNoTouch(on!: Bool = false, off!: Bool = false): Bool {
        throw RedisErrorException("CLIENT NO-TOUCH is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientPause(timeout: Duration, write!: Bool = false, all!: Bool = false): Bool {
        throw RedisErrorException("CLIENT PAUSE is not supported on a multi-node pool")
    }

    public func clientReply(on!: Bool = false, off!: Bool = false, skip!: Bool = false): Bool {
        throw RedisErrorException("CLIENT REPLY is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientSetinfo(libname!: ?String = None, libver!: ?String = None): Bool {
        throw RedisErrorException("CLIENT SETINFO is not supported on a multi-node pool")
    }

    public func clientSetname(connectionName: String): Bool {
        throw RedisErrorException("CLIENT SETNAME is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientTracking(on!: Bool = false, off!: Bool = false, redirectClientId!: ?Int64 = None, prefixs!: Array<String> = [], bcast!: Bool = false, optin!: Bool = false, optout!: Bool = false, noloop!: Bool = false): Bool {
        throw RedisErrorException("CLIENT TRACKING is a connection-stateful command and cannot run on a shared pool")
    }

    public func clientTrackinginfo(): HashMap<String, String> {
        throw RedisErrorException("CLIENT TRACKINGINFO is not supported on a multi-node pool")
    }

    public func clientUnblock(clientId: Int64, timeout!: Bool = false, error!: Bool = false): Int64 {
        throw RedisErrorException("CLIENT UNBLOCK is not supported on a multi-node pool")
    }

    public func clientUnpause(): Bool {
        throw RedisErrorException("CLIENT UNPAUSE is not supported on a multi-node pool")
    }

    public func cluster(args: Array<String>): PendingReply {
        throw RedisErrorException("CLUSTER is not supported on a multi-node pool")
    }

    public func clusterAddslots(slots: Array<Int64>): Bool {
        throw RedisErrorException("CLUSTER ADDSLOTS is not supported on a multi-node pool")
    }

    public func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        throw RedisErrorException("CLUSTER ADDSLOTSRANGE is not supported on a multi-node pool")
    }

    public func clusterBumpepoch(): String {
        throw RedisErrorException("CLUSTER BUMPEPOCH is not supported on a multi-node pool")
    }

    public func clusterCountFailureReports(nodeId: String): Int64 {
        throw RedisErrorException("CLUSTER COUNT-FAILURE-REPORTS is not supported on a multi-node pool")
    }

    public func clusterCountkeysinslot(slot: Int64): Int64 {
        throw RedisErrorException("CLUSTER COUNTKEYSINSLOT is not supported on a multi-node pool")
    }

    public func clusterDelslots(slots: Array<Int64>): Bool {
        throw RedisErrorException("CLUSTER DELSLOTS is not supported on a multi-node pool")
    }

    public func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        throw RedisErrorException("CLUSTER DELSLOTSRANGE is not supported on a multi-node pool")
    }

    public func clusterFailover(force!: Bool = false, takeover!: Bool = false): Bool {
        throw RedisErrorException("CLUSTER FAILOVER is not supported on a multi-node pool")
    }

    public func clusterFlushslots(): Bool {
        throw RedisErrorException("CLUSTER FLUSHSLOTS is not supported on a multi-node pool")
    }

    public func clusterForget(nodeId: String): Bool {
        throw RedisErrorException("CLUSTER FORGET is not supported on a multi-node pool")
    }

    public func clusterGetkeysinslot(slot: Int64, count: Int64): ArrayList<String> {
        throw RedisErrorException("CLUSTER GETKEYSINSLOT is not supported on a multi-node pool")
    }

    public func clusterHelp(): ArrayList<String> {
        throw RedisErrorException("CLUSTER HELP is not supported on a multi-node pool")
    }

    public func clusterInfo(): String {
        throw RedisErrorException("CLUSTER INFO is not supported on a multi-node pool")
    }

    public func clusterKeyslot(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteOn(__peer, { c: SingleClient => c.clusterKeyslot(key) })
    }

    public func clusterLinks(): PendingReply {
        throw RedisErrorException("CLUSTER LINKS is not supported on a multi-node pool")
    }

    public func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64 = None): Bool {
        throw RedisErrorException("CLUSTER MEET is not supported on a multi-node pool")
    }

    public func clusterMigration(startSlots!: Array<(Int64, Int64)> = [], idTaskId!: ?String = None, all!: Bool = false, idTaskId2!: ?String = None, all2!: Bool = false): PendingReply {
        throw RedisErrorException("CLUSTER MIGRATION is not supported on a multi-node pool")
    }

    public func clusterMyid(): String {
        throw RedisErrorException("CLUSTER MYID is not supported on a multi-node pool")
    }

    public func clusterMyshardid(): String {
        throw RedisErrorException("CLUSTER MYSHARDID is not supported on a multi-node pool")
    }

    public func clusterNodes(): String {
        throw RedisErrorException("CLUSTER NODES is not supported on a multi-node pool")
    }

    public func clusterReplicas(nodeId: String): ArrayList<ClusterNode> {
        throw RedisErrorException("CLUSTER REPLICAS is not supported on a multi-node pool")
    }

    public func clusterReplicate(nodeId: String): Bool {
        throw RedisErrorException("CLUSTER REPLICATE is not supported on a multi-node pool")
    }

    public func clusterReset(hard!: Bool = false, soft!: Bool = false): Bool {
        throw RedisErrorException("CLUSTER RESET is not supported on a multi-node pool")
    }

    public func clusterSaveconfig(): Bool {
        throw RedisErrorException("CLUSTER SAVECONFIG is not supported on a multi-node pool")
    }

    public func clusterSetConfigEpoch(configEpoch: Int64): Bool {
        throw RedisErrorException("CLUSTER SET-CONFIG-EPOCH is not supported on a multi-node pool")
    }

    public func clusterSetslot(slot: Int64, importing!: ?String = None, migrating!: ?String = None, node!: ?String = None, stable!: Bool = false): Bool {
        throw RedisErrorException("CLUSTER SETSLOT is not supported on a multi-node pool")
    }

    public func clusterShards(): PendingReply {
        throw RedisErrorException("CLUSTER SHARDS is not supported on a multi-node pool")
    }

    public func clusterSlaves(nodeId: String): ArrayList<ClusterNode> {
        throw RedisErrorException("CLUSTER SLAVES is not supported on a multi-node pool")
    }

    public func clusterSlotStats(slotsrangeStartSlot!: ?Int64 = None, slotsrangeEndSlot!: ?Int64 = None, orderbyMetric!: ?String = None, orderbyLimit!: ?Int64 = None, orderbyAsc!: Bool = false, orderbyDesc!: Bool = false): PendingReply {
        throw RedisErrorException("CLUSTER SLOT-STATS is not supported on a multi-node pool")
    }

    public func clusterSlots(): ArrayList<ClusterSlot> {
        throw RedisErrorException("CLUSTER SLOTS is not supported on a multi-node pool")
    }

    public func clusterSyncslots(syncTaskId!: ?String = None, syncStartSlots!: Array<(Int64, Int64)> = [], rdbchannelTaskId!: ?String = None, snapshotEof!: Bool = false, streamEof!: Bool = false, ackState!: ?String = None, ackOffset!: ?Int64 = None, failError!: ?String = None, confOptions!: Array<String> = [], confValues!: Array<String> = []): Bool {
        throw RedisErrorException("CLUSTER SYNCSLOTS is not supported on a multi-node pool")
    }

    public func cmsIncrby(key: String, items: Array<(String, Int64)>): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cmsIncrby(key, items) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cmsInfo(key: String): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cmsInfo(key) })
    }

    public func cmsInitbydim(key: String, width: Int64, depth: Int64, cellSizeSize!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cmsInitbydim(key, width, depth, cellSizeSize: cellSizeSize) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cmsInitbyprob(key: String, error: Float64, probability: Float64, cellSizeSize!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cmsInitbyprob(key, error, probability, cellSizeSize: cellSizeSize) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cmsMerge(key: String, sources: Array<String>, weightsWeights!: Array<Float64> = []): Bool {
        let __allKeys = ArrayList<String>()
        for (__k in sources) { __allKeys.add(__k) }
        __allKeys.add(key)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.cmsMerge(key, sources, weightsWeights: weightsWeights) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func cmsQuery(key: String, items: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.cmsQuery(key, items) })
    }

    public func command(args: Array<String>): PendingReply {
        throw RedisErrorException("COMMAND is not supported on a multi-node pool")
    }

    public func commandCount(): Int64 {
        throw RedisErrorException("COMMAND COUNT is not supported on a multi-node pool")
    }

    public func commandDocs(commandNames!: Array<String> = []): PendingReply {
        throw RedisErrorException("COMMAND DOCS is not supported on a multi-node pool")
    }

    public func commandGetkeys(command: String, args!: Array<String> = []): ArrayList<String> {
        throw RedisErrorException("COMMAND GETKEYS is not supported on a multi-node pool")
    }

    public func commandGetkeysandflags(command: String, args!: Array<String> = []): PendingReply {
        throw RedisErrorException("COMMAND GETKEYSANDFLAGS is not supported on a multi-node pool")
    }

    public func commandHelp(): ArrayList<String> {
        throw RedisErrorException("COMMAND HELP is not supported on a multi-node pool")
    }

    public func commandInfo(commandNames!: Array<String> = []): PendingReply {
        throw RedisErrorException("COMMAND INFO is not supported on a multi-node pool")
    }

    public func commandList(moduleName!: ?String = None, aclcatCategory!: ?String = None, pattern!: ?String = None): ArrayList<String> {
        throw RedisErrorException("COMMAND LIST is not supported on a multi-node pool")
    }

    public func config(args: Array<String>): PendingReply {
        throw RedisErrorException("CONFIG is not supported on a multi-node pool")
    }

    public func configGet(parameters: Array<String>): HashMap<String, String> {
        throw RedisErrorException("CONFIG GET is not supported on a multi-node pool")
    }

    public func configHelp(): ArrayList<String> {
        throw RedisErrorException("CONFIG HELP is not supported on a multi-node pool")
    }

    public func configResetstat(): Bool {
        throw RedisErrorException("CONFIG RESETSTAT is not supported on a multi-node pool")
    }

    public func configRewrite(): Bool {
        throw RedisErrorException("CONFIG REWRITE is not supported on a multi-node pool")
    }

    public func configSet(parameters: Array<(String, String)>): Bool {
        throw RedisErrorException("CONFIG SET is not supported on a multi-node pool")
    }

    public func copy(source: String, destination: String, dbDestinationDb!: ?Int64 = None, replace!: Bool = false): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.copy(source, destination, dbDestinationDb: dbDestinationDb, replace: replace) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func debug(args: Array<String>): PendingReply {
        throw RedisErrorException("DEBUG is not supported on a multi-node pool")
    }

    public func decr(key: String): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.decr(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func decrby(key: String, decrement: Int64): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.decrby(key, decrement) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func del(keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.del(keys) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func delex(key: String, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.delex(key, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func digest(key: String): String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.digest(key) })
    }

    public func discard(): Bool {
        throw RedisErrorException("DISCARD is a connection-stateful command and cannot run on a shared pool")
    }

    public func dump(key: String): String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.dump(key) })
    }

    public func echo(message: String): String {
        throw RedisErrorException("ECHO is not supported on a multi-node pool")
    }

    public func eval(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteOn(__peer, { c: SingleClient => c.eval(script, keys: keys, args: args) })
    }

    public func evalsha(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteOn(__peer, { c: SingleClient => c.evalsha(sha1, keys: keys, args: args) })
    }

    public func evalshaRo(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.evalshaRo(sha1, keys: keys, args: args) })
    }

    public func evalRo(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.evalRo(script, keys: keys, args: args) })
    }

    public func exec(): PendingReply {
        throw RedisErrorException("EXEC is a connection-stateful command and cannot run on a shared pool")
    }

    public func exists(keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.exists(keys) })
    }

    public func expire(key: String, seconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.expire(key, seconds, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func expireat(key: String, unixTimeSeconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.expireat(key, unixTimeSeconds, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func expiretime(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.expiretime(key) })
    }

    public func failover(toHost!: ?String = None, toPort!: ?Int64 = None, toForce!: Bool = false, abort!: Bool = false, timeoutMilliseconds!: ?Int64 = None): Bool {
        throw RedisErrorException("FAILOVER is not supported on a multi-node pool")
    }

    public func fcall(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteOn(__peer, { c: SingleClient => c.fcall(function, keys: keys, args: args) })
    }

    public func fcallRo(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.fcallRo(function, keys: keys, args: args) })
    }

    public func flushdb(async!: Bool = false, sync!: Bool = false): Bool {
        throw RedisErrorException("FLUSHDB is not supported on a multi-node pool")
    }

    public func ftAggregate(index: String, query: String, verbatim!: Bool = false, counts!: Array<(String, String)> = [], timeout!: ?Duration = None, loadall!: Bool = false, groupbyNargs!: ?Int64 = None, propertys!: Array<String> = [], reduceCount!: Bool = false, reduceCountDistinct!: Bool = false, reduceCountDistinctish!: Bool = false, reduceSum!: Bool = false, reduceMin!: Bool = false, reduceMax!: Bool = false, reduceAvg!: Bool = false, reduceStddev!: Bool = false, reduceQuantile!: Bool = false, reduceTolist!: Bool = false, reduceFirstValue!: Bool = false, reduceRandomSample!: Bool = false, reduceNargs!: ?Int64 = None, reduceArgs!: Array<String> = [], collectNargs!: ?Int64 = None, fieldsFields!: Array<String> = [], collectFieldsall!: Bool = false, sortbyNargs!: ?Int64 = None, sortbyField!: ?String = None, sortbyAsc!: Bool = false, sortbyDesc!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, collectDistinct!: Bool = false, reduceAsCmdName!: ?String = None, sortbyNargs2!: ?Int64 = None, property!: ?String = None, asc!: Bool = false, desc!: Bool = false, maxNum!: ?Int64 = None, asCmdName!: ?String = None, limitOffset2!: ?Int64 = None, limitNum!: ?Int64 = None, filter!: ?String = None, withcursorCountReadSize!: ?Int64 = None, withcursorMaxidleIdleTime!: ?Int64 = None, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], dialect!: ?Int64 = None): ArrayList<HashMap<String, String>> {
        throw RedisErrorException("FT.AGGREGATE is not supported on a multi-node pool")
    }

    public func ftAliasadd(alias: String, index: String): Bool {
        throw RedisErrorException("FT.ALIASADD is not supported on a multi-node pool")
    }

    public func ftAliasdel(alias: String): Bool {
        throw RedisErrorException("FT.ALIASDEL is not supported on a multi-node pool")
    }

    public func ftAliaslist(index: String): ArrayList<String> {
        throw RedisErrorException("FT.ALIASLIST is not supported on a multi-node pool")
    }

    public func ftAliasupdate(alias: String, index: String): Bool {
        throw RedisErrorException("FT.ALIASUPDATE is not supported on a multi-node pool")
    }

    public func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        throw RedisErrorException("FT.ALTER is not supported on a multi-node pool")
    }

    public func ftConfigGet(option: String): HashMap<String, String> {
        throw RedisErrorException("FT.CONFIG GET is not supported on a multi-node pool")
    }

    public func ftConfigHelp(option: String): HashMap<String, String> {
        throw RedisErrorException("FT.CONFIG HELP is not supported on a multi-node pool")
    }

    public func ftConfigSet(option: String, value: String): Bool {
        throw RedisErrorException("FT.CONFIG SET is not supported on a multi-node pool")
    }

    public func ftCreate(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, indexempty!: Bool = false, indexmissing!: Bool = false, sortableUNF!: Bool = false, noindex!: Bool = false): Bool {
        throw RedisErrorException("FT.CREATE is not supported on a multi-node pool")
    }

    public func ftCursorDel(index: String, cursorId: Int64): Int64 {
        throw RedisErrorException("FT.CURSOR DEL is not supported on a multi-node pool")
    }

    public func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64 = None): PendingReply {
        throw RedisErrorException("FT.CURSOR READ is not supported on a multi-node pool")
    }

    public func ftDictadd(dict: String, terms: Array<String>): Int64 {
        throw RedisErrorException("FT.DICTADD is not supported on a multi-node pool")
    }

    public func ftDictdel(dict: String, terms: Array<String>): Int64 {
        throw RedisErrorException("FT.DICTDEL is not supported on a multi-node pool")
    }

    public func ftDictdump(dict: String): ArrayList<String> {
        throw RedisErrorException("FT.DICTDUMP is not supported on a multi-node pool")
    }

    public func ftDropindex(index: String, ddDeleteDocs!: Bool = false): Bool {
        throw RedisErrorException("FT.DROPINDEX is not supported on a multi-node pool")
    }

    public func ftExplain(index: String, query: String, dialect!: ?Int64 = None): String {
        throw RedisErrorException("FT.EXPLAIN is not supported on a multi-node pool")
    }

    public func ftExplaincli(index: String, query: String, dialect!: ?Int64 = None): ArrayList<String> {
        throw RedisErrorException("FT.EXPLAINCLI is not supported on a multi-node pool")
    }

    public func ftHybrid(index: String, searchQuery: String, vsimField: String, vsimVector: String, searchScorer!: ?String = None, searchYieldScoreAs!: ?String = None, knnCount!: ?Int64 = None, knnK!: ?Int64 = None, knnEfRuntime!: ?Int64 = None, knnRerank!: ?String = None, knnShardKRatio!: ?Float64 = None, knnYieldScoreAs!: ?String = None, rangeCount!: ?Int64 = None, rangeRadius!: ?Float64 = None, rangeEpsilon!: ?Float64 = None, rangeRerank!: ?String = None, rangeYieldScoreAs!: ?String = None, filterCount!: ?Int64 = None, filterExpression!: ?String = None, filterAdhoc!: Bool = false, batchesBatchSizeValue!: ?Int64 = None, rrfCount!: ?Int64 = None, rrfConstant!: ?Float64 = None, rrfWindow!: ?Int64 = None, linearCount!: ?Int64 = None, linearAlpha!: ?Float64 = None, linearBeta!: ?Float64 = None, linearWindow!: ?Int64 = None, combineYieldScoreAs!: ?String = None, limitOffset!: ?Int64 = None, limitNum!: ?Int64 = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, nosort!: Bool = false, explainscore!: Bool = false, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], timeout!: ?Duration = None, format!: ?String = None, counts!: Array<(String, String)> = [], loadall!: Bool = false, groupbyPropertys!: Array<String> = [], reduceCount!: Bool = false, reduceCountDistinct!: Bool = false, reduceCountDistinctish!: Bool = false, reduceSum!: Bool = false, reduceMin!: Bool = false, reduceMax!: Bool = false, reduceAvg!: Bool = false, reduceStddev!: Bool = false, reduceQuantile!: Bool = false, reduceTolist!: Bool = false, reduceFirstValue!: Bool = false, reduceRandomSample!: Bool = false, reduceNargs!: ?Int64 = None, reduceArgs!: Array<String> = [], collectNargs!: ?Int64 = None, fieldsFields!: Array<String> = [], collectFieldsall!: Bool = false, sortbyNargs!: ?Int64 = None, sortbyField!: ?String = None, sortbyAsc!: Bool = false, sortbyDesc!: Bool = false, limitOffset2!: ?Int64 = None, limitCount!: ?Int64 = None, collectDistinct!: Bool = false, reduceAsCmdName!: ?String = None, asCmdName!: ?String = None, filter!: ?String = None): PendingReply {
        throw RedisErrorException("FT.HYBRID is not supported on a multi-node pool")
    }

    public func ftInfo(index: String): HashMap<String, String> {
        throw RedisErrorException("FT.INFO is not supported on a multi-node pool")
    }

    public func ftProfile(index: String, query: String, search!: Bool = false, aggregate!: Bool = false, hybrid!: Bool = false, limited!: Bool = false, queryword!: Bool = false): PendingReply {
        throw RedisErrorException("FT.PROFILE is not supported on a multi-node pool")
    }

    public func ftSearch(index: String, query: String, nocontent!: Bool = false, verbatim!: Bool = false, nostopwords!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, withsortkeys!: Bool = false, filters!: Array<(String, Float64, Float64)> = [], geofilterGeoField!: ?String = None, lon!: ?Float64 = None, lat!: ?Float64 = None, radius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, mi!: Bool = false, ft!: Bool = false, counts!: Array<(String, String)> = [], counts2!: Array<(String, String)> = [], returnCmdCount!: ?String = None, identifiers!: Array<(String, String)> = [], summarizeCounts!: Array<(String, String)> = [], summarizeFragsNum!: ?Int64 = None, summarizeLenFragsize!: ?Int64 = None, summarizeSeparator!: ?String = None, highlightCounts!: Array<(String, String)> = [], tagsOpen!: ?String = None, tagsClose!: ?String = None, slop!: ?Int64 = None, timeout!: ?Duration = None, inorder!: Bool = false, language!: ?String = None, expander!: ?String = None, scorer!: ?String = None, explainscore!: Bool = false, payload!: ?String = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, limitOffset!: ?Int64 = None, limitNum!: ?Int64 = None, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], dialect!: ?Int64 = None): SearchResult {
        throw RedisErrorException("FT.SEARCH is not supported on a multi-node pool")
    }

    public func ftSpellcheck(index: String, query: String, distance!: ?Int64 = None, termsInclude!: Bool = false, termsExclude!: Bool = false, termsDictionary!: ?String = None, terms!: Array<String> = [], dialect!: ?Int64 = None): PendingReply {
        throw RedisErrorException("FT.SPELLCHECK is not supported on a multi-node pool")
    }

    public func ftSugadd(key: String, string: String, score: Float64, incr!: Bool = false, payload!: ?String = None): PendingReply {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.ftSugadd(key, string, score, incr: incr, payload: payload) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func ftSugdel(key: String, string: String): PendingReply {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.ftSugdel(key, string) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func ftSugget(key: String, prefix: String, fuzzy!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, max!: ?Int64 = None): PendingReply {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.ftSugget(key, prefix, fuzzy: fuzzy, withscores: withscores, withpayloads: withpayloads, max: max) })
    }

    public func ftSuglen(key: String): PendingReply {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.ftSuglen(key) })
    }

    public func ftSyndump(index: String): PendingReply {
        throw RedisErrorException("FT.SYNDUMP is not supported on a multi-node pool")
    }

    public func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool = false): Bool {
        throw RedisErrorException("FT.SYNUPDATE is not supported on a multi-node pool")
    }

    public func ftTagvals(index: String, fieldName: String): ArrayList<String> {
        throw RedisErrorException("FT.TAGVALS is not supported on a multi-node pool")
    }

    public func ftAliasaddifnx(alias: String, index: String): Bool {
        throw RedisErrorException("FT._ALIASADDIFNX is not supported on a multi-node pool")
    }

    public func ftAliasdelifx(alias: String): Bool {
        throw RedisErrorException("FT._ALIASDELIFX is not supported on a multi-node pool")
    }

    public func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        throw RedisErrorException("FT._ALTERIFNX is not supported on a multi-node pool")
    }

    public func ftCreateifnx(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, indexempty!: Bool = false, indexmissing!: Bool = false, sortableUNF!: Bool = false, noindex!: Bool = false): Bool {
        throw RedisErrorException("FT._CREATEIFNX is not supported on a multi-node pool")
    }

    public func ftDropindexifx(index: String, ddDeleteDocs!: Bool = false): Bool {
        throw RedisErrorException("FT._DROPINDEXIFX is not supported on a multi-node pool")
    }

    public func ftList(withclusterstate!: Bool = false): ArrayList<String> {
        throw RedisErrorException("FT._LIST is not supported on a multi-node pool")
    }

    public func function(args: Array<String>): PendingReply {
        throw RedisErrorException("FUNCTION is not supported on a multi-node pool")
    }

    public func functionDelete(libraryName: String): Bool {
        throw RedisErrorException("FUNCTION DELETE is not supported on a multi-node pool")
    }

    public func functionDump(): Array<Byte> {
        throw RedisErrorException("FUNCTION DUMP is not supported on a multi-node pool")
    }

    public func functionFlush(async!: Bool = false, sync!: Bool = false): Bool {
        throw RedisErrorException("FUNCTION FLUSH is not supported on a multi-node pool")
    }

    public func functionHelp(): ArrayList<String> {
        throw RedisErrorException("FUNCTION HELP is not supported on a multi-node pool")
    }

    public func functionKill(): Bool {
        throw RedisErrorException("FUNCTION KILL is not supported on a multi-node pool")
    }

    public func functionList(libraryNamePattern!: ?String = None, withcode!: Bool = false): ArrayList<HashMap<String, String>> {
        throw RedisErrorException("FUNCTION LIST is not supported on a multi-node pool")
    }

    public func functionLoad(functionCode: String, replace!: Bool = false): String {
        throw RedisErrorException("FUNCTION LOAD is not supported on a multi-node pool")
    }

    public func functionRestore(serializedValue: String, flush!: Bool = false, append!: Bool = false, replace!: Bool = false): Bool {
        throw RedisErrorException("FUNCTION RESTORE is not supported on a multi-node pool")
    }

    public func functionStats(): HashMap<String, String> {
        throw RedisErrorException("FUNCTION STATS is not supported on a multi-node pool")
    }

    public func geoadd(key: String, datas: Array<(Float64, Float64, String)>, nx!: Bool = false, xx!: Bool = false, change!: Bool = false): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.geoadd(key, datas, nx: nx, xx: xx, change: change) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func geodist(key: String, member1: String, member2: String, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false): ?Float64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.geodist(key, member1, member2, m: m, km: km, ft: ft, mi: mi) })
    }

    public func geohash(key: String, members!: Array<String> = []): ArrayList<?String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.geohash(key, members: members) })
    }

    public func geopos(key: String, members!: Array<String> = []): ArrayList<?(Float64, Float64)> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.geopos(key, members: members) })
    }

    public func georadius(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.georadius(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusbymember(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.georadiusbymember(key, member, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusbymemberRo(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.georadiusbymemberRo(key, member, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusRo(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.georadiusRo(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func geosearch(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.geosearch(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any) })
    }

    public func geosearchstore(destination: String, source: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false, storedist!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        __allKeys.add(destination)
        __allKeys.add(source)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.geosearchstore(destination, source, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any, storedist: storedist) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func get(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.get(key) })
    }

    public func getbit(key: String, offset: Int64): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.getbit(key, offset) })
    }

    public func getdel(key: String): ?String {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.getdel(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func getex(key: String, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ?String {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.getex(key, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func getrange(key: String, start: Int64, end: Int64): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.getrange(key, start, end) })
    }

    public func getset(key: String, value: String): ?String {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.getset(key, value) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hdel(key: String, fields: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hdel(key, fields) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hello(protover!: ?Int64 = None, authUsername!: ?String = None, authPassword!: ?String = None, setnameClientname!: ?String = None): HashMap<String, String> {
        throw RedisErrorException("HELLO is a connection-stateful command and cannot run on a shared pool")
    }

    public func hexists(key: String, field: String): Bool {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hexists(key, field) })
    }

    public func hexpire(key: String, seconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hexpire(key, seconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hexpireat(key: String, unixTimeSeconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hexpireat(key, unixTimeSeconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hexpiretime(key, fieldsFields) })
    }

    public func hget(key: String, field: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hget(key, field) })
    }

    public func hgetall(key: String): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hgetall(key) })
    }

    public func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hgetdel(key, fieldsFields) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hgetex(key: String, fieldsFields: Array<String>, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ArrayList<?String> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hgetex(key, fieldsFields, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func himport(args: Array<String>): PendingReply {
        throw RedisErrorException("HIMPORT is not supported on a multi-node pool")
    }

    public func himportDiscard(fieldsetName: String): PendingReply {
        throw RedisErrorException("HIMPORT DISCARD is not supported on a multi-node pool")
    }

    public func himportDiscardall(): PendingReply {
        throw RedisErrorException("HIMPORT DISCARDALL is not supported on a multi-node pool")
    }

    public func himportPrepare(fieldsetName: String, fields: Array<String>): PendingReply {
        throw RedisErrorException("HIMPORT PREPARE is not supported on a multi-node pool")
    }

    public func himportSet(key: String, fieldsetName: String, values: Array<String>): PendingReply {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.himportSet(key, fieldsetName, values) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hincrby(key: String, field: String, increment: Int64): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hincrby(key, field, increment) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hincrbyfloat(key: String, field: String, increment: Float64): Float64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hincrbyfloat(key, field, increment) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hkeys(key: String): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hkeys(key) })
    }

    public func hlen(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hlen(key) })
    }

    public func hmget(key: String, fields: Array<String>): ArrayList<?String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hmget(key, fields) })
    }

    public func hmset(key: String, fields: Array<(String, String)>): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hmset(key, fields) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hotkeys(args: Array<String>): PendingReply {
        throw RedisErrorException("HOTKEYS is not supported on a multi-node pool")
    }

    public func hotkeysGet(): ArrayList<(String, Int64)> {
        throw RedisErrorException("HOTKEYS GET is not supported on a multi-node pool")
    }

    public func hotkeysHelp(): ArrayList<String> {
        throw RedisErrorException("HOTKEYS HELP is not supported on a multi-node pool")
    }

    public func hotkeysReset(): Bool {
        throw RedisErrorException("HOTKEYS RESET is not supported on a multi-node pool")
    }

    public func hotkeysStart(metricsCount: Int64, metricsCpu!: Bool = false, metricsNet!: Bool = false, countK!: ?Int64 = None, durationSeconds!: ?Int64 = None, sampleRatio!: ?Int64 = None, slotsSlots!: Array<Int64> = []): Bool {
        throw RedisErrorException("HOTKEYS START is not supported on a multi-node pool")
    }

    public func hotkeysStop(): Bool {
        throw RedisErrorException("HOTKEYS STOP is not supported on a multi-node pool")
    }

    public func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hpersist(key, fieldsFields) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hpexpire(key: String, milliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hpexpire(key, milliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hpexpireat(key: String, unixTimeMilliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hpexpireat(key, unixTimeMilliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hpexpiretime(key, fieldsFields) })
    }

    public func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hpttl(key, fieldsFields) })
    }

    public func hrandfield(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hrandfield(key) })
    }

    public func hscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, String)>) {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func hset(key: String, fields: Array<(String, String)>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hset(key, fields) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hsetex(key: String, fields: Array<(String, String)>, fnx!: Bool = false, fxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hsetex(key, fields, fnx: fnx, fxx: fxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hsetnx(key: String, field: String, value: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.hsetnx(key, field, value) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func hstrlen(key: String, field: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hstrlen(key, field) })
    }

    public func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.httl(key, fieldsFields) })
    }

    public func hvals(key: String): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hvals(key) })
    }

    public func incr(key: String): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.incr(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func incrby(key: String, increment: Int64): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.incrby(key, increment) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func incrbyfloat(key: String, increment: Float64): Float64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.incrbyfloat(key, increment) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func increx(key: String, byfloatFloat!: ?Float64 = None, byintInteger!: ?Int64 = None, saturate!: Bool = false, lboundLowerbound!: ?String = None, uboundUpperbound!: ?String = None, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false, enx!: Bool = false): ?Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.increx(key, byfloatFloat: byfloatFloat, byintInteger: byintInteger, saturate: saturate, lboundLowerbound: lboundLowerbound, uboundUpperbound: uboundUpperbound, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist, enx: enx) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func info(sections!: Array<String> = []): String {
        throw RedisErrorException("INFO is not supported on a multi-node pool")
    }

    public func jsonArrappend(key: String, path: String, jsons: Array<String>): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonArrappend(key, path, jsons) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonArrindex(key: String, path: String, jsonValue: String, start!: ?Int64 = None, stop!: ?Int64 = None): ?JsonValue {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.jsonArrindex(key, path, jsonValue, start: start, stop: stop) })
    }

    public func jsonArrinsert(key: String, path: String, index: Int64, jsons: Array<String>): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonArrinsert(key, path, index, jsons) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonArrlen(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.jsonArrlen(key, path: path) })
    }

    public func jsonArrpop(key: String, formatSTRINGS!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, path!: ?String = None, index!: ?Int64 = None): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonArrpop(key, formatSTRINGS: formatSTRINGS, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, path: path, index: index) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonArrtrim(key: String, path: String, start: Int64, stop: Int64): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonArrtrim(key, path, start, stop) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonClear(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonClear(key, path: path) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonDebug(memory!: Bool = false, help!: Bool = false, key!: ?String = None, path!: ?String = None): ?JsonValue {
        throw RedisErrorException("JSON.DEBUG is not supported on a multi-node pool")
    }

    public func jsonDel(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonDel(key, path: path) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonForget(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonForget(key, path: path) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonGet(key: String, indent!: ?String = None, newline!: ?String = None, space!: ?String = None, formatSTRING!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, paths!: Array<String> = []): ?JsonValue {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.jsonGet(key, indent: indent, newline: newline, space: space, formatSTRING: formatSTRING, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, paths: paths) })
    }

    public func jsonMerge(key: String, path: String, json: String, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonMerge(key, path, json, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonMget(keys: Array<String>, path: String): ?JsonValue {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.jsonMget(keys, path) })
    }

    public func jsonMset(triplets: Array<(String, String, String)>): ?JsonValue {
        throw RedisErrorException("JSON.MSET is not supported on a multi-node pool")
    }

    public func jsonNumincrby(key: String, path: String, number: Float64): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonNumincrby(key, path, number) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonNummultby(key: String, path: String, number: Float64): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonNummultby(key, path, number) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonNumpowby(key: String, path: String, number: Float64): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonNumpowby(key, path, number) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonObjkeys(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.jsonObjkeys(key, path: path) })
    }

    public func jsonObjlen(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.jsonObjlen(key, path: path) })
    }

    public func jsonResp(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.jsonResp(key, path: path) })
    }

    public func jsonSet(key: String, path: String, json: String, nx!: Bool = false, xx!: Bool = false, fphaBF16!: Bool = false, fphaFP16!: Bool = false, fphaFP32!: Bool = false, fphaFP64!: Bool = false, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonSet(key, path, json, nx: nx, xx: xx, fphaBF16: fphaBF16, fphaFP16: fphaFP16, fphaFP32: fphaFP32, fphaFP64: fphaFP64, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonStrappend(key: String, jsonString: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonStrappend(key, jsonString, path: path) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonStrlen(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.jsonStrlen(key, path: path) })
    }

    public func jsonToggle(key: String, path: String): ?JsonValue {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.jsonToggle(key, path) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func jsonType(key: String, path!: ?String = None): ?JsonValue {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.jsonType(key, path: path) })
    }

    public func keys(pattern: String): ArrayList<String> {
        let __out = ArrayList<String>()
        let __it = keyIteratorByKeys(pattern)
        while (true) {
            match (__it.next()) {
                case Some(__k) => __out.add(__k)
                case None => break
            }
        }
        return __out
    }

    public func lastsave(): Int64 {
        throw RedisErrorException("LASTSAVE is not supported on a multi-node pool")
    }

    public func latency(args: Array<String>): PendingReply {
        throw RedisErrorException("LATENCY is not supported on a multi-node pool")
    }

    public func latencyDoctor(): String {
        throw RedisErrorException("LATENCY DOCTOR is not supported on a multi-node pool")
    }

    public func latencyGraph(event: String): String {
        throw RedisErrorException("LATENCY GRAPH is not supported on a multi-node pool")
    }

    public func latencyHelp(): ArrayList<String> {
        throw RedisErrorException("LATENCY HELP is not supported on a multi-node pool")
    }

    public func latencyHistogram(commands!: Array<String> = []): PendingReply {
        throw RedisErrorException("LATENCY HISTOGRAM is not supported on a multi-node pool")
    }

    public func latencyHistory(event: String): ArrayList<(Int64, Int64)> {
        throw RedisErrorException("LATENCY HISTORY is not supported on a multi-node pool")
    }

    public func latencyLatest(): ArrayList<LatencyEvent> {
        throw RedisErrorException("LATENCY LATEST is not supported on a multi-node pool")
    }

    public func latencyReset(events!: Array<String> = []): Int64 {
        throw RedisErrorException("LATENCY RESET is not supported on a multi-node pool")
    }

    public func lcs(key1: String, key2: String, len!: Bool = false, idx!: Bool = false, minMatchLen!: ?Int64 = None, withmatchlen!: Bool = false): PendingReply {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key1)
        __allKeys.add(key2)
        let __peer = requireSameNode(__allKeys.toArray())
        let __readKeys = ArrayList<String>()
        __readKeys.add(key1)
        __readKeys.add(key2)
        return doExecuteReadKeysOn(__peer, __readKeys.toArray(), { c: SingleClient => c.lcs(key1, key2, len: len, idx: idx, minMatchLen: minMatchLen, withmatchlen: withmatchlen) })
    }

    public func lindex(key: String, index: Int64): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.lindex(key, index) })
    }

    public func linsert(key: String, pivot: String, element: String, before!: Bool = false, after!: Bool = false): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.linsert(key, pivot, element, before: before, after: after) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func llen(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.llen(key) })
    }

    public func lmove(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lmove(source, destination, left: left, right: right, left2: left2, right2: right2) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func lmovem(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lmovem(source, destination, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func lmpop(keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lmpop(keys, left: left, right: right, count: count) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func lolwut(version!: ?Int64 = None): String {
        throw RedisErrorException("LOLWUT is not supported on a multi-node pool")
    }

    public func lpop(key: String): ?String {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lpop(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func lpos(key: String, element: String, rank!: ?Int64 = None, maxlenLen!: ?Int64 = None): ?Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.lpos(key, element, rank: rank, maxlenLen: maxlenLen) })
    }

    public func lpush(key: String, elements: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lpush(key, elements) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func lpushx(key: String, elements: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lpushx(key, elements) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func lrange(key: String, start: Int64, stop: Int64): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.lrange(key, start, stop) })
    }

    public func lrem(key: String, count: Int64, element: String): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lrem(key, count, element) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func lset(key: String, index: Int64, element: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lset(key, index, element) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func ltrim(key: String, start: Int64, stop: Int64): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.ltrim(key, start, stop) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func memory(args: Array<String>): PendingReply {
        throw RedisErrorException("MEMORY is not supported on a multi-node pool")
    }

    public func memoryDoctor(): String {
        throw RedisErrorException("MEMORY DOCTOR is not supported on a multi-node pool")
    }

    public func memoryHelp(): ArrayList<String> {
        throw RedisErrorException("MEMORY HELP is not supported on a multi-node pool")
    }

    public func memoryMallocStats(): String {
        throw RedisErrorException("MEMORY MALLOC-STATS is not supported on a multi-node pool")
    }

    public func memoryPurge(): Bool {
        throw RedisErrorException("MEMORY PURGE is not supported on a multi-node pool")
    }

    public func memoryStats(): HashMap<String, String> {
        throw RedisErrorException("MEMORY STATS is not supported on a multi-node pool")
    }

    public func memoryUsage(key: String, samplesCount!: ?Int64 = None): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.memoryUsage(key, samplesCount: samplesCount) })
    }

    public func mget(keys: Array<String>): ArrayList<?String> {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.mget(keys) })
    }

    public func migrate(host: String, port: Int64, destinationDb: Int64, timeout: Duration, key!: ?String = None, emptyString!: Bool = false, copy!: Bool = false, replace!: Bool = false, auth!: ?String = None, auth2Username!: ?String = None, auth2Password!: ?String = None, keys!: Array<String> = []): Bool {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        if (let Some(__k) <- key) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.migrate(host, port, destinationDb, timeout, key: key, emptyString: emptyString, copy: copy, replace: replace, auth: auth, auth2Username: auth2Username, auth2Password: auth2Password, keys: keys) })
        markWriteKeysOn(__peer, keys)
        if (let Some(__k) <- key) { markWriteKeyOn(__peer, __k) }
        return __r
    }

    public func module(args: Array<String>): PendingReply {
        throw RedisErrorException("MODULE is not supported on a multi-node pool")
    }

    public func moduleHelp(): ArrayList<String> {
        throw RedisErrorException("MODULE HELP is not supported on a multi-node pool")
    }

    public func moduleList(): ArrayList<HashMap<String, String>> {
        throw RedisErrorException("MODULE LIST is not supported on a multi-node pool")
    }

    public func moduleLoad(path: String, args!: Array<String> = []): Bool {
        throw RedisErrorException("MODULE LOAD is not supported on a multi-node pool")
    }

    public func moduleLoadex(path: String, names!: Array<(String, String)> = [], args!: Array<String> = []): Bool {
        throw RedisErrorException("MODULE LOADEX is not supported on a multi-node pool")
    }

    public func moduleUnload(name: String): Bool {
        throw RedisErrorException("MODULE UNLOAD is not supported on a multi-node pool")
    }

    public func monitor(): Bool {
        throw RedisErrorException("MONITOR is a connection-stateful command and cannot run on a shared pool")
    }

    public func move(key: String, db: Int64): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.move(key, db) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func mset(keys: Array<(String, String)>): Bool {
        let __allKeys = ArrayList<String>()
        for ((__k, _) in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.mset(keys) })
        let __wkeys_keys = ArrayList<String>()
        for ((__k, _) in keys) { __wkeys_keys.add(__k) }
        markWriteKeysOn(__peer, __wkeys_keys.toArray())
        return __r
    }

    public func msetex(keys: Array<(String, String)>, nx!: Bool = false, xx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let __allKeys = ArrayList<String>()
        for ((__k, _) in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.msetex(keys, nx: nx, xx: xx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
        let __wkeys_keys = ArrayList<String>()
        for ((__k, _) in keys) { __wkeys_keys.add(__k) }
        markWriteKeysOn(__peer, __wkeys_keys.toArray())
        return __r
    }

    public func msetnx(keys: Array<(String, String)>): Bool {
        let __allKeys = ArrayList<String>()
        for ((__k, _) in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.msetnx(keys) })
        let __wkeys_keys = ArrayList<String>()
        for ((__k, _) in keys) { __wkeys_keys.add(__k) }
        markWriteKeysOn(__peer, __wkeys_keys.toArray())
        return __r
    }

    public func multi(): Bool {
        throw RedisErrorException("MULTI is a connection-stateful command and cannot run on a shared pool")
    }

    public func object(args: Array<String>): PendingReply {
        throw RedisErrorException("OBJECT is not supported on a multi-node pool")
    }

    public func objectEncoding(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.objectEncoding(key) })
    }

    public func objectFreq(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.objectFreq(key) })
    }

    public func objectHelp(): ArrayList<String> {
        throw RedisErrorException("OBJECT HELP is not supported on a multi-node pool")
    }

    public func objectIdletime(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.objectIdletime(key) })
    }

    public func objectRefcount(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.objectRefcount(key) })
    }

    public func persist(key: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.persist(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func pexpire(key: String, milliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.pexpire(key, milliseconds, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func pexpireat(key: String, unixTimeMilliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.pexpireat(key, unixTimeMilliseconds, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func pexpiretime(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.pexpiretime(key) })
    }

    public func pfadd(key: String, elements!: Array<String> = []): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.pfadd(key, elements: elements) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func pfcount(keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.pfcount(keys) })
    }

    public func pfdebug(subcommand: String, key: String): PendingReply {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.pfdebug(subcommand, key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func pfmerge(destkey: String, sourcekeys!: Array<String> = []): Bool {
        let __allKeys = ArrayList<String>()
        for (__k in sourcekeys) { __allKeys.add(__k) }
        __allKeys.add(destkey)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.pfmerge(destkey, sourcekeys: sourcekeys) })
        markWriteKeyOn(__peer, destkey)
        return __r
    }

    public func pfselftest(): Bool {
        throw RedisErrorException("PFSELFTEST is not supported on a multi-node pool")
    }

    public func ping(message!: ?String = None): String {
        throw RedisErrorException("PING is not supported on a multi-node pool")
    }

    public func psetex(key: String, milliseconds: Int64, value: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.psetex(key, milliseconds, value) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func psync(replicationid: String, offset: Int64): String {
        throw RedisErrorException("PSYNC is a connection-stateful command and cannot run on a shared pool")
    }

    public func pttl(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.pttl(key) })
    }

    public func publish(channel: String, message: String): Int64 {
        throw RedisErrorException("PUBLISH is not supported on a multi-node pool")
    }

    public func pubsub(args: Array<String>): PendingReply {
        throw RedisErrorException("PUBSUB is not supported on a multi-node pool")
    }

    public func pubsubChannels(pattern!: ?String = None): ArrayList<String> {
        throw RedisErrorException("PUBSUB CHANNELS is not supported on a multi-node pool")
    }

    public func pubsubHelp(): ArrayList<String> {
        throw RedisErrorException("PUBSUB HELP is not supported on a multi-node pool")
    }

    public func pubsubNumpat(): Int64 {
        throw RedisErrorException("PUBSUB NUMPAT is not supported on a multi-node pool")
    }

    public func pubsubNumsub(channels!: Array<String> = []): HashMap<String, Int64> {
        throw RedisErrorException("PUBSUB NUMSUB is not supported on a multi-node pool")
    }

    public func pubsubShardchannels(pattern!: ?String = None): ArrayList<String> {
        throw RedisErrorException("PUBSUB SHARDCHANNELS is not supported on a multi-node pool")
    }

    public func pubsubShardnumsub(shardchannels!: Array<String> = []): HashMap<String, Int64> {
        throw RedisErrorException("PUBSUB SHARDNUMSUB is not supported on a multi-node pool")
    }

    public func quit(): Bool {
        throw RedisErrorException("QUIT is a connection-stateful command and cannot run on a shared pool")
    }

    public func randomkey(): ?String {
        throw RedisErrorException("RANDOMKEY is not supported on a multi-node pool")
    }

    public func readonly(): Bool {
        throw RedisErrorException("READONLY is a connection-stateful command and cannot run on a shared pool")
    }

    public func readwrite(): Bool {
        throw RedisErrorException("READWRITE is a connection-stateful command and cannot run on a shared pool")
    }

    public func rename(key: String, newkey: String): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key)
        __allKeys.add(newkey)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.rename(key, newkey) })
        markWriteKeyOn(__peer, key)
        markWriteKeyOn(__peer, newkey)
        return __r
    }

    public func renamenx(key: String, newkey: String): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key)
        __allKeys.add(newkey)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.renamenx(key, newkey) })
        markWriteKeyOn(__peer, key)
        markWriteKeyOn(__peer, newkey)
        return __r
    }

    public func replconf(): String {
        throw RedisErrorException("REPLCONF is not supported on a multi-node pool")
    }

    public func replicaof(host!: ?String = None, port!: ?Int64 = None, noOne!: Bool = false): Bool {
        throw RedisErrorException("REPLICAOF is not supported on a multi-node pool")
    }

    public func reset(): Bool {
        throw RedisErrorException("RESET is a connection-stateful command and cannot run on a shared pool")
    }

    public func restore(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.restore(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func restoreAsking(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.restoreAsking(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func role(): PendingReply {
        throw RedisErrorException("ROLE is not supported on a multi-node pool")
    }

    public func rpop(key: String): ?String {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.rpop(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func rpoplpush(source: String, destination: String): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.rpoplpush(source, destination) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func rpush(key: String, elements: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.rpush(key, elements) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func rpushx(key: String, elements: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.rpushx(key, elements) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func sadd(key: String, members: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.sadd(key, members) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func saddex(key: String, membersMembers: Array<String>, mnx!: Bool = false, mxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.saddex(key, membersMembers, mnx: mnx, mxx: mxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func save(): Bool {
        throw RedisErrorException("SAVE is not supported on a multi-node pool")
    }

    public func scan(cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None, typeCmd!: ?String = None): (Int64, ArrayList<String>) {
        throw RedisErrorException("SCAN is not supported on a multi-node pool")
    }

    public func scard(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.scard(key) })
    }

    public func script(args: Array<String>): PendingReply {
        throw RedisErrorException("SCRIPT is not supported on a multi-node pool")
    }

    public func scriptDebug(yes!: Bool = false, sync!: Bool = false, no!: Bool = false): Bool {
        throw RedisErrorException("SCRIPT DEBUG is not supported on a multi-node pool")
    }

    public func scriptExists(sha1s: Array<String>): ArrayList<Bool> {
        throw RedisErrorException("SCRIPT EXISTS is not supported on a multi-node pool")
    }

    public func scriptFlush(async!: Bool = false, sync!: Bool = false): Bool {
        throw RedisErrorException("SCRIPT FLUSH is not supported on a multi-node pool")
    }

    public func scriptHelp(): ArrayList<String> {
        throw RedisErrorException("SCRIPT HELP is not supported on a multi-node pool")
    }

    public func scriptKill(): Bool {
        throw RedisErrorException("SCRIPT KILL is not supported on a multi-node pool")
    }

    public func scriptLoad(script: String): String {
        throw RedisErrorException("SCRIPT LOAD is not supported on a multi-node pool")
    }

    public func sdiff(keys: Array<String>): ArrayList<String> {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.sdiff(keys) })
    }

    public func sdiffcard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.sdiffcard(keys, limit: limit) })
    }

    public func sdiffstore(destination: String, keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.sdiffstore(destination, keys) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func select(index: Int64): Bool {
        throw RedisErrorException("SELECT is a connection-stateful command and cannot run on a shared pool")
    }

    public func set(key: String, value: String, nx!: Bool = false, xx!: Bool = false, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None, get!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.set(key, value, nx: nx, xx: xx, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest, get: get, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func setbit(key: String, offset: Int64, value: Int64): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.setbit(key, offset, value) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func setex(key: String, seconds: Int64, value: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.setex(key, seconds, value) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func setnx(key: String, value: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.setnx(key, value) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func setrange(key: String, offset: Int64, value: String): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.setrange(key, offset, value) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func sexpire(key: String, seconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.sexpire(key, seconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func sexpireat(key: String, unixTimeSeconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.sexpireat(key, unixTimeSeconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.sexpiretime(key, membersMembers) })
    }

    public func shutdown(nosave!: Bool = false, save!: Bool = false, now!: Bool = false, force!: Bool = false, abort!: Bool = false): Bool {
        throw RedisErrorException("SHUTDOWN is not supported on a multi-node pool")
    }

    public func sinter(keys: Array<String>): ArrayList<String> {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.sinter(keys) })
    }

    public func sintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.sintercard(keys, limit: limit) })
    }

    public func sinterstore(destination: String, keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.sinterstore(destination, keys) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func sismember(key: String, member: String): Bool {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.sismember(key, member) })
    }

    public func slaveof(host!: ?String = None, port!: ?Int64 = None, noOne!: Bool = false): Bool {
        throw RedisErrorException("SLAVEOF is not supported on a multi-node pool")
    }

    public func slowlog(args: Array<String>): PendingReply {
        throw RedisErrorException("SLOWLOG is not supported on a multi-node pool")
    }

    public func slowlogGet(count!: ?Int64 = None): ArrayList<SlowlogEntry> {
        throw RedisErrorException("SLOWLOG GET is not supported on a multi-node pool")
    }

    public func slowlogHelp(): ArrayList<String> {
        throw RedisErrorException("SLOWLOG HELP is not supported on a multi-node pool")
    }

    public func slowlogLen(): Int64 {
        throw RedisErrorException("SLOWLOG LEN is not supported on a multi-node pool")
    }

    public func slowlogReset(): Bool {
        throw RedisErrorException("SLOWLOG RESET is not supported on a multi-node pool")
    }

    public func smembers(key: String): HashSet<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.smembers(key) })
    }

    public func smismember(key: String, members: Array<String>): ArrayList<Bool> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.smismember(key, members) })
    }

    public func smove(source: String, destination: String, member: String): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.smove(source, destination, member) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func sort(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key)
        if (let Some(__p) <- byPattern) {
            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }
        }
        for (__p in getPatterns) {
            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }
        }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.sort(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func sortRo(key: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): ArrayList<String> {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key)
        if (let Some(__p) <- byPattern) {
            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }
        }
        for (__p in getPatterns) {
            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }
        }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.sortRo(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.spersist(key, membersMembers) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func spexpire(key: String, milliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.spexpire(key, milliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func spexpireat(key: String, unixTimeMilliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.spexpireat(key, unixTimeMilliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.spexpiretime(key, membersMembers) })
    }

    public func spop(key: String): ?String {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.spop(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.spttl(key, membersMembers) })
    }

    public func spublish(shardchannel: String, message: String): Int64 {
        throw RedisErrorException("SPUBLISH is not supported on a multi-node pool")
    }

    public func srandmember(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.srandmember(key) })
    }

    public func srem(key: String, members: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.srem(key, members) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func sscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.sscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func strlen(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.strlen(key) })
    }

    public func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.sttl(key, membersMembers) })
    }

    public func substr(key: String, start: Int64, end: Int64): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.substr(key, start, end) })
    }

    public func sunion(keys: Array<String>): ArrayList<String> {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.sunion(keys) })
    }

    public func sunioncard(keys: Array<String>, approx!: Bool = false, limit!: ?Int64 = None): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.sunioncard(keys, approx: approx, limit: limit) })
    }

    public func sunionstore(destination: String, keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.sunionstore(destination, keys) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func swapdb(index1: Int64, index2: Int64): Bool {
        throw RedisErrorException("SWAPDB is not supported on a multi-node pool")
    }

    public func sync(): PendingReply {
        throw RedisErrorException("SYNC is a connection-stateful command and cannot run on a shared pool")
    }

    public func tdigestAdd(key: String, values: Array<Float64>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tdigestAdd(key, values) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tdigestByrank(key: String, ranks: Array<Float64>): ArrayList<Float64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestByrank(key, ranks) })
    }

    public func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): ArrayList<Float64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestByrevrank(key, reverseRanks) })
    }

    public func tdigestCdf(key: String, values: Array<Float64>): ArrayList<Float64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestCdf(key, values) })
    }

    public func tdigestCreate(key: String, compression!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tdigestCreate(key, compression: compression) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tdigestInfo(key: String): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestInfo(key) })
    }

    public func tdigestMax(key: String): Float64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestMax(key) })
    }

    public func tdigestMerge(destinationKey: String, sourceKeys: Array<String>, compression!: ?Int64 = None, overrideCmd!: Bool = false): Bool {
        let __allKeys = ArrayList<String>()
        for (__k in sourceKeys) { __allKeys.add(__k) }
        __allKeys.add(destinationKey)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tdigestMerge(destinationKey, sourceKeys, compression: compression, overrideCmd: overrideCmd) })
        markWriteKeyOn(__peer, destinationKey)
        return __r
    }

    public func tdigestMin(key: String): Float64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestMin(key) })
    }

    public func tdigestQuantile(key: String, quantiles: Array<Float64>): ArrayList<Float64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestQuantile(key, quantiles) })
    }

    public func tdigestRank(key: String, values: Array<Float64>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestRank(key, values) })
    }

    public func tdigestReset(key: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tdigestReset(key) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tdigestRevrank(key: String, values: Array<Float64>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestRevrank(key, values) })
    }

    public func tdigestTrimmedMean(key: String, lowCutQuantile: Float64, highCutQuantile: Float64): Float64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tdigestTrimmedMean(key, lowCutQuantile, highCutQuantile) })
    }

    public func time(): (Int64, Int64) {
        throw RedisErrorException("TIME is not supported on a multi-node pool")
    }

    public func topkAdd(key: String, items: Array<String>): ArrayList<?String> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.topkAdd(key, items) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func topkCount(key: String, items: Array<String>): ArrayList<Int64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.topkCount(key, items) })
    }

    public func topkIncrby(key: String, items: Array<(String, Int64)>): ArrayList<?String> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.topkIncrby(key, items) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func topkInfo(key: String): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.topkInfo(key) })
    }

    public func topkList(key: String, withcount!: Bool = false): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.topkList(key, withcount: withcount) })
    }

    public func topkQuery(key: String, items: Array<String>): ArrayList<Bool> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.topkQuery(key, items) })
    }

    public func topkReserve(key: String, topk: Int64, width!: ?Int64 = None, depth!: ?Int64 = None, decay!: ?Float64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.topkReserve(key, topk, width: width, depth: depth, decay: decay) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func touch(keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.touch(keys) })
    }

    public func trimslots(ranges: Array<(Int64, Int64)>): Bool {
        throw RedisErrorException("TRIMSLOTS is not supported on a multi-node pool")
    }

    public func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, onDuplicateBLOCK!: Bool = false, onDuplicateFIRST!: Bool = false, onDuplicateLAST!: Bool = false, onDuplicateMIN!: Bool = false, onDuplicateMAX!: Bool = false, onDuplicateSUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tsAdd(key, timestamp, value, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, onDuplicateBLOCK: onDuplicateBLOCK, onDuplicateFIRST: onDuplicateFIRST, onDuplicateLAST: onDuplicateLAST, onDuplicateMIN: onDuplicateMIN, onDuplicateMAX: onDuplicateMAX, onDuplicateSUM: onDuplicateSUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tsAlter(key: String, retentionPeriod!: ?Int64 = None, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tsAlter(key, retentionPeriod: retentionPeriod, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tsCreate(key: String, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tsCreate(key, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tsCreaterule(sourceKey: String, destKey: String, aggregationBucketDuration: Int64, aggregationAvg!: Bool = false, aggregationSum!: Bool = false, aggregationMin!: Bool = false, aggregationMax!: Bool = false, aggregationRange!: Bool = false, aggregationCount!: Bool = false, aggregationFirst!: Bool = false, aggregationLast!: Bool = false, aggregationStdP!: Bool = false, aggregationStdS!: Bool = false, aggregationVarP!: Bool = false, aggregationVarS!: Bool = false, aggregationTwa!: Bool = false, aggregationCountnan!: Bool = false, aggregationCountall!: Bool = false, alignTimestamp!: ?Int64 = None): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(sourceKey)
        __allKeys.add(destKey)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tsCreaterule(sourceKey, destKey, aggregationBucketDuration, aggregationAvg: aggregationAvg, aggregationSum: aggregationSum, aggregationMin: aggregationMin, aggregationMax: aggregationMax, aggregationRange: aggregationRange, aggregationCount: aggregationCount, aggregationFirst: aggregationFirst, aggregationLast: aggregationLast, aggregationStdP: aggregationStdP, aggregationStdS: aggregationStdS, aggregationVarP: aggregationVarP, aggregationVarS: aggregationVarS, aggregationTwa: aggregationTwa, aggregationCountnan: aggregationCountnan, aggregationCountall: aggregationCountall, alignTimestamp: alignTimestamp) })
        markWriteKeyOn(__peer, destKey)
        return __r
    }

    public func tsDecrby(key: String, subtrahend: Float64, timestamp!: ?String = None, retentionPeriod!: ?Int64 = None, encodingCompressed!: Bool = false, encodingUncompressed!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tsDecrby(key, subtrahend, timestamp: timestamp, retentionPeriod: retentionPeriod, encodingCompressed: encodingCompressed, encodingUncompressed: encodingUncompressed, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tsDel(key, fromTimestamp, toTimestamp) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tsDeleterule(sourceKey: String, destKey: String): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(sourceKey)
        __allKeys.add(destKey)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tsDeleterule(sourceKey, destKey) })
        markWriteKeyOn(__peer, destKey)
        return __r
    }

    public func tsGet(key: String, latest!: Bool = false): ?TsSample {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tsGet(key, latest: latest) })
    }

    public func tsIncrby(key: String, addend: Float64, timestamp!: ?String = None, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.tsIncrby(key, addend, timestamp: timestamp, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func tsInfo(key: String, debug!: Bool = false): PendingReply {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tsInfo(key, debug: debug) })
    }

    public func tsMadd(ktvs: Array<(String, String, Float64)>): ArrayList<Int64> {
        throw RedisErrorException("TS.MADD is not supported on a multi-node pool")
    }

    public func tsMget(filterExprs: Array<String>, latest!: Bool = false, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], filterToken!: Bool = false): PendingReply {
        throw RedisErrorException("TS.MGET is not supported on a multi-node pool")
    }

    public func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool = false, filterByTsTimestamps!: Array<String> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aggregationAggregators!: ?String = None, aggregationBucketDuration!: ?Int64 = None, aggregationMid!: Bool = false, aggregationStart!: Bool = false, aggregationEnd!: Bool = false, aggregation!: Bool = false, aggregation2!: Bool = false, aggregation3!: Bool = false, aggregationEMPTY!: Bool = false, groupbyLabel!: ?String = None, groupbyREDUCE!: Bool = false, groupbyAvg!: Bool = false, groupbySum!: Bool = false, groupbyMin!: Bool = false, groupbyMax!: Bool = false, groupbyRange!: Bool = false, groupbyCount!: Bool = false, groupbyFirst!: Bool = false, groupbyLast!: Bool = false, groupbyStdP!: Bool = false, groupbyStdS!: Bool = false, groupbyVarP!: Bool = false, groupbyVarS!: Bool = false, groupbyTwa!: Bool = false, groupbyCountnan!: Bool = false, groupbyCountall!: Bool = false, excludeempty!: Bool = false): ArrayList<TsSample> {
        throw RedisErrorException("TS.MRANGE is not supported on a multi-node pool")
    }

    public func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool = false, filterByTsTimestamps!: Array<String> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aggregationAggregators!: ?String = None, aggregationBucketDuration!: ?Int64 = None, aggregationMid!: Bool = false, aggregationStart!: Bool = false, aggregationEnd!: Bool = false, aggregation!: Bool = false, aggregation2!: Bool = false, aggregation3!: Bool = false, aggregationEMPTY!: Bool = false, groupbyLabel!: ?String = None, groupbyREDUCE!: Bool = false, groupbyAvg!: Bool = false, groupbySum!: Bool = false, groupbyMin!: Bool = false, groupbyMax!: Bool = false, groupbyRange!: Bool = false, groupbyCount!: Bool = false, groupbyFirst!: Bool = false, groupbyLast!: Bool = false, groupbyStdP!: Bool = false, groupbyStdS!: Bool = false, groupbyVarP!: Bool = false, groupbyVarS!: Bool = false, groupbyTwa!: Bool = false, groupbyCountnan!: Bool = false, groupbyCountall!: Bool = false, excludeempty!: Bool = false): ArrayList<TsSample> {
        throw RedisErrorException("TS.MREVRANGE is not supported on a multi-node pool")
    }

    public func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.tsNrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.tsNrevrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsQueryindex(filterExprs: Array<String>): ArrayList<String> {
        throw RedisErrorException("TS.QUERYINDEX is not supported on a multi-node pool")
    }

    public func tsQuerylabels(labels!: Bool = false, valuesLabel!: ?String = None, filterExprs!: Array<String> = []): ArrayList<String> {
        throw RedisErrorException("TS.QUERYLABELS is not supported on a multi-node pool")
    }

    public func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tsRange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64 = None, minCount!: ?Int64 = None, maxCount!: ?Int64 = None): PendingReply {
        let __peer = peerOf(key)
        if (blockMilliseconds.isSome()) {
            return doExecuteBlockingOn(__peer, { c: SingleClient => c.tsRead(key, timestamp, blockMilliseconds: blockMilliseconds, minCount: minCount, maxCount: maxCount) })
        }
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tsRead(key, timestamp, blockMilliseconds: blockMilliseconds, minCount: minCount, maxCount: maxCount) })
    }

    public func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.tsRevrange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func ttl(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.ttl(key) })
    }

    public func typeCmd(key: String): String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.typeCmd(key) })
    }

    public func unlink(keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.unlink(keys) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func unwatch(): Bool {
        throw RedisErrorException("UNWATCH is a connection-stateful command and cannot run on a shared pool")
    }

    public func vadd(key: String, vector: String, element: String, reduceDim!: ?Int64 = None, fp32!: Bool = false, values!: Bool = false, cas!: Bool = false, noquant!: Bool = false, bin!: Bool = false, q8!: Bool = false, efBuildExplorationFactor!: ?Int64 = None, setattrAttributes!: ?String = None, numlinks!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.vadd(key, vector, element, reduceDim: reduceDim, fp32: fp32, values: values, cas: cas, noquant: noquant, bin: bin, q8: q8, efBuildExplorationFactor: efBuildExplorationFactor, setattrAttributes: setattrAttributes, numlinks: numlinks) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func vcard(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vcard(key) })
    }

    public func vdim(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vdim(key) })
    }

    public func vemb(key: String, element: String): ArrayList<Float64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vemb(key, element) })
    }

    public func vgetattr(key: String, element: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vgetattr(key, element) })
    }

    public func vinfo(key: String): HashMap<String, String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vinfo(key) })
    }

    public func vismember(key: String, element: String): Bool {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vismember(key, element) })
    }

    public func vlinks(key: String, element: String): ArrayList<ArrayList<String>> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vlinks(key, element) })
    }

    public func vrandmember(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vrandmember(key) })
    }

    public func vrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vrange(key, start, end, count: count) })
    }

    public func vrem(key: String, element: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.vrem(key, element) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func vsetattr(key: String, element: String, json: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.vsetattr(key, element, json) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func vsim(key: String, vectorOrElement: String, ele!: Bool = false, fp32!: Bool = false, values!: Bool = false, count!: ?Int64 = None, epsilonMaxDistance!: ?Float64 = None, efSearchExplorationFactor!: ?Int64 = None, filterExpression!: ?String = None, maxFilteringEffort!: ?Int64 = None, truth!: Bool = false, nothread!: Bool = false): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.vsim(key, vectorOrElement, ele: ele, fp32: fp32, values: values, count: count, epsilonMaxDistance: epsilonMaxDistance, efSearchExplorationFactor: efSearchExplorationFactor, filterExpression: filterExpression, maxFilteringEffort: maxFilteringEffort, truth: truth, nothread: nothread) })
    }

    public func wait(numreplicas: Int64, timeout: Duration): Int64 {
        throw RedisErrorException("WAIT is not supported on a multi-node pool")
    }

    public func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64> {
        throw RedisErrorException("WAITAOF is not supported on a multi-node pool")
    }

    public func watch(keys: Array<String>): Bool {
        throw RedisErrorException("WATCH is a connection-stateful command and cannot run on a shared pool")
    }

    public func xack(key: String, group: String, ids: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xack(key, group, ids) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xackdel(key: String, group: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xackdel(key, group, idsIds, keepref: keepref, delref: delref, acked: acked) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xadd(key: String, fields: Array<(String, String)>, nomkstream!: Bool = false, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false, idmpautoPid!: ?String = None, idmpPid!: ?String = None, idmpIid!: ?String = None, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, threshold!: ?String = None, limitCount!: ?Int64 = None, autoId!: Bool = false, id!: ?String = None): ?String {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xadd(key, fields, nomkstream: nomkstream, keepref: keepref, delref: delref, acked: acked, idmpautoPid: idmpautoPid, idmpPid: idmpPid, idmpIid: idmpIid, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, threshold: threshold, limitCount: limitCount, autoId: autoId, id: id) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xautoclaim(key: String, group: String, consumer: String, minIdleTime: Int64, start: String, count!: ?Int64 = None): AutoClaimResult {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xautoclaim(key, group, consumer, minIdleTime, start, count: count) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xcfgset(key: String, idmpDuration!: ?Int64 = None, idmpMaxsize!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xcfgset(key, idmpDuration: idmpDuration, idmpMaxsize: idmpMaxsize) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xclaim(key: String, group: String, consumer: String, minIdleTime: Int64, ids: Array<String>, idleMs!: ?Int64 = None, timeUnixTimeMilliseconds!: ?Int64 = None, retrycountCount!: ?Int64 = None, force!: Bool = false, lastid!: ?String = None): ArrayList<StreamEntry> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xclaim(key, group, consumer, minIdleTime, ids, idleMs: idleMs, timeUnixTimeMilliseconds: timeUnixTimeMilliseconds, retrycountCount: retrycountCount, force: force, lastid: lastid) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xdel(key: String, ids: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xdel(key, ids) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xdelex(key: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xdelex(key, idsIds, keepref: keepref, delref: delref, acked: acked) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xgroup(args: Array<String>): PendingReply {
        throw RedisErrorException("XGROUP is not supported on a multi-node pool")
    }

    public func xgroupCreate(key: String, group: String, id!: ?String = None, newId!: Bool = false, mkstream!: Bool = false, entriesread!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xgroupCreate(key, group, id: id, newId: newId, mkstream: mkstream, entriesread: entriesread) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xgroupCreateconsumer(key, group, consumer) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xgroupDelconsumer(key: String, group: String, consumer: String): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xgroupDelconsumer(key, group, consumer) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xgroupDestroy(key: String, group: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xgroupDestroy(key, group) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xgroupHelp(): ArrayList<String> {
        throw RedisErrorException("XGROUP HELP is not supported on a multi-node pool")
    }

    public func xgroupSetid(key: String, group: String, id!: ?String = None, newId!: Bool = false, entriesread!: ?Int64 = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xgroupSetid(key, group, id: id, newId: newId, entriesread: entriesread) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xidmprecord(key: String, pid: String, iid: String, streamId: String): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xidmprecord(key, pid, iid, streamId) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xinfo(args: Array<String>): PendingReply {
        throw RedisErrorException("XINFO is not supported on a multi-node pool")
    }

    public func xinfoConsumers(key: String, group: String): ArrayList<HashMap<String, String>> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.xinfoConsumers(key, group) })
    }

    public func xinfoGroups(key: String): ArrayList<HashMap<String, String>> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.xinfoGroups(key) })
    }

    public func xinfoHelp(): ArrayList<String> {
        throw RedisErrorException("XINFO HELP is not supported on a multi-node pool")
    }

    public func xinfoStream(key: String, fullCount!: ?Int64 = None): StreamInfo {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.xinfoStream(key, fullCount: fullCount) })
    }

    public func xlen(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.xlen(key) })
    }

    public func xnack(key: String, group: String, idsIds: Array<String>, silent!: Bool = false, fail!: Bool = false, fatal!: Bool = false, retrycountCount!: ?Int64 = None, force!: Bool = false): ArrayList<Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xnack(key, group, idsIds, silent: silent, fail: fail, fatal: fatal, retrycountCount: retrycountCount, force: force) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xpending(key: String, group: String, idleMinIdleTime!: ?Int64 = None, start!: ?String = None, end!: ?String = None, count!: ?Int64 = None, consumer!: ?String = None): XPendingResult {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.xpending(key, group, idleMinIdleTime: idleMinIdleTime, start: start, end: end, count: count, consumer: consumer) })
    }

    public func xrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.xrange(key, start, end, count: count) })
    }

    public func xread(streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None): ?ArrayList<StreamRead> {
        let __allKeys = ArrayList<String>()
        for (__k in streamsKeys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        if (blockMilliseconds.isSome()) {
            return doExecuteBlockingOn(__peer, { c: SingleClient => c.xread(streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds) })
        }
        return doExecuteReadKeysOn(__peer, streamsKeys, { c: SingleClient => c.xread(streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds) })
    }

    public func xreadgroup(group: String, groupConsumer: String, streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None, claimMinIdleTime!: ?Int64 = None, noack!: Bool = false): ?ArrayList<StreamRead> {
        let __allKeys = ArrayList<String>()
        for (__k in streamsKeys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        if (blockMilliseconds.isSome()) {
            let __r = doExecuteBlockingOn(__peer, { c: SingleClient => c.xreadgroup(group, groupConsumer, streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds, claimMinIdleTime: claimMinIdleTime, noack: noack) })
            markWriteKeysOn(__peer, streamsKeys)
            return __r
        }
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xreadgroup(group, groupConsumer, streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds, claimMinIdleTime: claimMinIdleTime, noack: noack) })
        markWriteKeysOn(__peer, streamsKeys)
        return __r
    }

    public func xrevrange(key: String, end: String, start: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.xrevrange(key, end, start, count: count) })
    }

    public func xsetid(key: String, lastId: String, entriesAdded!: ?Int64 = None, maxDeletedId!: ?String = None): Bool {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xsetid(key, lastId, entriesAdded: entriesAdded, maxDeletedId: maxDeletedId) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func xtrim(key: String, threshold: String, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, limitCount!: ?Int64 = None, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.xtrim(key, threshold, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, limitCount: limitCount, keepref: keepref, delref: delref, acked: acked) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zadd(key: String, scores: Array<(Float64, String)>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false, change!: Bool = false, increment!: Bool = false): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zadd(key, scores, nx: nx, xx: xx, gt: gt, lt: lt, change: change, increment: increment) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zcard(key: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zcard(key) })
    }

    public func zcount(key: String, min: Float64, max: Float64): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zcount(key, min, max) })
    }

    public func zdiff(keys: Array<String>, withscores!: Bool = false): ArrayList<String> {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.zdiff(keys, withscores: withscores) })
    }

    public func zdiffstore(destination: String, keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zdiffstore(destination, keys) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func zincrby(key: String, increment: Float64, member: String): Float64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zincrby(key, increment, member) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zinter(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.zinter(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores) })
    }

    public func zintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.zintercard(keys, limit: limit) })
    }

    public func zinterstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zinterstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func zlexcount(key: String, min: String, max: String): Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zlexcount(key, min, max) })
    }

    public func zmove(source: String, destination: String, min!: Bool = false, max!: Bool = false, byscoreScoreMin!: ?Float64 = None, byscoreScoreMax!: ?Float64 = None, count!: ?Int64 = None): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zmove(source, destination, min: min, max: max, byscoreScoreMin: byscoreScoreMin, byscoreScoreMax: byscoreScoreMax, count: count) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func zmovemember(source: String, destination: String, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false): ArrayList<?String> {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zmovemember(source, destination, membersMembers, nx: nx, xx: xx) })
        markWriteKeyOn(__peer, source)
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func zmpop(keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zmpop(keys, min: min, max: max, count: count) })
        markWriteKeysOn(__peer, keys)
        return __r
    }

    public func zmscore(key: String, members: Array<String>): ArrayList<?Float64> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zmscore(key, members) })
    }

    public func zpopmax(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zpopmax(key, count: count) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zpopmin(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zpopmin(key, count: count) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zrandmember(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrandmember(key) })
    }

    public func zrange(key: String, start: String, stop: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, withscores!: Bool = false): ArrayList<(String, Float64)> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrange(key, start, stop, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount, withscores: withscores) })
    }

    public func zrangebylex(key: String, min: String, max: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrangebylex(key, min, max, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrangebyscore(key: String, min: Float64, max: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<(String, Float64)> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrangebyscore(key, min, max, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrangestore(dst: String, src: String, min: String, max: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): Int64 {
        let __allKeys = ArrayList<String>()
        __allKeys.add(dst)
        __allKeys.add(src)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zrangestore(dst, src, min, max, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount) })
        markWriteKeyOn(__peer, dst)
        return __r
    }

    public func zrank(key: String, member: String): ?Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrank(key, member) })
    }

    public func zrem(key: String, members: Array<String>): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zrem(key, members) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zremrangebylex(key: String, min: String, max: String): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zremrangebylex(key, min, max) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zremrangebyrank(key, start, stop) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zremrangebyscore(key: String, min: Float64, max: Float64): Int64 {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zremrangebyscore(key, min, max) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func zrevrange(key: String, start: Int64, stop: Int64, withscores!: Bool = false): ArrayList<(String, Float64)> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrevrange(key, start, stop, withscores: withscores) })
    }

    public func zrevrangebylex(key: String, max: String, min: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrevrangebylex(key, max, min, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrevrangebyscore(key: String, max: Float64, min: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<(String, Float64)> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrevrangebyscore(key, max, min, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrevrank(key: String, member: String): ?Int64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrevrank(key, member) })
    }

    public func zscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, Float64)>) {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func zscore(key: String, member: String): ?Float64 {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zscore(key, member) })
    }

    public func zunion(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        let __peer = requireSameNode(__allKeys.toArray())
        return doExecuteReadKeysOn(__peer, keys, { c: SingleClient => c.zunion(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores) })
    }

    public func zunionstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.zunionstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func ftConfigGetLegacy(option: String): HashMap<String, String> {
        throw RedisErrorException("_FT.CONFIG GET is not supported on a multi-node pool")
    }

    public func ftConfigHelpLegacy(option: String): HashMap<String, String> {
        throw RedisErrorException("_FT.CONFIG HELP is not supported on a multi-node pool")
    }

    public func ftConfigSetLegacy(option: String, value: String): Bool {
        throw RedisErrorException("_FT.CONFIG SET is not supported on a multi-node pool")
    }

    public func sortStore(key: String, destination: String, byPattern!: ?String = None, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, getPatterns!: Array<String> = [], asc!: Bool = false, desc!: Bool = false, alphaSorting!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key)
        __allKeys.add(destination)
        if (let Some(__p) <- byPattern) {
            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }
        }
        for (__p in getPatterns) {
            if (let Some(__ek) <- externalKeyOfPattern(__p)) { __allKeys.add(__ek) }
        }
        let __peer = requireSameNode(__allKeys.toArray())
        let __r = doExecuteOn(__peer, { c: SingleClient => c.sortStore(key, destination, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
        markWriteKeyOn(__peer, destination)
        return __r
    }

    public func georadiusWithDetail(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<GeoResult> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.georadiusWithDetail(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func geosearchWithDetail(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<GeoResult> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.geosearchWithDetail(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any) })
    }

    public func hrandfieldOne(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hrandfieldOne(key) })
    }

    public func srandmemberOne(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.srandmemberOne(key) })
    }

    public func zrandmemberOne(key: String): ?String {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrandmemberOne(key) })
    }

    public func lpopCount(key: String, count: Int64): ArrayList<String> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.lpopCount(key, count) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func rpopCount(key: String, count: Int64): ArrayList<String> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.rpopCount(key, count) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func spopCount(key: String, count: Int64): ArrayList<String> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.spopCount(key, count) })
        markWriteKeyOn(__peer, key)
        return __r
    }

    public func srandmemberCount(key: String, count: Int64): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.srandmemberCount(key, count) })
    }

    public func hrandfieldCount(key: String, count: Int64): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.hrandfieldCount(key, count) })
    }

    public func zrandmemberCount(key: String, count: Int64): ArrayList<String> {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrandmemberCount(key, count) })
    }

    public func zrankWithScore(key: String, member: String): ?(Int64, Float64) {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrankWithScore(key, member) })
    }

    public func zrevrankWithScore(key: String, member: String): ?(Int64, Float64) {
        let __peer = peerOf(key)
        return doExecuteReadOn(__peer, Some(key), { c: SingleClient => c.zrevrankWithScore(key, member) })
    }

    public func bitfieldOps(key: String, ops: Array<BitfieldOp>): ArrayList<?Int64> {
        let __peer = peerOf(key)
        let __r = doExecuteOn(__peer, { c: SingleClient => c.bitfieldOps(key, ops) })
        markWriteKeyOn(__peer, key)
        return __r
    }

}
