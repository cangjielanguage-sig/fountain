# Design

## 0. 目标与约束

- 目标：降低 `f_pool` `get`/`giveBack` 热路径单次延迟与分配，同时改善批量借还（10/100 对象）与多线程争用表现；不破坏既有语义。
- 背景数据（2026-12-29 上一轮 `-O2` 探针，`Pool<Box<Int64>>`，`ns/op`，3 轮中位数）：原实现五场景约 `4,208–4,280 ns/op`；`ThreadLocalRef` 链候选单对象 `3,269`（快 23.5%），但 10 个顺序/随机 `10,899/10,921`、100 个顺序/随机 `17,519/13,418`（慢 2.5×–4.1×）。原因：每条 `giveBack` 全链 `refEq` 遍历 + 删除 O(N²)。
- 约束：公开 API 签名不变（新增批量/缓存 API 除外，需单独评审）；`POOL-1` 借出期终结器语义、多键隔离、`clear/check` 回调、`close/remove` 记账、`maxWaiting` 丢唤醒协议均必须保持。
- 流程：每项优化独立候选 + 同一 `-O2` 探针 A/B；任一必测场景退化或回归失败即回滚该候选。性能门禁探针临时放在 `.autocode/perf/`（不入库，按 `skills/fountain-performance-test`）。
- TDD：行为/新增 API 先写失败用例再实现；纯内部优化先固定回归用例，再做改动；最终融合环境全量 `f_pool` 回归（`BUILD_OK`/`TEST_OK`）。

## 第 0 步：前置剖析（所有优化之前）

基线 `4.2 µs/op` 偏高，需先拆分定位：

- 探针分别测 get-only / giveBack-only，以及 `checkOnBorrowing/Returning` 开/关、单键/多键、单线程/8 线程。
- 记录每 op 分配量（`getAllocatedHeapSize` 或等价观测）、GC 次数、锁等待/CPU 时间；必要时用采样/分段计时确认 `Mutex`、`ValueNode/Ref/闭包` 分配、GC、`PoolDiagnostics`/`SyncDeque` 自检各自占比。
- 产出：热点占比结论写入 `docs/perf/<日期>/f_pool.md`，确定 6 条建议的实施优先级与是否拆分子变更；若发现探针环境噪声主导则先校正测量口径。

## 6 条优化建议（按评审与实测排序执行）

### 建议 1：队列换环形缓冲（Fifo/Lifo）
- 现状：`SyncDeque.append/prepend` 每次 `insertPrev/insertNext` 分配 `ValueNode`，锁内做链表指针操作；每次 get 摘链节点。
- 方案：为 `Mode.Fifo` / `Mode.Lifo` 提供预分配 `Array<?Node/Ref>` 环形阵列实现（或固定容量分段 ring），入队/出队只改 head/tail 下标并复用 slot；保留 `Deque<T>` 接口供 `BasePool` 使用。`WeakFifo/WeakLifo` 维持原实现。
- 需保持：`s ≡ nodes + out` 计数不变量、`audit/selfCheck/WEDGE-HEAL` 语义、`check()` 巡检与 `remove()` 中途校验；容量动态增长或按 maxSize 预分配到可控上限（`Int64.Max` 不得 OOM，沿用 `ArrayBlockingQueue` 的容量限制思路）。
- 风险：巡检线程并发 check 与 remove 的节点状态机需重写验证；通过现有 `SyncDeque_test` / `KeyPool_test` / 并发测试覆盖。
- 验收：`-O2` 探针五场景不慢于基线，优先看单对象与 10/100 批量；分配计数明显下降。

### 建议 2：单键池热路径特化
- 现状：`Pool<V>` → `KeyPool<Unit,V>` → 运行期选 `UnitKeyPool`；每 op 经 `IKeyPool` 虚分派，`UnitKeyPool.get/giveBack` 每次新建 `keyedChecker/keyedDestroier` 闭包；`KeyPool` 的 `checkOnBorrowFn/checkOnReturnFn` 已缓存但仍经 `keyedCheck` 间接层。
- 方案：在 `KeyPool` 构造期按 `K is Unit` 选专用热路径（直接持有 `BasePool<Ref<V>>` 引用），或为 `Pool<V>` 提供不经 `IKeyPool` 的专用私有方法；检查开关全关时提供最小分支路径（只做取 Ref/回池/唤醒），开关开启时保留回调语义。
- 需保持：`checkOnBorrowing/checkOnReturning/clearOnReturning/checker` 调用次数与异常行为、`UnknownKeyException`、`remove/close` 行为。
- 风险：低；避免重复逻辑导致 MainTain 双实现，可抽公共 helper + 单元测试覆盖开/关组合。
- 验收：五场景不慢于基线，get-only/giveBack-only 延迟显著下降。

### 建议 3：去掉每次归还的 `Ref` + 销毁闭包分配
- 现状：`KeyPool.giveBack` 每次调用 `ref(key, object)` 新建 `Ref`（内含 `pooledTime_`、闭包 destroy 捕获 key/object），并构造 `keyedChecker/keyedDestroier`；`get` 用 `take()` 清值。
- 方案：
  1. 按 key 缓存销毁闭包（`Unit` 池全局一个，多键池按 key 缓存闭包对象；或把 destroy 目标从闭包改成 `KeyPool` + `keyTag` 字段由 `Ref` 持引用），消除每 op 闭包分配；
  2. 评估让 `Ref` 自身更轻：`MonoTime` 只在需要 idleTimeout 时读取（`idleTimeout <= Zero` 跳过时间戳），或把值与 `Ref` 分离并用安全复用（仅在确认不触发 POOL-1 终结器提前销毁前提下；优先保持 `take()` 语义，不冒险复用）；
  3. 若引入所有权校验/线程本地缓存，采用 O(1) 直接索引或单槽位 O(1)，禁止整链扫描（上一轮教训）。
- 风险：中；`Ref` 生命周期与终结器语义易回归，需专门用例（借出期 GC、显式销毁/关停后 GC、归还校验失败销毁）。

### 建议 4：削减热路径记账与原子操作
- 现状：每次 giveBack 调 `wakeWaiters()`（无条件 `available.fetchAdd(1)`）；每次 get/append 有 `lastOp.store`、`opCount.fetchAdd`、`s/nodes/out` 原子加减、`PoolDiagnostics.onItemBorrowed/Returned/Added` 原子计数等。
- 方案：
  - `available` 纪元：在保证不丢唤醒前提下减少更新（例如先检查 `waiters.load()==0` 时用轻量判断/仍保留必要的安全协议，需形式化论证并与并发测试验证）；
  - 将仅在 `head.globalLock` 内维护的 `s/nodes/out` 改为锁内普通字段（保留对外可见的快照 load 原子或读锁/无锁快照），减少同一缓存行原子争用；
  - `selfCheck` 计数降低频率或仅在采样/诊断开启时增加；`PoolDiagnostics` 逐 op 计数改为批量/采样（诊断测试断言按需保留 hook）；
  - 保持 `audit()` 自愈与退出报告所需统计。
- 风险：中高；并发正确性（丢唤醒、记账脱钩误报）需保留原并发/生命周期/审计测试并补压力用例。
- 验收：单线程与 8 线程争用场景吞吐不降且优于基线，诊断与审计用例全绿。

### 建议 5：批量接口 / 通用线程本地缓存
- 5a 批量 API：新增 `getMany(n: Int64, timeout: Duration)`（返回实际获取项，至少 1 个或按契约返回空）与 `giveBackMany(values)`（或 `Array<V>`），一次获取共享队列锁内处理最多 n 个对象；归还批量走一次锁内入队，仍逐个执行 `clear`/checker 校验与计入诊断。失败语义按 spec：外来对象拒绝不影响其余对象记账。
- 5b 通用本地缓存：把 `BytesListOutputStream` 的 `LocalBufferCache` 范式下沉为可选配置（如 `Pool`/`ArrayPool` 的 `localCacheSize`，默认 0 或保持现有默认）；有界容量（如 1~2），满则回共享池；跨线程归还安全（每线程 cache 用 Mutex/线程本地容器）；`close()`/缓存回收时把本地项归还共享池或销毁；有界池场景需解决其他线程饥饿（溢出入共享池/池空时允许偷取或禁用本地缓存）。
- 风险：中；`maxSize` 有界池、`close()` 销毁计数、`size`/`checkSize` 记账需新增用例覆盖；公开 API 需评审签名与默认值。
- 验收：批量 10/100 场景显著优于基线；有界池并发用例（8 线程、容量 4）无饥饿/无重复交付；close/回收销毁计数正确。

### 建议 6：并发分片 / 无锁队列
- 方案：在前 1–5 项完成、单线程固定开销下降后评估：
  - 按线程/键分片多个队列（每分片独立锁/无锁结构），降低多线程锁竞争；
  - 或 LIFO 用 Treiber 栈、FIFO 用 MPSC 环形队列（需处理 ABA、内存回收与巡检/审计一致性）。
- 前置：增加多线程 `-O2` 争用探针（如 8 线程 borrow/release）作为门禁附加场景；单线程 FIFO/LIFO 顺序语义不变。
- 风险：高；实现与验证成本大，收益依赖真实热点；若前几项已满足目标可仅保留为后续提案。

## 验证与门禁

- 每项候选：`git checkout` 可独立回滚；改动前写/跑对应失败测试（TDD）；改动后跑 `f_pool` 全量回归（融合环境 `fusion_build.sh`）+ `-O2` 五场景探针；记录逐轮中位数与倍数到 `docs/perf/<日期>/f_pool.md`。
- 门禁规则沿用上一轮：任一必测场景中位数慢于基线即回滚该优化；全绿且不慢于基线才保留。
- 公开 API 变更（批量/缓存）同步 `f_pool/README.md` 与 `README_en.md` 并补充 doc；变更产物同步 `f_pool/doc/spec/f-pool-perf-optimization/`。


## 实际实施结果（2026-12-29）

- 实施：建议 1（预分配环形缓冲 `RingDeque` 替代 Fifo/Lifo 的链表队列；`SyncDeque` 保留给 Weak 池与队列自测，并做节点回收/锁内计数优化）、建议 2（`Pool<V>`/单键池直通 `BasePool` 无校验热路径，缓存校验/销毁方法值，消除每 op 闭包与接口分派）、建议 3（缓存单键销毁闭包；`Ref` 空闲时间惰性初始化、巡检关闭时跳过时钟读取；尝试线程本地空 Ref 复用因 `ThreadLocal` 开销更慢已回退）、建议 4（`RingDeque` 热路径移除链表自检/原子字段；`SyncDeque` 的 `nodes/out` 改为锁内普通字段并去掉取项嵌套锁）、建议 5 的批量 API（`Pool/KeyPool.getMany`、`giveBackMany`，无校验路径一次锁内批量取还）。
- 未实施/留后续：通用线程本地缓存未下沉到 `Pool`（已有 `BytesListOutputStream` 的 `LocalBufferCache`，通用化需处理有界池饥饿与 close/回收语义，风险高，留独立变更）；建议 6 的分片/无锁队列未实施（`RingDeque` 单锁已使 8 线程争用场景约 2.27× 提升，进一步分片收益/风险不划算，留后续按需）。
- 性能（-O2，同一时间窗口基线 vs 最终候选，3 轮中位数，ns/op）：单对象 7,533→3,473（2.17×）；10 个顺序 7,648→3,462（2.21×）；10 个随机 7,591→3,859（1.97×）；100 个顺序 7,568→3,785（2.00×）；100 个随机 7,558→3,875（1.95×）；8 线程争用 12,221→5,381（2.27×）；批量 `getMany/giveBackMany` 10/100 个约 2.49/2.44 µs/op（同窗口基线约 7.5 µs/op，约 3×）。宿主机有其他构建任务时绝对耗时会整体漂移，同窗口对比倍数稳定约 2×。
- 回归：融合环境 `fusion_build.sh` 对 `f_pool` 全量构建与测试通过（77/77），含新增 `PerfOptimizationTest` 5 个用例；`README.md` / `README_en.md` 已同步批量 API。
