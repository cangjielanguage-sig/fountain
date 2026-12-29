# f_pool 性能优化报告（2026-12-29）

## 1. 结论

已按 OpenSpec 变更 `f-pool-perf-optimization` 落地并通过全量回归（`f_pool` 77/77）：

- **建议 1 环形缓冲 + 节点回收**：Fifo/Lifo 池改用 `RingDeque<T>`（预分配可扩容数组 + 单 `Mutex`），消除每 op 链表节点分配、`AtomicOptionReference` 链接操作与自检原子；`SyncDeque` 保留给 Weak 池/队列自测并复用节点、`nodes/out` 改锁内字段。
- **建议 2 单键热路径特化**：`Pool<V>`/单键池经 `BasePool` 直通无校验路径，缓存 `keyedDestroy`/检查方法值，消除每 op `IKeyPool` 接口分派与 `UnitKeyPool` 闭包包装。
- **建议 3 Ref/闭包分配**：缓存单键销毁闭包；`Ref` 空闲时间按需初始化（巡检关闭时跳过 `MonoTime.now()`），保留 `take()` 终结器语义。线程本地空 `Ref` 复用经过实测更慢（`ThreadLocal` 访问开销 > 一次分配），已回退。
- **建议 4 热路径记账**：`RingDeque` 移除 `SyncDeque` 的 `lastOp/opCount/selfCheck` 与原子字段；`SyncDeque` 节点/借出计数改锁内普通字段并删除取项嵌套锁；`wakeWaiters`/诊断计数保持语义（微基准占比很低）。
- **建议 5 批量接口**：新增 `Pool.getMany(count, timeout = Duration.Zero): ArrayList<V>`、`Pool.giveBackMany(values)` 及 `KeyPool.getMany/giveBackMany`；单键无校验路径一次锁内批量取还，校验路径等价回退循环。通用 Pool 线程本地缓存未下沉（已有 `BytesListOutputStream` 的 `LocalBufferCache`；有界池饥饿/close 回收需独立设计，留后续变更）。
- **建议 6 分片/无锁队列**：未实施。`RingDeque` 单锁已让 8 线程争用场景约 **2.27×** 提升，分片/无锁实现复杂度与巡检一致性风险高，留后续按需。

## 2. 测试环境与方法

- 环境：融合开发环境 `aarch64-unknown-linux-gnu`，仓颉 `1.3.0-alpha.20261226001009 (cjnative)`。
- 基线：`sts/1.3.x`（`0b873b06e`）；候选在同一 worktree 实现。两者均以 `-O2 --dy-std -ldl` 编译；探针临时放在 `.autocode/perf/f_pool_probe`（不入库，已删除），只调用公开 API。
- 探针：`Pool<Box<Int64>>`，`initSize=maxSize=N`、`minSize=0`、`checkInterval=Duration.Zero`、`checkOnCreation/Borrowing/Returning=false`、`clearOnReturning=false`；每轮固定 500,000 次 `get+giveBack` 对，预热 10%，3 轮取中位数；随机归还用固定种子 `Random(20261229)` 预生成 64 组 Fisher-Yates 排列；`sink` 防 DCE。
- 追加指标：`split_get_give`（50,000 个对象分别测 get-only / giveBack-only）、8 线程争用（8 线程 × 20,000 次）、批量 API 场景（`getMany/giveBackMany` 10/100 个）、Mutex/原子微基准。
- 环境噪声：融合宿主机与其他会话共享；不同时间窗口绝对耗时整体漂移（Mutex 微基准由 50 ns 漂到 81 ns，约 1.6×）。下表使用**同一时间窗口交替运行基线库与最终库**的结果，对比倍数稳定（另一次较空闲窗口：基线 ~4.28 µs/op vs 候选 ~1.97 µs/op，同样约 2.1×）。

## 3. 基线与最终结果（同窗口，ns/op，3 轮中位数）

| 场景 | 基线 | 最终 | 提升 |
| --- | ---: | ---: | ---: |
| 单线程单个对象 | 7,533 | 3,473 | 2.17× |
| 10 个对象顺序归还 | 7,648 | 3,462 | 2.21× |
| 10 个对象随机归还 | 7,591 | 3,859 | 1.97× |
| 100 个对象顺序归还 | 7,568 | 3,785 | 2.00× |
| 100 个对象随机归还 | 7,558 | 3,875 | 1.95× |
| 8 线程争用（8×20k） | 12,221 | 5,381 | 2.27× |

- 拆分：基线 get-only 4,204 / giveBack-only 4,100 ns/op；最终 get-only 1,824 / giveBack-only 1,397 ns/op（同窗口）。
- 批量新增 API（同窗口）：`batch10_inorder` 2,490 ns/op、`batch100_inorder` 2,444 ns/op（相对同窗口基线约 3×，相对最终普通 get/giveBack 约 1.4–1.6×）。
- 微基准（同窗口）：Mutex 空锁 81 ns/op、`AtomicInt64.fetchAdd` 15 ns/op（空闲窗口分别约 50 / 8 ns）。

## 4. 中间候选演进（同窗口交替对比）

| 候选 | 变更 | 代表结果（单对象 ns/op） |
| --- | --- | ---: |
| 基线 | 原实现 | 7,533（同窗口） |
| 候选 1 | 单键直通无校验 + 缓存检查/销毁方法值 + 单键销毁闭包 | ~2.9 µs（空闲窗口，约 1.45×） |
| 候选 2/3 | `SyncDeque` 节点回收 + `nodes/out` 锁内普通字段 + 去嵌套锁 | 与候选 1 接近（小收益，噪声内） |
| 候选 3b | 尝试线程本地空 `Ref` 缓存 | 3.16 vs 2.9 µs → **回退** |
| 候选 5 | Fifo/Lifo 换 `RingDeque` 环形缓冲 | ~1.97 µs（空闲窗口，约 2.15×） |
| 最终 | + 批量 API、巡检锁内快照保持顺序 | 3,473（同窗口，约 2.17×） |

## 5. 兼容性与验证

- 公开 API 仅新增 `Pool.getMany/giveBackMany`、`KeyPool.getMany/giveBackMany`；既有签名/语义不变；`README.md` / `README_en.md` 已同步。
- 新增 `f_pool/src/perf_optimization_test.cj`（5 个用例：巡检摘除并保序、关停销毁、批量取还、校验/clear 回退、关停后批量归还）。
- 融合环境 `fusion_build.sh f_pool`：`BUILD_OK`，`cjpm test` `TOTAL: 77 PASSED: 77 FAILED: 0`，`TEST_OK`。
- 临时 `-O2` 配置已还原；探针目录已删除。
