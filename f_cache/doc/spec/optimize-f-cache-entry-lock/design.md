# 设计：`HeapCache` 条目状态更新热路径单锁原子化

## 1. 目标与约束

**目标**：把 `HeapCache` 对单个 `Priority` 条目的状态更新热路径，从「同一操作内多次获取/重入
`p.lock`、重复读取 `DateTime.now()`」合并为「一次 `p.lock` + 一次时钟读取」的原子更新；
范围仅 P0-02 的 `set` 已有键、`once`、`prolong(life, once!)`、`prolong(deathTime)` 四个热路径；
行为语义与公开 API 不变，并用 `HeapCache_bench` 给出改造前后对比。

**硬约束**：

| 约束 | 判定方式 |
| --- | --- |
| 公开 API 不变 | `public`/`protected` 签名与 `expected-api.txt` 不变；新增辅助方法包内可见 |
| 条目语义不变 | 既有 `HeapCache_test.cj` 不改且全部通过 |
| `set` 已有键 `ref` 口径不变 | 新建 1、已有键更新 +2（`load` 与 `store` 各 `incr` 一次） |
| 过期不可复活 | `once`/`prolong` 在 `p.lock` 内先判活，过期返回 `false` 且无字段修改 |
| 单锁单时钟 | 静态 diff 审查：四个热路径各单次 `synchronized(p.lock)` + 单次 `DateTime.now()` |
| 不越界 | 只改 `f_cache` 内文件；不修正 review 严重 #1 的绝对死亡时间基准问题 |
| 基准可重复 | `HeapCache_bench` 改造前后同环境同命令多次运行记录中位数，不断言耗时 |

## 2. 现状与成本

### 2.1 锁与时钟清单（改造前）

| 操作 | 位置 | `p.lock` 获取 | `DateTime.now()` | 备注 |
| --- | --- | --- | --- | --- |
| `get` | `HeapCache.cj:235-242` → `Priority.cj:239-249` | 1 | 1 | 已由 `loadIfAlive` 单锁完成，本变更不动 |
| `set` 已有键 | `HeapCache.cj:302-314` | 外层 1 + 内层 5 次重入：`p.load`、`p.store`、`maxLife.set`、`once.set`、`deathNanos.get` | 2（`p.load` 的 `incr`、`p.store` 的 `incr`） | 单次有效临界区，但重入 5 次 |
| `once` | `HeapCache.cj:247-264` | 2 段临界区：`expired` 的 `deathNanos.get`；外层 `p.lock` 内 `p.load` / `p.once.set` / `p.deathNanos.get`（共 5 次调用） | 2（`expired`、`p.load`） | 判过期与更新分开 |
| `prolong(life)` | `HeapCache.cj:265-283` | 2 段临界区：`expired`；外层 + `p.load`/`p.maxLife.set`/`p.once.set`/`p.deathNanos.get`（共 6 次调用） | 2 | 判过期与更新分开 |
| `prolong(deathTime)` | `HeapCache.cj:284-301` | 2 段临界区：`expired`；外层 + `p.load`/`p.deathNanos.set`/`p.once.set`（共 5 次调用） | 2 | `noteDeath` 用入参 `deathNanos` |
| 清扫判定 | `HeapCache.cj:162-177` → `Priority.cj:254-259` | 段锁内 `p.lock` 1 次 | 每 tick 1 次 | 不在本变更范围 |

### 2.2 根因

- `Priority.load` / `store` / `maxLife` / `once` / `deathNanos` 都各自 `synchronized(lock)`，
  且 `incr()` 内部再读 `DateTime.now()`；`HeapCache` 持外层 `p.lock` 调它们时依赖 `Mutex`
  可重入才正确，热路径承担了 5 次多余重入与 2 次时钟读取。
- `HeapCache.once` / `prolong` 用 `expired(p)` 在 `p.lock` 之外判过期，再进入另一个
  `synchronized(p.lock)` 修改；两个临界区之间没有原子性保证，也重复读取时钟。

## 3. 方案对比

| 方案 | 做法 | 问题/收益 | 结论 |
| --- | --- | --- | --- |
| A 现状 | 保留嵌套重入锁与外层 `expired` | 5 次重入、2 次时钟、判过期与更新分离 | 否 |
| B 只替换为无锁 helper，保留外层 `expired` | `expired` 仍单独取锁/读时钟 | 仍 2 段临界区、2 次时钟；`once`/`prolong` 判过期与修改仍非原子 | 否 |
| C 选型：Priority 包内无锁 `*Locked` + 原子方法；HeapCache 单次 `p.lock` | 一次持锁、一次 `nowNanos` 传入所有 helper/原子方法 | 消除所有重入锁与重复时钟；判过期与更新原子；改动集中在 `f_cache` 内部 | **采纳** |

## 4. 详细设计

### 4.1 `Priority` 包内无锁辅助方法

所有新增方法**不写访问修饰符**（Cangjie 默认包内 `internal`，不属于公开 API），
前置条件：**调用方已持有 `lock`**；方法内部不出现 `synchronized`/`lock`、不出现 `DateTime.now()`。
时间戳统一为 Unix 纳秒 `Int64`。

| 签名 | 语义 | 锁/时钟 |
| --- | --- | --- |
| `func incrLocked(nowNanos: Int64): Unit` | `ref++`；`lastUsed = nowNanos` | 无 / 无 |
| `func loadLocked(nowNanos: Int64): V` | 取旧 `value`，执行 `incrLocked(nowNanos)`，返回旧值 | 无 / 无 |
| `func storeLocked(value: V, nowNanos: Int64): Unit` | `this.value = value`；执行 `incrLocked(nowNanos)` | 无 / 无 |
| `func setMaxLifeLocked(life: Duration): Unit` | `maxLife_ = life` | 无 / 无 |
| `func setOnceLocked(once: Bool): Unit` | `once_ = once` | 无 / 无 |
| `func setDeathNanosLocked(deathNanos: Int64): Unit` | 沿用现有 setter 公式：`maxLife_ = Duration.nanosecond * (deathNanos - baseLocked())`，`baseLocked()` 按当前 `once_` 取 `birth`/`lastUsed` | 无 / 无 |
| `func deathNanosLocked(): Int64` | 现有私有方法改包内可见；`addLife(baseLocked(), maxLife_)`，饱和规则不变 | 无 / 无 |
| `func isAliveLocked(nowNanos: Int64): Bool` | `nowNanos < deathNanosLocked()`（等价于 `expired = now >= death` 的否定） | 无 / 无 |
| `private func baseLocked(): Int64` | `if (once_) { birth } else { lastUsed }`，消除 `deathNanosLocked` 与 `setDeathNanosLocked` 的重复分支 | 无 / 无 |

既有 `load` / `store` / `incr` / `loadIfAlive` / `aliveAndDeathNanos` / 属性 getter/setter
保持原签名与外部语义；内部可复用上述 helper，但本变更不改变它们在单线程/并发场景下的可观察行为。
**不改变** `ref` 字段的初始值 `1`、`addLife` 饱和边界、`once` 的基准选择。

### 4.2 `Priority` 原子更新方法

一次调用在已持 `p.lock` 的临界区内完成「判定（如有）→ 修改 → 返回死亡时间」：

```cangjie
// 已有键覆盖：返回 (旧值, 新死亡时间)
// ref 口径：loadLocked + storeLocked 各 +1 ⇒ ref +2（保持现状）
func overwriteLocked(value: V, life: Duration, once: Bool, nowNanos: Int64): (V, Int64) {
    let old = loadLocked(nowNanos)
    storeLocked(value, nowNanos)
    setMaxLifeLocked(life)
    setOnceLocked(once)
    (old, deathNanosLocked())
}

// once 存活路径：先判活（按修改前状态、同一 nowNanos）
// 已过期：不修改任何字段，返回 (false, Int64.Max)
func onceIfAliveLocked(nowNanos: Int64): (Bool, Int64) {
    if (!isAliveLocked(nowNanos)) {
        return (false, Int64.Max)
    }
    incrLocked(nowNanos)
    setOnceLocked(true)
    (true, deathNanosLocked())
}

// prolong(life, once) 存活路径
func prolongIfAliveLocked(life: Duration, once: Bool, nowNanos: Int64): (Bool, Int64) {
    if (!isAliveLocked(nowNanos)) {
        return (false, Int64.Max)
    }
    incrLocked(nowNanos)
    setMaxLifeLocked(life)
    setOnceLocked(once)
    (true, deathNanosLocked())
}

// prolong(deathTime) 存活路径：保持现有字段顺序与 noteDeath 取值
func prolongDeathIfAliveLocked(deathNanos: Int64, nowNanos: Int64): (Bool, Int64) {
    if (!isAliveLocked(nowNanos)) {
        return (false, Int64.Max)
    }
    incrLocked(nowNanos)
    setDeathNanosLocked(deathNanos) // 基于当前 once_ 折算 maxLife_（现状顺序）
    setOnceLocked(true)
    (true, deathNanos)              // noteDeath 仍登记入参
}
```

说明：

- **过期判定基准**：`isAliveLocked(nowNanos)` 使用修改前的 `once_`/`lastUsed`/`birth` 计算
  `deathNanosLocked()`，与改造前 `expired(p)` 的判据一致；把判过期的 `nowNanos` 复用到后续修改，
  消除两次时钟之间「刚过期却被判活」的窗口，但不会改变未过期/已过期的判定条件。
- **`once` 的语义细节保持**：对靠读续命（`lastUsed + maxLife > now` 但 `birth + maxLife <= now`）
  的存活条目，`once` 仍先按修改前状态判活，随后切换 `once_ = true`；下一次判定按 `birth`
  计算，条目可能立刻视为过期——与现状一致，本变更不引入新规则。
- **`prolong(deathTime)` 保持现状**：`setDeathNanosLocked` 在 `once_` 仍为旧值时按
  `lastUsed` 折算 `maxLife_`，再 `setOnceLocked(true)`；返回入参 `deathNanos` 给 `noteDeath`。
  review 严重 #1 的绝对死亡时间基准修复不在本变更范围（见 proposal Out of Scope）。
- 返回值 `(Bool, Int64)` 在 `ok == false` 时第二个值无意义（统一返回 `Int64.Max`），
  调用方仅在 `ok == true` 时用于 `noteDeath`；使用值类型元组避免额外堆分配。
- **测试访问器**：为验证 `ref` 口径，可在 `Priority` 增加包内无锁只读 `func refLocked(): Int64 { ref }`
  （调用方持锁）与在 `HeapCache` 增加包内只读 `func priorityForTest(key: String): Option<Priority<V>>`
  （内部 `store.get(key)`，不改变 `ref`）。二者均包内可见，不进入公开 API；若测试可直接取得条目可省去
  `priorityForTest`，但不得放宽公开面。

### 4.3 `HeapCache` 热路径改造

统一约定：`store.get(key)` 只取分段锁并返回条目引用（与现状一致）；随后在**单次**
`synchronized(p.lock)` 内读取**一次** `DateTime.now().toUnixTimeStamp().toNanoseconds()`，
把 `nowNanos` 传入 `Priority` 原子方法；释放 `p.lock` 后再 `store.noteDeath`。

```cangjie
// set 已有键
if (let Some(p) <- store.get(key)) {
    let (old, dn) = synchronized(p.lock) {
        let now = DateTime.now().toUnixTimeStamp().toNanoseconds()
        p.overwriteLocked(value, life, once, now)
    }
    store.noteDeath(key, dn)
    old
} else {
    // 新建条目保持现状：Priority 构造读取一次时钟；store.add；noteDeath(created.deathNanos)
}

// once
public func once(key: String): Bool {
    ensureOpen()
    match (store.get(key)) {
        case Some(p) =>
            let (ok, dn) = synchronized(p.lock) {
                let now = DateTime.now().toUnixTimeStamp().toNanoseconds()
                p.onceIfAliveLocked(now)
            }
            if (ok) {
                store.noteDeath(key, dn)
            }
            ok
        case _ => false
    }
}

// prolong(key, life, once!)
public func prolong(key: String, life: Duration, once!: Bool = false): Bool {
    ensureOpen()
    match (store.get(key)) {
        case Some(p) =>
            let (ok, dn) = synchronized(p.lock) {
                let now = DateTime.now().toUnixTimeStamp().toNanoseconds()
                p.prolongIfAliveLocked(life, once, now)
            }
            if (ok) {
                store.noteDeath(key, dn)
            }
            ok
        case _ => false
    }
}

// prolong(key, deathTime)
public func prolong(key: String, deathTime: DateTime): Bool {
    ensureOpen()
    match (store.get(key)) {
        case Some(p) =>
            let deathNanos = deathTime.toUnixTimeStamp().toNanoseconds()
            let (ok, dn) = synchronized(p.lock) {
                let now = DateTime.now().toUnixTimeStamp().toNanoseconds()
                p.prolongDeathIfAliveLocked(deathNanos, now)
            }
            if (ok) {
                store.noteDeath(key, dn)
            }
            ok
        case _ => false
    }
}
```

- 删除私有 `HeapCache.expired(p)`（改造后无调用点）。
- 删除 `onceLocked` / `prolongLocked` / `prolongDeathAtLocked` 的旧实现（其逻辑已收进
  `Priority` 原子方法 + `HeapCache` 单锁调用；私有方法不涉及公开 API）。
- `noteDeath` 在 `p.lock` 外调用，保持「锁顺序：段锁 → `p.lock`」不变；`sync` 临界区内
  不访问 `store`、不调用用户代码。

### 4.4 `ref` 计数口径表

| 操作 | 改造前 | 改造后 | 说明 |
| --- | --- | --- | --- |
| `set` 新键 | `Priority` 构造 `ref = 1` | 1 | 保持 |
| `set` 已有键 | `p.load` +1、`p.store` +1 ⇒ **+2** | `overwriteLocked` 内 `loadLocked` + `storeLocked` ⇒ **+2** | 明确口径：不得简化为 +1 |
| `once` 存活 | `p.load` +1 | `incrLocked` +1 | 过期拒绝不增量 |
| `prolong` 存活（两个重载） | `p.load` +1 | `incrLocked` +1 | 过期拒绝不增量 |
| `get` / `contains` 存活 | `loadIfAlive` +1 | 不变 | 本变更不动 |

### 4.5 并发与锁序不变量

- `p.lock` 保护 `Priority` 的可变字段 `ref`、`lastUsed`、`lastChecked`、`usedUtilLastChecked`、
  `maxLife_`、`once_`、`value`；所有 `*Locked` 方法只能在持有 `lock` 时调用。
- 全局锁顺序保持：**分段锁（`SyncLinkedHashMap.mtx`）→ `p.lock`**（`checkTimeout`/`sweepExpired`
  的 probe 在段锁内调用 `aliveAndDeathNanos`）；公开热路径先由 `store.get` 释放段锁，再取
  `p.lock`，`noteDeath` 不取段锁，无反向路径。
- `set`/`once`/`prolong` 的「判定 + 修改 + 取 `deathNanos`」在同一 `p.lock` 临界区内完成；
  并发的 `once` 与 `prolong` 对同一条目严格串行化，过期判定与修改不会交错。

### 4.6 兼容性与风险

- `Priority` 是 `public open` 类；本变更只新增包内方法，**不改**现有 `public`/`protected`
  成员签名与可见性（`deathNanosLocked` 由 `private` 变包内可见，属于实现内部放宽，不是公开 API；
  若担心可见性变化也可保持 `private` 并由同类原子方法调用——实现时以 `expected-api` 校验为准）。
- 不改 `Priority.incr()` 等既有成员的外部行为，避免子类覆盖语义受影响；新热路径直接使用
  `*Locked` 方法（内部固定实现，不经过虚派发）。
- 现有测试中 `Priority` 的 `protected` 方法调用保持可用；新测试只增加包内访问器，不进公开 API。
- 若需要回退：改动集中在 `Priority.cj` / `HeapCache.cj` 的单个提交，
  `git revert` 即可恢复；无数据、配置、协议影响。

## 5. 测试设计

全部测试放 `f_cache/src/` 包 `fountain::f_cache`，使用仓颉单元测试框架；**不修改既有用例**。

### 5.1 语义回归（`HeapCache_entryLock_test.cj`）

| 用例 | 断言 |
| --- | --- |
| `testSetExistingRefCountIsPlusTwo` | 新建键后 `ref == 1`；`set` 同键一次 → `ref == 3`（旧值返回）；再一次 → `ref == 5` |
| `testSetExistingReturnsOldAndAppliesLifeAndOnce` | `set` 返回旧值；新值可 `get`；新 `life` 到期后 `get/contains` 判过期（`checkDuration` 放大避免清扫干扰）；`once: true` 后死亡基准切到 `birth` |
| `testOnceExpiredRejectsWithoutMutation` | 短寿命条目过期（未清扫）后 `once` 返回 `false`；`ref`、`lastUsedNanos`、`once_`（经 `deathNanos` 行为或包内访问器）、`deathNanos` 与调用前一致 |
| `testProlongExpiredRejectsWithoutMutation` | 同上，覆盖 `prolong(life, once!)` 与 `prolong(deathTime)` 两个重载，均返回 `false` 且无字段变化；随后 `contains/get` 仍为过期 |
| `testOnceAliveUpdatesFieldsAndRef` | 存活条目 `once` 返回 `true`，`ref +1`，`once` 为真，`deathNanos` 切到 `birth + maxLife`，`lastUsed` 更新 |
| `testProlongAliveUpdatesFieldsAndRef` | 存活条目两个 `prolong` 重载均返回 `true`，`ref +1`，`maxLife`/`once`/`deathNanos` 按新参数生效 |

### 5.2 并发回归（同文件）

| 用例 | 断言 |
| --- | --- |
| `testConcurrentOverwriteSameKeyChain` | 4 线程 × 200 个唯一 token 并发 `set` 同一键：返回值中恰有 1 个 `None`（创建者），其余非 `None` 旧值互不重复且等于「全部 token 去掉最终值」；最终 `get` 等于最终值；`size == 1`；`ref == 1 + 2*(N-1)` |
| `testConcurrentExpiredOnceProlongNeverRevive` | 多个短寿命键（`checkDuration` 放大避免清扫）过期后，多线程并发 `once`、`prolong(life)`、`prolong(deathTime)`：全部返回 `false`；`get/contains` 全为 false/None；记录的状态字段不变；随后 `set` 可重建并返回旧值 |
| `testConcurrentAliveMixedOperationsRefAccounting` | 同一存活键（`maxLife`/`checkDuration` 调大）上 4 线程并发执行 `get`、`set`、`once`、`prolong`，线程内记录成功次数；全部结束后 `ref == 1 + 2*set成功数 + get成功数 + once成功数 + prolong成功数`，`size == 1`；无异常 |

> 所有并发用例使用 `ArrayList<Future<...>>` 汇总结果后再断言；`ref` 通过包内只读访问器在锁内读取
> （`synchronized(p.lock) { p.refLocked() }`），避免与并发写竞争。

### 5.3 既有测试

- `HeapCache_test.cj` 全部既有用例**一字不改**通过（尤其 `testOnceRejectsExpiredEntry`、
  `testProlongRejectsExpiredEntry`、`testSweepClearsShortenedLife`、`testSweepClearsComputedEntries`、
  `testSweepKeepsUpUnderConcurrentWrites`）。

## 6. 基准设计（`HeapCache_bench.cj`）

### 6.1 新增/调整的基准

| 基准 | 设置 | 测量的热路径 |
| --- | --- | --- |
| `benchSetSameKey` | 构造后先 `set('k', 1)` 预热，使其每次都是已有键分支 | `set` 已有键：1 次 `p.lock` + 1 次时钟（原 5 重入 + 2 时钟） |
| `benchOnce` | 独立 `onceCache`，构造后 `set('ck', 1)`，每次 `once('ck')`（存活路径） | `once` 存活：1 次 `p.lock` + 1 次时钟（原 2 段锁 + 2 时钟） |
| `benchProlong` | 独立 `prolongCache`，构造后 `set('pk', 1)`，每次 `prolong('pk', Duration.second * 60)` | `prolong(life, once!)` 存活：1 次 `p.lock` + 1 次时钟 |
| `benchProlongDeath` | 独立 `prolongDeathCache`，构造后 `set('dk', 1)` 预热，每次 `prolong('dk', DateTime.now() + Duration.second * 60)` | `prolong(deathTime)` 存活：1 次 `p.lock` + 1 次时钟 |

其余 `benchGetHit` / `benchSetDistinctKeys` / `benchSetUnderEvictionPressure` 保持；
所有缓存 `maxLife = 60s`、`checkDuration = 1s`（不改基准稳定性），确保基准期间条目存活。

### 6.2 运行与记录口径

- 命令：`cd f_cache && cjpm bench`；改造前（基线）与改造后各在同一机器、同一构建参数下
  至少运行 3 次，取每次各基准输出的中位数，再取 3 次的中位数。
- 记录内容：命令、机器/OS、编译器版本与构建参数（默认测试构建或 `-O2` 需标明）、
  每个基准的 ns/op（或 bench 输出单位）、样本数。
- `design.md` §10 预留「改造前基线」「改造后实测」「对比」三张表；实施完成后回填。
- 不写耗时断言；收益结论以中位数对比 + 静态锁/时钟计数为准。

## 7. 验收

| 项 | 标准 |
| --- | --- |
| 编译与回归 | `cd f_cache && cjpm build` 不新增 WARNING；`cd f_cache && cjpm test` 全绿 |
| 语义 | 新增语义/并发用例全部通过；既有 `HeapCache_test.cj` 源码不改且通过 |
| 并发 | 三个并发用例稳定通过（重复运行不抖动）；`ref` 精确累计 |
| 结构 | `Priority` 新增方法无 `synchronized`/`DateTime.now()`；`HeapCache` `set`已有键/`once`/两个 `prolong` 各只出现 1 次 `synchronized(p.lock)` 与 1 次 `DateTime.now()` |
| 契约 | `expected-api.txt` 未变；`git diff` 只涉及 `f_cache` 模块；无新增 `public`/`protected` 符号 |
| 基准 | `HeapCache_bench` 输出改造前后数据并已回填 `design.md` §10；四条热路径对比完整 |
| 文档 | `f_cache/doc/spec/optimize-f-cache-entry-lock/` 与 `openspec/changes/optimize-f-cache-entry-lock/` 逐文件一致 |

## 8. 风险与回退

| 风险 | 处理 |
| --- | --- |
| `*Locked` 方法被无锁调用 | 方法全部包内可见，调用点仅 `HeapCache` 单锁块与测试持锁块；代码审查 grep `Locked(` 调用点核对全部在 `synchronized(p.lock)` 内 |
| 漏改某个字段导致语义漂移 | 既有 27 条 `HeapCache_test` + 新增语义/并发用例覆盖 `set/once/prolong` 与清扫；审查对照 `Priority.cj` 原属性 setter 公式 |
| `prolong(deathTime)` 顺序/基准 | 明确保持现状字段顺序与返回入参；不将其改为正确基准（Out of Scope），避免无意扩大行为变化 |
| 现有测试的 `sleep` 时序波动 | 新增测试尽量用大 `checkDuration` 隔离定时清扫，仅依赖明确的短 `sleep` 过期窗口；并发用例使用结果汇总后再断言 |
| `Mutex` 可重入移除后遗漏 | 热路径直接使用 `*Locked`，不再调用 `load/store/maxLife/once/deathNanos` 加锁成员；`get` 的 `loadIfAlive` 保持不变 |
| 基准环境噪声 | 记录环境与多轮中位数，不设 CI 耗时断言；必要时 `-O2` 另跑一组并标明构建参数 |

**回退**：单次代码提交即可 `git revert`；无持久化格式、配置或公开契约变更。

## 9. 落地顺序

1. 确认当前 worktree 分支为 `feature/f-cache-perf`（沿用既有分支，不新建）；确认 `f_cache` 基线测试全绿。
2. 扩展 `HeapCache_bench.cj`（预热 + 新增 `benchOnce`/`benchProlong`/`benchProlongDeath`），
   运行改造前基线并记录到 §10.1。
3. 新增测试（先写语义/并发 characterization 用例；如需要先加包内只读测试访问器），
   运行确认其作为旧实现语义基线通过（回归 oracle）。
4. 实现 `Priority` 包内无锁辅助与原子方法；实现 `HeapCache` `set`/`once`/`prolong` 单锁单时钟改造；
   删除旧私有 helper。
5. 跑新增测试 + 既有全量测试；修复发现的问题并补回归用例。
6. 运行改造后 `HeapCache_bench`，回填 §10.2/§10.3 并写对比结论。
7. 静态检查公开 API / 锁与时钟计数 / 分支范围；提交代码与测试；同步
   `f_cache/doc/spec/optimize-f-cache-entry-lock` → `openspec/changes/optimize-f-cache-entry-lock` 并校验一致。

## 10. 实测记录

> 回填自 2026-12-29 实施记录：命令 `cd f_cache && cjpm bench`（融合环境，默认 bench 构建），
> 环境 openEuler 24.03 LTS-SP4 aarch64 / Linux 6.6.0 / 7 核 / Cangjie SDK 1.3.0（cjpm 1.3.0-alpha.15），
> 每轮各基准内部 200 batches；改造前、后各连续运行 3 次，各取中位数。
> 基线第 1/3 轮存在宿主负载漂移（对照 `benchGetHit` 在第 3 轮同步漂到 3.439 us），故同时列出 3 轮原始值。

### 10.1 改造前基线

命令：`cd f_cache && cjpm bench`（改造前代码 + 已补齐的基准用例）；3 轮原始中位数：

| 基准 | 第 1 轮 | 第 2 轮 | 第 3 轮 | 中位数（ns/op） |
| --- | --- | --- | --- | --- |
| `benchSetSameKey` | 2.398 us | 2.336 us | 4.396 us | 2398 |
| `benchOnce` | 4.227 us | 2.215 us | 2.381 us | 2381 |
| `benchProlong` | 4.288 us | 2.263 us | 2.251 us | 2263 |
| `benchProlongDeath` | 4.649 us | 2.409 us | 2.415 us | 2415 |
| `benchGetHit`（对照，未改动） | 1.898 us | 1.837 us | 3.439 us | 1898 |

### 10.2 改造后实测

命令与环境同 §10.1；3 轮原始中位数（三轮均稳定）：

| 基准 | 第 1 轮 | 第 2 轮 | 第 3 轮 | 中位数（ns/op） |
| --- | --- | --- | --- | --- |
| `benchSetSameKey` | 2.274 us | 2.233 us | 2.246 us | 2246 |
| `benchOnce` | 1.931 us | 1.914 us | 1.899 us | 1914 |
| `benchProlong` | 1.963 us | 1.949 us | 1.935 us | 1949 |
| `benchProlongDeath` | 2.157 us | 2.124 us | 2.127 us | 2127 |
| `benchGetHit`（对照，未改动） | 1.871 us | 1.845 us | 1.845 us | 1845 |

### 10.3 前后对比与结论

| 路径 | 改造前中位数 | 改造后中位数 | 变化 | 结构改动 |
| --- | --- | --- | --- | --- |
| `set` 已有键 | 2398 ns | 2246 ns | **-6.3%**（0.937×） | 外层 1 锁 + 5 次重入 + 2 次时钟 → 1 次 `p.lock` + 1 次时钟；`ref` 保持 +2 |
| `once` 存活 | 2381 ns | 1914 ns | **-19.6%**（0.804×） | `expired` 独立锁+2 次时钟 → 1 次 `p.lock` 内判活/更新 + 1 次时钟 |
| `prolong(life, once!)` 存活 | 2263 ns | 1949 ns | **-13.9%**（0.861×） | 2 段临界区+2 次时钟 → 1 次 `p.lock` + 1 次时钟 |
| `prolong(deathTime)` 存活 | 2415 ns | 2127 ns | **-11.9%**（0.881×） | 2 段临界区+2 次时钟 → 1 次 `p.lock` + 1 次时钟；字段顺序与入参登记不变 |

- 对照 `benchGetHit`（本变更未改动）中位数 1898→1845 ns（-2.8%），属窗口噪声量级；四条目标路径改造后
  三轮的最大值均低于改造前三轮的最小值（如 `once`：改造前最小 2.215 us > 改造后最大 1.931 us），
  排除单纯宿主漂移。
- 结论：静态锁/时钟计数由「1+5 次锁 / 2 次时钟」降为「1 次锁 / 1 次时钟」的目标已达成，四条热路径
  bench 中位数一致下降（6.3%~19.6%），且 50 条全量测试（40 既有 + 10 新增）全绿；不设耗时断言门禁。
- 收益解读：`cjpm bench` 含基准框架固定开销（对照 `benchGetHit` 约 1.8 us），按增量开销看
  `once`/`prolong` 的锁+时钟部分约减少一半；`set` 已有键原本就只有一个有效临界区，主要为 5 次重入锁
  与 1 次多余时钟的固定成本，故百分比相对较小。

### 10.4 实施结果摘要（2026-12-29）

- 代码改动：`Priority.cj` 新增包内无锁 `*Locked` 辅助与四个原子方法（`overwriteLocked`、
  `onceIfAliveLocked`、`prolongIfAliveLocked`、`prolongDeathIfAliveLocked`）及 `refLocked()`；
  `HeapCache.cj` 四条热路径改为单次 `p.lock` + 单次 `DateTime.now()`，删除 `expired`/`onceLocked`/
  `prolongLocked`/`prolongDeathAtLocked`，新增包内 `priorityForTest`；`HeapCache_bench.cj` 预热
  `benchSetSameKey` 并新增 `benchOnce`/`benchProlong`/`benchProlongDeath`。
- 新增测试：`HeapCache_entryLock_test.cj` 10 个用例（`set` ref+2 / 旧值寿命 once / `once` 过期无副作用 /
  `prolong` 两重载过期无副作用 / `once` 存活更新 / `prolong` 两重载存活更新 / `isAliveLocked` 边界 /
  并发同键覆盖旧值链 / 并发过期拒绝不复活 / 并发混合操作 ref 精确累计）。
- 回归：融合环境 `fusion_build.sh` 改造后 49 条全量测试（含 9 个新增用例）连续两次 BUILD_OK + TEST_OK
  （TOTAL 49、PASSED 49、FAILED 0）；补齐第 10 个 `isAliveLocked` 边界用例后再次 50/50 全绿；
  `Priority` 新增方法体内无 `synchronized`/`DateTime.now()`；四个热路径各 1 次 `synchronized(p.lock)`
  与 1 次 `DateTime.now()`；`expected-api.txt` 未变；改动只在 `f_cache` 内。
