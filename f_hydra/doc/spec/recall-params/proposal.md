# Proposal

## Why

上一轮召回加固已把 `nprobe` 与召回率实测写入 README，但 fhydra 请求参数里只有 `nprobe` / `clusters` 两个调优项，
且默认值分散（`nprobe` 默认 8、`MAX_ITERATIONS=10` 等只在 `f_hydra` 内部）；实测默认参数下 BGE-M3 recall@10
只有 0.747、均匀随机只有 0.461。需要把 6 个调优参数统一加入 fhydra 请求参数，默认值以 `f_hydra` 为单一来源：

| 参数（fhydra 请求字段） | 请求 | f_hydra 默认值 |
|---|---|---|
| `nprobe`（已有字段） | `hydra.searchDense` | `VectorTuning.DEFAULT_NPROBE = 8` |
| `nprobeRatio` | `hydra.searchDense` | `VectorTuning.DEFAULT_NPROBE_RATIO = 0.0`（关闭） |
| `exact` | `hydra.searchDense` | `VectorTuning.DEFAULT_EXACT = false` |
| `probeTargetCandidates` | `hydra.searchDense` | `VectorTuning.DEFAULT_PROBE_TARGET_CANDIDATES = 0`（关闭） |
| `kmeansIterations` | `hydra.buildIndex` | `VectorTuning.DEFAULT_KMEANS_ITERATIONS = 10` |
| `rebuildGrowthRatio` | `hydra.buildIndex` | `VectorTuning.DEFAULT_REBUILD_GROWTH_RATIO = 0.0`（关闭） |

## What Changes

- `f_hydra` 新增公开 `VectorTuning`：集中声明上述 6 个默认值；`IvfIndex` 的私有常量改为引用它。
- `VectorQuery` 新增 `nprobeRatio`、`exact`、`probeTargetCandidates`；`nprobe` 默认值改为
  `VectorTuning.DEFAULT_NPROBE`（`<= 0` 仍回退默认 8）。
- IVF 检索语义：
  - `nprobeRatio > 0` 时按 `ceil(簇数 × ratio)` 探测（≥ 1、≤ 簇数，`ratio ≥ 1` 等价全部簇），并覆盖 `nprobe`；
    否则用 `nprobe`（`<= 0` 回退 8），上限为簇数；
  - `probeTargetCandidates > 0` 时在基础 `probes` 个桶之外，按簇心余弦从高到低继续探测，直到累计唯一候选
    id 数 ≥ 目标或探完全部簇；
  - `exact = true` 时跳过 IVF，改走等价暴力扫描的精确打分（命名向量与带 `filters` 的路径仍保持精确）。
- `buildIndex` 增加 `kmeansIterations`（`<= 0` 用默认 10）与 `rebuildGrowthRatio`（`<= 0` 关闭自动重建）：
  - `rebuildGrowthRatio > 0` 时在构建完成后持久化策略：`h:{c}:m:ivfGrowth`（比例）、`m:ivfBuiltN`（构建时
    记录数）、`m:ivfAdded`（构建后新增记录数，初始 0）、`m:ivfIter`（归一化迭代轮数）；`<= 0` 清除策略；
  - 写入新记录（覆盖写不算）完成 `ready` 后计数；当 `m:ivfAdded >= m:ivfBuiltN × ratio`（`builtN > 0`）时，
    同步用相同簇数与迭代轮数自动重建索引，重建后基线刷新为最新记录数、`added` 归零；
  - 自动重建失败（如混合维度）时保留原索引、清除自动重建策略，本次写入仍成功（不抛错）；索引因维度不符
    失效、空集合构建时也清除策略。
- `fhydra` 请求参数（沿用现有 camelCase）：
  - `SearchParam`：`nprobe` 默认改为 `VectorTuning.DEFAULT_NPROBE`，新增 `nprobeRatio`、`exact`、
    `probeTargetCandidates`，`HydraRpc.searchDense` 透传给 `VectorQuery`；
  - `BuildIndexParam`：新增 `kmeansIterations`、`rebuildGrowthRatio`，`HydraRpc.buildIndex` 调用新的
    `buildIndex(collection, clusters!, kmeansIterations!, rebuildGrowthRatio!)` 重载。
- 文档：`f_hydra/README.md` / `README_en.md` 参数与默认值段、`fhydra/doc/fhydra-jsonrpc-api.md` 方法表与说明。

不改：存储 key 布局（除新增策略 meta 键）、`nprobe` 既有 `<= 0` 回退语义、过滤/维度/簇心/写序既有契约。

## Capabilities

### New Capabilities

- `f-hydra/ivf-tuning`：IVF 检索与构建调优参数（默认值单源、比例/目标候选探测、精确模式、k-means 迭代与
  增长自动重建）在 `f_hydra` 与 fhydra JSON-RPC 的契约。

### Modified Capabilities

（无）

## Impact

- 生产代码：`f_hydra/src/VectorTuning.cj`（新）、`f_hydra/src/VectorModels.cj`、`f_hydra/src/VectorStore.cj`、
  `f_hydra/src/FStoreVectorStore.cj`、`f_hydra/src/IvfIndex.cj`；`fhydra/src/HydraParams.cj`、
  `fhydra/src/HydraRpc.cj`。
- 公开 API：`VectorTuning` 新增；`VectorQuery` 增加可选命名参数（旧调用不受影响）；`VectorStore` 增加显式
  4 参 `buildIndex` 重载（旧 1/2 参重载保留并委托默认值）。
- 兼容性：`nprobe` 默认从「0 哨兵」改为常量 8，但 `<= 0` 仍等价默认 8，旧客户端行为不变；`rebuildGrowthRatio`
  默认 0 关闭，不写策略键，旧数据无需迁移。新增策略键位于 `h:{c}:m:ivf*`，`purgeExpired` 按集合前缀一并删除。
- 测试：`f_hydra/src/FStoreVectorStore_test.cj` 新增调优/自动重建用例；`fhydra/src/HydraParams_test.cj` 新增
  请求默认值与 `VectorTuning` 一致性/字段解析用例；`f_hydra` 全量回归；`fhydra` 构建。
