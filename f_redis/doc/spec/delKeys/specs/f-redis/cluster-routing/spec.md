# Spec Delta

## ADDED Requirements

### Requirement: 集群 delKeys 覆盖全部槽表主节点

`ClusterClient.delKeys` MUST 在当前槽表的全部主节点集合上遍历（含尚未懒建池的节点），对每个主节点执行节点级 `SCAN`；页内键 MUST 按槽分组、组内按批经集群槽路由（处理 `MOVED`/`ASK`/`CLUSTERDOWN`）执行 `DEL`，不得把跨槽页键直接作为一个多键 `DEL`（会触发 `CROSSSLOT`）；汇总删除数，任一节点失败 MUST 仍尝试其余节点，最后抛 `BroadcastException`。集群上的 `SCAN` 命令保持不支持。

#### Scenario: 未访问节点也被覆盖
- **WHEN** 槽表包含两个主节点且此前仅路由过其中一个节点
- **THEN** `cluster.delKeys` 仍对两个主节点都执行扫描删除并返回汇总

#### Scenario: 单节点失败继续处理
- **WHEN** 一个主节点的扫描或删除失败
- **THEN** 另一个主节点仍被执行，最终抛出的 `BroadcastException` 消息包含失败节点与原因

#### Scenario: 页内多槽键按槽分组删除
- **WHEN** 主节点的一次 `SCAN` 返回同一页内属于多个槽的多个键
- **THEN** 客户端按槽分组后分别发送单条 `DEL`，每条 `DEL` 中的键同槽，不触发服务端 `CROSSSLOT`，并汇总各批删除数

#### Scenario: 集群 SCAN 仍拒绝
- **WHEN** 直接调用 `cluster.scan(...)`
- **THEN** 仍抛出 `RedisErrorException`（`SCAN is not supported on a cluster client`）
