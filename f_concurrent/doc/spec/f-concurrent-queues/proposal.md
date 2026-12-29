# Proposal

## Why

`f_concurrent` 目前只有基于互斥锁的 `SyncPriorityQueue`、`DelayQueue` 与跳表容器，缺少通用的并发队列/双端队列实现。`f_pool` 当前用单个 `Mutex` 保护的 `RingDeque`，8 线程争用场景已通过环形队列从 12.2 µs/op 降到 5.4 µs/op，但锁仍是进一步扩展的瓶颈。需要在 `f_concurrent` 提供可扩容的并发队列与双端队列，并用与现有 `RingDeque` 的同窗口基准决定 `f_pool` 是否采用无锁队列。

## What Changes

本变更在 `f_concurrent` 新增四个线程安全、可自动扩容的队列容器，均实现标准库 `Queue<T>` / `Deque<T>` 与 `Collection<T>` 接口：

1. **`ConcurrentArrayQueue<T>`**：基于有界槽位序号的 MPMC 环形队列（Vyukov 有界队列协议），槽位 `seq` 编码轮次避免 ABA；常规 `add/remove/peek` 无锁。容量不足时按 2 倍扩容，旧数组到新数组的复制使用 `Array.copyTo`；扩容采用活跃操作屏障（`resizing` + `active` 计数器）串行化，扩容完成后重置环形起点。
2. **`ConcurrentArrayDeque<T>`**：基于环形数组的双端队列，支持 `addFirst/addLast/removeFirst/removeLast/first/last`；容量不足时按 2 倍扩容，使用 `Array.copyTo` 分段复制；内部使用 `Mutex` 保证双端线性一致性。
3. **`ConcurrentLinkedQueue<T>`**：基于 Michael-Scott 无锁链表队列（哑头节点 + `AtomicOptionReference` 的 `next` 与 `AtomicReference` 的 `head/tail`），无界自动增长，`add/remove/peek` 无锁。
4. **`ConcurrentLinkedDeque<T>`**：基于双向链表的双端队列，支持两端增删与 `first/last`，无界自动增长；内部使用 `Mutex` 保证双端线性一致性。

四个队列都提供 `size`、`isEmpty()`、`toArray()`、`iterator()`（弱一致快照）以及 `capacity`（数组实现）或自动增长（链表实现）。同时不修改 `f_concurrent` 既有容器行为。

## Capabilities

### New Capabilities

- `f-concurrent`: 新增 `ConcurrentArrayQueue`、`ConcurrentArrayDeque`、`ConcurrentLinkedQueue`、`ConcurrentLinkedDeque` 四个可扩容并发队列/双端队列容器及其并发/扩容/迭代契约。

### Modified Capabilities

无。

## Impact

- 代码：`f_concurrent/src/ConcurrentArrayQueue.cj`、`ConcurrentArrayDeque.cj`、`ConcurrentLinkedQueue.cj`、`ConcurrentLinkedDeque.cj`（新增），`f_concurrent/src/ConcurrentQueues_test.cj`（新增）。
- 文档：`f_concurrent/README.md` / `README_en.md` 中英同步；`f_concurrent/doc/spec/f-concurrent-queues/` 规格副本。
- 兼容性：纯新增 API，不影响既有模块与调用方；不修改根 `cjpm.toml` 模块登记（`f_concurrent` 已存在）。
- 后续：在本变更完成后，用独立基准探针对 `f_pool` 现有 `RingDeque` 与并发队列改造方案做同窗口并发对比，结果与采纳决策另行记录，不在本变更中强行修改 `f_pool` 生产代码。
