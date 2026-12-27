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
package fountain::f_redis.cluster

import std.collection.{ArrayList, HashMap, HashSet}
import fountain::f_base.UnsafeData
import fountain::f_log.*
import fountain::f_data.json.JsonValue
import fountain::f_redis.exception.UnavailableNodeException
import fountain::f_redis.value.*



import fountain::f_redis.command.*
import fountain::f_redis.exception.{AskRedirectException, BroadcastException, ConnectionException, MovedRedirectException, RedisErrorException}
import fountain::f_redis.ring.externalKeyOfPattern

private let commandLog = LoggerFactory.getLogger('fountain::f_redis.cluster')

extend ClusterClient <: Command {
    /** 有键命令：按槽定位分片（Command），MOVED/ASK/CLUSTERDOWN 按规则处理。 */
    private func doExecuteKeyed<T>(key: String, body: (Command) -> T): T {
        return doExecuteSlot(slotOf(key), body)
    }

    /** 在给定槽的分片上执行：MOVED 用 withRange 更新单槽重路由、ASK 一次性转向、CLUSTERDOWN 刷新重试。 */
    private func doExecuteSlot<T>(slot: Int64, body: (Command) -> T): T {
        var redirects: Int64 = 0
        var current = slot
        while (true) {
            maybeRefreshSlots()
            let shard = shardAt(current)
            try {
                return body(shard)
            } catch (e: Exception) {
                if (let re: RedisErrorException <- e) {
                    let msg = re.message
                    if (msg.startsWith("CLUSTERDOWN")) {
                        redirects += 1
                        let slotForLog = current
                        let attempt = redirects
                        if (redirects > maxRedirects) {
                            commandLog.warn{"cluster CLUSTERDOWN redirect limit exceeded on slot ${slotForLog}: ${msg}"}
                            throw re
                        }
                        commandLog.warn{"cluster CLUSTERDOWN on slot ${slotForLog}, refreshing slot table (redirect ${attempt}/${maxRedirects})"}
                        refreshSlots()
                        continue
                    }
                    match (parseRedirect(msg)) {
                        case Some((moved, newSlot, node)) =>
                            redirects += 1
                            let slotForLog = current
                            let attempt = redirects
                            if (redirects > maxRedirects) {
                                commandLog.warn{"cluster redirect limit exceeded on slot ${slotForLog}: ${msg}"}
                                if (moved) {
                                    throw MovedRedirectException(re.message)
                                }
                                throw AskRedirectException(re.message)
                            }
                            if (moved) {
                                commandLog.debug{"cluster MOVED slot ${slotForLog} -> ${newSlot} @ ${node} (redirect ${attempt}/${maxRedirects})"}
                                updateSlot(newSlot, node)
                                current = newSlot
                            } else {
                                commandLog.debug{"cluster ASK slot ${slotForLog} @ ${node} (redirect ${attempt}/${maxRedirects})"}
                                return executeAsk(node, body)
                            }
                        case None => throw re
                    }
                } else if (let ce: ConnectionException <- e) {
                    refreshSlotsQuietly()
                    throw ce
                } else {
                    throw e
                }
            }
        }
        throw RedisErrorException("unreachable")
    }

    /**
     * 按 pattern 遍历槽表全部主节点删除：每个主节点用节点级 SCAN 扫本节点键，
     * 页内键按槽分组（组内按 1000 键/批）经 doExecuteSlot 删除，避免集群多键 DEL 跨槽报 CROSSSLOT；
     * 单节点失败不中断其余节点，全部尝试后以 BroadcastException 汇总失败。
     */
    public func delKeys(scanSize: Int64, pattern: String): Int64 {
        if (scanSize <= 0) {
            throw RedisErrorException("scanSize must be positive")
        }
        if (isClosed()) {
            throw ConnectionException("cluster client is closed")
        }
        let order = masterNodes()
        var deleted: Int64 = 0
        let failed = ArrayList<(String, String)>()
        for (node in order) {
            try {
                deleted += delKeysOnNode(node, scanSize, pattern)
            } catch (e: Exception) {
                failed.add((node, e.message))
            }
        }
        if (failed.size > 0) {
            let parts = ArrayList<String>()
            for ((node, msg) in failed) {
                parts.add(node + "=" + msg)
            }
            throw BroadcastException("delKeys failed on ${failed.size} node(s): " +
                String.join(parts.toArray(), delimiter: "; "))
        }
        return deleted
    }

    private func delKeysOnNode(node: String, scanSize: Int64, pattern: String): Int64 {
        let batchLimit: Int64 = 1000
        let shard = poolForNode(node)
        var deleted: Int64 = 0
        var cursor: Int64 = 0
        while (true) {
            let (next, keys) = shard.scan(cursor, matchCmdPattern: Some(pattern), count: Some(scanSize), typeCmd: None)
            let rawKeys = keys.unsafeData()
            if (rawKeys.size > 0) {
                let bySlot = HashMap<Int64, ArrayList<String>>()
                for (k in rawKeys) {
                    let slot = slotOf(k)
                    match (bySlot.get(slot)) {
                        case Some(list) => list.add(k)
                        case None =>
                            let list = ArrayList<String>()
                            list.add(k)
                            bySlot[slot] = list
                    }
                }
                for ((slot, list) in bySlot) {
                    let slotKeys = list.unsafeData()
                    var offset: Int64 = 0
                    while (offset < slotKeys.size) {
                        let end = if (offset + batchLimit < slotKeys.size) {
                            offset + batchLimit
                        } else {
                            slotKeys.size
                        }
                        let batch = slotKeys[offset..end]
                        deleted += doExecuteSlot(slot, { s: Command => s.del(batch) })
                        offset = end
                    }
                }
            }
            cursor = next
            if (cursor == 0) {
                break
            }
        }
        return deleted
    }

    public func acl(args: Array<String>): PendingReply {
        throw RedisErrorException("ACL is not supported on a cluster client")
    }

    public func aclCat(category!: ?String = None): ArrayList<String> {
        throw RedisErrorException("ACL CAT is not supported on a cluster client")
    }

    public func aclDeluser(usernames: Array<String>): Int64 {
        throw RedisErrorException("ACL DELUSER is not supported on a cluster client")
    }

    public func aclDryrun(username: String, command: String, args!: Array<String> = []): String {
        throw RedisErrorException("ACL DRYRUN is not supported on a cluster client")
    }

    public func aclGenpass(bits!: ?Int64 = None): String {
        throw RedisErrorException("ACL GENPASS is not supported on a cluster client")
    }

    public func aclGetuser(username: String): ?AclUser {
        throw RedisErrorException("ACL GETUSER is not supported on a cluster client")
    }

    public func aclHelp(): ArrayList<String> {
        throw RedisErrorException("ACL HELP is not supported on a cluster client")
    }

    public func aclList(): ArrayList<String> {
        throw RedisErrorException("ACL LIST is not supported on a cluster client")
    }

    public func aclLoad(): Bool {
        throw RedisErrorException("ACL LOAD is not supported on a cluster client")
    }

    public func aclLog(count!: ?Int64 = None, reset!: Bool = false): ArrayList<HashMap<String, String>> {
        throw RedisErrorException("ACL LOG is not supported on a cluster client")
    }

    public func aclSave(): Bool {
        throw RedisErrorException("ACL SAVE is not supported on a cluster client")
    }

    public func aclSetuser(username: String, rules!: Array<String> = []): Bool {
        throw RedisErrorException("ACL SETUSER is not supported on a cluster client")
    }

    public func aclUsers(): ArrayList<String> {
        throw RedisErrorException("ACL USERS is not supported on a cluster client")
    }

    public func aclWhoami(): String {
        throw RedisErrorException("ACL WHOAMI is not supported on a cluster client")
    }

    public func append(key: String, value: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.append(key, value) })
    }

    public func arcount(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.arcount(key) })
    }

    public func ardel(key: String, indexs: Array<Int64>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.ardel(key, indexs) })
    }

    public func ardelrange(key: String, starts: Array<(Int64, Int64)>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.ardelrange(key, starts) })
    }

    public func arget(key: String, index: Int64): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.arget(key, index) })
    }

    public func argetrange(key: String, start: Int64, end: Int64): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.argetrange(key, start, end) })
    }

    public func argrep(key: String, start: String, end: String, exactString!: ?String = None, matchCmdString!: ?String = None, globPattern!: ?String = None, rePattern!: ?String = None, and!: Bool = false, or!: Bool = false, limit!: ?Int64 = None, withvalues!: Bool = false, nocase!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.argrep(key, start, end, exactString: exactString, matchCmdString: matchCmdString, globPattern: globPattern, rePattern: rePattern, and: and, or: or, limit: limit, withvalues: withvalues, nocase: nocase) })
    }

    public func arinfo(key: String, full!: Bool = false): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.arinfo(key, full: full) })
    }

    public func arinsert(key: String, values: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.arinsert(key, values) })
    }

    public func arlastitems(key: String, count: Int64, rev!: Bool = false): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.arlastitems(key, count, rev: rev) })
    }

    public func arlen(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.arlen(key) })
    }

    public func armget(key: String, indexs: Array<Int64>): ArrayList<?String> {
        return doExecuteKeyed(key, { shard: Command => shard.armget(key, indexs) })
    }

    public func armset(key: String, indexs: Array<(Int64, String)>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.armset(key, indexs) })
    }

    public func arnext(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.arnext(key) })
    }

    public func arop(key: String, start: Int64, end: Int64, sum!: Bool = false, min!: Bool = false, max!: Bool = false, and!: Bool = false, or!: Bool = false, xor!: Bool = false, matchCmdValue!: ?String = None, used!: Bool = false): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.arop(key, start, end, sum: sum, min: min, max: max, and: and, or: or, xor: xor, matchCmdValue: matchCmdValue, used: used) })
    }

    public func arring(key: String, size: Int64, values: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.arring(key, size, values) })
    }

    public func arscan(key: String, start: Int64, end: Int64, limit!: ?Int64 = None): (Int64, ArrayList<String>) {
        return doExecuteKeyed(key, { shard: Command => shard.arscan(key, start, end, limit: limit) })
    }

    public func arseek(key: String, index: Int64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.arseek(key, index) })
    }

    public func arset(key: String, index: Int64, values: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.arset(key, index, values) })
    }

    public func asking(): Bool {
        throw RedisErrorException("ASKING is not supported on a cluster client")
    }

    public func auth(password: String, username!: ?String = None): Bool {
        throw RedisErrorException("AUTH is not supported on a cluster client")
    }

    public func backup(args: Array<String>): PendingReply {
        throw RedisErrorException("BACKUP is not supported on a cluster client")
    }

    public func backupAbort(): Bool {
        throw RedisErrorException("BACKUP ABORT is not supported on a cluster client")
    }

    public func backupCleanup(): Bool {
        throw RedisErrorException("BACKUP CLEANUP is not supported on a cluster client")
    }

    public func backupHelp(): ArrayList<String> {
        throw RedisErrorException("BACKUP HELP is not supported on a cluster client")
    }

    public func backupList(): PendingReply {
        throw RedisErrorException("BACKUP LIST is not supported on a cluster client")
    }

    public func backupSeal(): Bool {
        throw RedisErrorException("BACKUP SEAL is not supported on a cluster client")
    }

    public func backupStart(): Bool {
        throw RedisErrorException("BACKUP START is not supported on a cluster client")
    }

    public func backupStatus(): PendingReply {
        throw RedisErrorException("BACKUP STATUS is not supported on a cluster client")
    }

    public func bfAdd(key: String, item: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.bfAdd(key, item) })
    }

    public func bfCard(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.bfCard(key) })
    }

    public func bfDebug(key: String): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.bfDebug(key) })
    }

    public func bfExists(key: String, item: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.bfExists(key, item) })
    }

    public func bfInfo(key: String, capacityCapcaity!: Bool = false, size!: Bool = false, filters!: Bool = false, items!: Bool = false, expansion!: Bool = false): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.bfInfo(key, capacityCapcaity: capacityCapcaity, size: size, filters: filters, items: items, expansion: expansion) })
    }

    public func bfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, error!: ?Float64 = None, expansion!: ?Int64 = None, nocreate!: Bool = false, nonscaling!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        return doExecuteKeyed(key, { shard: Command => shard.bfInsert(key, items2, capacity: capacity, error: error, expansion: expansion, nocreate: nocreate, nonscaling: nonscaling, items: items) })
    }

    public func bfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.bfLoadchunk(key, iterator, data) })
    }

    public func bfMadd(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecuteKeyed(key, { shard: Command => shard.bfMadd(key, items) })
    }

    public func bfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecuteKeyed(key, { shard: Command => shard.bfMexists(key, items) })
    }

    public func bfReserve(key: String, errorRate: Float64, capacity: Int64, expansion!: ?Int64 = None, nonscaling!: Bool = false): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.bfReserve(key, errorRate, capacity, expansion: expansion, nonscaling: nonscaling) })
    }

    public func bfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        return doExecuteKeyed(key, { shard: Command => shard.bfScandump(key, iterator) })
    }

    public func bgrewriteaof(): Bool {
        throw RedisErrorException("BGREWRITEAOF is not supported on a cluster client")
    }

    public func bgsave(schedule!: Bool = false): Bool {
        throw RedisErrorException("BGSAVE is not supported on a cluster client")
    }

    public func bitconvert(key: String): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.bitconvert(key) })
    }

    public func bitcount(key: String, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.bitcount(key, start: start, end: end, byte: byte, bit: bit) })
    }

    public func bitfield(key: String, getEncoding!: ?String = None, getOffset!: ?Int64 = None, wrap!: Bool = false, sat!: Bool = false, fail!: Bool = false, setEncoding!: ?String = None, setOffset!: ?Int64 = None, setValue!: ?Int64 = None, incrbyEncoding!: ?String = None, incrbyOffset!: ?Int64 = None, incrbyIncrement!: ?Int64 = None): ArrayList<?Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.bitfield(key, getEncoding: getEncoding, getOffset: getOffset, wrap: wrap, sat: sat, fail: fail, setEncoding: setEncoding, setOffset: setOffset, setValue: setValue, incrbyEncoding: incrbyEncoding, incrbyOffset: incrbyOffset, incrbyIncrement: incrbyIncrement) })
    }

    public func bitfieldRo(key: String, encodings!: Array<(String, Int64)> = []): ArrayList<?Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.bitfieldRo(key, encodings: encodings) })
    }

    public func bitop(destkey: String, keys: Array<String>, and!: Bool = false, or!: Bool = false, xor!: Bool = false, not!: Bool = false, diff!: Bool = false, diff1!: Bool = false, andor!: Bool = false, one!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destkey)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.bitop(destkey, keys, and: and, or: or, xor: xor, not: not, diff: diff, diff1: diff1, andor: andor, one: one) })
    }

    public func bitpos(key: String, bit: Int64, start!: ?Int64 = None, end!: ?Int64 = None, byte!: Bool = false, bit2!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.bitpos(key, bit, start: start, end: end, byte: byte, bit2: bit2) })
    }

    public func bitrangeintarray(key: String, start: Int64, end: Int64, byte!: Bool = false, bit!: Bool = false, limitCount!: ?Int64 = None, zeros!: Bool = false): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.bitrangeintarray(key, start, end, byte: byte, bit: bit, limitCount: limitCount, zeros: zeros) })
    }

    public func bitroarop(op: String, destkey: String, keys: Array<String>): PendingReply {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destkey)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.bitroarop(op, destkey, keys) })
    }

    public func bless(args: Array<String>): PendingReply {
        throw RedisErrorException("BLESS is not supported on a cluster client")
    }

    public func blessClear(key: String, noEvict!: Bool = false): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.blessClear(key, noEvict: noEvict) })
    }

    public func blessGet(key: String): String {
        return doExecuteKeyed(key, { shard: Command => shard.blessGet(key) })
    }

    public func blessScan(cursor: Int64, noEvict!: Bool = false, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        throw RedisErrorException("BLESS SCAN is not supported on a cluster client")
    }

    public func blessSet(key: String, noEvict!: Bool = false): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.blessSet(key, noEvict: noEvict) })
    }

    public func blmove(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.blmove(source, destination, timeout, left: left, right: right, left2: left2, right2: right2) })
    }

    public func blmovem(source: String, destination: String, timeout: Duration, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.blmovem(source, destination, timeout, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk) })
    }

    public func blmpop(timeout: Duration, keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.blmpop(timeout, keys, left: left, right: right, count: count) })
    }

    public func blpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.blpop(keys, timeout) })
    }

    public func brpop(keys: Array<String>, timeout: Duration): ?(String, String) {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.brpop(keys, timeout) })
    }

    public func brpoplpush(source: String, destination: String, timeout: Duration): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.brpoplpush(source, destination, timeout) })
    }

    public func bzmove(source: String, destination: String, timeout: Duration, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.bzmove(source, destination, timeout, min: min, max: max, count: count) })
    }

    public func bzmpop(timeout: Duration, keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.bzmpop(timeout, keys, min: min, max: max, count: count) })
    }

    public func bzpopmax(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.bzpopmax(keys, timeout) })
    }

    public func bzpopmin(keys: Array<String>, timeout: Duration): ?(String, Float64) {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.bzpopmin(keys, timeout) })
    }

    public func cfAdd(key: String, item: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cfAdd(key, item) })
    }

    public func cfAddnx(key: String, item: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cfAddnx(key, item) })
    }

    public func cfCompact(key: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cfCompact(key) })
    }

    public func cfCount(key: String, item: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.cfCount(key, item) })
    }

    public func cfDebug(key: String): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.cfDebug(key) })
    }

    public func cfDel(key: String, item: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cfDel(key, item) })
    }

    public func cfExists(key: String, item: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cfExists(key, item) })
    }

    public func cfInfo(key: String): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.cfInfo(key) })
    }

    public func cfInsert(key: String, items2: Array<String>, capacity!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        return doExecuteKeyed(key, { shard: Command => shard.cfInsert(key, items2, capacity: capacity, nocreate: nocreate, items: items) })
    }

    public func cfInsertnx(key: String, items2: Array<String>, capacity!: ?Int64 = None, nocreate!: Bool = false, items!: Bool = false): ArrayList<Bool> {
        return doExecuteKeyed(key, { shard: Command => shard.cfInsertnx(key, items2, capacity: capacity, nocreate: nocreate, items: items) })
    }

    public func cfLoadchunk(key: String, iterator: Int64, data: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cfLoadchunk(key, iterator, data) })
    }

    public func cfMexists(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecuteKeyed(key, { shard: Command => shard.cfMexists(key, items) })
    }

    public func cfReserve(key: String, capacity: Int64, bucketsize!: ?Int64 = None, maxiterations!: ?Int64 = None, expansion!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cfReserve(key, capacity, bucketsize: bucketsize, maxiterations: maxiterations, expansion: expansion) })
    }

    public func cfScandump(key: String, iterator: Int64): (Int64, Array<Byte>) {
        return doExecuteKeyed(key, { shard: Command => shard.cfScandump(key, iterator) })
    }

    public func client(args: Array<String>): PendingReply {
        throw RedisErrorException("CLIENT is not supported on a cluster client")
    }

    public func clientCaching(yes!: Bool = false, no!: Bool = false): Bool {
        throw RedisErrorException("CLIENT CACHING is not supported on a cluster client")
    }

    public func clientGetname(): ?String {
        throw RedisErrorException("CLIENT GETNAME is not supported on a cluster client")
    }

    public func clientGetredir(): Int64 {
        throw RedisErrorException("CLIENT GETREDIR is not supported on a cluster client")
    }

    public func clientHelp(): ArrayList<String> {
        throw RedisErrorException("CLIENT HELP is not supported on a cluster client")
    }

    public func clientId(): Int64 {
        throw RedisErrorException("CLIENT ID is not supported on a cluster client")
    }

    public func clientInfo(): String {
        throw RedisErrorException("CLIENT INFO is not supported on a cluster client")
    }

    public func clientKill(oldFormat!: ?String = None, idClientId!: ?Int64 = None, normal!: Bool = false, master!: Bool = false, slave!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, username!: ?String = None, addr!: ?String = None, laddr!: ?String = None, yes!: Bool = false, no!: Bool = false, maxage!: ?Int64 = None): Int64 {
        throw RedisErrorException("CLIENT KILL is not supported on a cluster client")
    }

    public func clientList(normal!: Bool = false, master!: Bool = false, replica!: Bool = false, pubsub!: Bool = false, idClientIds!: Array<Int64> = []): String {
        throw RedisErrorException("CLIENT LIST is not supported on a cluster client")
    }

    public func clientNoEvict(on!: Bool = false, off!: Bool = false): Bool {
        throw RedisErrorException("CLIENT NO-EVICT is not supported on a cluster client")
    }

    public func clientNoTouch(on!: Bool = false, off!: Bool = false): Bool {
        throw RedisErrorException("CLIENT NO-TOUCH is not supported on a cluster client")
    }

    public func clientPause(timeout: Duration, write!: Bool = false, all!: Bool = false): Bool {
        throw RedisErrorException("CLIENT PAUSE is not supported on a cluster client")
    }

    public func clientReply(on!: Bool = false, off!: Bool = false, skip!: Bool = false): Bool {
        throw RedisErrorException("CLIENT REPLY is not supported on a cluster client")
    }

    public func clientSetinfo(libname!: ?String = None, libver!: ?String = None): Bool {
        throw RedisErrorException("CLIENT SETINFO is not supported on a cluster client")
    }

    public func clientSetname(connectionName: String): Bool {
        throw RedisErrorException("CLIENT SETNAME is not supported on a cluster client")
    }

    public func clientTracking(on!: Bool = false, off!: Bool = false, redirectClientId!: ?Int64 = None, prefixs!: Array<String> = [], bcast!: Bool = false, optin!: Bool = false, optout!: Bool = false, noloop!: Bool = false): Bool {
        throw RedisErrorException("CLIENT TRACKING is not supported on a cluster client")
    }

    public func clientTrackinginfo(): HashMap<String, String> {
        throw RedisErrorException("CLIENT TRACKINGINFO is not supported on a cluster client")
    }

    public func clientUnblock(clientId: Int64, timeout!: Bool = false, error!: Bool = false): Int64 {
        throw RedisErrorException("CLIENT UNBLOCK is not supported on a cluster client")
    }

    public func clientUnpause(): Bool {
        throw RedisErrorException("CLIENT UNPAUSE is not supported on a cluster client")
    }

    public func cluster(args: Array<String>): PendingReply {
        throw RedisErrorException("CLUSTER is not supported on a cluster client")
    }

    public func clusterAddslots(slots: Array<Int64>): Bool {
        throw RedisErrorException("CLUSTER ADDSLOTS is not supported on a cluster client")
    }

    public func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        throw RedisErrorException("CLUSTER ADDSLOTSRANGE is not supported on a cluster client")
    }

    public func clusterBumpepoch(): String {
        throw RedisErrorException("CLUSTER BUMPEPOCH is not supported on a cluster client")
    }

    public func clusterCountFailureReports(nodeId: String): Int64 {
        throw RedisErrorException("CLUSTER COUNT-FAILURE-REPORTS is not supported on a cluster client")
    }

    public func clusterCountkeysinslot(slot: Int64): Int64 {
        throw RedisErrorException("CLUSTER COUNTKEYSINSLOT is not supported on a cluster client")
    }

    public func clusterDelslots(slots: Array<Int64>): Bool {
        throw RedisErrorException("CLUSTER DELSLOTS is not supported on a cluster client")
    }

    public func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): Bool {
        throw RedisErrorException("CLUSTER DELSLOTSRANGE is not supported on a cluster client")
    }

    public func clusterFailover(force!: Bool = false, takeover!: Bool = false): Bool {
        throw RedisErrorException("CLUSTER FAILOVER is not supported on a cluster client")
    }

    public func clusterFlushslots(): Bool {
        throw RedisErrorException("CLUSTER FLUSHSLOTS is not supported on a cluster client")
    }

    public func clusterForget(nodeId: String): Bool {
        throw RedisErrorException("CLUSTER FORGET is not supported on a cluster client")
    }

    public func clusterGetkeysinslot(slot: Int64, count: Int64): ArrayList<String> {
        throw RedisErrorException("CLUSTER GETKEYSINSLOT is not supported on a cluster client")
    }

    public func clusterHelp(): ArrayList<String> {
        throw RedisErrorException("CLUSTER HELP is not supported on a cluster client")
    }

    public func clusterInfo(): String {
        throw RedisErrorException("CLUSTER INFO is not supported on a cluster client")
    }

    public func clusterKeyslot(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.clusterKeyslot(key) })
    }

    public func clusterLinks(): PendingReply {
        throw RedisErrorException("CLUSTER LINKS is not supported on a cluster client")
    }

    public func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64 = None): Bool {
        throw RedisErrorException("CLUSTER MEET is not supported on a cluster client")
    }

    public func clusterMigration(startSlots!: Array<(Int64, Int64)> = [], idTaskId!: ?String = None, all!: Bool = false, idTaskId2!: ?String = None, all2!: Bool = false): PendingReply {
        throw RedisErrorException("CLUSTER MIGRATION is not supported on a cluster client")
    }

    public func clusterMyid(): String {
        throw RedisErrorException("CLUSTER MYID is not supported on a cluster client")
    }

    public func clusterMyshardid(): String {
        throw RedisErrorException("CLUSTER MYSHARDID is not supported on a cluster client")
    }

    public func clusterNodes(): String {
        throw RedisErrorException("CLUSTER NODES is not supported on a cluster client")
    }

    public func clusterReplicas(nodeId: String): ArrayList<ClusterNode> {
        throw RedisErrorException("CLUSTER REPLICAS is not supported on a cluster client")
    }

    public func clusterReplicate(nodeId: String): Bool {
        throw RedisErrorException("CLUSTER REPLICATE is not supported on a cluster client")
    }

    public func clusterReset(hard!: Bool = false, soft!: Bool = false): Bool {
        throw RedisErrorException("CLUSTER RESET is not supported on a cluster client")
    }

    public func clusterSaveconfig(): Bool {
        throw RedisErrorException("CLUSTER SAVECONFIG is not supported on a cluster client")
    }

    public func clusterSetConfigEpoch(configEpoch: Int64): Bool {
        throw RedisErrorException("CLUSTER SET-CONFIG-EPOCH is not supported on a cluster client")
    }

    public func clusterSetslot(slot: Int64, importing!: ?String = None, migrating!: ?String = None, node!: ?String = None, stable!: Bool = false): Bool {
        throw RedisErrorException("CLUSTER SETSLOT is not supported on a cluster client")
    }

    public func clusterShards(): PendingReply {
        throw RedisErrorException("CLUSTER SHARDS is not supported on a cluster client")
    }

    public func clusterSlaves(nodeId: String): ArrayList<ClusterNode> {
        throw RedisErrorException("CLUSTER SLAVES is not supported on a cluster client")
    }

    public func clusterSlotStats(slotsrangeStartSlot!: ?Int64 = None, slotsrangeEndSlot!: ?Int64 = None, orderbyMetric!: ?String = None, orderbyLimit!: ?Int64 = None, orderbyAsc!: Bool = false, orderbyDesc!: Bool = false): PendingReply {
        throw RedisErrorException("CLUSTER SLOT-STATS is not supported on a cluster client")
    }

    public func clusterSlots(): ArrayList<ClusterSlot> {
        throw RedisErrorException("CLUSTER SLOTS is not supported on a cluster client")
    }

    public func clusterSyncslots(syncTaskId!: ?String = None, syncStartSlots!: Array<(Int64, Int64)> = [], rdbchannelTaskId!: ?String = None, snapshotEof!: Bool = false, streamEof!: Bool = false, ackState!: ?String = None, ackOffset!: ?Int64 = None, failError!: ?String = None, confOptions!: Array<String> = [], confValues!: Array<String> = []): Bool {
        throw RedisErrorException("CLUSTER SYNCSLOTS is not supported on a cluster client")
    }

    public func cmsIncrby(key: String, items: Array<(String, Int64)>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.cmsIncrby(key, items) })
    }

    public func cmsInfo(key: String): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.cmsInfo(key) })
    }

    public func cmsInitbydim(key: String, width: Int64, depth: Int64, cellSizeSize!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cmsInitbydim(key, width, depth, cellSizeSize: cellSizeSize) })
    }

    public func cmsInitbyprob(key: String, error: Float64, probability: Float64, cellSizeSize!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.cmsInitbyprob(key, error, probability, cellSizeSize: cellSizeSize) })
    }

    public func cmsMerge(key: String, sources: Array<String>, weightsWeights!: Array<Float64> = []): Bool {
        let __allKeys = ArrayList<String>()
        for (__k in sources) { __allKeys.add(__k) }
        __allKeys.add(key)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.cmsMerge(key, sources, weightsWeights: weightsWeights) })
    }

    public func cmsQuery(key: String, items: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.cmsQuery(key, items) })
    }

    public func command(args: Array<String>): PendingReply {
        throw RedisErrorException("COMMAND is not supported on a cluster client")
    }

    public func commandCount(): Int64 {
        throw RedisErrorException("COMMAND COUNT is not supported on a cluster client")
    }

    public func commandDocs(commandNames!: Array<String> = []): PendingReply {
        throw RedisErrorException("COMMAND DOCS is not supported on a cluster client")
    }

    public func commandGetkeys(command: String, args!: Array<String> = []): ArrayList<String> {
        throw RedisErrorException("COMMAND GETKEYS is not supported on a cluster client")
    }

    public func commandGetkeysandflags(command: String, args!: Array<String> = []): PendingReply {
        throw RedisErrorException("COMMAND GETKEYSANDFLAGS is not supported on a cluster client")
    }

    public func commandHelp(): ArrayList<String> {
        throw RedisErrorException("COMMAND HELP is not supported on a cluster client")
    }

    public func commandInfo(commandNames!: Array<String> = []): PendingReply {
        throw RedisErrorException("COMMAND INFO is not supported on a cluster client")
    }

    public func commandList(moduleName!: ?String = None, aclcatCategory!: ?String = None, pattern!: ?String = None): ArrayList<String> {
        throw RedisErrorException("COMMAND LIST is not supported on a cluster client")
    }

    public func config(args: Array<String>): PendingReply {
        throw RedisErrorException("CONFIG is not supported on a cluster client")
    }

    public func configGet(parameters: Array<String>): HashMap<String, String> {
        throw RedisErrorException("CONFIG GET is not supported on a cluster client")
    }

    public func configHelp(): ArrayList<String> {
        throw RedisErrorException("CONFIG HELP is not supported on a cluster client")
    }

    public func configResetstat(): Bool {
        throw RedisErrorException("CONFIG RESETSTAT is not supported on a cluster client")
    }

    public func configRewrite(): Bool {
        throw RedisErrorException("CONFIG REWRITE is not supported on a cluster client")
    }

    public func configSet(parameters: Array<(String, String)>): Bool {
        throw RedisErrorException("CONFIG SET is not supported on a cluster client")
    }

    public func copy(source: String, destination: String, dbDestinationDb!: ?Int64 = None, replace!: Bool = false): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.copy(source, destination, dbDestinationDb: dbDestinationDb, replace: replace) })
    }

    public func debug(args: Array<String>): PendingReply {
        throw RedisErrorException("DEBUG is not supported on a cluster client")
    }

    public func decr(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.decr(key) })
    }

    public func decrby(key: String, decrement: Int64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.decrby(key, decrement) })
    }

    public func del(keys: Array<String>): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.del(keys) })
    }

    public func delex(key: String, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.delex(key, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest) })
    }

    public func digest(key: String): String {
        return doExecuteKeyed(key, { shard: Command => shard.digest(key) })
    }

    public func discard(): Bool {
        throw RedisErrorException("DISCARD is not supported on a cluster client")
    }

    public func dump(key: String): String {
        return doExecuteKeyed(key, { shard: Command => shard.dump(key) })
    }

    public func echo(message: String): String {
        throw RedisErrorException("ECHO is not supported on a cluster client")
    }

    public func eval(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.eval(script, keys: keys, args: args) })
    }

    public func evalsha(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.evalsha(sha1, keys: keys, args: args) })
    }

    public func evalshaRo(sha1: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.evalshaRo(sha1, keys: keys, args: args) })
    }

    public func evalRo(script: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.evalRo(script, keys: keys, args: args) })
    }

    public func exec(): PendingReply {
        throw RedisErrorException("EXEC is not supported on a cluster client")
    }

    public func exists(keys: Array<String>): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.exists(keys) })
    }

    public func expire(key: String, seconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.expire(key, seconds, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func expireat(key: String, unixTimeSeconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.expireat(key, unixTimeSeconds, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func expiretime(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.expiretime(key) })
    }

    public func failover(toHost!: ?String = None, toPort!: ?Int64 = None, toForce!: Bool = false, abort!: Bool = false, timeoutMilliseconds!: ?Int64 = None): Bool {
        throw RedisErrorException("FAILOVER is not supported on a cluster client")
    }

    public func fcall(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.fcall(function, keys: keys, args: args) })
    }

    public func fcallRo(function: String, keys!: Array<String> = [], args!: Array<String> = []): LuaValue {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.fcallRo(function, keys: keys, args: args) })
    }

    public func flushdb(async!: Bool = false, sync!: Bool = false): Bool {
        throw RedisErrorException("FLUSHDB is not supported on a cluster client")
    }

    public func ftAggregate(index: String, query: String, verbatim!: Bool = false, counts!: Array<(String, String)> = [], timeout!: ?Duration = None, loadall!: Bool = false, groupbyNargs!: ?Int64 = None, propertys!: Array<String> = [], reduceCount!: Bool = false, reduceCountDistinct!: Bool = false, reduceCountDistinctish!: Bool = false, reduceSum!: Bool = false, reduceMin!: Bool = false, reduceMax!: Bool = false, reduceAvg!: Bool = false, reduceStddev!: Bool = false, reduceQuantile!: Bool = false, reduceTolist!: Bool = false, reduceFirstValue!: Bool = false, reduceRandomSample!: Bool = false, reduceNargs!: ?Int64 = None, reduceArgs!: Array<String> = [], collectNargs!: ?Int64 = None, fieldsFields!: Array<String> = [], collectFieldsall!: Bool = false, sortbyNargs!: ?Int64 = None, sortbyField!: ?String = None, sortbyAsc!: Bool = false, sortbyDesc!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, collectDistinct!: Bool = false, reduceAsCmdName!: ?String = None, sortbyNargs2!: ?Int64 = None, property!: ?String = None, asc!: Bool = false, desc!: Bool = false, maxNum!: ?Int64 = None, asCmdName!: ?String = None, limitOffset2!: ?Int64 = None, limitNum!: ?Int64 = None, filter!: ?String = None, withcursorCountReadSize!: ?Int64 = None, withcursorMaxidleIdleTime!: ?Int64 = None, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], dialect!: ?Int64 = None): ArrayList<HashMap<String, String>> {
        throw RedisErrorException("FT.AGGREGATE is not supported on a cluster client")
    }

    public func ftAliasadd(alias: String, index: String): Bool {
        throw RedisErrorException("FT.ALIASADD is not supported on a cluster client")
    }

    public func ftAliasdel(alias: String): Bool {
        throw RedisErrorException("FT.ALIASDEL is not supported on a cluster client")
    }

    public func ftAliaslist(index: String): ArrayList<String> {
        throw RedisErrorException("FT.ALIASLIST is not supported on a cluster client")
    }

    public func ftAliasupdate(alias: String, index: String): Bool {
        throw RedisErrorException("FT.ALIASUPDATE is not supported on a cluster client")
    }

    public func ftAlter(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        throw RedisErrorException("FT.ALTER is not supported on a cluster client")
    }

    public func ftConfigGet(option: String): HashMap<String, String> {
        throw RedisErrorException("FT.CONFIG GET is not supported on a cluster client")
    }

    public func ftConfigHelp(option: String): HashMap<String, String> {
        throw RedisErrorException("FT.CONFIG HELP is not supported on a cluster client")
    }

    public func ftConfigSet(option: String, value: String): Bool {
        throw RedisErrorException("FT.CONFIG SET is not supported on a cluster client")
    }

    public func ftCreate(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, indexempty!: Bool = false, indexmissing!: Bool = false, sortableUNF!: Bool = false, noindex!: Bool = false): Bool {
        throw RedisErrorException("FT.CREATE is not supported on a cluster client")
    }

    public func ftCursorDel(index: String, cursorId: Int64): Int64 {
        throw RedisErrorException("FT.CURSOR DEL is not supported on a cluster client")
    }

    public func ftCursorRead(index: String, cursorId: Int64, countReadSize!: ?Int64 = None): PendingReply {
        throw RedisErrorException("FT.CURSOR READ is not supported on a cluster client")
    }

    public func ftDictadd(dict: String, terms: Array<String>): Int64 {
        throw RedisErrorException("FT.DICTADD is not supported on a cluster client")
    }

    public func ftDictdel(dict: String, terms: Array<String>): Int64 {
        throw RedisErrorException("FT.DICTDEL is not supported on a cluster client")
    }

    public func ftDictdump(dict: String): ArrayList<String> {
        throw RedisErrorException("FT.DICTDUMP is not supported on a cluster client")
    }

    public func ftDropindex(index: String, ddDeleteDocs!: Bool = false): Bool {
        throw RedisErrorException("FT.DROPINDEX is not supported on a cluster client")
    }

    public func ftExplain(index: String, query: String, dialect!: ?Int64 = None): String {
        throw RedisErrorException("FT.EXPLAIN is not supported on a cluster client")
    }

    public func ftExplaincli(index: String, query: String, dialect!: ?Int64 = None): ArrayList<String> {
        throw RedisErrorException("FT.EXPLAINCLI is not supported on a cluster client")
    }

    public func ftHybrid(index: String, searchQuery: String, vsimField: String, vsimVector: String, searchScorer!: ?String = None, searchYieldScoreAs!: ?String = None, knnCount!: ?Int64 = None, knnK!: ?Int64 = None, knnEfRuntime!: ?Int64 = None, knnRerank!: ?String = None, knnShardKRatio!: ?Float64 = None, knnYieldScoreAs!: ?String = None, rangeCount!: ?Int64 = None, rangeRadius!: ?Float64 = None, rangeEpsilon!: ?Float64 = None, rangeRerank!: ?String = None, rangeYieldScoreAs!: ?String = None, filterCount!: ?Int64 = None, filterExpression!: ?String = None, filterAdhoc!: Bool = false, batchesBatchSizeValue!: ?Int64 = None, rrfCount!: ?Int64 = None, rrfConstant!: ?Float64 = None, rrfWindow!: ?Int64 = None, linearCount!: ?Int64 = None, linearAlpha!: ?Float64 = None, linearBeta!: ?Float64 = None, linearWindow!: ?Int64 = None, combineYieldScoreAs!: ?String = None, limitOffset!: ?Int64 = None, limitNum!: ?Int64 = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, nosort!: Bool = false, explainscore!: Bool = false, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], timeout!: ?Duration = None, format!: ?String = None, counts!: Array<(String, String)> = [], loadall!: Bool = false, groupbyPropertys!: Array<String> = [], reduceCount!: Bool = false, reduceCountDistinct!: Bool = false, reduceCountDistinctish!: Bool = false, reduceSum!: Bool = false, reduceMin!: Bool = false, reduceMax!: Bool = false, reduceAvg!: Bool = false, reduceStddev!: Bool = false, reduceQuantile!: Bool = false, reduceTolist!: Bool = false, reduceFirstValue!: Bool = false, reduceRandomSample!: Bool = false, reduceNargs!: ?Int64 = None, reduceArgs!: Array<String> = [], collectNargs!: ?Int64 = None, fieldsFields!: Array<String> = [], collectFieldsall!: Bool = false, sortbyNargs!: ?Int64 = None, sortbyField!: ?String = None, sortbyAsc!: Bool = false, sortbyDesc!: Bool = false, limitOffset2!: ?Int64 = None, limitCount!: ?Int64 = None, collectDistinct!: Bool = false, reduceAsCmdName!: ?String = None, asCmdName!: ?String = None, filter!: ?String = None): PendingReply {
        throw RedisErrorException("FT.HYBRID is not supported on a cluster client")
    }

    public func ftInfo(index: String): HashMap<String, String> {
        throw RedisErrorException("FT.INFO is not supported on a cluster client")
    }

    public func ftProfile(index: String, query: String, search!: Bool = false, aggregate!: Bool = false, hybrid!: Bool = false, limited!: Bool = false, queryword!: Bool = false): PendingReply {
        throw RedisErrorException("FT.PROFILE is not supported on a cluster client")
    }

    public func ftSearch(index: String, query: String, nocontent!: Bool = false, verbatim!: Bool = false, nostopwords!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, withsortkeys!: Bool = false, filters!: Array<(String, Float64, Float64)> = [], geofilterGeoField!: ?String = None, lon!: ?Float64 = None, lat!: ?Float64 = None, radius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, mi!: Bool = false, ft!: Bool = false, counts!: Array<(String, String)> = [], counts2!: Array<(String, String)> = [], returnCmdCount!: ?String = None, identifiers!: Array<(String, String)> = [], summarizeCounts!: Array<(String, String)> = [], summarizeFragsNum!: ?Int64 = None, summarizeLenFragsize!: ?Int64 = None, summarizeSeparator!: ?String = None, highlightCounts!: Array<(String, String)> = [], tagsOpen!: ?String = None, tagsClose!: ?String = None, slop!: ?Int64 = None, timeout!: ?Duration = None, inorder!: Bool = false, language!: ?String = None, expander!: ?String = None, scorer!: ?String = None, explainscore!: Bool = false, payload!: ?String = None, sortby!: ?String = None, asc!: Bool = false, desc!: Bool = false, limitOffset!: ?Int64 = None, limitNum!: ?Int64 = None, paramsNargs!: ?Int64 = None, paramsNames!: Array<(String, String)> = [], dialect!: ?Int64 = None): SearchResult {
        throw RedisErrorException("FT.SEARCH is not supported on a cluster client")
    }

    public func ftSpellcheck(index: String, query: String, distance!: ?Int64 = None, termsInclude!: Bool = false, termsExclude!: Bool = false, termsDictionary!: ?String = None, terms!: Array<String> = [], dialect!: ?Int64 = None): PendingReply {
        throw RedisErrorException("FT.SPELLCHECK is not supported on a cluster client")
    }

    public func ftSugadd(key: String, string: String, score: Float64, incr!: Bool = false, payload!: ?String = None): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.ftSugadd(key, string, score, incr: incr, payload: payload) })
    }

    public func ftSugdel(key: String, string: String): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.ftSugdel(key, string) })
    }

    public func ftSugget(key: String, prefix: String, fuzzy!: Bool = false, withscores!: Bool = false, withpayloads!: Bool = false, max!: ?Int64 = None): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.ftSugget(key, prefix, fuzzy: fuzzy, withscores: withscores, withpayloads: withpayloads, max: max) })
    }

    public func ftSuglen(key: String): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.ftSuglen(key) })
    }

    public func ftSyndump(index: String): PendingReply {
        throw RedisErrorException("FT.SYNDUMP is not supported on a cluster client")
    }

    public func ftSynupdate(index: String, synonymGroupId: String, terms: Array<String>, skipinitialscan!: Bool = false): Bool {
        throw RedisErrorException("FT.SYNUPDATE is not supported on a cluster client")
    }

    public func ftTagvals(index: String, fieldName: String): ArrayList<String> {
        throw RedisErrorException("FT.TAGVALS is not supported on a cluster client")
    }

    public func ftAliasaddifnx(alias: String, index: String): Bool {
        throw RedisErrorException("FT._ALIASADDIFNX is not supported on a cluster client")
    }

    public func ftAliasdelifx(alias: String): Bool {
        throw RedisErrorException("FT._ALIASDELIFX is not supported on a cluster client")
    }

    public func ftAlterifnx(index: String, field: String, options: String, skipinitialscan!: Bool = false, schema!: Bool = false, add!: Bool = false): Bool {
        throw RedisErrorException("FT._ALTERIFNX is not supported on a cluster client")
    }

    public func ftCreateifnx(index: String, fieldName: String, hash!: Bool = false, json!: Bool = false, enable!: Bool = false, disable!: Bool = false, prefixs!: Array<String> = [], filter!: ?String = None, languageDefaultLang!: ?String = None, languageFieldLangAttribute!: ?String = None, scoreDefaultScore!: ?Float64 = None, scoreFieldScoreAttribute!: ?String = None, payloadFieldPayloadAttribute!: ?String = None, maxtextfields!: Bool = false, temporarySeconds!: ?Float64 = None, nooffsets!: Bool = false, nohl!: Bool = false, nofields!: Bool = false, nofreqs!: Bool = false, stopwordsStopwords!: Array<String> = [], skipinitialscan!: Bool = false, schema!: Bool = false, asCmdAlias!: ?String = None, text!: Bool = false, tag!: Bool = false, numeric!: Bool = false, geo!: Bool = false, geoshape!: Bool = false, vector!: Bool = false, withsuffixtrie!: Bool = false, indexempty!: Bool = false, indexmissing!: Bool = false, sortableUNF!: Bool = false, noindex!: Bool = false): Bool {
        throw RedisErrorException("FT._CREATEIFNX is not supported on a cluster client")
    }

    public func ftDropindexifx(index: String, ddDeleteDocs!: Bool = false): Bool {
        throw RedisErrorException("FT._DROPINDEXIFX is not supported on a cluster client")
    }

    public func ftList(withclusterstate!: Bool = false): ArrayList<String> {
        throw RedisErrorException("FT._LIST is not supported on a cluster client")
    }

    public func function(args: Array<String>): PendingReply {
        throw RedisErrorException("FUNCTION is not supported on a cluster client")
    }

    public func functionDelete(libraryName: String): Bool {
        throw RedisErrorException("FUNCTION DELETE is not supported on a cluster client")
    }

    public func functionDump(): Array<Byte> {
        throw RedisErrorException("FUNCTION DUMP is not supported on a cluster client")
    }

    public func functionFlush(async!: Bool = false, sync!: Bool = false): Bool {
        throw RedisErrorException("FUNCTION FLUSH is not supported on a cluster client")
    }

    public func functionHelp(): ArrayList<String> {
        throw RedisErrorException("FUNCTION HELP is not supported on a cluster client")
    }

    public func functionKill(): Bool {
        throw RedisErrorException("FUNCTION KILL is not supported on a cluster client")
    }

    public func functionList(libraryNamePattern!: ?String = None, withcode!: Bool = false): ArrayList<HashMap<String, String>> {
        throw RedisErrorException("FUNCTION LIST is not supported on a cluster client")
    }

    public func functionLoad(functionCode: String, replace!: Bool = false): String {
        throw RedisErrorException("FUNCTION LOAD is not supported on a cluster client")
    }

    public func functionRestore(serializedValue: String, flush!: Bool = false, append!: Bool = false, replace!: Bool = false): Bool {
        throw RedisErrorException("FUNCTION RESTORE is not supported on a cluster client")
    }

    public func functionStats(): HashMap<String, String> {
        throw RedisErrorException("FUNCTION STATS is not supported on a cluster client")
    }

    public func geoadd(key: String, datas: Array<(Float64, Float64, String)>, nx!: Bool = false, xx!: Bool = false, change!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.geoadd(key, datas, nx: nx, xx: xx, change: change) })
    }

    public func geodist(key: String, member1: String, member2: String, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false): ?Float64 {
        return doExecuteKeyed(key, { shard: Command => shard.geodist(key, member1, member2, m: m, km: km, ft: ft, mi: mi) })
    }

    public func geohash(key: String, members!: Array<String> = []): ArrayList<?String> {
        return doExecuteKeyed(key, { shard: Command => shard.geohash(key, members: members) })
    }

    public func geopos(key: String, members!: Array<String> = []): ArrayList<?(Float64, Float64)> {
        return doExecuteKeyed(key, { shard: Command => shard.geopos(key, members: members) })
    }

    public func georadius(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.georadius(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusbymember(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.georadiusbymember(key, member, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusbymemberRo(key: String, member: String, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.georadiusbymemberRo(key, member, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func georadiusRo(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.georadiusRo(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func geosearch(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.geosearch(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any) })
    }

    public func geosearchstore(destination: String, source: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false, storedist!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        __allKeys.add(destination)
        __allKeys.add(source)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.geosearchstore(destination, source, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any, storedist: storedist) })
    }

    public func get(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.get(key) })
    }

    public func getbit(key: String, offset: Int64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.getbit(key, offset) })
    }

    public func getdel(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.getdel(key) })
    }

    public func getex(key: String, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.getex(key, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist) })
    }

    public func getrange(key: String, start: Int64, end: Int64): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.getrange(key, start, end) })
    }

    public func getset(key: String, value: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.getset(key, value) })
    }

    public func hdel(key: String, fields: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.hdel(key, fields) })
    }

    public func hello(protover!: ?Int64 = None, authUsername!: ?String = None, authPassword!: ?String = None, setnameClientname!: ?String = None): HashMap<String, String> {
        throw RedisErrorException("HELLO is not supported on a cluster client")
    }

    public func hexists(key: String, field: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.hexists(key, field) })
    }

    public func hexpire(key: String, seconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.hexpire(key, seconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func hexpireat(key: String, unixTimeSeconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.hexpireat(key, unixTimeSeconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func hexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.hexpiretime(key, fieldsFields) })
    }

    public func hget(key: String, field: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.hget(key, field) })
    }

    public func hgetall(key: String): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.hgetall(key) })
    }

    public func hgetdel(key: String, fieldsFields: Array<String>): ArrayList<?String> {
        return doExecuteKeyed(key, { shard: Command => shard.hgetdel(key, fieldsFields) })
    }

    public func hgetex(key: String, fieldsFields: Array<String>, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false): ArrayList<?String> {
        return doExecuteKeyed(key, { shard: Command => shard.hgetex(key, fieldsFields, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist) })
    }

    public func himport(args: Array<String>): PendingReply {
        throw RedisErrorException("HIMPORT is not supported on a cluster client")
    }

    public func himportDiscard(fieldsetName: String): PendingReply {
        throw RedisErrorException("HIMPORT DISCARD is not supported on a cluster client")
    }

    public func himportDiscardall(): PendingReply {
        throw RedisErrorException("HIMPORT DISCARDALL is not supported on a cluster client")
    }

    public func himportPrepare(fieldsetName: String, fields: Array<String>): PendingReply {
        throw RedisErrorException("HIMPORT PREPARE is not supported on a cluster client")
    }

    public func himportSet(key: String, fieldsetName: String, values: Array<String>): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.himportSet(key, fieldsetName, values) })
    }

    public func hincrby(key: String, field: String, increment: Int64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.hincrby(key, field, increment) })
    }

    public func hincrbyfloat(key: String, field: String, increment: Float64): Float64 {
        return doExecuteKeyed(key, { shard: Command => shard.hincrbyfloat(key, field, increment) })
    }

    public func hkeys(key: String): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.hkeys(key) })
    }

    public func hlen(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.hlen(key) })
    }

    public func hmget(key: String, fields: Array<String>): ArrayList<?String> {
        return doExecuteKeyed(key, { shard: Command => shard.hmget(key, fields) })
    }

    public func hmset(key: String, fields: Array<(String, String)>): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.hmset(key, fields) })
    }

    public func hotkeys(args: Array<String>): PendingReply {
        throw RedisErrorException("HOTKEYS is not supported on a cluster client")
    }

    public func hotkeysGet(): ArrayList<(String, Int64)> {
        throw RedisErrorException("HOTKEYS GET is not supported on a cluster client")
    }

    public func hotkeysHelp(): ArrayList<String> {
        throw RedisErrorException("HOTKEYS HELP is not supported on a cluster client")
    }

    public func hotkeysReset(): Bool {
        throw RedisErrorException("HOTKEYS RESET is not supported on a cluster client")
    }

    public func hotkeysStart(metricsCount: Int64, metricsCpu!: Bool = false, metricsNet!: Bool = false, countK!: ?Int64 = None, durationSeconds!: ?Int64 = None, sampleRatio!: ?Int64 = None, slotsSlots!: Array<Int64> = []): Bool {
        throw RedisErrorException("HOTKEYS START is not supported on a cluster client")
    }

    public func hotkeysStop(): Bool {
        throw RedisErrorException("HOTKEYS STOP is not supported on a cluster client")
    }

    public func hpersist(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.hpersist(key, fieldsFields) })
    }

    public func hpexpire(key: String, milliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.hpexpire(key, milliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func hpexpireat(key: String, unixTimeMilliseconds: Int64, fieldsFields: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.hpexpireat(key, unixTimeMilliseconds, fieldsFields, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func hpexpiretime(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.hpexpiretime(key, fieldsFields) })
    }

    public func hpttl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.hpttl(key, fieldsFields) })
    }

    public func hrandfield(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.hrandfield(key) })
    }

    public func hscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, String)>) {
        return doExecuteKeyed(key, { shard: Command => shard.hscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func hset(key: String, fields: Array<(String, String)>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.hset(key, fields) })
    }

    public func hsetex(key: String, fields: Array<(String, String)>, fnx!: Bool = false, fxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.hsetex(key, fields, fnx: fnx, fxx: fxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
    }

    public func hsetnx(key: String, field: String, value: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.hsetnx(key, field, value) })
    }

    public func hstrlen(key: String, field: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.hstrlen(key, field) })
    }

    public func httl(key: String, fieldsFields: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.httl(key, fieldsFields) })
    }

    public func hvals(key: String): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.hvals(key) })
    }

    public func incr(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.incr(key) })
    }

    public func incrby(key: String, increment: Int64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.incrby(key, increment) })
    }

    public func incrbyfloat(key: String, increment: Float64): Float64 {
        return doExecuteKeyed(key, { shard: Command => shard.incrbyfloat(key, increment) })
    }

    public func increx(key: String, byfloatFloat!: ?Float64 = None, byintInteger!: ?Int64 = None, saturate!: Bool = false, lboundLowerbound!: ?String = None, uboundUpperbound!: ?String = None, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, persist!: Bool = false, enx!: Bool = false): ?Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.increx(key, byfloatFloat: byfloatFloat, byintInteger: byintInteger, saturate: saturate, lboundLowerbound: lboundLowerbound, uboundUpperbound: uboundUpperbound, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, persist: persist, enx: enx) })
    }

    public func info(sections!: Array<String> = []): String {
        throw RedisErrorException("INFO is not supported on a cluster client")
    }

    public func jsonArrappend(key: String, path: String, jsons: Array<String>): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonArrappend(key, path, jsons) })
    }

    public func jsonArrindex(key: String, path: String, jsonValue: String, start!: ?Int64 = None, stop!: ?Int64 = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonArrindex(key, path, jsonValue, start: start, stop: stop) })
    }

    public func jsonArrinsert(key: String, path: String, index: Int64, jsons: Array<String>): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonArrinsert(key, path, index, jsons) })
    }

    public func jsonArrlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonArrlen(key, path: path) })
    }

    public func jsonArrpop(key: String, formatSTRINGS!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, path!: ?String = None, index!: ?Int64 = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonArrpop(key, formatSTRINGS: formatSTRINGS, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, path: path, index: index) })
    }

    public func jsonArrtrim(key: String, path: String, start: Int64, stop: Int64): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonArrtrim(key, path, start, stop) })
    }

    public func jsonClear(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonClear(key, path: path) })
    }

    public func jsonDebug(memory!: Bool = false, help!: Bool = false, key!: ?String = None, path!: ?String = None): ?JsonValue {
        let __allKeys = ArrayList<String>()
        if (let Some(__k) <- key) { __allKeys.add(__k) }
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.jsonDebug(memory: memory, help: help, key: key, path: path) })
    }

    public func jsonDel(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonDel(key, path: path) })
    }

    public func jsonForget(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonForget(key, path: path) })
    }

    public func jsonGet(key: String, indent!: ?String = None, newline!: ?String = None, space!: ?String = None, formatSTRING!: Bool = false, formatEXPAND1!: Bool = false, formatEXPAND!: Bool = false, paths!: Array<String> = []): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonGet(key, indent: indent, newline: newline, space: space, formatSTRING: formatSTRING, formatEXPAND1: formatEXPAND1, formatEXPAND: formatEXPAND, paths: paths) })
    }

    public func jsonMerge(key: String, path: String, json: String, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonMerge(key, path, json, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON) })
    }

    public func jsonMget(keys: Array<String>, path: String): ?JsonValue {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.jsonMget(keys, path) })
    }

    public func jsonMset(triplets: Array<(String, String, String)>): ?JsonValue {
        throw RedisErrorException("JSON.MSET is not supported on a cluster client")
    }

    public func jsonNumincrby(key: String, path: String, number: Float64): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonNumincrby(key, path, number) })
    }

    public func jsonNummultby(key: String, path: String, number: Float64): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonNummultby(key, path, number) })
    }

    public func jsonNumpowby(key: String, path: String, number: Float64): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonNumpowby(key, path, number) })
    }

    public func jsonObjkeys(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonObjkeys(key, path: path) })
    }

    public func jsonObjlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonObjlen(key, path: path) })
    }

    public func jsonResp(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonResp(key, path: path) })
    }

    public func jsonSet(key: String, path: String, json: String, nx!: Bool = false, xx!: Bool = false, fphaBF16!: Bool = false, fphaFP16!: Bool = false, fphaFP32!: Bool = false, fphaFP64!: Bool = false, formatSTRING!: Bool = false, formatJSON!: Bool = false, formatBSON!: Bool = false): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonSet(key, path, json, nx: nx, xx: xx, fphaBF16: fphaBF16, fphaFP16: fphaFP16, fphaFP32: fphaFP32, fphaFP64: fphaFP64, formatSTRING: formatSTRING, formatJSON: formatJSON, formatBSON: formatBSON) })
    }

    public func jsonStrappend(key: String, jsonString: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonStrappend(key, jsonString, path: path) })
    }

    public func jsonStrlen(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonStrlen(key, path: path) })
    }

    public func jsonToggle(key: String, path: String): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonToggle(key, path) })
    }

    public func jsonType(key: String, path!: ?String = None): ?JsonValue {
        return doExecuteKeyed(key, { shard: Command => shard.jsonType(key, path: path) })
    }

    public func keys(pattern: String): ArrayList<String> {
        throw RedisErrorException("KEYS is not supported on a cluster client")
    }

    public func lastsave(): Int64 {
        throw RedisErrorException("LASTSAVE is not supported on a cluster client")
    }

    public func latency(args: Array<String>): PendingReply {
        throw RedisErrorException("LATENCY is not supported on a cluster client")
    }

    public func latencyDoctor(): String {
        throw RedisErrorException("LATENCY DOCTOR is not supported on a cluster client")
    }

    public func latencyGraph(event: String): String {
        throw RedisErrorException("LATENCY GRAPH is not supported on a cluster client")
    }

    public func latencyHelp(): ArrayList<String> {
        throw RedisErrorException("LATENCY HELP is not supported on a cluster client")
    }

    public func latencyHistogram(commands!: Array<String> = []): PendingReply {
        throw RedisErrorException("LATENCY HISTOGRAM is not supported on a cluster client")
    }

    public func latencyHistory(event: String): ArrayList<(Int64, Int64)> {
        throw RedisErrorException("LATENCY HISTORY is not supported on a cluster client")
    }

    public func latencyLatest(): ArrayList<LatencyEvent> {
        throw RedisErrorException("LATENCY LATEST is not supported on a cluster client")
    }

    public func latencyReset(events!: Array<String> = []): Int64 {
        throw RedisErrorException("LATENCY RESET is not supported on a cluster client")
    }

    public func lcs(key1: String, key2: String, len!: Bool = false, idx!: Bool = false, minMatchLen!: ?Int64 = None, withmatchlen!: Bool = false): PendingReply {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key1)
        __allKeys.add(key2)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.lcs(key1, key2, len: len, idx: idx, minMatchLen: minMatchLen, withmatchlen: withmatchlen) })
    }

    public func lindex(key: String, index: Int64): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.lindex(key, index) })
    }

    public func linsert(key: String, pivot: String, element: String, before!: Bool = false, after!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.linsert(key, pivot, element, before: before, after: after) })
    }

    public func llen(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.llen(key) })
    }

    public func lmove(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.lmove(source, destination, left: left, right: right, left2: left2, right2: right2) })
    }

    public func lmovem(source: String, destination: String, left!: Bool = false, right!: Bool = false, left2!: Bool = false, right2!: Bool = false, count!: ?Int64 = None, exactly!: ?Int64 = None, obo!: Bool = false, bulk!: Bool = false): ArrayList<?String> {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.lmovem(source, destination, left: left, right: right, left2: left2, right2: right2, count: count, exactly: exactly, obo: obo, bulk: bulk) })
    }

    public func lmpop(keys: Array<String>, left!: Bool = false, right!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<String>) {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.lmpop(keys, left: left, right: right, count: count) })
    }

    public func lolwut(version!: ?Int64 = None): String {
        throw RedisErrorException("LOLWUT is not supported on a cluster client")
    }

    public func lpop(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.lpop(key) })
    }

    public func lpos(key: String, element: String, rank!: ?Int64 = None, maxlenLen!: ?Int64 = None): ?Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.lpos(key, element, rank: rank, maxlenLen: maxlenLen) })
    }

    public func lpush(key: String, elements: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.lpush(key, elements) })
    }

    public func lpushx(key: String, elements: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.lpushx(key, elements) })
    }

    public func lrange(key: String, start: Int64, stop: Int64): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.lrange(key, start, stop) })
    }

    public func lrem(key: String, count: Int64, element: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.lrem(key, count, element) })
    }

    public func lset(key: String, index: Int64, element: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.lset(key, index, element) })
    }

    public func ltrim(key: String, start: Int64, stop: Int64): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.ltrim(key, start, stop) })
    }

    public func memory(args: Array<String>): PendingReply {
        throw RedisErrorException("MEMORY is not supported on a cluster client")
    }

    public func memoryDoctor(): String {
        throw RedisErrorException("MEMORY DOCTOR is not supported on a cluster client")
    }

    public func memoryHelp(): ArrayList<String> {
        throw RedisErrorException("MEMORY HELP is not supported on a cluster client")
    }

    public func memoryMallocStats(): String {
        throw RedisErrorException("MEMORY MALLOC-STATS is not supported on a cluster client")
    }

    public func memoryPurge(): Bool {
        throw RedisErrorException("MEMORY PURGE is not supported on a cluster client")
    }

    public func memoryStats(): HashMap<String, String> {
        throw RedisErrorException("MEMORY STATS is not supported on a cluster client")
    }

    public func memoryUsage(key: String, samplesCount!: ?Int64 = None): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.memoryUsage(key, samplesCount: samplesCount) })
    }

    public func mget(keys: Array<String>): ArrayList<?String> {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.mget(keys) })
    }

    public func migrate(host: String, port: Int64, destinationDb: Int64, timeout: Duration, key!: ?String = None, emptyString!: Bool = false, copy!: Bool = false, replace!: Bool = false, auth!: ?String = None, auth2Username!: ?String = None, auth2Password!: ?String = None, keys!: Array<String> = []): Bool {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        if (let Some(__k) <- key) { __allKeys.add(__k) }
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.migrate(host, port, destinationDb, timeout, key: key, emptyString: emptyString, copy: copy, replace: replace, auth: auth, auth2Username: auth2Username, auth2Password: auth2Password, keys: keys) })
    }

    public func module(args: Array<String>): PendingReply {
        throw RedisErrorException("MODULE is not supported on a cluster client")
    }

    public func moduleHelp(): ArrayList<String> {
        throw RedisErrorException("MODULE HELP is not supported on a cluster client")
    }

    public func moduleList(): ArrayList<HashMap<String, String>> {
        throw RedisErrorException("MODULE LIST is not supported on a cluster client")
    }

    public func moduleLoad(path: String, args!: Array<String> = []): Bool {
        throw RedisErrorException("MODULE LOAD is not supported on a cluster client")
    }

    public func moduleLoadex(path: String, names!: Array<(String, String)> = [], args!: Array<String> = []): Bool {
        throw RedisErrorException("MODULE LOADEX is not supported on a cluster client")
    }

    public func moduleUnload(name: String): Bool {
        throw RedisErrorException("MODULE UNLOAD is not supported on a cluster client")
    }

    public func monitor(): Bool {
        throw RedisErrorException("MONITOR is not supported on a cluster client")
    }

    public func move(key: String, db: Int64): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.move(key, db) })
    }

    public func mset(keys: Array<(String, String)>): Bool {
        let __pairKeys = ArrayList<String>()
        for ((__k, _) in keys) { __pairKeys.add(__k) }
        return doExecuteSlot(slotOfKeys(__pairKeys.toArray()), { shard: Command => shard.mset(keys) })
    }

    public func msetex(keys: Array<(String, String)>, nx!: Bool = false, xx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        let __pairKeys = ArrayList<String>()
        for ((__k, _) in keys) { __pairKeys.add(__k) }
        return doExecuteSlot(slotOfKeys(__pairKeys.toArray()), { shard: Command => shard.msetex(keys, nx: nx, xx: xx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
    }

    public func msetnx(keys: Array<(String, String)>): Bool {
        let __pairKeys = ArrayList<String>()
        for ((__k, _) in keys) { __pairKeys.add(__k) }
        return doExecuteSlot(slotOfKeys(__pairKeys.toArray()), { shard: Command => shard.msetnx(keys) })
    }

    public func multi(): Bool {
        throw RedisErrorException("MULTI is not supported on a cluster client")
    }

    public func object(args: Array<String>): PendingReply {
        throw RedisErrorException("OBJECT is not supported on a cluster client")
    }

    public func objectEncoding(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.objectEncoding(key) })
    }

    public func objectFreq(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.objectFreq(key) })
    }

    public func objectHelp(): ArrayList<String> {
        throw RedisErrorException("OBJECT HELP is not supported on a cluster client")
    }

    public func objectIdletime(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.objectIdletime(key) })
    }

    public func objectRefcount(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.objectRefcount(key) })
    }

    public func persist(key: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.persist(key) })
    }

    public func pexpire(key: String, milliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.pexpire(key, milliseconds, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func pexpireat(key: String, unixTimeMilliseconds: Int64, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.pexpireat(key, unixTimeMilliseconds, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func pexpiretime(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.pexpiretime(key) })
    }

    public func pfadd(key: String, elements!: Array<String> = []): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.pfadd(key, elements: elements) })
    }

    public func pfcount(keys: Array<String>): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.pfcount(keys) })
    }

    public func pfdebug(subcommand: String, key: String): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.pfdebug(subcommand, key) })
    }

    public func pfmerge(destkey: String, sourcekeys!: Array<String> = []): Bool {
        let __allKeys = ArrayList<String>()
        for (__k in sourcekeys) { __allKeys.add(__k) }
        __allKeys.add(destkey)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.pfmerge(destkey, sourcekeys: sourcekeys) })
    }

    public func pfselftest(): Bool {
        throw RedisErrorException("PFSELFTEST is not supported on a cluster client")
    }

    public func ping(message!: ?String = None): String {
        throw RedisErrorException("PING is not supported on a cluster client")
    }

    public func psetex(key: String, milliseconds: Int64, value: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.psetex(key, milliseconds, value) })
    }

    public func psync(replicationid: String, offset: Int64): String {
        throw RedisErrorException("PSYNC is not supported on a cluster client")
    }

    public func pttl(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.pttl(key) })
    }

    public func publish(channel: String, message: String): Int64 {
        throw RedisErrorException("PUBLISH is not supported on a cluster client")
    }

    public func pubsub(args: Array<String>): PendingReply {
        throw RedisErrorException("PUBSUB is not supported on a cluster client")
    }

    public func pubsubChannels(pattern!: ?String = None): ArrayList<String> {
        throw RedisErrorException("PUBSUB CHANNELS is not supported on a cluster client")
    }

    public func pubsubHelp(): ArrayList<String> {
        throw RedisErrorException("PUBSUB HELP is not supported on a cluster client")
    }

    public func pubsubNumpat(): Int64 {
        throw RedisErrorException("PUBSUB NUMPAT is not supported on a cluster client")
    }

    public func pubsubNumsub(channels!: Array<String> = []): HashMap<String, Int64> {
        throw RedisErrorException("PUBSUB NUMSUB is not supported on a cluster client")
    }

    public func pubsubShardchannels(pattern!: ?String = None): ArrayList<String> {
        throw RedisErrorException("PUBSUB SHARDCHANNELS is not supported on a cluster client")
    }

    public func pubsubShardnumsub(shardchannels!: Array<String> = []): HashMap<String, Int64> {
        throw RedisErrorException("PUBSUB SHARDNUMSUB is not supported on a cluster client")
    }

    public func quit(): Bool {
        throw RedisErrorException("QUIT is not supported on a cluster client")
    }

    public func randomkey(): ?String {
        throw RedisErrorException("RANDOMKEY is not supported on a cluster client")
    }

    public func readonly(): Bool {
        throw RedisErrorException("READONLY is not supported on a cluster client")
    }

    public func readwrite(): Bool {
        throw RedisErrorException("READWRITE is not supported on a cluster client")
    }

    public func rename(key: String, newkey: String): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key)
        __allKeys.add(newkey)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.rename(key, newkey) })
    }

    public func renamenx(key: String, newkey: String): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(key)
        __allKeys.add(newkey)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.renamenx(key, newkey) })
    }

    public func replconf(): String {
        throw RedisErrorException("REPLCONF is not supported on a cluster client")
    }

    public func replicaof(host!: ?String = None, port!: ?Int64 = None, noOne!: Bool = false): Bool {
        throw RedisErrorException("REPLICAOF is not supported on a cluster client")
    }

    public func reset(): Bool {
        throw RedisErrorException("RESET is not supported on a cluster client")
    }

    public func restore(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.restore(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency) })
    }

    public func restoreAsking(key: String, ttl: Int64, serializedValue: String, replace!: Bool = false, absttl!: Bool = false, idletimeSeconds!: ?Int64 = None, frequency!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.restoreAsking(key, ttl, serializedValue, replace: replace, absttl: absttl, idletimeSeconds: idletimeSeconds, frequency: frequency) })
    }

    public func role(): PendingReply {
        throw RedisErrorException("ROLE is not supported on a cluster client")
    }

    public func rpop(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.rpop(key) })
    }

    public func rpoplpush(source: String, destination: String): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.rpoplpush(source, destination) })
    }

    public func rpush(key: String, elements: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.rpush(key, elements) })
    }

    public func rpushx(key: String, elements: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.rpushx(key, elements) })
    }

    public func sadd(key: String, members: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.sadd(key, members) })
    }

    public func saddex(key: String, membersMembers: Array<String>, mnx!: Bool = false, mxx!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.saddex(key, membersMembers, mnx: mnx, mxx: mxx, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
    }

    public func save(): Bool {
        throw RedisErrorException("SAVE is not supported on a cluster client")
    }

    public func scan(cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None, typeCmd!: ?String = None): (Int64, ArrayList<String>) {
        throw RedisErrorException("SCAN is not supported on a cluster client")
    }

    public func scard(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.scard(key) })
    }

    public func script(args: Array<String>): PendingReply {
        throw RedisErrorException("SCRIPT is not supported on a cluster client")
    }

    public func scriptDebug(yes!: Bool = false, sync!: Bool = false, no!: Bool = false): Bool {
        throw RedisErrorException("SCRIPT DEBUG is not supported on a cluster client")
    }

    public func scriptExists(sha1s: Array<String>): ArrayList<Bool> {
        throw RedisErrorException("SCRIPT EXISTS is not supported on a cluster client")
    }

    public func scriptFlush(async!: Bool = false, sync!: Bool = false): Bool {
        throw RedisErrorException("SCRIPT FLUSH is not supported on a cluster client")
    }

    public func scriptHelp(): ArrayList<String> {
        throw RedisErrorException("SCRIPT HELP is not supported on a cluster client")
    }

    public func scriptKill(): Bool {
        throw RedisErrorException("SCRIPT KILL is not supported on a cluster client")
    }

    public func scriptLoad(script: String): String {
        throw RedisErrorException("SCRIPT LOAD is not supported on a cluster client")
    }

    public func sdiff(keys: Array<String>): ArrayList<String> {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.sdiff(keys) })
    }

    public func sdiffcard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.sdiffcard(keys, limit: limit) })
    }

    public func sdiffstore(destination: String, keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.sdiffstore(destination, keys) })
    }

    public func select(index: Int64): Bool {
        throw RedisErrorException("SELECT is not supported on a cluster client")
    }

    public func set(key: String, value: String, nx!: Bool = false, xx!: Bool = false, ifeqValue!: ?String = None, ifneValue!: ?String = None, ifdeqDigest!: ?String = None, ifdneDigest!: ?String = None, get!: Bool = false, exSeconds!: ?Int64 = None, pxMilliseconds!: ?Int64 = None, exatUnixTimeSeconds!: ?Int64 = None, pxatUnixTimeMilliseconds!: ?Int64 = None, keepttl!: Bool = false): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.set(key, value, nx: nx, xx: xx, ifeqValue: ifeqValue, ifneValue: ifneValue, ifdeqDigest: ifdeqDigest, ifdneDigest: ifdneDigest, get: get, exSeconds: exSeconds, pxMilliseconds: pxMilliseconds, exatUnixTimeSeconds: exatUnixTimeSeconds, pxatUnixTimeMilliseconds: pxatUnixTimeMilliseconds, keepttl: keepttl) })
    }

    public func setbit(key: String, offset: Int64, value: Int64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.setbit(key, offset, value) })
    }

    public func setex(key: String, seconds: Int64, value: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.setex(key, seconds, value) })
    }

    public func setnx(key: String, value: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.setnx(key, value) })
    }

    public func setrange(key: String, offset: Int64, value: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.setrange(key, offset, value) })
    }

    public func sexpire(key: String, seconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.sexpire(key, seconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func sexpireat(key: String, unixTimeSeconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.sexpireat(key, unixTimeSeconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func sexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.sexpiretime(key, membersMembers) })
    }

    public func shutdown(nosave!: Bool = false, save!: Bool = false, now!: Bool = false, force!: Bool = false, abort!: Bool = false): Bool {
        throw RedisErrorException("SHUTDOWN is not supported on a cluster client")
    }

    public func sinter(keys: Array<String>): ArrayList<String> {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.sinter(keys) })
    }

    public func sintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.sintercard(keys, limit: limit) })
    }

    public func sinterstore(destination: String, keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.sinterstore(destination, keys) })
    }

    public func sismember(key: String, member: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.sismember(key, member) })
    }

    public func slaveof(host!: ?String = None, port!: ?Int64 = None, noOne!: Bool = false): Bool {
        throw RedisErrorException("SLAVEOF is not supported on a cluster client")
    }

    public func slowlog(args: Array<String>): PendingReply {
        throw RedisErrorException("SLOWLOG is not supported on a cluster client")
    }

    public func slowlogGet(count!: ?Int64 = None): ArrayList<SlowlogEntry> {
        throw RedisErrorException("SLOWLOG GET is not supported on a cluster client")
    }

    public func slowlogHelp(): ArrayList<String> {
        throw RedisErrorException("SLOWLOG HELP is not supported on a cluster client")
    }

    public func slowlogLen(): Int64 {
        throw RedisErrorException("SLOWLOG LEN is not supported on a cluster client")
    }

    public func slowlogReset(): Bool {
        throw RedisErrorException("SLOWLOG RESET is not supported on a cluster client")
    }

    public func smembers(key: String): HashSet<String> {
        return doExecuteKeyed(key, { shard: Command => shard.smembers(key) })
    }

    public func smismember(key: String, members: Array<String>): ArrayList<Bool> {
        return doExecuteKeyed(key, { shard: Command => shard.smismember(key, members) })
    }

    public func smove(source: String, destination: String, member: String): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.smove(source, destination, member) })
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
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.sort(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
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
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.sortRo(key, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func spersist(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.spersist(key, membersMembers) })
    }

    public func spexpire(key: String, milliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.spexpire(key, milliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func spexpireat(key: String, unixTimeMilliseconds: Int64, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.spexpireat(key, unixTimeMilliseconds, membersMembers, nx: nx, xx: xx, gt: gt, lt: lt) })
    }

    public func spexpiretime(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.spexpiretime(key, membersMembers) })
    }

    public func spop(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.spop(key) })
    }

    public func spttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.spttl(key, membersMembers) })
    }

    public func spublish(shardchannel: String, message: String): Int64 {
        throw RedisErrorException("SPUBLISH is not supported on a cluster client")
    }

    public func srandmember(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.srandmember(key) })
    }

    public func srem(key: String, members: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.srem(key, members) })
    }

    public func sscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<String>) {
        return doExecuteKeyed(key, { shard: Command => shard.sscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func strlen(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.strlen(key) })
    }

    public func sttl(key: String, membersMembers: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.sttl(key, membersMembers) })
    }

    public func substr(key: String, start: Int64, end: Int64): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.substr(key, start, end) })
    }

    public func sunion(keys: Array<String>): ArrayList<String> {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.sunion(keys) })
    }

    public func sunioncard(keys: Array<String>, approx!: Bool = false, limit!: ?Int64 = None): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.sunioncard(keys, approx: approx, limit: limit) })
    }

    public func sunionstore(destination: String, keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.sunionstore(destination, keys) })
    }

    public func swapdb(index1: Int64, index2: Int64): Bool {
        throw RedisErrorException("SWAPDB is not supported on a cluster client")
    }

    public func sync(): PendingReply {
        throw RedisErrorException("SYNC is not supported on a cluster client")
    }

    public func tdigestAdd(key: String, values: Array<Float64>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestAdd(key, values) })
    }

    public func tdigestByrank(key: String, ranks: Array<Float64>): ArrayList<Float64> {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestByrank(key, ranks) })
    }

    public func tdigestByrevrank(key: String, reverseRanks: Array<Float64>): ArrayList<Float64> {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestByrevrank(key, reverseRanks) })
    }

    public func tdigestCdf(key: String, values: Array<Float64>): ArrayList<Float64> {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestCdf(key, values) })
    }

    public func tdigestCreate(key: String, compression!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestCreate(key, compression: compression) })
    }

    public func tdigestInfo(key: String): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestInfo(key) })
    }

    public func tdigestMax(key: String): Float64 {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestMax(key) })
    }

    public func tdigestMerge(destinationKey: String, sourceKeys: Array<String>, compression!: ?Int64 = None, overrideCmd!: Bool = false): Bool {
        let __allKeys = ArrayList<String>()
        for (__k in sourceKeys) { __allKeys.add(__k) }
        __allKeys.add(destinationKey)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.tdigestMerge(destinationKey, sourceKeys, compression: compression, overrideCmd: overrideCmd) })
    }

    public func tdigestMin(key: String): Float64 {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestMin(key) })
    }

    public func tdigestQuantile(key: String, quantiles: Array<Float64>): ArrayList<Float64> {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestQuantile(key, quantiles) })
    }

    public func tdigestRank(key: String, values: Array<Float64>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestRank(key, values) })
    }

    public func tdigestReset(key: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestReset(key) })
    }

    public func tdigestRevrank(key: String, values: Array<Float64>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestRevrank(key, values) })
    }

    public func tdigestTrimmedMean(key: String, lowCutQuantile: Float64, highCutQuantile: Float64): Float64 {
        return doExecuteKeyed(key, { shard: Command => shard.tdigestTrimmedMean(key, lowCutQuantile, highCutQuantile) })
    }

    public func time(): (Int64, Int64) {
        throw RedisErrorException("TIME is not supported on a cluster client")
    }

    public func topkAdd(key: String, items: Array<String>): ArrayList<?String> {
        return doExecuteKeyed(key, { shard: Command => shard.topkAdd(key, items) })
    }

    public func topkCount(key: String, items: Array<String>): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.topkCount(key, items) })
    }

    public func topkIncrby(key: String, items: Array<(String, Int64)>): ArrayList<?String> {
        return doExecuteKeyed(key, { shard: Command => shard.topkIncrby(key, items) })
    }

    public func topkInfo(key: String): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.topkInfo(key) })
    }

    public func topkList(key: String, withcount!: Bool = false): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.topkList(key, withcount: withcount) })
    }

    public func topkQuery(key: String, items: Array<String>): ArrayList<Bool> {
        return doExecuteKeyed(key, { shard: Command => shard.topkQuery(key, items) })
    }

    public func topkReserve(key: String, topk: Int64, width!: ?Int64 = None, depth!: ?Int64 = None, decay!: ?Float64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.topkReserve(key, topk, width: width, depth: depth, decay: decay) })
    }

    public func touch(keys: Array<String>): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.touch(keys) })
    }

    public func trimslots(ranges: Array<(Int64, Int64)>): Bool {
        throw RedisErrorException("TRIMSLOTS is not supported on a cluster client")
    }

    public func tsAdd(key: String, timestamp: String, value: Float64, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, onDuplicateBLOCK!: Bool = false, onDuplicateFIRST!: Bool = false, onDuplicateLAST!: Bool = false, onDuplicateMIN!: Bool = false, onDuplicateMAX!: Bool = false, onDuplicateSUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.tsAdd(key, timestamp, value, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, onDuplicateBLOCK: onDuplicateBLOCK, onDuplicateFIRST: onDuplicateFIRST, onDuplicateLAST: onDuplicateLAST, onDuplicateMIN: onDuplicateMIN, onDuplicateMAX: onDuplicateMAX, onDuplicateSUM: onDuplicateSUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsAlter(key: String, retentionPeriod!: ?Int64 = None, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.tsAlter(key, retentionPeriod: retentionPeriod, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsCreate(key: String, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimediff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.tsCreate(key, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimediff: ignoreMaxTimediff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsCreaterule(sourceKey: String, destKey: String, aggregationBucketDuration: Int64, aggregationAvg!: Bool = false, aggregationSum!: Bool = false, aggregationMin!: Bool = false, aggregationMax!: Bool = false, aggregationRange!: Bool = false, aggregationCount!: Bool = false, aggregationFirst!: Bool = false, aggregationLast!: Bool = false, aggregationStdP!: Bool = false, aggregationStdS!: Bool = false, aggregationVarP!: Bool = false, aggregationVarS!: Bool = false, aggregationTwa!: Bool = false, aggregationCountnan!: Bool = false, aggregationCountall!: Bool = false, alignTimestamp!: ?Int64 = None): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(sourceKey)
        __allKeys.add(destKey)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.tsCreaterule(sourceKey, destKey, aggregationBucketDuration, aggregationAvg: aggregationAvg, aggregationSum: aggregationSum, aggregationMin: aggregationMin, aggregationMax: aggregationMax, aggregationRange: aggregationRange, aggregationCount: aggregationCount, aggregationFirst: aggregationFirst, aggregationLast: aggregationLast, aggregationStdP: aggregationStdP, aggregationStdS: aggregationStdS, aggregationVarP: aggregationVarP, aggregationVarS: aggregationVarS, aggregationTwa: aggregationTwa, aggregationCountnan: aggregationCountnan, aggregationCountall: aggregationCountall, alignTimestamp: alignTimestamp) })
    }

    public func tsDecrby(key: String, subtrahend: Float64, timestamp!: ?String = None, retentionPeriod!: ?Int64 = None, encodingCompressed!: Bool = false, encodingUncompressed!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.tsDecrby(key, subtrahend, timestamp: timestamp, retentionPeriod: retentionPeriod, encodingCompressed: encodingCompressed, encodingUncompressed: encodingUncompressed, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsDel(key: String, fromTimestamp: Int64, toTimestamp: Int64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.tsDel(key, fromTimestamp, toTimestamp) })
    }

    public func tsDeleterule(sourceKey: String, destKey: String): Bool {
        let __allKeys = ArrayList<String>()
        __allKeys.add(sourceKey)
        __allKeys.add(destKey)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.tsDeleterule(sourceKey, destKey) })
    }

    public func tsGet(key: String, latest!: Bool = false): ?TsSample {
        return doExecuteKeyed(key, { shard: Command => shard.tsGet(key, latest: latest) })
    }

    public func tsIncrby(key: String, addend: Float64, timestamp!: ?String = None, retentionPeriod!: ?Int64 = None, encodingCOMPRESSED!: Bool = false, encodingUNCOMPRESSED!: Bool = false, chunkSizeSize!: ?Int64 = None, duplicatePolicyBLOCK!: Bool = false, duplicatePolicyFIRST!: Bool = false, duplicatePolicyLAST!: Bool = false, duplicatePolicyMIN!: Bool = false, duplicatePolicyMAX!: Bool = false, duplicatePolicySUM!: Bool = false, ignoreMaxTimeDiff!: ?Int64 = None, ignoreMaxValDiff!: ?Float64 = None, labelsLabels!: Array<(String, String)> = []): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.tsIncrby(key, addend, timestamp: timestamp, retentionPeriod: retentionPeriod, encodingCOMPRESSED: encodingCOMPRESSED, encodingUNCOMPRESSED: encodingUNCOMPRESSED, chunkSizeSize: chunkSizeSize, duplicatePolicyBLOCK: duplicatePolicyBLOCK, duplicatePolicyFIRST: duplicatePolicyFIRST, duplicatePolicyLAST: duplicatePolicyLAST, duplicatePolicyMIN: duplicatePolicyMIN, duplicatePolicyMAX: duplicatePolicyMAX, duplicatePolicySUM: duplicatePolicySUM, ignoreMaxTimeDiff: ignoreMaxTimeDiff, ignoreMaxValDiff: ignoreMaxValDiff, labelsLabels: labelsLabels) })
    }

    public func tsInfo(key: String, debug!: Bool = false): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.tsInfo(key, debug: debug) })
    }

    public func tsMadd(ktvs: Array<(String, String, Float64)>): ArrayList<Int64> {
        throw RedisErrorException("TS.MADD is not supported on a cluster client")
    }

    public func tsMget(filterExprs: Array<String>, latest!: Bool = false, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], filterToken!: Bool = false): PendingReply {
        throw RedisErrorException("TS.MGET is not supported on a cluster client")
    }

    public func tsMrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool = false, filterByTsTimestamps!: Array<String> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aggregationAggregators!: ?String = None, aggregationBucketDuration!: ?Int64 = None, aggregationMid!: Bool = false, aggregationStart!: Bool = false, aggregationEnd!: Bool = false, aggregation!: Bool = false, aggregation2!: Bool = false, aggregation3!: Bool = false, aggregationEMPTY!: Bool = false, groupbyLabel!: ?String = None, groupbyREDUCE!: Bool = false, groupbyAvg!: Bool = false, groupbySum!: Bool = false, groupbyMin!: Bool = false, groupbyMax!: Bool = false, groupbyRange!: Bool = false, groupbyCount!: Bool = false, groupbyFirst!: Bool = false, groupbyLast!: Bool = false, groupbyStdP!: Bool = false, groupbyStdS!: Bool = false, groupbyVarP!: Bool = false, groupbyVarS!: Bool = false, groupbyTwa!: Bool = false, groupbyCountnan!: Bool = false, groupbyCountall!: Bool = false, excludeempty!: Bool = false): ArrayList<TsSample> {
        throw RedisErrorException("TS.MRANGE is not supported on a cluster client")
    }

    public func tsMrevrange(fromTimestamp: String, toTimestamp: String, filterExprs: Array<String>, latest!: Bool = false, filterByTsTimestamps!: Array<String> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, withlabels!: Bool = false, selectedLabelsLabels!: Array<String> = [], count!: ?Int64 = None, alignment!: ?String = None, aggregationAggregators!: ?String = None, aggregationBucketDuration!: ?Int64 = None, aggregationMid!: Bool = false, aggregationStart!: Bool = false, aggregationEnd!: Bool = false, aggregation!: Bool = false, aggregation2!: Bool = false, aggregation3!: Bool = false, aggregationEMPTY!: Bool = false, groupbyLabel!: ?String = None, groupbyREDUCE!: Bool = false, groupbyAvg!: Bool = false, groupbySum!: Bool = false, groupbyMin!: Bool = false, groupbyMax!: Bool = false, groupbyRange!: Bool = false, groupbyCount!: Bool = false, groupbyFirst!: Bool = false, groupbyLast!: Bool = false, groupbyStdP!: Bool = false, groupbyStdS!: Bool = false, groupbyVarP!: Bool = false, groupbyVarS!: Bool = false, groupbyTwa!: Bool = false, groupbyCountnan!: Bool = false, groupbyCountall!: Bool = false, excludeempty!: Bool = false): ArrayList<TsSample> {
        throw RedisErrorException("TS.MREVRANGE is not supported on a cluster client")
    }

    public func tsNrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.tsNrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsNrevrange(keys: Array<String>, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): PendingReply {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.tsNrevrange(keys, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsQueryindex(filterExprs: Array<String>): ArrayList<String> {
        throw RedisErrorException("TS.QUERYINDEX is not supported on a cluster client")
    }

    public func tsQuerylabels(labels!: Bool = false, valuesLabel!: ?String = None, filterExprs!: Array<String> = []): ArrayList<String> {
        throw RedisErrorException("TS.QUERYLABELS is not supported on a cluster client")
    }

    public func tsRange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        return doExecuteKeyed(key, { shard: Command => shard.tsRange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func tsRead(key: String, timestamp: String, blockMilliseconds!: ?Int64 = None, minCount!: ?Int64 = None, maxCount!: ?Int64 = None): PendingReply {
        return doExecuteKeyed(key, { shard: Command => shard.tsRead(key, timestamp, blockMilliseconds: blockMilliseconds, minCount: minCount, maxCount: maxCount) })
    }

    public func tsRevrange(key: String, fromTimestamp: String, toTimestamp: String, latest!: Bool = false, filterByTsTs!: Array<Int64> = [], filterByValueMin!: ?Float64 = None, filterByValueMax!: ?Float64 = None, count!: ?Int64 = None, align!: ?String = None, aggregation!: Bool = false, aggregators!: ?String = None, bucketDuration!: ?Int64 = None, buckettimestampStart!: Bool = false, buckettimestampStart2!: Bool = false, buckettimestampEnd!: Bool = false, buckettimestampEnd2!: Bool = false, buckettimestampMid!: Bool = false, buckettimestampMid2!: Bool = false, emptyToken!: Bool = false): ArrayList<TsSample> {
        return doExecuteKeyed(key, { shard: Command => shard.tsRevrange(key, fromTimestamp, toTimestamp, latest: latest, filterByTsTs: filterByTsTs, filterByValueMin: filterByValueMin, filterByValueMax: filterByValueMax, count: count, align: align, aggregation: aggregation, aggregators: aggregators, bucketDuration: bucketDuration, buckettimestampStart: buckettimestampStart, buckettimestampStart2: buckettimestampStart2, buckettimestampEnd: buckettimestampEnd, buckettimestampEnd2: buckettimestampEnd2, buckettimestampMid: buckettimestampMid, buckettimestampMid2: buckettimestampMid2, emptyToken: emptyToken) })
    }

    public func ttl(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.ttl(key) })
    }

    public func typeCmd(key: String): String {
        return doExecuteKeyed(key, { shard: Command => shard.typeCmd(key) })
    }

    public func unlink(keys: Array<String>): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.unlink(keys) })
    }

    public func unwatch(): Bool {
        throw RedisErrorException("UNWATCH is not supported on a cluster client")
    }

    public func vadd(key: String, vector: String, element: String, reduceDim!: ?Int64 = None, fp32!: Bool = false, values!: Bool = false, cas!: Bool = false, noquant!: Bool = false, bin!: Bool = false, q8!: Bool = false, efBuildExplorationFactor!: ?Int64 = None, setattrAttributes!: ?String = None, numlinks!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.vadd(key, vector, element, reduceDim: reduceDim, fp32: fp32, values: values, cas: cas, noquant: noquant, bin: bin, q8: q8, efBuildExplorationFactor: efBuildExplorationFactor, setattrAttributes: setattrAttributes, numlinks: numlinks) })
    }

    public func vcard(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.vcard(key) })
    }

    public func vdim(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.vdim(key) })
    }

    public func vemb(key: String, element: String): ArrayList<Float64> {
        return doExecuteKeyed(key, { shard: Command => shard.vemb(key, element) })
    }

    public func vgetattr(key: String, element: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.vgetattr(key, element) })
    }

    public func vinfo(key: String): HashMap<String, String> {
        return doExecuteKeyed(key, { shard: Command => shard.vinfo(key) })
    }

    public func vismember(key: String, element: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.vismember(key, element) })
    }

    public func vlinks(key: String, element: String): ArrayList<ArrayList<String>> {
        return doExecuteKeyed(key, { shard: Command => shard.vlinks(key, element) })
    }

    public func vrandmember(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.vrandmember(key) })
    }

    public func vrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.vrange(key, start, end, count: count) })
    }

    public func vrem(key: String, element: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.vrem(key, element) })
    }

    public func vsetattr(key: String, element: String, json: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.vsetattr(key, element, json) })
    }

    public func vsim(key: String, vectorOrElement: String, ele!: Bool = false, fp32!: Bool = false, values!: Bool = false, count!: ?Int64 = None, epsilonMaxDistance!: ?Float64 = None, efSearchExplorationFactor!: ?Int64 = None, filterExpression!: ?String = None, maxFilteringEffort!: ?Int64 = None, truth!: Bool = false, nothread!: Bool = false): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.vsim(key, vectorOrElement, ele: ele, fp32: fp32, values: values, count: count, epsilonMaxDistance: epsilonMaxDistance, efSearchExplorationFactor: efSearchExplorationFactor, filterExpression: filterExpression, maxFilteringEffort: maxFilteringEffort, truth: truth, nothread: nothread) })
    }

    public func wait(numreplicas: Int64, timeout: Duration): Int64 {
        throw RedisErrorException("WAIT is not supported on a cluster client")
    }

    public func waitaof(numlocal: Int64, numreplicas: Int64, timeout: Duration): ArrayList<Int64> {
        throw RedisErrorException("WAITAOF is not supported on a cluster client")
    }

    public func watch(keys: Array<String>): Bool {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.watch(keys) })
    }

    public func xack(key: String, group: String, ids: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.xack(key, group, ids) })
    }

    public func xackdel(key: String, group: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.xackdel(key, group, idsIds, keepref: keepref, delref: delref, acked: acked) })
    }

    public func xadd(key: String, fields: Array<(String, String)>, nomkstream!: Bool = false, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false, idmpautoPid!: ?String = None, idmpPid!: ?String = None, idmpIid!: ?String = None, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, threshold!: ?String = None, limitCount!: ?Int64 = None, autoId!: Bool = false, id!: ?String = None): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.xadd(key, fields, nomkstream: nomkstream, keepref: keepref, delref: delref, acked: acked, idmpautoPid: idmpautoPid, idmpPid: idmpPid, idmpIid: idmpIid, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, threshold: threshold, limitCount: limitCount, autoId: autoId, id: id) })
    }

    public func xautoclaim(key: String, group: String, consumer: String, minIdleTime: Int64, start: String, count!: ?Int64 = None): AutoClaimResult {
        return doExecuteKeyed(key, { shard: Command => shard.xautoclaim(key, group, consumer, minIdleTime, start, count: count) })
    }

    public func xcfgset(key: String, idmpDuration!: ?Int64 = None, idmpMaxsize!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.xcfgset(key, idmpDuration: idmpDuration, idmpMaxsize: idmpMaxsize) })
    }

    public func xclaim(key: String, group: String, consumer: String, minIdleTime: Int64, ids: Array<String>, idleMs!: ?Int64 = None, timeUnixTimeMilliseconds!: ?Int64 = None, retrycountCount!: ?Int64 = None, force!: Bool = false, lastid!: ?String = None): ArrayList<StreamEntry> {
        return doExecuteKeyed(key, { shard: Command => shard.xclaim(key, group, consumer, minIdleTime, ids, idleMs: idleMs, timeUnixTimeMilliseconds: timeUnixTimeMilliseconds, retrycountCount: retrycountCount, force: force, lastid: lastid) })
    }

    public func xdel(key: String, ids: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.xdel(key, ids) })
    }

    public func xdelex(key: String, idsIds: Array<String>, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.xdelex(key, idsIds, keepref: keepref, delref: delref, acked: acked) })
    }

    public func xgroup(args: Array<String>): PendingReply {
        throw RedisErrorException("XGROUP is not supported on a cluster client")
    }

    public func xgroupCreate(key: String, group: String, id!: ?String = None, newId!: Bool = false, mkstream!: Bool = false, entriesread!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.xgroupCreate(key, group, id: id, newId: newId, mkstream: mkstream, entriesread: entriesread) })
    }

    public func xgroupCreateconsumer(key: String, group: String, consumer: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.xgroupCreateconsumer(key, group, consumer) })
    }

    public func xgroupDelconsumer(key: String, group: String, consumer: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.xgroupDelconsumer(key, group, consumer) })
    }

    public func xgroupDestroy(key: String, group: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.xgroupDestroy(key, group) })
    }

    public func xgroupHelp(): ArrayList<String> {
        throw RedisErrorException("XGROUP HELP is not supported on a cluster client")
    }

    public func xgroupSetid(key: String, group: String, id!: ?String = None, newId!: Bool = false, entriesread!: ?Int64 = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.xgroupSetid(key, group, id: id, newId: newId, entriesread: entriesread) })
    }

    public func xidmprecord(key: String, pid: String, iid: String, streamId: String): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.xidmprecord(key, pid, iid, streamId) })
    }

    public func xinfo(args: Array<String>): PendingReply {
        throw RedisErrorException("XINFO is not supported on a cluster client")
    }

    public func xinfoConsumers(key: String, group: String): ArrayList<HashMap<String, String>> {
        return doExecuteKeyed(key, { shard: Command => shard.xinfoConsumers(key, group) })
    }

    public func xinfoGroups(key: String): ArrayList<HashMap<String, String>> {
        return doExecuteKeyed(key, { shard: Command => shard.xinfoGroups(key) })
    }

    public func xinfoHelp(): ArrayList<String> {
        throw RedisErrorException("XINFO HELP is not supported on a cluster client")
    }

    public func xinfoStream(key: String, fullCount!: ?Int64 = None): StreamInfo {
        return doExecuteKeyed(key, { shard: Command => shard.xinfoStream(key, fullCount: fullCount) })
    }

    public func xlen(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.xlen(key) })
    }

    public func xnack(key: String, group: String, idsIds: Array<String>, silent!: Bool = false, fail!: Bool = false, fatal!: Bool = false, retrycountCount!: ?Int64 = None, force!: Bool = false): ArrayList<Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.xnack(key, group, idsIds, silent: silent, fail: fail, fatal: fatal, retrycountCount: retrycountCount, force: force) })
    }

    public func xpending(key: String, group: String, idleMinIdleTime!: ?Int64 = None, start!: ?String = None, end!: ?String = None, count!: ?Int64 = None, consumer!: ?String = None): XPendingResult {
        return doExecuteKeyed(key, { shard: Command => shard.xpending(key, group, idleMinIdleTime: idleMinIdleTime, start: start, end: end, count: count, consumer: consumer) })
    }

    public func xrange(key: String, start: String, end: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        return doExecuteKeyed(key, { shard: Command => shard.xrange(key, start, end, count: count) })
    }

    public func xread(streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None): ?ArrayList<StreamRead> {
        return doExecuteSlot(slotOfKeys(streamsKeys), { shard: Command => shard.xread(streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds) })
    }

    public func xreadgroup(group: String, groupConsumer: String, streamsKeys: Array<String>, streamsIds: Array<String>, count!: ?Int64 = None, maxcount!: ?Int64 = None, maxsize!: ?Int64 = None, blockMilliseconds!: ?Int64 = None, claimMinIdleTime!: ?Int64 = None, noack!: Bool = false): ?ArrayList<StreamRead> {
        return doExecuteSlot(slotOfKeys(streamsKeys), { shard: Command => shard.xreadgroup(group, groupConsumer, streamsKeys, streamsIds, count: count, maxcount: maxcount, maxsize: maxsize, blockMilliseconds: blockMilliseconds, claimMinIdleTime: claimMinIdleTime, noack: noack) })
    }

    public func xrevrange(key: String, end: String, start: String, count!: ?Int64 = None): ArrayList<StreamEntry> {
        return doExecuteKeyed(key, { shard: Command => shard.xrevrange(key, end, start, count: count) })
    }

    public func xsetid(key: String, lastId: String, entriesAdded!: ?Int64 = None, maxDeletedId!: ?String = None): Bool {
        return doExecuteKeyed(key, { shard: Command => shard.xsetid(key, lastId, entriesAdded: entriesAdded, maxDeletedId: maxDeletedId) })
    }

    public func xtrim(key: String, threshold: String, maxlen!: Bool = false, minid!: Bool = false, equal!: Bool = false, approximately!: Bool = false, limitCount!: ?Int64 = None, keepref!: Bool = false, delref!: Bool = false, acked!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.xtrim(key, threshold, maxlen: maxlen, minid: minid, equal: equal, approximately: approximately, limitCount: limitCount, keepref: keepref, delref: delref, acked: acked) })
    }

    public func zadd(key: String, scores: Array<(Float64, String)>, nx!: Bool = false, xx!: Bool = false, gt!: Bool = false, lt!: Bool = false, change!: Bool = false, increment!: Bool = false): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zadd(key, scores, nx: nx, xx: xx, gt: gt, lt: lt, change: change, increment: increment) })
    }

    public func zcard(key: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zcard(key) })
    }

    public func zcount(key: String, min: Float64, max: Float64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zcount(key, min, max) })
    }

    public func zdiff(keys: Array<String>, withscores!: Bool = false): ArrayList<String> {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.zdiff(keys, withscores: withscores) })
    }

    public func zdiffstore(destination: String, keys: Array<String>): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.zdiffstore(destination, keys) })
    }

    public func zincrby(key: String, increment: Float64, member: String): Float64 {
        return doExecuteKeyed(key, { shard: Command => shard.zincrby(key, increment, member) })
    }

    public func zinter(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.zinter(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores) })
    }

    public func zintercard(keys: Array<String>, limit!: ?Int64 = None): Int64 {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.zintercard(keys, limit: limit) })
    }

    public func zinterstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.zinterstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count) })
    }

    public func zlexcount(key: String, min: String, max: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zlexcount(key, min, max) })
    }

    public func zmove(source: String, destination: String, min!: Bool = false, max!: Bool = false, byscoreScoreMin!: ?Float64 = None, byscoreScoreMax!: ?Float64 = None, count!: ?Int64 = None): ?String {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.zmove(source, destination, min: min, max: max, byscoreScoreMin: byscoreScoreMin, byscoreScoreMax: byscoreScoreMax, count: count) })
    }

    public func zmovemember(source: String, destination: String, membersMembers: Array<String>, nx!: Bool = false, xx!: Bool = false): ArrayList<?String> {
        let __allKeys = ArrayList<String>()
        __allKeys.add(source)
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.zmovemember(source, destination, membersMembers, nx: nx, xx: xx) })
    }

    public func zmpop(keys: Array<String>, min!: Bool = false, max!: Bool = false, count!: ?Int64 = None): ?(String, ArrayList<(String, Float64)>) {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.zmpop(keys, min: min, max: max, count: count) })
    }

    public func zmscore(key: String, members: Array<String>): ArrayList<?Float64> {
        return doExecuteKeyed(key, { shard: Command => shard.zmscore(key, members) })
    }

    public func zpopmax(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecuteKeyed(key, { shard: Command => shard.zpopmax(key, count: count) })
    }

    public func zpopmin(key: String, count!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecuteKeyed(key, { shard: Command => shard.zpopmin(key, count: count) })
    }

    public func zrandmember(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.zrandmember(key) })
    }

    public func zrange(key: String, start: String, stop: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None, withscores!: Bool = false): ArrayList<(String, Float64)> {
        return doExecuteKeyed(key, { shard: Command => shard.zrange(key, start, stop, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount, withscores: withscores) })
    }

    public func zrangebylex(key: String, min: String, max: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.zrangebylex(key, min, max, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrangebyscore(key: String, min: Float64, max: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecuteKeyed(key, { shard: Command => shard.zrangebyscore(key, min, max, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrangestore(dst: String, src: String, min: String, max: String, byscore!: Bool = false, bylex!: Bool = false, rev!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): Int64 {
        let __allKeys = ArrayList<String>()
        __allKeys.add(dst)
        __allKeys.add(src)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.zrangestore(dst, src, min, max, byscore: byscore, bylex: bylex, rev: rev, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrank(key: String, member: String): ?Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zrank(key, member) })
    }

    public func zrem(key: String, members: Array<String>): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zrem(key, members) })
    }

    public func zremrangebylex(key: String, min: String, max: String): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zremrangebylex(key, min, max) })
    }

    public func zremrangebyrank(key: String, start: Int64, stop: Int64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zremrangebyrank(key, start, stop) })
    }

    public func zremrangebyscore(key: String, min: Float64, max: Float64): Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zremrangebyscore(key, min, max) })
    }

    public func zrevrange(key: String, start: Int64, stop: Int64, withscores!: Bool = false): ArrayList<(String, Float64)> {
        return doExecuteKeyed(key, { shard: Command => shard.zrevrange(key, start, stop, withscores: withscores) })
    }

    public func zrevrangebylex(key: String, max: String, min: String, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.zrevrangebylex(key, max, min, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrevrangebyscore(key: String, max: Float64, min: Float64, withscores!: Bool = false, limitOffset!: ?Int64 = None, limitCount!: ?Int64 = None): ArrayList<(String, Float64)> {
        return doExecuteKeyed(key, { shard: Command => shard.zrevrangebyscore(key, max, min, withscores: withscores, limitOffset: limitOffset, limitCount: limitCount) })
    }

    public func zrevrank(key: String, member: String): ?Int64 {
        return doExecuteKeyed(key, { shard: Command => shard.zrevrank(key, member) })
    }

    public func zscan(key: String, cursor: Int64, matchCmdPattern!: ?String = None, count!: ?Int64 = None): (Int64, ArrayList<(String, Float64)>) {
        return doExecuteKeyed(key, { shard: Command => shard.zscan(key, cursor, matchCmdPattern: matchCmdPattern, count: count) })
    }

    public func zscore(key: String, member: String): ?Float64 {
        return doExecuteKeyed(key, { shard: Command => shard.zscore(key, member) })
    }

    public func zunion(keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false, withscores!: Bool = false): ArrayList<String> {
        return doExecuteSlot(slotOfKeys(keys), { shard: Command => shard.zunion(keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count, withscores: withscores) })
    }

    public func zunionstore(destination: String, keys: Array<String>, weightsWeights!: Array<Int64> = [], sum!: Bool = false, min!: Bool = false, max!: Bool = false, count!: Bool = false): Int64 {
        let __allKeys = ArrayList<String>()
        for (__k in keys) { __allKeys.add(__k) }
        __allKeys.add(destination)
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.zunionstore(destination, keys, weightsWeights: weightsWeights, sum: sum, min: min, max: max, count: count) })
    }

    public func ftConfigGetLegacy(option: String): HashMap<String, String> {
        throw RedisErrorException("_FT.CONFIG GET is not supported on a cluster client")
    }

    public func ftConfigHelpLegacy(option: String): HashMap<String, String> {
        throw RedisErrorException("_FT.CONFIG HELP is not supported on a cluster client")
    }

    public func ftConfigSetLegacy(option: String, value: String): Bool {
        throw RedisErrorException("_FT.CONFIG SET is not supported on a cluster client")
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
        return doExecuteSlot(slotOfKeys(__allKeys.toArray()), { shard: Command => shard.sortStore(key, destination, byPattern: byPattern, limitOffset: limitOffset, limitCount: limitCount, getPatterns: getPatterns, asc: asc, desc: desc, alphaSorting: alphaSorting) })
    }

    public func georadiusWithDetail(key: String, longitude: Float64, latitude: Float64, radius: Float64, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, count!: ?Int64 = None, any!: Bool = false, asc!: Bool = false, desc!: Bool = false): ArrayList<GeoResult> {
        return doExecuteKeyed(key, { shard: Command => shard.georadiusWithDetail(key, longitude, latitude, radius, m: m, km: km, ft: ft, mi: mi, count: count, any: any, asc: asc, desc: desc) })
    }

    public func geosearchWithDetail(key: String, frommemberMember!: ?String = None, fromlonlatLongitude!: ?Float64 = None, fromlonlatLatitude!: ?Float64 = None, byradiusRadius!: ?Float64 = None, m!: Bool = false, km!: Bool = false, ft!: Bool = false, mi!: Bool = false, byboxWidth!: ?Float64 = None, height!: ?Float64 = None, m2!: Bool = false, km2!: Bool = false, ft2!: Bool = false, mi2!: Bool = false, asc!: Bool = false, desc!: Bool = false, count!: ?Int64 = None, any!: Bool = false): ArrayList<GeoResult> {
        return doExecuteKeyed(key, { shard: Command => shard.geosearchWithDetail(key, frommemberMember: frommemberMember, fromlonlatLongitude: fromlonlatLongitude, fromlonlatLatitude: fromlonlatLatitude, byradiusRadius: byradiusRadius, m: m, km: km, ft: ft, mi: mi, byboxWidth: byboxWidth, height: height, m2: m2, km2: km2, ft2: ft2, mi2: mi2, asc: asc, desc: desc, count: count, any: any) })
    }

    public func hrandfieldOne(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.hrandfieldOne(key) })
    }

    public func srandmemberOne(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.srandmemberOne(key) })
    }

    public func zrandmemberOne(key: String): ?String {
        return doExecuteKeyed(key, { shard: Command => shard.zrandmemberOne(key) })
    }

    public func lpopCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.lpopCount(key, count) })
    }

    public func rpopCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.rpopCount(key, count) })
    }

    public func spopCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.spopCount(key, count) })
    }

    public func srandmemberCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.srandmemberCount(key, count) })
    }

    public func hrandfieldCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.hrandfieldCount(key, count) })
    }

    public func zrandmemberCount(key: String, count: Int64): ArrayList<String> {
        return doExecuteKeyed(key, { shard: Command => shard.zrandmemberCount(key, count) })
    }

    public func zrankWithScore(key: String, member: String): ?(Int64, Float64) {
        return doExecuteKeyed(key, { shard: Command => shard.zrankWithScore(key, member) })
    }

    public func zrevrankWithScore(key: String, member: String): ?(Int64, Float64) {
        return doExecuteKeyed(key, { shard: Command => shard.zrevrankWithScore(key, member) })
    }

    public func bitfieldOps(key: String, ops: Array<BitfieldOp>): ArrayList<?Int64> {
        return doExecuteKeyed(key, { shard: Command => shard.bitfieldOps(key, ops) })
    }

}
