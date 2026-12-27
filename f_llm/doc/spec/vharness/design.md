# Design

## Context

动机与问题证据见 `proposal.md` 与 `f_llm/doc/vharness/loom-improvements.md`。设计前的现状约束：

- 语言/运行时：仓颉 1.3、单进程多线程；没有 `await`，并发来自 `spawn` 与 `AsyncFlow`（`AsyncDispatcher` 对每个可执行支路 `spawn`）；线程没有内置 ThreadLocal（可用 `Thread.currentThread.id`，`AsyncDispatcher` 已这样用）。
- `f_egraph` 公共契约保持不动：`AsyncFlow`/`ImmediateFlow`、`QueuedClosureTask`、`JoinBarrier` 只在 `LoomRunner` 侧使用；失败收敛全部在 `LoomRunner` 内完成。
- 兼容性：1.3.x 阶段优先不破坏既有调用与测试断言；`LoomHostApi.bind/unbind/taskEvent/render`、`LoomContextLog` 静态 API 在大量现有测试里直接使用，必须保留。
- loom 的持久层只保存流程定义（源码/状态），执行态本来就不持久化；因此持久化改造只覆盖「流程定义的写入顺序与版本」，不引入执行级 WAL。
- 测试入口：`cjpm test`（WSL Ubuntu 24.04，`cjHeapSize=8GB`）；真实存储（PostgreSQL/MySQL）与 bge-m3（`127.0.0.1:8000`）用于全量回归中的集成用例，本变更不新增数据库表结构。

## Goals / Non-Goals

**Goals:**

1. 每次流程执行拥有隔离的运行态与单调代次，并发/嵌套执行互不干扰。
2. 同步/并行模式下失败与取消都能配对结算、不挂死、不执行不该执行的下游。
3. 超时/取消后迟到结果被丢弃；工具调用受执行级白名单、一次性能力与配额约束。
4. 流程定义写入先成功落存储再发布内存，具备版本与合法状态转换；路由按版本校验。
5. 定时任务可防重入、异常留痕；执行过程可观测；既有测试不回归。

**Non-Goals:**

- 不引入 Verus/形式化证明、Rust/Wasm 微内核、描述符 arena；不改变 `f_egraph`。
- 不实现执行级持久化/崩溃续跑（不做 WAL）；不实现多进程流程定义版本 CAS（SQL 列不在本次范围）。
- 不做恶意插件/子进程的操作系统级隔离；沿用 `f_llm` 既有工具实现与沙箱边界。
- 不重写 `LLMToolLoop` 的模型协议，只追加可选守卫与取消配对。

## Decisions

### D1. 每执行一个 `LoomExecution`，线程栈绑定上下文

- 新增 `f_llm/src/loom/LoomExecution.cj`，包含：
  - `public class LoomExecution`：执行标识、流程名、宿主、启动时解析并 pin 的 persona/skills、策略快照、`allowedTools: ?HashSet<String>`、`LoomExecutionLimits`、可选 `LoomExecutionObserver`、`epoch`/`cancelled`、输出表 `outputs`、对话 `turns` 与 `logActive`、步状态与 blocked 计数、`firstError: ?Exception`、LLM/工具调用计数、`droppedLate` 计数。所有可变字段由该实例自己的 `Mutex` 保护。
  - `public class LoomExecutionContext`：进程级 `Mutex` 保护的 `HashMap<Int64, ArrayList<LoomFrame>>`（线程 id → 帧栈），帧记录 `(execution, birthEpoch)`；提供 `enter(execution, birthEpoch)` / `exit()` / `current(): ?LoomFrame` / `currentExecution(): ?LoomExecution`。用栈而非单值，支持流程内嵌套执行/同线程重入。
  - `public class LoomActionCap`（包内构造）、`public class LoomExecutionLimits`、`LoomExecutionSummary`、`public interface LoomExecutionObserver`。
  - `LoomCancelToken` 放在 `LoomTimeout.cj`（见 D4）。
- `LoomRunner` 在每次步骤执行时 `enter(ctx, birthEpoch)` / `finally exit()`；`runCompiled` 自身直接持有 `ctx` 做清理、提炼与观察，不依赖调用线程的栈。
- 编号用一个 `AtomicInt64` 计数器（`std.sync` 可用，`FunctionMediator` 已用 `AtomicBool`）。
- **替代方案**：每线程传显式 `LoomExecution` 参数给 JIT 步骤闭包——否决：要改 `loomCallLlm/loomCallTool/loomStore` 的 JIT 签名与所有编译产物、CodeGen 测试；线程帧栈对步骤源码完全透明。

### D2. `LoomHostApi` / `LoomContextLog` 变薄门面，legacy 状态保留

- `LoomHostApi` 现有静态字段（`current`、`values`、`personaText`、`skillText`）保留为 **legacy 槽位**，仍由原来的 mutex 保护；`bind/unbind/setPersona/clearPersona/setSkills/clearSkills/taskEvent/render/valueOf/callTool/callLlm` 全部保持原签名。
- 路由规则：`LoomExecutionContext.current()` 存在时用上下文状态，否则回落 legacy 槽位。`LoomRunner` 不再调用 `bind/unbind/setPersona/clearPersona/setSkills/clearSkills`，也不再用 `LoomContextLog` 静态方法管理自身上下文（因此 `LoomRunner_test.testHostIsUnboundAfterRun` 仍然成立：legacy 槽位从未被 runner 绑定）。
- 上下文路径的关键行为：
  - `callLlm`：取当前帧；`ctx.checkAndCountLlm()`（配额、取消检查）；`birth = frame.birthEpoch`；调用 `ctx.host.callLlm`（人格/技能前缀从 ctx 快照读取）；返回后若 `ctx.epoch() != birth` 或已取消 → `ctx.noteDroppedLate()` 并抛 `LoomException('loom execution cancelled')`；否则 `ctx.recordTurn(LlmTurn(model, system, input, output))`（记录原始 system，不含人格/技能前缀，沿用旧语义；`logActive` 时按 `LoomContextLog.MAX_TURNS` 截断）。若宿主调用自身抛异常，不记 turn、原样上抛。
  - `callTool`：取当前帧；`verify` 在 `LoomExecution.authorizeTool` / `claimTool` 完成（D5），然后调用 `ctx.host.callTool(name, argsJson)`。
  - 跨 JIT 边界记录原始失败：JIT 会把宿主/预定义函数抛出的异常包装成带 `code/site/变量` 的通用错误，丢失原始 message。上下文路径在 `authorize/claim/checkAndCountLlm/host.callTool/host.callLlm` 外层捕获原始 `Exception`，先 `execution.recordFailure(e)` 再上抛；`bodyOf` 的首次失败记录便保留原始异常类型与消息（取消异常不记失败）。
  - `taskEvent`：取当前帧；仅当 `frame.birthEpoch == ctx.epoch() && !ctx.isCancelled()` 时写入 `ctx.outputs`，仍返回 `TaskEvent`；runner 在步骤返回后按 epoch 决定是否采用结果。
  - `render`：从 ctx.outputs 取快照后锁外替换（沿用单遍扫描实现）；无上下文走 legacy `values`。
  - `callStore`：属于装配级配置，保持进程级 `storeGateway`；不依赖执行上下文（记忆提炼在上下文之外也要能用）。
- `LoomContextLog` 静态方法：当前线程有帧则委托该帧的 `ctx`（`begin/record/snapshot/clear/isActive`）；无帧回落旧静态实现，保证 `LoomContextMemory_test` 等直接调用 `clear()/isActive()` 的用例不变。
- 顺带修正 `MAX_TURNS` 截断：保持只保留最近 199 条的行为不变（不改外部可观察行为），仅把注释改成与实际一致——避免为纯注释差异改数据行为。
- **替代方案**：把所有状态都移入上下文并删除 legacy——否决：现有十多个测试与脚本依赖 `LoomHostApi.bind` 直接调用 JIT 步骤，破坏面无收益。

### D3. 失败/取消的墓碑传播（G1 + fail-closed）

- `LoomExecution` 维护每步的 `blocked` 计数（`markBlocked(stepId)`、`isBlocked(stepId)`）与步状态（`ok`/`failed`/`cancelled`/`skipped`），以及 `firstError: ?Exception`。
- `LoomRunner.bodyOf` 改写（同步与并行共用同一闭包）：
  1. `JoinBarrier.release(id)` 返回 false → `DummyEvent`（不变）。
  2. 屏障释放后若 `ctx.isCancelled()` 或 `ctx.isBlocked(id)` → 标记 steps 为 cancelled/skipped，按出边构造事件（失败/取消标记传播）或对 sink 返回 `End`，**不调用 `compiled(e)`**。
  3. 否则在 `enter(ctx, birth)` / `exit()` 内执行 `compiled(e)`：
     - 抛 `Exception`：若 `ctx.isCancelled()` 标 cancelled，否则标 failed 并 `ctx.recordFailure(error)`；然后与第 2 步同样传播 blocked：对每个后继先 `ctx.markBlocked(target)` 再发出目标步骤事件（分叉用 `MultiEvent`，sink 返回 `End`）。
     - 返回后若 `ctx.epoch() != birth` 或 `ctx.isCancelled()` → `ctx.noteDroppedLate()`、标 cancelled、按 blocked 传播。
     - 否则标记 ok，保持原有 `record.set(produced)`、下游事件构造与 sink `End` 逻辑不变。
- 因每个前驱无论成功/失败/取消都恰好到达一次，`JoinBarrier` 必然释放；sink 必然发出 `End` 并触发执行级结束闸门（`LoomExecution.markEnded()`）。`runAsync` 用本执行的结束闸门等待流程结束，不再调用 `AsyncDispatcher.get()`：该全局单例的共享条件变量在多条 AsyncFlow 串行时会被旧流程/其他线程的 `notifyAll` 误唤醒，导致 `tryGet().getOrThrow()` 偶发 `NoneValueException`。
- `runCompiled` 在流程返回后：若 `ctx.firstError()` 存在则原样抛出；否则若 `ctx.isCancelled()` 抛 `LoomException('loom flow cancelled: <name>')`；否则返回最后事件。同步模式下异常也改为「传播墓碑 → 流程收尾 → 抛出原异常」，异常消息与类型不变，finally 记忆提炼以 `failed` 执行。
- 记录结果时 `record.set(produced)` 只对成功步骤执行，失败/取消分支不覆盖最后成功事件。

### D4. `LoomTimeout` 线程安全与取消令牌

- `LoomCancelToken`：`Mutex` 保护的 `cancelled: Bool`，`cancel()`、`isCancelled()`。
- `LoomTimeout` 的 `TimeoutBox` 字段（`done/value/error`）全部在 `Mutex` 内读写；轮询循环每 10 ms 在锁内取一次快照；超时时调用本次调用的 token（未传则内部新建）的 `cancel()` 并返回 `timeout after Nms`。
- 签名：`public static func call(action: () -> String, timeoutMs: Int64, token!: ?LoomCancelToken = None): String`（旧调用无需改动）；`BackgroundTasks.MemoryRecorderTask.recordWithTimeout` 创建 token，动作闭包在写之前检查 `token.isCancelled()`，为真直接返回空串不写存储；超时由 `LoomTimeout` 负责 cancel。
- 边界诚实：已发出的外部存储在进程内无法撤回；令牌只保证「醒来后检查到取消不再写」，测试据此验证。
- **替代方案**：用 `Future`/线程池等待带超时——仓颉现有 `LoomTimeout` 语义就是「调用方按时返回」，保持兼容；只补同步与令牌。

### D5. 工具白名单、一次性能力与配额

- `ToolScope` 追加两个纯函数，不改既有 `check/verifyPlan` 语义：
  - `public static func parseWhitelist(tools: String, mcps: String): ?HashSet<String>`：按 `,` 拆分、`trimAscii()`、去空去重；两者都为空返回 `None`；否则返回并集集合。
  - `public static func verifyPlanNames(plan: FlowPlan, allowed: ?HashSet<String>): Unit`：`allowed` 为 `None` 直接返回；否则对每个 `kind=='tool' || kind=='mcp'` 的步骤要求 `step.tool ∈ allowed`，否则抛含步骤 id 与工具名的 `LoomException`。
- 接入点：
  - `LoomService.confirmFlow`：解析计划后若白名单非空调用 `verifyPlanNames`，再做编译；状态机只允许 `pending`/`failed`/`compiled` 进入编译（`clarifying` 抛 `LoomException('loom flow is clarifying, cannot compile: <name>')`，编译失败保持原状态）。
  - `LoomService.executeNow/executeNowIf`：解析计划与白名单，`verifyPlanNames` 后再执行；把 `allowedTools` 传给 `LoomRunner`。
  - `LoomRunner.run/runCompiled` 新增可选参数 `allowedTools!: ?HashSet<String> = None`、`limits!: ?LoomExecutionLimits = None`、`observer!: ?LoomExecutionObserver = None`、`timeoutMs!: ?Int64 = None`。
- `LoomExecution` 授权：
  - `authorizeTool(name, argsJson)`：锁内检查未取消、白名单（Some 时）、工具配额（`maxToolCalls >= 0` 且已达上限抛 `LoomException('loom tool quota exceeded: ...')`）；递增工具计数；返回 `LoomActionCap(executionId, epoch, name, argsJson, consumed=false)`。
  - `claimTool(cap, name, argsJson)`：锁内检查 `cap.executionId == id`、`!cap.consumed`、`cap.epoch == epoch`、`!cancelled`、`cap.tool == name`、`cap.argsJson == argsJson`；不满足抛 `LoomException('invalid or expired loom tool capability: <name>')`；满足则 `cap.consumed = true`。
  - `checkAndCountLlm()`：锁内检查取消与 `maxLlmCalls`，递增 LLM 计数。
  - 配额默认 `-1`（不限制），保证存量行为不变。
- `LoomHostApi.callTool` 上下文路径顺序：`authorize → claim → host.callTool`；`claim` 在调用宿主前消费（单次使用、失败也过期）。无上下文 legacy 路径不启用白名单（兼容测试/脚本）。
- `LLMToolLoop`（`f_llm/src/tool/LLMToolLoop.cj`）：新增 `public interface ToolLoopGuard { func beforeCall(name: String, argsJson: String): Unit; func isCancelled(): Bool }`，`run(..., guard!: ?ToolLoopGuard = None)`。每轮 `assistantEcho` 后逐条处理 `calls`：若 `guard` 报告取消（循环前或调用后），剩余调用用 `ToolMessage(content='[工具调用已取消]', tool_call_id=call.id)` 补齐并立即返回 `last`（`finishReason='cancelled'`，不再请求模型）；`beforeCall` 抛异常时该调用返回 `[工具调用失败] name: e`（仍配对），继续下一条。`guard=None` 与旧行为一致。
- **替代方案**：把 `LoomExecution` 直接塞进 tool 包——否决：`tool` 不能反向依赖 `loom`（`loom` 已依赖 `tool`），用可选接口解耦。

### D6. 流程定义提交门控、版本与状态机

- `LoomFlow`：新增 `public var version: Int64 = 0` 与 `public func snapshot(): LoomFlow`（深拷贝 `stepSources` 等所有字段）。
- `LoomRegistry`：
  - `put(flow)`：锁内计算 `next = (old.version ?? 0) + 1`，构造 `candidate = flow.snapshot()` 并设 `candidate.version = next`；若有 store 先 `store.save(candidate)`（抛异常则直接上抛，内存不变）；成功后内存存 `candidate`，并回写 `flow.version = next`（供调用方 `Supervisor.tap(flow)` 使用）。
  - `get(name)` / `compiledFlows()` 返回快照，防止外部修改内部对象；`update(name, transform: (LoomFlow) -> Unit): ?LoomFlow` 在同一把锁内完成「快照 → 变换 → 版本 +1 → 先存 store → 发布内存」；`remove(name)` 先 `store.remove` 成功再删内存。
  - `restore()`：从 store 恢复后 `version` 为 0 的流程在内存中归一为 1，使启动播种的路由版本一致。
  - SQL/f_store 存储格式不新增列：版本是进程内单调计数，跨进程 CAS 留作已知限制。
- `LoomService`：
  - `execute(request, confirm!, overwrite!)`：若同名流程已 `compiled` 且 `overwrite=false` 抛 `LoomException('loom flow already compiled: <name>')`；`pending`/`clarifying`/`failed` 允许重新编排覆盖。
  - `confirmFlow`：走 D5 状态机与白名单校验；成功后 `registry.put` 落库并 `Supervisor.tap(flow)`（带版本）。
  - `executeNow(name, host, input, parallel!, skills!, limits!, observer!, timeoutMs!)` 保持原调用方式；内部走 `executeNowIf(name, 0, ...)` 返回 `?Event`；`executeNowIf(name, version, ...)` 在锁外读取快照后校验存在、`compiled`、`version > 0 && version == expected`（expected<=0 表示不校验版本）；不满足返回 `None`，否则执行。
- `Supervisor`：`SupervisorRoute` 增 `version: Int64`（构造器可选参数默认 0）；`register(..., version!: Int64 = 0)`；`tap(flow)` 与 `install(flows)` 传 `flow.version`；`dispatch` 从候选找到路由版本，调用 `service.executeNowIf(chosen, route.version, ...)`；返回 `None` 时 `unregister(chosen)` 并返回 `NO_USABLE`，否则 `DISPATCHED`。步骤执行异常仍原样抛出（`executeNowIf` 只对「流程缺失/状态/版本不符」返回 None，不吞步骤异常）。
- `LoomWiring`：`LoomGatewayHolder.get` 加 `Mutex`；新增 `public static func reset()` 清理 `Supervisor`、`LoomServices`、`LoomSchedules`、`LoomMemoryPolicy`、`LoomCharacterScope`、`LoomHostApi` 的 store/legacy 绑定与 persona/skills、`SkillCatalog`（若提供 reset）及 `reload`。

### D7. 流程级取消/截止时间与 `runHandle`

- `LoomExecution.cancel()`：锁内 `cancelled = true; epoch++`。
- `LoomRunner` 内部拆成通用 `runCore(plan, steps, host, input, parallel, skills, allowedTools, limits, observer, ctx)`（含 `finally` 提炼与观察者）与等待设施：
  - `public class LoomExecutionHandle`：持有 `LoomExecution`、`Mutex`+`Condition`+`done`/`event: ?Event`/`error: ?Exception`；`cancel()` 调 `ctx.cancel()`；`isDone()`；`wait(timeoutMs!: Int64 = -1): ?Event`（无限/有限等待；完成且失败时抛出保存的异常，成功返回事件；超时返回 `None`）。
  - `public func runHandle(plan, host, input, parallel!, skills!, allowedTools!, limits!, observer!): LoomExecutionHandle`：编译步骤后 `spawn` 驱动线程执行 `runCore`，完成后 `notifyAll` 并保存结果/异常。
  - `runCompiled`：当 `timeoutMs` 为 Some(ms>0) 时，用内部 `startHandle`（复用已编译步骤）并 `wait(ms)`；`None` 则 `handle.cancel()` 并抛 `LoomException('loom flow timeout: <name> after <ms>ms')`（后台继续收尾，调用方有界返回）；`Some(event)` 返回事件。未设置 timeout 时仍在调用线程同步执行（保持现有线程语义与开销）。
  - `run` 透传 `timeoutMs` 等参数。
- 检查点：步骤入口（D3）、`callLlm` 前后（D2）、`callTool` authorize/claim（D5）、`runCompiled` 结束判定。已进入外部 I/O 的步骤无法强杀，取消后在其返回处丢弃结果（与 vHarness「已下发操作可能完成」的边界一致）。
- 返回值：被取消的执行在 `runCompiled` 内抛 `LoomException('loom flow cancelled: <name>')`；后台 `runHandle` 析构时保存同错误。

### D8. 定时任务重入守卫、异常留痕与观察者

- 新增包内 `LoomTaskGate`（放 `LoomScheduler.cj`）：`Mutex` 保护的 `HashMap<String, Bool>`，`enter(name): Bool` / `leave(name)`。
- `JitTicktockTask.create(..., host!: ?LoomHost = None)`：每次触发先 `enter('jit:' + name)`，已运行则 `LoggerFactory.getLogger<JitTicktockTask>().warn(...)` 并直接返回；`try/finally` 保证 `leave`；异常捕获后记 warn（替换现在的静默 `()`）。显式传 `host` 时每次触发构造独立 `LoomExecution` 并以 `enter(ctx, ctx.epoch())` 执行步骤（步骤内 `loomHostApi` 走 ctx）；未传 `host` 时保持旧路径（依赖外部 `bind`）。
- `ScheduleFunctions` 中定时执行完整流程的 body 同样用 `LoomTaskGate` 包住（重入跳过 + 日志）。
- 观察者：`LoomRunner` 在 `finally` 构造 `LoomExecutionSummary(executionId, flowName, outcome, llmCalls, toolCalls, droppedLate, errorMessage)`，调用 `observer.onComplete(summary)`，包一层 `try/catch` 记 warn，不影响流程返回/异常。

### D9. 文档与规格副本

- `f_llm/doc/loom.md` 增补「执行上下文、取消与工具授权（vHarness 机制）」小节，并更新「已知边界」（协作式取消、白名单空值语义、版本为进程内、legacy 绑定仅用于直接步骤调用）。
- `f_llm/README.md` / `README_en.md` 文档索引表补 `doc/spec/vharness/` 一行（中英同步）。
- 评审版与归档后的最终版四件套同步到 `f_llm/doc/spec/vharness/`。

## Risks / Trade-offs

- 【失败/取消墓碑依赖每个分支都发事件】→ 调整 `bodyOf` 时必须保证所有失败路径（同步/异步、分叉/汇聚/sink）都返回真实事件而不是 `DummyEvent`；用并行菱形分支失败、汇聚失败、sink 失败用例覆盖。
- 【后台线程/协作式取消无法强杀】→ 截止时间到点调用方定时返回并抛超时错误，驱动线程在外部调用返回后的检查点收尾；文档明确说明不保证步骤立即停止，不泄漏共享状态（上下文隔离）。
- 【异常跨线程保存并重抛】→ 先写测试验证仓颉允许保存/重抛 `Exception`；若运行期行为异常，退化为保存原异常对象在驱动线程 rethrow 后仅以 `LoomException` 携带消息（在实现中验证，若需偏离设计会回到变更更新）。
- 【白名单收紧影响存量流程】→ 仅当 `flow.tools`/`flow.mcps` 非空时启用；空集合保持不限制并写入测试；`LoomService_test`/`LoomBootstrap_test` 里空白名单菱形工具流程保持通过。
- 【legacy 门面与上下文状态可能混淆】→ 路由只在 `LoomExecutionContext.current()` 有帧时走上下文，`LoomRunner` 不再触碰 legacy；测试覆盖「流程内 bind 不生效」或至少覆盖上下文优先。
- 【注册表先写 store 改变失败语义】→ 现有测试用的存储要么内存要么仅由错误注入触发；新增 `FailingStore` 用例验证失败不改内存；检查 `ExplodingStore` 相关测试仍通过。
- 【版本仅进程内】→ 多进程并发写流程仍可能后写覆盖；已知限制记录在 `doc/loom.md`，SQL 列与 CAS 列为后续可选变更。
- 【Python/Windows 路径与换行】→ 改动文件统一 LF；新 `.cj` 文件加 Apache 2.0 版权头（年份 2026，放 `package` 之前）。

## Migration Plan

- 无数据/表结构/配置迁移；`LoomFlow` 新增字段有默认值，各存储实现无需改动即可往返（旧数据恢复后 `version` 归一为 1）。
- 回滚：直接回退代码提交；无持久化格式变化。
- 新行为对调用方的可见变化：同名已编译流程 `execute` 默认抛错（需 `overwrite=true`）；`clarifying` 流程 `confirmFlow` 抛明确错误；声明了白名单的流程执行时拒绝白名单外工具调用。均在 `doc/loom.md` 与 README 记录。

## Open Questions

- 跨进程流程定义版本 CAS（SQL `version` 列）与配额是否暴露为配置项，留待后续独立变更评估，不影响本次规格与任务拆分。
