# 集群（Cluster） · `ClusterCommand`

集群管理命令（`CLUSTER` 子命令、`ASKING`、`READONLY`/`READWRITE`）。客户端只需实现 `CLUSTER SLOTS`/`SHARDS`/`NODES` 读取与 `ASKING` 发送，其余属于运维面。

- Redis 命令组：`cluster`
- 命令数：**35**（含容器命令与子命令）
- 数据来源：`redis/docs` 命令库（Redis 8.12），★ 标记表示 8.12 新增或变更

| 命令 | 方法 | 语法 | 复杂度 | 标志·键 | since |
| --- | --- | --- | --- | --- | --- |
| `ASKING` | `asking` | `ASKING <见官方文档>` | O(1) | `— · —` | 3.0.0 |
| `CLUSTER` | `cluster` | `CLUSTER <见官方文档>` | Depends on subcommand. | `— · —` | 3.0.0 |
| `CLUSTER ADDSLOTS` | `clusterAddslots` | `CLUSTER ADDSLOTS slot ...` | O(N) where N is the total number of hash slo… | `A · —` | 3.0.0 |
| `CLUSTER ADDSLOTSRANGE` | `clusterAddslotsrange` | `CLUSTER ADDSLOTSRANGE start-slot end-slot ...` | O(N) where N is the total number of the slot… | `A · —` | 7.0.0 |
| `CLUSTER BUMPEPOCH` | `clusterBumpepoch` | `CLUSTER BUMPEPOCH <见官方文档>` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER COUNT-FAILURE-REPORTS` | `clusterCountFailureReports` | `CLUSTER COUNT-FAILURE-REPORTS node-id` | O(N) where N is the number of failure reports | `A · —` | 3.0.0 |
| `CLUSTER COUNTKEYSINSLOT` | `clusterCountkeysinslot` | `CLUSTER COUNTKEYSINSLOT slot` | O(1) | `— · —` | 3.0.0 |
| `CLUSTER DELSLOTS` | `clusterDelslots` | `CLUSTER DELSLOTS slot ...` | O(N) where N is the total number of hash slo… | `A · —` | 3.0.0 |
| `CLUSTER DELSLOTSRANGE` | `clusterDelslotsrange` | `CLUSTER DELSLOTSRANGE start-slot end-slot ...` | O(N) where N is the total number of the slot… | `A · —` | 7.0.0 |
| `CLUSTER FAILOVER` | `clusterFailover` | `CLUSTER FAILOVER [FORCE \| TAKEOVER]` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER FLUSHSLOTS` | `clusterFlushslots` | `CLUSTER FLUSHSLOTS <见官方文档>` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER FORGET` | `clusterForget` | `CLUSTER FORGET node-id` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER GETKEYSINSLOT` | `clusterGetkeysinslot` | `CLUSTER GETKEYSINSLOT slot count` | O(N) where N is the number of requested keys | `— · —` | 3.0.0 |
| `CLUSTER HELP` | `clusterHelp` | `CLUSTER HELP <见官方文档>` | O(1) | `— · —` | 5.0.0 |
| `CLUSTER INFO` | `clusterInfo` | `CLUSTER INFO <见官方文档>` | O(1) | `— · —` | 3.0.0 |
| `CLUSTER KEYSLOT` | `clusterKeyslot` | `CLUSTER KEYSLOT key` | O(N) where N is the number of bytes in the key | `— · —` | 3.0.0 |
| `CLUSTER LINKS` | `clusterLinks` | `CLUSTER LINKS <见官方文档>` | O(N) where N is the total number of Cluster… | `— · —` | 7.0.0 |
| `CLUSTER MEET` | `clusterMeet` | `CLUSTER MEET ip port [cluster-bus-port]` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER MIGRATION` | `clusterMigration` | `CLUSTER MIGRATION IMPORT start-slot end-slot ... \| CANCEL ID task-id \| ALL \| STATUS [ID task-id] \| ALL` | O(N) where N is the total number of the slot… | `A · —` | 8.4.0 |
| `CLUSTER MYID` | `clusterMyid` | `CLUSTER MYID <见官方文档>` | O(1) | `— · —` | 3.0.0 |
| `CLUSTER MYSHARDID` | `clusterMyshardid` | `CLUSTER MYSHARDID <见官方文档>` | O(1) | `— · —` | 7.2.0 |
| `CLUSTER NODES` | `clusterNodes` | `CLUSTER NODES <见官方文档>` | O(N) where N is the total number of Cluster… | `— · —` | 3.0.0 |
| `CLUSTER REPLICAS` | `clusterReplicas` | `CLUSTER REPLICAS node-id` | O(N) where N is the number of replicas | `A · —` | 5.0.0 |
| `CLUSTER REPLICATE` | `clusterReplicate` | `CLUSTER REPLICATE node-id` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER RESET` | `clusterReset` | `CLUSTER RESET [HARD \| SOFT]` | O(N) where N is the number of known nodes | `AS · —` | 3.0.0 |
| `CLUSTER SAVECONFIG` | `clusterSaveconfig` | `CLUSTER SAVECONFIG <见官方文档>` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER SET-CONFIG-EPOCH` | `clusterSetConfigEpoch` | `CLUSTER SET-CONFIG-EPOCH config-epoch` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER SETSLOT` | `clusterSetslot` | `CLUSTER SETSLOT slot IMPORTING node-id \| MIGRATING node-id \| NODE node-id \| STABLE` | O(1) | `A · —` | 3.0.0 |
| `CLUSTER SHARDS` | `clusterShards` | `CLUSTER SHARDS <见官方文档>` | O(N) where N is the total number of cluster… | `— · —` | 7.0.0 |
| `CLUSTER SLAVES` | `clusterSlaves` | `CLUSTER SLAVES node-id` | O(N) where N is the number of replicas | `A · —` | 3.0.0 |
| `CLUSTER SLOT-STATS` | `clusterSlotStats` | `CLUSTER SLOT-STATS SLOTSRANGE start-slot end-slot \| ORDERBY metric [LIMIT limit] [ASC \| DESC]` | O(N) where N is the total number of slots ba… | `— · —` | 8.2.0 |
| `CLUSTER SLOTS` | `clusterSlots` | `CLUSTER SLOTS <见官方文档>` | O(N) where N is the total number of Cluster… | `— · —` | 3.0.0 |
| `CLUSTER SYNCSLOTS` | `clusterSyncslots` | `CLUSTER SYNCSLOTS SYNC task-id start-slot end-slot ... \| RDBCHANNEL task-id \| SNAPSHOT-EOF \| STREAM-EOF \| ACK state offset \| FAIL error \| CONF option ... value ...` | O(1) | `A · —` | 8.4.0 |
| `READONLY` | `readonly` | `READONLY <见官方文档>` | O(1) | `— · —` | 3.0.0 |
| `READWRITE` | `readwrite` | `READWRITE <见官方文档>` | O(1) | `— · —` | 3.0.0 |

## 接口骨架（`fountain::f_redis.command`）

```cangjie
public interface ClusterCommand {
    func asking(args: Array<String>): RedisValue
    func cluster(args: Array<String>): RedisValue
    func clusterAddslots(args: Array<String>): RedisValue
    func clusterAddslotsrange(args: Array<String>): RedisValue
    func clusterBumpepoch(args: Array<String>): RedisValue
    func clusterCountFailureReports(args: Array<String>): RedisValue
    func clusterCountkeysinslot(args: Array<String>): RedisValue
    func clusterDelslots(args: Array<String>): RedisValue
    func clusterDelslotsrange(args: Array<String>): RedisValue
    func clusterFailover(args: Array<String>): RedisValue
    func clusterFlushslots(args: Array<String>): RedisValue
    func clusterForget(args: Array<String>): RedisValue
    func clusterGetkeysinslot(args: Array<String>): RedisValue
    func clusterHelp(args: Array<String>): RedisValue
    func clusterInfo(args: Array<String>): RedisValue
    func clusterKeyslot(args: Array<String>): RedisValue
    func clusterLinks(args: Array<String>): RedisValue
    func clusterMeet(args: Array<String>): RedisValue
    func clusterMigration(args: Array<String>): RedisValue
    func clusterMyid(args: Array<String>): RedisValue
    func clusterMyshardid(args: Array<String>): RedisValue
    func clusterNodes(args: Array<String>): RedisValue
    func clusterReplicas(args: Array<String>): RedisValue
    func clusterReplicate(args: Array<String>): RedisValue
    func clusterReset(args: Array<String>): RedisValue
    func clusterSaveconfig(args: Array<String>): RedisValue
    func clusterSetConfigEpoch(args: Array<String>): RedisValue
    func clusterSetslot(args: Array<String>): RedisValue
    func clusterShards(args: Array<String>): RedisValue
    func clusterSlaves(args: Array<String>): RedisValue
    func clusterSlotStats(args: Array<String>): RedisValue
    func clusterSlots(args: Array<String>): RedisValue
    func clusterSyncslots(args: Array<String>): RedisValue
    func readonly(args: Array<String>): RedisValue
    func readwrite(args: Array<String>): RedisValue
}
```

> 骨架中的统一形态（`args: Array<String>`）保证命令覆盖完整、新命令零改动可调用；
> 强类型便捷方法按 02 文档的规则逐步补充，不改变已发布的统一形态。
