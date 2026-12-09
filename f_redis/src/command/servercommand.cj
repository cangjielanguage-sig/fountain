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


public interface ServerCommand {
    func acl(args: Array<String>): PendingReply
    func aclCat(category!: ?String): ArrayList<String>
    func aclDeluser(usernames: Array<String>): Int64
    func aclDryrun(username: String, command: String, args!: Array<String>): String
    func aclGenpass(bits!: ?Int64): String
    func aclGetuser(username: String): PendingReply
    func aclHelp(): ArrayList<String>
    func aclList(): ArrayList<String>
    func aclLoad(): Bool
    func aclLog(count!: ?Int64, reset!: Bool): PendingReply
    func aclSave(): Bool
    func aclSetuser(username: String, rules!: Array<String>): Bool
    func aclUsers(): ArrayList<String>
    func aclWhoami(): String
    func backup(args: Array<String>): PendingReply
    func backupAbort(): Bool
    func backupCleanup(): Bool
    func backupHelp(): ArrayList<String>
    func backupList(): PendingReply
    func backupSeal(): Bool
    func backupStart(): Bool
    func backupStatus(): PendingReply
    func bgrewriteaof(): Bool
    func bgsave(schedule!: Bool): Bool
    func command(args: Array<String>): PendingReply
    func commandCount(): Int64
    func commandDocs(commandNames!: Array<String>): PendingReply
    func commandGetkeys(command: String, args!: Array<String>): ArrayList<String>
    func commandGetkeysandflags(command: String, args!: Array<String>): PendingReply
    func commandHelp(): ArrayList<String>
    func commandInfo(commandNames!: Array<String>): PendingReply
    func commandList(moduleName!: ?String, aclcatCategory!: ?String, pattern!: ?String): ArrayList<String>
    func config(args: Array<String>): PendingReply
    func configGet(parameters: Array<String>): HashMap<String, String>
    func configHelp(): ArrayList<String>
    func configResetstat(): Bool
    func configRewrite(): Bool
    func configSet(parameters: Array<(String, String)>): Bool
    func dbsize(): Int64
    func debug(args: Array<String>): PendingReply
    func failover(toHost!: ?String, toPort!: ?Int64, toForce!: Bool, abort!: Bool, timeoutMilliseconds!: ?Int64): Bool
    func flushall(async!: Bool, sync!: Bool): Bool
    func flushdb(async!: Bool, sync!: Bool): Bool
    func hotkeys(args: Array<String>): PendingReply
    func hotkeysGet(): ArrayList<(String, Int64)>
    func hotkeysHelp(): ArrayList<String>
    func hotkeysReset(): Bool
    func hotkeysStart(metricsCount: Int64, metricsCpu!: Bool, metricsNet!: Bool, countK!: ?Int64, durationSeconds!: ?Int64, sampleRatio!: ?Int64, counts!: Array<(Int64, Int64)>): Bool
    func hotkeysStop(): Bool
    func info(sections!: Array<String>): String
    func lastsave(): Int64
    func latency(args: Array<String>): PendingReply
    func latencyDoctor(): String
    func latencyGraph(event: String): String
    func latencyHelp(): ArrayList<String>
    func latencyHistogram(commands!: Array<String>): PendingReply
    func latencyHistory(event: String): PendingReply
    func latencyLatest(): PendingReply
    func latencyReset(events!: Array<String>): Int64
    func lolwut(version!: ?Int64): String
    func memory(args: Array<String>): PendingReply
    func memoryDoctor(): String
    func memoryHelp(): ArrayList<String>
    func memoryMallocStats(): String
    func memoryPurge(): Bool
    func memoryStats(): PendingReply
    func memoryUsage(key: String, samplesCount!: ?Int64): Int64
    func module(args: Array<String>): PendingReply
    func moduleHelp(): ArrayList<String>
    func moduleList(): ArrayList<HashMap<String, String>>
    func moduleLoad(path: String, args!: Array<String>): Bool
    func moduleLoadex(path: String, names!: Array<(String, String)>, args!: Array<String>): Bool
    func moduleUnload(name: String): Bool
    func monitor(): Bool
    func psync(replicationid: String, offset: Int64): String
    func replconf(): String
    func replicaof(host!: ?String, port!: ?Int64, no!: Bool, one!: Bool): Bool
    func restoreAsking(key: String, ttl: Int64, serializedValue: String, replace!: Bool, absttl!: Bool, idletimeSeconds!: ?Int64, frequency!: ?Int64): Bool
    func role(): PendingReply
    func save(): Bool
    func shutdown(nosave!: Bool, save!: Bool, now!: Bool, force!: Bool, abort!: Bool): Bool
    func slaveof(host!: ?String, port!: ?Int64, no!: Bool, one!: Bool): Bool
    func slowlog(args: Array<String>): PendingReply
    func slowlogGet(count!: ?Int64): ArrayList<SlowlogEntry>
    func slowlogHelp(): ArrayList<String>
    func slowlogLen(): Int64
    func slowlogReset(): Bool
    func swapdb(index1: Int64, index2: Int64): Bool
    func sync(): PendingReply
    func time(): (Int64, Int64)
    func trimslots(numranges: Array<(Int64, String)>): Bool
}
