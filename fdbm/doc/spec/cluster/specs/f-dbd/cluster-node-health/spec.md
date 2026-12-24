# Spec Delta

## Purpose

定义 f_dbd 多节点 fdbm 客户端数据源的节点健康监听：持续探活各节点，失效时从集群连接池的选择范围排除并继续监听，恢复后重新加入，且排除与恢复过程不重建整个连接池。

## ADDED Requirements

### Requirement: 周期节点健康探活

多节点数据源 MUST 在后台按 `multidbm_nodeCheckInterval` 周期对每个 fdbm 节点执行独立的有界探活（经驱动的建链 `PING`，超时取 `multidbm_nodeCheckTimeout`），不占用节点连接池中的连接，也不发送 SQL。

#### Scenario: 节点在线探活成功

- **GIVEN** 两个 fdbm 节点均正常监听，配置了合法的检查周期与超时
- **WHEN** 健康监听执行一轮
- **THEN** 两个节点均保持在线，业务请求继续按权重与算法分发

#### Scenario: 节点宕机被探活发现

- **GIVEN** 一个节点正常、另一个节点端口已关闭（或对 `PING` 无响应）
- **WHEN** 健康监听执行一轮
- **THEN** 无响应节点被标记为离线，正常节点保持在线

### Requirement: 失效节点从集群连接池排除

节点被标记离线后，`MultiDatasource.connect()` MUST NOT 再选择该节点；仅在在线且权重为正的节点之间按原有 `multidbm_loadbalance` 权重与算法选择。

#### Scenario: 失效节点不再接到请求

- **GIVEN** 两个节点等权轮询，其中一个节点已被探活标记离线
- **WHEN** 连续借用并归还连接
- **THEN** 全部请求只落到在线节点，离线节点收到的业务请求数为 0

#### Scenario: 全部节点离线

- **GIVEN** 全部节点均被标记离线
- **WHEN** 调用 `connect()`
- **THEN** 抛 `DbdException`，错误码为 `TIMEOUT`，不等待也不命中任何已排除节点

#### Scenario: 零权重节点恢复也不被选择

- **GIVEN** `multidbm_loadbalance` 为 `roundrobin,1,0`，零权重节点离线后恢复
- **WHEN** 连续借用并归还连接
- **THEN** 请求仍全部落到正权重节点

### Requirement: 离线节点持续监听与恢复重入

节点离线后 MUST 继续参与后续每轮探活；一旦探活成功，MUST 重新标记为在线并加入选择表，恢复其原始权重，无需重建数据源或调用方重启。

#### Scenario: 失效节点恢复后重新分担负载

- **GIVEN** 两个节点等权轮询，其中一个节点离线并被排除
- **WHEN** 该节点恢复监听且下一轮探活成功
- **THEN** 两个节点重新按权重共同承接请求，恢复节点收到业务请求

#### Scenario: 离线节点探活失败不改变状态

- **GIVEN** 一个节点已处于离线状态且仍未恢复
- **WHEN** 后续每轮探活继续失败
- **THEN** 该节点保持离线，其余在线节点负载均衡不受影响

### Requirement: 排除与恢复不重建整个连接池

排除与恢复 MUST 只切换负载均衡选择表；已创建的节点连接池与数据源实例 MUST 保持不变，不得关闭、销毁或重新创建连接池；在线节点池内既有连接在状态切换前后可继续复用。

#### Scenario: 在线节点池连接跨状态切换复用

- **GIVEN** 两个节点等权轮询、`maxSize = 1` 且不启用借出检查，先从第一个节点借还一条连接
- **WHEN** 第二个节点被探活排除，再恢复，并再次从第一个节点借还连接
- **THEN** 前后从第一个节点借到的连接为同一个池化连接实例，节点池未被重建

#### Scenario: 离线节点恢复后复用原池

- **GIVEN** 一个节点先被排除、其连接池保留
- **WHEN** 该节点恢复并重新被选择
- **THEN** 使用原有连接池借出连接，不因恢复动作重建该节点池

### Requirement: 节点监听配置与生命周期

`multidbm_nodeCheckInterval` 与 `multidbm_nodeCheckTimeout` MUST 以毫秒解析；缺省、非法或非正数时 MUST 回落默认值 `5000` 与 `1000`。`close()` MUST 取消监听定时器并保持幂等；关闭后 `connect()` MUST 抛 `DbdException(CONFIG)`。

#### Scenario: 配置解析与默认值

- **GIVEN** 显式配置 `multidbm_nodeCheckInterval=80`、`multidbm_nodeCheckTimeout=120`
- **WHEN** 读取配置
- **THEN** 解析为 `80ms` 与 `120ms`；未配置或配置非法/非正数时分别回落 `5000ms` 与 `1000ms`

#### Scenario: 后台定时探活生效

- **GIVEN** 检查周期配置为较短值（如 `40ms`）且节点连接已关闭
- **WHEN** 等待超过一个检查周期后发起业务请求
- **THEN** 后台探活已将失效节点排除，请求只落到在线节点

#### Scenario: 关闭释放监听

- **GIVEN** 一个运行中的多节点数据源
- **WHEN** 调用 `close()`（可重复调用）
- **THEN** 定时器被取消、连接池全部关闭，后续 `connect()` 抛 `DbdException(CONFIG)`
