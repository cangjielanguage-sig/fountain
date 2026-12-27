# Tasks

## 1. 执行级上下文与门面

- [x] 1.1 新增 `f_llm/src/loom/LoomExecution.cj`：`LoomExecution`、`LoomExecutionContext`（按 `Thread.currentThread.id` 的帧栈）、`LoomExecutionLimits`、`LoomExecutionSummary`、`LoomExecutionObserver`、`LoomActionCap`；验证：`LoomExecution_test` 的上下文进出栈/嵌套/隔离用例先红后绿。
- [x] 1.2 改造 `LoomHostApi.cj` 与 `LoomContextLog.cj` 为按上下文路由的门面（无上下文回落 legacy），并修掉 `current` 无锁读；验证：新增并发两流互不串台、嵌套执行恢复外层、执行外 direct bind 兼容用例通过，既有 `DefaultLoomHost_test`/`LoomCompiler_test`/`LoomContextMemory_test` 不改仍绿。
- [x] 1.3 `LoomRunner.cj` 接入 `LoomExecution`：构造 persona/skills/policy 快照、步骤闭包 `enter/exit`、`finally` 用 ctx 的 turns 提炼记忆与观察者调用；验证：`LoomRunner_test.testHostIsUnboundAfterRun` 与既有菱形/工具/LLM 用例通过，新增并行两流隔离用例通过。

## 2. 失败与取消的配对结算

- [x] 2.1 `LoomExecution` 增加步状态/blocked 计数/firstError 记账；`LoomRunner.bodyOf` 捕获步骤异常、传播 blocked 墓碑并保证 sink 发 `End`；`runCompiled` 在流程结束后抛首个异常或取消错误；验证：新增并行分支抛异常不挂死、汇聚屏障结算、同步异常原样上抛用例先红后绿，并验证 finally 提炼 outcome=failed。
- [x] 2.2 验证原有 `LoomRunner_test` 全部回归通过（同步/并行菱形、顺序链）。

## 3. 超时吊销

- [x] 3.1 `LoomTimeout.cj` 增加 `LoomCancelToken`、锁保护 `TimeoutBox` 字段、超时取消令牌；`BackgroundTasks.cj` 的 `recordWithTimeout` 使用令牌，取消后放弃写入；验证：`BackgroundTasks_test` 新增「超时后不写记忆」「令牌已取消拒绝写入」用例先红后绿，既有快速/异常/超时用例保持通过。

## 4. 工具白名单、能力与配额

- [x] 4.1 `ToolScope.cj` 增加 `parseWhitelist`、`verifyPlanNames`；`LoomService.confirmFlow`/`executeNow` 接入白名单校验并传递 `allowedTools`；验证：`LoomCapability_test` 中「确认编译拒绝白名单外步骤」「动态工具调用同受约束」「空白名单兼容」用例先红后绿。
- [x] 4.2 `LoomHostApi.callTool` 接入一次性能力（authorize→claim→调用）与 `LoomExecution` 配额；验证：能力重复消费被拒、取消后能力失效、工具/LLM 配额耗尽 fail-closed 用例通过。
- [x] 4.3 `f_llm/src/tool/LLMToolLoop.cj` 增加可选 `ToolLoopGuard` 与取消/拒绝时的 `tool_call_id` 配对结果；验证：`LLMToolLoop_test` 新增取消补齐与守卫拒绝配对用例先红后绿，既有循环用例通过。

## 5. 流程级取消、截止时间与观测摘要

- [x] 5.1 `LoomExecution.cancel()` 单调推进 epoch；新增 `LoomExecutionHandle`、`LoomRunner.runHandle` 与 `run/runCompiled` 可选 `timeoutMs`；`LoomService.executeNow` 透传 `limits`/`observer`/`timeoutMs`；检查点在步骤入口、`callLlm` 前后、`callTool` 授权前生效；验证：`LoomCancellation_test` 中外部 cancel 中断在途 LLM、timeoutMs 到点有界返回、迟到结果不入 outputs/turns 且 droppedLate 增长用例先红后绿。
- [x] 5.2 `LoomExecutionObserver` 摘要：`runCompiled` 结束时产出成功/失败/取消摘要，观察者异常不影响流程；验证：`LoomCancellation_test` 的观察者摘要与异常隔离用例通过。

## 6. 流程定义提交门控、版本与生命周期守卫

- [x] 6.1 `LoomFlow` 增 `version` 与 `snapshot()`；`LoomRegistry.put/get/update/remove/restore/compiledFlows` 改为快照隔离 + store-first 提交 + 原子读改写 + 版本递增；验证：新增「存储写失败不改内存」「版本递增与快照隔离」「update 原子读改写」用例先红后绿，既有 `LoomRegistry`/`LoomStoreGateway` 相关测试通过。
- [x] 6.2 `LoomService`：`execute` 覆盖保护（可选 `overwrite`）、`confirmFlow` 状态机拒绝 `clarifying`、`executeNowIf(name, version, ...)` 版本校验；`Supervisor` 路由携带版本并按版本派发、漏洞版本摘除路由；`LoomGatewayHolder` 加锁；`LoomWiring.reset()`；验证：`LoomService_test`、`Supervisor_test` 新增非法状态/覆盖保护/版本不符摘除/正常版本派发用例先红后绿，既有 `Supervisor_test` 全绿。
- [x] 6.3 定时任务重入守卫与异常日志：`LoomTaskGate`（`LoomScheduler.cj`）、`JitTicktockTask` 可选 `host` 与每触发独立上下文、`ScheduleFunctions` 守卫；验证：`JitTicktockTask_test` 新增重入跳过、阻塞结束后可再触发、显式 host 使用独立上下文用例先红后绿，既有用例通过。

## 7. 文档与规格副本

- [x] 7.1 更新 `f_llm/doc/loom.md`（执行上下文/取消/白名单/版本/协作式取消边界）、`f_llm/README.md` 与 `README_en.md` 文档索引补 `doc/spec/vharness/`；验证：中英 README 索引一致、文档描述与实现一致。
- [x] 7.2 propose 产物同步到 `f_llm/doc/spec/vharness/`（proposal/specs/design/tasks）；验证：目录文件与 `openspec/changes/vharness/` 一致。

## 8. 集成验证

- [x] 8.1 `cjpm build` + f_llm 全量 `cjpm test` 已执行（WSL Ubuntu 24.04，真实 PostgreSQL/MySQL/bge-m3）：loom 包 321/321 通过；仅余与本变更无关的基线失败（EvolutionLease/TimeUuid 3 条与 MySQL 集成 10 条，独立复跑可复现，本变更未触碰 store/dao/f_util）。
- [x] 8.2 `openspec validate vharness --strict` 通过，按 verify 检查三对齐；验证：validate 退出码 0，verify 报告无 CRITICAL。
- [ ] 8.3 归档后以 OpenSpec 最终版覆盖更新 `f_llm/doc/spec/vharness/`；验证：目录与归档版逐文件一致。

## Workflow follow-up

- 归档后提交并在需要时推送；本变更不改 `cjpm.toml` 版本号，不建 tag。
