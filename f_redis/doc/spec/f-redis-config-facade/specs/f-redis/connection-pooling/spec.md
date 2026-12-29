# Spec Delta

## ADDED Requirements

### Requirement: 池链独立阻塞池配置

`ClientPool`、`MasterSlavePool`、`MultiPool`、`MultiMasterSlavePool`、`ClusterClient`、`SentinelClient` 的公开构造入口 SHALL 接受可选 `BlockingPoolOptions`；未提供时 MUST 使用默认选项并保持现有行为：`initSize = minSize = 0`、`maxSize = 4`、`borrowTimeout = 100ms`、`checkOnCreation = false`、`checkOnBorrowing = true`、`checkOnReturning = true`，命令超时未显式指定时继承所在池普通连接的命令超时。阻塞池 MUST 仍独立于普通池并按需懒创建；`borrowBlocking` 的等待时长与耗尽异常消息 MUST 反映配置的上限与借出超时。

#### Scenario: 默认参数保持现有行为

- **WHEN** 以原有方式构造任一层池（不传阻塞池选项）
- **THEN** 首次阻塞借用仍懒建阻塞池，容量为 4、借出超时 100ms、检查开关为 `false/true/true`，普通池不受影响

#### Scenario: 自定义容量与借出超时

- **WHEN** 向 `ClientPool.regular` 传入 `BlockingPoolOptions(maxSize: 2, borrowTimeout: 300ms)`
- **THEN** 阻塞池最多同时借出 2 条连接；第 3 条阻塞借用等待约 300ms 后以 `PoolExhaustedException` 失败，错误信息包含配置值

#### Scenario: 自定义命令超时与检查开关

- **WHEN** 传入 `BlockingPoolOptions(commandTimeout: Some(5s), checkOnReturning: false)`
- **THEN** 阻塞连接使用 5s 命令超时，归还阻塞连接时不再额外探活，普通池连接超时与检查行为不变

#### Scenario: 继承命令超时

- **WHEN** 不设置阻塞池命令超时，而所属池普通命令超时为 `Some(7s)`
- **THEN** 阻塞连接使用 7s 命令超时，与现有行为一致

### Requirement: 阻塞池配置贯穿所有拓扑创建路径

阻塞池选项 MUST 下传并应用于所有由上层创建、懒建或重建的池：`MasterSlavePool` 的主动节点池、从节点池与切换主节点后的重建池；`MultiPool`/`MultiMasterSlavePool` 的节点/分片增删与不可用恢复重建；`ClusterClient` 槽表刷新与按需创建的节点池；`SentinelClient` 单主/多主拓扑创建与刷新重建出的 `ClientPool`/`MasterSlavePool`/`MultiPool`/`MultiMasterSlavePool`。

#### Scenario: 主从从节点懒建池

- **WHEN** `MasterSlavePool` 以自定义阻塞池配置构造并在首次读路由到从节点时懒建从节点池
- **THEN** 从节点池的阻塞池使用同一配置，不仅主动节点池生效

#### Scenario: 多主节点恢复重建

- **WHEN** `MultiPool` 或 `MultiMasterSlavePool` 中某节点/分片标记不可用后恢复并重建池
- **THEN** 重建后的节点池/分片池继续使用原阻塞池配置

#### Scenario: 集群槽表刷新

- **WHEN** `ClusterClient` 刷新槽表后为新增或变更的槽归属创建分片池，或为 `ASK` 目标节点按需建池
- **THEN** 新分片池的阻塞池使用 `ClusterClient` 构造时的阻塞池配置

#### Scenario: 哨兵拓扑重建

- **WHEN** `SentinelClient` 首次创建数据池或拓扑变化后重建数据池
- **THEN** 重建得到的各层池均使用 `SentinelClient` 构造时的阻塞池配置
