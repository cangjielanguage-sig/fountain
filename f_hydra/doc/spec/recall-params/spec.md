# Spec Delta

## Purpose

定义 `f_hydra` IVF 调优参数的默认值与行为，以及 fhydra JSON-RPC 请求参数对它们的透传契约，保证默认值单源、旧行为兼容，并让调用方按请求调控探测范围、精确模式、k-means 迭代与索引增长自动重建。

## ADDED Requirements

### Requirement: 调优默认值必须以 f_hydra 为单一来源

`f_hydra` MUST 提供公开常量集合，定义以下默认值并在自身检索/构建逻辑中使用；fhydra 请求参数的默认值 MUST 与这些常量一致：
`nprobe = 8`、`nprobeRatio = 0.0`（关闭）、`exact = false`、`probeTargetCandidates = 0`（关闭）、
`kmeansIterations = 10`、`rebuildGrowthRatio = 0.0`（关闭）。

#### Scenario: fhydra 请求参数默认值对齐

- **WHEN** 构造 fhydra 的 `hydra.searchDense` 与 `hydra.buildIndex` 请求参数对象且不显式赋值
- **THEN** `nprobe=8`、`nprobeRatio=0.0`、`exact=false`、`probeTargetCandidates=0`、`kmeansIterations=10`、`rebuildGrowthRatio=0.0`，分别等于 f_hydra 对应常量

#### Scenario: 旧客户端 `nprobe<=0` 兼容

- **WHEN** 请求显式传 `nprobe=0` 或负数，且未启用 `nprobeRatio`
- **THEN** 实际探测簇数回退为默认 8（上限为当前簇数），与改动前一致

### Requirement: 探测范围参数：`nprobeRatio` 与 `probeTargetCandidates`

检索 MUST 按以下规则确定探测簇：
- `nprobeRatio > 0` 时探测 `ceil(簇数 × nprobeRatio)` 个簇（至少 1、至多全部簇；`>= 1` 等价全部簇），并覆盖 `nprobe`；
- 否则 `nprobe > 0` 用 `nprobe`，`<= 0` 用默认 8；探测数上限为当前簇数；
- `probeTargetCandidates > 0` 时，在基础探测簇数之外继续按簇心余弦从高到低探测，直到累计唯一候选 id 数达到目标或探完全部簇；`<= 0` 关闭该行为。
- `exact=true`、带 `filters` 的查询、命名向量字段均不受上述探测参数影响（走精确路径或既有语义）。

#### Scenario: `nprobeRatio` 等价于按比例取整的 `nprobe`

- **WHEN** 集合有 64 个簇、请求 `nprobeRatio=0.5`（`nprobe` 为默认值）
- **THEN** 探测 32 个簇，检索结果与同一查询显式传 `nprobe=32` 的结果一致

#### Scenario: `nprobeRatio` 覆盖 `nprobe`

- **WHEN** 同一查询同时传 `nprobe=1` 与 `nprobeRatio=1.0`
- **THEN** 探测全部簇，结果与暴力扫描一致

#### Scenario: `probeTargetCandidates` 扩展到候选数达标

- **WHEN** 集合有多个簇、基础 `probes` 只覆盖部分桶，`probeTargetCandidates` 大于基础候选数且小于全量记录数
- **THEN** 实际探测的桶数多于基础探测数，直到累计唯一候选 id 数达到目标或探完全部簇

### Requirement: `exact` 强制精确扫描

`VectorQuery` / `hydra.searchDense` 的 `exact=true` MUST 跳过 IVF 候选路径，对默认 `dense` 字段做与未建索引时等价的全量精确打分并返回 top-k（同分只要求结果集合等价）；MUST NOT 受索引状态、`nprobe`、`nprobeRatio`、`probeTargetCandidates` 影响。`exact=false` 保持现有 IVF 语义。

#### Scenario: 索引不健康时 `exact` 仍精确

- **WHEN** IVF 索引存在且 `nprobe=1`，请求 `exact=true` 检索一个精确第一名位于未探测桶的查询
- **THEN** 返回结果与暴力扫描基线逐条一致

### Requirement: `kmeansIterations` 控制训练轮数

`buildIndex` MUST 接受 `kmeansIterations`：大于 0 时以该轮数执行 k-means；小于等于 0 时使用 f_hydra 默认值 10。fhydra 的 `hydra.buildIndex` MUST 将该字段透传；旧调用不传时行为与默认 10 轮一致。

#### Scenario: 迭代轮数生效

- **WHEN** 同一集合分别以 `kmeansIterations=1` 与默认 10 构建索引
- **THEN** 两次构建均成功，且至少有一组可观测结果不同（如簇心字节），证明轮数参数被使用

#### Scenario: 非正轮数回退默认

- **WHEN** 以 `kmeansIterations=0` 构建索引
- **THEN** 结果与不传该参数（默认 10 轮）逐字节一致

### Requirement: `rebuildGrowthRatio` 增长触发自动重建

`buildIndex` MUST 接受 `rebuildGrowthRatio`：`> 0` 且构建成功（记录数 > 0）时持久化自动重建策略（比例、构建时记录数、新增计数 0、归一化迭代轮数）；`<= 0` 时清除该集合策略；空集合构建或索引因维度不符失效时 MUST 清除策略。策略生效期间，`upsert` 写入一条**新记录**（同 id 覆盖写不计）并写完 `ready` 后递增新增计数；当 `新增计数 >= 构建时记录数 × 比例` 时 MUST 同步以当前簇数、已存迭代轮数与同一比例重建索引，重建成功后基线刷新为最新记录数、新增计数归 0、策略保留。自动重建失败 MUST 保留原索引、清除该集合策略，且本次写入仍成功返回。

#### Scenario: 达到阈值触发重建并重置基线

- **WHEN** 对 2 条记录建索引并传 `rebuildGrowthRatio=0.5`，随后写入 1 条新记录
- **THEN** 索引被自动重建，构建时记录数更新为 3、新增计数归 0，比例仍为 0.5

#### Scenario: 未达阈值不重建

- **WHEN** 对 3 条记录建索引并传 `rebuildGrowthRatio=0.5`，写入 1 条新记录
- **THEN** 构建时记录数仍为 3、新增计数为 1，未触发重建

#### Scenario: 覆盖写不计入增长

- **WHEN** 策略生效时对已有 id 覆盖写
- **THEN** 新增计数不增加，不触发自动重建

#### Scenario: 关闭策略

- **WHEN** 以默认 `rebuildGrowthRatio=0.0` 重新构建（或构建空集合）
- **THEN** 该集合不存在自动重建策略键，后续写入不触发重建
