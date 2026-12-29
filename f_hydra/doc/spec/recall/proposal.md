# Proposal

## Why

`f_hydra` 的 IVF-Flat 检索此前实测（BGE-M3，800 文档 / 100 查询，k=28 默认、nprobe=8）recall@10 只有 0.747；
上一变更已把 `nprobe` 对外暴露（`VectorQuery.nprobe` 与 `hydra.searchDense.nprobe`）。但除了参数调优，
当前实现还有几处会让召回**不可预测地下降**或**静默失效**的问题：

1. **过滤查询漏召回**：带 `filters` 的 `dense` 查询先按 IVF 探 `nprobe` 个桶，再与过滤命中的 `allowed`
   求交；只要交集仍凑够 `limit` 就不会回退全量扫描，桶外符合过滤条件的精确近邻会被漏掉。
2. **两阶段写序名不副实**：`upsert` 先写 `ready`（`FStoreVectorStore.cj:90`），之后才写过滤倒排与 IVF 挂桶
   （`:91-93`）；崩溃或并发查询恰好落在中间时会留下「已就绪但过滤索引/桶里没有」的记录，`recover` 也
   不会修复。覆盖写开始时也没有先清旧 `ready`，读路径可能看到新旧混合版本。
3. **簇心缺失/损坏导致错桶召回**：`IvfIndex.loadCentroids` 只返回存在的簇心（紧凑数组），`candidates`
   与 `record` 把紧凑下标当作真实桶号；缺任一簇心键时读写都指向错误桶，查询结果错但不报错。
4. **维度漂移静默跳过**（复核结论见下）：`build` 与 `record` 对维度不符的向量直接 `continue`/`return`。
   核对源码后确认：维度不符的**查询**会因 `candidates` 返回空而回退全量扫描，不会直接丢召回；但
   `buildIndex` 静默跳过记录、`upsert` 静默不挂桶，调用方无法发现索引与数据已漂移，且为后续错误埋雷。

## What Changes

- **写序修正**：`upsert` 先把旧 `ready` 清除（覆盖写），再写数据与全部派生项（过滤倒排、IVF 反向指针与桶
  成员），最后写 `ready`；IVF 挂桶先写反向指针再写桶成员，保证 `recover` 能清理半成品残留。
- **过滤查询精确打分**：`filters` 非空时不再走 IVF 候选路径，按过滤倒排命中的 `allowed` id 集直接对记录
  做精确余弦打分（默认 `dense` 与命名向量字段一致），保证与暴力过滤结果等价、与 `nprobe`/是否建索引无关。
- **簇心完整性校验**：`loadCentroids` 保留位置/校验数量与可解码性；簇心缺失或损坏时 IVF 候选返回空
  （检索回退全量精确扫描），增量挂桶也不得写入错误桶。
- **维度漂移显式化**：集合内存在多种 `dense` 维度时 `buildIndex` 显式拒绝（抛 `IllegalArgumentException`，
  不改动旧索引）；已有 IVF 索引时写入维度不符的记录使索引失效（`indexClusters` 归 0，检索回退全量扫描），
  后续需显式重建。
- **可测试性**：`FStoreVectorStore` 提供包内写入前回调入口，生产 `upsert` 传空闭包；测试用它校验 `ready`
  写入前索引项已落盘、覆盖写时旧 `ready` 已失效。
- **文档**：`f_hydra/README.md` / `README_en.md` 同步上述行为；本变更四件套落盘
  `f_hydra/doc/spec/recall/`。

明确不做（见 design.md 非目标）：自动索引策略（小集合改 BruteForce）、自适应 nprobe、簇心漂移自动重建、
multi-assign / 半径剪枝 / 多索引 / 更优 k-means、并发写锁、命名向量覆盖写遗留清理。

## Capabilities

### New Capabilities

- `f-hydra/ivf-recall`: `f_hydra` IVF 索引在过滤检索、写入中途、簇心不完整与维度漂移下的召回与一致性契约。

### Modified Capabilities

（无）

## Impact

- 生产代码：`f_hydra/src/FStoreVectorStore.cj`、`f_hydra/src/IvfIndex.cj`、`f_hydra/src/VectorStore.cj`（注释）。
- 公开契约：方法签名不变；行为变化为 `buildIndex` 对混合维度抛 `IllegalArgumentException`、维度不符写入使
  索引失效、过滤查询恒精确。fhydra 等上层服务不经修改自动继承这些语义。
- 兼容性：同维度存量数据无迁移成本；旧版本可能留下的「`ready` 已写但倒排/桶缺失」记录需调用
  `rebuildFilterEntries` + `buildIndex` 修复（不自动修复）。
- 测试：`f_hydra/src/FStoreVectorStore_test.cj` 新增用例（过滤精确、写序、簇心缺失回退、混合维度/失效）；
  既有 53 条用例保持全绿。
