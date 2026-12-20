## ADDED Requirements

### Requirement: 槽表刷新与关闭必须资源安全、并发终态
`ClusterClient` 每次刷新槽表创建的 `Resp` MUST 在所有失败路径关闭；`closed` MUST 通过锁/原子状态保护，`close()` 幂等且为终态，关闭后 `poolForNode`/刷新 MUST 不再创建池；已存在主节点的从节点配置变化时 MUST 重建该节点池（复用条件包含从节点集合一致）。

#### Scenario: 刷新失败释放连接
- **WHEN** 种子节点在 `CLUSTER SLOTS` 时抛异常
- **THEN** 临时 `Resp` 连接被关闭后继续尝试下一个种子

#### Scenario: 从节点变更
- **WHEN** 刷新得到的某主节点从节点列表变化
- **THEN** 旧 `MasterSlavePool` 被关闭并替换为含新从配置的池，后续读分流使用新从节点

### Requirement: MOVED/ASK 与槽级更新符合规格
收到 `MOVED` MUST 使用报文中的槽位与目标节点通过 `SlotTable.withRange` 更新受影响槽并重试，不得每次触发全量 `refreshSlots()`；`CLUSTERDOWN`/周期/连接失败触发的刷新与读路由不得在持全局锁期间做网络 I/O 或长时间关池等待。

#### Scenario: 单槽 MOVED
- **WHEN** 服务端返回 `MOVED <slot> <host>:<port>` 且种子暂不可达
- **THEN** 客户端按该槽直接重路由并保留原命令语义，不因种子不可达覆盖原 MOVED

### Requirement: 跨槽校验与公开开关语义正确
`PFMERGE`、`CMS.MERGE`、`SORT ... STORE` 等跨键命令 MUST 对所有键做同槽校验；`kickUnavailable` 公开参数 MUST 在集群模式真实生效或在门面路径明确提示被忽略，不得静默失效。

#### Scenario: Cluster 多键跨槽
- **WHEN** `pfmerge`/`cmsMerge`/`sortStore` 的键属于不同槽
- **THEN** 抛出 `CrossSlotException`，不向任一节点发送命令

### Requirement: 节点地址解析兼容 IPv6 并校验端口
`parseNode`/`parseRedirect`/`parsePort` MUST 正确定位端口分隔符以兼容 `[IPv6]:port` 与 `host:port`，并校验端口在 `1..65535`，异常统一为 `RedisErrorException`。

#### Scenario: IPv6 节点地址
- **WHEN** MOVED 或节点表给出 `[::1]:6379`
- **THEN** 解析得到 host `::1` 与端口 `6379`
