# 设计：fmq 集群主从监听、故障转移与恢复同步门禁

> 需求见同目录 `proposal.md` 与 `specs/fmq/cluster/spec.md`。
> 只改 `fmq` 模块内部；`f_mq` 公开 API 与 `f_protocol` 命令号不变。

## 1. 目标与非目标

### 目标

1. 持续、主动监听节点表内全部节点（含已失效节点）的存活状态。
2. 引入主（`Primary`）/ 从（`Standby`）角色、任期 `term` 与当前主下标，并让状态在节点间持续传播。
3. 主节点失效时，存活从节点自动接管（任期递增）；原主恢复后自动成为从，完成主从互换、不回切。
4. 节点（含恢复节点）完成数据同步前不对外提供业务服务；同步失败按探测周期重试。

### 非目标与边界（明确不做）

- **不做队列所有权迁移 / 数据重分片**：fmq 现有的队列所有权由注册主题时按节点表轮转分配并持久化
  （`MQTopicAssignment.owners`），客户端按 owner 路由。主从角色是**集群协调层**的领导者语义，
  不改变各节点持有队列的分配；主节点失效期间，其持有队列的写入原本就无法被接受（客户端会收到
  `NOT_OWNER` 或连接失败），因此不存在「未同步的新消息」。节点恢复后的数据同步因此是：从当前主拉取
  元数据全量快照（覆盖离线期间的主题/组/墓碑变化）+ 按最新分配打开本机队列 + 刷盘。
- **不做强一致选举 / 多数派仲裁**：沿用现有「节点表 = `mqClient_hosts`」模型，无额外仲裁节点。
  网络分区时两侧可能各自认为主（旧主未收到更高任期），本设计不解决分区双主；文档与 README 需标注。
- **不实现备份副本的自动回放**：`BackupStore` 数据仍按既有机制落盘；恢复节点不向对端拉取消息段。
- **不改 `NodeRegistry` 的被动存活标记语义**：元数据反熵仍按 `isAlive`/`isKnownDead` 分层选点；
  集群探活使用独立状态数组，经过 `MQNodeTransport.send` 复用连接与重连。

## 2. 结构总览

```
fmq/src/cluster/
├── ClusterCoordinator.cj   # 新增：角色/任期/健康监听/故障转移/同步门禁状态机
├── MetaSyncer.cj           # 新增 syncFromPeer(peer): Bool 定向元数据同步
└── NodeRegistry.cj         # 不变（MQNodeTransport 生产实现）
fmq/src/server/
├── MQServer.cj             # 装配 coordinator、start/close、同步任务
├── MQServerOptions.cj      # 新增 clusterProbeInterval / clusterFailureThreshold（带默认值）
└── MQCommandExecutor.cj    # 新增加可选 servingGate + cluster 消息分派
```

依赖方向：`server` → `cluster` → `f_mq.base` / `f_protocol`；`cluster` 不依赖 `server`。
新增 `fmq/src/cluster/ClusterCoordinator.cj` 为 `protected` 类型（可执行模块内部）。

## 3. 数据与协议

### 3.1 角色与健康枚举

```cj
protected enum ClusterRole <: Equatable<ClusterRole> & ToString {
    | Primary
    | Standby
}

protected enum NodeHealth <: Equatable<NodeHealth> & ToString {
    | Unknown
    | Alive
    | Dead
}
```

### 3.2 集群状态载荷（`fmq.src/cluster` 内部）

复用现有 `REGISTER` + `MQInternalMessage{kind = "cluster"}` 信封，不新增命令号、不改 `f_mq`：

```cj
protected const CLUSTER_INTERNAL_KIND: String = "cluster"

@DataAssist[props fields]
protected class MQClusterState {
    private var senderIndex: Int64 = 0
    private var epoch: Int64 = 0             // 任期（term），协议字段名 epoch 避免与宏生成属性冲突
    private var primaryIndex: Int64 = -1
    private var role: String = "standby"     // "primary" / "standby"，仅用于日志与排障

    public init()
    public init(senderIndex: Int64, term: Int64, primaryIndex: Int64, role: String)  // term 写入 epoch
}
```

- 探活请求：发送本机 `MQClusterState`（`senderIndex = selfIndex`）。
- 探活应答：`MQProtocol.respond<MQClusterState>(request, 本机当前状态)`。
- 状态广播：主动发送同类型载荷（对端处理后同样会回一帧，广播方忽略）。
- 对端节点未升级（`kind != "cluster"`）：`onInternal` 返回 `ERROR`，探活方视为本次探测失败。

### 3.3 `ClusterCoordinator` 接口

```cj
protected class ClusterCoordinator <: Resource {
    protected init(transport: MQNodeTransport,
        probeInterval!: Duration = Duration.second * 5,
        failureThreshold!: Int64 = 3,
        syncTask!: (Int64) -> Bool)      // 入参 = 当前主下标；返回是否同步成功

    /** 启动：同步执行首轮探测/同步，然后启动周期定时器（幂等）。 */
    protected func start(): Unit
    /** 关闭：取消定时器、置 closed（幂等）。 */
    public func close(): Unit
    public func isClosed(): Bool

    /** 一轮探测：探活全部 peer → 采纳更高任期 → 初始化/故障转移判定 → 未同步则尝试同步。 */
    protected func probeOnce(): Unit
    /** 处理对端发来的 cluster 消息（探活请求 / 状态广播），返回应答消息。 */
    protected func onClusterRequest(request: Message): ?Message

    protected prop role: ClusterRole
    protected prop currentTerm: Int64
    protected prop primary: Int64        // -1 表示未知
    protected prop isSynced: Bool
    protected prop isServing: Bool
    protected func healthOf(index: Int64): NodeHealth
    protected func state(): MQClusterState
}
```

构造校验：`failureThreshold >= 1`、`probeInterval > 0`，否则 `IllegalArgumentException`。
`nodeCount` / `selfIndex` 取自 `transport`。

### 3.4 健康监听算法

`probeOnce()` 分三段，用互斥量串行（另加 `AtomicBool probing` 防定时器重入）：

1. **探测段**：对 `0..nodeCount` 中每个 `peer != selfIndex`（**不看当前健康状态**，`Dead` 也照发）：
   - 构造本机状态探针消息经 `transport.send(peer, msg)` 发送；
   - 有 `?Message` 且能解出 `MQClusterState` → `markAlive(peer)`：`health[peer]=Alive`、
     `consecutiveFailures[peer]=0`，收集该状态；
   - 有回包但载荷不是 `MQClusterState` 或发送失败/异常 → `markFailed(peer)`：失败计数 +1，
     达到 `failureThreshold` 时把 `health[peer]` 置为 `Dead`；未达阈值保持原状态（首次因 `Unknown` 仍是
     `Unknown`，`Alive` 节点在阈值前仍视为 `Alive`，避免单次抖动误切换）；
   - 收到 `Command.ERROR`（对端未识别 kind）按「存活但状态未知」处理：记为存活、不合并状态。
2. **采纳段**：把本机状态与所有收到的对端状态按 `(term, -primaryIndex)` 取最新（term 大者胜；
   同 term 时 `primaryIndex` 更小者胜；`primaryIndex = -1` 视为最小）。若胜者不是本机：
   - 采纳 `term` 与 `primaryIndex`；
   - 角色变为 `primaryIndex == selfIndex ? Primary : Standby`；
   - 若从 `Primary` 降为 `Standby` 或主下标发生变化：`synced = false`、`serving.store(false)`，
     记 WARN 日志，并广播新状态（从节点降级不广播也可，统一广播便于收敛）。
3. **判定与同步段**（在锁内决定动作，锁外执行 `syncTask`，回到锁内按「任期/主下标未变」才落结果）：
   - `health[selfIndex] = Alive`。
   - 若 `role == Standby` 且当前主未知（`primaryIndex < 0`）：
     - 当 `selfIndex == 0`，或下标小于 `selfIndex` 的所有节点均为 `Dead` 时 → `promote()`；
     - 否则等待（节点 0 可能尚未启动，避免从节点抢先称主）。
   - 若 `role == Standby` 且主存在、`primaryIndex != selfIndex`：
     - 若 `health[primaryIndex] == Dead`，且 `selfIndex` 是「非主节点中下标最小的存活节点」
       （所有 `k < selfIndex` 且 `k != primaryIndex` 的节点均为 `Dead`，或 `selfIndex` 更小）→ `promote()`；
     - 否则若主为 `Alive`（或未达失效阈值）且 `!synced` → 尝试 `syncTask(primaryIndex)`。
   - 若 `role == Primary` 且 `!synced` → 尝试 `syncTask(selfIndex)`。
   - `promote()`：`term += 1`；`primaryIndex = selfIndex`；`role = Primary`；`synced = true`
     （主节点对新状态无需从对端拉取；随后仍执行 `syncTask(selfIndex)` 补齐/刷盘，成功才置 `serving`）。
     升主后向全部 peer 广播状态。
   - `trySync(primaryIndex)`：调用 `syncTask(primaryIndex)`；返回 `true` 且期间 `term`/`primaryIndex`
     未被其它线程改变 → `synced = true`、`serving.store(true)`；返回 `false` 保持未就绪，下轮重试。
   - 同步执行在探测锁外，但 `probeOnce` 本身串行（`probing` 标志），因此 `start()` 的首轮同步是同步返回的，
     测试可直接断言 `isServing`；定时器回调里异常只记 WARN，绝不让定时器失效。

### 3.5 入站消息处理

`onClusterRequest(request)`：

1. 解 `MQClusterState`，解不出返回 `MQProtocol.fail(..., INTERNAL, "cannot decode MQClusterState")`；
2. 调用采纳逻辑（若对端任期更高立即降级并清 `synced`/`serving`，记 WARN）；
3. 返回 `MQProtocol.respond<MQClusterState>(request, state())`。

入站降级不就地执行 `syncTask`（避免阻塞对端探测）；下一轮 `probeOnce`（最长一个 `probeInterval` 后）
执行同步。服务门禁在降级瞬间已关闭，不会出现「带旧状态对外服务」。

### 3.6 服务门禁

`MQCommandExecutor` 构造参数新增 `cluster!: ?ClusterCoordinator = None`（默认 `None` 保持既有用例不变）。
`dispatch` 入口：

- `cluster == None` 或 `cluster.isServing` → 原逻辑；
- 否则调用 `isClusterControl(request)` 判断，放行仅以下三类内部信封：
  - `REGISTER` / `DEREGISTER` / `PUBLISH(_)` 命令且载荷是 `MQInternalMessage`；
  - 其 `kind` ∈ {`"cluster"`、`MQInternalKind.META_SYNC`、`MQInternalKind.BACKUP`}；
- 其余（含管理端注册/注销/统计、客户端发布/订阅/消费/确认/退订）统一返回
  `MQProtocol.fail(request, MQErrorCode.INTERNAL, "node not ready: data sync in progress")`，并记 DEBUG 日志。

`onInternal` 在 `kind == "cluster"` 时委派 `cluster.onClusterRequest(request)`；无 coordinator 返回 `INTERNAL`。

### 3.7 数据同步任务（`MQServer` 注入）

`syncTask(primaryIndex)`：

- `primaryIndex == selfIndex`（本机为主）：遍历 `meta.topics()` 调用 `queues.openTopic(assignment, selfIndex)`
  补开缺失队列，`queues.sync()` 刷盘；成功返回 `true`，异常记 WARN 返回 `false`。
- 否则（本机为从）：先 `syncer.syncFromPeer(primaryIndex)`（定向拉全量元数据快照并合并，失败返回 `false`），
  成功后同样遍历 `meta.topics()` 补开本机队列并 `queues.sync()`；成功 `true`。
- 为什么这就够了：队列所有权不迁移，离线期间其它节点不接受本机队列的写入；本机消息段日志在本地持久化，
  只需补齐离线期间错过的元数据（新主题/新订阅组/墓碑）并打开对应队列。

`MetaSyncer.syncFromPeer(peer): Bool`：

- `peer == selfIndex` → `true`；越界 → `false`；
- 发 `MQProtocol.metaSync(MQMetaSyncRequest(selfIndex))` 给指定 peer；
- 无应答 / `Command.ERROR` / 载荷不是 `MQMetaSnapshot` → 记 WARN 返回 `false`；
- 成功 → `mergeSnapshot(snapshot)` 返回 `true`。

### 3.8 `MQServer` 生命周期与装配

- `MQServerOptions` 末尾新增带默认值的命名参数：
  `clusterProbeInterval: Duration = Duration.second * 5`、`clusterFailureThreshold: Int64 = 3`；
  `fromConfig` 不传，沿用默认（本次不新增 `mqServer_*` 配置键）。
- 装配顺序：在 `MetaSyncer`、`QueueManager` 之后、`MQCommandExecutor` 之前构造 `ClusterCoordinator`
  （`transport = registry`，`syncTask` 闭包捕获 `meta`/`syncer`/`queues`）；把 coordinator 传给 executor。
- `start()`：在启动定时器之后、端口绑定之前调用 `coordinator.start()`（首轮探测+同步同步完成）；
  单节点/0 号节点同步成功后才绑定端口，既有单节点用例行为不变。
- `closeSteps()`：在 `antiEntropy` 之后、`registry` 之前新增 `("cluster", {=> coordinator.close()})`。
- 测试观测：`protected prop cluster: ClusterCoordinator` 暴露给包内用例驱动 `probeOnce()`。

## 4. 状态迁移表

| 当前状态 | 事件 | 动作 | 结果 |
| --- | --- | --- | --- |
| 任意 | 首轮探测，`primary<0` 且（`self=0` 或所有更小下标 Dead） | `term+1`，`primary=self`，广播 | `Primary`，执行 `syncTask(self)`，成功后 `serving=true` |
| Standby | 发现对端更高 term / 更小主下标 | 采纳 term/primary，`synced=false`，`serving=false` | 仍 Standby；下轮同步 |
| Standby（主存活） | 轮次触发且 `!synced` | `syncTask(primary)` | 成功则 `serving=true` |
| Standby（主 Dead） | 自身是下标最小存活者 | `term+1`，`primary=self`，广播 | 升 `Primary`，保持/恢复 `serving`（原已同步） |
| Primary | 收到更高 term / 同 term 更小主下标 | 降级 | `Standby`，`synced=false`，`serving=false`，下一轮同步 |
| 任意 | 探测失败未达阈值 | 仅累加失败计数 | 角色/门禁不变 |
| 任意 | 节点恢复应答 | 标 `Alive`、清零失败计数 | 按上述规则参与角色与同步 |

## 5. 并发与生命周期

- 监听状态（`role`/`term`/`primary`/`health`/`consecutiveFailures`/`synced`）由 `Mutex` 保护；
  `serving` 用 `AtomicBool`，`isServing()` 无锁读取（门禁在每条命令路径上都会调用）。
- `probeOnce` 用 `AtomicBool probing` 防止定时器与首轮启动重叠；`start()` 幂等，已启动/已关闭直接返回。
- 定时器 `Timer.repeat(probeInterval, probeInterval, {=> ...})` 回调内 try/catch 记 WARN；`close()` 取消定时器。
- 调用 `syncTask` 不持有集群状态锁，避免与探针应答路径互相阻塞；回调完成后二次校验 `(term, primaryIndex)`。

## 6. 测试策略（TDD）

- `ClusterCoordinator_test.cj`（`fountain::fmq.cluster`）：
  - 协议载荷 `MQClusterState` 的编码/解码与消息构造/解析往返；
  - 失效节点仍在后续轮次被探测（`FakeTransport.messagesSentTo(dead)` 第 4 轮仍增长）；
  - 阈值前恢复不判失效、达阈值判 Dead、恢复后标 Alive；
  - 0 号节点初始主、1 号节点采纳主并调用 `syncTask(0)` 后 `isServing=true`；
  - 主失效 → 1 号升主（`term=2`、`primary=1`、继续服务），2 节点与 3 节点多从竞选；
  - 从失效不切换；
  - 原主恢复采纳更高任期成为 Standby 并重新同步、不回切；原主仍自认主时被降级；
  - 同步失败：`isServing=false`、下轮重试成功后才 `true`；
  - 入站更高任期消息立即降级并关闭门禁。
  用 `FakeTransport` 模拟节点表、可用性与应答状态机；同步任务用可注入的计数/开关闭包。
- `MetaSyncer_test.cj`：`syncFromPeer` 成功合并快照、不可达/错误/非快照返回 `false`。
- `MQCommandExecutor_test.cj` / `MQServer_test.cj`：未就绪时业务命令返回
  `INTERNAL "node not ready: data sync in progress"`、内部三类消息放行；单节点启动后立即可服务；
  2 节点集成验证恢复节点同步前拒绝注册、同步后接受注册。
- 回归：`fmq` 全量 `cjpm test` 通过。

## 7. 文档与交付

- 落盘 `fmq/doc/spec/cluster/`：`proposal.md`、`specs/fmq/cluster/spec.md`、`design.md`、`tasks.md`。
- 同步 `openspec/changes/cluster/` 下同名四件套；archive 后再用最终版覆盖 `fmq/doc/spec/cluster/`。
- `fmq/README.md` / `README_en.md` 新增「集群角色与故障转移」与「恢复同步门禁」说明，并在已知限制中
  标注无投票仲裁、队列所有权不迁移。
