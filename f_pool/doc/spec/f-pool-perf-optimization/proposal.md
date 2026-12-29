# Proposal

## Why

上一轮 `ThreadLocalRef` 改造的 `-O2` 实测显示：单对象快速路径只快约 23.5%，而 10/100 个对象顺序/随机归还场景慢 2.55×–4.12×（链遍历 O(N²)），说明不能只靠线程本地链做优化。基线在原实现下约 4.2 µs/op，热路径仍存在每次 `giveBack` 的 `Ref`/闭包/队列节点分配、`UnitKeyPool` 闭包包装与接口分派、以及每次操作的原子记账开销。需要以「先剖析、逐项 A/B、数据准入」的方式形成可执行的性能优化变更。

## What Changes

本变更仅先形成优化规划文档（proposal / spec / design / tasks），不直接改实现；待评审确认后按任务逐项 TDD + 性能门禁落地。包含以下 6 条优化建议：

1. **队列换环形缓冲**：Fifo/Lifo 用预分配数组环形队列替代 `SyncDeque` 每次 `append/prepend` 的 `ValueNode` 分配与锁内链表操作。
2. **单键池热路径特化**：`Pool<V>` / `UnitKeyPool` 热路径直通，去掉 `IKeyPool` 接口分派与 `keyedChecker`/`keyedDestroier` 等每 op 闭包分配；检查全关时走最小路径。
3. **去掉每次归还的 `Ref` + 销毁闭包分配**：按 key 缓存销毁闭包，评估轻量 `Ref` 或安全复用方案（不破坏 POOL-1 终结器语义）。
4. **削减热路径记账与原子操作**：优化 `wakeWaiters` 纪元推进、`SyncDeque` 的 `opCount/lastOp/selfCheck` 与锁内计数、`PoolDiagnostics` 逐 op 计数等。
5. **批量接口 / 通用线程本地缓存**：新增批量获取/归还 API（如 `getMany`/`giveBackMany`）一次锁内处理多个对象；把 `LocalBufferCache` 思路下沉为可选、有界的线程本地缓存（满则回共享池/偷取）。
6. **并发分片 / 无锁队列**：高并发下按线程/键分片多个队列，或 LIFO 用 Treiber 栈、FIFO 用 MPSC 环形队列；在前 4 项降低固定开销后再评估。

另含第 0 步前置剖析：拆分 get-only / giveBack-only 探针、分配计数、GC 次数与热点定位（基线 4.2 µs/op 异常偏高，先确认环境/锁/分配/GC 各自占比）。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `f-pool`: 新增性能优化必须满足的语义保持、性能门禁、批量借还接口与可选线程本地缓存契约。

## Impact

- 文档：`f_pool/doc/spec/f-pool-perf-optimization/{proposal,spec,design,tasks}.md`（OpenSpec 变更产物副本，随代码入库）。
- 未来实现（评审后）：`f_pool/src/base/collection/SyncDeque.cj`、`f_pool/src/KeyPool.cj`、`f_pool/src/UnitKeyPool.cj`、`f_pool/src/Ref.cj`、`f_pool/src/pool.cj`、`f_pool/src/BasePool.cj` 及新增批量/缓存实现；`f_pool/README.md` / `README_en.md` 中英同步；性能报告落 `docs/perf/<日期>/f_pool.md`。
- 兼容性：既有公开 API 与池生命周期/异常语义不变；批量接口与本地缓存为新增公开面，需设计签名与默认开关后再实现。
- 记录：上一轮 `ThreadLocalRef` 报告见 `docs/perf/2026-12-29/f_pool-thread-local-ref.md`（worktree `feature/f-pool-thread-local-ref`）。
