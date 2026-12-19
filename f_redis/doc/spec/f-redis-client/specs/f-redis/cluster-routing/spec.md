# Spec Delta

## Purpose

定义集群模式的外部行为：键到槽位与服务端分配的一致性、四种集群拓扑下的路由组织，以及重定向与拓扑刷新时的可见语义。

## ADDED Requirements

### Requirement: 键到槽位

集群路由 MUST 使用与服务端一致的槽位算法（按键计算 CRC16 后对槽总数取模），并支持哈希标签。

#### Scenario: 普通键

- **WHEN** 对不含哈希标签的键计算槽位
- **THEN** 结果与同一键在服务端 `CLUSTER KEYSLOT` 的结果一致

#### Scenario: 哈希标签

- **WHEN** 键形如 `prefix{tag}suffix` 且标签非空
- **THEN** 仅对标签内容计算槽位，使同标签的键落在同一槽

#### Scenario: 空标签

- **WHEN** 键含 `{}` 或 `}{` 等空/不闭合形式
- **THEN** 按整键计算槽位（与服务端一致）

### Requirement: 槽表与拓扑

客户端 SHALL 以服务端返回的槽区间构建槽表，槽表的每个条目 MUST 指向该区间的目标节点客户端；单主与多主 MUST 使用同一套路由路径。

#### Scenario: 伪集群

- **WHEN** 服务端只有一个主节点且槽区间覆盖全部槽
- **THEN** 槽表退化为单条目，所有键路由到同一节点

#### Scenario: 单主多从

- **WHEN** 伪集群的主节点带从节点
- **THEN** 槽表条目指向主从客户端，读命令可降级

#### Scenario: 多主

- **WHEN** 槽被分配到多个主节点
- **THEN** 每个槽区间指向对应主节点的客户端，键按槽区间二分定位

#### Scenario: 槽表替换

- **WHEN** 拓扑刷新产生新槽表
- **THEN** 新表整体替换旧表后一次生效，读路径不会看到"改了一半"的表

### Requirement: 重定向处理

客户端 SHALL 处理服务端重定向并据此修正路由，重定向重试 MUST 有上限。

#### Scenario: 永久重定向

- **WHEN** 收到 `MOVED` 重定向
- **THEN** 更新受影响槽位归属后重发命令；超过重试上限仍失败则上报重定向异常

#### Scenario: 临时重定向

- **WHEN** 收到 `ASK` 重定向
- **THEN** 仅本次请求转向目标节点并先发送"允许在迁移中读取"的指示，不修改槽表

#### Scenario: 集群不可用

- **WHEN** 收到集群不可用类错误
- **THEN** 触发一次槽表刷新后重试；仍失败则上报

### Requirement: 多键命令的槽约束与事务/脚本边界

多键命令 MUST 只在同一槽内执行，跨槽时不自动拆分。集群客户端显式**不支持事务与脚本**（`MULTI`/`EXEC`/`DISCARD` 等事务命令及 `EVAL`/`EVALSHA`/`FCALL` 等脚本命令直接抛 `RedisErrorException("... is not supported on a cluster client")`），调用方如需要事务/脚本应使用单节点客户端或自行保证单槽单连接。

#### Scenario: 跨槽多键

- **WHEN** 一条命令的多个键落在不同槽
- **THEN** 客户端拒绝执行并上报跨槽异常，不拆分成多条命令

#### Scenario: 事务与脚本不支持

- **WHEN** 调用方在 `ClusterClient` 上调用 `MULTI`/`EXEC`/`DISCARD` 或 `EVAL`/`EVALSHA`/`FCALL`
- **THEN** 客户端立即抛出 `RedisErrorException` 指明该命令在集群客户端不支持，不发送命令、不伪装成功（测试 `clusterRejectsTransactionsAndScripts` 覆盖）

### Requirement: 节点池组织

每种集群拓扑 MUST 按节点建立合适的池，并限定连接规模可预期。

#### Scenario: 单主无从

- **WHEN** 集群仅一个主节点、无从节点
- **THEN** 每个节点一个单节点池

#### Scenario: 多主多从

- **WHEN** 集群为多主且每主带从
- **THEN** 每个主节点一个主从池，从节点连接随主从池整体管理

#### Scenario: 仅读命令走从

- **WHEN** 命令为只读且目标节点的从节点可用
- **THEN** 允许在从节点上执行（集群从连接在读前发送 `READONLY`）；写命令不得路由到从节点

### Requirement: 拓扑刷新

客户端 SHALL 在启动、重定向、周期到期与连接失败这四种时机刷新拓扑，且刷新 MUST 串行执行。

#### Scenario: 周期刷新

- **WHEN** 到达刷新周期
- **THEN** 拉取全量槽区间并重建槽表，未变化的节点池复用

#### Scenario: 并发触发

- **WHEN** 多个线程同时触发刷新
- **THEN** 只有一次刷新实际执行，其余等待后读取新表

#### Scenario: 节点消失

- **WHEN** 刷新后某节点不再出现在拓扑中
- **THEN** 关闭其池并从槽表移除
