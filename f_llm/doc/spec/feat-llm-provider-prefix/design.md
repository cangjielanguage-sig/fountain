# Design

## Context

当前寻址链路（见 `f_llm/doc/f_llm.md` §2.2/§2.9）：

- 配置快照 `LLMConfsSnapshot` 按 `llmName` 建索引 `byName`，`candidates(llmName)` 返回该名字下 `weight > 0` 的全部配置行（同 `llmName` 可来自多个 `provider`）。
- `LLMConfsHolder` 按 `llmName` 缓存一个 `LoadBalance` 调度器（`balancerFor`，键为 `llmName`），`peekNext(llmName)` 按权重/轮询选出下一个候选并跳过熔断。
- 门面 `LLM.chatByName` / `LLM.respondByName` 用 `holder.candidates` + `holder.peekNext` 组装候选列表；`Embedding.embed` 走同构的 `candidatesOf`（先按 `llmName`，再按 `actualLlmName` 兜底）。
- 同一 `llmName` 的多个平台没有「只选某一家」的入口。

约束：`llm_conf`（及 MetaStore 的 conf 契约、f_store 键）只存 `provider` 与 `llm_name` 两列，本次不改存储；权重调度算法、熔断、刷新语义均沿用。

## Goals / Non-Goals

**Goals:**

- 在调用期引入 `<provider>/<model-name>` 语法；无前缀行为逐字节不变。
- 语法解析只有一处实现，对话类门面与向量化门面共用同一判定。
- 带前缀时不跨供应商转移，并且失败信息能说清「请求的地址」和「可用的地址」。

**Non-Goals:**

- 不改 `llm_conf` 表结构、存储键、刷新机制、权重算法与配置项集合。
- 不改 `LLM.chat(candidates, …)` / `chatStream(candidates, …)` 这类调用方自给候选的低层入口（它们不寻址）。
- 不改 `LLMConfService`、`StoreMetaConfSource`、`MetaStore.confs.candidates(llmName)` 等存储层按名查询（它们面向表数据，不面向调用地址）。
- 不改 `LLMCandidateProvider.candidates()`（工具取任意一条凭据的路径，不做寻址）。

## Decisions

### D1 引入值类型 `ModelAddress` 承载解析结果

新增 `f_llm/src/llm/ModelAddress.cj`（包 `fountain::f_llm.llm`）：

- 字段：`provider: ?String`（无前缀为 `None`）与 `modelName: String`。
- `static func parse(raw: String): ?ModelAddress`：不含 `/` 时 `provider = None`、`modelName = raw`（`raw` 为空返回 `None`）；含 `/` 时按**第一个** `/` 切分，两侧都非空才返回，否则 `None`。
- `toString()`：有前缀输出 `provider/modelName`，否则 `modelName`；同时用作调度器缓存键。

为什么不把解析塞进 `LLMConfsHolder`（让 holder 继续收原始字符串）：门面和 holder 会各解析一次，非法地址在 holder 层只能表现为「空候选」，与「查无此配置」无法区分，错误消息也就说不清是写错格式还是没配。独立值类型让「合法地址」成为入参不变量。

备选「左侧标识符恰好是已配置的 provider 才算前缀，否则整串当模型名」被否决：同一字符串会随配置内容产生不同解析，属于隐式优先级；按项目约定，歧义应显式报错/显式书写。

### D2 非法地址与查无配置都立即失败，消息带请求地址与可用地址

- `parse` 返回 `None` 时：对话门面抛 `LLMException('invalid llm address: <raw>, expected <model-name> or <provider>/<model-name>')`；向量化门面抛 `EmbeddingException('invalid embedding address: <raw>, expected ...')`。
- 解析合法但无可用候选时，沿用现有消息形态：
  - 对话：`no available llm conf for: <raw>, available: [<provider>/<llmName>, …]`
  - 向量化：`no embedding conf available for: <raw>`（全部失败时 `all embedding confs failed for: <raw>, last: …`）
  - `available` 列表改为枚举去重后的 `<provider>/<llmName>`，即新的完整可寻址命名空间；现有测试只断言前缀子串，不受影响。
- 不做跨供应商回落：`LLM.callByName` 的候选列表与 `peekNext` 都只取 `holder.candidates(address)`，失败转移仅发生在该列表内部（同供应商多行之间）。

### D3 快照按地址过滤，调度器缓存按地址字符串分桶

- `LLMConfsSnapshot.candidates(address: ModelAddress)`：取 `byName[address.modelName]`，过滤 `weight > 0`，再在 `address.provider` 为 `Some(p)` 时过滤 `conf.provider == p`；`all()` 不变。
- `LLMConfsHolder.candidates(address)` / `peekNext(address)` / `balancerFor(address)`：签名改为接收 `ModelAddress`；`balancers` 的键从 `llmName` 改为 `address.toString()`，快照版本变化时的重建逻辑不变。
- `Embedding.candidatesOf(address)`：先查 `holder.candidates(address)` 并过滤 embedding 类型；`actualLlmName` 兜底路径同样应用 `address.provider` 限定（无前缀时行为不变）。
- 约束：`provider` 取值是方言注册名（受控、不含 `/`），因此 `toString()` 作为缓存键不存在碰撞；若未来 provider 允许含 `/`，需要重新设计键。

### D4 破坏性迁移 holder 查询签名

`LLMConfsHolder.candidates(llmName: String)` / `peekNext(llmName: String)` 直接改为接收 `ModelAddress`，不保留旧的 `String` 重载：仓库内调用点仅 `LLM.cj`、`Embedding.cj` 与三个测试文件，统一改写；留重载会让「传原始地址还是传解析结果」出现两套入口，与「不留兼容壳」的约定冲突。对外门面仍只收字符串地址，调用方写法兼容。

### D5 门面字符串语法不变，配置中的模型名自动获得前缀能力

`LLM.chatByName` / `LLM.respondByName` / `Embedding.embed` 的形参仍是 `String`，只是允许出现前缀。因此 `llm_prunerLlmName`、`llm_summarisingLlmName`、Loom `plannerModel`、`Agent.llmName`、`LlmEmbeddingTransport(llmName:)` 等已有配置无需新增开关即可写 `provider/model`。

地址的 `<model-name>` 一律按**统一模型名**（`LLMConf.llmName` / `llm_conf.llm_name`）匹配；平台侧实际模型名（`actualLlmName`）仍只在请求报文里填充 `model`（`ChatCompletionsMapper.cj:38`、`ResponsesMapper.cj:38`、`Embedding.cj:71`），与 `llm-protocol-compat` 规格「调用方只使用统一模型名」一致。`Embedding.candidatesOf` 里按 `actualLlmName` 兜底的既有分支保留，但同样应用 `address.provider` 限定。

## Risks / Trade-offs

- [无前缀的含 `/` 模型名无法再直接寻址] → 规则固定为「首个 `/` 左为供应商」，要访问必须写 `<provider>/<model>`；在规格与文档明确写出，并用用例钉住（`siliconflow/Qwen/Qwen2.5-72B`）。现网 `llm_name` 若含 `/`，需在配置里确认并带前缀调用。
- [非法地址被误当整串模型名] → `parse` 对空段返回 `None`，门面立刻报错，不进入候选查询。
- [带前缀后仍跨供应商转移] → `callByName` 的候选来源只有 `holder.candidates(address)`，`peekNext` 同样按地址过滤，用例覆盖「deepseek 唯一候选 500，zhipu 正常也不被请求」。
- [调度器缓存键碰撞] → provider 为受控枚举名不含 `/`；键改为 `address.toString()`，无前缀与带前缀天然不同键。
- [破坏性签名变更影响外部调用] → 仅 holder 层公开 API；仓库内全部同步，1.3.x 阶段允许；提案与文档标注 **BREAKING**。
- [错误消息变化打断外部断言] → 只扩展 `available` 内容，`no available llm conf` 等固定前缀保持不变，现有断言仍成立。

## Migration Plan

- 无数据/配置迁移：表结构、存储键、配置项均不变；回滚即回退实现提交。
- 实施后把本变更四件套落到 `f_llm/doc/spec/feat-llm-provider-prefix/`（归档后的最终版），并同步 `f_llm/doc/f_llm.md`、`f_llm/README.md`、`f_llm/README_en.md`。
