# Spec Delta

## ADDED Requirements

### Requirement: 动态哨兵 delKeys 作用于当前发现拓扑

`SentinelClient.delKeys` MUST 通过当前拓扑发现结果取得数据池并委派执行：单主/主从拓扑按 `SCAN` 循环删除，多主/多分片拓扑逐主汇总；哨兵不可达或数据池为占位命令时 MUST 抛出对应发现失败或 `UnavailableNodeException`。

#### Scenario: 发现单主后删除
- **WHEN** Sentinel 返回一个主地址且调用 `delKeys`
- **THEN** 在该主节点执行 `SCAN` 循环与 `DEL` 并返回删除数，不向从节点发送删除

#### Scenario: 多主拓扑逐主删除
- **WHEN** 以多个 `masterNames` 发现多主拓扑并调用 `delKeys`
- **THEN** 对每个发现的主节点执行删除并汇总，单主失败时全部尝试后抛 `BroadcastException`

#### Scenario: 数据池处于占位态
- **WHEN** 数据池为 `UnavailableNodeCommand` 占位
- **THEN** 调用 `delKeys` 抛出 `UnavailableNodeException`
