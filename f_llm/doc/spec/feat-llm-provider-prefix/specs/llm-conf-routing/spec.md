# Spec Delta

## ADDED Requirements

### Requirement: 模型地址语法

系统 SHALL 接受两种模型地址写法：`<model-name>` 与 `<provider>/<model-name>`。解析 MUST 按第一个 `/` 切分且两侧均非空；非法地址 MUST 立即失败，不得退化为整串模型名。地址中的 `<model-name>` SHALL 指统一模型名（`llm_name`），平台侧实际模型名（`actual_llm_name`）MUST NOT 参与前缀寻址，仍只用于请求报文的 `model` 字段（向量化按 `actualLlmName` 兜底为既有例外，且同样受前缀限定）。前缀只是调用期语法，MUST NOT 改变配置存储（`provider` 与 `llm_name` 仍分开存储）。

#### Scenario: 按第一个斜杠切分

- **WHEN** 调用 `siliconflow/Qwen/Qwen2.5-72B`
- **THEN** 供应商为 `siliconflow`、模型名为 `Qwen/Qwen2.5-72B`

#### Scenario: 无前缀的含斜杠模型名不可表达

- **WHEN** 配置里有 `llm_name` 本身含 `/` 的配置（如 `Qwen/Qwen2.5-72B`），调用方只写 `Qwen/Qwen2.5-72B`
- **THEN** 系统按带前缀地址解析（供应商 `Qwen`、模型 `Qwen2.5-72B`）；要访问该配置必须写成 `<provider>/Qwen/Qwen2.5-72B`

#### Scenario: 非法地址立即失败

- **WHEN** 调用方传入 `/chat-pro` 或 `deepseek/`（前缀或模型名为空）
- **THEN** 调用立即失败并提示地址非法，不把整串当作模型名去查找配置

#### Scenario: 统一模型名与平台实际模型名不同

- **WHEN** deepseek 下有一条 `llm_name = chat-pro`、`actual_llm_name = deepseek-chat` 的配置，调用方以 `deepseek/chat-pro` 发起调用
- **THEN** 命中该配置并向平台发送 `model = deepseek-chat`；以 `deepseek/deepseek-chat` 调用不会匹配到这条配置

#### Scenario: 配置里的模型名可带前缀

- **WHEN** 配置项 `llm_summarisingLlmName`（或裁剪、规划、向量化模型名）写成 `zhipu/chat-pro`
- **THEN** 摘要等内部调用只走 zhipu 的 `chat-pro`

### Requirement: 按供应商前缀定向寻址

不带前缀时，系统 SHALL 在该模型名下的全部平台配置间按权重分配流量；带前缀时，SHALL 只使用指定供应商（`provider`）下该模型名的配置，失败只在该供应商内转移，MUST NOT 跨供应商回落。查无满足条件的配置时 MUST 立即从异常消息给出请求地址与可用地址列表。按名称访问模型的门面（`chatByName`、`respondByName`、`embed`）SHALL 同口径支持。

#### Scenario: 无前缀按权重分配

- **WHEN** 模型名 `chat-pro` 有 deepseek（权重 3）与 zhipu（权重 1）两条启用配置，调用方以 `chat-pro` 发起大量调用
- **THEN** 流量在两供应商间按约 3:1 分配，与变更前行为一致

#### Scenario: 带前缀只命中指定供应商

- **WHEN** 模型名 `chat-pro` 同时有 deepseek 与 zhipu 配置，调用方以 `deepseek/chat-pro` 连续调用多次
- **THEN** 每次都落在 deepseek 的配置上，zhipu 的配置不被选中、也不被请求

#### Scenario: 带前缀时只在本供应商内转移

- **WHEN** 调用 `deepseek/chat-pro` 时 deepseek 的配置返回可重试失败（429/5xx/超时），而 zhipu 有正常配置
- **THEN** 系统只在 deepseek 的候选之间转移；deepseek 无其它可用候选时直接抛错，不向 zhipu 发请求

#### Scenario: 指定供应商多行配置仍按权重

- **WHEN** deepseek 下 `chat-pro` 有两条启用配置（不同账号）、权重不等，调用 `deepseek/chat-pro`
- **THEN** 两条配置按权重被选为起点，比例与权重一致

#### Scenario: 查无此供应商或无该模型

- **WHEN** 调用 `openai/chat-pro` 但配置里没有 `provider = openai` 的 `chat-pro`
- **THEN** 调用立即失败，异常消息包含请求的完整地址与当前可用地址列表，且不向任何其它供应商发请求

#### Scenario: 前缀限定仍遵守既有过滤与熔断

- **WHEN** 指定供应商的匹配配置中有一条 `weight = 0` 或正在冷却期
- **THEN** 该配置不参与选择；若过滤后无可用候选则调用失败

#### Scenario: 向量化同口径支持前缀

- **WHEN** embedding 类模型名同时由两个供应商提供，调用 `dashscope/embedding-name`
- **THEN** 只在 dashscope 的 embedding 配置中按权重选择；按平台模型名兜底查找时同样受该供应商限定
