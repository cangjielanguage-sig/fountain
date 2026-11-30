# fhydra 模块审查报告（第 1/1 部分）

- **审查日期**：2026-11-28（全量补齐轮）
- **模块路径**：`fhydra`（6 个 `.cj` + 4 个 `.md`，共 10 个文件）
- **基线**：工作区快照（master 与 sts/1.3.x 同一提交 `120fd2542`，`git diff` 为空）⇒ 全部问题记「存量」
- **审查重点**：与 `f_hydra` 的职责边界与重复实现、RPC 契约与 `doc/fhydra-design.md` 一致性、鉴权（`HydraAuth`）与配置（`HydraConfig`）正确性、死代码、重复逻辑、并发安全、README 覆盖
- **报告版本**：v1（本文件是 `parts/fhydra.part1.md`，供主 Agent 合并为 `docs/review/2026-11-28/fhydra_v2.md`）

## 发现

### [严重][存量] colbert 向量没有任何写入入口，`hydra.rerank` 恒返回 0 分

- **位置**：`fhydra/src/HydraParams.cj:25`（`UpsertParam` 字段表）、`fhydra/src/HydraRpc.cj:227`（`recordOf` 构造 `VectorRecord`）、`fhydra/src/HydraRpc.cj:158`（`rerank`）
- **来源**：存量（快照模式无基线）
- **判据**：review-checklist §14.1「承诺了但没实现」/ §3「契约承诺有行为，实现为空」
- **证据**：静态确定 —— `UpsertParam`（`HydraParams.cj:25-47`）只有 `dense` / `denseB64` / `titleDense` / `contentDense` / `tokenIds` / `weights`，**没有 `colbert` / `colbertB64`**；`recordOf`（`HydraRpc.cj:212-231`）调用 `VectorRecord(id, payload, dense, sparse:, filters:, vectors:, saveTime:)` 时没传 `colbert`，而 `f_hydra/src/VectorModels.cj:40` 的 `colbert!` 默认是空数组；`f_llm/src/store/hydra/HttpTransport.cj:82-86` 构造的 upsert 请求体同样不含 colbert。`store.rerank` 走 `FStoreVectorStore.maxSim`（`f_hydra/src/FStoreVectorStore.cj:1050-1053`），文档侧为空直接返回 `0.0`。
- **描述**：`README.md:35-37` 与 `doc/fhydra-jsonrpc-api.md:81` 都把 `rerank` 列为可用方法，但经 JSON-RPC 写入的记录 colbert 恒为空，`rerank` 对每个候选都打 0 分；`sortDesc` 是稳定插入排序（`f_hydra/src/FStoreVectorStore.cj:1068-1078`），于是返回顺序退化为入参 `ids` 顺序，方法"能调通但没有任何重排效果"。除 `export` 复制已有记录外，没有任何路径能产生 colbert 数据，属于承诺的功能不可达。
- **建议**：`UpsertParam` 增加 `colbert: Array<Array<Float64>>` 与 `colbertB64`（f32 小端 + length 前缀，与 `f_hydra` 的 `VectorCodec.encodeColbertParts` 对齐），`recordOf` 透传；若 v1 有意不开放 colbert，则从 `README.md` / `doc/fhydra-jsonrpc-api.md` 删除 `rerank` 或明确标注"需另建通道写入 colbert，当前不可用"。

### [一般][存量] `hydra.health` 把 JSON 文本当普通字符串返回，响应被双重编码

- **位置**：`fhydra/src/HydraRpc.cj:52-55`
- **来源**：存量
- **判据**：review-checklist §13「API / 返回值与文档不符」、§14.1「承诺了但实现不符」
- **证据**：静态确定 —— 宏展开把返回值交给 `JsonRpcArgs.toJson`（`f_jsonrpc/src/macros/JsonRpc.cj:171-172`），该函数用 `JsonValue.from(value.toData())`；`String <: DataFields<String>` 的 `toData()` 返回 `DataString`（`f_data/src/base/DataString.cj:43-46`），`JsonValue.from` 对 `DataString` 产出 `JsonString`（`f_data/src/json/ExtendJson.cj:60-70`）。因此结果是 `"result": "{\"status\":\"ok\",\"version\":\"1.3.17\"}"`。
- **描述**：`README.md:41` 把返回值约定为对象，`doc/fhydra-jsonrpc-api.md:67` 也写 `{"status":"ok","version":"1.3.17"}`，实际客户端拿到的是一个字符串，需要再解一次 JSON；健康检查/版本协商（设计 §5 提到启动校验版本）按文档实现会直接失败。`scripts/e2e.sh` 只打印响应不做断言，所以没暴露。
- **建议**：返回 `HealthDto { status, version }`（`@DataAssist[fields props]`），与其它方法统一走 DTO 序列化。

### [一般][存量] `upsertBatch` 与 `upsert` 校验规则不一致，且批量写非原子

- **位置**：`fhydra/src/HydraRpc.cj:69-84`（对比 `:58-66`）
- **来源**：存量
- **判据**：review-checklist §2「近似重复 —— 其中一块少了边界判断」、§11「错误处理缺失」、§14.1「只做了一半的分支」
- **证据**：静态确定 —— 单条 `upsert` 的判空条件是 `dense.isEmpty() && titleDense.isEmpty() && contentDense.isEmpty()`（`:61`），批量 `upsertBatch` 只有 `dense.isEmpty()`（`:77`）。`README.md:42` 明确 `upsert` 接受 `titleDense`/`contentDense`。
- **描述**：两个后果：(1) 只带命名向量的记录单条能写、批量必报 `record X: dense/denseB64 is required`，与 README 承诺冲突；(2) 循环里先写若干条再抛错（`:80-81`），调用方收到错误但库中已落一半数据，失败语义既不是全成功也不是全失败（`upsert` 本身幂等，重试能收敛，但"报错=没写入"的直觉不成立）。
- **建议**：抽出 `validateRecord(param)` 供两处共用（判空条件与错误文案参数化），并在批量入口先整体校验一遍再落库；若要保留"边校验边写"，在错误消息里回传已写入条数。

### [一般][存量] 写路径对 `tokenIds`/`weights` 长度不一致静默截断，与 `searchSparse` 的严格校验相反

- **位置**：`fhydra/src/HydraRpc.cj:221-226`（对比 `:121-123`）
- **来源**：存量
- **判据**：review-checklist §11「错误处理缺失或静默」、§2「近似重复导致的行为漂移」
- **证据**：静态确定 —— `recordOf` 的循环是 `for(index in 0..param.tokenIds.size){ if(index < param.weights.size){ sparse[...] } }`，两个方向都会丢：`weights` 更长时多余权重被丢弃，`tokenIds` 更长时尾部 token 被丢弃；`searchSparse` 对同一类输入直接 `throw JsonRpcException(BAD_PARAMS, 'tokenIds and weights must have the same length')`。
- **描述**：调用方传错数组长度时写入成功但 sparse 向量少了一半，后续召回静默变差，没有任何错误或日志可追；查询侧却是硬报错，同一份数据两种行为。
- **建议**：`upsert`/`upsertBatch` 入口统一做 `tokenIds.size == weights.size` 校验并复用 `searchSparse` 的错误文案；若想"尽力写入"，至少返回写入的 sparse token 数并在错误消息里说明。

### [一般][存量] 参数边界几乎未校验：`ids` 的负 offset 直接进存储层、`limit` 无上限、`collection`/`id` 可为空

- **位置**：`fhydra/src/HydraRpc.cj:143-156`（`ids`）、`:58-66` / `:87` / `:96`（`collection`、`id`）；`fhydra/src/HydraParams.cj:107-125`
- **来源**：存量
- **判据**：review-checklist §11「边界差一 / 越界」「空集合 / 空串未处理」、§10 正确性
- **证据**：静态确定（offset 的越界表现待确认）—— `ids` 把 `param.offset` / `param.limit` 原样传给 `store.ids` / `store.idsFiltered`；`f_hydra/src/FStoreVectorStore.cj:377-381`（`idsFiltered` 为 `:433-437`）用 `var index = offset` 后直接 `all[index]`，没有下界保护。`limit` 只在存储层判 `<= 0`，没有上限。空 `id` 时 payload key 恰为 `h:{c}:d:`，与 `payloadPrefix` 完全相同，`count`/`ids`（`f_hydra/src/FStoreVectorStore.cj:302-316`、`353-366`）会把它当成 id 为 `""` 的一条就绪记录；空 `collection` 会产生 `h::…` 键。
- **描述**：`hydra.ids` 的 `offset < 0` 会走到 `all[offset]`，按 `ArrayList` 的负索引语义要么抛越界（被 `JsonRpcServer` 兜成 `-32603 Internal error`，`f_jsonrpc/src/server/JsonRpcServer.cj:214-217`），要么返回错误分页；两种都不是 `-32602`，调用方无法区分"参数错"和"服务内部错"。空 `id` 写入后无法通过正常分页排查，且 `recover` 会把它当合法记录保留。
- **建议**：入口统一校验 `collection` 非空、`id` 非空、`offset >= 0`、`0 < limit <= 上限`（建议与 `ids` 默认 100 对齐，例如 1000）、`clusters >= 0`（`doc/fhydra-jsonrpc-api.md:143` 已承诺 `clusters<0` → `-32602`，但 `:167` 未校验）；错误统一用 `BAD_PARAMS`。

### [一般][存量] `hydra_filterFields` 与 `filtersOf` 的三字段硬编码冲突，按注释示例配置会让过滤查询静默全空

- **位置**：`fhydra/src/HydraConfig.cj:39`（示例）、`:43-59`；`fhydra/src/HydraRpc.cj:233-245`（`filtersOf`）
- **来源**：存量
- **判据**：review-checklist §11「语义与注释不符」、§14.1「接线缺失」、§2「领域知识被复制到传输层」
- **证据**：静态确定 —— `HydraConfig.filterFields()` 允许任意字段（注释示例 `kind,namespace,userId`），`applyFilterFields` 会把它设为 `FStoreVectorStore.indexedFields`（`f_hydra/src/FStoreVectorStore.cj:547-559`、`520-535`）；但 `filtersOf` 只可能产出 `kind` / `save_day` / `tags` 三个键，`UpsertParam` 也没有 `namespace` / `userId` 字段。`FStoreVectorStore.allowedIds` 对不在白名单的字段直接返回空集合（`f_hydra/src/FStoreVectorStore.cj:736-744`）。
- **描述**：按注释示例配置 `hydra_filterFields=kind,namespace,userId` 后，白名单变成这三个名字，`save_day` / `tags` 不再是可索引字段；任何带 `saveDay` 或 `tags` 的 `searchDense`/`searchSparse` 都会 0 结果，且不报错。这个配置项在本模块里没有任何合法取值能扩展过滤能力（只能收窄），是一个"配了就更差"的开关，而唯一说明它的地方给的是错误示例。
- **建议**：`HydraConfig.filterFields()` 只接受白名单内的名字并对其取交集（或直接删掉该配置，固定用 `FStoreVectorStore.DEFAULT_FILTER_FIELDS`）；若要支持 `namespace`/`userId`，需同时给 `UpsertParam`/`SearchParam` 加字段并让 `filtersOf` 产出它们，属于接口扩展而不是配置项。

### [一般][存量] 配置读取绕过 `f_config`：`hydra_*` 不支持命令行参数，也不支持敏感配置加密

- **位置**：`fhydra/src/HydraConfig.cj:26`（`dataPath`）、`:32`（`secret`）、`:61-71`（`getVar` → `std.env.getVariable`）
- **来源**：存量
- **判据**：`references/fountain-baseline.md` §5「配置走 `f_config` 读取；不要散落的 `std.env`」；review-checklist §10 设计合理性
- **证据**：静态确定 —— `HydraConfig.getVar` 只用 `std.env.getVariable`；同一进程里的 `mvc_port` 走 `MVCConfig` → `Config.getValue`（`f_mvc/src/MVCConfig.cj:197-200`），而 `f_config.Config` 明确支持"环境变量 + 命令行参数，命令行参数覆盖环境变量"并支持 SM4 加密的敏感配置（`f_config/src/Config.cj:24-38`）。`fhydra/cjpm.toml:2` 声明了 `fountain::f_config` 依赖，但 `src/` 里没有任何文件 import 它。
- **描述**：启动方式出现不对称：`-mvc_port=18081` 这类命令行参数生效，`-hydra_secret=...` 不生效（只能靠环境变量）；共享密钥无法使用 `f_config` 的加密配置通道，只能明文放环境变量。与 fountain 统一配置约定不一致，也让运维排障时"为什么端口能改、密钥不能改"无法解释。
- **建议**：`HydraConfig` 改用 `f_config.Config.getString(key)`（保留"空串视为未配置"的语义），删除 `std.env` 直读；这样也顺带用上已声明的 `f_config` 依赖。

### [一般][存量] `get` 不回传 filters，元数据只能写不能读，往返会丢 `kind`/`save_day`/`tags`

- **位置**：`fhydra/src/HydraResults.cj:51-67`（`RecordDto` 无 filters 字段）、`fhydra/src/HydraRpc.cj:296-319`（`recordDto` 丢弃）
- **来源**：存量
- **判据**：review-checklist §11「契约与实现不符」、§14.1「只做了一半」；`f_hydra` 的 `get` 本身是回传 filters 的（`f_hydra/src/FStoreVectorStore.cj:128-131`）
- **证据**：静态确定 —— `f_hydra` 的 `VectorRecord.filters` 在 `get` 时被 `readFilters` 还原，`HydraRpc.recordDto` 只复制 dense / titleDense / contentDense / sparse / colbert / saveTime，不写 filters；`RecordDto` 也没有对应字段。`f_llm/src/store/hydra/HttpTransport.cj:114-117` 读回后重建 `VectorRecord` 时同样不带 filters。
- **描述**：调用方无法通过 `hydra.get` 得知一条记录当前挂在哪些过滤值上，任何"读-改-写"式迁移（`get` → 改 payload → `upsert`）都会把 `kind`/`save_day`/`tags` 清空——覆盖写会先删旧过滤索引（`f_hydra/src/FStoreVectorStore.cj:63`），再按新记录（filters 为空）重建，于是该记录从所有过滤倒排里消失。`scripts/conformance.sh` 走的是 f_llm 客户端，客户端从不发送 filters，因此现有冒烟/一致性脚本覆盖不到这条路径。
- **建议**：`RecordDto` 增加 `kind` / `saveDay` / `tags`（或 `filters: HashMap<String,String>`）并由 `recordDto` 从 `record.filters` 回填；同步更新 README 的返回结构表。

### [一般][存量] 所有请求共享一个 `static store`，每个方法在独立线程执行；同 id 覆盖写可被读到中间态

- **位置**：`fhydra/src/HydraRpc.cj:34`（`private static let store`）、`:57-94`（`upsert` 多键写）
- **来源**：存量
- **判据**：review-checklist §12.1「共享可变状态无保护」「发布逸出」「迭代与修改并发」；§11 并发正确性
- **证据**：待确认（依赖 f_hydra 的线程安全契约）—— 共享路径确定：`f_jsonrpc` 对每个带超时的 `@JsonRpcMeta` 方法都 `spawn` 一个线程执行（`f_jsonrpc/src/server/JsonRpcServer.cj:286-292`），17 个方法都有超时注解，因此所有 RPC 并发跑在同一进程的这个 `store` 上；`FStoreVectorStore` 没有线程安全声明，且 `upsert`（`f_hydra/src/FStoreVectorStore.cj:57-94`）是"删旧倒排/旧 colbert/旧过滤索引 → 写 payload/dense/sparse → 写 ready"的多键序列，**覆盖写时不会先清 ready**。缺的信息：`f_store` 的并发保证只覆盖单键（`f_store/src/Store.cj:17-23` 声明 add/remove/get 无锁路径），多键原子性没有任何保证；也无法确认 f_llm 是否存在同 id 并发写。
- **描述**：两个请求线程同时 upsert 同一个 id 时，读路径（`isReady` → 读 payload/dense）可能落在"旧 ready 仍在、payload 已换、sparse 倒排已删"的窗口里，返回新 payload + 旧/空向量；`remove` 与 `upsert` 交错还会留下孤儿键（`remove` 不区分版本）。这是服务端并发语义缺失，不是单纯的性能问题。
- **建议**：在 `fhydra` 层给同一 `collection+id` 的写操作加分段锁（按 key 哈希），或要求 `f_hydra` 提供"先清 ready 再覆盖写"的原子覆盖语义；无论哪种，都要在 README 写明"同一 id 的并发写语义"，并补一个多线程写同一 id 的压力用例。

### [一般][存量] `doc/fhydra-jsonrpc-api.md` 多处与实现不符，示例请求跑不通

- **位置**：`fhydra/doc/fhydra-jsonrpc-api.md:3`、`:5`、`:13`、`:18`、`:35`、`:37-43`、`:45-53`、`:87-88`、`:93`、`:100-113`、`:143`、`:152`、`:166-172`
- **来源**：存量
- **判据**：review-checklist §13「API / 配置 / 默认值与源码不符」「示例代码不能用」
- **证据**：静态确定，逐条对照：
  - `:5` 写"服务端 = fhydra（动态库 + `fboot run`）"、`:13` 写 `fboot run --dylibPattern`，与 `:18`「自带 main」及 `fhydra/cjpm.toml:17`（`output-type = "executable"`）矛盾，且 `main.cj` 是唯一入口；
  - `:37-43` 把 sparse 定义成 `"sparse": {"124084": 0.26}` 对象，实现只接受 `tokenIds` + `weights` 两个数组（`HydraParams.cj:87-88`、`HydraRpc.cj:121`）；
  - `:45-53` 把 filters 定义成嵌套对象 `"filters": {...}`，`SearchParam`/`SparseParam` 是扁平的 `kind`/`saveDay`/`tags`（`HydraParams.cj:76-78`、`:90-92`），只有 `IdsParam` 有 `filters` 字段（`:112`）；
  - `:93` 写"`hydra.get` 对未就绪/已删除/过期一律返回 `"null"`"，实现返回 `found=false` 的完整对象（`HydraRpc.cj:89-92`、`HydraResults.cj:49`），README `:41` 也是 `found` 语义；
  - `:100-113` 的 upsert 示例既没有 `param` 包裹（`:87-88` 自己要求包裹），又使用 `sparse`/`colbert`/`filters` 三个不存在的字段，还声称返回 `{"ok":true}`（实现返回 `true`，`HydraRpc.cj:65`）；
  - `:143` 声明 `clusters<0` → `-32602`，`:167` 未校验（`IvfIndex.build` 对 `requested <= 0` 一律按 `√n` 处理，`f_hydra/src/IvfIndex.cj:87`）；
  - `:152`「FhydraVectorStore（待实现）」已实现（`f_llm/src/store/hydra/ContentStore.cj:255` 注册 `fhydra`）；`:166-172` 五个"待确认项"在实现里都已落定（鉴权用 `X-Hydra-Key`、denseB64 已支持、upsertBatch 已有、health 走 JSON-RPC、自带 main）；`:3` 状态仍是"待确认（确认后才写服务端）"。
- **描述**：这是面向调用方的接口清单，按它写客户端会直接 422/方法名对不上；`scripts/e2e.sh` 用的是"正确写法"（`param` 包裹、扁平 kind），说明文档没跟着实现更新。
- **建议**：以 `fhydra/src/HydraParams.cj` / `HydraResults.cj` 为准重写 §2–§4 与示例，状态改为"已实现（对应 v1.3.x）"，删掉已解决的待确认项；`clusters` 要么补校验、要么从错误表移除。

### [一般][存量] `doc/fhydra-design.md` 整篇仍是 HTTP `/v1` REST 设计（含配置键），与当前 JSON-RPC 实现整体漂移

- **位置**：`fhydra/doc/fhydra-design.md:284-296`（§3 HTTP API）、`:388-391`（`Authorization: Bearer`）、`:408-426`（§5 `FhydraVectorStore` HTTP 客户端）、`:432-442`（`fhydra_port` / `fhydra_path` / `fhydra_auth_token` / `fhydra_timezone` / `fhydra_max_records`）、`:216-217`（`kind_weights`）、`:241-246`（save_day UTC 归一 + 非白名单字段 400）、`:265`（tag ≤8 个/≤32 字符/转小写）、`:370-386`（Markdown+zip 导出）、`:469-483`（§8 决策记录）
- **来源**：存量
- **判据**：review-checklist §13「文档过期」「规格与实现漂移」、§14.1「承诺了但没实现」
- **证据**：静态确定 —— `fhydra` 只注册了 `hydra.*` JSON-RPC 方法（`HydraRpc.cj:32`），没有 `/v1/*` 路由、没有 Bearer 鉴权（鉴权是 `X-Hydra-Key`，`HydraAuth.cj:36`）、没有 zip 导出；配置键完全对不上（实现读 `hydra_dataPath` / `hydra_secret` / `hydra_filterFields` + `mvc_port`，见 `HydraConfig.cj:25-45`）。§8「决策记录（2026-10-28 定稿）」里 `kind_weights`、`tags_any`（`:262-263`）、tag 上限、`fhydra_max_records`、`fhydra_timezone` 启动日志（`:443-449`）在 `src/` 中搜不到任何实现。
- **描述**：文档只在 `:16` 补了一句"2026-10-31 由 f_mvc 改为 f_jsonrpc"，其余章节没跟着改。读者按 §5 的 `FhydraVectorStore(baseUrl, token)` 或 §6 的配置键部署会完全失败；§8 标"定稿"的语义（权重、tag 上限、时区归一）与实际能力不符，容易让调用方以为服务端会替他做时区换算与 tag 校验。是否补齐这些语义属于产品决定（当前 v1 可能是有意裁剪），但文档必须标注"未实现/仅设计"。
- **建议**：把 §3/§5/§6 重写为 JSON-RPC 契约（或直接删除、指向 `fhydra-jsonrpc-api.md`），§8 逐条加"已实现/未实现（v1 范围外）"标记；`kind_weights`、`save_day` 时区、tag 上限三项若要保留承诺，需在 `HydraRpc`/`HydraConfig` 落地并补测试。

### [一般][存量] README 完全没记录 `HydraConfig` 与 `hydra_filterFields`

- **位置**：`fhydra/README.md:73-91`（"其他公开 API"）、`fhydra/README_en.md:72-90`
- **来源**：存量
- **判据**：review-checklist §14.2「公开 API 未文档化」「关键配置完全无文档」
- **证据**：静态确定 —— `HydraConfig`（`HydraConfig.cj:24`）是 `public class`，含 `KEY_HEADER`、`dataPath`、`secret`、`filterFields` 共 4 个公开声明，README 的模块级清单（`:77`）里没有任何一项出现；`hydra_filterFields` 在两份 README 中全仓检索为零命中，只在 `HydraConfig.cj:39` 的注释和 `main.cj:26` 的注释里出现。`HydraAuth.UNAUTHORIZED`（`HydraAuth.cj:28`）同样未记录。
- **描述**：`hydra_filterFields` 是唯一能改变过滤索引布局的运维开关（且按上一条发现误配会让过滤全空），却没写进 README；`README.md:11-13` 的启动示例只给了 `hydra_dataPath` / `hydra_secret` / `mvc_port`，读者不知道还有第三个 `hydra_` 配置。
- **建议**：README 增加"配置项"表（键 / 默认值 / 作用 / 误配后果），把 `hydra_filterFields` 的合法取值（`kind`/`save_day`/`tags`）与"改白名单会在启动时重建全部集合倒排"写清；"其他公开 API"补 `HydraConfig` 与 `HydraAuth.UNAUTHORIZED`，中英同步。

### [轻微][存量] 死代码 `hitsJson` / `jsonQuote`，且 `jsonQuote` 的逐字节写法会破坏 UTF-8

- **位置**：`fhydra/src/HydraRpc.cj:284-294`（`hitsJson`）、`:321-340`（`jsonQuote`）、`:26-31`（类注释）
- **来源**：存量
- **判据**：review-checklist §1「无调用者」、§11「语义与注释不符」
- **证据**：静态确定 —— 全仓 grep `hitsJson` 只有定义处一行命中；`jsonQuote` 只被 `hitsJson` 调用，`jsonQuote` 自身再无其它引用；`hitsDto`（`:276-282`）才是三处检索方法的实际序列化路径。
- **描述**：两个函数是"复合结果以 JSON 字符串返回"方案的残留（类注释 `:29` 仍这么写，但 17 个方法里除 `health` 外全部返回 DTO 对象）。`jsonQuote` 本身也不正确：它用 `String.fromUtf8([ch])` 逐字节拼接（`:336`），UTF-8 多字节字符会被拆成非法单字节序列——`f_llm/src/store/hydra/HttpTransport.cj:240-245` 的 `esc` 注释专门写了这个问题；同时它只转义 `"` `\` `\n` `\r` `\t`，其它 `<0x20` 控制字符（例如 payload 里的 `0x01` 分隔符）会原样输出成非法 JSON。现在因为无人调用才没出事。
- **建议**：直接删除 `hitsJson` + `jsonQuote`，并把类注释改成"复合结果以 DTO 对象返回，由 `@DataAssist` 序列化"；若将来确实需要手写 JSON，按 f_llm `esc` 的"整串累积再 `fromUtf8`"写法实现，并覆盖控制字符。

### [轻微][存量] 重复逻辑：upsert 管线两份、`X-Hydra-Key` 字面量两处、f32-LE-base64 编解码三处、JSON 转义两处

- **位置**：`fhydra/src/HydraRpc.cj:58-84`（upsert/upsertBatch）、`:233-245`（`filtersOf` 硬编码三字段 vs `f_hydra/src/FStoreVectorStore.cj:488` 的 `DEFAULT_FILTER_FIELDS`）、`:255-274`（`decodeDenseB64`）、`fhydra/src/HydraConfig.cj:25`（`KEY_HEADER`）
- **来源**：存量
- **判据**：review-checklist §2「字面量复制」「只改类型名」「换算复制」；§2 要求点名语义差异
- **证据**：静态确定 ——
  - `upsert` 与 `upsertBatch` 的循环体是同一套 `denseOf → 判空 → recordOf → store.upsert`，差异只有判空条件与批量上限（差异已在上面单列为缺陷，不建议简单合并成一句）；
  - `'X-Hydra-Key'` 在 `HydraConfig.cj:25` 与 `f_llm/src/store/hydra/HttpTransport.cj:41` 各写一次，客户端/服务端靠字面量对齐，改名即 401；
  - f32 小端数组的编解码出现三份：`f_hydra/src/VectorCodec.cj`（带 count 头，落盘格式）、`f_llm/src/store/hydra/HttpTransport.cj:287-301`（`VectorCodecLike.encode`，无线头）、`fhydra/src/HydraRpc.cj:255-274`（无线头解码）——`doc/fhydra-jsonrpc-api.md:91` 明确"不带 count 头"，这是一个跨模块的线上格式，却由使用方各自实现；
  - JSON 转义两份：`fhydra/src/HydraRpc.cj:321-340`（已死）与 `f_llm/src/store/hydra/HttpTransport.cj:246-275`。
- **描述**：`fhydra` 与 `f_hydra` 的职责边界总体是清晰的（本模块只做传输/鉴权/参数校验，不碰键布局、倒排、IVF、余弦计算），但把两处 `f_hydra` 的领域知识搬进了传输层：过滤字段的三件套名字（本应与 `DEFAULT_FILTER_FIELDS` 同源）、denseB64 的字节布局（本应是 `f_hydra` 的线上编码能力）。这直接导致上面两条缺陷（配置白名单与 `filtersOf` 冲突、colbert 格式缺失时无人兜底）。
- **建议**：把"denseB64/colbertB64 编解码"上移到 `f_hydra`（`VectorCodec` 增加 `encodeDenseB64`/`decodeDenseB64`，头注释写明与落盘格式的差异），`fhydra` 与 `f_llm` 都调它；`filtersOf` 的字段名改为引用 `FStoreVectorStore.DEFAULT_FILTER_FIELDS` 的常量；`X-Hydra-Key` 由 `f_hydra` 或一个共享常量模块导出。

### [轻微][存量] `configure()` 冗余绑定，注释与 `applyFilterFields(rebuild=true)` 的实际行为相反

- **位置**：`fhydra/src/HydraRpc.cj:40-50`
- **来源**：存量
- **判据**：review-checklist §1「局部变量赋值后未被读取」、§11「注释承诺 A，实现做 B」
- **证据**：静态确定 —— `let rebuilt = store.applyFilterFields(...)` 之后立刻 `let _ = rebuilt`，返回值没有任何用途；`:43-45` 注释说"只影响新写入的记录；已有数据要换白名单时，需另调 `rebuildFilterEntries(collection)` 重建倒排"，但 `applyFilterFields` 默认 `rebuild: Bool = true`，白名单与持久化值不同时会自己调 `rebuildAllFilterEntries()`（`f_hydra/src/FStoreVectorStore.cj:547-559`）。
- **描述**：注释把"需要手动重建"说成前提，实际启动时就会全量重建（而且是在 `MVCStarter.initialize()` 之前同步做，见 `main.cj:27-29`）；运维按注释理解会以为换白名单后旧数据查不到是正常的。冗余绑定本身无害，但掩盖了"启动期有重活"这个事实。
- **建议**：去掉中间变量，直接 `store.applyFilterFields(HydraConfig.filterFields())`；注释改为"白名单变化时启动期会同步重建全部集合的过滤倒排（耗时随记录数增长），无需另调 `rebuildFilterEntries`"。

### [轻微][存量] `health` 硬编码版本 `1.3.17`，与 `cjpm.toml` 的 `1.3.2021` 不一致

- **位置**：`fhydra/src/HydraRpc.cj:54`；`fhydra/cjpm.toml:20`；`fhydra/doc/fhydra-jsonrpc-api.md:67`
- **来源**：存量
- **判据**：review-checklist §13「文档 / 默认值与源码不符」、§14.2「版本与命令过期」
- **证据**：静态确定 —— 包版本是 `1.3.2021`（与根 `cjpm.toml:55` 一致），响应里写死 `1.3.17`，文档再把这个字面量抄了一遍。仓库里 `.worktrees` 下的旧版本才是 `1.3.17`。
- **描述**：版本号是健康检查/版本协商的唯一依据（设计 §5 提到启动校验主版本），写死后每次发版都要手改，且已经与实际版本脱节；调用方按它判断兼容性会得到错误结论。
- **建议**：用构建期常量（`f_version` 模块或 `cjpm` 注入的包版本）生成，文档改为"随包版本"。

### [轻微][存量] README 方法数写 16（实为 17）、公开字段清单不全、TTL 语义未文档化

- **位置**：`fhydra/README.md:33`、`:35-37`、`:77-91`；`fhydra/README_en.md:32`、`:34-36`、`:76-90`
- **来源**：存量
- **判据**：review-checklist §13（数字与实现不符）、§14.2（示例覆盖不足）
- **证据**：静态确定 —— 标题写"方法（16）"，紧随其后的列表有 17 个名字（`health`/`upsert`/`upsertBatch`/`get`/`remove`/`searchDense`/`searchSparse`/`rerank`/`count`/`ids`/`buildIndex`/`indexClusters`/`recover`/`setTtl`/`ttl`/`purgeExpired`/`export`），`@JsonRpc` 宏也注册了 17 个（`HydraRpc.cj:52-208`）。"其他公开 API"里 `UpsertParam` 只列了 `collection`/`kind`/`saveDay`/`tags` 四个字段（`:91`），漏掉 `id`/`payload`/`dense`/`denseB64`/`titleDense`/`contentDense`/`saveTime`/`tokenIds`/`weights`；`HitDto` 只列 `score`；`SearchParam` 漏 `dense`/`denseB64`。`setTtl` 的 `seconds=0` 立即过期、负数取消（`f_hydra/src/FStoreVectorStore.cj:336-344`）在两份 README 中都没有说明。
- **描述**：这份"其他公开 API"看着像自动生成的半成品，按它认识 `UpsertParam` 会以为只能写集合名和三个过滤值；TTL 的 0/负数语义是唯一能"取消过期"的手段，不写就只能靠读源码。
- **建议**：修正方法数；把 `UpsertParam`/`SearchParam`/`HitDto` 的字段补全（或删掉这节、只指向 `doc/fhydra-jsonrpc-api.md`）；TTL 三种取值补一行说明；中英同步。

### [轻微][存量] `f_config` / `f_log` 是死依赖，服务没有任何日志（含设计要求的启动日志）

- **位置**：`fhydra/cjpm.toml:2`、`:6`；`fhydra/src/*.cj` 全部 import 列表
- **来源**：存量
- **判据**：review-checklist §1「未使用的 import / 依赖」、§10 可维护性；`references/fountain-baseline.md` §6「日志走 `f_log`」
- **证据**：静态确定 —— `fhydra/src` 的 6 个文件没有任何 `import fountain::f_config` 或 `fountain::f_log`（`main.cj` 只 import `MVCStarter`），`cjpm.toml` 却声明了这两个依赖；全模块没有一处日志调用，`main.cj` 启动时既不打印数据目录、也不打印生效配置。设计文档 `:443-449` 还要求启动打印一行时区信息（`[timezone] effective=… source=…`），实现里没有对应代码。
- **描述**：服务以进程方式部署，出问题只能看 `f_jsonrpc` 的错误日志（`JsonRpcServer.cj:215`），“用哪个数据目录、密钥有没有配、白名单有几个字段、倒排重建了多少条”这些启动期信息全部不可见；`f_log` 依赖白挂着也会让构建多链一个无用的动态库。
- **建议**：`main` 启动时用 `f_log` 打印数据目录、白名单、重建条数（`configure()` 的返回值正好可用），异常退出打印原因；删掉 `f_config`/`f_log` 中真正不用的依赖（若按上一条改用 `f_config`，则只删 `f_log` 或真的用起来）。

> 存量缺陷共 18 条，是否纳入修复待用户决定；本报告不代替用户拍板。

## 优化可行性方案

### [堆内存] `recordDto` 逐元素复制向量，单次 `get` 多分配约 24KB

- **现状**：`recordDto`（`fhydra/src/HydraRpc.cj:296-319`）对 `dense`（1024 维）、`titleDense`、`contentDense`、`tokenIds`/`weights` 逐个 `add` 进 DTO 的 `ArrayList`；按设计文档 `:37` 的 1024 维算，一条记录三个向量就是 3×1024×8B ≈ 24KB 的额外存活对象，生命周期覆盖整个 JSON 序列化过程。`hitsDto`（`:276-282`）与 `ids`（`:152-154`）同样逐元素搬。
- **方案**：DTO 字段改为 `Array<Float64>`/`Array<String>`（或保留 `ArrayList` 但用批量构造 `ArrayList<Float64>(record.dense)`），让 `f_hydra` 已解码好的数组直接持有，不做元素级复制。
- **预期**：单次 `get` 少一次 24KB 量级的分配与后续 GC 扫描（对象数从 ~4096 降到 3）；`ids` 少一次 `n` 元素的 `ArrayList` 增长。
- **代价**：DTO 字段类型变更属于公开契约变更（`RecordDto`/`HitsDto`/`IdsDto` 在 README 与 f_llm 的 `RecordDto2` 里都有镜像），需要同步 `f_llm/src/store/hydra/HttpTransport.cj:357-387`；`ArrayList` → `Array` 对 JSON 序列化无影响（`@DataAssist` 两者都支持）。
- **验证**：固定 1k 条 1024 维记录、`-O2`、200 QPS 压 `hydra.get` 60s，对照 `getAllocatedHeapSize()` 增量与 GC 次数中位数。
- **证据状态**：`无基线（待验证，不进 tasks）` —— 24KB/条是按维度静态推算，没有实测分配量。

## 待验证假设

| # | 假设 | 位置 | 缺什么数据 | 怎么采 |
| --- | --- | --- | --- | --- |
| 1 | `hydra.ids` / `hydra.export` 在万级集合上会因 `f_hydra.ids` 的"全量物化 + 插入排序"超时（`ids` 每次调用 O(n²)，`export` 每 100 条翻一页 = 每页再排一次） | `fhydra/src/HydraRpc.cj:143`、`:176`；根因 `f_hydra/src/FStoreVectorStore.cj:353-383` | 不同 n 下单次 `ids` 的耗时与自占比 | `cjprof record` 跑 `hydra.ids`（n = 1k / 1万 / 10万，limit=100）与 `hydra.export`（1 万条），记录中位数与 P95；同时看 2s 超时注解是否触发 `TIMEOUT` |
| 2 | 启动期 `applyFilterFields` 白名单变化会同步重建全部集合倒排，阻塞 `MVCStarter.start()` | `fhydra/src/HydraRpc.cj:46-50`、`fhydra/src/main.cj:27-29` | 首次带数据启动的耗时 | 造 10 万条记录 → 改一次 `hydra_filterFields` → 计时从进程启动到端口可连；与不改白名单的启动对照 |
| 3 | 每请求线程 + 单 `store` 的并发吞吐受 `f_store` WAL append 串行段限制 | `fhydra/src/HydraRpc.cj:34`、`f_jsonrpc/src/server/JsonRpcServer.cj:286-292` | 并行度与实际吞吐、线程 BLOCKED 状态 | 16 并发持续 `hydra.upsert` 60s，采 QPS 与核利用率；线程 dump 看 WAL/写路径等待占比（CPU profile 看不到锁竞争） |
| 4 | DTO 复制 + JSON 序列化在检索路径的耗时占比 | `fhydra/src/HydraRpc.cj:276-282`、`:296-319` | 自耗时占比 | `cjprof record` 跑 `hydra.searchDense`（limit=50，1 万条集合），看 `hitsDto`/序列化帧占比 |

## 文件覆盖

| # | 文件 | 类型 | 已读 | 说明 |
| --- | --- | --- | --- | --- |
| 1 | `fhydra/README.md` | .md | ✅ | 见 §13/§14 问题：方法数 16 vs 17、漏 `HydraConfig`/`hydra_filterFields`、字段清单不全 |
| 2 | `fhydra/README_en.md` | .md | ✅ | 与中文版同构，同 3 处问题（`:32`、`:76-90`） |
| 3 | `fhydra/doc/fhydra-design.md` | .md | ✅ | 整篇 HTTP `/v1` 设计，与 JSON-RPC 实现漂移（§3/§5/§6/§8） |
| 4 | `fhydra/doc/fhydra-jsonrpc-api.md` | .md | ✅ | 9 处与实现不符，upsert 示例跑不通 |
| 5 | `fhydra/src/HydraAuth.cj` | .cj | ✅ | 鉴权顺序正确（先查 secret 再取头）；`X-Hydra-Key` 用 `!=` 非常量时间比较（未单列，见总评） |
| 6 | `fhydra/src/HydraConfig.cj` | .cj | ✅ | 绕过 `f_config`、白名单示例误导（一般 ×2） |
| 7 | `fhydra/src/HydraParams.cj` | .cj | ✅ | `UpsertParam` 缺 colbert 字段（严重）；无 `limit`/`offset` 边界约束 |
| 8 | `fhydra/src/HydraResults.cj` | .cj | ✅ | `RecordDto` 缺 filters（一般） |
| 9 | `fhydra/src/HydraRpc.cj` | .cj | ✅ | 主要缺陷集中地：health 双重编码、批量校验、sparse 截断、参数边界、死代码、重复逻辑 |
| 10 | `fhydra/src/main.cj` | .cj | ✅ | 装配顺序正确（`configure` → `initialize` → `start`）；无关闭钩子、无启动日志 |

合计：`.cj` 6 个 / `.md` 4 个 / 共 10 个，全部读完。

## 覆盖自检

| 维度 | 命中 | 未命中时的说明 |
| --- | --- | --- |
| 正确性 / 设计 / 语言特性 / 可读性 / 安全性 | 9 | 正确性 4（health 编码、批量非原子、sparse 截断、get 丢 filters）；设计 2（配置绕 f_config、filterFields 越界）；语言特性 1（`@DataAssist` DTO 用得正确，`String` 返回值未按 DTO 处理即 health）；可读性 2（注释与实现相反、README 清单不全） |
| §1 死代码 | 3 | 逐符号全仓 grep：`hitsJson` 零引用、`jsonQuote` 仅被 `hitsJson` 调用（二者死）；`configure` 的 `rebuilt` 赋值后未读；`f_config`/`f_log` 依赖无用。`recordDto`/`hitsDto`/`decodeDenseB64`/`filtersOf`/`denseOf`/`recordOf`/`getVar` 均有调用者；`HydraConfig`/`HydraAuth`/`HydraRpc`/DTO 等 `public` 顶层声明对外可达，按硬原则一不判 |
| §2 重复逻辑 | 4 | 两两比对 24 个函数体 + 跨模块字面量搜索：upsert/upsertBatch 管线重复（含校验漂移）、`X-Hydra-Key` 跨模块字面量、f32-LE-base64 编解码三处、JSON 转义两处；`recordDto` 里 title/content 两段刻意展开，记为可读性选择不报 |
| §3 空实现 | 0 | 17 个方法都有实际行为；`case None => ()` 均为可选字段缺失的正常分支；无 TODO/FIXME |
| §4 栈溢出 | 0 | 无递归、无自引用结构遍历；最大调用深度是 `@JsonRpc` 宏生成的 handler → 方法体 |
| §5 OOM | 1 | 请求体受 `mvc_maxRequestBodySize` 默认 2MB 约束（`f_jsonrpc/src/server/JsonRpcServer.cj:266-270`），写侧无风险；读侧 `limit` 无上限，已并入"参数边界"一条（未单列） |
| §6.1 热点瓶颈 | 0 | 无 profile / bench 数据，`ids` O(n²)、启动重建、DTO 复制三项写入「待验证假设」，不作缺陷 |
| §6.2 大粒度锁 | 0 | 本模块无锁；并发串行点在 `f_store` WAL（范围外） |
| §6.3 并发串行 | 0 | 本模块无 `spawn`；每方法独立线程由 `f_jsonrpc` 决定，已作为并发前提引用 |
| §6.4 低效算法 | 0 | `ids` 的 O(n²) 在 `f_hydra`（范围外），本模块只是调用方，列入待验证假设 |
| §7 降堆内存方案 | 1 | `recordDto` 逐元素复制，方案已写成"无基线（待验证）" |
| §8 降 CPU 方案 | 0 | 无可证热点；唯一候选（DTO 复制）与堆内存方案同源，未重复计数 |
| §9 local mode 可行性 | 0 | 函数内无大临时对象（解码数组直接进 `VectorRecord`），无逃逸分析数据，收益无法证明 |
| §11 现有代码的 BUG（存量） | 18 | 18 条发现全部是现有代码缺陷（快照模式无基线），均标 `[存量]` 并给了位置 + 判据；其中并发一条证据为 `待确认` |
| §12 并发安全与锁粒度 | 1 | 共享路径与同步手段已列出（`static store` + 每请求线程 + 多键写无原子性）；本模块无锁可缩，锁粒度维度无命中 |
| §14 功能完备性与 README 覆盖 | 4 | colbert 未接线（严重）、设计 §8 语义未实现、README 漏 `HydraConfig`/`hydra_filterFields`、README 方法数与字段清单不全 |
| 文件覆盖（§13 等） | 10/10 | 无缺失，无 target/ 文件 |

## 模块统计

| 严重程度 | 数量 |
| --- | --- |
| 严重 | 1 |
| 一般 | 11 |
| 轻微 | 6 |
| 优化方案（堆内存 / CPU） | 1 / 0 |

## 总评

**边界结论**：`fhydra` 与 `f_hydra` 的职责划分总体成立——本模块只做「JSON-RPC 传输 + 鉴权 + 参数校验 + DTO 编解码」，不碰键布局、倒排、IVF、向量数学，没有把 `f_hydra` 的存储实现抄一份；`f_hydra` 也没有反向依赖本模块。越界只有两处：过滤字段三件套的名字硬编码在 `filtersOf`（与 `DEFAULT_FILTER_FIELDS` 可能分叉），以及 denseB64 的字节布局在传输层自己实现（与 `f_llm` 的 `VectorCodecLike`、`f_hydra` 的 `VectorCodec` 三足鼎立）。这两处正是本模块最实质的两个缺陷的来源。

**主要风险**在"契约面"而不是算法面：一个方法（`rerank`）因为缺少 colbert 写入通道而永远无效，一个方法（`health`）返回的不是文档承诺的对象，两个方法（`upsert`/`upsertBatch`）对同一份数据给出不同判定，`upsert` 还会静默丢 sparse、`get` 会静默丢 filters。鉴权本身是对的（先判 `hydra_secret` 是否配置、再取头、失败统一 `-32023`，`health` 单独放行），但用的是非常量时间比较，且配置读取绕过了 `f_config`，与 `mvc_port` 的读取路径不一致。

**阻塞项建议**：colbert/`rerank` 要么补字段要么下架；`upsertBatch` 与 `upsert` 的校验必须统一；`get` 回填 filters（否则 f_llm 的读改写会清掉过滤索引）。**可排期**：参数边界校验、`hydra_filterFields` 收窄、配置改走 `f_config`、两份 `doc/**` 重写。死代码、重复逻辑、README 数字这类改动小、风险低，可随手带上。

**存量 18 条，是否纳入修复待用户决定。** 性能类结论全部没有基线，只进了「待验证假设」与「优化可行性方案（无基线）」，不进 `todo.md` / `tasks.md`。
