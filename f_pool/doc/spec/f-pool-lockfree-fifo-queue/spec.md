# Spec Delta

## ADDED Requirements

### Requirement: Fifo 池采用无锁并发队列且保持既有语义
`f_pool` 的 `Mode.Fifo` 实现 SHALL 使用基于 `f_concurrent.ConcurrentArrayQueue<T>` 的无锁适配队列（`ConcurrentFifoDeque<T>`）作为内部空闲队列，同时 MUST 保持既有 `Pool` / `KeyPool` 的公开行为：借出/归还顺序、校验、销毁、`clearOnReturning`、多键隔离、`close`/`remove`、`size` 与 `PoolDiagnostics` 计数语义不变。`Lifo`、`WeakFifo`、`WeakLifo` 模式 SHALL 维持原实现。

#### Scenario: 既有池回归
- **WHEN** `f_pool` 全量测试执行
- **THEN** 全部既有用例与新增 `fifoPoolConcurrentSteadyStateNoSpuriousEmpty` 通过（`BUILD_OK`/`TEST_OK`），无行为回归

#### Scenario: 满容量稳态并发借还
- **WHEN** 16 项 `Fifo` 池已初始化并被 8 个线程以 `get(timeout: Duration.Zero)` 并发借还
- **THEN** 所有 `get` 均成功（无假空 `None`）、无重复借出、无丢失，最终池仍为 16 项

#### Scenario: check 巡检期间不产生假空
- **WHEN** 巡检线程执行 `check()` 清空并回填队列时，并发调用方以零超时借出
- **THEN** 适配器通过 `checking` 标志等待回填完成后再返回，不因巡检瞬时状态返回空结果
