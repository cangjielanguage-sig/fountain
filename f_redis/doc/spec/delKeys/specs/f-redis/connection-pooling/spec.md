# Spec Delta

## ADDED Requirements

### Requirement: 单节点拓扑 delKeys 通过 SCAN 循环删除

`SingleClient`、`ClientPool`、`MasterSlavePool` 的 `delKeys` MUST 从游标 0 起循环调用 `SCAN cursor MATCH pattern COUNT scanSize`，用返回游标更新游标，并仅对非空键批次发送 `DEL`，直到返回游标为 0；每页返回的键 MUST 再按固定条数上限（默认 1000）二次分批 `DEL`，不得把单页全部键一次性传入 `DEL`；`MasterSlavePool` MUST 只在 active 主执行扫描/删除并记录每批被删键为写后读键。

#### Scenario: 多页游标推进
- **WHEN** `SCAN 0` 返回游标 `7` 与键 `[k1,k2]`，`SCAN 7` 返回游标 `0` 与键 `[k3]`
- **THEN** 依次发送 `DEL [k1,k2]`、`DEL [k3]`，并返回删除总数 3

#### Scenario: 空页不等于结束
- **WHEN** 非零游标的一轮 `SCAN` 返回空键列表
- **THEN** 继续按返回游标扫描直到游标为 0，不提前结束

#### Scenario: 单页返回巨量键时二次分批删除
- **WHEN** 一次 `SCAN` 返回 2500 个键且单批删除上限为 1000
- **THEN** 该页依次发送 `DEL`（1000 键）、`DEL`（1000 键）、`DEL`（500 键）三条命令，不出现携带整页 2500 键的单条 `DEL`，返回值等于三批 `DEL` 回复之和

#### Scenario: 无匹配键
- **WHEN** 首次 `SCAN` 返回游标 `0` 且键列表为空
- **THEN** 不发送 `DEL`，返回 0

#### Scenario: 主从池走主并标记写键
- **WHEN** 在带从节点的 `MasterSlavePool` 上调用 `delKeys`
- **THEN** `SCAN` 与 `DEL` 只发往 active 主节点，被删键在同一线程后续读取时不会被路由到从节点

### Requirement: 多主拓扑 delKeys 逐主调用并汇总

`MultiPool` 与 `MultiMasterSlavePool` 的 `delKeys` MUST 按主节点字典序对当前每个主节点（分片）调用 `delKeys` 并汇总删除数；任一主失败时 MUST 仍尝试其余主，全部尝试后抛 `BroadcastException` 并列出失败主与原因。

#### Scenario: 遍历全部主并求和
- **WHEN** 两个主节点分别删除 2 个与 3 个键
- **THEN** 返回 5，且两个主节点都收到 `SCAN` 与 `DEL`

#### Scenario: 单个主失败
- **WHEN** 一个主节点在扫描或删除时抛异常
- **THEN** 其余主节点仍被尝试，最终抛出的 `BroadcastException` 消息包含失败节点与原因

#### Scenario: 已摘除节点不参与
- **WHEN** 不可用节点已从 `MultiPool` 的池表摘除
- **THEN** `delKeys` 不向其发送命令

### Requirement: 静态哨兵 delKeys 委派内部拓扑

`StaticSentinelClient.delKeys` MUST 委派给内部池（单节点、主从、多主或多主多从之一），不自行遍历；返回值与异常语义与内部池一致。

#### Scenario: 单节点内部池
- **WHEN** 静态哨兵包装单节点池并调用 `delKeys`
- **THEN** 按 `SCAN` 循环删除并返回内部池删除数

#### Scenario: 多主内部池
- **WHEN** 静态哨兵包装多主池并调用 `delKeys`
- **THEN** 逐主删除并汇总，部分主失败时抛 `BroadcastException`
