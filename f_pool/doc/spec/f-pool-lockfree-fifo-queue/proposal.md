# Proposal

## Why

`f_pool` 的 `FifoPool` 使用单 `Mutex` 保护的 `RingDeque`。2026-12-29 用独立 `-O2` 探针对比现有实现与基于 `f_concurrent.ConcurrentArrayQueue` 的无锁改造（8 线程 Pool 场景 320,000 ops/round，单线程 200,000 ops/round，3 轮中位数）显示：8 线程场景 `conc8_pool16` 从 3,110 ns/op 降到 1,585 ns/op（约 1.96×），`conc8_pool64` 从 2,943 ns/op 降到 1,747 ns/op（约 1.68×）；代价是单线程场景慢约 11%–17%。按「并发优先」原则采用无锁队列改造 `FifoPool`。

## What Changes

- 新增 `f_pool/src/base/collection/ConcurrentFifoDeque.cj`：把 `f_concurrent.ConcurrentArrayQueue<T>` 适配为 `FifoPool` 需要的队列操作（`insertTail/append/appendNoCheck/appendManyNoCheck/remove/removeNoCheck/removeManyNoCheck/check/audit/size`），维护 `total` 计数与 `PoolDiagnostics` 回调，并在 `check()` 清空-回填期间用 `checking` 标志避免并发 `get(timeout: 0)` 看到假空。
- `FifoPool` 的队列类型从 `RingDeque<T>` 改为 `ConcurrentFifoDeque<T>`；`LifoPool`、`WeakFifoPool`、`WeakLifoPool` 保持不变。
- `f_pool/cjpm.toml` 新增 `fountain::f_concurrent` 路径依赖（与 `f_data`、`f_mvc`、`f_net` 等模块已有依赖方向一致）。
- 新增 `f_pool/src/pool_concurrency_test.cj` 的 `fifoPoolConcurrentSteadyStateNoSpuriousEmpty` 回归用例，覆盖 16 项满容量稳态下 8 线程并发借还。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `f-pool`: `Mode.Fifo` 的池队列改为无锁 `ConcurrentArrayQueue` 适配实现，保持既有池语义（借还、校验/销毁、close、多键隔离、总计数与诊断计数）。

## Impact

- 代码：`f_pool/src/base/collection/ConcurrentFifoDeque.cj`（新增）、`f_pool/src/base/BasePool.cj`、`f_pool/cjpm.toml`、`f_pool/src/pool_concurrency_test.cj`。
- 文档：`f_pool/README.md` / `README_en.md` 同步说明；`f_pool/doc/spec/f-pool-lockfree-fifo-queue/` 规格副本；评测报告 `docs/perf/2026-12-29/f_pool-lockfree-queue.md`。
- 性能取舍：单线程场景约慢 11%–17%；8 线程并发场景快 1.68×–1.96×。LIFO 与弱引用池未改。
