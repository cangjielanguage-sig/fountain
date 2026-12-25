# f_hydra

进程内向量存储（动态库）：`collection → record → 三路向量`，基于 `f_store` 落盘，**不依赖任何数据库**。

f_llm 的默认内容族（`llm_memoryStore=f_hydra`）就是它；远程部署时由 `fhydra` 把同一套能力暴露成 JSON-RPC。

## 构建与测试

```bash
cd f_hydra
cjpm build
cjpm test        # 37/37
```

## API

```cangjie
public interface VectorStore {
    func upsert(collection: String, record: VectorRecord): Unit
    func get(collection: String, id: String): ?VectorRecord
    func remove(collection: String, id: String): Bool

    func searchDense(query: VectorQuery): ArrayList<VectorHit>          // 默认 dense
    func searchDenseField(query: VectorQuery, field: String): ArrayList<VectorHit>  // title / content
    func searchSparse(query: SparseQuery): ArrayList<VectorHit>
    func rerank(collection: String, ids: ArrayList<String>,
                queryColbert: Array<Array<Float64>>): ArrayList<VectorHit>

    func count(collection: String): Int64
    func ids(collection: String, offset: Int64, limit: Int64): ArrayList<String>    // 按 (saveTime, id) 升序
    func buildIndex(collection: String, clusters!: Int64): Int64                    // IVF 训练/重建
    func buildIndex(collection: String, clusters!: Int64, kmeansIterations!: Int64,  // 带轮数与自动重建策略
                    rebuildGrowthRatio!: Float64): Int64
    func indexClusters(collection: String): Int64

    func recover(collection: String): Int64                     // 清理未写完的记录
    func setTtl(collection: String, seconds: Int64): Unit       // <=0 立即过期，<0 取消
    func ttlOf(collection: String): Int64
    func purgeExpired(collection: String): Int64
    func exportTo(collection: String, target: VectorStore, targetCollection: String): Int64
}
```

`VectorRecord` 字段：`id`、`payload`（不透明 JSON）、`dense`、`sparse`、`colbert`、
`filters`（白名单字段，默认 `kind`/`save_day`/`tags`，可配置）、`vectors`（命名 dense，方案 C）、`saveTime`。

`VectorQuery` 字段：`collection`、`dense`、`limit`、`filters`、`nprobe`（默认 8，`<=0` 回退 8）、`nprobeRatio`（默认 0 关闭；`>0` 覆盖 `nprobe`）、`exact`（默认 false）、`probeTargetCandidates`（默认 0 关闭）；默认值集中在 `VectorTuning`。

## 存储布局

前缀 `h:{collection}:`，与其它业务 key 隔离：

| key | 内容 |
|---|---|
| `d:{id}` | payload |
| `v:d:{id}` | 默认 dense（f32 小端） |
| `v:f:{name}:{id}` | 命名 dense（title / content） |
| `vf:{id}` | 命名 dense 的字段名单（覆盖写/删除时清理） |
| `v:s:{id}` | sparse（`token:weight,...` 文本） |
| `v:c:{id}:{part}` | colbert 分片（每片 ≤64KB） |
| `i:t:{token}:{id}` | 稀疏倒排 posting |
| `f:{field}:{value}:{id}` | 过滤索引（白名单字段，默认 kind / save_day / tags） |
| `fl:{id}` | 该记录的**全部** filters（`字段\u0001值` 用 `\u0002` 连接） |
| `hc:{collection}` | 集合登记（批量重建倒排时枚举用） |
| `h:__sys:filterFields` | 上次生效的过滤字段白名单（启动时比对，变了就重建） |
| `m:ivf` / `m:cent:{i}` / `i:c:{i}:{id}` / `i:r:{id}` | IVF 配置 / 簇心 / 桶成员 / 反向指针 |
| `m:ivfGrowth` / `m:ivfBuiltN` / `m:ivfAdded` / `m:ivfIter` | 自动重建策略：比例 / 构建时记录数 / 构建后新增计数 / k-means 轮数 |
| `m:ttl` | 集合 TTL（epoch 秒） |
| `r:{id}` | 就绪标记（两阶段写的最后一步） |
| `t:{id}` | saveTime（epoch 秒） |

## 编码与语义

- **两阶段写**：`payload → dense → sparse → colbert 分片 → 倒排 → 过滤倒排 → IVF 挂桶（先反向指针再桶成员）→ ready`；覆盖写先撤销旧 `ready`，新版本全部写完才重新置位；读路径一律先校验 `r:{id}`，`recover` 清理崩溃遗留（含过滤倒排与 IVF 桶/反向指针）；
- **f32 小端**，与 `f_llm.store.ColbertCodec` 字节兼容（同一条 colbert 可在 PG 列与本库之间搬移）；
- **colbert 分片**：96 token × 1024 维 ≈ 384KB，按 64KB 切片；
- **过滤**：同字段多值 OR、跨字段 AND；白名单外字段查询恒不命中；白名单可用 `setFilterFields([...])` 配置，改后需 `rebuildFilterEntries(collection)` 重建旧记录的索引；带 `filters` 的 dense/命名字段检索按过滤倒排命中的 id 集精确打分（不探 IVF 桶，与暴力过滤结果一致；过滤命中接近全量时开销接近全量扫描）；
- **IVF**：确定性 k-means（初始簇心等距抽样，10 轮），`nprobe` 默认 8，候选不足 `limit` 时回退全量扫描；`VectorQuery.nprobe` 可按请求覆盖默认值（`<= 0` 用默认 8，仅默认 `dense` 字段的 IVF 检索生效）；簇心缺失或损坏时索引视为不可用：检索回退全量精确扫描，增量写入不写错桶；集合内存在多种 dense 维度时 `buildIndex` 抛 `IllegalArgumentException`（不改动旧索引），已建索引后写入维度不符记录使索引失效（`indexClusters` 归 0，重建前不自动挂桶）；
- **TTL**：过期集合读操作返回空；取消 TTL 后数据重新可见（未被 `purgeExpired` 时）。

## 过滤字段配置

默认只给 `kind` / `save_day` / `tags` 建倒排。要按别的字段（`namespace`、`userId` 等）在服务端过滤，两步：

```cangjie
store.setFilterFields(['kind', 'namespace', 'userId'])   // 影响之后的写入
store.rebuildFilterEntries('u1:global')                  // 给已有记录补索引
```

- 名称会去空白、转小写、去重；传空数组直接抛错（空白名单会让所有过滤查询静默返回空）；
- `filterMetaKey` 保存**全部** filters，倒排只覆盖白名单字段，所以换白名单后能重建；
- 分隔符统一用控制字符：`\u0001` 分隔字段与值、`\u0002` 分隔条目——值里带 `;` `=` 也不会被拆坏；
- fhydra 侧读环境变量 `hydra_filterFields`（逗号分隔），启动时调用 `HydraRpc.configure()` → `applyFilterFields`。

**启动自动重建**：`applyFilterFields` 会把白名单与 `h:__sys:filterFields` 里记录的上一份比对，不同就枚举 `hc:` 登记的全部集合逐个 `rebuildFilterEntries`，然后写回新配置。因此改完环境变量重启即可，不需要人工跑重建；配置没变时不做任何扫描。

### 已知限制

| 限制 | 具体表现 | 应对 |
|---|---|---|
| **重建是 O(记录数) 的全量扫描** | `rebuildFilterEntries` 逐条 `get` 记录、删旧倒排、按新白名单重写；集合越大越慢，且期间占用读带宽 | 只在白名单真正变化时触发（配置未变不做扫描）；超大库建议在低峰期改配置，或按集合分批 `rebuildFilterEntries` 自己控制节奏 |
| **重建非原子** | 没有事务/快照：中途崩溃会留下「部分记录已重建、部分仍是旧索引」的中间态 | 配置写回发生在重建**之后**，所以崩溃下次启动仍会判定「配置已变」并重新扫一遍，可自愈；若不想等下次启动，手工再调一次 `applyFilterFields` 即可 |
| **值内的 `,` 会被当作多值分隔符** | `filters = {"tags": "a,b"}` 表示 `a` 或 `b` 两个值（OR），不是单个值 `a,b`；值本身含逗号时会被拆开，导致过滤命中的是拆分后的片段 | 需要「值里有逗号」的字段，换成不含逗号的值（如 `tag_a` / `tag_b`），或把该字段排除在白名单外，改用 payload 侧过滤 |

## 调优参数

默认值集中在 `VectorTuning`（fhydra 请求参数默认值与之相同）：

| 参数 | 默认 | 语义 |
|---|---|---|
| `nprobe` | `DEFAULT_NPROBE = 8` | 基础探测簇数；`<= 0` 回退 8；上限为当前簇数 |
| `nprobeRatio` | `DEFAULT_NPROBE_RATIO = 0.0` | `> 0` 时按 `ceil(簇数 × ratio)` 探测（夹在 1..簇数；`>= 1` 等价全部簇），并覆盖 `nprobe`；`<= 0` 关闭 |
| `exact` | `DEFAULT_EXACT = false` | `true` 跳过 IVF，走与无索引等价的全量精确扫描（`filters` 查询与命名向量本来就精确） |
| `probeTargetCandidates` | `DEFAULT_PROBE_TARGET_CANDIDATES = 0` | `> 0` 时在基础探测簇之外继续按簇心余弦探测，直到累计唯一候选 id 数达标或探完全部簇；`<= 0` 关闭 |
| `kmeansIterations` | `DEFAULT_KMEANS_ITERATIONS = 10` | `buildIndex` 的 k-means 训练轮数；`<= 0` 回退 10 |
| `rebuildGrowthRatio` | `DEFAULT_REBUILD_GROWTH_RATIO = 0.0` | `buildIndex` 自动重建策略；`> 0` 启用并持久化，`<= 0` 关闭并清除 |

- `VectorQuery`（及 `hydra.searchDense`）使用前 4 个检索参数；`buildIndex(collection, clusters!, kmeansIterations!, rebuildGrowthRatio!)` 使用后两个；旧 `buildIndex(collection, clusters!)` 等价 `kmeansIterations=10, rebuildGrowthRatio=0.0`。
- 自动重建策略：构建成功且 `rebuildGrowthRatio > 0` 时写入 `h:{c}:m:ivfGrowth`（比例）、`m:ivfBuiltN`（构建时记录数）、`m:ivfAdded`（初始 `0`）、`m:ivfIter`（归一化轮数）；之后每写入一条**新记录**（覆盖写不计；删除不回退计数）在写完 `ready` 后把 `m:ivfAdded` 加一，当 `新增数 >= 构建时记录数 × ratio`（构建时记录数 > 0）时同步以当前簇数、已存轮数、同一比例重建索引并重置基线。重建失败（如底层混入异维度）保留原索引、清除策略、不阻断写入；空集合构建、`rebuildGrowthRatio <= 0` 重建、维度失效时清除策略。
- 优先级：`nprobeRatio > 0` 覆盖 `nprobe`；`exact=true`、`filters` 非空或命名向量字段不使用 IVF 探测参数。

## 召回率实测

以下为召回优化后的实测结果（`VectorQuery.nprobe` 可配置、带 `filters` 时按过滤命中集精确打分、簇心/维度/写序异常时回退精确扫描）。口径：同一集合先不建索引用 `searchDense` 取暴力 top-10 作为精确基线，再建 IVF 索引取 top-10，统计 ID 重合（`recall@10`；`recall@1` 为第一名一致率；limit=10）。基准用例在 `src/IvfRecall_test.cj`，默认跳过。

| 场景 | n / 维度 | 簇数 k | nprobe | recall@10 | recall@1 |
|---|---|---|---|---|---|
| 带 `filters` 查询（精确打分，不走 IVF） | 任意 | 任意 | 任意 | **1.000**（与暴力过滤结果集合等价） | 1.000 |
| BGE-M3 真实向量，默认参数 | 800 / 1024 | 28（√n） | 8 | 0.747 | 0.740 |
| BGE-M3 真实向量 | 800 / 1024 | 28 | 16 | 0.924 | 0.940 |
| BGE-M3 真实向量 | 800 / 1024 | 28 | 32（全部簇） | 1.000 | 1.000 |
| BGE-M3 真实向量 | 800 / 1024 | 16 | 8 | 0.877 | 0.900 |
| BGE-M3 真实向量 | 800 / 1024 | 16 | 16 | 1.000 | 1.000 |
| 合成隐簇（128 个隐簇） | 2000 / 128 | 44（√n） | 8（默认） | 0.994 | 1.000 |
| 合成隐簇 | 2000 / 128 | 44 | 32 | 1.000 | 1.000 |
| 合成均匀随机（无结构，最不利） | 2000 / 128 | 44（√n） | 8（默认） | 0.461 | 0.500 |
| 合成均匀随机 | 2000 / 128 | 44 | 16 | 0.672 | 0.690 |
| 合成均匀随机 | 2000 / 128 | 44 | 32 | 0.930 | 0.950 |
| 合成均匀随机 | 4000 / 128 | 63（√n） | 8（默认） | 0.362 | 0.400 |
| 合成均匀随机 | 4000 / 128 | 63 | 32 | 0.820 | 0.860 |

- BGE-M3 数据：语料为 fountain 文档 800 个段落（截断至 260 字），查询为 `f_llm/eval/retrieval_queries.tsv` 抽取的 100 条，limit=10；数据文件不随仓库提交。
- 默认 `nprobe=8` 在 k 较大时只探测 `8/k` 的桶，召回随 k 增大而下降（均匀随机 4000 条默认仅 0.362）；提高 `nprobe` 收益直接但候选扫描量线性上升；BGE-M3 k=64 时 `nprobe=32` 为 0.965，均匀随机 k=44 时 `nprobe=32` 为 0.930。
- 带 `filters` 的查询不走 IVF，按过滤命中 id 集精确打分，与暴力过滤结果集合等价（同分不保证顺序），不依赖 `nprobe` 或是否建索引；过滤命中接近全量时耗时接近全量扫描。
- 索引不健康时同样保证精确召回：簇心缺失/损坏回退全量扫描；混合维度构建被拒绝；维度不符写入使索引失效（`indexClusters` 归 0）；写入在 `ready` 前中断由 `recover` 清理，不会留下「已就绪但搜不到」的记录。

复现：

```bash
cd f_hydra
F_HYDRA_RECALL_BENCH=1 cjpm test --filter IvfRecall_test.testIvfRecallBenchmark --show-all-output
F_HYDRA_RECALL_EMBEDDINGS=/tmp/hydra_bge_bench.bin cjpm test --filter IvfRecall_test.testIvfRecallEmbeddings --show-all-output
```

`F_HYDRA_RECALL_EMBEDDINGS` 指向二进制向量文件（格式见 `src/IvfRecall_test.cj` 顶部注释）；合成数据基准无需外部文件。

## 版本

| 版本 | 内容 |
|---|---|
| v0.1 | collection/record、f_store 落盘、暴力 dense |
| v0.2 | 稀疏倒排 + 权重累加 |
| v0.3 | colbert 落盘 + max-sim 重排 |
| v0.3.1 | f32 二进制 + colbert 64KB 分片 |
| v0.4 | IVF-Flat（k-means + nprobe + 增量挂桶） |
| v0.5 | 两阶段写、崩溃恢复、TTL、导出 |
| v0.5.1 | 过滤索引（kind / save_day / tags） |
| v0.6 | 方案 C：一条记录多命名 dense + saveTime 排序 |
| v0.6.1 | 过滤字段白名单可配置（`setFilterFields` / `rebuildFilterEntries`），meta 保存全部 filters |
| v0.6.2 | 白名单变更启动自动重建（`applyFilterFields`）、meta 分隔符统一为控制字符、集合登记 `hc:` |

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`FStoreVectorStore`（class）、`SparseQuery`（class）、`VectorCodec`（class）、`VectorHit`（class）、`VectorMath`（class）、`VectorQuery`（class）
- `FStoreVectorStore`：`DEFAULT_FILTER_FIELDS`（let）、`close`（func）、`collections`（func）、`idsFiltered`（func）、`rebuildAllFilterEntries`（func）、`storedFilterFields`（func）
- `SparseQuery`：`let tokens: HashMap<Int64, Float64>`
- `VectorCodec`：`decodeColbert`（func）、`decodeDense`（func）、`encodeColbert`（func）、`encodeColbertParts`（func）、`encodeDense`（func）
- `VectorHit`：`let score: Float64`
- `VectorMath`：`cosine`（func）
