# 集群（Cluster） · `ClusterCommand`

集群管理命令（`CLUSTER` 子命令、`ASKING`、`READONLY`/`READWRITE`）。客户端只需实现 `CLUSTER SLOTS`/`SHARDS`/`NODES` 读取与 `ASKING` 发送，其余属于运维面。

- Redis 命令组：`cluster`
- 返回类型：已定 **2** 条 / 待核定 **33** 条（`T`）
- 命令数：**35**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | 返回 | since |
| --- | --- | --- | --- | --- | --- | --- |
| `ASKING` | `asking` | `ASKING <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER` | `cluster` | `CLUSTER <见官方文档>` | Depends on subcommand. | `— · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER ADDSLOTS` | `clusterAddslots` | `CLUSTER ADDSLOTS slot ...` | O(N) where N is the total number of hash slo… | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER ADDSLOTSRANGE` | `clusterAddslotsrange` | `CLUSTER ADDSLOTSRANGE start-slot end-slot ...` | O(N) where N is the total number of the slot… | `A · —` | `T`（待核定） | 7.0.0 |
| `CLUSTER BUMPEPOCH` | `clusterBumpepoch` | `CLUSTER BUMPEPOCH <见官方文档>` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER COUNT-FAILURE-REPORTS` | `clusterCountFailureReports` | `CLUSTER COUNT-FAILURE-REPORTS node-id` | O(N) where N is the number of failure reports | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER COUNTKEYSINSLOT` | `clusterCountkeysinslot` | `CLUSTER COUNTKEYSINSLOT slot` | O(1) | `— · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER DELSLOTS` | `clusterDelslots` | `CLUSTER DELSLOTS slot ...` | O(N) where N is the total number of hash slo… | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER DELSLOTSRANGE` | `clusterDelslotsrange` | `CLUSTER DELSLOTSRANGE start-slot end-slot ...` | O(N) where N is the total number of the slot… | `A · —` | `T`（待核定） | 7.0.0 |
| `CLUSTER FAILOVER` | `clusterFailover` | `CLUSTER FAILOVER [FORCE \| TAKEOVER]` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER FLUSHSLOTS` | `clusterFlushslots` | `CLUSTER FLUSHSLOTS <见官方文档>` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER FORGET` | `clusterForget` | `CLUSTER FORGET node-id` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER GETKEYSINSLOT` | `clusterGetkeysinslot` | `CLUSTER GETKEYSINSLOT slot count` | O(N) where N is the number of requested keys | `— · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER HELP` | `clusterHelp` | `CLUSTER HELP <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 5.0.0 |
| `CLUSTER INFO` | `clusterInfo` | `CLUSTER INFO <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER KEYSLOT` | `clusterKeyslot` | `CLUSTER KEYSLOT key` | O(N) where N is the number of bytes in the key | `— · —` | `String` | 3.0.0 |
| `CLUSTER LINKS` | `clusterLinks` | `CLUSTER LINKS <见官方文档>` | O(N) where N is the total number of Cluster… | `— · —` | `T`（待核定） | 7.0.0 |
| `CLUSTER MEET` | `clusterMeet` | `CLUSTER MEET ip port [cluster-bus-port]` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER MIGRATION` | `clusterMigration` | `CLUSTER MIGRATION IMPORT start-slot end-slot ... \| CANCEL ID task-id \| ALL \| STATUS [ID task-id] \| ALL` | O(N) where N is the total number of the slot… | `A · —` | `T`（待核定） | 8.4.0 |
| `CLUSTER MYID` | `clusterMyid` | `CLUSTER MYID <见官方文档>` | O(1) | `— · —` | `String` | 3.0.0 |
| `CLUSTER MYSHARDID` | `clusterMyshardid` | `CLUSTER MYSHARDID <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 7.2.0 |
| `CLUSTER NODES` | `clusterNodes` | `CLUSTER NODES <见官方文档>` | O(N) where N is the total number of Cluster… | `— · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER REPLICAS` | `clusterReplicas` | `CLUSTER REPLICAS node-id` | O(N) where N is the number of replicas | `A · —` | `T`（待核定） | 5.0.0 |
| `CLUSTER REPLICATE` | `clusterReplicate` | `CLUSTER REPLICATE node-id` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER RESET` | `clusterReset` | `CLUSTER RESET [HARD \| SOFT]` | O(N) where N is the number of known nodes | `AS · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER SAVECONFIG` | `clusterSaveconfig` | `CLUSTER SAVECONFIG <见官方文档>` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER SET-CONFIG-EPOCH` | `clusterSetConfigEpoch` | `CLUSTER SET-CONFIG-EPOCH config-epoch` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER SETSLOT` | `clusterSetslot` | `CLUSTER SETSLOT slot IMPORTING node-id \| MIGRATING node-id \| NODE node-id \| STABLE` | O(1) | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER SHARDS` | `clusterShards` | `CLUSTER SHARDS <见官方文档>` | O(N) where N is the total number of cluster… | `— · —` | `T`（待核定） | 7.0.0 |
| `CLUSTER SLAVES` | `clusterSlaves` | `CLUSTER SLAVES node-id` | O(N) where N is the number of replicas | `A · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER SLOT-STATS` | `clusterSlotStats` | `CLUSTER SLOT-STATS SLOTSRANGE start-slot end-slot \| ORDERBY metric [LIMIT limit] [ASC \| DESC]` | O(N) where N is the total number of slots ba… | `— · —` | `T`（待核定） | 8.2.0 |
| `CLUSTER SLOTS` | `clusterSlots` | `CLUSTER SLOTS <见官方文档>` | O(N) where N is the total number of Cluster… | `— · —` | `T`（待核定） | 3.0.0 |
| `CLUSTER SYNCSLOTS` | `clusterSyncslots` | `CLUSTER SYNCSLOTS SYNC task-id start-slot end-slot ... \| RDBCHANNEL task-id \| SNAPSHOT-EOF \| STREAM-EOF \| ACK state offset \| FAIL error \| CONF option ... value ...` | O(1) | `A · —` | `T`（待核定） | 8.4.0 |
| `READONLY` | `readonly` | `READONLY <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 3.0.0 |
| `READWRITE` | `readwrite` | `READWRITE <见官方文档>` | O(1) | `— · —` | `T`（待核定） | 3.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ClusterCommand {
    func asking(): T  // 返回类型待核定
    // 容器命令兜底：子命令均已具名方法
    func cluster(args: Array<String>): T  // 返回类型待核定
    func clusterAddslots(slots: Array<Int64>): T  // 返回类型待核定
    func clusterAddslotsrange(startSlots: Array<(Int64, Int64)>): T  // 返回类型待核定
    func clusterBumpepoch(): T  // 返回类型待核定
    func clusterCountFailureReports(nodeId: String): T  // 返回类型待核定
    func clusterCountkeysinslot(slot: Int64): T  // 返回类型待核定
    func clusterDelslots(slots: Array<Int64>): T  // 返回类型待核定
    func clusterDelslotsrange(startSlots: Array<(Int64, Int64)>): T  // 返回类型待核定
    func clusterFailover(force!: Bool = false, takeover!: Bool = false): T  // 返回类型待核定
    func clusterFlushslots(): T  // 返回类型待核定
    func clusterForget(nodeId: String): T  // 返回类型待核定
    func clusterGetkeysinslot(slot: Int64, count: Int64): T  // 返回类型待核定
    func clusterHelp(): T  // 返回类型待核定
    func clusterInfo(): T  // 返回类型待核定
    func clusterKeyslot(key: String): String
    func clusterLinks(): T  // 返回类型待核定
    func clusterMeet(ip: String, port: Int64, clusterBusPort!: ?Int64 = None): T  // 返回类型待核定
    func clusterMigration(
        startSlots!: Array<(Int64, Int64)> = [],
        idTaskId!: ?String = None,
        all!: Bool = false,
        idTaskId2!: ?String = None,
        all2!: Bool = false
    ): T  // 返回类型待核定
    func clusterMyid(): String
    func clusterMyshardid(): T  // 返回类型待核定
    func clusterNodes(): T  // 返回类型待核定
    func clusterReplicas(nodeId: String): T  // 返回类型待核定
    func clusterReplicate(nodeId: String): T  // 返回类型待核定
    func clusterReset(hard!: Bool = false, soft!: Bool = false): T  // 返回类型待核定
    func clusterSaveconfig(): T  // 返回类型待核定
    func clusterSetConfigEpoch(configEpoch: Int64): T  // 返回类型待核定
    func clusterSetslot(
        slot: Int64,
        importing!: ?String = None,
        migrating!: ?String = None,
        node!: ?String = None,
        stable!: Bool = false
    ): T  // 返回类型待核定
    func clusterShards(): T  // 返回类型待核定
    func clusterSlaves(nodeId: String): T  // 返回类型待核定
    func clusterSlotStats(
        slotsrangeStartSlot!: ?Int64 = None,
        slotsrangeEndSlot!: ?Int64 = None,
        orderbyMetric!: ?String = None,
        orderbyLimit!: ?Int64 = None,
        orderbyAsc!: Bool = false,
        orderbyDesc!: Bool = false
    ): T  // 返回类型待核定
    func clusterSlots(): T  // 返回类型待核定
    func clusterSyncslots(
        taskIds!: Array<(String, String)> = [],
        rdbchannelTaskId!: ?String = None,
        snapshotEof!: Bool = false,
        streamEof!: Bool = false,
        ackState!: ?String = None,
        ackOffset!: ?Int64 = None,
        failError!: ?String = None,
        confOptions!: Array<String> = [],
        confValues!: Array<String> = []
    ): T  // 返回类型待核定
    func readonly(): T  // 返回类型待核定
    func readwrite(): T  // 返回类型待核定
}
```

> 每个命令**逐参数展开**为具名形参（一个 Redis 参数对应一个形参）：键 `String`、计数 `Int64`、分数 `Float64`、
> 阻塞时长 `Duration`、可选值 `?T = None`、开关 token `Bool = false`、可重复参数 `Array<T>`、成对参数 `Array<(K, V)>`。
> 返回类型只用仓颉侧类型；`RedisValue` 仅内部类型。标 `T` 的返回类型待逐条核定；
> 仅容器命令（`CLIENT`/`CLUSTER`/`CONFIG` 等 20 个）保留 `args: Array<String>` 兜底，其子命令均已具名。
