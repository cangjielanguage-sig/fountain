# Tasks

> 全程 TDD：先做不改变行为的契约骨架（常量、字段、重载，旧测试保持全绿），再对每个行为点先写失败用例并确认
> 失败原因是断言不满足（Red）→ 最小实现（Green）；每组内同步更新该组行为对应的 README 中英/注释。

## 1. 默认值单源与契约骨架

- [x] 1.1 **Refactor（行为不变）**：新增 `f_hydra/src/VectorTuning.cj`（6 个公开常量：`DEFAULT_NPROBE=8`、`DEFAULT_NPROBE_RATIO=0.0`、`DEFAULT_EXACT=false`、`DEFAULT_KMEANS_ITERATIONS=10`、`DEFAULT_PROBE_TARGET_CANDIDATES=0`、`DEFAULT_REBUILD_GROWTH_RATIO=0.0`）；`VectorQuery` 新增 `nprobeRatio`/`exact`/`probeTargetCandidates` 字段与 init 命名参数（默认取常量、此时尚不参与逻辑），`nprobe` 默认改为 `DEFAULT_NPROBE`；`FStoreVectorStore`/`VectorStore` 增加 4 参 `buildIndex(collection, clusters!, kmeansIterations!, rebuildGrowthRatio!)` 重载并先委托现有实现；`HydraParams.SearchParam`、`BuildIndexParam` 增加对应字段且默认引用 `VectorTuning` 常量；验证：`f_hydra` 既有测试全绿（行为未变），`fhydra` 可编译。
- [x] 1.2 **契约护栏用例**：新增 `fhydra/src/HydraParams_test.cj`，断言 `SearchParam` 默认 `nprobe=8`、`nprobeRatio=0.0`、`exact=false`、`probeTargetCandidates=0`，`BuildIndexParam` 默认 `kmeansIterations=10`、`rebuildGrowthRatio=0.0`，且 6 值与 `VectorTuning` 常量相等；用 `DataObject` 从 JSON/Map 填充新字段后各字段值正确；验证：`cd fhydra && cjpm test` 通过该用例。
- [x] 1.3 `VectorQuery` 新增字段在默认值下不影响既有行为（`nprobeRatio=0`/`exact=false`/`probeTargetCandidates=0` 等价旧路径）；验证：既有 `FStoreVectorStoreTest` 全绿。

## 2. 探测范围与精确模式

- [x] 2.1 **Red**：在 `FStoreVectorStore_test.cj` 新增 `testNprobeRatioResolution`（双簇几何：`nprobeRatio=0.5` 结果等价 `nprobe=1` 且不返回 `b9`；同时传 `nprobe=1, nprobeRatio=1.0` 返回 `b9`）、`testProbeTargetCandidatesExtendsBuckets`（`nprobe=1, probeTargetCandidates=20` 探完两簇返回 `b9`）、`testExactSearchBypassesIvf`（建索引后 `nprobe=1, exact=true` 返回 `b9`）；验证：三个用例可编译且因断言不满足失败（骨架忽略参数），记录失败输出。
- [x] 2.2 **Green**：`VectorQuery` 字段/默认值生效；`IvfIndex.candidates` 按 D2 解析 `probes`（`nprobeRatio>0` 覆盖 `nprobe`、取整/夹取，否则 `nprobe>0` 否则默认 8），并按 `probeTargetCandidates` 追加探测直到唯一候选数达标或探完所有簇；`FStoreVectorStore.searchDenseField` 在 `exact=true` 时跳过 IVF 走 `bruteForceField`；`FStoreVectorStore` 把三个字段传给 `candidates`；验证：2.1 三个用例通过，既有 `testNprobeControlsBucketProbing`、`testIvf*` 与过滤精确用例全绿。
- [x] 2.3 更新 `f_hydra/README.md` / `README_en.md`：列出 `nprobe`（默认 8、`<=0` 回退）、`nprobeRatio`（>0 覆盖 nprobe、≥1 全簇）、`probeTargetCandidates`、`exact` 的语义与默认值，并同步 `VectorModels.cj` 注释；验证：中英两版一致、与实现一致。

## 3. `kmeansIterations`

- [x] 3.1 **Red**：新增 `testKmeansIterationsEffectiveAndFallback`（同集合 `buildIndex(clusters: 2, kmeansIterations: 1)` 与 `kmeansIterations: 10` 的簇心字节至少一处不同；`kmeansIterations: 0` 与 10 的簇心字节逐字节相同）；验证：当前骨架忽略参数时「1 与 10 不同」断言失败（若所选数据在 1/10 轮结果相同则换一组可区分的数据并记录），`0 vs 10` 断言通过。
- [x] 3.2 **Green**：`IvfIndex.build` 接受 `iterations`（`<=0` 归一为 `DEFAULT_KMEANS_ITERATIONS`）并驱动 k-means 循环轮数；`FStoreVectorStore` 4 参 `buildIndex` 将 `kmeansIterations` 传入，旧 1/2 参重载保持默认 10；验证：3.1 通过，既有 `buildIndex`/IVF 用例全绿。
- [x] 3.3 更新 `f_hydra/README.md` / `README_en.md` 的 `buildIndex` 说明与 `VectorStore.cj` /`FStoreVectorStore.cj` 注释：`kmeansIterations` 默认 10、`<=0` 回退、仅影响训练轮数；验证：文档与实现一致。

## 4. `rebuildGrowthRatio` 自动重建

- [x] 4.1 **Red**：在 `FStoreVectorStore_test.cj` 新增 `testGrowthPolicyPersistsAndTriggersRebuild`（2 条记录 `buildIndex(clusters: 2, kmeansIterations: 10, rebuildGrowthRatio: 0.5)` → 策略键 `h:c:m:ivfGrowth`/`ivfBuiltN=2`/`ivfAdded=0`/`ivfIter=10` 存在；再 `upsert` 1 条新记录 → 自动重建后 `ivfBuiltN=3`、`ivfAdded=0`、`ivfGrowth=0.5` 保留且新记录可被检索）、`testGrowthPolicyBelowThresholdAndOverwrite`（3 条建索引 ratio=0.5：新增 1 条不重建 `builtN=3, added=1`；覆盖写不增 `added`）、`testGrowthPolicyDisabledAndInvalidated`（`buildIndex(rebuildGrowthRatio: 0)` 与维度失效后策略键均不存在）、`testGrowthPolicyRebuildFailureKeepsIndexAndDisables`（策略生效后向底层注入异维度 dense 键再新增记录触发重建：写入成功、策略键清除、原索引仍可检索且未破坏）；验证：当前骨架不写策略键/不重建，4 个用例因断言不满足失败（Red），逐条记录失败输出。
- [x] 4.2 **Green**：按 D5 实现：`IvfIndex.build` 写入/清除策略键（空集合清除、ratio<=0 清除、成功且 ratio>0 写入比例/基线/`added=0`/归一化轮数）；`FStoreVectorStore.upsertStaged` 改写前记录 `wasPresent`（payload 存在即视为覆盖），`ready` 写入后对新记录调用 `ivf.noteNewRecord()`；`noteNewRecord` 递增 `added` 并在 `added >= builtN × ratio` 时以当前簇数/已存轮数/同一比例重建，异常时清除策略并保留旧索引不抛错；`IvfIndex.record` 维度不符清 cfg 时同时清策略键；验证：4.1 四个用例通过，既有全部用例全绿。
- [x] 4.3 更新 `f_hydra/README.md` / `README_en.md`：新增 `rebuildGrowthRatio` 策略说明（默认 0 关闭、持久化键、新记录计数规则、覆盖写不计数、删除不回退、达阈值 upsert 内同步重建并刷新基线、重建失败降级清策略保留旧索引）；验证：两版一致；与 `IvfIndex.cj` 注释一致。

## 5. fhydra 透传与 JSON-RPC 文档

- [x] 5.1 `HydraRpc.searchDense` 将 `param.nprobe/nprobeRatio/exact/probeTargetCandidates` 全部透传 `VectorQuery`；`HydraRpc.buildIndex` 改调 4 参 `store.buildIndex(param.collection, clusters: param.clusters, kmeansIterations: param.kmeansIterations, rebuildGrowthRatio: param.rebuildGrowthRatio)`；验证：`cd fhydra && cjpm test`（含 1.2 参数用例）通过；`HydraRpc.cj` 代码对照 `SearchParam`/`BuildIndexParam` 字段无遗漏。
- [x] 5.2 更新 `fhydra/doc/fhydra-jsonrpc-api.md`：`hydra.searchDense` 参数新增 `nprobeRatio?`/`exact?`/`probeTargetCandidates?` 并注默认值（8/0/false/0）与优先级；`hydra.buildIndex` 参数新增 `clusters?`/`kmeansIterations?`/`rebuildGrowthRatio?` 与默认值 10/0 及自动重建语义；验证：文档字段名与 `HydraParams.cj` 一致。

## 6. 集成验证

- [x] 6.1 `cd f_hydra && cjpm test` 全量通过（既有 + 新增用例，默认 env-gated 基准跳过）；`cd fhydra && cjpm test` 通过；验证：两模块汇总 `FAILED: 0`。
- [x] 6.2 `openspec validate recall-params --strict` 通过；四件套同步到 `f_hydra/doc/spec/recall-params/` 并与 `openspec/changes/recall-params/` 一致；验证：退出码 0 且目录内 `proposal.md` / `spec.md` / `design.md` / `tasks.md` 齐全。

## Workflow follow-up

- 用户评审 design.md / tasks.md（门禁）通过后进入 apply。
- 完成后：简化说明、全量回归、提交（LF 统一）、归档变更并覆盖更新 `f_hydra/doc/spec/recall-params/`。
