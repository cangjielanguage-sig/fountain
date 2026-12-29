# Tasks

## 1. 文档与 API 设计

- [x] 1.1 完成 proposal/spec/design/tasks 与 `f_concurrent/doc/spec/f-concurrent-queues/` 副本。
- [x] 1.2 确认公共 API 与数组扩容 `copyTo` 约束。

## 2. 测试先行（Red）

- [x] 2.1 编写 `ConcurrentQueues_test.cj` 单线程用例：FIFO/双端顺序、空队列、peek/first/last、迭代快照、非法容量。
- [x] 2.2 编写数组扩容与环回用例：小初始容量写入超过容量、多轮回绕、`capacity` 增长。
- [x] 2.3 编写并发用例：多生产者多消费者唯一性、数组队列小容量并发扩容、双端并发两端增删守恒。
- [x] 2.4 运行测试确认失败（缺少类型导致的编译失败不算 Red，需先建立最小骨架再跑失败断言）。

## 3. 实现（Green）

- [x] 3.1 实现 `ConcurrentArrayQueue`（Vyukov 槽位序号环形队列 + 扩容屏障 + `copyTo` 扩容）。
- [x] 3.2 实现 `ConcurrentLinkedQueue`（Michael-Scott 无锁队列）。
- [x] 3.3 实现 `ConcurrentArrayDeque`（Mutex 环形数组 + `copyTo` 扩容）。
- [x] 3.4 实现 `ConcurrentLinkedDeque`（Mutex 双向链表）。
- [x] 3.5 补齐 iterator/弱一致 toArray 与 `size` 维护。

## 4. 回归与文档

- [x] 4.1 融合环境 `fusion_build.sh` 全量构建与测试 `f_concurrent` 通过（BUILD_OK/TEST_OK）。
- [x] 4.2 同步 `f_concurrent/README.md` 与 `README_en.md`。
- [x] 4.3 用最终版覆盖更新 `f_concurrent/doc/spec/f-concurrent-queues/`。
- [x] 4.4 提交变更。

## 5. f_pool 并发测评（后续步骤）

- [x] 5.1 建独立探针（f_pool FifoPool 适配 ConcurrentArrayQueue vs 现有 RingDeque），单线程与 8 线程同窗口对比（-O2）。
- [x] 5.2 实测 8 线程快 1.68×–2.01×、单线程慢 11%–17%，决定 FifoPool 采用（变更 `f-pool-lockfree-fifo-queue`），报告 `docs/perf/2026-12-29/f_pool-lockfree-queue.md`。
