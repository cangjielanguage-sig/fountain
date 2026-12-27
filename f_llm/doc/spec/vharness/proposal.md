# Proposal

## Why

loom 已经有并发执行能力（`parallel: true` 走 `AsyncFlow`，每个任务 `spawn` 新线程），也有多个并发入口（Supervisor/A2A 派发、定时任务、`loomExecute(execute=true)` 的嵌套执行、`LoomTimeout` 的后台线程）。但它的运行态仍放在进程级静态变量里：`LoomHostApi` 的 `current`/`values`/`personaText`/`skillText`、`LoomContextLog` 的 `turns`/`active` 全进程唯一；`parallel` 分支抛异常时 `AsyncFlow` 的 `End` 事件永远不会触发，`waiter.get()` 永久阻塞；`LoomTimeout` 的跨线程字段没有同步且超时后动作继续写外部状态；工具白名单 `ToolScope.verifyPlan` 在生产路径没有任何调用点；`LoomRegistry.put` 先改内存再写库、读改写无版本。这些正是 vHarness 论文（`f_llm/doc/vharness/vharness.md`）定义的异步安全（G1 上下文配对、G2 受中介的工具执行、G3 生命周期代次）问题。

vHarness 的做法表明：不需要推翻现有外围生态，只要把**安全攸关的控制状态**收进每执行的上下文，配以单调代次（epoch）吊销迟到结果、一次性能力（ActionCap）约束工具执行、提交门控写库与代次快照，就能低成本消除这一类缺陷。loom 不需要（也没有条件照搬）Verus 证明栈与 Rust/Wasm 微内核，本变更把这些机制工程化落到 `f_llm.loom`，详细依据见 `f_llm/doc/vharness/loom-improvements.md`。

## What Changes

- **执行级上下文隔离**：新增 `LoomExecution` 与线程绑定的 `LoomExecutionContext`，每次流程执行拥有独立的 host、输出表、人格/技能快照、对话 `turns`、策略、epoch 与配额；`LoomHostApi`、`LoomContextLog` 改为按当前执行上下文路由的薄门面，无上下文时回落旧的进程级 legacy 行为（测试与脚本兼容）。`LoomRunner`、`JitTicktockTask` 改用执行上下文。
- **并行/串行失败与取消的配对结算**：`LoomRunner` 捕获步骤异常并沿 DAG 传播 blocked/cancelled 标记（墓碑），汇聚屏障仍结算、sink 仍发出 `End`，流程结束后抛出第一个失败；`AsyncFlow` 中分支异常不再挂死调用线程。
- **超时吊销**：`LoomTimeout` 增加加锁/原子同步与取消令牌；`MemoryRecorderTask.recordWithTimeout` 超时后放弃写入；迟到结果不再污染其他执行。
- **流程级取消与截止时间**：`LoomExecution.cancel()` 单调推进 epoch；新增 `LoomRunner.runHandle(...)` 与 `LoomExecutionHandle`，`LoomRunner.run` / `runCompiled` / `LoomService.executeNow` 增加可选 `timeoutMs`；在 `callLlm`、`callTool`、步骤边界按代次丢弃迟到结果并记录取消。
- **执行点工具授权与配额**：`ToolScope` 接入生产路径——流程声明了 `tools`/`mcps` 白名单时，`confirmFlow` 校验计划、执行期 pin 进上下文；`jit` 片段内的 `loomCallTool` 同样受白名单约束；未声明（两者均为空）保持既有不限制行为。引入一次性 `LoomActionCap`（绑定执行、epoch、工具名与参数）与 `LoomExecutionLimits`（LLM/工具调用上限）。`LLMToolLoop` 增加可选 `ToolLoopGuard` 与取消时补齐每个 `tool_call_id` 的配对结果。
- **流程定义提交门控与版本**：`LoomRegistry.put/remove` 先成功写 store 再发布内存（失败不改变内存）；新增 `update` 原子读改写；`LoomFlow.version` 单调递增；`confirmFlow` 拒绝 `clarifying` 等非法状态；`execute` 对同名已编译流程默认拒绝覆盖（需显式 `overwrite=true`）；`Supervisor` 路由携带流程版本并在派发时原子校验；`LoomGatewayHolder` 懒建加锁；新增 `LoomWiring.reset()` 清理进程级单例。
- **生命周期守卫与可观测性**：定时任务按名字做重入守卫（上一轮未结束则跳过并记 warn）、异常记日志；新增可选 `LoomExecutionObserver` 输出执行摘要（调用数、丢弃迟到数、结果）；同步更新 `f_llm/doc/loom.md` 与 README 文档索引。

不改变既有 public 方法的调用方式（只追加带默认值的可选参数与新增类型/方法）；未声明白名单的存量流程行为不变。

## Capabilities

### New Capabilities

- `loom-execution`: loom 异步执行安全——每执行上下文隔离、失败/取消配对结算、超时与代次吊销、执行点工具授权与配额、流程定义提交门控与版本、调度生命周期守卫与执行可观测性。

### Modified Capabilities

无（`openspec/specs` 当前没有 loom 相关 capability；本变更引入 `loom-execution`）。

## Impact

- **代码**：新增 `f_llm/src/loom/LoomExecution.cj`；修改 `LoomHostApi.cj`、`LoomContextLog.cj`、`LoomRunner.cj`、`LoomTimeout.cj`、`BackgroundTasks.cj`、`JitTicktockTask.cj`、`LoomScheduler.cj`、`LoomRegistry.cj`、`LoomService.cj`、`Supervisor.cj`、`LoomWiring.cj`、`ToolScope.cj`、`ScheduleFunctions.cj`，以及 `f_llm/src/tool/LLMToolLoop.cj`。
- **测试**：新增 `f_llm/src/loom/LoomExecution_test.cj`、`LoomConcurrency_test.cj`、`LoomCancellation_test.cj`、`LoomCapability_test.cj`；补充 `LoomRunner_test.cj`、`LoomService_test.cj`、`Supervisor_test.cj`、`BackgroundTasks_test.cj`、`JitTicktockTask_test.cj`、`LoomRegistry` 相关用例与 `LLMToolLoop_test.cj`。回归跑 f_llm 全量 `cjpm test`。
- **文档**：`f_llm/doc/loom.md` 更新执行语义与已知边界；`README.md` / `README_en.md` 文档索引补 `doc/spec/vharness/`；规格副本落盘 `f_llm/doc/spec/vharness/`。
- **兼容性/依赖**：无新增第三方或中心仓依赖；不改 `f_egraph` 公共契约；既有调用与测试断言保持成立（`LoomRunner_test.testHostIsUnboundAfterRun` 等）。
