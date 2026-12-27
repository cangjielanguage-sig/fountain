# f_llm.loom 借鉴 vHarness 的改进方案

> 依据：同目录 `vharness.md`（论文与 veriDSH 开源项目学习笔记）、`vHarness-arxiv-2612.20556.pdf`。
> 范围：`f_llm.loom` 包及其直接使用的入口/宿主类（`LoomHostApi`、`LoomContextLog`、`LoomTimeout`、
> `LoomRunner`、`LoomService`、`LoomRegistry`、`Supervisor`、`JitTicktockTask`、`LoomWiring`），
> 以及相邻的 `f_llm.tool.LLMToolLoop`。不修改 `f_egraph` 的公共契约。
> 原则：借 vHarness 的**架构与状态机思想**，不搬 Verus 证明栈、Rust/Wasm 微内核与描述符 arena——
> 在仓颉、单进程、流程编排这个规模上，把「执行态隔离 + 代次吊销 + 提交门控」做扎实，收益远大于照抄形式化证明。

## 0. TL;DR

1. **最急的问题不在「没有形式化验证」，而在执行态放在了进程级 static 上。** `LoomHostApi` 的
   `current`/`values`/`personaText`/`skillText`、`LoomContextLog` 的 `turns`/`active` 都是全局唯一的；
   而 `parallel: true` 会走 `AsyncFlow`，每个任务 `spawn` 新线程，且 Supervisor（A2A）、定时任务、
   HTTP 入口都可能同时跑多条流程。两条流程并行时会互相 `bind/unbind`、清空输出表/人格/技能、清空
   对话上下文——正好对上 vHarness 的 G1「上下文配对错乱」。
2. **超时/取消没有「吊销权」**：`LoomTimeout` 只是「调用方先返回」，后台线程继续跑且字段无同步；
   迟到的 `callLlm` 可能被记进**下一个**流程的上下文，迟到的写记忆可能重复落库。对应 vHarness 用
   `epoch` 一次性吊销迟到回调的解法。
3. **并行分支抛异常会让流程永久挂死**：`AsyncDispatcher` 的 `spawn` 不做异常捕获，失败分支不发
   后继事件 → `JoinBarrier` 永不释放 → `waiter.get()` 无超时等待。对应 vHarness 的 fail-closed 与
   「每个调用必须配对结果或取消标记」。
4. **工具白名单只存在于测试里**：`ToolScope.verifyPlan` 在生产路径没有任何调用点，`LoomHostApi.callTool`
   直接 `FunctionMediator.call`，JIT 片段里的 `loomCallTool` 可调任意已注册工具。对应 G2「受中介的工具执行」。
5. **流程定义写库是「先改内存后写库」、读改写无原子性、无版本**：store 写失败时内存与库分叉；
   并发 confirm/execute 后写覆盖。对应 vHarness 的提交门控与幂等恢复（loom 只需覆盖定义状态，不必上执行级 WAL）。

分三阶段落地：**P0** 执行级上下文隔离、并行失败收敛、`LoomTimeout` 同步；
**P1** 执行点工具能力/配额、流程级取消与截止时间、Registry 提交门控与版本；
**P2** 调度重入守卫、路由版本化、可观测性与测试加固。

## 1. 为什么 loom 需要这些思想

### 1.1 vHarness 的最小思想集（与本方案相关部分）

- **微内核切分**：快变、庞大的外围（UI、插件、I/O）不保证；把安全攸关的**控制状态**放进一个小而
  稳定的核心里，外围只能经窄接口请求变更。
- **Async Safety（G1/G2/G3）**：任意异步事件交错下，(G1) 每个工具调用唯一配对结果或取消标记；
  (G2) 只执行当前有效且经审批、参数一致的工具调用；(G3) 插件/P 生命周期在活跃依赖结束并逆序清理后
  才换代。
- **机制**：私有状态表 + 描述符代次（`gen`）、任务 `epoch`（取消/崩溃时 +1，迟到回调按
  `birth_epoch < epoch` 丢弃并写 `CancelledTombstone`）、一次性的 `ActionCap`（绑定 epoch 与已批准
  参数）、批次门控的 steering、提交门控的日志（只在不可逆转换前落盘）、每执行 pin 快照。
- **边界诚实**：已经下发给 OS/外部系统的操作可能仍会完成，vHarness 不假装回滚，只保证**状态不再被
  迟到结果污染**。

### 1.2 loom 的代码事实（与本方案对应）

#### 1.2.1 共享静态的执行态与真实并发并存

`f_llm/src/loom/LoomHostApi.cj:22-30` 的注释自认「**单线程使用**……并发流程需各自持有独立进程」，
但代码里没有任何东西强制这个假设：

| 运行态 | 位置 | 被谁改/清 |
|---|---|---|
| `current`（本次执行的 host） | `LoomHostApi.cj:47` | `bind`/`unbind`（`:54-66`）；`LoomRunner` 在开头 bind、`finally` unbind（`LoomRunner.cj:219,235`） |
| `values`（`{step.output}` 输出表） | `LoomHostApi.cj:49` | `bind` 时清空（`:57`）；`taskEvent` 写入（`:262-267`）；`render` 拷贝快照（`:73-145`） |
| `personaText` / `skillText` | `LoomHostApi.cj:212,235` | 每条流程 `setPersona`/`setSkills`，`finally` 清空（`LoomRunner.cj:194,214,236-237`） |
| `turns` / `active`（临时上下文） | `LoomContextLog.cj:51-53` | 每条流程 `begin()` 重置、`record` 追加、`finally` 快照后 `clear()`（`LoomRunner.cj:217,233-234`） |
| 记忆策略 / 人格归属 | `LoomMemoryPolicy.cj:74-95`、`LoomCharacterScope.cj:28-58` | 进程级单例，运行期改策略会影响在跑的流程 |
| 服务/宿主/调度器/存储网关 | `LoomFunctions.cj:28-55`、`LoomScheduler.cj:53-70`、`LoomHostApi.cj:155` | `LoomWiring.wire` 每次覆盖安装（`LoomWiring.cj:103-115`） |

并发入口是真实存在的：

- `parallel: true` → `AsyncFlow`（`LoomRunner.cj:292-311`），`AsyncDispatcher` 对每个可执行支路
  `spawn { ... executor.accept(event) }`（`f_egraph/src/base/AsyncDispatcher.cj:116-128,138-148`）。
- `A2aBridge.cj:38` 的 `SupervisorAgent` 直接调 `Supervisor.dispatch`（`Supervisor.cj:154-197`）→
  `service.executeNow`。
- 定时任务 `ScheduleFunctions.cj:63-86` 到点执行完整流程；`JitTicktockTask.cj:41-52` 直接调步骤闭包。
- `loomExecute(execute=true)` 在流程内可在同线程嵌套调用 `executeNow`（`LoomFunctions.cj:123-129`）。

由此可推出的具体故障（不需要假设极端时序）：

- 流程 A、B 并行：B `bind()` 清空 `values`，A 后续 `{step.output}` 渲染拿不到值；A 先结束执行
  `unbind()`，B 后续 `callLlm`/`callTool` 抛 `loom host is not bound`（`LoomHostApi.cj:150,207`）。
- A 的 `finally` 调 `clearPersona()`/`clearSkills()`，正在跑的 B 丢掉人格与技能注入；A、B 的
  `LoomContextLog` 混在同一条 `turns` 里，B 的 `begin()` 把 A 的上下文清空，最终 A 的记忆提炼拿到
  拼接或为空的记录（`LoomRunner.cj:230-253`）。
- 嵌套执行：内层 `runCompiled` 结束时 `unbind()`/`clear()`，外层流程恢复后失败、上下文丢失。
- `JitTicktockTask` 直接调编译后的步骤闭包，没有自己的执行上下文；生产里若没有别处恰好绑定 host，
  步骤内的 `loomCallLlm`/`loomCallTool` 会直接抛错（测试里是手工 `LoomHostApi.bind` 兜住的，
  见 `JitTicktockTask_test.cj:85,106`）。
- `LoomHostApi.callTool`/`callLlm` 读 `current` 没有加锁（`LoomHostApi.cj:148,200`），跨线程可见性
  依赖未声明的假设。

#### 1.2.2 超时、取消与迟到结果

- `LoomTimeout.call`（`LoomTimeout.cj:38-60`）`spawn` 跑 `action`，调用方每 10 ms 轮询 `box.done`，
  超时返回字符串 `timeout after Nms`；`done`/`value`/`error` 三个字段跨线程读写**没有任何同步**。
- 超时后 `action` 继续执行：`MemoryRecorderTask.recordWithTimeout`（`BackgroundTasks.cj:41-45`）
  会继续写记忆；若调用方重试，就会写两份。若 `action` 里调 `LoomHostApi.callLlm`，此时如果恰好
  有别的流程 `begin()` 了 `LoomContextLog`，迟到的对话会被记到**那条流程**的上下文里。
- 流程级没有取消/截止时间 API：`LoomRunner` 只能在 `parallel` 模式下等 `waiter.get()`
  （`LoomRunner.cj:307`），而 `AsyncDispatcher.get()` 是无限期 `wait()`（`AsyncDispatcher.cj:75-86`，
  另有 `tryGet(timeout:)` 在 `:90-102` 未用）。
- `f_egraph` 的 `QueuedClosureTask` 已经有 `epoch`/`CancelToken`/`cancelledCount`/优先级与
  `cancelPrev`（`f_egraph/src/base/QueuedClosureTask.cj:33-42,151-167`），但 `LoomRunner` 只是把它当
  普通任务壳用（`LoomRunner.cj:266,298`），完全没有利用这套代次/取消基础设施。

#### 1.2.3 并行分支失败会挂死

- `TaskExecutor.execute` 只有 `accepter.accept(task(event))`（`f_egraph/src/base/TaskExecutor.cj`），
  `AsyncDispatcher.asyncExecute` 的 `spawn` 内外都没有 `catch`。分支步骤抛异常时，线程直接结束，
  不产生后继事件。
- 汇聚节点依赖 `JoinBarrier.release`（`LoomRunner.cj:67-95,339`）；一个前驱失败 → 屏障永不释放 →
  sink 步骤不执行 → 无 `End` 事件 → `waiter.get()` 永久阻塞，且 `LoomRunner` 的 `finally`（记忆提炼、
  `unbind`、清理）也不会执行。整个请求线程被挂住。
- 同步模式（默认 `ImmediateFlow`）异常能正常上抛（`runSync` 直接走 `flow.start`），所以这个故障只
  在 `parallel: true` 或模型在计划里写了 `"parallel": true` 时暴露，排查成本高。

#### 1.2.4 工具授权只停留在纸面

- `ToolScope.verifyPlan`（`ToolScope.cj:58-82`）与 `ToolScope.check`（`:36-55`）**只有单测引用**
  （`Plan_test.cj:108-143`），`LoomService.confirmFlow/executeNow`、`LoomRunner.run*` 都没调用。
- 步骤编译后调用 `LoomHostApi.callTool(name, argsJson)`（`LoomCompiler.cj:109-111`、
  `LoomJitBridge.cj:45-49`）→ `DefaultLoomHost.callTool`（`DefaultLoomHost.cj:42-49`）→
  `FunctionMediator.call`（`FunctionMediator.cj:133-135`）。没有按执行实例的白名单、参数绑定、配额或
  审批；`jit` 片段里的 `loomCallTool("任意已注册工具", ...)` 与模型给出的 `tool` 步骤同等放行。
- 计划里的 `tools`/`mcps` 只用于拼 Planner 提示词（`Planner.cj:136-142,294-295`）并落库，执行期不生效。
- `LLMToolLoop`（`LLMToolLoop.cj:47-58`）的工具结果配对本身是好的（失败也写回一条结果，
  `:85-108`），但同样没有执行级授权、调用上限/截止时间；`params.messages` 原地追加，若中途被取消，
  需要保证剩余 `tool_call_id` 也补上取消占位结果，否则破坏模型 API 的配对要求。

#### 1.2.5 流程定义与生命周期

- `LoomRegistry.put` 先改内存再写 store（`LoomRegistry.cj:175-183`），`remove` 同理（`:193-208`）；
  store 抛错时内存已生效 → 与持久层不一致，重启后回到旧版本；并发 `put` 后写覆盖先写，无版本号。
- `LoomService.execute`/`confirmFlow`/`executeNow` 都是「取 flow → 改 → put」三段（`LoomService.cj:72-142`），
  中间没有原子性；同名 `execute` 会静默覆盖已编译（甚至在跑的）流程定义；`confirmFlow` 不看当前状态。
- `Supervisor.dispatch`（`Supervisor.cj:154-197`）在选路模型调用（可能数秒）后复核
  `status(chosen) == COMPILED`，再 `executeNow`——复核与执行之间仍可被并发 delete/覆盖；
  路由表条目没有版本，只能靠 `status` 重查兜底。
- `JitTicktockTask` 异常全吞且无日志（`JitTicktockTask.cj:48-51`）；同名定时任务替换
  （`TicktockScheduler.cj:42-45`）时，上一轮若还在跑不受控；`SkillEvolutionJob` 的每日 CAS 租约
  （见 `doc/loom.md`「多进程：每日租约」、`store/EvolutionLease.cj`）是个好先例，但只覆盖了演进任务。
- `LoomGatewayHolder.get` 懒建网关无锁（`LoomWiring.cj:38-54`），并发首次调用可能建两份。

### 1.3 概念映射总表

| vHarness 机制 | 论文要解决的问题 | loom 的对应问题 | 本方案落点 |
|---|---|---|---|
| 微内核：控制状态私有、外围只走窄接口 | 共享堆被异步外部修改 | `LoomHostApi`/`LoomContextLog` 全局静态被多流修改 | §2.1 每执行 `LoomExecution` + 线程上下文 |
| G1 因果提示完整性（call ↔ result/cancel 配对） | 迟到结果插进新 prompt | 全局 `turns`/`values` 串台；parallel 失败后挂死无墓碑 | §2.1、§2.2 |
| G2 受中介的工具执行 + ActionCap | hook 后参数变化、旧授权复活 | `ToolScope` 没接执行期；无执行级授权/配额 | §2.4 |
| Task epoch + birth_epoch fencing | 取消后迟到回调 | `LoomTimeout` 超时后动作继续写；迟到 LLM 记入新流程 | §2.3、§2.5 |
| 提交门控日志 + 幂等恢复 | 崩溃/半写导致不一致 | `LoomRegistry.put` 先内存后库；读改写无版本 | §2.6 |
| ExtensionDomain 快照/代次（G3） | 热重载破坏活跃依赖 | 调度重入、路由陈旧、技能/策略运行期变化 | §2.7 |
| 宿主 shim fail-closed / 13 条规则 | 错误被吞、半执行 | 异常全吞、失败分支挂死、非字符串结果被吞成空串 | §2.2、§2.7 |
| 每执行 pin 快照 | 活跃期依赖变化 | 当前 persona/skills 是「先 pin 再放全局」 | §2.1、§2.7 |
| 三层证明 / 不变量 | 形式化保证 | 无形式化工具，需要工程化替代 | §4「不变量 + 并发/故障注入用例」 |

## 2. 改进方案

### 2.1 P0-A：引入每执行上下文 `LoomExecution`（状态隔离 + G1）

**目标**：一条流程一次执行拥有自己的 host、输出表、persona/skills 快照、对话 `turns`、策略快照、
epoch 与预算；全局 static 不再承载运行态。并发流程、嵌套流程、定时步骤各自拿得到自己的上下文。

**设计**（新增 `f_llm/src/loom/LoomExecution.cj`；纯控制状态，I/O 仍走 `LoomHost`）：

```cangjie
// 草案（非最终签名）
public class LoomExecution {
    public let id: Int64                 // 进程内单调递增，日志/统计用
    public let flowName: String
    public let host: LoomHost            // 本次执行的 effect 面
    public let persona: String           // 启动时解析并 pin
    public let skills: String            // 启动时解析并 pin
    public let policy: LoomMemoryPolicy  // 启动时快照
    private let mutex = Mutex()
    private var epoch: Int64 = 0
    private var cancelled: Bool = false
    private let outputs = HashMap<String, String>()   // 原先的 LoomHostApi.values
    private let turns = ArrayList<LlmTurn>()          // 原先的 LoomContextLog.turns
    private var activeLog = false
    // ... 预算计数（见 §2.4）
}
```

- **线程绑定**：仓颉标准库里没有 ThreadLocal，但 `Thread.currentThread.id` 可用（`AsyncDispatcher.cj:139`
  已在用）。在 `LoomExecution` 旁加一个进程内 `Mutex` 保护的
  `HashMap<Int64, ArrayList<LoomExecution>>`（线程 id → 上下文栈），提供：
  - `LoomExecution.enter(ctx)` / `LoomExecution.exit()`：在步骤执行线程上压栈/弹栈；
  - `LoomExecutionContext.current(): ?LoomExecution`：取栈顶。
  用**栈**而不是单值，是为了让「流程内嵌套 `loomExecute(execute=true)`」或同线程重入不互相踩。
- **`LoomRunner` 接入点**：`runCompiled` 开头解析 persona/skills/policy 后构造 `LoomExecution`
  （把现有 `LoomHostApi.setPersona/setSkills/bind` 改为写进 ctx）；`runSync`/`runAsync` 中每个
  `bodyOf` 闭包用 `ctx.enter/exit` 包裹 `compiled(e)`（`LoomRunner.cj:262-310,334-365`）；
  `finally` 用 `ctx.snapshotTurns()` 喂给 `LoomMemoryExtractor`，不再调用全局 `clear()`。
- **`LoomHostApi` 改为薄门面（窄接口）**：`LoomHostApi.callLlm/callTool/taskEvent/render` 先取
  `LoomExecutionContext.current()`：
  - 有 ctx → 用 ctx 的 host / outputs / turns；`callLlm` 记到 ctx 的 turns（持 ctx 锁）；
  - 无 ctx（测试、脚本直接调用）→ 回落到旧的进程级 legacy 槽位（保留 `bind/unbind/setPersona/…`
    的现有语义），保证 `DefaultLoomHost_test`、`LoomCompiler_test`、`LoomRenderPerf_test` 等
    现有用例不改也能过。
  - `callStore` 与 `storeGateway` 是装配级配置，不属于单次执行状态，保留进程级（持锁）。
  - 所有对 `current`/`values` 的读取都必须持锁或在 ctx 锁内，修掉 `LoomHostApi.cj:148,200` 的无锁读。
- **`LoomContextLog` 保留为兼容门面**：静态 `begin/record/snapshot/clear/isActive` 全部委托
  `LoomExecutionContext.current()` 的 ctx；无 ctx 时退回原有的静态 legacy 实现（测试直接用了
  `LoomContextLog.clear()/isActive()`，见 `LoomContextMemory_test.cj`）。`MAX_TURNS` 截断逻辑移入 ctx。
  顺带修正一个与注释不符的细节：注释说「保留开头几步 + 最后几步」，实现（`LoomContextLog.cj:79-84`）
  只保留了最后 199 条——要么改实现（头尾各保留一部分），要么改注释，方案里二选一并补用例。
- **`JitTicktockTask`**：给 `create` 增加可选 `host: ?LoomHost`（或从 `LoomServices.currentHost()` 取），
  每次触发创建自己的 `LoomExecution` 并在体内 enter/exit；没有 host 时启动期报错或触发时记录 warn，
  不再依赖「外部恰好 bind 了 host」。
- **`LoomMemoryPolicy` / `LoomCharacterScope`**：启动时读一次快照进 ctx（现有 `LoomRunner.cj:197`
  已是读一次，继续保留）；运行中 `install()` 只影响后续新执行，不改在跑的流程。

**兼容性**：不改任何现有 public 方法签名；`LoomHostApi`/`LoomContextLog` 旧静态 API 保留（legacy
回落），新增 `LoomExecution` 与 `LoomExecutionContext` 为 additive 改动。

**验收**（先写失败用例再改代码）：
1. 两条流程并发（不同线程）交替调用 `callLlm`/`taskEvent`：各自的 `turns`、`values`、persona 互不
   可见；A 先结束不影响 B 继续 `callLlm/callTool`。
2. 流程内嵌套执行另一条流程：内层结束后外层仍能 `callLlm/callTool`，外层上下文完整。
3. `parallel: true` 菱形 DAG：输出表包含各分支 `taskEvent` 的结果，`{step.output}` 渲染正确。
4. 已有 `DefaultLoomHost_test`、`LoomCompiler_test`、`LoomJitTicktockTask_test`、`LoomContextMemory_test`
   零改动通过。

### 2.2 P0-B：并行失败/取消的「墓碑」传播（G1 + fail-closed）

**目标**：任意分支抛异常或流程被取消时，流程能在有限时间内结束并把错误抛给调用方，不挂死、
不静默吞错、不触发不该执行的下游步骤；下游屏障总能把失败/取消当作一次「已结算配对的结局」。

**设计**（只改 `LoomRunner`，尽量不动 `f_egraph`）：

1. 在 `LoomExecution` 中记录每步终态：`running | ok | failed(msg) | cancelled | skipped`，
   以及每个步骤的「到达次数/前驱结果」。`bodyOf` 入口先查 ctx：只要有一个前驱是 failed/cancelled，
   本步骤标记 `skipped`（不调用 `compiled(e)`），但仍按计划把事件（空 data）发给后继，让 `JoinBarrier`
   正常释放；若是汇聚节点仍要等所有前驱到齐后才做这个判断。
2. `bodyOf` 用 `try/catch (e: Exception)` 包住 `compiled(e)`：失败则记录 `failed(msg)`，并把**失败
   标记**沿出边传播（与上一条相同的「跳过但转发」路径），sink 仍会收到事件并走到 `End`。
3. 最外层 `runCompiled`：若 ctx 有失败记录，在 `runAsync`/`runSync` 正常返回（`End` 已触发、
   `waiter.get()` 已释放）之后把**第一个失败**原样抛出——保持同步模式「步骤异常 = 流程异常」的现有
   契约，`finally` 里的记忆提炼也能拿到 `outcome=failed` 并真正执行。
4. `runAsync` 等待改为有界：保留 `waiter.get()` 的同时，`LoomExecution` 维护完成计数；或利用
   `AsyncDispatcher.tryGet(timeout:)`（`AsyncDispatcher.cj:90-102`）循环检查 ctx 终态，兜底
   `LoomRunner` 自己的 `timeoutMs`（见 §2.5），避免任何未预见的事件丢失把调用线程永久挂住。
5. `JoinBarrier` 的 `arrived` 计数归零逻辑不变；只是保证每个前驱无论成败都恰好到达一次（与
   vHarness「每个调用唯一配对结果或取消标记」一致）。顺带在 `LoomExecution` 里记录「最后到达的
   输出」归属步骤，便于排查多路汇聚数据不确定性。

**验收**：
- `parallel: true` 菱形 DAG，中间分支抛异常：`LoomRunner.run` 在有界时间内抛出该异常；失败分支
  的后继与 sink 的 `compiled` 未被调用；`finally` 正常执行一次记忆提炼；无残留线程阻塞。
- 失败分支 + 汇聚：join 仍能结算（下游被 `skipped`），不挂死。
- 回归：现有 `testParallelRunsForkBranches` 与同步模式异常用例行为不变。

### 2.3 P0-C：`LoomTimeout` 的同步与迟到结果隔离（epoch fencing 的最小应用）

**目标**：修掉数据竞争；超时后动作即使仍在本机执行，也不能再污染共享状态或重复写入。

**设计**（`LoomTimeout.cj`、`BackgroundTasks.cj`）：

- 用 `Mutex` 或 `AtomicBool/AtomicInt64`（`std.sync` 已有，`FunctionMediator.cj:39` 用过 `AtomicBool`）
  保护 `done/value/error`，调用方不再直接读裸字段。
- 引入取消令牌：`LoomTimeout.call(token: LoomCancelToken, action: () -> String, timeoutMs)`；超时时
  先 `token.cancel()` 再返回；旧签名保留，内部建临时 token 委托。
- 在会写外部状态的动作里使用 token：`MemoryRecorderTask.recordWithTimeout` 的 `record` 在写之前
  检查 `token.cancelled`，超时后直接放弃写入（已有外部请求可能已发出，按 vHarness 的边界诚实原则
  在文档里说明「已发出的写可能完成」；对可重试的写，用 `executionId` 派生幂等键/查重）。
- 与执行上下文联动：若 `action` 调 `LoomHostApi.callLlm/callTool`，它们同时检查
  `ctx.epoch`/`ctx.cancelled`（见 §2.5），迟到调用直接抛 `LoomException('execution cancelled')`
  或返回明确错误，而不是记进别的流程。

**验收**：
- 人为让 action 睡 200 ms、超时 50 ms：返回 `timeout after 50ms`；action 之后尝试 `record` 不再
  产生记忆条目；无数据竞争告警（多跑并发用例）。
- 超时后立即启动新流程：新流程的 `turns` 不包含旧 action 的迟到 `callLlm`。

### 2.4 P1-A：执行点的工具能力与配额（ActionCap + G2）

**目标**：让 flow 的白名单在执行点真正生效；把「检查 → 执行」收敛为一个受上下文约束的动作，
每次工具/模型调用都有代次与计数约束。

**设计**：

1. **把 `ToolScope` 接进生产路径**：`LoomService.confirmFlow`（编译通过后）与
   `LoomRunner.runCompiled` 入口调用 `ToolScope.verifyPlan(plan, flowTools, FunctionMediator.names())`；
   `flowTools` 从 `flow.tools` 逗号串解析（与 `LoomService.join` 对应）。当前 test
   `Plan_test.cj:136` 期望空白名单拒绝 tool 步骤，保持这个语义；对存量流程的迁移给出两种做法
   在实施时二选一（见 §5 开放问题 1）：严格模式直接拒绝，或先加一个短暂的「违规只 warn」观察窗。
2. **执行级权限集合**：`LoomExecution.allowedTools: ?HashSet<String>`。由 `flow.tools`/`mcps`
   与 `plan.steps` 中实际声明的工具求并集/交集后 pin 进 ctx；`jit` 片段里的 `loomCallTool`
   只能命中该集合。`ToolScope` 增加 `allow(plan, flowTools, available)` 返回集合的纯函数，便于
   `LoomRunner` 复用。
3. **一次调用一张凭证（`LoomActionCap` 的轻量版）**：在 `LoomHostApi.callTool` 内原子完成
   `authorize → invoke → retire`：
   - `authorize(name, argsJson)`：校验 ctx 存在、未取消、epoch 当前、name ∈ allowedTools、
     配额未超、参数长度上限；返回绑定 `(executionId, epoch, name, argsDigest)` 的 cap 描述符；
   - 实际执行使用**同一份** `argsJson`/解析结果，不允许中间层改写（loom 没有 hook，这一步主要
     防「检查与执行分离」的经典 TOCTOU，为将来加 hook 留好位置）；
   - `retire(cap)`：原子把 cap 标为已消耗并计数。迟到、重复消费、过期 epoch 一律拒绝并记日志。
   - `DefaultLoomHost.callTool` 的失败/异常不要吞成空串：统一返回明确的错误内容（或抛出由
     `LoomHostApi` 包装成带工具名的异常），避免「工具失败被当成空输出」。
4. **配额**：`LoomExecution` 记录 `llmCalls`/`toolCalls`/`topLevelSteps`；上限可由可选的
   `LoomExecutionLimits(maxLlmCalls!, maxToolCalls!, ...)` 传入（默认不限制以保兼容；建议在
   `LoomService.executeNow` 提供可选参数）。`callLlm` 每次检查并 `+1`，`callTool` 在 authorize
   里检查；耗尽时 fail-closed 返回/抛出明确错误，且若在 `LLMToolLoop` 中要给对应的
   `tool_call_id` 补一条结果消息。
5. **`LLMToolLoop` 对齐**：每次 `invoke` 前拿 ctx（若存在）做同样的白名单/配额检查；取消或异常
   路径上，为尚未调用的 `calls` 补 `[工具调用已取消]` 的 `ToolMessage`（保持 `assistant` 的
   `tool_calls` 与结果一一配对，照 `LLMToolLoop.cj:54-57` 现在逐个 `add` 的写法，需要在一个
   `try/finally` 里补齐）；`params.messages` 的修改在取消点之后不再继续追加。

**验收**：
- `confirmFlow`/`executeNow` 遇到白名单外的 tool 步骤直接失败，错误信息包含步骤 id 与工具名。
- 声明 `tools=["webSearch"]` 的流程，`jit` 步骤里 `loomCallTool("command", ...)` 被拒；
  `loomCallTool("webSearch", ...)` 放行。
- 配额耗尽时工具调用被拒并返回明确错误，不挂死、不重复执行。
- 工具失败不再被静默转成空串（现有依赖空串的用例逐一确认并更新）。

### 2.5 P1-B：流程级取消与截止时间（epoch fencing 的完整形态）

**目标**：给 `LoomRunner` / `LoomExecution` 提供取消与超过期限就停止推进的能力；取消后不再启动新
动作，**已启动动作的结果被丢弃并配对取消标记**。

**设计**：

- `LoomExecution` 维护单调 `epoch`；`cancel()`：持锁 `epoch++`、`cancelled = true`，把尚未结算的
  步骤标 `cancelled`（墓碑），唤醒/标记完成条件。
- `LoomRunner.run/runCompiled/executeNow` 增加可选 `timeoutMs: ?Int64`（或用
  `LoomExecutionHandle` 让调用方在别的线程 `cancel()`）。新建 `LoomRunner.runHandle(...)` 作为
  新增 API；旧签名不变，内部构造 handle 并等待。
- 检查点（与 vHarness 的「choke point」一一对应）：`callLlm` 调用前捕获 `birth = ctx.epoch`，
  返回后若 `ctx.epoch != birth` 丢弃结果并记录取消；`callTool` 授权与执行前各查一次；步骤入口
  与出口各查一次；`taskEvent`/`render` 只对当前 epoch 生效。检查点之外是任意的用户 JIT 代码，
  **协作式取消**：无法强杀，与 `LoomTimeout` 的现有语义和 vHarness「已下发操作可能完成」一致，
  在 `doc/loom.md` 写清楚。
- 取消后的返回：`LoomRunner.run` 抛 `LoomException('loom flow cancelled: <name>')`（或返回带
  `outcome=cancelled` 的结果，见开放问题 3）；`finally` 仍提炼一条 `outcome=cancelled` 的经验，
  不把取消当成功记。
- 与 `QueuedClosureTask` 的关系：它的 `generation`/`CancelToken` 是任务内同事件顶替的机制，
  粒度更小；流程级取消留在 `LoomExecution.epoch`，不必改 f_egraph。

**验收**：
- 流程第 2 步 `callLlm` 挂起时另一线程 `cancel()`：流程在有界时间内结束并抛取消异常，第 3 步
  未执行，第 2 步的结果不写入 `outputs`/`turns`（或记一条 cancelled 标记），下游 join 正常结算。
- `timeoutMs` 到点行为同上；不留下卡死的 `waiter.get()`。
- 取消后 `LoomContextLog`（ctx 内）不再接收该执行的记录。

### 2.6 P1-C：流程定义与状态转换的提交门控

**目标**：内存与持久层不出现「半提交」；并发操作不互相覆盖；恢复语义明确。**不做执行级 WAL**
（loom 的执行态本来就是内存态，不做崩溃续跑承诺），只把定义状态的转换做成 commit-gated。

**设计**：

- `LoomRegistry` 增加原子更新接口：`update(name, (LoomFlow) -> Unit): ?LoomFlow`（内部同一把
  `mutex` 完成「读取-修改-写回」）；`put` 改为**先 `store.save` 成功再发布内存**（或失败回滚内存
  并把错误抛给调用方，修 `LoomRegistry.cj:175-183`、`:193-208`）；内存发布与写库串行在同一临界区，
  不持有锁做网络 I/O 的权衡需在实现时明确（推荐把 flow 做深拷贝快照后释放锁写库，失败时回滚内存，
  或锁内完成写库——loom 写入频率极低，直接锁内写库更简单）。
- `LoomFlow` 增加 `version: Int64`（每次成功 `put` +1）；`LoomService.confirmFlow` 只在
  `pending`（或显式允许的 `failed`/`compiled` 重编译）状态下推进到 `compiled`，状态机非法转换
  抛错；`execute` 对已存在同名 `compiled` 流程默认拒绝覆盖，除非调用方显式 `overwrite=true`。
- `LoomBootstrap.startup` 的「编译失败标 failed 并落库」（`LoomBootstrap.cj:80-90`）保持；
  启动恢复的 `restoreFailed` 语义不变。
- `Supervisor` 路由与流程版本对齐：`SupervisorRoute` 带 `version` 与 `status`；`dispatch` 选路后
  调 `executeNow` 时传入期望版本（或 `executeNowIfCurrent(name, version, ...)` 原子取快照），
  版本不符/已删除返回 `NO_USABLE`（或重选一次），不在窗口里执行「另一个版本」的流程。
- 记忆提炼幂等（可选加强）：`writeKnowledge` 的 docId 从 `loom:<流程>:<全局序号>` 改为包含
  `executionId`（`loom:<流程>:<executionId>`），同一执行重试不会覆盖/重复；`LoomGatewayHolder.get`
  加锁（`LoomWiring.cj:38-54`）。

**验收**：
- 注入一个 save 必失败的 `LoomStore`：`registry.put` 抛错后 `registry.get(name)` 仍是旧值（内存
  与库不分叉）。
- 两线程并发 `confirmFlow`/`execute` 同名流程：只有一个成功，另一个得到明确错误，最终状态与库
  一致，`version` 单调。
- 选路模型调用期间删除流程：`Supervisor.dispatch` 返回 `NO_USABLE`，不抛「flow not found」，
  也不执行旧版本。
- `clarifying → compiled` 直接确认被拒绝。

### 2.7 P2：生命周期代次与可观测性（G3 的工程化对应）

1. **调度任务重入守卫**：`TicktockScheduler.schedule`/`JitTicktockTask` 为每个任务名维护
   in-flight 标记（或代次）；上一次触发未结束时到点默认**跳过本轮并记 warn**（类似 vHarness 的
   「依赖者未结束不 dispose」），需要并发的任务显式声明 `allowOverlap=true`。`JitTicktockTask.cj:48-51`
   的异常全吞至少补一行 `LoggerFactory.warn`（含任务名与异常）。
2. **路由表代次**：配合 §2.6 的 `version`，`Supervisor.register` 更新时带版本；`routes()` 输出
   版本便于诊断。
3. **快照显式化**：`LoomExecution` 里 pin 的 `persona/skills/allowedTools/policy` 加上来源与
   版本（如技能版本号），日志里可查「这次执行用的是哪版技能」；运行期新注册的工具不进入已启动
   执行的 `allowedTools`（与 `FunctionMediator` 只增不删的现状兼容）。
4. **执行记录（只观测，不承诺恢复）**：可选给 `LoomRunner` 加一个 `LoomExecutionObserver` 回调/
   钩子，记录 executionId、flow、起止时间、步数、LLM/工具调用数、结果、被丢弃的迟到结果数；
   用于验证 §2.3/§2.5 的拦截确实发生。
5. **`LoomWiring.wire` 幂等/重置**：装配会覆盖多个进程级单例；补充统一的 `LoomWiring.reset()`
   或在文档注明「进程启动调一次；测试必须 reset 全部持有者（`LoomServices`、`LoomHostApi` 网关、
   `Supervisor`、`LoomMemoryPolicy`、`LoomCharacterScope`、`LoomSchedules`）」，减少测试间静态污染。
6. **`Supervisor`/A2A 入口并发**：`Supervisor.dispatch` 自身无共享可变状态（只读路由表 + 调
   service），修完 §2.1 后即可安全并发；单测补一条并发 dispatch 用例。

## 3. 不建议照搬的部分

| vHarness 做法 | 为什么不搬 |
|---|---|
| Verus 形式化证明（三层：精化/轨迹归纳/宿主组合） | 仓颉生态没有等价验证器；14K 行核 + 24K 行证明的投入与 loom 规模不匹配。用「明确不变量 + 并发/故障注入用例」替代 |
| Rust + Wasm 同进程内核、标量 ABI、描述符 arena | loom 与控制状态同语言同进程，无跨语言信任边界；`Mutex` + 每执行对象 + 代次足够；描述符化只在「需要跨不可信边界传引用」时才有收益 |
| per-session 串行大内核锁 | loom 的并发是按流程/步骤，粒度天然可控；强行串行会损失 `parallel=true` 的价值 |
| 执行级 WAL / 崩溃续跑 | loom 当前没有「执行到一半重启继续」的产品语义；只对流程定义状态做提交门控即可 |
| 完整的微内核分层（外围服务 / 宿主 shim） | loom 的外围就是 `LoomHost`（工具/LLM/存储），保持接口不变，只把「状态」收进 `LoomExecution` |

## 4. 实施顺序、测试与验收

### 4.1 阶段拆分

| 阶段 | 内容 | 主要文件 | 新增/修改测试 |
|---|---|---|---|
| P0-A | `LoomExecution` + 线程上下文；`LoomHostApi`/`LoomContextLog` 门面化；`LoomRunner`/`JitTicktockTask` 接入 | 新增 `src/loom/LoomExecution.cj`；改 `LoomHostApi.cj`、`LoomContextLog.cj`、`LoomRunner.cj`、`JitTicktockTask.cj` | 新增 `LoomExecution_test.cj`（并发两流、嵌套、菱形、legacy 兼容） |
| P0-B | 并行失败墓碑传播 + fail-closed 返回；`runAsync` 有界等待 | `LoomRunner.cj`（`bodyOf`/`runCompiled`/`runAsync`） | `LoomRunner_test.cj` 增：分支抛异常不挂死、下游跳过、finally 提炼失败经验 |
| P0-C | `LoomTimeout` 同步 + 取消令牌 + 迟到写拦截 | `LoomTimeout.cj`、`BackgroundTasks.cj` | `BackgroundTasks_test.cj` 增：超时后不再写记忆；并发压力 |
| P1-A | `ToolScope` 接入生产；执行级 `allowedTools` + 配额 + 一次性 cap；`LLMToolLoop` 对齐 | `ToolScope.cj`、`LoomHostApi.cj`、`LoomService.cj`、`LoomRunner.cj`、`tool/LLMToolLoop.cj` | 新 `LoomCapability_test.cj`：白名单外 jit 调用被拒、配额耗尽、工具失败可见、取消补齐 tool 结果 |
| P1-B | 流程级 cancel/timeout API + 检查点 | `LoomExecution.cj`、`LoomRunner.cj`、`LoomService.cj` | `LoomCancellation_test.cj`：中途取消/超时不写 outputs/turns、join 结算 |
| P1-C | Registry 提交门控、版本、状态机；Supervisor 版本校验；网关加锁 | `LoomRegistry.cj`、`LoomService.cj`、`Supervisor.cj`、`LoomWiring.cj` | `LoomRegistry_test.cj`、`Supervisor_test.cj`、`LoomService_test.cj` 增并发/失败注入用例 |
| P2 | 调度重入守卫、异常日志、执行观测、reset | `JitTicktockTask.cj`、`LoomScheduler.cj`、`LoomWiring.cj`、`LoomRunner.cj` | `JitTicktockTask_test.cj`、`LoomWiring_test.cj` 增 |

### 4.2 测试原则（与仓库现有严格 RED 约定一致）

- 每条验收点先写**会失败**的用例：并发用两个线程 + 栅栏（`Mutex`/`Condition` 或计数自旋）强制交错；
  失败注入用自定义 `LoomHost`/`LoomStore`（抛异常/阻塞）以及带延迟的 step。
- 并发用例避免 `sleep` 碰运气：用 ctx 回调/观察者等待「A 已 bind、B 已进入」这类确定状态后再推进。
- 公开契约不变：现有用例（`LoomRunner_test`、`LoomContextMemory_test`、`DefaultLoomHost_test`、
  `LoomCompiler_test`、`JitTicktockTask_test`、`Supervisor_test`）必须保持通过，新增能力用新用例覆盖。
- 文档同步：`f_llm/doc/loom.md` 更新「执行语义 / 已知边界」（并发、取消是协作式、白名单语义、
  Registry 提交顺序、调度重入），必要时在 `README.md` / `README_en.md` 的文档索引补本目录。按仓库
  规则，改 README 时中英文要同步。

### 4.3 需要维护的顶层不变量（写进代码注释/文档，作为评审清单）

1. **上下文唯一**：任何 `LoomHostApi` 的运行态读写都能解析到「当前线程栈顶的执行上下文」；没有
   上下文时只能走显式 legacy 路径，且 legacy 状态不参与 `LoomRunner`。
2. **配对完整**：一次执行中每个步骤终态恰好一个（ok/failed/cancelled/skipped）；每次 LLM/工具
   调用要么产生配对结果，要么留下取消标记；流程终结条件不依赖「所有步骤都成功」。
3. **代次单调**：取消/超时只增不减；所有迟到结果按 `birth_epoch != epoch` 丢弃并计数。
4. **授权先于执行**：工具调用在执行点命中执行级白名单与配额；检查与执行使用同一份参数快照。
5. **提交先于可见**：流程定义状态变化先成功写 store 再发布内存；同一名字的并发更新有版本保护。
6. **快照不漂移**：人格/技能/策略/工具白名单在一次执行内不变；运行期变化只影响后续执行。

## 5. 开放问题（实施前需要拍板）

1. **`flow.tools` 为空时的语义**：`ToolScope` 的语义是「空 = 不允许任何工具步骤」，但历史流程与
   测试里可能存在不填白名单却跑 tool 步骤的情况。是先兼容（只 warn）再收紧，还是直接按 `ToolScope`
   语义强制并同步修 `Planner`/存量数据？
2. **`loomExecute(execute=true)` 在流程内嵌套执行**：是允许（用上下文栈支持），还是直接拒绝
   （避免单线程递归执行与资源嵌套）？
3. **取消/超时的返回形态**：`LoomRunner.run` 抛 `LoomException`、返回带 `outcome` 的
   `LoomOutcome`，还是仅在 `LoomResult`/事件里体现？（涉及现有 `executeNow` 调用方约定）
4. **配额字段放哪里**：`LoomExecutionLimits` 走 `LoomRunner`/`executeNow` 可选参数，还是并入
   `FlowPlan` 让模型可声明？模型自声明上限可能被绕过，建议调用方/装配层控制，计划里只作参考。
5. **`LoomContextLog` 超过 `MAX_TURNS` 的截断策略**：改为「开头一半 + 最近一半」还是维持只留最近、
   把注释改成与实现一致？
6. **是否给 `LoomFlow` 的 `version` 落到 SQL**（PG/MySQL `llm_loom_flow` 加列/条件更新），还是
   仅在进程内 `LoomRegistry` 串行化（当前 loom 的写并发很低，单进程足够）？
