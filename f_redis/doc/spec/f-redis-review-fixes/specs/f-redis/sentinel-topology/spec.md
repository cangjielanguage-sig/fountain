## ADDED Requirements

### Requirement: Sentinel 控制命令必须受超时约束
`sendSentinel` MUST 将配置的 `timeout` 传给每次控制命令读取；Sentinel 无响应/半开连接时 MUST 在超时后关闭连接、抛 `ConnectionException` 并轮转下一个 Sentinel 地址，不得无限阻塞数据面。

#### Scenario: Sentinel 假死
- **WHEN** 当前 Sentinel 接受连接但不回复控制命令
- **THEN** 在配置超时内失败并尝试下一个 Sentinel，调用线程不被永久阻塞

### Requirement: 拓扑事件监听必须配合定期全量刷新
Sentinel 拓扑维持 MUST 同时包含事件订阅触发刷新与可配置的定期全量刷新：构造参数 `periodicRefreshInterval!: Duration` 默认 30 秒，并透传至门面/静态工厂入口；正常态无事件推送时仍能按周期校准拓扑。事件监听连接重连退避 MUST 仅在连接稳定后重置，避免连接抖动退化为固定 1s 重连。

#### Scenario: 事件通道无推送
- **WHEN** 事件订阅已连接但 Sentinel 长时间不推送拓扑事件
- **THEN** 客户端在刷新周期到达后执行全量拓扑刷新

### Requirement: Sentinel 关闭与多主降级状态必须一致且可观测
`closed`、监听线程与 `dataPool` 的关闭路径 MUST 同步且幂等，关闭后不得泄漏线程/连接或重建池；多主拓扑中主不可达且无可达从的分片在 `kickUnavailable=false` 时 MUST 保留环位置与不可用状态，仅在 `kickUnavailable=true` 时摘环；单分片 `ClientPool` 形态 MUST 同步 `activeAddr`，`markUnavailable`/`isUnavailable` 行为一致。

#### Scenario: 并发 close 与命令
- **WHEN** 两个线程同时调用 `close()` 或 `close()` 与刷新并发
- **THEN** 后台监听线程与所有数据池被关闭一次且无新池创建

#### Scenario: 刷新/关闭不在持锁期间做网络 I/O 或关池等待
- **WHEN** `refreshShard`/`shard` 降级重探测/`close` 执行且其他线程正借还数据池
- **THEN** Sentinel 控制命令探活、探测建池与旧池关闭在 `poolMutex` 外完成（构造新池→原子替换→锁外关闭旧池），调用方不被长时间阻塞

#### Scenario: 失联主分片保留
- **WHEN** 多主中某分片主不可达且无可达从，且 `kickUnavailable=false`
- **THEN** 哈希环位置保留，该分片命令失败，其他分片键不迁移；`isUnavailable` 返回 true

### Requirement: Sentinel 拓扑同步保持幂等与失败安全
`syncMaster()` 多主分支 MUST 在拓扑未变化时返回 `false` 且不重建数据池；`rebuildLocked()` MUST 先构造新池再替换并关闭旧池，建池失败不得丢弃仍健康的数据池，且需有失败节流；提升节点判定 MUST 基于可达从节点集合。

#### Scenario: 拓扑未变同步
- **WHEN** 多主拓扑未变化时调用 `syncMaster()`
- **THEN** 返回 `false`，既有数据池不被关闭或重建
