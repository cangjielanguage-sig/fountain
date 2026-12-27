# Tasks

> 全程 TDD：每组先写失败用例（Red）并确认失败原因是「功能未实现 / 断言不满足」，再写最小实现（Green），
> 每组内同步更新该组行为对应的 README 中英与注释；每个用例放语义所属层（`f_hydra/src/FStoreVectorStore_test.cj`）。

## 1. 过滤查询精确打分

- [x] 1.1 **Red**：在 `FStoreVectorStore_test.cj` 新增 `testFilteredDenseSearchExactAcrossUnprobedBucket`（复用双簇几何 + 全量 `kind` 过滤 + `nprobe=1`，断言精确第一名 `b9` 排第一）；验证：单独跑该用例失败（当前返回探测桶内的其他记录），记录失败断言输出。
- [x] 1.2 **Green**：`FStoreVectorStore.searchDenseField` 在 `filters` 非空（`allowed` 为 `Some`）时按 allowed id 集精确打分（新增私有 `scoreAllowed`，decodeDenseInto 复用缓冲，维度不符/未就绪跳过，不探 IVF）；验证：1.1 通过，且既有过滤相关用例（`testDenseSearchFiltersByKind`、`testTagAndSaveDayFiltersCombine`、`testOverwriteReplacesFilterEntries`、`testRemoveClearsFilterEntries`、`testUnknownFilterFieldMatchesNothing` 等）全绿。
- [x] 1.3 新增 `testFilteredNamedFieldMatchesBruteForce`（命名向量 `title` 带 filters 与逐条暴力余弦结果一致）；验证：该用例通过。
- [x] 1.4 更新 `f_hydra/README.md` / `README_en.md` 过滤与 IVF 段：说明有 `filters` 时走过滤命中集精确打分、不探 IVF 桶，以及宽过滤退化为近似全量扫描的取舍；验证：中英两版对应段落一致。

## 2. 写入顺序与就绪语义

- [x] 2.0 **Refactor（行为不变）**：把 `FStoreVectorStore.upsert` 主体提取为 `internal upsertStaged(collection, record, beforeReady: () -> Unit)`，`beforeReady()` 放在「写 `ready` 之前」的当前位置（当前实现即 `store.add(readyKey, ...)` 前），生产 `upsert` 传空闭包；验证：既有测试全绿（纯粹拆分，不改变写入顺序）。
- [x] 2.1 **Red**：在 `FStoreVectorStore_test.cj` 新增 `testUpsertWritesIndexesBeforeReady`、`testOverwriteClearsOldReadyBeforeNewReady`、`testCrashBeforeReadyIsRecovered`（用 `upsertStaged` 回调检查 `ready` 不存在、过滤倒排与 IVF 反向指针已存在；覆盖写回调检查旧 `ready` 已清除且 `get` 为 `None`；回调记录已写入状态后抛异常模拟崩溃，断言过滤/IVF 项在就绪前已写入、`recover` 返回 ≥1 且底层无 `fl:`/反向指针/桶残留）；验证：三个用例均能编译且因断言不满足失败（Red），确认失败原因是断言而非编译错误。
- [x] 2.2 **Green**：写入顺序改为「登记 → 删旧 ready → 删旧派生 → 写数据/倒排 → 写过滤倒排 → `ivf.record` → beforeReady() → 写 ready」；`IvfIndex.record` 改为先写反向指针再写桶成员；验证：2.1 三个用例通过，既有 `FStoreVectorStore_test` 与 `testRecover*` 用例全绿。
- [x] 2.3 更新 `f_hydra/README.md` / `README_en.md` 的「两阶段写」描述：与 2.2 的真实顺序一致（`ready` 最后、覆盖写先失效旧 `ready`、中断残留由 `recover` 清理）；验证：两版描述与 `FStoreVectorStore.cj` 注释及实现一致。

## 3. 簇心完整性回退

- [x] 3.1 **Red**：在 `FStoreVectorStore_test.cj` 新增 `testMissingCentroidFallsBackToExactScan`（双簇+`buildIndex(clusters: 2)` 后通过底层 `Store` 删除 `h:c:m:cent:0`，断言查询仍返回与建索引前暴力基线一致的第一名 `b9`；并在损坏状态 `upsert` 一条近邻记录，断言不写入 `h:c:i:r:{id}` 反向指针）；验证：当前实现下断言失败（返回错桶记录 / 写入了反向指针），记录失败输出。
- [x] 3.2 **Green**：`IvfIndex.loadCentroids(k)` 改为按 0..k-1 保留占位（缺失或解码失败放空数组）；新增有效性检查（长度==`cfg.clusters` 且每个簇心非空、长度==`cfg.dim`）；`candidates` 校验不通过返回空候选，`record` 校验不通过直接返回不写反向指针/桶；验证：3.1 通过，既有 IVF 用例（`testIvf*`、`testNprobeControlsBucketProbing`、`testRemoveUpdatesBuckets`）全绿。
- [x] 3.3 更新 `f_hydra/README.md` / `README_en.md` 的 IVF 段与 `IvfIndex.cj` 注释：簇心缺失/损坏时检索回退全量扫描、增量写入不挂错桶；验证：文档与实现一致。

## 4. 维度漂移显式化

- [x] 4.1 **Red**：在 `FStoreVectorStore_test.cj` 新增 `testMixedDimensionsBuildRejected`（2 维 + 3 维混合集合 `buildIndex` 抛 `IllegalArgumentException` 且 `indexClusters==0`；另在已有 2 维索引的底层 `Store` 注入一条 3 维 dense 键后 `buildIndex` 抛异常且原 `indexClusters==2`、查询结果不变）与 `testDimensionMismatchUpsertInvalidatesIndex`（2 维索引后 `upsert` 3 维记录 → `indexClusters==0`，2 维与 3 维查询均返回精确结果）；验证：当前实现下断言失败（不抛异常 / `indexClusters` 仍为 2），记录失败输出。
- [x] 4.2 **Green**：`IvfIndex.build` 在 `clear()` 前校验全部向量维度一致，不一致抛 `IllegalArgumentException`（含期望维度与不一致条数）；`IvfIndex.record` 在 `cfg.dim != vector.size` 时删除 IVF 配置 `m:ivf` 使索引失效（不写桶/反向指针）；验证：4.1 两个用例通过，既有 `buildIndex`/`record` 相关用例全绿。
- [x] 4.3 更新 `f_hydra/README.md` / `README_en.md` 的 IVF 段与 `buildIndex` API 注释：混合维度构建拒绝、维度不符写入使索引失效、重建前不自动挂桶；验证：中英文档与实现一致。

## 5. 集成验证

- [x] 5.1 `cd f_hydra && cjpm test` 全量通过（0 失败；默认跳过 env-gated 的 recall/decode 基准）；验证：测试汇总 `FAILED: 0`。
- [x] 5.2 `openspec validate recall --strict` 通过；四件套已同步到 `f_hydra/doc/spec/recall/`；验证：命令退出码 0 且目录内 `proposal.md` / `spec.md` / `design.md` / `tasks.md` 齐全并与 `openspec/changes/recall/` 一致。

## Workflow follow-up

- 用户评审 design.md / tasks.md（门禁）通过后进入 apply。
- 实现完成后：全量回归 + `openspec validate --strict` + 人工三对齐；提交（改动文件统一 LF）。
- 归档前按 `opsx:archive` 归档变更，并用最终版覆盖更新 `f_hydra/doc/spec/recall/`（四件套）。
