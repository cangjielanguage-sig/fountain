# Proposal

## Why

`ConcurrentLinkedDeque<T>` 当前由内部 `Mutex` 保护双向链表，不是无锁实现。用户要求将 `ConcurrentLinkedDeque` 按无锁双向链表重写；`ConcurrentArrayQueue`、`ConcurrentArrayDeque`、`ConcurrentLinkedQueue` 保持不变。

## What Changes

- 将 `ConcurrentLinkedDeque<T>` 重写为无锁双向链表双端队列：节点 `prev/next/item` 使用原子引用与 CAS，删除采用逻辑删除（CAS `item -> None`）后再 unlink 的 Michael-Scott/Java `ConcurrentLinkedDeque` 风格算法；不再使用 `Mutex`。
- 保持公开 API 与既有语义：`addFirst/addLast/removeFirst/removeLast/first/last/size/isEmpty/toArray/iterator`；`size` 为弱一致原子计数，迭代器为弱一致快照。
- 保持无界自动增长；不修改其他三个队列与 `f_pool` 适配代码。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `f-concurrent`: `ConcurrentLinkedDeque` 由互斥锁实现改为无锁双向链表实现，接口与双端线性一致语义保持。

## Impact

- 代码：`f_concurrent/src/ConcurrentLinkedDeque.cj`。
- 文档：`f_concurrent/README.md` / `README_en.md` 中英同步；`f_concurrent/doc/spec/f-concurrent-linked-deque-lockfree/` 规格副本。
- 兼容性：公开 API 不变；`ConcurrentLinkedDeque` 内部不再依赖 `Mutex`。
