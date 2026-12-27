# vHarness：面向 AI Agent Harness 的微内核形式化验证

论文与开源项目学习笔记（整理于 2026-12-27）。论文原文 PDF 存于同目录：
`f_llm/doc/vharness/vHarness-arxiv-2612.20556.pdf`（16 页，1,332,537 字节，SHA-256
`3f8d6a2b18939a391e8ab6507f46083feb55a25c486a20279d81392e3c606e6d`）。

如何把这些思想落到 `f_llm.loom`：见同目录 `loom-improvements.md`。

## 1. 论文信息

| 项 | 内容 |
|---|---|
| 标题 | vHarness: Formally Verifying AI Agent Harnesses via a Microkernel Architecture |
| 作者 | Hengbin Zhang, Dong Du（通讯，dd_nirvana@sjtu.edu.cn）, Erhu Feng, Ming Fu, Yubin Xia, Haibo Chen |
| 单位 | 上海交通大学 IPADS（并行与分布式系统研究所）、领域操作系统教育部工程研究中心、华为 Fields Lab（菲尔兹实验室） |
| arXiv | arXiv:2612.20556v1 [cs.OS]，2026-12-13 提交；DOI 10.48550/arXiv.2612.20556 |
| 篇幅 | 16 页，12 张图；MSC 68N25 / 68T42，ACM D.4.0 / I.2.0 |
| 链接 | https://arxiv.org/abs/2612.20556 （HTML 版：https://arxiv.org/html/2612.20556v1） |
| 开源 | https://github.com/vharness/veriDSH （MIT，Formally Verified DeepSeek Harness） |
| 媒体解读 | 机器之心文章（今日头条转载）：https://m.toutiao.com/article/7722881164955927082/ ，演示视频：https://mp.weixin.qq.com/s/DdU5QtiotBBjEY690phfLg |

一句话概括：把操作系统微内核的思路搬进 Coding Agent 的 Harness——把异步安全攸关的状态控制
逻辑抽到一个用 Rust + Verus 写、编译成 Wasm 同进程运行、经数学证明的小内核里，外围 UI /
LLM 客户端 / 插件 / 子进程执行器保持原 JS/TS 生态不变；基于此构建了 DeepSeek Harness 的
形式化验证版 veriDSH 和 Pi 的验证版 veriPi。

## 2. 问题与动机

### 2.1 Harness 是什么、三类异步故障

Agent Harness（Claude Code、Codex、Pi、DeepSeek Harness/DSH 等）充当「AI Agent 的操作系统」，
控制模型能看到什么上下文、能在本地执行什么操作。典型结构是四子系统循环：Turn Dispatcher、
Session Store、Extension Runtime（插件与 hooks）、Tool Plane（schema/路径检查与 OS 执行）。

JS/TS 的单线程事件循环在 `await` 处把 turn 处理函数切成非原子片段，共享控制状态暴露给随时到达的
Ctrl-C、中途插话（steering）、热重载（HMR）、迟到的回调与崩溃。论文归纳出三类故障（Figure 3）：

1. **Context（上下文记录错乱）**：LLM API 要求每个 ToolCall 唯一配对 ToolResult（或取消标记）。
   若 `await tool(C1)` 期间用户 Ctrl-C 并发送新消息 U2，退出中的子进程迟到回调仍把 Result C1
   追加到 U2 之后 → API 配对报错（HTTP 400）或模型死循环烧 token；steering、分支切换、未 fsync
   的崩溃也会制造孤儿条目。
2. **Mediation（工具授权失效）**：工具先过检查再 `await hook(C1)`，中途 Ctrl-C 取消 turn
   却没吊销授权，恢复后的 handler 照样 `exec(C1)` → 越权执行、文件损坏；截断 JSON、被 hook
   改写的参数、漂移的 edit span 也能绕过初始检查。
3. **Lifecycle（插件生命周期冲突）**：插件 A 在 `await hook()` 期间热重载提前 dispose 了它依赖的
   Provider P，A 恢复后访问已销毁的依赖；或清理逻辑泄漏。连 Cordis 的形式化演算 [50] 在共享堆
   TypeScript 运行期也吃了重入发布与重载竞争。

### 2.2 实测数据（论文对 Pi 与 DSH 的系统分析）

| 指标 | Pi | DSH |
|---|---|---|
| 活跃 turn 处于 await 等待的时间占比（0 ms LLM 延迟） | 88.7% | 98.8% |
| 同上（0.5–1.5 s LLM 延迟） | 99.7%–99.9% | 99.8%–99.9% |
| 核心模块中与中断处理器共享可变字段的 await 点 | 229 | 150 |
| 8 轮中的跨 await 次数 | 1,441 | 936 |
| 持续多工具会话每活跃 turn 的 yield 次数 | 100–180 | 100–180 |
| 代码规模（SLOC） | 159K | 386K（两者合计 545K TS） |

- 审计 22,346 个非 merge commit，识别 **1,093 个核心 bug 修复**（Pi 450、DSH 643），其中
  **88.8%（971/1,093）** 属于上述三类；剔除 247 个混在核心文件里的无状态 UI/配置/传输修复后，
  剩 **846 个有状态控制/中介修复，99.4% 落在三类中**。
- **52 个核心文件各被修 ≥10 次**：同一个不变量被不同异步路径反复打破，说明「打补丁」治不了根。
- 异步事件触发了 1,093 个修复中的 400 个（36.6%）；三类占比：Context 38.1%、Mediation 25.2%、
  Lifecycle 25.5%，其余 service glue 11.2%。
- 外围服务（前端、Provider、插件/工具）占 **74.8%–88.9% SLOC** 与 **74.2%–87.9% 行改动**；
  核心控制包只有 40.1K–42.7K SLOC，其中真正关乎异步安全的状态机更小且稳定（DSH provider
  片段仅约 3.0% SLOC / 3.4% 改动）。→ 全量形式化不现实，但「抽一个小核」可行（Finding 4）。

## 3. 核心定义：异步安全（Async Safety）

**定义 1**：一个 session kernel 是异步安全的，当且仅当在任意异步事件穿插顺序下，每条有限调用轨迹都满足：

| 属性 | 名称 | 内容 |
|---|---|---|
| **G1** | Causal Prompt Integrity（因果提示完整性） | ContextSpace 投影出的每个已结算 prompt 片段中，每个 tool call 唯一配对 result 或 cancellation marker，无孤儿结算 |
| **G2** | Mediated Tool Execution（受中介的工具执行） | 每个被兑换（redeem）的 ActionCap 只能消耗绑定于「已批准且经 hook 改写后参数」的活授权，守恒任务/会话配额，文件编辑限于已验证的字节区间 |
| **G3** | Quiescent Plugin Lifecycles（静默插件生命周期） | 活跃插件在 ExtensionDomain 中构成活跃 Provider 上的无环图，独占租约唯一所有者，disposal 必须等依赖者停止、清理逆序完成 |

安全性之外，Verus 后件还要求**双向（`<==>`）**：合法请求必须能推进，而不是靠全部拒绝来「平凡满足」。

## 4. 设计：微内核化的 harness

### 4.1 分层与分裂内核（split kernel）

- **外围服务（不可信宿主层）**：TUI/Web UI、LLM HTTP 客户端、第三方插件、OS 子进程执行器，全部
  留在原 JS/TS 生态自由迭代，但**不再持有或修改安全攸关控制状态**（不能直接改活跃 prompt
  历史、自批工具执行、扣资源配额、换活跃插件表）。
- **薄宿主 shim（host shim / 兼容层）**：在外部 I/O 边界做**阻塞点插桩（choke-point
  interposition）**，四个阻塞点：`begin_turn`（开 LLM turn）、`claim_cap`（启动 OS 工具/文件编辑）、
  journal flush（落盘日志）、`stage_reload`（暂存插件热重载）。
- **经过验证的 harness 内核**：同进程内以 Wasm 运行，每次调用**同步、非阻塞、run-to-completion**，
  返回下一步 I/O action。内核再分两层：
  - **common vHarness**：与具体 harness 无关的共享核心（任务调度、会话历史与 prompt 视图、工具中介、
    崩溃日志、可用策略模式配置的局部 turn 规则）；
  - **harness 专属薄内核**：veriPi 的转向队列/代数化 hook 表；veriDSH 的 Cordis 依赖图、分阶段
    热重载、嵌套脚本 worker。
- 窄接口：只传标量与字节缓冲的 ABI（72 行可信 SLOC，不共享指针），每 session 一个 Wasm 实例。

### 4.2 四个 OS 风格抽象

| 抽象 | 类比 | 职责 |
|---|---|---|
| **AgentTask** | 进程 | 一次活跃运行或子 subagent：phase、层级化的 turn/token/cost 配额、单调递增的 **epoch**（取消/切分支/崩溃恢复时 +1，使陈旧 in-flight 工作失效） |
| **ContextSpace** | 地址空间 | 把只追加的会话历史与「活跃 prompt 视图」分开（类似物理内存 vs 页表），支持分支 fork 与 compaction 而不覆盖历史，强制 call-result 配对 |
| **ActionCap** | 能力 / 文件描述符 | 单次使用、不可伪造的令牌，任何 OS 工具调用前必须拿到；在 schema、路径、hook 检查通过后签发，绑定**当前 task epoch** 与**已批准的参数字节** |
| **ExtensionDomain** | 内核模块 | 追踪动态插件生命周期、hooks、清理处理器与服务依赖，保证 Provider 在依赖者运行期间存活、热重载干净切换 |

### 4.3 关键机制

**描述符化状态隔离（descriptor-based isolation）**：所有实例存于内核私有索引表（arena），对外只暴露
打包了「槽位索引 + 对象类型 + 8 位 generation 计数器」的整数描述符；槽位释放/消耗时 gen+1，
回收 255 次后永久退役，拒绝陈旧或伪造描述符且不会计数回绕。单 session 可支持数万次工具分配。

**请求-动作模型（request-action）**：内核不回调 JS、不在调用内挂起；服务做异步 I/O，完成后以事件
调内核；内核每次调用原子完成并返回显式的下一步动作。避免重入竞争，也让顺序化验证成立。

**分阶段 hook 续体（staged hook continuations）**：`begin_admit` 检查响应流干净结束、schema 与路径
合法，在续体 arena 放一个 `ParkedOnHook` 槽并返回 `RunHook(s, h_i)`；每个 hook 经 `settle_hook`
推进（Allow / Rewrite 改写参数），全部通过后预留配额，转 `Issued` 并返回一次性的 `ActionCap`
（绑定槽 gen、`birth_epoch`、最终 `approved_bytes`）；OS 启动前 shim 必须 `claim_cap`，只有
任务 epoch 仍活且参数字节匹配才转 `Consumed`。试图跳过 hook、hook 拒绝、过期 epoch 一律拒绝。

**边界负载轻量校验**（避免把 MB 级文本搬进内核，也避免信任服务）：

1. prompt 文本留在服务本地，内核 ContextSpace 只收整数 message ID，投影/compaction 只验证配对；
2. JSON schema 在注册时一次性编译成扁平查找表，准入时线性扫描一遍；
3. `apply_edit`：服务启发式找候选字节偏移，内核在私有缓冲区里验证精确 span 并拼接替换，不碰周边字节；
   落盘由 shim 写同目录临时文件 + fdatasync + 原子 rename 前复验 (inode, SHA-256)。

**epoch fencing（异步中断）**：`cancel_task` 把 task epoch（含子 subagent / 脚本 worker 传递性）加 1，
丢弃未完成的流式 tool block，把未结算调用在 ContextSpace 里配对成 `CancelledTombstone`，同时保留
批次中已结算结果，新用户消息 U2 立刻可入队；之后迟到子进程 `settle_tool` 带 `birth_epoch < epoch`
被当作 no-op 丢弃，无需等旧子进程退出。已发生的文件副作用不假装能回滚。

**批次门控的中途插话（batch-gated steering）**：`queue_steer` 把 steering 消息放进私有 FIFO 暂存队列，
**不推进 epoch**，等当前批次所有调用结算后再原子刷入 ContextSpace。

**提交门控日志（commit-gated WAL）与崩溃恢复**：流式 token 缓存在内存，只在不可逆转换前
（签发 ActionCap、预留子配额、提交 compaction、推进 epoch）才把「长度 + 校验和分帧」的记录刷盘；
重启时截断半写尾记录、回放日志（`recover_journal`），保留 session_id，推进未结束 task 的 epoch，
使被中断调用干净配对取消标记，崩溃前的授权不能重放。

**策略模式（policy modes）**：不同 harness 的局部规则差异（如流中 Ctrl-C：Pi 丢弃草稿，DSH 保留
流式文本但剥掉不完整 tool block；hook 改写参数后：DSH 重跑 schema 检查，Pi 直接接受）编码为静态类型
策略标志，共用同一套证明。

**专属 ExtensionDomain**：veriPi 用带版本号的 hook 表，`/reload` 暂存后下个 turn 生效；veriDSH 维护
无环依赖图，`stage_reload` 写影子表不干扰活跃 turn，退役插件要等活跃依赖者结束、清理按注册逆序
完成（`ack_cleanup`），被禁用的插件只有在旧 generation 完全排空后才能 `enable_domain` 以新 gen 重新启用。

### 4.4 为什么每 session 串行（per-session serialization）

相当于每 session 一把「大内核锁（BKL）」，配对外围并发 I/O 的效应平面。理由：① 跨子系统原子性
（结算一次工具调用要同时检查 epoch、退役 cap、更新配额、提交 ContextSpace），同步完成即免跨锁死锁与
TOCTTOU；② 控制/效应分离——外部 I/O 10 ms~10 s，而内核里复合 turn 控制路径约 12.7 µs（<0.13%）；
③ 证明可处理——顺序状态机精化而非并发分离逻辑；多 session 服务器靠独立 Wasm 实例横向无锁扩展。

### 4.5 范围与假设

- 面向**单事件循环线程** per session 的异步控制面正确性，对抗有 bug/有竞争的 harness 服务、用户中断、
  畸形 LLM 流与进程崩溃；不做恶意插件/子进程的直接 syscall 隔离（那是 OS 沙箱的事）。
- 已发布/闭源 harness（Claude Code、Codex）不在实证范围（但论文认为同构，可复用同一内核）。

## 5. 验证：Verus 三层证明体系

结论先行：**14,320 行可执行 Rust 内核全部通过 Verus 验证，0 admitted axioms**（并证明 Wasm 内无算术
溢出、无越界 panic）。

### 5.1 中断安全因果精化（Interrupt-Safe Causal Refinement）

难点：验证器只查**单次非阻塞调用**，而安全性跨**多次调用组成的 turn**。解法是把抽象状态拆成：

```
Σ = σ_com , σ_inflight , π
```

`σ_com` 是已结算状态（已配对的 prompt span、已结算配额、活跃插件图），调用间所有安全不变量在这里都成立；
`σ_inflight` 放临时工作（parked 续体、未关闭的工具批次、capability、暂存重载）；
`π` 把每个 task 映射到当前 epoch，并用 `(session, epoch, turn)` 标注调度工作的来源。

- 暂存类调用只改 `σ_inflight`（兄弟调用仍可 in-flight）；
- 批次结算才把配对 span 原子提交进 `σ_com`；
- 取消推进 `π` 的 epoch，把已结算结果 (1) 与未关闭调用的取消标记 (2) 一起提交。

**定义 2（Interrupt-Safe Causal Refinement）**：对每个从有效状态出发的 `step(σ, ρ) = (σ', r)` 与日志前缀，要求：
1. **Step Simulation**：`σ'` 有效且 `(σ, r) ∈ AbsStep(σ̄, ρ)`（AbsStep 没有通配 catch-all 分支，失败不会静默丢状态）；
2. **Causal Result Binding**：投递票据 `ticket = (origin, slot)` 时，已结算槽集合必须受限
   （`Settled ⊆ {ticket}` 或 origin 错误即拒），同一 live origin 内退役 arena gen 防重复结算；hook 续体与
   子 task 用同一 origin 守卫；
3. **Idempotent Recovery**：回放日志得到 `recover(J)`，保留已提交历史、隔离未完成 checkpoint 与预算保留，
   且 `recover(journal(σ)) = σ`。

示例：epoch=4 的 Turn 3 发并行调用 1、2 → 1 先结算只动 inflight 且 `Settled ⊆ {1}`；Ctrl-C 使 epoch→5
并把 `[1 result, 2 cancelled]` 提交进 committed；之后迟到的 2 因 `birth_epoch 4 < 5` 被拒；崩溃回放以
幂等方式推 epoch 并隔离 2。

### 5.2 轨迹归纳（Trace Induction）

单步精化只在回调「到达步」检查；但 step t 发出的 hook/子进程可能在任意多次 turn、取消、重载、崩溃之后
才回来。对有限请求-应答轨迹做归纳，证明具体端点的有限轨迹集合包含于规格：
`Tr_fin(Concrete) ⊆ Tr_fin(Spec)`。

- **迟到回调永久失格**：epoch/turn 单调递增，arena 槽 gen 递增且到顶永久退役，所以任何被取消、跨 turn
  或崩溃恢复越过的回调，在未来任意步都被拒。
- **G1**：committed 历史是只追加前缀；发布 span 双向配对；被拒回调不改 prompt 视图。
- **G2**：cap 一经兑换或 epoch 隔离永不复得授权；准入握手/槽位互斥；五个配额维度（turns、tokens、
  cost、calls、children）的已结算 + 已预留不超 session/epoch 上限。
- **G3**：活跃插件图保持无环；独占租约只能在显式释放或 disposal seal 后转给新代；teardown 终止性因为
  每步 drain 严格减少剩余依赖者/待清理项。并用 3 步、4 步「reactivation」轨迹证明 Pending/Disposed
  插件能回到 Active，说明守卫不会把插件「焊死」（非平凡性）。

### 5.3 组合式宿主验证（Compositional Host Verification）

内核轨迹证明只保证「只授权合法动作」，真正执行 OS 工具、插件 disposer、写盘的还是未验证的 TS shim。
不建模 545K 行 TS，而是组合：

```
sys = H ⊗ AbsEndpoint ⊗ W
```

`H` 建模挂起中的事件循环任务、缓存的 task origin、一次性 receipt seal（记录内核授权是否已被消费）；
`W` 记录已启动的 OS 工具、存活/隔离资源、持久日志帧、版本化文件。JS 在两次 await 之间单线程执行，
所以「`claim_cap` 后不等 await 立即 spawn」是一个原子联合转换：AbsEndpoint 兑换 cap、H 消费 receipt
seal、W 记录启动。

把 shim 责任压缩为 **4 类角色、13 条局部适配器安全规则**：

1. **串行化内核入口**：Wasm borrow trap、host busy flag、不让出的 dispatcher、私有 Wasm 内存，回调只能在
   调用之间交错；
2. **同步交接**：claim 后立刻启动工具/清理器、中途不让出；挂起恢复后复查取消；每个 receipt seal 最多用一次；
3. **fail-closed 错误与同步传播**：内核返回非零错误码即中止；epoch 前进时刷新缓存的 origin；先 flush 日志帧
   到盘再报持久化成功；
4. **物理效应平面守卫**：**D1** disposer 超时即隔离（quarantine）；**D2** 长度+校验和分帧的日志恢复；
   **D3** 条件 CAS 文件 rename。

对所有满足规则的 `sys` 轨迹，Verus 证明 4 条端到端性质：(i) 每次记录的 OS 启动都消耗活授权 + 新鲜 receipt
seal，已消耗 seal 跨建模崩溃保留（防崩溃后重放）；(ii) 陈旧回调不改 committed 历史与 W 的启动日志；
(iii) 未隔离的资源绑定与内核活租约一致，超时 key 保持隔离；(iv) 持久日志前缀崩溃后确定性回放，条件编辑原子推进。

### 5.4 可信任基础（TCB）与证明工程

- TCB：Verus/Z3、Rust→Wasm 编译器、标量 ABI 封装（72 行）、受检的 host/OS 边界。
- 数据表示与规格协同设计：inflight 用整数索引 arena 记录代替高阶闭包（一阶状态）；扁平预编译 schema 表、
  字节切片校验器避免递归 AST 与字符串量词；模块边界用 spec 函数可见性「防火墙」封装图可达性、配额和、
  编解码为无量词引理——让 Z3 保持快且模块化。

## 6. 实现与两个 Case Study

- Rust + Verus；**14,320 行**可验证可执行 SLOC，编译为 Wasm（`RefCell::try_borrow_mut` 在 Wasm 内实现
  非重入）；每 session 实例化一次；跨 Wasm 只走标量字节缓冲 ABI（72 行可信 SLOC，不共享指针）。
- 代码复用：veriPi 复用 66.4%、veriDSH 复用 50.7% 已验证内核代码。
- 宿主机 shim（TS）：合计 **17,315 行去重 SLOC（占两者 host SLOC 的 3.2%）**——veriPi 7.3K、veriDSH 11.4K，
  含 1.3K 共享辅助代码；绝大部分是例行类/接口适配、序列化与兼容胶水，安全攸关交接集中在 4 个阻塞点。
- **veriPi**（针对 Pi v1.4.0，159K SLOC，shim 占 Pi SLOC 4.6%）：集中式状态映射到 AgentTask / ActionCap /
  版本化 ExtensionDomain；同时处理 Pi 的**树状对话分支与 compaction**——切分支与 epoch +1 耦合以丢弃旧分支
  迟到回调，compaction 摘要同步 fsync 后再暴露其 ID。
- **veriDSH**（针对 DeepSeek Harness v0.2.2-rc.1，386K SLOC，shim 占 DSH SLOC 3.0%）：每个 DSH runtime
  一个 Cordis 容器配一个专属 ExtensionDomain；Proxy 反射语法留在 shim（插件零改动），依赖图收进内核强制
  无环、确定性激活、逆序清理；hook 流水线开始时 pin 不可变 handler 快照，替换写入影子表，失败回滚，退役租约
  回收或隔离（D1）；DSH 的脚本 worker（Programmatic Tool Calling）建模为子 AgentTask，共享父配额树，每个
  嵌套调用要 ActionCap，父取消或配额耗尽会传递性吊销子 cap 并丢弃迟到 worker 事件。
- 论文披露的署名 AI 使用：vHarness、不变量与规格由人设计实现，AI 只用于编码、证明提示与文字润色，逐行 review。
  作者的教训：LLM 能写局部证明，但常为了通过检查而弱化后件（postcondition），端到端验证不能交给 AI。

## 7. 评测结果

环境：Linux x86-64，Intel Xeon Platinum 8468V（8 核绑定），ext4 on LVM；Node.js 24.11.0、Bun 1.4.4、
Verus 0.2026.08.23、Z3 4.16.0、Rust 1.97.1；丢弃 5 次预热，40 次测量取 p50/p95（消融用 45 组配对试验）。

### 7.1 验证工作量

| 项 | 数值 |
|---|---|
| 可验证可执行 Rust SLOC | 14,320 |
| 单步规格与证明 | 21,875 行（规格+证明:代码 = 1.53×） |
| 轨迹与宿主组合定理 | 2,391 行 |
| Verus 证明检查 | 1,989 个，348.6 s；其中 8 个 runtime crate 1,945 个（884/884 public 函数带显式后件 + 1,061 内部 helper/引理），端到端证明 crate 44 个（27 个命名定理，886/886 public 后件） |
| 宿主 shim 静态检查 | 86 个文件，151 ms |

### 7.2 延迟、内存与扩展性

- 50 turn 会话的 1,960 个热 turn（turn 2–50）：veriPi / veriDSH 在 Node.js 上中位控制延迟分别 **+1.01 ms /
  +1.09 ms**（Bun 上 +1.69 / +2.04 ms），Node 上 turn 控制延迟保持在 1.3–1.7 ms。
- Wasm 编译与 JIT tiering 只发生在 Turn 1（Node 1.5–2.7 ms，Bun 36–55 ms），之后 session 固定复用，延迟到
  Turn 50 不随历史变长而上升。
- 单 session 峰值 RSS 增加 17–36 MiB；额外 session 共享同一编译好的 `WebAssembly.Module`，各 +70 KiB；
  8 worker 无锁扩展到 6.14M ops/s（4.96×）。
- 常规原语（cap 查找、schema/路径检查、5,000 消息 compaction）8–36 µs；`apply_edit` 从 10 KiB 的
  0.33–0.37 ms 线性升到 100 KiB 的 2.7–3.1 ms；压力场景（1,000 token chunk 流、veriPi 50 并发工具
  0.45 ms/工具、veriDSH 100 插件热重载）均 <29 ms。
- 消融（Figure 9）：session 固定复用 Wasm 在 Bun 上快 7.7×–23.6×，Node p95 降 2× 以上；用整数消息描述符
  代替整份 UTF-8 传输，1 MiB 历史下准入与 compaction 19–23 µs（**719–855×**）；注册时预编译 schema
  每次验证快 4.0×–8.6×；commit 门控 fsync 把 1,000 chunk 的落盘从 12.64 s 降到 12.40 ms（**1,019×**）。

### 7.3 端到端 10-turn 多工具工作流

负载：18 次 LLM 请求、50 KiB 文件、8 次 search/edit/write（带 hooks）、Turn 6 Ctrl-C + steering、Turn 9 compaction。

- 默认非 fsync 日志、0 ms LLM 延迟（Node）：veriDSH 全程 **+15.4 ms**（537.8 → 553.2 ms），veriPi
  **+41.8 ms**（73.5 → 115.4 ms）；Bun 上 veriDSH +169.3 ms（50 KiB edit 的标量 Wasm 拷贝）。
- 真实 0.5–1.5 s/请求 LLM 延迟：Node 上额外开销 **+0.64%–0.84%（0.5 s/req）**、**+0.23%–0.30%（1.5 s/req）**，
  Bun 上 +0.55%；墙钟曲线几乎重合。
- 可选的崩溃安全磁盘日志另加 0.99–1.20 s/10 turn（约 100 ms/turn），换取默认非 fsync 日志没有的崩溃恢复保证。

### 7.4 兼容性与故障拦截

- 不改任何测试断言，veriDSH 与 veriPi **100% 通过上游测试，共 17,719 个**（turn loop、工具、SDK、HMR 回滚、崩溃恢复）。
- 63 个可执行故障复现场景（覆盖 G1 的配对/分支 fork/崩溃回放，G2 的 cap/schema/路径约束/文件编辑/嵌套配额，
  G3 的插件依赖/LIFO 清理/租约/失败 HMR）：验证版**全部拦截**；静态分析器 + 故障注入抓住所有注入的 shim 与
  D1–D3 违规。
- 回溯 846 个历史有状态 bug 修复：**结构上防止 440 个（52.0%）**，对异步触发的有状态 bug 为 55.9%；其余是
  遗留日志格式迁移与内核边界之外的 OS 子进程怪癖。

## 8. 相关工作、讨论与局限

- **相关工作**：
  - 经验证系统：seL4、CertiKOS、Verus、Anvil、VeriSMo、CortenMM、RefFS、FSCQ、BPF JIT 验证等；
    vHarness 自称首个把微内核隔离 + Verus 精化用于交互式 Agent Harness 的系统。
  - 隔离与可扩展性：safe language、SFI、字节码验证器、eBPF 验证器等；静态验证任意扩展不现实。
    Cordis 的形式化演算 [50]（Yifan Shi, Wei Zhang, Tianyi Cui, 2026）是纸面推演，**把无环性当外部假设、
    且共享堆无隔离**；veriDSH 用机器证明落地其生命周期/依赖/特效释放规格，并补上 prompt 配对、工具中介、
    崩溃恢复。
  - Agent 系统：AIOS、MemGPT、OpenHands、SWE-agent、各 harness 评测平台；它们都把控制状态放在未验证
    harness 里。vHarness 与进程沙箱（gVisor、Firecracker、cgroup、runc 等）互补。
- **未来工作**：支持更多 harness；引入能力受限 JS runtime、写时复制快照（COW）等。
- **局限/注意**（散见全文）：单事件循环线程模型；恶意插件/子进程不防；闭源同类只做架构适用性讨论；
  可选日志有约 100 ms/turn 成本；剩余约 48% 历史 bug 在核外（日志格式迁移、OS 子进程怪癖）；TCB 含
  Verus/Z3、Rust→Wasm 编译器、72 行 ABI 封装与 host/OS 边界；论文称「源码将在论文发表时开
  （released when the paper is published）」，截至 2026-12-27 仓库形态见下节。

## 9. 开源项目：veriDSH

### 9.1 仓库元数据（2026-12-27 观察）

| 项 | 内容 |
|---|---|
| 仓库 | https://github.com/vharness/veriDSH ，描述「Formally Verified DeepSeek Harness」，MIT |
| 组织 | `vharness`（当前唯一公开仓库是 veriDSH；论文里的 veriPi 暂无公开仓库） |
| 创建 / 最近提交 | 2026-12-17 创建；默认分支 `veriDSH`，最新提交 `63b6da2`（2026-12-26，合并 PR #10 `sync/dsh-rc5`） |
| 热度 | 约 482 star、12 fork（会变动） |
| 分支 / 标签 | 6 分支（`veriDSH`、`master`、`feat/veridsh-desktop-release`、`integrate/veridsh-rc3`、`integrate/veridsh-rc4`、`integrate/veridsh-rc4-macos`）；6 标签：`v0.3.0-rc.2-verified` ~ `v0.3.0-rc.5-verified`、`v0.3.0-rc.4-verified-with-desktop`、`v0.3.0-rc.4-verified-test.1` |
| 上游基座 | DeepSeek Harness（deepseek-ai/deepseek-harness），当前 `package.json` 版本 `0.3.0-rc.5`（论文实验用 `0.2.2-rc.1`） |
| 工程栈 | pnpm monorepo（pnpm 11.28.5），Node `^24.22.3 \|\| >=26.13.1`（README 要求 24.22.3），TypeScript 为主（约 94 MB），含上游的 Swift/Python/JS/C#/C++/PowerShell 等组件 |

### 9.2 它做了什么

README 宣称「全球首个搭载形式化验证微内核的智能体框架」，与 DSH 在接口层 100% 兼容：终端、Web UI、
Provider、第三方插件照旧用。vHarness 以 WebAssembly 在同一进程中运行，执行三条规则（对应论文 G1–G3）：

1. **保持对话完整**：每次工具调用对应一条结果或取消标记；新指令等当前批次结束再生效；恢复会话时隔离未完成工作；
2. **只执行批准的操作**：授权一次性、绑定当前轮次与已批准参数；受管文件工具检查工作区路径，写前比对原文件；
3. **跨代重载不越界**：内核拒绝循环依赖、跟踪清理进度；disposer 超时则资源继续隔离。

典型场景（README 开头）：一批工具调用执行到一半按 Ctrl-C，一个文件已改、另一个还在等授权，此时下达新指令，
之后旧授权回调才回来 → veriDSH 拒绝迟到批准，保留已完成结果，为未完成调用写取消标记，下一轮 prompt 同时包含两者。

### 9.3 内核形态与仓库布局

- 内核以**预编译 Wasm 分发**：`vendor/vharness-dist/sdk/dsh/vh_dsh_wasm.wasm`，240,571 字节；
  同目录 `wasm-manifest.json`：`{"format":1,"rust":"1.97.1","verus":"0.2026.08.23.fbbbbcf","target":"wasm32-unknown-unknown","recipe":"isolated-v1","endpoint":"vh_dsh","bytes":240571,"sha256":"4103c7928065dc27773b42233f013c89d9dd7a9775fdb740e01c7b454c4ff41e"}`。
- `vendor/vharness-dist/` 共 115 个文件（约 462 KiB）：`LICENSE`、`THIRD_PARTY_NOTICES.md`、`runtime.json`（15,913 字节，
  运行时清单）、`sdk/dsh/{vh_dsh_wasm.wasm,wasm-manifest.json}`，以及 `adapters/` 下 109 个压缩后的 JS/d.ts 适配器
  （cordis、runtime、filesystem、verified-edit、path-policy、permission-admission、stream、replay、recovery、hmr-lane、compaction 等）。
- **当前公开树里没有任何 `.rs` 文件**：Verus/Rust 内核源码尚未随仓库公开（论文写明发表后放源码；以 2026-12-27 为准）。
  可审阅的主要是上游 DSH 的 TS 代码与内核的 Wasm 二进制 + 适配器。
- 仓库大量路径沿用上游 DSH（`packages/*` 约 30k 个文件、`apps/desktop`、`native/system`、`python`、`docs/` 等），
  veriDSH 自有部分包括 `packages/client/ui-brand-veridsh`（品牌 UI）、`apps/cli/src/kernel.ts`、
  `scripts/sedsh/*`（安装/打包/冒烟）、`scripts/veridsh-*` 与 `.github/workflows/veridsh-{ci,desktop,release}.yml`。
- 仓库内可读文档：`README.md` / `README.zh.md`、`docs/architecture.md`（DSH + Cordis 插件架构）、
  `docs/SECURITY_DIFFERENCES.md`、`SAFETY.md`、`docs/UPSTREAM_SYNC.md`（与上游同步的维护指南）、`docs/development.md`、
  `docs/glossary.md`、`docs/cordis-primer.md`、`docs/tool-execution-pipeline.md` 等。

### 9.4 验证与使用

- **验证内核**：`vdsh --vh-verify`（或 `node apps/cli/lib/bin.js --vh-verify`，`pnpm vh:verify`）把内嵌内核与
  `wasm-manifest.json` 记录的 SHA-256 摘要比对；`pnpm vh:smoke` 冒烟。注意 `--vh-verify` 只核对内核摘要本身，
  不代表重新跑 Verus 证明。
- **二进制运行**：Releases 提供 Linux x64 压缩包（`./bin/vdsh --vh-verify`、`./bin/vdsh web`）；macOS 有 Apple
  silicon 桌面版（2026-12-24 公告），RC.4 安装脚本按 Node 架构选归档、校验 SHA-256 并测试 native session lock，
  看到 `veriDSH native session lock OK` 再进 Web UI；无头模式 `vdsh headless "…"` + `DEEPSEEK_API_KEY`。
- **源码构建**：`git clone --branch veriDSH https://github.com/vharness/veriDSH.git` → `pnpm install --frozen-lockfile`
  → `pnpm build`（省内存可选 `pnpm run build --serial`）→ `pnpm vdsh --vh-status`、`pnpm vdsh web`。
- **使用流程**：浏览器登录链接 → Settings → Models 配 API key/Provider → 选择 workspace → 开会话；首次授权前先读 SAFETY 指南。
- 最新动态：RC.5 已同步上游 DSH v0.3.0-rc.5；桌面版支持 macOS Apple silicon；Windows 相关图标/NSIS 资源已在仓库。

### 9.5 验证边界与安全差异（SECURITY_DIFFERENCES.md）

- 验证范围是**受管操作（managed operations）**：被取消的 turn 失去启动新工作的权限，但**已经下发给 OS 的操作仍可能完成**；
  原生插件、shell 命令、宿主机凭据视为受信任。受管文件工具（含 LiveShare owner 调用）做工作区检查；私有 transcript
  spill 的读取授权绑定签发 session 与该文件身份，存储最多保留 4,096 条 receipt，兄弟路径、被替换的文件或其它 session 不继承。
- RC.5 兼容性说明：上游测试保持原断言，可有 9 个用例返回非零（相对上游更严格/更安全）：
  - `experimental/liveshare`（`readonly-fork-tool-execution`、`source-write-observation`、`viewer-tier-scope`，共 5 例）：
    即使在 owner turn 或移除 view 层后也拒绝工作区外路径，并复查 symlink 目标；
  - `context/session-reference` `loader-composition`（1 例）：detached fixture 没有读取私有 spill 的 receipt，只有属主 session 可读；
  - `fs/fs-exec-host` `exec-host`（2 例）：本地与 daemon 发布都要求可读 basis 才能比对文件 digest，非特权用户不能借此替换不可读文件；
  - `experimental/claude-code-mods` `bridge`（1 例）：分派前拒绝畸形输入，等待空参数对象的回调不会被调用。
- 即：论文里「上游测试 100% 通过」对应实验时的版本（0.2.2-rc.1 / Pi 1.4.0），仓库 RC.5 文档已明确列出 9 例有意的行为差异。

## 10. 可迁移的设计思想（笔记者归纳，非论文原文）

- **微内核切分判据**：按「状态是否安全攸关 + 变更是否频繁」切分——庞大且快变的外围（UI、Provider、插件）不验证，
  小而稳的控制状态机做强隔离与形式化；验证面积可控才可能真的验证。
- **一次性能力凭证（ActionCap）+ 单调 epoch**：把「授权」做成不可伪造、只可用一次、绑定当时参数与代次的令牌；
  取消/切分支/崩溃时只推 epoch，就能立刻逻辑吊销、把异步清理留给后台。这个模式不依赖形式化验证也值得借鉴。
- **提交与 in-flight 分离**：对外可见的已结算状态始终满足不变量，半成品都放 staging；「批次门控」的 steering 与
  「提交门控」的日志都源自同一思路。
- **描述符 + generation** 防 use-after-free / 重放，比把可变对象直接暴露给插件/回调安全。
- **单步精化 + 轨迹归纳 + 宿主组合** 的三层证明法，是把「每次调用很短」变成「整个异步系统安全」的可复用套路。
- 对 f_llm（仓颉）的类比：Loom 的编排/工具执行/会话状态若也有异步取消与插件/通道热更新，可参考「私有状态表 + 描述符」、
  「epoch 吊销迟到回调」「单次授权凭证」三条最小机制。

## 11. 原文与参考链接

1. [vHarness: Formally Verifying AI Agent Harnesses via a Microkernel Architecture（arXiv:2612.20556）](https://arxiv.org/abs/2612.20556)
2. [论文 HTML 版](https://arxiv.org/html/2612.20556v1)
3. [veriDSH 仓库](https://github.com/vharness/veriDSH)
4. [veriDSH README（英文）](https://github.com/vharness/veriDSH/blob/veriDSH/README.md) / [中文](https://github.com/vharness/veriDSH/blob/veriDSH/README.zh.md)
5. [veriDSH 安全差异说明](https://github.com/vharness/veriDSH/blob/veriDSH/docs/SECURITY_DIFFERENCES.md)
6. [机器之心文章（今日头条转载）](https://m.toutiao.com/article/7722881164955927082/)（含演示视频链接）
7. [IPADS 主页](https://ipads.sjtu.edu.cn/zh/)
8. 论文内引用：Verus（SOSP'24）[32]、seL4 [30]、Cordis 形式化演算（Yifan Shi et al., 2026）[50]、DSH [18]、Pi [9] 等
