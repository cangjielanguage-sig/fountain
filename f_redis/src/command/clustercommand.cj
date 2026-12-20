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


public interface ClusterCommand {
    func asking(): Bool
    func cluster(args: Array<String>): PendingReply
    func clusterAddslots(slots: Array<Int64>): Bool
    func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): Bool
    func clusterBumpepoch(): String
    func clusterCountFailureReports(nodeId: String): Int64
    func clusterCountkeysinslot(slot: Int64): Int64
    func clusterDelslots(slots: Array<Int64>): Bool
    func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): Bool
    func clusterFailover(force!: Bool, takeover!: Bool): Bool
    func clusterFlushslots(): Bool
    func clusterForget(nodeId: String): Bool
    func clusterGetkeysinslot(slot: Int64, count: Int64): ArrayList<String>
    func clusterHelp(): ArrayList<String>
    func clusterInfo(): String
    func clusterKeyslot(key: String): Int64
    func clusterLinks(): PendingReply
    func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64): Bool
    func clusterMigration(startSlots!: Array<(Int64, Int64)>, idTaskId!: ?String, all!: Bool, idTaskId2!: ?String, all2!: Bool): PendingReply
    func clusterMyid(): String
    func clusterMyshardid(): String
    func clusterNodes(): String
    func clusterReplicas(nodeId: String): ArrayList<ClusterNode>
    func clusterReplicate(nodeId: String): Bool
    func clusterReset(hard!: Bool, soft!: Bool): Bool
    func clusterSaveconfig(): Bool
    func clusterSetConfigEpoch(configEpoch: Int64): Bool
    func clusterSetslot(slot: Int64, importing!: ?String, migrating!: ?String, node!: ?String, stable!: Bool): Bool
    func clusterShards(): PendingReply
    func clusterSlaves(nodeId: String): ArrayList<ClusterNode>
    func clusterSlotStats(slotsrangeStartSlot!: ?Int64, slotsrangeEndSlot!: ?Int64, orderbyMetric!: ?String, orderbyLimit!: ?Int64, orderbyAsc!: Bool, orderbyDesc!: Bool): PendingReply
    func clusterSlots(): ArrayList<ClusterSlot>
    func clusterSyncslots(syncTaskId!: ?String, syncStartSlots!: Array<(Int64, Int64)>, rdbchannelTaskId!: ?String, snapshotEof!: Bool, streamEof!: Bool, ackState!: ?String, ackOffset!: ?Int64, failError!: ?String, confOptions!: Array<String>, confValues!: Array<String>): Bool
    func readonly(): Bool
    func readwrite(): Bool
}
