# Spec Delta

## ADDED Requirements

### Requirement: 提供四个可扩容并发队列容器
`f_concurrent` SHALL 提供 `ConcurrentArrayQueue<T>`、`ConcurrentArrayDeque<T>`、`ConcurrentLinkedQueue<T>`、`ConcurrentLinkedDeque<T>` 四个公开泛型类，分别实现标准库 `Queue<T>` 或 `Deque<T>` 接口及 `Collection<T>` 接口（`size`、`isEmpty`、`toArray`、`iterator`）。数组实现 SHALL 在容量不足时自动按 2 倍扩容，并使用 `Array.copyTo` 将旧数组元素复制到新数组；链表实现 SHALL 随入队元素自动增长，无固定容量上限。

#### Scenario: 基本 FIFO 顺序
- **WHEN** 向 `ConcurrentArrayQueue<T>` 或 `ConcurrentLinkedQueue<T>` 依次 `add` 多个元素并逐个 `remove`
- **THEN** 返回顺序与入队顺序一致，队列为空后 `remove()`/`peek()` 返回 `None`

#### Scenario: 基本双端顺序
- **WHEN** 对 `ConcurrentArrayDeque<T>` 或 `ConcurrentLinkedDeque<T>` 交替执行 `addFirst`/`addLast`
- **THEN** `removeFirst`/`removeLast` 分别按后进先出/先进先出两端语义返回元素，空队列返回 `None`

#### Scenario: 数组自动扩容
- **WHEN** 向初始容量较小的 `ConcurrentArrayQueue`/`ConcurrentArrayDeque` 连续写入超过当前容量的元素
- **THEN** 容器自动扩容且原有元素顺序与数量保持不变，`capacity` 随之增大

#### Scenario: 链表无界增长
- **WHEN** 向 `ConcurrentLinkedQueue`/`ConcurrentLinkedDeque` 写入大量元素
- **THEN** 全部元素可达且无需预先指定容量

### Requirement: 并发安全与线性一致语义
四个队列的公开操作 SHALL 支持多线程并发调用且不发生数据丢失/重复/死锁：`ConcurrentArrayQueue` 与 `ConcurrentLinkedQueue` 的 `add/remove/peek` 在常规路径无互斥锁（数组队列扩容通过活跃操作屏障协调）；`ConcurrentArrayDeque` 与 `ConcurrentLinkedDeque` 使用内部互斥锁保证双端操作线性一致。`size` 与 `toArray`/`iterator` 为弱一致视图：并发修改期间返回值允许为操作前后某个切面的近似，但单线程下必须精确。

#### Scenario: 多生产者多消费者
- **WHEN** 多个线程并发向队列写入唯一元素、同时多个线程并发取走元素
- **THEN** 最终所有元素恰好被取出一次，无重复无丢失，队列回到空状态

#### Scenario: 满容量稳态并发取还
- **WHEN** `ConcurrentArrayQueue` 预填满至容量，多线程并发执行 `remove` 后立刻 `add` 回队列
- **THEN** `remove()` 不得因生产者已 CAS tail 但尚未发布槽位而返回假空 `None`；所有取还成功且元素不丢不重

#### Scenario: 扩容与并发写交错
- **WHEN** `ConcurrentArrayQueue` 从小容量开始，在多线程并发入队/出队过程中触发扩容
- **THEN** 无元素丢失、重复或死锁，扩容后仍保持 FIFO 顺序

#### Scenario: 双端并发操作
- **WHEN** 多个线程对双端队列并发执行两端增删
- **THEN** 内部互斥保证结构一致，结果中元素总数与写入总数一致且无重复

### Requirement: 弱一致快照迭代与数组拷贝约束
数组实现扩容 SHALL 使用 `Array.copyTo` 完成旧数组到新数组的复制；`toArray()` 与 `iterator()` 返回某一时刻的弱一致快照，不修改队列内容。`iterator()` 必须能正常遍历快照且 `next()` 在耗尽后返回 `None`。

#### Scenario: 迭代快照不消费队列
- **WHEN** 对非空队列调用 `toArray()` 并多次调用 `iterator().next()`
- **THEN** 队列内容保持不变，快照元素与原队列一致，迭代耗尽后返回 `None`

### Requirement: 构造参数与空值语义
数组队列构造函数 SHALL 接受正整数初始容量参数（默认 16，非 2 的幂时向上取整为 2 的幂并至少为 16）；四个容器 SHALL 支持泛型 `T` 为值类型与引用类型，不对元素做相等性比较。非法初始容量（<=0）SHALL 抛出 `IllegalArgumentException`。

#### Scenario: 初始容量归一化
- **WHEN** 使用 `initialCapacity: 5` 构造数组队列
- **THEN** 初始容量为 16 或更大的 2 的幂，且仍可继续扩容

#### Scenario: 非法初始容量
- **WHEN** 使用 `initialCapacity: 0` 或负数构造数组队列
- **THEN** 抛出 `IllegalArgumentException`
