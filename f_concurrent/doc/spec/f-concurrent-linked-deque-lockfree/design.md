# Design

## 1. 算法

采用 Java `ConcurrentLinkedDeque` 风格的无锁双向链表：

- 节点字段：`prev/next: AtomicOptionReference<Node<T>>`，`item: AtomicOptionReference<Box<T>>`（`None` 表示逻辑删除/哨兵）。
- 每个 deque 实例持有 `head/tail: AtomicReference<Node<T>>` 与两个终止哨兵节点（`prevTerminator` 的 `next` 指向自身；`nextTerminator` 的 `prev` 指向自身），替代 Java 的静态泛型 terminator。
- `linkFirst/linkLast`：沿端点方向走两步检查 head/tail 更新，CAS 节点指针挂链；CAS 成功为线性化点，成功后尝试推进 head/tail 并 `size_++`。
- `removeFirst/removeLast`（`pollFirst/pollLast`）：`first()/last()` 定位端点，CAS `item` 从 `Some(box)` 到 `None` 逻辑删除，成功则 `unlink` 并 `size_--`。
- `unlink`：按端点/内部节点分别修复 `prev/next`，`skipDeletedPredecessors/Successors` 跳过已删节点；端点删除在满足条件时 `updateHead/updateTail` 并把旧节点自链接/接终止符（GC-unlink）。
- `first()/last()` 返回可能已被逻辑删除的端点节点，必要时 CAS 推进 `head/tail`；`peekFirst/peekLast` 跳过已删节点并复核端点未变。
- `size_` 为 `AtomicInt64` 弱一致计数；`toArray/iterator` 从 `first()` 沿 `next` 跳过已删节点构建快照，遇自链接时按 `succ` 语义回到 `first()`。

## 2. 内存安全与兼容性

- 仓颉 GC 保证节点不出现 use-after-free；原子引用 CAS 使用默认顺序（seq_cst），发布/读取具备同步。
- 无 `Mutex`，不改变公开 API；`ConcurrentArrayQueue`、`ConcurrentArrayDeque`、`ConcurrentLinkedQueue` 与 `f_pool` 适配保持原样。
- `size`、`first/last`、`toArray/iterator` 保持弱一致语义；单线程下精确。

## 3. 测试

- 既有 `linkedDequeBasicAndGrow`、`linkedDequeConcurrentBothEnds` 回归。
- 新增/强化并发用例：多线程两端增删唯一性校验、并发遍历/首尾读取不崩溃、单线程大量增长与回绕。

## 4. 实际结果（2026-12-29）

- `ConcurrentLinkedDeque.cj` 已移除 `Mutex`，按上述无锁双向链表协议实现；`ConcurrentArrayQueue`、`ConcurrentArrayDeque`、`ConcurrentLinkedQueue` 与 `f_pool` 适配未改动。
- 新增测试：`linkedDequeRandomizedMatchesModel`（20,000 次随机双端操作对照 `ArrayList` 模型）与 `linkedDequeConcurrentStressWithReaders`（8 生产者/8 消费者 + 2 并发读者调用 `first/last/toArray`）。
- `fusion_build.sh f_concurrent`：`BUILD_OK` / `TEST_OK`，**91/91 通过**。
