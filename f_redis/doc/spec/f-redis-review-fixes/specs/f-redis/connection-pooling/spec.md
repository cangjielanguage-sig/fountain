## ADDED Requirements

### Requirement: 共享池委派必须隔离连接级有状态与事务命令
经共享池逐次借还委派的 `ClientPoolCommand` 与 `SentinelClient` MUST 明确拒绝连接级有状态/事务命令（`MULTI`、`EXEC`、`DISCARD`、`WATCH`、`UNWATCH`、`SELECT`、`AUTH`、`HELLO`、`CLIENT REPLY/TRACKING/CACHING/NO-EVICT/NO-TOUCH`、`READONLY`、`READWRITE`、`ASKING`、`MONITOR`、`PSYNC`、`SYNC`、`QUIT`、`RESET` 等），或提供连接绑定机制；不得让状态串扰到其他请求。

#### Scenario: 共享池上发 MULTI
- **WHEN** 调用 `ClientPoolCommand.multi()` 或经 `SentinelClient` 委派调用
- **THEN** 在发送前抛出 `RedisErrorException`，不借出连接改变共享连接状态

### Requirement: 所有阻塞命令必须使用独立阻塞池
`TS.READ` 带 `BLOCK` 以及 `XREAD`/`XREADGROUP` 带 `BLOCK` 等其他阻塞形态 MUST 走独立阻塞池，不得占用普通命令池连接；该规则对 `ClientPool`、`MasterSlavePool`、`MultiPool`、`MultiMasterSlavePool` 与集群委派层全部生效。

#### Scenario: TS.READ BLOCK
- **WHEN** 以 `BLOCK` 选项调用 `tsRead`
- **THEN** 从阻塞池借出连接执行，普通池容量不受长时间阻塞影响

#### Scenario: 多主拓扑 XREAD BLOCK
- **WHEN** 在 `MultiPool`/`MultiMasterSlavePool` 上以 `blockMilliseconds` 调用 `tsRead`/`xread`/`xreadgroup`
- **THEN** 命令经阻塞池借出执行（普通池不被占用），且仍按同节点/同分片校验键

### Requirement: 读写分离的读己之写标记必须准确覆盖真实写键
`MasterSlavePoolCommand` 与 `MultiMasterSlavePoolCommand` 中所有修改数据的命令 MUST 在成功后登记实际被写键（含阻塞写、多键/目的键、批量写、手工变体与 `*STORE` 目标键）；只读命令 MUST NOT 过标；带键只读命令（Ro 脚本、LCS 的 `key2`、非阻塞 XREAD）MUST 用全部相关键判定 pending write，保证同线程刚写后读回主。

#### Scenario: 多键 store 目的键
- **WHEN** 同线程执行 `BITOP`/`SDIFFSTORE`/`SORT ... STORE` 等命令修改 `destkey`
- **THEN** 随后读取 `destkey` 走主库并读到新值，源键不被错误标记

#### Scenario: CMS.MERGE 与 JSON.MSET 写键标记
- **WHEN** 同线程执行 `CMS.MERGE dest source...` 或 `JSON.MSET k1 path v1 k2 path v2`
- **THEN** `CMS.MERGE` 仅标记目标键 `dest`（源键只读不得标记）；`JSON.MSET` 标记每个 triplet 的首项键；随后读取被写键均走主

#### Scenario: 只读命令漏键
- **WHEN** 同线程写 `key2` 后执行 `LCS key1 key2` 或写流后执行非阻塞 `XREAD`
- **THEN** 命令回主读，读到最新写结果

### Requirement: 多键命令同节点/同分片/同槽校验不得漏检
Cluster、`MultiPool`、`MultiMasterSlavePool` 三层 MUST 对 `PFMERGE`、`CMS.MERGE`、`SORT`/`SORT ... STORE` 以及 `BY`/`GET` 外部键模式等所有涉及键（含目标键、源键与外部键）执行同槽/同分片校验；跨槽或跨分片 MUST 在客户端抛出 `CrossSlotException`/契约异常，不得发往错误节点。

#### Scenario: 跨节点 PFMERGE
- **WHEN** 源键与目标键落在不同节点/槽
- **THEN** 客户端拒绝并抛出明确跨槽/跨分片异常

#### Scenario: SORT BY/GET 外部键
- **WHEN** `sort`/`sortStore` 的 `byPattern`/`getPatterns` 解析出与主键不同槽/分片的外部键
- **THEN** Cluster 抛 `CrossSlotException`、多主池抛同节点异常，不发往错误节点

### Requirement: 池拓扑状态访问必须并发安全且生命周期终态
Cluster、四类池与 Sentinel 的拓扑容器/关闭状态 MUST 通过锁、原子状态或不可变快照保护；`close()` MUST 幂等且为终态，关闭后不得再创建池或使用已摘除池；归还路径 MUST 在异常时关闭/归还客户端且不掩盖原始异常；`broadcastConcurrentImpl` MUST 在 `finally` 归零计数器。

#### Scenario: 并发切主与归还
- **WHEN** `MasterSlavePool.switchActive` 与 `releaseAfterFailure`/`borrow` 并发
- **THEN** 借还与标记看到同一 active+pool 快照，旧主连接不会还给新主池

#### Scenario: 并发摘分片
- **WHEN** 命令执行期间节点/分片被 `markUnavailable(kickUnavailable=true)` 摘除或 `close()` 执行
- **THEN** 已完成命令结果不被查表异常替换，客户端被归还或关闭，不泄漏连接

### Requirement: 无界资源与锁内 I/O 必须消除
连接/命令路径不得产生无界泄漏（刷新槽表失败连接、阻塞池创建竞态、订阅队列、`KeyIterator.seen` 等）；拓扑刷新/摘除/关闭 MUST 避免在全局锁内执行网络 I/O 或最长数秒的关池等待；`MOVED` 处理 MUST 使用 `SlotTable.withRange` 更新受影响槽而非每次全量刷新。

#### Scenario: 刷新槽表失败
- **WHEN** 种子节点 `CLUSTER SLOTS` 抛连接或协议异常
- **THEN** 本次创建的 `Resp` 立即关闭，不泄漏 TCP/fd

#### Scenario: MOVED 重定向
- **WHEN** 收到带 `(slot, host:port)` 的 MOVED
- **THEN** 用 `withRange` 更新该槽归属后重试，不触发全量槽刷新风暴
