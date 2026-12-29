# Spec Delta

## ADDED Requirements

### Requirement: ConcurrentLinkedDeque 采用无锁双向链表
`ConcurrentLinkedDeque<T>` SHALL 使用无互斥锁的原子 CAS 双向链表实现（节点 `prev/next` 为原子引用，`item` 通过 CAS 逻辑删除后 unlink），支持 `addFirst/addLast/removeFirst/removeLast/first/last`、`size`、`isEmpty`、`toArray`、`iterator`，无界自动增长；并发下 MUST 保持无丢失、无重复、无死锁。

#### Scenario: 基本双端顺序
- **WHEN** 单线程交替执行 `addFirst`/`addLast` 与 `removeFirst`/`removeLast`
- **THEN** 两端顺序与标准 `Deque` 语义一致，空队列返回 `None`

#### Scenario: 并发双端增删
- **WHEN** 多个线程并发向两端增删唯一元素
- **THEN** 最终所有元素恰好被取走一次，无重复无丢失，队列回到空状态

#### Scenario: 并发遍历与首尾读取
- **WHEN** 并发增删过程中调用 `first`/`last`/`toArray`/`iterator`
- **THEN** 返回某一时刻的弱一致结果，不消费队列且不崩溃/不死循环
