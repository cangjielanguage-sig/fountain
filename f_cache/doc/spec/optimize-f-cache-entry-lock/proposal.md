# 提案：`HeapCache` 条目状态更新热路径合并为单次条目锁内原子更新

> **唯一入库副本**：`f_cache/doc/spec/optimize-f-cache-entry-lock/`。`openspec/changes/optimize-f-cache-entry-lock/`
> 是本地工作副本（`openspec/` 已被 `.gitignore:62` 忽略）；两份逐文件字节一致。
> 同步：以 `f_cache/doc/spec/optimize-f-cache-entry-lock/` 为准 `cp -a` 到
> `openspec/changes/optimize-f-cache-entry-lock/`（本机无 rsync）。
> 校验：`diff -ru f_cache/doc/spec/optimize-f-cache-entry-lock openspec/changes/optimize-f-cache-entry-lock` 无输出。
> 分支：沿用当前 worktree 的 `feature/f-cache-perf`，不新建分支。

## Why

1. **`set` 更新已有键在同一个条目状态上嵌套重入 5 次锁、读两次时钟**。
   `f_cache/src/HeapCache.cj:302-323` 的已有键分支已经持有 `synchronized(p.lock)`，
   内部仍依次调用 `p.load()`（`Priority.cj:260-265`，再取一次 `p.lock` 并 `DateTime.now()`）、
   `p.store(value)`（`Priority.cj:266-271`，再取一次 `p.lock` 并 `DateTime.now()`）、
   `p.maxLife = life`（`Priority.cj:151-162`，再取一次锁）、
   `p.once = once`（`Priority.cj:163-174`，再取一次锁）、
   `p.deathNanos`（`Priority.cj:190-195`，再取一次锁）⇒ 外层锁内 5 次重入、2 次时钟读取。
   `Mutex` 可重入所以正确，但热路径上白白多做 5 次 `lock/unlock` 与 2 次时钟系统调用。

2. **`once` / `prolong` 先在外层单独判过期，再进入条目锁，判过期与修改不是原子的**。
   `HeapCache.cj:247-264`（`once`）与 `265-301`（`prolong` 两个重载）都是：
   `expired(p)` 先读 `DateTime.now()` 并访问 `p.deathNanos`（取一次 `p.lock`），
   通过后再 `synchronized(p.lock)` 内 `p.load()` + 写属性 + 读 `p.deathNanos`。
   一次操作共 2 次时钟读取、多次 `p.lock`；更重要的是「判过期 → 修改」跨了两把锁，
   语义依赖两段之间没有过期或竞争。需求明确要求保持「过期条目不可复活」，
   把判过期、改字段、取 `deathNanos` 收进同一把 `p.lock` 才能在同一时刻作出一致决定。

3. **`Priority` 现有细粒度加锁方法无法在已持锁上下文中复用**。
   `load` / `store` / `maxLife` / `once` / `deathNanos` 各自加锁并（部分）自行读取时钟，
   `HeapCache` 想在一条热路径里只取一次锁、只读一次时钟，就必须有**不取锁、接收 `nowNanos`**
   的包内辅助方法，否则只能继续嵌套重入锁或重复读时钟。

4. **这是 `f_cache` review 之后确定的 P0-02 条目状态更新热路径优化**，
   目标是在**公开 API 不变、可观察语义不变**的前提下，消除同一条目操作内的重复锁与重复时钟，
   并用 `HeapCache_bench` 量化改造前后收益。

## What Changes

范围仅 `f_cache`（`Priority.cj`、`HeapCache.cj`、`HeapCache_bench.cj` 与新增单元测试），
只覆盖 P0-02 的四个热路径：`HeapCache.set` 已有键、`once`、`prolong(life, once!)`、`prolong(deathTime)`；
不修改 `f_cache` 之外的任何模块。

### A. `Priority` 增加包内无锁 `*Locked` 辅助方法与原子更新方法

新增方法均为**包内可见**（默认 `internal`，不写 `public`/`protected`），
调用方必须已持有 `p.lock`，方法内部**不取锁、不读时钟**；时间参数统一为 Unix 纳秒 `nowNanos: Int64`：

- 基础无锁辅助：
  - `incrLocked(nowNanos: Int64): Unit`：`ref++`、`lastUsed = nowNanos`；
  - `loadLocked(nowNanos: Int64): V`：取旧值并按同一 `nowNanos` 记一次使用；
  - `storeLocked(value: V, nowNanos: Int64): Unit`：写新值并按同一 `nowNanos` 记一次使用；
  - `setMaxLifeLocked(life: Duration): Unit`、`setOnceLocked(once: Bool): Unit`；
  - `setDeathNanosLocked(deathNanos: Int64): Unit`（保持现有按当前 `once_` 选基准折算 `maxLife_` 的公式）；
  - `deathNanosLocked(): Int64`（现有私有实现改为包内可见，语义不变）；
  - `isAliveLocked(nowNanos: Int64): Bool`：`nowNanos < deathNanosLocked()`（与现有 `>=` 过期口径一致）。
- 原子更新方法（一次调用完成判定/修改/取死亡时间，仍由调用方持有 `p.lock`）：
  - `overwriteLocked(value: V, life: Duration, once: Bool, nowNanos: Int64): (V, Int64)`：
    取旧值 → 写新值 → 更新 `maxLife_` / `once_` → 返回 `(old, newDeathNanos)`；
    **`ref` 增加 2**（保持现状 `p.load()` + `p.store()` 各 `incr` 一次的口径），`lastUsed` 只写一次 `nowNanos`；
  - `onceIfAliveLocked(nowNanos: Int64): (Bool, Int64)`：
    先在锁内按 `nowNanos` 判活；已过期则返回 `(false, Int64.Max)` 且**不改任何字段**；
    存活则 `ref++`、`lastUsed = nowNanos`、`once_ = true`，返回 `(true, deathNanosLocked())`；
  - `prolongIfAliveLocked(life: Duration, once: Bool, nowNanos: Int64): (Bool, Int64)`：
    同样先判活；存活则 `ref++`、`lastUsed = nowNanos`、`maxLife_ = life`、`once_ = once`，
    返回 `(true, deathNanosLocked())`；
  - `prolongDeathIfAliveLocked(deathNanos: Int64, nowNanos: Int64): (Bool, Int64)`：
    先判活；存活则 `ref++`、`lastUsed = nowNanos`，随后按**现有字段写入顺序**
    `setDeathNanosLocked(deathNanos)` → `setOnceLocked(true)`，返回 `(true, deathNanos)`
    （`noteDeath` 仍登记入参，保持现状；不修正 review 中的绝对死亡时间基准问题，见 Out of Scope）。

现有 `load` / `store` / `incr` / `loadIfAlive` / `aliveAndDeathNanos` / `maxLife` / `once` /
`deathNanos` 等公开或保护成员签名与语义保持不变；`Priority` 的公开 API 不变。

### B. `HeapCache` 的 `set` / `once` / `prolong` 合并为单次 `p.lock` + 单次时钟

- `set` 已有键：
  ```
  let (old, dn) = synchronized(p.lock) {
      let now = DateTime.now().toUnixTimeStamp().toNanoseconds()
      p.overwriteLocked(value, life, once, now)
  }
  store.noteDeath(key, dn)
  old
  ```
  一次 `p.lock`、一次 `DateTime.now()`；`ref` 口径保持 `+2`；返回旧值；`noteDeath` 在锁外调用。
- `once(key)`：
  去掉外层 `expired(p)`；`store.get` 命中的 `p` 在一个 `synchronized(p.lock)` 内
  读取一次 `nowNanos` 并调用 `p.onceIfAliveLocked(nowNanos)`；
  仅当返回 `ok == true` 时在锁外 `store.noteDeath(key, dn)`；过期返回 `false` 且无副作用。
- `prolong(key, life, once!)` 与 `prolong(key, deathTime)`：
  同样去掉外层 `expired(p)`，各在**一个** `synchronized(p.lock)` 内读取一次 `nowNanos`，
  调用对应原子方法；过期返回 `false` 且无副作用；存活返回 `true` 并在锁外 `noteDeath`。
- 私有 `expired(p)` 不再有调用点，删除该私有方法（非公开 API）。
- 锁顺序保持 `分段锁 → p.lock`（定时清扫仍在段锁内拿 `p.lock`），`noteDeath` 不取段锁，
  不在 `p.lock` 内反向获取分段锁，不引入死锁路径。

### C. 回归测试与并发测试

新增 `f_cache/src/HeapCache_entryLock_test.cj`，覆盖：

- 语义回归：`set` 已有键返回旧值、`ref +2`、新值可见、`life`/`once` 生效；`once`/两个 `prolong`
  重载存活路径的字段更新与 `deathNanos`；过期条目 `once`/`prolong(life, once!)`/`prolong(deathTime)`
  返回 `false` 且 `ref`/`lastUsed`/`once_`/`deathNanos` 不变。
- 并发回归：多线程同键 `set` 的旧值链路与最终值一致、无丢写/重写；并发对过期条目调用
  `once`/两种 `prolong` 全部拒绝且不复活；存活条目上多线程 `get`/`set`/`once`/`prolong` 后
  `ref` 精确等于初始值加各成功操作增量。
- 既有 `HeapCache_test.cj` 用例语义不变、全部通过。

### D. `HeapCache_bench` 前后对比

- 在 `f_cache/src/HeapCache_bench.cj` 补齐热路径基准：
  - `benchSetSameKey` 预热既有键，确保测量的是「已有键」分支；
  - 新增 `benchOnce`（存活路径）、`benchProlong`（`prolong(life, once!)` 存活路径）、
    `benchProlongDeath`（`prolong(deathTime)` 存活路径）。
- 改造前后在相同环境、相同命令（`cd f_cache && cjpm bench`）各跑多次，记录中位数、
  命令与构建环境到 `design.md` §10；用表格对比 `set` 已有键、`once`、`prolong(life)`、
  `prolong(deathTime)` 四条路径的 ns/op 变化，不把耗时断言作为 CI 门禁。

### E. 公开 API 与范围约束

- `HeapCache`、`Priority`、`HeapCacheBuilder`、`WeakHeapCache` 的现有
  `public` / `protected` 签名、默认值、行为契约不变；新增辅助方法均为包内可见，不进公开 API。
- `f_cache/expected-api.txt` 不需要修改；不修改 `f_cache` 之外的任何文件/模块。

## Impact

- **修改代码**：
  - `f_cache/src/Priority.cj`：新增包内无锁 `*Locked` 辅助/原子方法；现有成员签名不变；
  - `f_cache/src/HeapCache.cj`：`set` 已有键、`once`、`prolong` 两个重载单锁单时钟；
    删除私有 `expired` 与旧私有单锁 helper；
  - `f_cache/src/HeapCache_bench.cj`：预热与新增热路径基准。
- **新增测试**：新 `f_cache/src/HeapCache_entryLock_test.cj`；`HeapCache_test.cj` 既有用例不改。
- **公开 API**：0 处变更；`expected-api.txt` 不更新。
- **依赖 / 配置 / 路由**：不改；不越出 `f_cache` 模块。
- **行为**：条目过期判定、`set` 旧值返回、`ref` 口径（新建 1、已有键更新 +2、成功 `once`/`prolong` +1、
  过期拒绝 0 增量）、`once`/`prolong` 过期不可复活等全部保持。
- **性能**：`set` 已有键从 1 次外层锁 + 5 次重入锁 + 2 次时钟读 → 1 次 `p.lock` + 1 次时钟读；
  `once` 与 `prolong` 两个重载从 2 次 `p.lock`（外层判过期 + 内层更新）+ 2 次时钟读 →
  1 次 `p.lock` + 1 次时钟读。

## Out of Scope

- **不修正绝对死亡时间（`dieAt` / `deathTime`）的基准换算缺陷**（review 严重 #1）：
  `set(dieAt:)` 仍转调 `set(life: dieAt - now, once: true)`，`prolong(deathTime)` 保持现有
  `setDeathNanosLocked` → `setOnceLocked(true)` 的字段写入顺序与返回入参口径；本变更只合并加锁与时钟。
- **不改变过期判定公式**（`now >= base + maxLife`、`once` 用 `birth`、否则 `lastUsed`）与
  `addLife` 的饱和规则。
- **不包含 P0-02 之外的其它条目/映射热路径优化**（由后续变更处理）。
- **不改变淘汰比较器、快照比较、段级清扫下界算法、`WeakHeapCache` 与公开 API**。
- **不引入耗时断言门禁**：基准只记录并人工对比，不作为 CI 通过条件。
