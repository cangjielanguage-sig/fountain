# Proposal：f_llm 模型访问支持供应商前缀寻址

## Why

f_llm 目前只用统一模型名（`llmName`，如 `chat-pro`）寻址。同一个模型名可以由多个平台（`provider`：deepseek / zhipu / ark / dashscope …）同时提供，调用方只能接受「按权重分流 + 失败转移」，无法指定「就走某一家供应商」——联调、压测、成本/合规隔离、排障复现（只把请求打到出问题的那一家）都做不到。本变更在**不改变**「只写模型名时按权重分流」既有行为的前提下，给模型访问语法加上可选的供应商前缀。

## What Changes

- **寻址语法**：按名称访问模型的入口（`LLM.chatByName` / `LLM.respondByName` / `Embedding.embed`）接受两种写法：
  - `<model-name>`：保持现状——该模型名下的全部平台配置按 `weight` 分配流量，失败在全部候选中转移；
  - `<provider>/<model-name>`：只使用该供应商（`provider`）下该模型（`llmName`）的配置；失败只在该供应商内转移，**不跨供应商回落**。
- **切分规则**：按**第一个** `/` 切分；两侧都非空才合法。非法地址（`/chat-pro`、`deepseek/`）立即失败，不把整串当模型名、不做隐式猜测。模型名自身含 `/` 时（如 `Qwen/Qwen2.5-72B`）必须写成 `siliconflow/Qwen/Qwen2.5-72B`，无前缀写法会被当作带前缀地址。
- **地址里的 `<model-name>` 是统一模型名（`llmName`）**：与现有「调用方只认统一模型名、平台侧实际模型名 `actualLlmName` 只用于请求报文 `model` 字段」的约定一致（见 `llm-protocol-compat` 规格）；`actualLlmName` 不参与前缀寻址。向量化按 `actualLlmName` 兜底的既有行为保留，并同样受前缀限定。
- **未知供应商 / 指定供应商下无该模型**：立即失败，异常消息给出请求的完整地址与当前可用地址列表（`<provider>/<llmName>`），不回落其它供应商。
- **配置面不变**：`llm_conf` 仍分别保存 `provider` 与 `llm_name`，前缀只是**调用期语法**，不新增列、不改存储键、不改刷新与权重调度算法（`llm_loadBalanceAlgo` 不变）。
- **沿用既有规则**：前缀限定后仍遵守 `enabled` / `weight > 0` 过滤与熔断跳过；同供应商多行（多账号）之间的候选仍按权重选起点并在同供应商内转移。
- **对所有经框架调用的模型名透明生效**：`llm_prunerLlmName`、`llm_summarisingLlmName`、`loom plannerModel`、`Agent.llmName`、Embedding 的 `llmName` 等凡是走门面的名字都可带前缀，无需新增配置项。
- ****BREAKING**（仅限模块内公开的候选查询 API）**：`LLMConfsHolder` / `LLMConfsSnapshot` 的 `candidates` / `peekNext` 改为接受解析后的地址类型，仓库内调用点与测试同步迁移，不留旧签名兼容壳。

## Capabilities

### New Capabilities

（无。）

### Modified Capabilities

- `llm-conf-routing`：新增「按供应商前缀寻址」要求——带前缀时只命中指定供应商的配置，无前缀时保持按权重分流；非法地址与查无配置立即失败；该能力基准文档在 `f_llm/doc/spec/f-llm-openai-compat/specs/llm-conf-routing/spec.md`。

## Impact

- **代码**：新增 `f_llm/src/llm/ModelAddress.cj`（地址解析与判等）；修改 `LLMConfsHolder.cj`（候选过滤、调度器缓存键、候选查询入参）、`LLM.cj`（`chatByName`/`respondByName` 解析地址与错误消息）、`Embedding.cj`（解析地址、按供应商限定候选及 `actualLlmName` 兜底）、`LLMByName_test.cj` / `LLMConfsHolder_test.cj` / `LLMSelection_test.cj` / `Embedding_test.cj`（调用点迁移 + 新增用例）。
- **测试**：按 TDD 先写失败用例，覆盖：无前缀仍按权重、带前缀只命中指定供应商、同供应商内权重与转移、非法地址报错、未知供应商/模型报错不回落、首个 `/` 切分且模型名可含 `/`、Embedding 同口径。
- **API/兼容性**：门面字符串语法向后兼容；`LLMConfsHolder.candidates/peekNext` 签名变化，仅影响仓库内调用点；`llm_conf` 表、存储键、配置项零变更。
- **文档**：`f_llm/doc/f_llm.md` §2.2/§2.9、`f_llm/README.md` 与 `README_en.md` 同步说明地址语法；归档后把本变更四件套落到 `f_llm/doc/spec/feat-llm-provider-prefix/`。
- **流程**：OpenSpec 变更 `feat-llm-provider-prefix`，在隔离工作区 `feature/llm-provider-prefix` 实施，按 propose → 评审 → apply（TDD）→ verify → archive 走完。
