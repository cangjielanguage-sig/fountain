# f-cache-entry-update

## Purpose

定义 `f_cache` 中 `HeapCache` 条目状态更新热路径的结构与语义约束：`set` 已有键与 `once` /
`prolong` 两个重载在单个条目上的操作只获取一次条目锁（`p.lock`）、只读取一次时钟，并在同一临界区内
完成状态判定与更新；过期条目不可被 `once` / `prolong` 复活；`Priority` 提供包内无锁辅助与原子方法；
公开 API 与可观察语义保持不变。

## ADDED Requirements

### Requirement: 单条目操作单锁单时钟原子更新

`HeapCache.set` 已有键、`once`、`prolong(key, life, once!)` 与 `prolong(key, deathTime)` MUST
在单次 `synchronized(p.lock)` 内读取一次 `DateTime.now()`，并以该 `nowNanos` 完成判定（如有）、
状态更新与 `deathNanos` 取得；MUST NOT 在外层通过 `expired(p)` 等路径先取锁或重复读时钟。
`store.noteDeath` MUST 在释放 `p.lock` 之后调用，锁顺序 MUST 保持 `分段锁 → p.lock`，
MUST NOT 在 `p.lock` 内获取分段锁。

#### Scenario: 已有键 set 单锁单时钟

- **WHEN** 对已存在键调用 `set(key, newValue, life, once)`
- **THEN** 该调用只获取一次条目锁、只读取一次时钟；返回旧值；新值与新的 `life`/`once` 立即生效

#### Scenario: once 存活路径

- **WHEN** 对存活条目调用 `once(key)`
- **THEN** 该调用只获取一次 `p.lock`、只读取一次时钟；返回 `true`，`ref +1`、`lastUsed` 推进、
  `once_ = true`，`deathNanos` 按 `birth + maxLife` 更新，并在释放 `p.lock` 后登记 `noteDeath`

#### Scenario: prolong(life, once!) 存活路径

- **WHEN** 对存活条目调用 `prolong(key, life, once!)`
- **THEN** 该调用只获取一次 `p.lock`、只读取一次时钟；返回 `true`，`ref +1`、`lastUsed` 推进、
  新 `maxLife`/`once` 生效，并在释放 `p.lock` 后登记新的 `deathNanos`

#### Scenario: prolong(deathTime) 存活路径

- **WHEN** 对存活条目调用 `prolong(key, deathTime)`
- **THEN** 该调用只获取一次 `p.lock`、只读取一次时钟；返回 `true`，保持现有字段写入顺序
  `setDeathNanosLocked` → `setOnceLocked(true)`，并在释放 `p.lock` 后按入参 `deathNanos` 登记 `noteDeath`

#### Scenario: 过期条目拒绝路径无副作用

- **WHEN** 条目已过期（`nowNanos >= deathNanos`）且尚未被定时清扫，调用 `once` 或两种 `prolong`
- **THEN** 调用返回 `false`，不修改 `ref`、`lastUsed`、`once_`、`maxLife_` 与 `deathNanos`，不调用 `noteDeath`

#### Scenario: 锁外登记与锁序

- **WHEN** 审查 `set`/`once`/`prolong` 的成功路径
- **THEN** `store.noteDeath` 仅在 `p.lock` 释放后调用，`p.lock` 临界区内不访问 `store`、不获取分段锁

### Requirement: Priority 包内无锁 *Locked 辅助方法

`Priority` MUST 提供包内可见（默认 `internal`，不得为 `public`/`protected`）的无锁辅助方法：
`incrLocked`、`loadLocked`、`storeLocked`、`setMaxLifeLocked`、`setOnceLocked`、
`setDeathNanosLocked`、`deathNanosLocked`、`isAliveLocked`。调用方 MUST 已持有 `p.lock`，
方法体内 MUST NOT 取锁或读取时钟，时间 MUST 以 Unix 纳秒 `nowNanos: Int64` 传入；
`isAliveLocked` MUST 使用 `nowNanos < deathNanosLocked()`。

#### Scenario: 辅助方法无锁

- **WHEN** 审查 `Priority.cj` 中新增的 `*Locked` 方法体
- **THEN** 方法体内不出现 `synchronized` / `lock`，也不出现 `DateTime.now()`；时钟均来自参数

#### Scenario: isAliveLocked 口径

- **WHEN** 在持锁状态下以 `nowNanos` 调用 `isAliveLocked`
- **THEN** `nowNanos < deathNanosLocked()` 返回 `true`，`nowNanos >= deathNanosLocked()` 返回 `false`，
  与现有 `now >= death` 的过期口径一致

#### Scenario: setDeathNanosLocked 折算公式

- **WHEN** 在持锁状态下调用 `setDeathNanosLocked(deathNanos)`
- **THEN** 保持现有按当前 `once_` 选择 `birth` 或 `lastUsed` 为基准折算 `maxLife_` 的公式，
  饱和规则不变

#### Scenario: 现有成员保持

- **WHEN** 审查 `Priority` 现有 `public` / `protected` 成员
- **THEN** `compare`、`snapshot`、`compareSnapshot`、`age`、`maxLife`、`once`、`birthNanos`、
  `lastUsedNanos`、`deathNanos`、`updateLastChecked`、`incr`、`loadIfAlive`、`aliveAndDeathNanos`、
  `load`、`store` 的签名与语义保持不变；热路径内部不得在 `p.lock` 内再调用加锁 getter/setter

### Requirement: Priority 包内原子更新方法

`Priority` MUST 提供包内可见的原子更新方法：`overwriteLocked(value, life, once, nowNanos): (V, Int64)`、
`onceIfAliveLocked(nowNanos): (Bool, Int64)`、`prolongIfAliveLocked(life, once, nowNanos): (Bool, Int64)`、
`prolongDeathIfAliveLocked(deathNanos, nowNanos): (Bool, Int64)`。这些方法 MUST NOT 取锁或读取时钟，
须由已持有 `p.lock` 的调用方调用，并在一次调用内完成判定（如有）、字段更新与死亡时间返回。

#### Scenario: overwriteLocked 更新与返回

- **WHEN** 在持锁状态下调用 `overwriteLocked(value, life, once, nowNanos)`
- **THEN** 返回 `(旧值, 新 deathNanos)`；`ref` 增加 2（`loadLocked` 与 `storeLocked` 各 +1），
  `lastUsed` 设为同一个 `nowNanos`（不读取第二次时钟），新值与 `life`/`once` 生效

#### Scenario: 存活 once/prolong 原子更新

- **WHEN** 在持锁状态下对存活条目调用 `onceIfAliveLocked` 或 `prolongIfAliveLocked`
- **THEN** 返回 `(true, deathNanosLocked())`；`ref++`、`lastUsed = nowNanos`，并按方法语义更新 `once_` /
  `maxLife_`；返回的死亡时间与同一状态的 `deathNanos` 一致

#### Scenario: 过期分支无副作用

- **WHEN** 在持锁状态下对已过期条目调用 `onceIfAliveLocked`、`prolongIfAliveLocked` 或
  `prolongDeathIfAliveLocked`
- **THEN** 返回 `(false, Int64.Max)` 且不改任何字段（包括 `ref`、`lastUsed`、`once_`、`maxLife_`、`deathNanos`）

#### Scenario: prolongDeathIfAliveLocked 保持现状顺序

- **WHEN** 在持锁状态下对存活条目调用 `prolongDeathIfAliveLocked(deathNanos, nowNanos)`
- **THEN** `ref++`、`lastUsed = nowNanos` 后按现有顺序执行 `setDeathNanosLocked(deathNanos)` 与
  `setOnceLocked(true)`，返回 `(true, deathNanos)`；`noteDeath` 仍登记入参

### Requirement: 过期条目不可复活

`once` / `prolong` 的判过期 MUST 与状态修改在同一 `p.lock` 内原子完成；在判过期时刻已经过期的条目
MUST 返回 `false` 且 MUST NOT 被 `once` / `prolong` 修改或续期（不可复活）。`set` 仍可覆盖已有键
（包括已过期但未清扫的条目）以重建内容，保持现有「重建请用 set」语义。

#### Scenario: 过期后并发 once/prolong 全部拒绝

- **WHEN** 条目寿命到期后（尚未被定时清扫），多线程并发调用 `once` 与两种 `prolong`
- **THEN** 所有调用均返回 `false`，条目仍按过期处理（`get`/`contains` 不返回它），其状态字段不被修改

#### Scenario: set 重建过期条目

- **WHEN** 过期条目仍留在表中，调用 `set(key, newValue)`
- **THEN** 条目被覆盖为新值与新寿命，后续 `get` 返回新值（`set` 的覆盖语义保持不变）

### Requirement: set 已有键的 ref 计数口径

`Priority` 的 `ref` 计数 MUST 保持现状可观察口径：

1. 新建条目（`HeapCache.set` 新键）初始 `ref == 1`；
2. `HeapCache.set` 命中已有键 MUST 使 `ref` 增加 **2**（对应现状 `p.load()` 与 `p.store()` 各 `incr` 一次），
   即使合并为单次锁内更新也不得改为 +1 或 +0；
3. 存活的 `once` / `prolong` MUST 使 `ref` 增加 1；过期拒绝的 `once` / `prolong` MUST 使 `ref` 不变；
4. `get` / `contains` 命中 MUST 使 `ref` 增加 1。

#### Scenario: set 已有键 ref +2

- **WHEN** 新建键（`ref == 1`）后对同一键再调用一次 `set`
- **THEN** 该条目的 `ref` 变为 3，`set` 返回旧值；再调用一次 `set` 后 `ref` 变为 5

#### Scenario: 并发操作 ref 精确累计

- **WHEN** 多线程对同一存活键并发执行 `get`、`set`、`once`、`prolong`，各自记录成功次数
- **THEN** 全部结束后 `ref` 精确等于初始值 + 各操作成功增量之和（`set` +2，其余成功 +1）

### Requirement: 并发正确性与回归测试

本变更 MUST 提供可重复执行的仓颉单元测试（放在 `f_cache` 包内），并保持既有用例不变：

1. 新增语义回归覆盖 `set` 已有键旧值/寿命/`once`/`ref +2`，`once` 与两个 `prolong` 重载存活/过期
   行为，以及过期拒绝无副作用；
2. 新增并发回归覆盖同键 `set` 旧值链唯一、过期条目并发 `once`/`prolong` 全部拒绝不复活、存活条目
   并发混合操作后 `ref` 精确累计；
3. 既有 `HeapCache_test.cj` 用例 MUST 不改且全部通过；测试访问器 MUST 包内可见，不得暴露为公开 API。

#### Scenario: 并发同键 set 旧值链

- **WHEN** 多个线程各以唯一 token 并发对同一键执行 `set(key, token)`
- **THEN** 所有调用的返回值中恰有一个初始旧值（首个写入前），其余为非重复的已写入 token；最终 `get` 返回未被作为旧值返回的那个 token；`size == 1`

#### Scenario: 语义回归覆盖四个热路径

- **WHEN** 运行新增 `HeapCache_entryLock_test.cj` 语义用例
- **THEN** `set` 已有键、`once`、`prolong(life, once!)`、`prolong(deathTime)` 的旧值/字段/`deathNanos`/
  过期无副作用断言全部通过

#### Scenario: 既有用例不变

- **WHEN** 运行 `f_cache` 既有测试
- **THEN** 既有 `HeapCache_test.cj` 用例源码不改且全部通过

### Requirement: HeapCache_bench 前后对比与验收

本变更 MUST 通过 `HeapCache_bench` 给出改造前后对比数据：

1. `benchSetSameKey` MUST 预热为已有键路径，并新增 `benchOnce`、`benchProlong`、`benchProlongDeath`
   测量 `once`、`prolong(life, once!)`、`prolong(deathTime)` 存活热路径；
2. 改造前后 MUST 在相同机器、构建与命令（`cd f_cache && cjpm bench`）下多次运行，记录中位数与运行环境到
   `design.md` §10；
3. 基准对比 MUST 覆盖 `set` 已有键、`once`、`prolong(life)`、`prolong(deathTime)` 四条路径的 ns/op 变化；
4. 验收以语义回归 + 静态锁/时钟计数 + 基准数据共同判定，MUST NOT 以耗时断言作为 CI 门禁。

#### Scenario: 基准记录完整

- **WHEN** 实施完成并运行改造前、改造后两轮 `HeapCache_bench`
- **THEN** `design.md` §10 同时包含基线数据、改造后数据、命令与四条热路径的对比结论

### Requirement: 公开 API 不变与范围约束

1. 本变更 MUST 仅修改 `f_cache` 模块内文件（`f_cache/src/**`、`f_cache/doc/**`）；MUST NOT 修改
   `f_cache` 之外的模块或文件；
2. `HeapCache`、`Priority`、`HeapCacheBuilder`、`WeakHeapCache` 的现有 `public` / `protected`
   签名与默认值 MUST 保持不变；新增辅助方法 MUST 为包内可见；
3. `f_cache/expected-api.txt` MUST 保持不变（公开导出面不变）。

#### Scenario: 契约检查

- **WHEN** 审查 `f_cache/src/Priority.cj`、`HeapCache.cj` 的 diff
- **THEN** 无新增或修改的 `public` / `protected` 符号，无 `f_cache` 之外的文件变更
