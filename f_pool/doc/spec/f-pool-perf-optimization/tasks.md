# Tasks

## 0. 前置剖析

- [x] 0.1 建 `.autocode/perf/f_pool_probe`（不入库，`-O2`），跑改造前基线五场景 + 多线程争用 + 批量场景，保存输出。
- [x] 0.2 拆分 get-only / giveBack-only 并测 Mutex/原子微基准（50-81 ns / 8-15 ns），确认热点为链表节点分配+原子引用+闭包+巡检自检开销；结论写入性能报告。
- [x] 0.3 按剖析结果确认 6 条优化建议的实施顺序与是否需要拆分独立 change。

## 1. 队列换环形缓冲（建议 1）

- [x] 1.1 保留/运行 `SyncDeque` 与池回归用例；实现 Fifo/Lifo 环形缓冲 `RingDeque`，Weak 模式维持 SyncDeque（并顺带优化节点复用）。
- [x] 1.2 跑 `f_pool` 全量回归（77/77）+ `-O2` 探针：五场景约 2× 提升，保留。
- [x] 1.3 结果写入 `docs/perf/2026-12-29/f_pool-perf-optimization.md`。

## 2. 单键池热路径特化（建议 2）

- [x] 2.1 既有回归用例 + 新增 `PerfOptimizationTest` 覆盖检查开关、`clearOnReturning`、close/批量、巡检行为。
- [x] 2.2 实现 `Pool<V>`/单键 `BasePool` 直通无校验热路径，缓存方法值，消除每 op 闭包与 `IKeyPool` 分派。
- [x] 2.3 全量回归 77/77 + 探针提升，保留。

## 3. 去掉每次归还的 Ref/闭包分配（建议 3）

- [x] 3.1 既有 POOL-1/归还校验/多键用例覆盖并全部通过。
- [x] 3.2 缓存单键销毁闭包、`Ref` 空闲时间惰性化（巡检关闭跳过时钟）；线程本地空 Ref 复用试验因更慢已回滚。
- [x] 3.3 全量回归 77/77 + 探针提升，保留。

## 4. 削减热路径记账与原子操作（建议 4）

- [x] 4.1 既有丢唤醒/并发/审计用例全部通过。
- [x] 4.2 RingDeque 热路径移除自检/原子节点；SyncDeque `nodes/out` 改锁内普通字段并去嵌套锁；`wakeWaiters`/诊断保持原语义（微基准占比低）。
- [x] 4.3 全量回归 77/77 + 单线程/8 线程探针提升（8 线程 2.27×）。

## 5. 批量接口 / 通用线程本地缓存（建议 5）

- [x] 5.1 确定 `getMany(count, timeout = Duration.Zero): ArrayList<V>` 与 `giveBackMany(values: ArrayList<V>)`；新增测试覆盖。
- [x] 5.2 实现批量 `getMany`/`giveBackMany`（单键无校验一次锁内批量，校验路径回退循环）；测试覆盖计数/clear/close/顺序。
- [x] 5.3 评审决定：不新增通用 Pool 本地缓存（已有 BytesListOutputStream 的 LocalBufferCache；有界池饥饿/close 回收语义需独立设计，留后续变更）。
- [x] 5.4 全量回归 77/77 + 探针（标准场景约 2×，批量场景约 3× 基线）；有界池并发用例通过。
- [x] 5.5 同步 README 中英、doc/spec、性能报告并提交。

## 6. 并发分片 / 无锁队列（建议 6，按需）

- [x] 6.1 增加多线程 `-O2` 争用探针基线；仅当前项收益明确时实施。
- [x] 6.2 评审决定：不实施分片/无锁队列（RingDeque 单锁已使 8 线程争用约 2.27× 提升，风险收益不划算，留后续）。
- [x] 6.3 单/多线程探针验证通过（8 线程 12,221→5,381 ns/op）；全量回归 77/77；提交。

## 7. 收尾

- [x] 7.1 还原 `cjpm.toml` 临时 `-O2` 并删除 `.autocode/perf` 探针；`openspec validate --strict`；同步 `f_pool/doc/spec/f-pool-perf-optimization/` 最终版。
- [x] 7.2 全量 `f_pool` 回归（`BUILD_OK`/`TEST_OK`）；提交、归档 OpenSpec。
