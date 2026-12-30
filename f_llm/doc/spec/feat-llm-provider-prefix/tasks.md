# Tasks

## 1. 基线确认与用例先行（RED）

- [x] 1.1 在隔离工作区 `feature/llm-provider-prefix` 的 `f_llm` 目录跑基线：`source /mnt/d/docs/work/cangjie/cangjie.sh` 后 `cjpm test`，记录结果：TOTAL 710、PASSED 707、FAILED 3（`EvolutionLease_test` 的 `testTimeUuidParsesTimestamp` / `testMemoryLeaseSingleWinnerPerDay` / `testFStoreLeasePersists`，因 `TimeUuid.dayOf` 与 `now()` 秒/毫秒口径不一致，属既有缺陷，非本次范围）
- [x] 1.2 在 `LLMByName_test.cj` 增加门面级失败用例：`deepseek/chat-pro` 只落在 deepseek（zhipu 不被请求）；`deepseek/chat-pro` 唯一候选 500 时不向 zhipu 转移；`/chat-pro`、`deepseek/` 报地址非法；`openai/chat-pro` 报无可用配置且消息含请求地址与 `<provider>/<llmName>` 可用列表（验证：先只加用例跑目标用例，首轮 4 条全部 RED：3 FAILED + 1 ERROR）
- [x] 1.3 在 `Embedding_test.cj` 增加带前缀限定用例：`dashscope/embed-pro` 只命中 dashscope 的 embedding 配置，按 `actualLlmName` 兜底查找时同样只落在该供应商（验证：首轮 3 条 RED：2 ERROR + 1 FAILED）

## 2. 地址解析与候选过滤

- [x] 2.1 新增 `f_llm/src/llm/ModelAddress.cj`（含 Apache 2.0 版权头，位于 package 之前）：`provider: ?String`、`modelName: String`、`parse(raw): ?ModelAddress`（按首个 `/` 切分、两侧非空、无 `/` 走无前缀、空串为空）、`toString()`；新增 `ModelAddress_test.cj` 覆盖无前缀、首个斜杠、模型名含斜杠、空段、空串、`toString` 往返（验证：用例先报红再转绿，目标用例通过）
- [x] 2.2 `LLMConfsHolder.cj` 接入地址：`LLMConfsSnapshot.candidates(address: ModelAddress)` 按 `modelName` + 可选 `provider` + `weight > 0` 过滤；`LLMConfsHolder.candidates/peekNext/balancerFor` 改收 `ModelAddress`，`balancers` 键改为 `address.toString()`；同步迁移 `LLMByName_test.cj`、`LLMConfsHolder_test.cj`、`LLMSelection_test.cj` 调用点（验证：`LLMSelection_test` 新增「带前缀只返回指定供应商」「带前缀同供应商多行按权重」「带前缀不命中无权重/熔断候选」「scoped 与 unscoped 调度器互不影响」断言通过）
- [x] 2.3 `LLM.cj` 的 `callByName` 解析地址：非法地址抛 `LLMException` 说明期望格式；合法但无候选时消息带请求的原始地址与去重后的 `<provider>/<llmName>` 可用列表；候选与 `peekNext` 仅来自解析后的地址（验证：1.2 门面用例全部转绿）
- [x] 2.4 `Embedding.cj` 的 `embed` 与 `candidatesOf` 解析地址并在按名查询与 `actualLlmName` 兜底两条路径都应用供应商限定；非法地址抛 `EmbeddingException` 并说明期望格式（验证：1.3 用例转绿，既有 `Embedding_test` 全绿）

## 3. 文档同步

- [x] 3.1 更新 `f_llm/doc/f_llm.md` §2.2/§2.9（地址语法、带前缀不跨供应商转移、非法/查无配置的失败口径、holder 查询入参类型说明）与 `f_llm/README.md`、`f_llm/README_en.md`（中英同步）；验证：两处对同一语法规则表述一致，且未残留「只能按 llmName 寻址」的旧描述（grep 复核）

## 4. 集成校验

- [x] 4.1 在隔离工作区全量重跑 `f_llm` 测试（WSL Ubuntu-24.04，`source /mnt/d/docs/work/cangjie/cangjie.sh` 后 `cjpm test --parallel 1`），确认新增用例全绿且用例数较基线增加（验证：全量 725 条，PASSED 722、FAILED 3 均为基线既有的 `EvolutionLease_test` 3 条，未新增失败）
- [x] 4.2 检查新增/修改文件：新增 `.cj` 均有 Apache 2.0 版权头（年份 2026，放 package 前）、改动文件行尾统一 LF（验证：`git diff --check` 无告警、脚本抽查 EOL）
- [x] 4.3 在仓库根执行 `openspec validate feat-llm-provider-prefix --strict`，确认通过（验证：命令输出 valid 且退出码 0）

## Workflow follow-up

- 等待用户评审本变更四件套后，再进入 apply 实施（按 1→2→3→4 顺序，TDD 用例先行）。
- 实施完成后执行 verify（核对规格场景与代码/用例逐条对应），再 archive 本变更。
- 归档后用最终版把四件套落到工作区的 `f_llm/doc/spec/feat-llm-provider-prefix/` 并提交，随后合并回 `sts/1.3.x`。
