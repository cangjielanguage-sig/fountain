# Design

## 1. 适配层

`ConcurrentFifoDeque<T>` 位于 `fountain::f_pool.base.collection`（`protected package`），仅服务 `FifoPool`：

- 底层 `ConcurrentArrayQueue<T>`（无锁有界槽位队列，满时自动 2 倍扩容）。
- `total: AtomicInt64` 维护「队列内 + 借出中」的池项总数（`insertTail` 增、`discardBorrowed`/`check` 移除无效项减），对应 `RingDeque.size` 口径。
- `PoolDiagnostics` 回调与 `RingDeque` 同口径：`insertTail` 记 `onItemAdded`，`append*/appendMany*` 记 `onItemReturned`，`remove*/removeMany*` 记 `onItemBorrowed`，无效/异常销毁记 `onItemDestroyed` 与 `onCallbackError`。
- `append(value, checker, destroier)` 与 `remove(checker, destroier)` 保持原 `RingDeque` 的校验/异常/销毁语义。

## 2. check 与 close 协调

- `check` 先置 `checking=true`，把当前队列项取出到本地列表，逐项判断 `running()` 与 `checker()`；有效项保持原顺序回填到队列；无效项 `total--` 并按协议调用 `taskPusher`。checker 抛异常时把已处理与剩余项全部回填后原样抛出。
- `check` 期间负责清空的队列会让并发 `remove` 瞬时取不到项：`pollItem()` 在 `q.remove()` 返回 `None` 且 `checking=true` 时让出 CPU 重试，`checking=false` 后才返回 `None`，避免零超时 `Pool.get` 假空。`check` 用 `try/finally` 确保标志复位。
- `close` 走既有的 `q.check({=> true}, checkerWithDestroy, {})`，由 checker 侧 `closeDestroyed` 完成销毁与计数，`total` 在无效项判定时递减。

## 3. 依赖与兼容性

- `f_pool` 新增 `fountain::f_concurrent` 路径依赖；`f_concurrent` 不依赖 `f_pool`，无循环依赖。
- `FifoPool` 的 `q` 具体类型改为 `ConcurrentFifoDeque<T>`；其余 `BasePool` 实现（`LifoPool`、`WeakFifoPool`、`WeakLifoPool`）不变，`Deque<T>` / `SyncDeque` 接口保持不动。

## 4. 性能评测与结论

- 探针：`.autocode/perf/f_pool_lf_probe`（不提交），`f_pool`、`f_concurrent`、探针均以 `-O2` 编译；交替运行基线库与候选库，取同窗口 3 轮中位数。
- 结果（ns/op，3 组交替测量的中位数）：

| 场景 | 现有 RingDeque | 无锁适配 | 对比 |
| --- | ---: | ---: | ---: |
| 单线程单对象（200k/轮） | 1,948 | 2,184 | 慢约 10.8% |
| 单线程 16 对象（200k/轮） | 1,844 | 2,215 | 慢约 16.7% |
| 8 线程 Pool=16（320k/轮） | 3,110 | 1,551 | 快约 2.01× |
| 8 线程 Pool=64（320k/轮） | 2,990 | 1,781 | 快约 1.68× |

- 决策：**采用**无锁队列改造 `FifoPool`（并发优先）；单线程回退与范围限制（仅 Fifo）记录在报告 `docs/perf/2026-12-29/f_pool-lockfree-queue.md`。

## 5. 测试

- `f_concurrent` 全量测试（含 `arrayQueueFullCapacityNoSpuriousEmpty` 覆盖满容量并发取还、发布/释放间隙不返回假空）。
- `f_pool` 全量测试（含新增 `fifoPoolConcurrentSteadyStateNoSpuriousEmpty`）。
