# Tasks

- [x] 1.1 用独立 `-O2` 探针完成现有 `RingDeque` 与 `ConcurrentArrayQueue` 适配的 A/B 并发对比。
- [x] 1.2 修复 `ConcurrentArrayQueue` 在满容量并发下因生产者/消费者发布间隙产生的假空/假满，并补 `arrayQueueFullCapacityNoSpuriousEmpty` 用例。
- [x] 2.1 实现 `ConcurrentFifoDeque<T>` 适配器并切换 `FifoPool` 使用。
- [x] 2.2 增加 `f_pool` `fifoPoolConcurrentSteadyStateNoSpuriousEmpty` 并发回归用例。
- [x] 3.1 `f_pool` 全量构建与测试通过（77+1 用例）。
- [x] 3.2 同步 README 中英与 `f_pool/doc/spec/f-pool-lockfree-fifo-queue/`。
- [x] 3.3 记录评测报告与决策并提交。
