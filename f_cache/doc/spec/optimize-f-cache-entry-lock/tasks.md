# 任务：`HeapCache` 条目状态更新热路径单锁原子化

> 分支：沿用当前 worktree 分支 `feature/f-cache-perf`（不新建分支，AGENTS.md §5）；每个任务完成后独立提交，
> 有单元测试后再提交。本变更只改 `f_cache`，不修改 `f_cache` 之外的模块，不改公开 API。
> 范围仅 P0-02：`Priority` 包内无锁 `*Locked` 辅助/原子方法与 `HeapCache` 的 `set` 已有键、`once`、
> `prolong(life, once!)`、`prolong(deathTime)` 四个热路径。
> 语义类测试在旧实现上应通过（作为等价性基线）；性能收益由 `HeapCache_bench` 前后对比量化。

## T1 基线：基准补齐与改造前测量

- [ ] 1.1 确认当前分支为 `feature/f-cache-perf`（沿用既有 worktree 分支，不新建分支），确认
      `cd f_cache && cjpm test` 基线全绿
- [ ] 1.2 修改 `f_cache/src/HeapCache_bench.cj`：
      - `HeapCacheBench.init` 预热 `setCache` 的 `'k'`，使 `benchSetSameKey` 全程走已有键分支
      - 新增 `benchOnce`（`onceCache` 预热 `'ck'`，每次 `once('ck')`）
      - 新增 `benchProlong`（`prolongCache` 预热 `'pk'`，每次 `prolong('pk', Duration.second * 60)`）
      - 新增 `benchProlongDeath`（`prolongDeathCache` 预热 `'dk'`，使用
        `deathTime = DateTime.now() + Duration.second * 60`，每次 `prolong('dk', deathTime)`）
      - 所有缓存参数 `maxLife = 60s`、`checkDuration = 1s`，避免基准期间自然过期
- [ ] 1.3 在**未改生产实现**时运行 `cd f_cache && cjpm bench` 至少 3 次，
      记录环境、构建参数与各基准中位数到 `design.md` §10.1（改造前基线）

## T2 测试：语义与并发回归（Red/Characterization）

新增 `f_cache/src/HeapCache_entryLock_test.cj`（包 `fountain::f_cache`）。
如为读取内部状态需要测试访问器，可先添加包内只读访问器（不改行为、不进公开 API）：
- `Priority.refLocked(): Int64`（调用方持锁）
- `HeapCache.priorityForTest(key: String): Option<Priority<V>>`（内部 `store.get`，不改 `ref`）

- [ ] 2.1 `testSetExistingRefCountIsPlusTwo`：新键 `ref == 1`；同键 `set` 一次后 `ref == 3`、返回旧值；
      再一次后 `ref == 5`
- [ ] 2.2 `testSetExistingReturnsOldAndAppliesLifeAndOnce`：`set` 返回旧值、新值可见、
      `life` 到期判定与 `once: true` 生效（`checkDuration` 放大，避免清扫干扰）
- [ ] 2.3 `testOnceExpiredRejectsWithoutMutation`：过期（未清扫）条目 `once` 返回 `false`，
      `ref`/`lastUsedNanos`/`deathNanos` 及 `once` 状态不变
- [ ] 2.4 `testProlongExpiredRejectsWithoutMutation`：过期条目两个 `prolong` 重载均返回 `false`，
      字段不变、`contains/get` 仍为过期
- [ ] 2.5 `testOnceAliveUpdatesFieldsAndRef`：存活条目 `once` 返回 `true`、`ref +1`、
      `once` 生效、`deathNanos` 切到 `birth + maxLife`、`lastUsed` 推进
- [ ] 2.6 `testProlongAliveUpdatesFieldsAndRef`：存活条目两重载返回 `true`、`ref +1`、
      新 `maxLife`/`once`/`deathNanos` 生效
- [ ] 2.7 `testConcurrentOverwriteSameKeyChain`：4 线程 × 200 唯一 token 并发同键 `set`；
      旧值中恰有 1 个 `None`，其余非 `None` 互不重复且覆盖除最终值外全部 token；
      最终 `get` 等于最终值、`size == 1`、`ref == 1 + 2*(N-1)`
- [ ] 2.8 `testConcurrentExpiredOnceProlongNeverRevive`：过期条目并发 `once`/两种 `prolong`
      全部 `false`、无字段修改、不复活；随后 `set` 可重建
- [ ] 2.9 `testConcurrentAliveMixedOperationsRefAccounting`：存活条目上并发
      `get`/`set`/`once`/`prolong`，汇总成功次数后断言
      `ref == 1 + 2*set成功数 + get成功数 + once成功数 + prolong成功数`，`size == 1`
- [ ] 2.10 运行 `cd f_cache && cjpm test --filter '*EntryLock*'`（或按框架过滤方式），确认新用例在旧实现上
      作为语义基线通过；若失败先修正用例/基线理解

## T3 实现 Priority 包内无锁辅助与原子方法

- [ ] 3.1 `Priority.cj` 增加包内可见（无 `public`/`protected`）无锁辅助：
      `incrLocked(nowNanos)`、`loadLocked(nowNanos)`、`storeLocked(value, nowNanos)`、
      `setMaxLifeLocked(life)`、`setOnceLocked(once)`、`setDeathNanosLocked(deathNanos)`、
      `deathNanosLocked()`（现有私有实现改包内可见）、`isAliveLocked(nowNanos)`、私有 `baseLocked()`
- [ ] 3.2 增加原子方法：
      `overwriteLocked(value, life, once, nowNanos): (V, Int64)`（`ref +2`：`loadLocked` + `storeLocked` 各 +1）；
      `onceIfAliveLocked(nowNanos): (Bool, Int64)`；
      `prolongIfAliveLocked(life, once, nowNanos): (Bool, Int64)`；
      `prolongDeathIfAliveLocked(deathNanos, nowNanos): (Bool, Int64)`（保持现有字段顺序与返回入参）
- [ ] 3.3 核对 `*Locked` 与原子方法体内无 `synchronized`/`DateTime.now()`；`isAliveLocked` 使用
      `nowNanos < deathNanosLocked()`；过期分支不修改任何字段
- [ ] 3.4 核对 `Priority` 现有 `public`/`protected` 成员签名与语义未变；
      不在新热路径中调用加锁的 `maxLife`/`once`/`deathNanos` 属性
- [ ] 3.5 增加包内只读 `refLocked()`（如 T2 未提前添加）

## T4 实现 HeapCache 单锁单时钟

- [ ] 4.1 `HeapCache.set` 已有键：单次 `synchronized(p.lock)` 内取一次 `nowNanos`，
      调用 `p.overwriteLocked(...)`；锁外 `store.noteDeath(key, dn)`；返回旧值
- [ ] 4.2 `HeapCache.once`：删除外层 `expired` 判断；单次 `synchronized(p.lock)` + 单次时钟，
      调用 `p.onceIfAliveLocked(nowNanos)`；仅 `ok` 时锁外 `noteDeath`；过期返回 `false`
- [ ] 4.3 `HeapCache.prolong(life, once!)` 与 `prolong(deathTime)`：同上单锁单时钟调用对应原子方法；
      过期返回 `false` 无副作用；删除私有 `expired` / `onceLocked` / `prolongLocked` / `prolongDeathAtLocked` 旧实现
- [ ] 4.4 检查锁顺序：`noteDeath` 在 `p.lock` 外；`p.lock` 内不获取段锁；段锁 → `p.lock` 与清扫路径一致
- [ ] 4.5 核对无新增/修改 `public`/`protected` 符号；`expected-api.txt` 不变

## T5 测试全量运行与修复

- [ ] 5.1 运行 `cd f_cache && cjpm test` 全绿；既有 `HeapCache_test.cj` 用例源码不改
- [ ] 5.2 多次重复运行新增并发用例，确认稳定；发现新问题补新用例并修复
- [ ] 5.3 运行 `cd f_cache && cjpm build`，确认不新增 WARNING
- [ ] 5.4 静态审查：
      - `Priority.cj` 新增 `*Locked`/原子方法无 `synchronized` 与 `DateTime.now`
      - `HeapCache.cj` `set` 已有键、`once`、两个 `prolong` 各仅 1 次 `synchronized(p.lock)` 与
        1 次 `DateTime.now()`；`expired` 已无引用；`noteDeath` 在 `p.lock` 外调用

## T6 改造后基准与实测记录

- [ ] 6.1 在相同环境/构建/命令下运行改造后 `cd f_cache && cjpm bench` 至少 3 次，
      记录中位数到 `design.md` §10.2
- [ ] 6.2 填写 `design.md` §10.3「前后对比与结论」：覆盖 `set` 已有键、`once`、`prolong(life, once!)`、
      `prolong(deathTime)` 四条热路径的 ns/op 变化、样本离散度与结构改动说明
- [ ] 6.3 确认未添加耗时断言门禁，默认 `cjpm bench` / `cjpm test` 不受环境波动影响

## T7 文档同步与提交

- [ ] 7.1 确认 `f_cache/doc/spec/optimize-f-cache-entry-lock/` 四件套
      （`proposal.md`、`specs/f-cache-entry-update/spec.md`、`design.md`、`tasks.md` 及 `.openspec.yaml`）
      完整，且与 `openspec/changes/optimize-f-cache-entry-lock/` 逐文件字节一致
      （`diff -ru` 无输出）
- [ ] 7.2 `git diff --stat` 确认只涉及 `f_cache` 模块与两份文档目录，无 `f_cache` 之外模块变更
- [ ] 7.3 按「基准补齐 + 基线记录」「测试 + 实现」「改造后基准 + 实测记录 + 文档同步」
      分次提交（均在有单元测试之后）；提交信息说明语义不变、ref 口径与单锁单时钟改动
