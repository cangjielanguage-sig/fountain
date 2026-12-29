# Design

## 1. 范围与模块边界

- 全部新增类型位于 `f_concurrent` 的 `fountain::f_concurrent` 包，文件名与类名一一对应。
- 只使用标准库 `std.sync` 原子类型与 `Mutex`，不引入新模块依赖。
- 不改变既有 `SyncPriorityQueue`、`DelayQueue`、跳表等实现。

## 2. 公共 API

```cangjie
public class ConcurrentArrayQueue<T> <: Queue<T> {
    public init(initialCapacity!: Int64 = 16)
    public prop size: Int64
    public prop capacity: Int64
    public func isEmpty(): Bool
    public func add(element: T): Unit
    public func peek(): ?T
    public func remove(): ?T
    public func toArray(): Array<T>
    public func iterator(): Iterator<T>
}

public class ConcurrentArrayDeque<T> <: Deque<T> {
    public init(initialCapacity!: Int64 = 16)
    public prop size: Int64
    public prop capacity: Int64
    public prop first: ?T
    public prop last: ?T
    public func isEmpty(): Bool
    public func addFirst(element: T): Unit
    public func addLast(element: T): Unit
    public func removeFirst(): ?T
    public func removeLast(): ?T
    public func toArray(): Array<T>
    public func iterator(): Iterator<T>
}

public class ConcurrentLinkedQueue<T> <: Queue<T> { ... 无 initialCapacity，自动增长 ... }
public class ConcurrentLinkedDeque<T> <: Deque<T> { ... 无 initialCapacity，自动增长 ... }
```

数组实现额外暴露只读 `capacity` 供测试与观测；容量归一化为 >=16 的 2 的幂（`initialCapacity <= 0` 抛 `IllegalArgumentException`）。

## 3. ConcurrentArrayQueue（无锁 MPMC 环形队列 + 扩容屏障）

- 槽位 `Slot<T> { var value: ?T; let seq: AtomicInt64 }`；环形数组包装为不可变 `Buffer<T> { slots, capacity, mask }`。
- `head`、`tail` 为队列级单调 `AtomicInt64`；`size_` 为近似计数。
- 入队（Vyukov 有界 MPMC）：
  - `pos = tail.load()`；`slot = slots[pos & mask]`；`s = slot.seq.load()`；
  - `s == pos` 时 CAS `tail: pos -> pos+1`，成功后写 `value`、`slot.seq.store(pos+1)` 发布、`size_++`；
  - `s < pos` 表示满，返回扩容请求；其他情况重试。
- 出队：
  - `pos = head.load()`；`s = slot.seq.load()`；
  - `s == pos+1` 时 CAS `head: pos -> pos+1`，成功后读取并清空 `value`、`slot.seq.store(pos + capacity)` 释放槽位、`size_--`；
  - `s < pos+1` 表示空，返回 `None`。
- 扩容（旧数组到新数组用 `Array.copyTo` 分段复制）：
  - 每个操作 `enter()`：等待 `resizing=false` 后 `active.fetchAdd(1)`，再次检查 `resizing`，失败则回退；操作结束 `active.fetchSub(1)`。
  - 扩容者 CAS `resizing: false -> true`，等待 `active == 0`；随后在无并发操作下读取 `head/tail`，新建 2 倍容量数组（槽位 `seq` 初始化为下标），用旧数组 `copyTo(newSlots, head, 0, a)` 与 `copyTo(newSlots, 0, a, b)` 复制有效槽位，重置 `head=0`、`tail=count` 并替换 `buffer`；`resizing=false` 唤醒等待者。其他满线程看到 `resizing=true` 时等待后重试。
  - 扩容期间操作短暂自旋等待，热路径无互斥锁；扩容为低频控制路径。
- 发布/释放间隙处理：`tryDequeue` 在 `seq < pos+1` 时若 `pos < tail`（生产者已占位未发布）则让出 CPU 重试，仅 `pos >= tail` 返回 `None`；`tryEnqueue` 在 `seq < pos` 时若 `pos - head < capacity`（消费者已 CAS head 未释放 seq）则重试，仅真满返回 `false`。这修复了满容量稳态并发下的假空/假满（回归用例 `arrayQueueFullCapacityNoSpuriousEmpty`）。
- `size`/`isEmpty` 通过 `enter` 读取 `head/tail` 差值，不在热路径维护额外原子计数。
- `peek`：`enter` 后读取 `head` 对应槽位且要求 `seq == pos+1`，返回弱一致值。
- `toArray/iterator`：`enter` 后按 `head..tail` 快照扫描，仅收集已发布槽位；迭代器基于快照数组。

## 4. ConcurrentLinkedQueue（Michael-Scott 无锁队列）

- 哨兵头节点（`value=None`），节点 `next` 为 `AtomicOptionReference<Node<T>>`，`head/tail` 为 `AtomicReference<Node<T>>`。
- 入队：新建节点设置 `Some(element)`；循环读取 `tail` 与其 `next`：为空则 CAS `next` 挂链，成功后尝试推进 `tail`（失败可接受），`size_++`；非空则帮助推进 `tail` 后重试。
- 出队：读取 `head.next`；为空返回 `None`；否则 CAS `head: h -> first`，成功后返回首节点值，`size_--`。失败的消费者重读重试。
- `peek`：读取 `head.next` 的值，弱一致；`toArray` 从 `head.next` 顺序遍历 `next` 构建快照；链表只追加不修改 `next`，无环。

## 5. ConcurrentArrayDeque（环形数组 + 内部 Mutex）

- 为同时保证两端操作线性一致性，采用单个 `Mutex` 保护内部环形数组；与 `f_pool.RingDeque` 类似的 `head/count/capacity` 布局。
- 扩容：新建 2 倍数组，使用 `Array.copyTo` 复制 `head..capacity` 与 `0..` 两段，`head=0` 后替换；同时暴露 `capacity`。
- `addFirst/addLast` 满时扩容；`removeFirst/removeLast` 空返回 `None`；`first/last` 只读；`toArray/iterator` 在锁内构建快照。

## 6. ConcurrentLinkedDeque（双向链表 + 内部 Mutex）

- 单向哨兵 `head/tail` 双向链表，节点含 `prev/next: ?Node<T>` 与 `value: ?T`；全部公开操作由 `Mutex` 串行化保证双端一致性；自动无界增长。
- `removeFirst/removeLast` 空返回 `None`；`first/last` 弱一致读（锁内读取）；`toArray/iterator` 锁内快照。

## 7. 测试与验收

- 单线程：FIFO/双端顺序、空队列、`peek/first/last`、迭代器不消费、数组扩容（初始容量 2 扩充至 128+）、环形回绕（多轮 add/remove 超过容量）、非法容量异常。
- 并发：多生产多消费（N=8 生产/8 消费，元素唯一集合校验）、数组队列小容量下并发读写触发扩容、双端并发两端增删总量守恒、反复执行降低偶发失败。
- 文档：README 中英同步四类 API 与语义；规格副本落 `f_concurrent/doc/spec/f-concurrent-queues/`。

## 8. f_pool 测评结果（后续变更 `f-pool-lockfree-fifo-queue`）

独立 `-O2` 探针对比后，`ConcurrentArrayQueue` 适配的 `FifoPool` 在 8 线程场景约为现有 `RingDeque` 的 1.68×–2.01×，单线程慢约 11%–17%，已按「并发优先」在 `f-pool-lockfree-fifo-queue` 中采用；报告见 `docs/perf/2026-12-29/f_pool-lockfree-queue.md`。
