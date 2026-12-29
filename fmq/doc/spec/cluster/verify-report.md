# 验证报告：cluster（fmq 集群主从监听、故障转移与恢复同步门禁）

- 变更：`cluster`
- 基线：`sts/1.3.x`（`9f833bca1`）
- 验证范围：`fmq` 模块 + 两份 README + `fmq/doc/spec/cluster/` 规格副本
- 验证结论：**通过（无 CRITICAL）**；`fmq` 全量回归 398/398 通过。

## 1. Completeness（完整性）

| 检查项 | 结果 | 证据 |
| --- | --- | --- |
| tasks.md 全部任务完成 | 通过 | 1.1–10.4 全勾；仅归档动作在归档后完成 |
| delta 规格每条 Requirement 有代码落点 | 通过 | 见下表 |
| 每个 Scenario 有用例覆盖 | 通过 | `ClusterCoordinator_test.cj` 13 例、`MetaSyncer_test.cj` 2 例、`MQCommandExecutor_test.cj` 1 例、`MQServer_test.cj` 2 例 |
| `openspec validate cluster --strict` | 通过 | `Change 'cluster' is valid` |

## 2. Correctness（正确性）

| Requirement | 实现落点 | 用例 |
| --- | --- | --- |
| 持续监听节点状态（含失效节点） | `ClusterCoordinator.probeOnce` 遍历全部 peer（不看 health），`markFailed` 阈值累加，`markAlive` 一次成功即恢复 | `deadNodeKeepsBeingProbedAndRecovers`、`jitterBeforeThresholdAndStandbyFailureKeepPrimary` |
| 主从角色、任期与初始主 | `ClusterCoordinator.evaluate/canSelfBootstrapLocked/promoteLocked`、`applyRemoteLocked`（更高 term / 同 term 更小主下标优先）、`MQClusterState` 载荷 | `bootstrapPromotesNodeZeroAndStandbyAdopts`、`higherTermAdoptedAndTieBreakByLowerPrimary`、`probeCarriesClusterStatePayload` |
| 主节点失效自动接管 | `isLowestAliveStandbyLocked` + `promoteLocked` + `broadcastStateToPeers` | `primaryFailurePromotesStandby`、`multiStandbyElectionPicksLowestAlive` |
| 失效节点恢复后主从互换 | `applyRemoteLocked` 降级/采纳更高任期、换主重置 `synced/serving` | `recoveredOldPrimaryBecomesStandbyAfterSync`、`restartedOldPrimaryJoinsAsStandby`、`inboundHigherTermImmediatelyStopsServing` |
| 恢复节点完成数据同步后才对外服务 | `ClusterCoordinator.runSync`（锁外同步 + 回锁校验 term/primary）、`MQCommandExecutor.gatePasses/isClusterControlTraffic`、`MetaSyncer.syncFromPeer`、`MQServer` 注入 `syncTask` + `clusterCoordinator.start()` | `syncFailureKeepsGateAndRetries`、`syncCompletingAfterTermChangeIsDiscarded`、`notReadyGateRejectsBusinessCommandsAndAllowsControl`、`recoveringNodeRejectsUntilSynced`、`syncFromPeerMergesTargetedSnapshot`、`syncFromPeerFailureReturnsFalse` |

关键边界实测：

- 阈值前（1/3 次失败）对端恢复：不判失效、不切换、不关闭门禁。
- 已判失效节点后续每轮仍发送探针（`messagesSentTo` 递增）。
- 同步回调执行期间收到更高任期状态：本地立即降级/关闭门禁，回调成功结果被丢弃（`syncCompletingAfterTermChangeIsDiscarded`）。
- 门禁期间仅放行 `cluster` / `metaSync` / `backup` 三类内部消息；未就绪错误统一为 `ERROR(INTERNAL, "node not ready: data sync in progress")`。
- `close()` 顺序包含 `cluster`（反熵之后、备份之前）；`close()`/`start()` 幂等。

## 3. Coherence（一致性）

| 检查项 | 结果 | 说明 |
| --- | --- | --- |
| 遵循 design.md 的模块边界与依赖方向 | 通过 | `server → cluster → f_mq.base/f_protocol`；未改 `f_mq` / `f_protocol` 公开契约 |
| 无新增协议命令号 | 通过 | 复用 `REGISTER` + `MQInternalMessage{kind="cluster"}` |
| 代码风格与既有模式一致 | 通过 | `protected` 可见性、`@DataAssist[props fields]`、`Resource` 生命周期、日志分级、单测布局同层 |
| README 中英同步 | 通过 | `fmq/README.md` 与 `README_en.md` 均新增集群章节并更新关闭顺序与已知限制 |
| 文档与实现字段命名一致 | 通过 | 载荷字段 `epoch`（承载 term）已在 design.md 标注；`clusterProbeInterval`/`clusterFailureThreshold` 与选项一致 |
| 既有回归无破坏 | 通过 | `fmq` 全量 398/398；`closeSyncsQueuesExactlyOnce` 期望序列已随新增 `cluster` 步骤更新 |

## 4. 遗留与说明（WARNING/SUGGESTION 无阻塞）

- 无多数派仲裁：网络分区时旧主可能继续服务（原设计已列明非目标与已知限制）。
- 数据同步范围为「元数据快照 + 本机队列补齐/刷盘」：队列所有权不迁移，不搬运消息段；备份副本自动回放仍属后续能力。
- 探测周期/失效阈值当前经 `MQServerOptions` 注入（默认 5s / 3 次），未新增 `mqServer_*` 配置键。
