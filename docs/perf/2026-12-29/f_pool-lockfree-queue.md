# f_pool 现有 RingDeque 与无锁并发队列适配对比（2026-12-29）

## 结论

采用 `f_concurrent.ConcurrentArrayQueue`（经 `ConcurrentFifoDeque` 适配）替换 `FifoPool` 的 `RingDeque`：

- **8 线程并发 Pool 场景**：`conc8_pool16` 约 **2.01×**，`conc8_pool64` 约 **1.68×**（同窗口基线 vs 候选，3 组交替测量中位数）。
- **单线程场景**：约慢 **10.8%–16.7%**（无锁队列每 op 多出的原子屏障/序号/计数开销）。
- 范围：仅 `Mode.Fifo` 采用；`LifoPool`、`WeakFifoPool`、`WeakLifoPool` 保持原实现。

## 方法

- 探针：`.autocode/perf/f_pool_lf_probe`（不入库），`f_pool`、`f_concurrent` 与探针均以 `-O2` 编译。
- 基线：`feature/f-pool-perf-optimization` 上已优化的 `RingDeque`（单 Mutex 环形缓冲 + 单键直通热路径 + 批量接口）。
- 候选：`BasePool.FifoPool.q` 换为 `ConcurrentFifoDeque<T>`（底层 `ConcurrentArrayQueue<T>`），其余代码不变。
- 场景（每轮计时前 1 轮预热，输出 3 轮）：
  - `single1`：单线程，池 1 项，200,000 次 get+giveBack；
  - `single16`：单线程，池 16 项，200,000 次 get+giveBack；
  - `conc8_pool16`：8 线程，池 16 项，每线程 40,000 次（共 320,000 ops），`get(timeout: Duration.Zero)`；
  - `conc8_pool64`：8 线程，池 64 项，每线程 40,000 次（共 320,000 ops）。
- 每项配置：`checkOnCreation/Borrowing/Returning=false`、`clearOnReturning=false`、`checkInterval=Duration.Zero`、`idleTimeout=Duration.hour`，测试 get/giveBack 热路径与队列争用。
- 运行方式：交替执行基线/候选 3 组（B1/C1、B2/C2、B3/C3），取各组 3 轮中位数再取组间中位数，降低共享宿主机负载漂移影响。
- 环境：openEuler 24.03 aarch64，7 核；测量前确认无残留高 CPU 进程。

## 结果

单位：ns/op（每 get+giveBack 一次操作对；越小越好）。

| 场景 | 基线 RingDeque（3 组中位数） | 候选 ConcurrentArrayQueue（3 组中位数） | 对比 |
| --- | ---: | ---: | ---: |
| single1 | 1,948 | 2,184 | 慢 10.8% |
| single16 | 1,844 | 2,215 | 慢 16.7% |
| conc8_pool16 | 3,110 | 1,551 | 快 2.01× |
| conc8_pool64 | 2,990 | 1,781 | 快 1.68× |

最后一组同窗口原始 3 轮（B3 / C3）：

| 场景 | 基线 B3（round 0/1/2） | 候选 C3（round 0/1/2） |
| --- | --- | --- |
| single1 | 2205 / 2023 / 1892 | 2017 / 2242 / 2432 |
| single16 | 1813 / 2022 / 1834 | 2123 / 2215 / 2232 |
| conc8_pool16 | 3040 / 3116 / 3110 | 1665 / 1467 / 1585 |
| conc8_pool64 | 2931 / 3098 / 2943 | 1747 / 1817 / 1574 |

## 过程发现与修复

- 初版 `ConcurrentArrayQueue` 在 **满容量稳态并发**下出现假空：生产者 CAS `tail` 后尚未写 `seq` 时，消费者看到 `seq < pos+1` 直接返回 `None`；同样消费者 CAS `head` 后尚未释放 `seq` 时，生产者会误判满并触发扩容。
- 修复：`tryDequeue` 中若 `seq < pos+1` 且 `pos < tail.load()`，说明该位置已分配但未发布，让出 CPU 自旋重试；`tryEnqueue` 中若 `seq < pos` 且 `pos - head.load() < capacity`，说明槽位正在释放，同样重试；仅真空/真满返回 `None`/`false`。修复后满容量 8 线程 800,000 次取还 `none=0`，并新增 `arrayQueueFullCapacityNoSpuriousEmpty` 回归用例。
- 适配器 `check()` 清空-回填期间用 `checking` 标志保护零超时借出，避免巡检瞬时假空。

## 决策与遗留

- **Fifo 采用**：`f_pool` 新增 `ConcurrentFifoDeque`，`FifoPool` 切换为 `ConcurrentArrayQueue`；`f_pool` 全量 78/78 测试通过。
- **单线程回退**：约 11%–17%，后续可评估降低扩容屏障/序号的原子开销（如单原子状态或可选固定容量快速路径）后再优化。
- **LIFO / 弱引用池未改**：`ConcurrentArrayDeque` / `ConcurrentLinkedDeque` 当前为内部 Mutex 实现，无并发收益，不纳入本次替换。
