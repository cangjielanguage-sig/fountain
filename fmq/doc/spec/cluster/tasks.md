# 任务：fmq 集群主从监听、故障转移与恢复同步门禁

> 规则：每个编码任务严格 TDD（先写失败用例并确认失败 → 最小实现 → 重构），测试通过后才勾选。
> 所有编译/测试在 WSL Ubuntu-24.04 执行，先 `source /mnt/d/docs/work/cangjie/cangjie.sh`。

## 0. 准备与规划产物

- [x] 0.1 复核现场：`openspec list --json`、`openspec status --change cluster --json`、基线阅读
      （`NodeRegistry` / `MetaSyncer` / `MQServer` / `MQCommandExecutor` / `MQServerOptions`）
- [x] 0.2 产出 `proposal.md`、`specs/fmq/cluster/spec.md`、`design.md`、`tasks.md`
      并同步至 `openspec/changes/cluster/` 与 `fmq/doc/spec/cluster/`
- [x] 0.3 `openspec validate cluster --strict` 通过

## 1. 集群状态载荷与协议

- [x] 1.1 Red：`ClusterCoordinator_test.cj` 写 `MQClusterState` 经
      `MQInternalMessage(kind="cluster")` 的编码/解码往返用例（字段 senderIndex/term/primaryIndex/role 完整一致）
- [x] 1.2 Green：新增 `ClusterCoordinator.cj` 中的 `CLUSTER_INTERNAL_KIND`、`ClusterRole`、`NodeHealth`、
      `MQClusterState`（`@DataAssist[props fields]`）与内部消息构造/解析辅助
- [x] 1.3 回归：现有 cluster 测试不受影响

## 2. 节点健康持续监听

- [x] 2.1 Red：`FakeTransport` 模拟 2 节点：对端不可达连续 3 轮 `probeOnce()` → `healthOf(peer)==Dead`；
      第 4 轮仍向该 peer 发送探针（消息数继续增长）
- [x] 2.2 Red：阈值前（第 1 次失败后）对端恢复应答 → 保持存活、不判失效、不切换角色
- [x] 2.3 Red：已判 Dead 的节点恢复应答 → 立即 `Alive`、失败计数清零
- [x] 2.4 Green：实现 `ClusterCoordinator` 探测段（`probeOnce` 遍历全部 peer、`failureThreshold` 累加、
      `markAlive`/`markFailed`、`healthOf`）
- [x] 2.5 Green：`onClusterRequest` 应答本机 `MQClusterState`；`FakeTransport` 用例装配应答器

## 3. 角色、任期与初始主

- [x] 3.1 Red：单节点 `probeOnce()` → `role==Primary`、`currentTerm==1`、`primary==0`、
      `syncTask(0)` 被调用且成功后 `isServing`
- [x] 3.2 Red：0 号节点 + 1 号节点（1 号可探测 0 号声明主）→ 1 号采纳 `term=1`、`primary=0`、
      `role==Standby`，并调用 `syncTask(0)` 后 `isServing`
- [x] 3.3 Red：更高任期（`term=2, primary=1`）到达时本地节点（无论曾为主/从）采纳并确定角色；
      同任期不同主下标取较小者
- [x] 3.4 Green：实现 `state()`、采纳段（`applyStateLocked`）、角色推导、同任期裁决与状态广播

## 4. 主节点失效自动接管与从节点失效

- [x] 4.1 Red：2 节点 0 为主、1 为从（已同步、可服务）；0 连续 3 轮不可达 → 1 自动升主
      （`term=2`、`primary=1`、仍 `isServing` 且调用 `syncTask(1)` 补齐）
- [x] 4.2 Red：3 节点 0 为主、1/2 为从；0 失效后仅 1 升主；2 在探测到 1 的状态后采纳 `term=2`、主下标 1
- [x] 4.3 Red：从节点失效而主存活 → 主角色/任期不变、继续 `isServing`
- [x] 4.4 Green：实现 `promote()`、失效判定分支（最小下标存活从节点接管）与升主广播

## 5. 失效节点恢复与主从互换

- [x] 5.1 Red：1 已升 `term=2` 主；0 恢复后探测到 1 的状态 → 采纳 `term=2`、`primary=1`、
      `role==Standby`，不发起回切；`isServing` 在同步成功前为 false，成功后为 true
- [x] 5.2 Red：0 未重启、本地仍为 `term=1` 主，重新可达并探测到 1 的 `term=2` 状态 → 降级为 `Standby`、
      门禁关闭并触发重新同步
- [x] 5.3 Red：入站 `onClusterRequest` 带来更高任期状态 → 立即降级并关闭 `isServing`（不就地阻塞同步）
- [x] 5.4 Green：采纳段接入降级/换主时重置 `synced=false`、`serving=false`，探测轮次执行同步

## 6. 数据同步与重试门禁

- [x] 6.1 Red：从节点 `syncTask` 首次返回 false → `isServing==false`；下一轮 `probeOnce()` 再次调用后返回
      true → `isServing==true`
- [x] 6.2 Red：`syncTask` 执行期间主下标变化（任期刷新）→ 回调结果不把旧主同步标记为已同步
- [x] 6.3 Green：实现 `trySync`（锁外执行、回锁校验 term/primaryIndex 后再置 `synced`/`serving`）
- [x] 6.4 Green：构造参数校验（`failureThreshold >= 1`、`probeInterval > 0`）、`start()`/`close()` 幂等

## 7. 元数据定向同步（MetaSyncer）

- [x] 7.1 Red：`MetaSyncer_test.cj` 新增 `syncFromPeer`：成功应答快照 → 返回 true 且本地合并；
      不可达 → false；`Command.ERROR` → false；载荷非快照 → false
- [x] 7.2 Green：实现 `MetaSyncer.syncFromPeer(peer): Bool`（复用 `mergeSnapshot`，失败记 WARN）

## 8. 命令门禁与消息分派（MQCommandExecutor）

- [x] 8.1 Red：`MQCommandExecutor_test.cj`：注入未就绪 coordinator（或用可开关 gate）→ 外部
      REGISTER 主题 / PUBLISH 记录 / SUBSCRIBE / CONSUME / ACK 返回 `ERROR(INTERNAL,
      "node not ready: data sync in progress")`；`cluster` / `metaSync` / `backup` 内部消息放行
- [x] 8.2 Red：`kind=="cluster"` 且已装配 coordinator → 委派 `onClusterRequest` 并返回状态应答
- [x] 8.3 Green：`MQCommandExecutor` 新增可选 `cluster` 参数、`dispatch` 门禁判定与 `onInternal` 分派

## 9. MQServer 装配与服务端集成

- [x] 9.1 Red：`MQServer_test.cj` 新增用例——`MQServerOptions` 新增集群探测参数；单节点启动后即可服务、
      `cluster.role==Primary`；2 节点（第二个节点启动时从节点向主同步元数据）在同步前拒绝外部注册、
      同步成功后接受；关闭顺序包含 cluster 步骤
- [x] 9.2 Green：`MQServerOptions` 新增 `clusterProbeInterval`/`clusterFailureThreshold`；
      `MQServer` 构造协调器与 `syncTask`、注入 executor、`start()` 启动、`closeSteps()` 关闭；
      暴露 `protected prop cluster`
- [x] 9.3 `fmq` 全量 `cjpm test` 全绿（既有用例无回归）

## 10. 文档、验证与归档

- [x] 10.1 更新 `fmq/README.md` 与 `fmq/README_en.md`（集群角色、监听、故障转移、恢复门禁、已知限制）
- [x] 10.2 `openspec validate cluster --strict` 通过；`fmq` 全量回归通过
- [x] 10.3 `openspec verify`（或回退：validate + 三对齐手工核对）无 CRITICAL
- [x] 10.4 `openspec archive cluster --yes` 并用最终版覆盖 `fmq/doc/spec/cluster/`
