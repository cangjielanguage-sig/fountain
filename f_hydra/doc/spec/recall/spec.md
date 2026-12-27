# Spec Delta

## Purpose

定义 `f_hydra` IVF 索引在过滤检索、写入中途、簇心不完整与维度漂移四种场景下的召回与一致性契约，保证这些场景下返回结果可预期、不静默漏召回或错桶。

## ADDED Requirements

### Requirement: 带过滤条件的检索必须精确

当 `searchDense` / `searchDenseField` 的 `filters` 非空时，系统 MUST 仅对满足全部过滤条件且已就绪的记录计算余弦相似度并返回 top-k；在分数互不相同的情况下结果 MUST 与对全量记录做暴力过滤打分得到的 top-k 逐条一致（同分时只要求返回集合等价），MUST NOT 受 IVF 是否建索引、簇数、`nprobe` 或过滤命中在 IVF 桶中的分布影响。过滤字段不在白名单时 MUST 维持「明确不匹配、返回空」的语义。

#### Scenario: 精确近邻位于未被探测的 IVF 桶

- **WHEN** 已建 IVF 索引且 `nprobe=1`，查询带非空 `filters`，过滤命中的精确第一名位于当前未探测的桶中
- **THEN** 返回结果的第一名是该精确近邻，与未建索引时同一查询的暴力结果逐条一致

#### Scenario: 过滤字段不在白名单

- **WHEN** 查询使用未配置进过滤白名单的字段
- **THEN** 返回空结果（不报错）

#### Scenario: 命名向量字段带过滤

- **WHEN** 对 `title` / `content` 等命名向量字段带非空 `filters` 查询
- **THEN** 返回结果与对同一字段全量记录暴力过滤打分的结果一致

### Requirement: 写入只能以就绪标记收尾

一条记录的就绪标记 MUST 是写入序列的最后一步：在就绪标记写入之前，该记录 MUST NOT 对 `get` / `searchDense` / `searchSparse` / `rerank` / `ids` / `idsFiltered` 可见；就绪标记写入时，该记录的 payload、dense/sparse/colbert、稀疏倒排、过滤倒排以及 IVF 反向指针与桶成员 MUST 已全部写入。覆盖写同一 id 时 MUST 先撤销旧的就绪标记，待新版本全部派生数据写完后再重新置位。写入在就绪标记前中断时，`recover` MUST 清理该记录的过滤倒排与 IVF 桶/反向指针残留。

#### Scenario: 写入完成即可被各类检索命中

- **WHEN** `upsert` 一条带过滤字段的记录成功返回
- **THEN** 该记录同时可被 `get`、dense 检索、过滤检索与 `idsFiltered` 命中，且 IVF 索引存在时已挂入桶并可被 `nprobe` 覆盖到

#### Scenario: 就绪标记前中断

- **WHEN** 写入一条新记录时在就绪标记落盘前中断
- **THEN** 该记录对 `get`、dense 检索、过滤检索与 `idsFiltered` 均不可见
- **AND** 其过滤倒排与 IVF 桶/反向指针已经写入，`recover` 能将其全部清理并返回清理条数 ≥ 1

#### Scenario: 覆盖写先撤销旧就绪状态

- **WHEN** 对已就绪的同一 id 发起覆盖写，并在新版本写入过程中（就绪标记落盘前）观察
- **THEN** 该 id 不可见，旧就绪标记已被清除，不出现新旧混合版本可见

### Requirement: 簇心不完整时索引必须回退精确扫描

当 IVF 配置存在但簇心缺失、数量与配置簇数不一致或任一族心无法解码时，系统 MUST 将该索引视为不可用：检索 MUST 回退为全量扫描并返回精确 top-k，MUST NOT 因紧凑下标错位读取错误桶；增量写入 MUST NOT 按错位簇号写入桶成员或反向指针。

#### Scenario: 簇心缺失后检索仍精确

- **WHEN** 已建双簇索引后删除其中一个簇心键，再用原本精确第一名位于另一簇的查询检索
- **THEN** 返回结果与暴力基线一致（精确第一名仍为原第一名），而不是错桶里的记录

#### Scenario: 簇心损坏下的增量写入

- **WHEN** 簇心缺失或不可解码的状态下继续 `upsert` 新记录
- **THEN** 不写入指向错误簇号的反向指针，后续检索结果仍与全量暴力扫描一致

### Requirement: 维度漂移必须显式化

`buildIndex` MUST 要求集合内待索引 dense 向量维度一致；存在多种维度时 MUST 抛出 `IllegalArgumentException` 显式拒绝，且 MUST NOT 改动既有 IVF 索引。已存在 IVF 索引时写入维度与索引不一致的记录，MUST 使该集合索引失效（`indexClusters` 返回 0），后续检索 MUST 回退全量精确扫描；在重新 `buildIndex` 之前 MUST NOT 自动为后续写入挂桶。

#### Scenario: 混合维度构建被拒绝

- **WHEN** 集合中同时存在 2 维与 3 维的 dense 记录并调用 `buildIndex`
- **THEN** 抛出 `IllegalArgumentException`，`indexClusters` 保持 0（若原已有索引，则原索引保持不变且随后的检索结果不变）

#### Scenario: 写入维度不符使索引失效

- **WHEN** 集合已按 2 维向量建好 IVF 索引，随后 `upsert` 一条 3 维 dense 记录
- **THEN** `indexClusters` 返回 0
- **AND** 用 2 维查询与 3 维查询均返回全量暴力扫描的精确结果（原 2 维记录仍可命中，新 3 维记录也可命中）
