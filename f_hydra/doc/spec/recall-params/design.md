# Design

## Context

`f_hydra` 当前的可调项只有 `VectorQuery.nprobe`（默认 8，`<=0` 回退）与 `buildIndex(collection, clusters!)`；k-means
轮数固定为 `IvfIndex.MAX_ITERATIONS=10`，没有比例探测、目标候选数、精确模式或自动重建。fhydra 的
`SearchParam` 只有 `nprobe`（默认 0 哨兵），`BuildIndexParam` 只有 `clusters`；默认值分别散落在两层。
本轮按用户确认：新增/调整的参数在 fhydra 请求中沿用 camelCase，`rebuildGrowthRatio` 采用「`buildIndex` 设策略
并持久化 + `upsert` 触发自动重建」。

## Goals / Non-Goals

**Goals:**

- 6 个调优参数默认值集中在 `f_hydra` 的 `VectorTuning`；fhydra 请求字段默认值直接引用它。
- `hydra.searchDense` 支持 `nprobe` / `nprobeRatio` / `exact` / `probeTargetCandidates`；
  `hydra.buildIndex` 支持 `clusters` / `kmeansIterations` / `rebuildGrowthRatio`。
- 保持既有调用与既有数据兼容：旧 `nprobe<=0` 回退 8；默认关闭的新特性不改变旧结果；存储只新增策略 meta 键。
- 自动重建策略：构建后新增记录达到阈值时，在写入完成 `ready` 后自动重建，保证新记录能进入 IVF 桶且簇心
  不因长期增量写入漂移。

**Non-Goals:**

- 不做请求级 `rebuildGrowthRatio` 的惰性查询重建（按约定只用 `buildIndex` 设策略 + `upsert` 触发）。
- 不做并发写锁、跨进程策略协调、异步/后台重建队列；自动重建同步执行，失败不阻断写入。
- 不实现 `hydra_nprobe` 等环境变量；本变更只把它们作为 fhydra 请求参数暴露。
- 不改既有过滤精确路径、簇心完整性回退、维度漂移、写序契约。

## Decisions

### D1 默认值单源 `VectorTuning`

新增 `f_hydra/src/VectorTuning.cj`，`public class VectorTuning`（私有构造，与 `VectorMath` 同形）：

```cangjie
public static let DEFAULT_NPROBE: Int64 = 8
public static let DEFAULT_NPROBE_RATIO: Float64 = 0.0
public static let DEFAULT_EXACT: Bool = false
public static let DEFAULT_KMEANS_ITERATIONS: Int64 = 10
public static let DEFAULT_PROBE_TARGET_CANDIDATES: Int64 = 0
public static let DEFAULT_REBUILD_GROWTH_RATIO: Float64 = 0.0
```

- `IvfIndex` 删除私有 `DEFAULT_NPROBE` / `MAX_ITERATIONS`，默认参数与回退值引用 `VectorTuning`。
- fhydra 的 `SearchParam` / `BuildIndexParam` 字段初始化直接引用 `VectorTuning.*`（若宏/编译器不接受
  静态常量作字段默认值，则字面量同值并由 `HydraParams_test` 断言相等）。
- `nprobe`：`VectorQuery` 与 `SearchParam` 的默认值从哨兵 `0` 改为 `DEFAULT_NPROBE`（8）；`<=0` 仍按 8 处理，
  以兼容旧调用。
  替代方案「保留 0 哨兵、文档声明默认 8」会造成 fhydra 字段默认值不等于 f_hydra 常量，不选。

### D2 探测范围：`nprobeRatio`、`probeTargetCandidates`

`VectorQuery` 新增：
- `public let nprobeRatio: Float64`（init 命名参数 `nprobeRatio!: Float64 = VectorTuning.DEFAULT_NPROBE_RATIO`）；
- `public let probeTargetCandidates: Int64`（init 参数默认 `DEFAULT_PROBE_TARGET_CANDIDATES`）。

`IvfIndex.candidates(query, nprobe!, nprobeRatio!, probeTargetCandidates!)` 解析：

1. 基础探测数 `probes`：
   - `nprobeRatio > 0.0`：`nprobeRatio >= 1.0 → cfg.clusters`；否则 `p = ceil(cfg.clusters × nprobeRatio)`，
     约束 `1 <= p <= cfg.clusters`；**覆盖** `nprobe`；
   - 否则 `nprobe > 0` 取 `min(nprobe, cfg.clusters)`；`<= 0` 取 `min(DEFAULT_NPROBE, cfg.clusters)`。
   覆盖顺序的理由：`nprobe` 默认值恒为 8，若「`nprobe` 优先」则客户端只传 `nprobeRatio` 时永远被默认 8
   压住；因此 `nprobeRatio > 0` 优先，并在 README/JSON-RPC 文档注明「不要同时依赖两者，同时传以 ratio 为准」。
   NaN / 负值按 `<= 0` 视为关闭（`NaN > 0` 为 false）。
2. 桶探测循环按 `scored`（簇心余弦降序）遍历到 `scored.size` 为止，维护 `probed`：
   - 继续条件：`probed < probes`，或 `probeTargetCandidates > 0 && ids.size < probeTargetCandidates`；
   - 每探完一个桶 `probed++`；候选为按 `seen` 去重后的 id 数。
   - 即目标候选数只**追加**探测，不会少于基础 `probes`；目标超过全量时等价探完全部簇。
3. `FStoreVectorStore.searchDenseField` 将 `query` 的三个新字段原样传给 `IvfIndex.candidates`；仅
   `field == 'dense'` 且无 `filters` 且 `exact == false` 时走 IVF 路径。

### D3 `exact` 精确模式

- `VectorQuery` 新增 `public let exact: Bool`（默认 `DEFAULT_EXACT=false`）。
- `searchDenseField`：过滤 `filters` 非空已走 `scoreAllowed`（精确）；之后若 `query.exact` 为 true，
  `return finalize(bruteForceField(query, None, field), query.limit)`，跳过 IVF；命名向量本来走
  `bruteForceField`，保持原样。
- 若 `exact=true` 且 IVF 索引损坏/未建/簇心异常，结果与无索引完全相同；不读写索引状态。
- fhydra `SearchParam.exact` 透传。

### D4 `kmeansIterations`

- `IvfIndex.build(requested: Int64, iterations!: Int64 = VectorTuning.DEFAULT_KMEANS_ITERATIONS, growthRatio!: Float64 = VectorTuning.DEFAULT_REBUILD_GROWTH_RATIO)`；
  `rounds = if (iterations > 0) iterations else VectorTuning.DEFAULT_KMEANS_ITERATIONS`；循环 `0..rounds`。
- `FStoreVectorStore` 增加显式 4 参重载：
  `buildIndex(collection: String, clusters!: Int64, kmeansIterations!: Int64, rebuildGrowthRatio!: Float64): Int64`；
  现有 2 参重载委托 `kmeansIterations: DEFAULT_KMEANS_ITERATIONS, rebuildGrowthRatio: DEFAULT_REBUILD_GROWTH_RATIO`，
  1 参重载继续委托 2 参。`VectorStore` 接口增加同一 4 参重载（不替换旧签名，避免默认参数在接口/实现上的
  兼容风险与调用方改签名）。
- fhydra `BuildIndexParam.kmeansIterations` 默认 `DEFAULT_KMEANS_ITERATIONS`，`HydraRpc.buildIndex` 调 4 参重载。

### D5 `rebuildGrowthRatio`：策略持久化 + 写入触发

**策略键**（位于 `h:{collection}:` 下，`purgeExpired` 按集合前缀一并删除；`clear()` 不动它们，由策略方法管理）：

| key | 内容 |
|---|---|
| `h:{c}:m:ivfGrowth` | 比例文本（`Float64.toString()`），存在即启用；`<=0` 时删除 |
| `h:{c}:m:ivfBuiltN` | 最近一次构建索引的记录数（`loadVectors` 条数，>0） |
| `h:{c}:m:ivfAdded` | 构建后新增记录计数，构建时置 `"0"` |
| `h:{c}:m:ivfIter` | 归一化后的 k-means 轮数（自动重建沿用） |

**构建（`IvfIndex.build`）**：
- 混合维度等校验仍在 `clear()` 前抛错（策略、旧索引均不变）；
- 空集合：`clear()` + 删除全部策略键，返回 0；
- 成功构建（`n > 0`）：写 cfg/簇心/桶/反向指针后：
  - `growthRatio > 0`：写 `ivfGrowth`、`ivfBuiltN = n`、`ivfAdded = 0`、`ivfIter = rounds`；
  - 否则删除全部策略键（显式重建传 0 即关闭旧策略）。

**新记录计数**：
- `upsertStaged` 开头在改写前判定 `wasPresent = store.contains(payloadKey(collection, record.id).toArray())`
  （payload 存在即视为覆盖写，包括不完整残留）；
- `ready` 写入之后若 `!wasPresent` 调用 `ivf(collection).noteNewRecord()`。

**触发（`IvfIndex.noteNewRecord()`）**：
- 仅当 `config()` 存在且 `ivfGrowth` 存在且比例 `> 0`、`ivfBuiltN > 0` 时：
  - `added = 读取 ivfAdded + 1` 写回；
  - 当 `Float64(added) >= Float64(builtN) * ratio`：以 `clusters = cfg.clusters`、`iterations = 读取 ivfIter`、
    `growthRatio = ratio` 调用 `build`（重建后基线=最新记录数、added=0、比例与轮数保留）；
  - 重建抛异常（例如底层数据混入异维度）：捕获并删除策略键（关闭自动重建），保留原索引（`build` 在
    `clear()` 前校验，失败不会破坏旧索引），不向 `upsert` 抛错。
- 维度不符使索引失效时（`record` 删除 `cfgKey` 的同一分支）同时删除策略键；重建前 `config()` 为 `None`，不触发。
- 覆盖写不计数；删除不回退 `added`（语义为「构建后的新增写入量」，文档明示）。

**测试可观测性**：策略键可通过 `Store` 直接读（测试与既有 raw 键断言同风格）；重建由记录数阈值确定，
不需要时钟或后台线程。

### D6 fhydra 请求参数与透传

- `HydraParams.SearchParam`：`nprobe` 默认 `VectorTuning.DEFAULT_NPROBE`；新增
  `nprobeRatio: Float64 = VectorTuning.DEFAULT_NPROBE_RATIO`、`exact: Bool = VectorTuning.DEFAULT_EXACT`、
  `probeTargetCandidates: Int64 = VectorTuning.DEFAULT_PROBE_TARGET_CANDIDATES`。字段均有 `@DataAssist[fields props]`
  自动属性与 JSON 映射（已有 `Float64`/`Bool` 结果 DTO 先例，参数侧同样按字段类型解析）。
- `HydraParams.BuildIndexParam`：新增 `kmeansIterations: Int64 = VectorTuning.DEFAULT_KMEANS_ITERATIONS`、
  `rebuildGrowthRatio: Float64 = VectorTuning.DEFAULT_REBUILD_GROWTH_RATIO`。
- `HydraRpc.searchDense` 把字段全部传入 `VectorQuery(...)`；`HydraRpc.buildIndex` 调
  `store.buildIndex(param.collection, clusters: param.clusters, kmeansIterations: param.kmeansIterations, rebuildGrowthRatio: param.rebuildGrowthRatio)`。
- `hydra.buildIndex` RPC 现有 `clusters=0` 自动 √n 语义不变；`kmeansIterations<=0` 由 f_hydra 归一为默认 10
  （不额外抛 BAD_PARAMS）；`rebuildGrowthRatio<=0` 关闭。
- 文档：`fhydra/doc/fhydra-jsonrpc-api.md` 方法表与说明追加字段/默认值/优先级；`f_hydra/README.md` 与
  `README_en.md` 的 IVF 段补参数表与自动重建语义（中英同步）。

### D7 测试计划（Red→Green）

骨架阶段（行为不变，仅加常量/字段/重载/透传签名）先让新增用例可编译；所有行为用例必须先以断言不满足失败：

| 用例（位置） | Red 断言点 | 验证 |
|---|---|---|
| `testNprobeRatioResolution`（`FStoreVectorStore_test.cj`） | `nprobeRatio=0.5`（k=2→1 簇）应等价 `nprobe=1`；`nprobe=1,nprobeRatio=1.0` 应探全部簇返回 `b9`；骨架忽略 ratio 时两断言均失败 | ratio 覆盖/取整/上限 |
| `testProbeTargetCandidatesExtendsBuckets` | `nprobe=1, target=20` 应探完两簇命中 `b9`；忽略 target 时失败 | 目标扩展探测 |
| `testExactSearchBypassesIvf` | 建索引后 `nprobe=1, exact=true` 返回 `b9`；忽略 exact 时失败 | 精确模式 |
| `testKmeansIterationsEffectiveAndFallback` | 同集合 `iterations=1` 与默认 10 的簇心字节应有差异（参数被忽略时相等→失败）；`iterations=0` 与默认 10 字节一致 | 轮数生效与回退 |
| `testGrowthPolicyPersistsAndTriggersRebuild` | `buildIndex(rebuildGrowthRatio: 0.5)` 后策略键存在；新增 1 条达阈值后 `m:ivfBuiltN=3`、`m:ivfAdded=0`、比例保留；骨架不写策略键→失败 | 持久化/触发/刷新 |
| `testGrowthPolicyBelowThresholdAndOverwrite` | builtN=3 新增 1 条不重建（builtN=3, added=1）；覆盖写不改 added | 阈值/覆盖写 |
| `testGrowthPolicyDisabledAndInvalidated` | 重建 ratio=0 或维度失效后策略键不存在，后续写入不触发 | 关闭/失效清理 |
| `testGrowthPolicyRebuildFailureKeepsIndexAndDisables` | 策略生效后向底层注入异维度 dense 键，再写入触发重建：build 抛错被捕获，写入成功、旧策略键清除、原索引仍可查询 | 失败降级 |
| `HydraParams_test`（`fhydra/src/HydraParams_test.cj`） | 默认值等于 `VectorTuning` 常量；`DataObject`/JSON 填充新字段后值正确；当前无字段/错误默认时断言失败 | fhydra 默认值与请求解析 |

`exact`/`nprobeRatio` 等新增字段的默认值断言也放在 `HydraParams_test`；fhydra 无真实存储依赖的 `HydraRpc`
透传路径由代码对照 + `cd fhydra && cjpm test`（含既有 gated 基准跳过）与本仓 `cjpm build` 验证。

## Risks / Trade-offs

- [`nprobeRatio` 覆盖 `nprobe`] → 同时传两者时以 ratio 为准，可能不符合直觉；文档与字段注释明确优先级。
- [`probeTargetCandidates` 拉高扫描量] → 目标超过全量等价全扫；由调用方按延迟预算设置，默认关闭。
- [自动重建同步发生在 `upsert` 内] → 达到阈值的那次写入延迟明显上升（k-means 全量训练）；默认关闭，
  策略由调用方显式开启；无并发锁，多个并发写可能同时触发重建（沿用既有并发写未加锁的现状，Non-Goal）。
- [自动重建失败静默降级] → 捕获异常后清除策略，避免每次写入重试；调用方通过策略键消失或日志/响应可发现
  （当前 f_hydra 无日志依赖调用，文档注明）。
- [策略键与集合清理] → `clear()` 不触碰策略键，由 build 显式清理；`purgeExpired` 按 `h:{c}:` 前缀全删；
  直接删除光记录不会清除策略（`remove` 不处理），下次构建重置。
- [`nprobe` 字段默认值 8 取代 0 哨兵] → 显式 `nprobe=0` 仍回退 8，兼容旧调用；仅变更对外默认字面量。
- [fhydra `DataAssist` 解析 `Bool`/`Float64`] → 用 `HydraParams_test` 的 JSON/数据填充用例验证，若宏不支持对应
  类型再退回字符串/Int64 解析或调整（实现阶段验证）。

## Migration Plan

- 无需数据迁移；旧数据无策略键即自动重建关闭。
- 已构建的旧集合升级后仍使用 `m:ivf` 原配置；重复 `hydra.buildIndex` 可按需启用新策略/轮数。
- 回滚代码后新增策略键成为无主元数据（位于 `h:{c}:m:ivf*`，不影响旧检索；可被下一次 build 或 purge 清理）。

## Open Questions

无（字段命名与 `rebuildGrowthRatio` 触发方式已由用户确认）。
