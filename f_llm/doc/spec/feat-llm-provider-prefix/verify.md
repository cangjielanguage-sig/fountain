# Verification Report: feat-llm-provider-prefix

## Summary

| Dimension    | Status                                                          |
|--------------|-----------------------------------------------------------------|
| Completeness | 11/11 tasks, 2 reqs（2 ADDED）                                   |
| Correctness  | 2/2 reqs mapped, 12/12 scenarios covered                        |
| Coherence    | Design decisions followed；代码模式与仓库一致                     |

- 变更：`f_llm` 模型地址支持 `<provider>/<model-name>` 前缀；无前缀保持按权重分流，带前缀只走指定供应商且不跨供应商转移。
- 实施位置：隔离工作区 `.worktrees/llm-provider-prefix`（分支 `feature/llm-provider-prefix`，基于 `sts/1.3.x` `d4834ac51`）。
- 测试证据（WSL Ubuntu-24.04，SDK `1.3.0-alpha.20261228001010`）：
  - TDD RED 取证（实现前）：`LLMByName_test` 4 条新增用例 3 FAILED + 1 ERROR；`Embedding_test` 3 条新增用例 2 ERROR + 1 FAILED；`ModelAddress_test` 在类型不存在时编译失败（`undeclared identifier 'ModelAddress'`）。
  - 全量 `cjpm test --parallel 1 --no-color --no-progress`：TOTAL **725**（基线 710，新增 15），PASSED 722，FAILED 3 —— 3 条失败与基线完全相同，均为 `EvolutionLease_test` 的既有失败（`TimeUuid.dayOf` 与 `now()` 秒/毫秒口径不一致），本次未新增失败，15 条新增用例全部 PASSED。

## Completeness

- 任务：11/11 完成（`openspec instructions apply` 进度 `remaining = 0`）。
- 规格 delta：`specs/llm-conf-routing/spec.md` 共 2 条 ADDED requirement（「模型地址语法」「按供应商前缀定向寻址」），12 个 Scenario。

## Correctness

- **Requirement Implementation Mapping**
  - 模型地址语法：
    - 解析/规范写法：`f_llm/src/llm/ModelAddress.cj:25-62`（`parse` 首个 `/` 切分、两侧非空；无 `/` 走无前缀；空串/空段返回 `None`）；
    - 非法地址失败口径：对话 `f_llm/src/llm/LLM.cj:99-102`（`LLMException`，期望格式）、向量化 `f_llm/src/embedding/Embedding.cj:60-63`（`EmbeddingException`）；
    - 统一模型名寻址（`actualLlmName` 不参与）：`f_llm/src/llm/LLMConfsHolder.cj:49-64` 只按 `address.modelName` 查 `byName`；`Embedding.cj:102-129` 仅在既有 `actualLlmName` 兜底分支中比较 `address.modelName`；
    - 前缀为调用期语法：`llm_conf` 表与冲突存储键零改动（`git status` 无表/SQL/存储文件变更）。
  - 按供应商前缀定向寻址：
    - 候选过滤：`f_llm/src/llm/LLMConfsHolder.cj:49-64`（`weight > 0` + `provider` 限定）；
    - 调度器分桶：`f_llm/src/llm/LLMConfsHolder.cj:195-228`（`balancers` 键为 `address.toString()`，`peekNext` 取 `snapshot.candidates(address)`）；
    - 不跨供应商转移/可用地址列表：`f_llm/src/llm/LLM.cj:103-127`（候选仅来自 `holder.candidates(address)`、`peekNext(address)`；`available` 枚举去重 `<provider>/<llmName>`）；
    - 向量化同口径：`f_llm/src/embedding/Embedding.cj:56-80, 102-129`；
    - 配置中的模型名自动生效：`LLMConfig.getPrunerLlmName` / `getSummarisingLlmName` / Loom `plannerModel` / `Agent.llmName` 均经同一门面，无需单独改动。
- **Scenario Coverage**
  - 按第一个斜杠切分 / 模型名含斜杠：`ModelAddress_test.cj:41-46`（`testKeepsSlashesInModelName`）、`testParsesBareModelName` / `testParsesProviderPrefixed`（`:25-38`）
  - 无前缀的含斜杠模型名不可表达：`ModelAddress_test.cj:41-46` + `LLMByName_test.cj:211-227`（不命中时列出可用地址）
  - 非法地址立即失败（对话/向量化）：`LLMByName_test.cj:191-209`、`Embedding_test.cj:184-197`
  - 统一模型名与平台实际模型名不同：`LLMByName_test.cj:153-169`（`deepseek/chat-pro` 命中 `actualLlmName = deepseek-chat` 的配置）、`Embedding_test.cj:155-170`（报文 `model` 用 `actualLlmName`）
  - 配置里的模型名可带前缀：同一门面路径，`LLMByName_test.cj:153-169` 覆盖前缀解析（配置值进入 `chatByName` 后行为一致）
  - 无前缀按权重分配（既有）：`LLMSelection_test.cj:47-65`（`testRandomWeightRespectsRatio`，未改动）
  - 带前缀只命中指定供应商：`LLMByName_test.cj:153-169`、`Embedding_test.cj:155-170`、`LLMSelection_test.cj:95-107`（`testScopedCandidatesOnlyFromThatProvider`）
  - 带前缀时只在本供应商内转移：`LLMByName_test.cj:171-189`（500 不落到 zhipu，`calls == 1`）
  - 指定供应商多行配置仍按权重：`LLMSelection_test.cj:109-127`（`testScopedWeightRespectsRatio`）
  - 查无此供应商或无该模型：`LLMByName_test.cj:211-227`（消息含请求地址与 `deepseek/chat-pro`）；`Embedding_test.cj:172-182`（兜底仍限定供应商）
  - 前缀限定仍遵守既有过滤与熔断：`LLMSelection_test.cj:129-144`（`testScopedSkipsZeroWeightAndOpenCircuit`）+ `:146-161`（`testScopedAndUnscopedBalancersAreIndependent`）
  - 向量化同口径支持前缀：`Embedding_test.cj:155-182`

## Coherence

- **Design Adherence**：
  - D1：新增 `ModelAddress` 值类型（`provider: ?String`、`modelName: String`、`parse`、`toString`），解析单点；
  - D2：非法地址与查无配置分别立即失败，消息带期望格式 / 请求地址 / `<provider>/<llmName>` 可用列表；
  - D3：快照按地址过滤；`balancers` 键改为 `address.toString()`，快照版本重建逻辑未变；
  - D4：`LLMConfsHolder.candidates/peekNext` 改为 `ModelAddress`，未留 `String` 重载；仓库内调用点与测试全部迁移；
  - D5：门面仍收字符串地址；配置里的模型名无需新增开关。
- **Code Pattern Consistency**：新文件带 Apache 2.0 版权头（2026，位于 package 前）；改动集中在 `llm`/`embedding` 既有类与测试；文档（`doc/f_llm.md` §2.2/§2.3/§2.9/§4.7、`README.md`、`README_en.md`）中英同步。

## Issues

### CRITICAL

（无。）

### WARNING

（无。）

### SUGGESTION

1. 基线既有失败 3 条（`EvolutionLease_test` 的 `testTimeUuidParsesTimestamp` / `testMemoryLeaseSingleWinnerPerDay` / `testFStoreLeasePersists`）：`TimeUuid.timestampOf` 把毫秒时间戳再左移 16 位导致 `dayOf` 与秒级 `now()` 口径不一致，属本次范围外的既有缺陷，建议另开变更修复。

## Final Assessment

No critical issues or warnings. 1 suggestion to consider. Ready for archive.
