# 变更提案：fmq 集群主从监听、自动故障转移与恢复同步门禁

## Why

fmq 当前只有被动的节点存活标记（`NodeRegistry` 仅在调用失败时改状态）与元数据反熵，没有主从角色、
自动故障转移，也没有「恢复节点先同步数据再对外服务」的门禁。运行期任意节点失效只会在下一次调用时
被记为不可达，没有持续探测，更没有「主失效由从接管、原主恢复后变为从」的明确语义。

## What Changes

- 新增 `fmq/src/cluster/ClusterCoordinator.cj`：
  - **持续监听节点状态**：按固定周期主动探测节点表中的所有其它节点；已判定失效的节点每一轮仍继续探测，
    恢复后自动标回存活。连续失败达到阈值才判失效，避免单次抖动误切换。
  - **主从角色与任期**：每个节点维护角色（Primary / Standby）、任期（term）与当前主下标；
    初始节点表下标的 0 号节点在无更高任期信息时成为主，其余节点为从。
  - **主节点自动故障转移**：主节点被判定失效后，存活从节点中**下标最小**者自动升为主并递增任期、广播状态；
    其它从节点采纳更高任期。任意从节点失效不改变主从角色，主节点继续服务。
  - **恢复与主从互换**：失效节点恢复后从对端获知更高任期与当前主，自动成为从；原主（若仍自认主）
    在收到更高任期状态时降级为从；当前主保持主位，不回切，完成「主从地位互换」。
  - **先同步后服务**：节点（含恢复节点）在确定角色后必须先完成数据同步——从当前主拉取元数据全量快照、
    按最新分配补齐并打开本机队列并刷盘——同步完成前 `serving=false`，对外部命令返回明确 ERROR；
    同步失败则每个探测周期重试，期间继续拒绝对外服务。
- 新增集群内部通信载荷 `MQClusterState`，承载在现有 `REGISTER` + `MQInternalMessage{kind="cluster"}`
  信封中：`MQNodeTransport.send` 探活请求、应答与角色广播共用同一载荷；不新增 `f_protocol` 命令，
  不改 `f_mq` 公开 API。
- `MetaSyncer` 新增定向同步 `syncFromPeer(peer): Bool`（只向当前主拉快照并合并），供恢复同步使用。
- `MQCommandExecutor` 增加可选服务门禁：未就绪时仅放行集群控制（`cluster`）、元数据复制（`metaSync`）
  与备份复制（`backup`）三类内部消息，业务命令（发布/消费/订阅/管理写操作等）一律返回
  `ERROR(INTERNAL, "node not ready: data sync in progress")`。
- `MQServer` 装配并启动/关闭 `ClusterCoordinator`；`MQServerOptions` 追加探测周期与失效阈值可选参数
  （默认 5s / 3 次），单节点与既有配置默认行为兼容。
- 同步更新 `fmq/README.md`、`fmq/README_en.md`。

## Capabilities

### New Capabilities

- `fmq/cluster`: fmq 节点持续监听、主从角色与任期、自动故障转移、恢复后的主从互换，以及恢复节点数据同步完成前不对外服务的门禁。

### Modified Capabilities

（无；本次能力为新增，既有 `fmq/metadata-cluster` 的复制语义不变，仅新增定向同步入口。）

## Impact

- 代码：`fmq/src/cluster/ClusterCoordinator.cj`（新增）、`fmq/src/cluster/MetaSyncer.cj`、
  `fmq/src/server/MQCommandExecutor.cj`、`fmq/src/server/MQServer.cj`、`fmq/src/server/MQServerOptions.cj`；
  测试新增 `fmq/src/cluster/ClusterCoordinator_test.cj` 并补充相关模块用例。
- 协议：复用现有命令与内部信封，新 kind `"cluster"`；不新增命令号，兼容未升级节点（旧节点对未知内部
  kind 返回 `ERROR`，被探活视为未连通）。
- 公开 API：`f_mq` 无变更；`fmq` 可执行模块内部类型变化。
- 文档：`fmq/doc/spec/cluster/` 四件套、两份 README（中英成对）。
- 依赖：无新增第三方或 fountain 模块依赖。
