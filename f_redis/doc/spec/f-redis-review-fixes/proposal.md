# Proposal: f_redis 审查缺陷修复

## Why

`f_redis` 模块在 2026-12-19 的代码审查中发现大量协议正确性、并发安全、资源生命周期、读写路由、文档契约与测试有效性问题，当前合入风险偏高。审查报告明确给出 **33 条严重**缺陷作为合入阻塞项，以及 **65 条一般**、**78 条轻微**缺陷需要统一收敛。本变更将这些缺陷全部纳入可追踪的修复计划，逐条映射问题编号并补充回归测试。

## 审查范围与基线

- **审查日期**：2026-12-19
- **审查范围**：`f_redis` 单模块（164 个文件：120 个 `.cj` + 44 个 `.md`，全量审查）
- **基线**：分支 `feature/redis` → `master` 的 diff；`f_redis` 为新增模块，除标注「存量」外均属本次改动
- **输入**
  - `reviews/202612191914_f_redis/todo.md`：收录全部「严重」「一般」缺陷（98 条，含存量 1 条）
  - `docs/review/2026-12-19/f_redis.md`（v1，合并 20 份子轮报告）：完整缺陷报告，含 78 条「轻微」项
  - 辅助过程记录：`reviews/202612191914_f_redis/scope.md`、`modules.md`、`review_summary.md`
- **报告统计**

| 类别 | 数量 | 是否纳入本变更 |
| --- | --- | --- |
| 严重 | 33 | 全部纳入 |
| 一般 | 65（含存量 1） | 全部纳入 |
| 轻微 | 78 | 全部纳入 |
| 缺陷合计 | 176 | 全部纳入 |
| 优化可行性方案（堆内存 8 / CPU 11） | 19 | 不纳入 |
| 待验证假设 | 54 | 不纳入 |

> 优化可行性方案均无改前基线数据，待验证假设仅作为下一轮实测清单，二者不构成本轮缺陷修复范围。

## What Changes

- **协议与命令契约**：修复选项组引导关键字、JSON/命令回复转换形状、接口返回类型、毫秒级超时编码、浮点解析、`LuaValue` 错形状语义、`normalizeReply` 与 `WITHSCORES` 读取不一致。
- **RESP 健壮性与订阅**：修复看门狗线程膨胀、解码器无界预分配/递归/行长度/指数循环、RESP2 订阅消息丢弃、非 UTF-8 payload 线程死亡、订阅队列无界、订阅写 socket 无锁、写失败 fd 泄漏、协议错误不回滚/不断连、推送分发接线（公开 `onPush`/`droppedPushCount`，无回调时丢弃计数可观测）与协议类型可见性收口（`Reply` 保持模块内 `protected`、`rawExecute`/`rawExecuteBytes` 返回 `PendingReply`、`PushFrame` 作为公开回调载荷类型可见，并同步 `docs/08`）。
- **并发与资源生命周期**：修复 Cluster `close`/`pools`/刷新竞态与 `Resp` 泄漏、三个池类型与委派层无锁拓扑访问、`MasterSlavePool` 双原子引用错配、`MultiPool.broadcastConcurrentImpl` 永久阻塞、连接级有状态/事务命令串扰、Sentinel 关闭/监听/`dataPool` 竞态与控制面超时、多主失联分片被摘环问题、大粒度锁内 I/O 与关池等待。
- **读写分离与路由**：修复 `TS.READ BLOCK` 未走阻塞池、写命令读己之写标记漏标/错标、只读命令漏检键参数、Cluster/MultiPool/MultiMasterSlavePool 三层多键同分片校验漏检、Cluster 从节点拓扑刷新、MOVED 按受影响槽更新。
- **文档、生成器、API 与合规**：同步 `README`、`docs/01~09`、`doc/spec/f-redis-client`、`03` 清单、`scripts/README.md` 与实现；修复生成器双路径漂移、可选参数默认值缺失、互斥选项校验、重复参数建模、死代码/重复逻辑；补齐 `Apache-2.0` 版权头与弱断言/虚假覆盖测试。
- **接口/行为调整**：对高风险契约按规格统一（例如共享池拒绝连接级有状态/事务命令、公开返回类型按真实回复修正、`*BLOCK` 重复策略建模修正、`XREAD` 空结果语义修正）；涉及公开 API 的收窄或签名变更在 design 的风险与兼容性章节列明。

## Capabilities

### Modified Capabilities

- `f-redis/resp-protocol`: 协议编解码边界、超时实现、连接关闭语义、RESP2/3 订阅与推送分发、`Reply` 可见性。
- `f-redis/command-api`: 命令参数拼装、选项组关键字与互斥校验、接口返回类型、可选参数默认值、可重复 block 参数与生成器契约。
- `f-redis/connection-pooling`: 池并发安全与生命周期、读己之写标记、阻塞池接线、共享池连接级命令隔离、多键同分片校验、拓扑刷新与锁粒度。
- `f-redis/sentinel-topology`: Sentinel 控制命令超时、关闭/监听/数据池同步、定期全量刷新、多主失联分片保留、退避策略与状态一致。
- `f-redis/cluster-routing`: 槽刷新资源回收、MOVED 槽级更新、从节点拓扑刷新、跨槽校验、`kickUnavailable` 语义。
- `f-redis/facade`: 门面参数透传与提示、广播能力覆盖、文档与示例一致性。

## Impact

- **代码**：`f_redis/src/**`（client、pool、resp、sentinel、cluster、ring、value、convert、facade、command）、`f_redis/scripts/gen_commands.py`。
- **文档**：`f_redis/README.md`、`f_redis/README_en.md`、`f_redis/docs/01~09`、`f_redis/doc/spec/f-redis-client/**`、`f_redis/scripts/README.md`。
- **测试**：补齐协议/命令/并发/订阅/Sentinel/Cluster/门面回归用例；修复假服务端竞态、恒真断言与虚假覆盖、关键用例 `try/finally` 清理缺口；为 49 个新增测试文件补版权头，并修复 6 个截断短版版权头文件。
- **兼容性**：存在公开 API 签名/返回类型调整（`clientId`、`clusterKeyslot`、`xpending`、JSON、`TS.*`、`ZRANGE WITHSCORES` 等）和共享池拒绝事务/有状态命令的行为收紧；`lcs` 的异构回复（`LEN`/`IDX`/默认）经 `PendingReply` 承载，不再在成功回复上抛类型转换异常；仓颉接口不声明可选参数默认值、默认值由实现类提供，经 `Command` 调用需显式传命名参数（在 `docs/02` 说明）；这些调整与现有设计规格一致，属于修正错误契约。无跨模块兼容性依赖变更。
- **存量**：`f_redis/src/f_redis.cj` 缺 Apache 2.0 版权头（`f_redis-59S`）一并修复。
- **排除项**：19 条优化可行性方案与 54 条待验证假设不在本变更中实施，避免在缺少基线数据时做性能重构。
