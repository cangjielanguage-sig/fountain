# Design

## Context

`f_hydra` 的 IVF-Flat 由 `IvfIndex`（`f_hydra/src/IvfIndex.cj`）维护配置、簇心、桶成员与反向指针，由
`FStoreVectorStore`（`f_hydra/src/FStoreVectorStore.cj`）对外提供 `upsert` / `searchDense*` / `buildIndex` /
`recover`。当前实现与本变更相关的现状：

- `upsert` 的派生写入顺序为 `... → postings → ready → writeFilterEntries → ivf.record`，且覆盖写不先清除旧
  `ready`（`FStoreVectorStore.cj:58-95`）。
- `searchDenseField` 在有 `filters` 时仍走 IVF 候选（`scoreIds` 与 `allowed` 求交），只有交集命中数
  `< limit` 才回退全量扫描（`:156-171`）。
- `IvfIndex.loadCentroids` 只把存在的簇心 append 成紧凑数组，`candidates` / `record` 直接把数组下标当桶号
  （`IvfIndex.cj:223-232`，`:171-205`，`:141-156`）。
- `IvfIndex.build` 以第一条向量维度为准、静默跳过维度不符的记录；`record` 维度不符直接 `return`
  （`IvfIndex.cj:94`，`:130-132`，`:144-146`）。
- 复核确认：维度不符的**查询**在 `candidates` 处因 `cfg.dim != query.size` 返回空候选，随后
  `searchDenseField` 回退全量扫描，不会直接丢召回；维度漂移的问题是「静默跳过」使索引与数据漂移不可观测，
  而不是立即错误召回。
- `FStoreVectorStore` 只依赖具体类 `Store`，没有可注入的 mock 接口；现有半成品测试用
  `rawPartial` 手工写 key 模拟（`FStoreVectorStore_test.cj:468`）。

目标是把这些问题收敛成可测试、可观测的契约（见 `specs/f-hydra/ivf-recall/spec.md`），不引入新参数或新索引算法。

## Goals / Non-Goals

**Goals:**

- `filters` 非空时检索结果与全量暴力过滤逐条一致（分数不同情况下），不依赖 IVF / `nprobe`。
- `ready` 成为写入序列的最后一个可见性开关：写入中断/覆盖写不会暴露半成品，`recover` 能清理全部残留。
- 簇心缺失/损坏时检索回退全量精确扫描，增量写入不写错桶。
- 混合维度构建 / 维度变化写入显式失败或使索引失效，不再静默跳过。
- 所有新增语义有确定性单元测试（含用内部写入前回调模拟崩溃点）；既有 53 条测试保持全绿。

**Non-Goals:**

- 不实现设计文档的自动索引策略（`n < 2万 → BruteForce`）、自适应 `nprobe` / 按候选数探测、簇心漂移自动重建。
- 不做 multi-assign、半径上界剪枝、多索引并集、更优 k-means 初始化等算法层改造（收益未实测，另立变更）。
- 不修并发写锁（同 id 并发 `upsert` 无互斥）、不修命名向量覆盖写 `v:f:` 遗留、不修 `ids`/`idsFiltered`
  的 O(n²) 排序；这些是已登记遗留项，与本次召回契约无关。
- 不改 `fhydra` JSON-RPC 层行为（`buildIndex` 抛出的 `IllegalArgumentException` 按 `f_jsonrpc` 现有异常处理走）。

## Decisions

### D1 写入顺序与覆盖写 `ready` 语义

**顺序（新）：**

1. 登记集合 `hc:{collection}`；
2. 若存在旧记录，先删除旧 `ready` 标记（在改动任何数据/派生键之前）；
3. 清理旧派生项：`deletePostings` / `deleteColbertParts` / `deleteFilterEntries`（保持现有范围）；
4. 写 payload、dense、命名 dense 与 `vf:` 名单、`saveTime`、sparse、colbert 分片、稀疏倒排；
5. 写过滤倒排（`writeFilterEntries`）；
6. 写 IVF 反向指针与桶成员（`ivf.record`）；
7. 触发写入前回调（仅包内可见的测试接缝，见下）；
8. **最后写 `ready`**。

**`IvfIndex.record` 内部顺序调整为反向指针在前、桶成员在后**（`reverseKey` → `bucketKey`）：
若在两步之间崩溃，`recover` → `purgeRecord` → `unrecord` 能按反向指针找到并删除对应桶项（或此时桶项
尚未写入，只删反向指针），不留下无法定位的残留桶成员。反过来（桶先、反向指针后）崩溃时桶项仍在桶前缀
下且没有反向指针，`unrecord` 找不到它；虽然检索因 `isReady` 为 false 不会返回它，但会留下垃圾项。

**覆盖写先删旧 `ready` 的语义**：写入新版本期间该 id 不可见（`get` 返回 `None`，所有检索跳过），
直到新版本全部派生项写完才重新就绪。替代方案是保留旧 `ready` 到最后一次性覆盖（并发读可看到新旧混合），
或双版本 key（改存储布局、跨版本不兼容），均不选。

**测试接缝**：`FStoreVectorStore.upsert` 委托给包内方法

```cangjie
internal func upsertStaged(collection: String, record: VectorRecord, beforeReady: () -> Unit): Unit
```

生产 `upsert` 传空闭包 `{=>}`；测试在回调里直接检查底层 `Store`（通过 `FStoreVectorStore(store)` 持有）
断言 `ready` 尚不存在、过滤倒排与 IVF 反向指针/桶成员已存在，或在回调里抛异常模拟「在 `ready` 之前崩溃」，
再调 `recover` 验证残留清理。替代方案「给 `Store` 抽接口 / 注入 mock」会动跨模块公共 API，不选。

**理由**：`FStoreVectorStore` 依赖具体 `Store` 且 `Store` 非 `open`，无法子类化观察写入序列；不引入接缝就
只能做静态代码检查或不确定的并发测试。回调是包内可见、无全局状态、每次调用局部闭包，不改变并发语义。

### D2 过滤查询精确打分

`searchDenseField` 开头仍计算 `allowed = allowedIds(collection, filters)`（`None` = 无过滤；
`Some(set)` = 满足过滤的 id 集合，白名单外字段返回空集合）：

- `allowed` 为 `Some` 时，**直接**对 `allowed` 中的每个 id 精确打分并 `finalize`，不进入 IVF 分支、不
  走 `bruteForceField`：
  - 跳过 `!isReady`；
  - 按键取向量：`field == 'dense'` 取 `denseKey`，命名向量取 `fieldKey(collection, field, id)`，键缺失跳过；
  - 复用一块 `Array<Float64>(query.dense.size)` + `VectorCodec.decodeDenseInto`，维数不等于查询维度的记录跳过
    （与暴力扫描的维度过滤一致）；
  - 打分用 `VectorMath.cosine`，结果交给 `finalize`（排序 + 截断 `limit`）。
- `allowed` 为 `None` 时保持现状：默认 `dense` 走 IVF 候选，候选命中数 `>= limit` 直接返回，否则回退全量
  扫描；命名向量直接全量扫描。

**为什么不在 IVF 候选上再过滤**：只要「候选 ∩ 过滤」仍 `>= limit` 就不回退全量，桶外符合过滤条件的
近邻必然漏召回；而按过滤倒排命中集打分是精确的，复杂度与 `|allowed|` 成正比，比全量扫描更省。
**代价**：过滤条件很宽（`allowed ≈ 全量`）时退化为 `O(n)` 点查（比 IVF 慢，比 `bruteForceField` 的前缀
扫略省，因为只查 allowed id）；这是召回优先的取舍，写入文档。

**替代方案**：保留 IVF 且把「过滤命中是否覆盖全部桶」纳入判断——不可判定（桶内记录是否满足过滤是数据相关
的，需枚举桶内记录，等价于扫全量）；不选。

### D3 簇心完整性校验

- `IvfIndex.loadCentroids(k)`：为 `0..k-1` 每个簇号都压入占位元素（缺失或 `decodeDense` 返回空时压
  `Array<Float64>()`），返回数组长度恒为 `k`，不再把紧凑下标当簇号。
- 新增 `private func centroidsValid(centroids: ArrayList<Array<Float64>>, cfg: IvfConfig): Bool`：
  长度等于 `cfg.clusters` 且每个簇心非空、长度等于 `cfg.dim`。
- `candidates`：先校验 `centroidsValid`，不通过直接返回空候选（触发上层回退全量扫描）；通过后才按真实簇号
  探测桶。
- `record`：校验不通过直接返回，不写反向指针/桶成员（避免按错位簇号写错桶）。
- `build` 内新算的簇心天然有效，不额外校验。

**替代方案**：`loadCentroids` 保留缺位并让 `nearest` 跳过缺位簇——当簇心缺失时索引仍“可用”但部分簇
不可达，检索召回会局部下降且无告警；不选，整体回退全量更安全。

### D4 维度漂移

- `IvfIndex.build(requested)`：在 `clear()` **之前**校验 `loadVectors()` 得到的全部向量维度一致（以第一条
  为准）；若存在不一致，抛 `IllegalArgumentException`（消息包含期望维度与不一致条数），**不改动**既有索引
  （不 clear、不写 cfg/簇心/桶）。空集合仍按现状 `clear()` 后返回 0。
- `IvfIndex.record`：若 `config()` 存在且 `cfg.dim != vector.size`，删除 IVF 配置 `m:ivf`（索引失效，
  `indexClusters` 归 0），不写反向指针/桶成员。旧簇心/桶/反向键残留不立即清理，下次 `buildIndex` 的
  `clear()` 扫描对应前缀清掉；残留键在配置失效期间不会被 `candidates`/`record` 读到。
- 失效后后续写入因 `config()` 为 `None` 不再挂桶；检索因子配置不存在直接全量扫描，覆盖所有维度可查记录。
- 若之后再 `buildIndex` 且数据仍混合维度 → 按上条抛异常，旧索引已失效（`indexClusters` 保持 0）。
- **替代方案**：拒绝维度不符的 `upsert`（抛异常）——破坏既有写入兼容且调用方难恢复；不选。保留旧索引继续
  服务同维度记录、只让新维度记录走全量——多维度共存语义复杂且索引与数据进一步漂移；不选。

**文档**：`f_hydra/README.md` / `README_en.md` 的「编码与语义 / IVF」段同步：过滤查询恒精确（过滤命中全集时
等价全量扫描）、两阶段写序（`ready` 最后）、簇心不完整回退全量、混合维度构建拒绝与维度变化使索引失效；
`FStoreVectorStore.cj` 相关注释同步（`buildIndex` 异常说明、`IvfIndex` 类注释）。

### D5 测试清单（与 tasks.md 对应）

| 用例（`FStoreVectorStore_test.cj`） | 验证点 | 在旧代码上的预期 |
|---|---|---|
| `testFilteredDenseSearchExactAcrossUnprobedBucket` | 过滤查询 + `nprobe=1`，精确第一名在未探测桶 → 仍排第一 | 失败（返回错桶） |
| `testFilteredNamedFieldSearchMatchesBruteForce` | 命名向量 + filters 结果与暴力一致 | 通过（回归护栏） |
| `testUpsertWritesIndexesBeforeReady` | 回调时 `ready` 不存在、过滤倒排与 IVF 反向指针已存在 | 编译失败（无接缝） |
| `testOverwriteClearsOldReadyBeforeNewReady` | 覆盖写回调时旧 `ready` 已清除、`get` 返回 `None` | 编译失败（无接缝） |
| `testCrashBeforeReadyIsRecovered` | 回调抛异常模拟中断 → `recover` 返回 ≥1，`get`/过滤/dense 均不可见，底层无 `fl:`/反指针/桶残留 | 编译失败（无接缝） |
| `testMissingCentroidFallsBackToExactScan` | 删掉簇心键后查询结果等于暴力基线；损坏状态下 upsert 不写反向指针 | 失败（错桶/写入错误簇） |
| `testMixedDimensionsBuildRejected` | 混合维度 `buildIndex` 抛 `IllegalArgumentException`，旧索引保持不变，`indexClusters` 仍为原值 | 失败（静默成功） |
| `testDimensionMismatchUpsertInvalidatesIndex` | 2 维索引后写入 3 维记录 → `indexClusters==0`，2 维/3 维查询均为精确结果 | 失败（仍为 2） |

## Risks / Trade-offs

- [过滤查询退化为按 `allowed` 点查] → 宽过滤/几乎无过滤时接近全量精确扫描，延迟上升；在 README 与设计文档
  明示「召回优先」，后续可另做过滤优先的桶剪枝优化。
- [覆盖写期间记录短暂不可见] → 对读方表现为旧值消失、新值未出现；比可见半成品（新旧混合）更安全；已在
  README 写序说明。并发同 id 写无锁问题保持现状（Non-Goal）。
- [维度漂移使整索引失效] → 可能让单条错维写入导致后续查询变慢（回退全量）；但结果精确、`indexClusters`
  立即反映，且恢复只需修正数据后 `buildIndex`。
- [混合维度 `buildIndex` 抛异常] → 依赖静默成功跳过旧数据的调用方会看到错误；这是预期的显式化，调用方应
  先清理或迁移数据。
- [内部测试接缝 `upsertStaged`] → 仅包内可见；若未来需要回调的其他用途可保持；生产 `upsert` 只多一次空闭包
  调用（无分配、无状态）。
- [旧版本遗留的「ready 但缺倒排/桶」数据] → 不自动修复；README 注明用 `rebuildFilterEntries` + `buildIndex`
  修复； `recover` 只清理未就绪记录（保持原契约）。

## Migration Plan

- 同维度存量数据无需迁移；重启后行为按新代码生效。
- 若怀疑旧版本曾崩溃留下「ready 但缺桶/缺倒排」的记录：调用 `rebuildFilterEntries(collection)` 与
  `buildIndex(collection, clusters: 0)` 重建。
- 回滚：本变更不改变存储 key 布局与数据格式，回退代码版本即可（已失效的 `m:ivf` 可能需要重新 `buildIndex`）。
- 部署顺序：单模块 `f_hydra` 编译产物发布，无跨模块联调依赖。

## Open Questions

无（范围与行为已在评审门禁确认；非目标项作为后续候选变更记录在 proposal）。
