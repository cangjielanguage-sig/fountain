# loom：文本 → 流程编排

设计见 `doc/f_llm.md` §6；本文只记**当前实现状态**与使用方式。

## 链路

```
自然语言描述
  → Planner（LLM 产出 JSON 计划，或返回澄清问题）
  → CodeGen（计划 → 步骤源码 + 流程源码，不编译）
  → LoomRegistry / LoomStore（存源码与状态，llm_loom_flow）
  → LoomCompiler（编译步骤闭包）
  → LoomRunner（拓扑序执行，结果事件）
```

## 状态机

`clarifying → pending → compiled`，编译失败标 `failed`（单条失败不影响其它流程）。

| 状态 | 含义 |
|---|---|
| `clarifying` | Planner 判定描述有歧义，已存问题，未生成源码 |
| `pending` | 已生成源码，未编译（`loomExecute(confirm=false)` 的结果） |
| `compiled` | 步骤闭包编译成功，可执行 |
| `failed` | 启动重编译失败，需人工修 |

## 第三方平台通道（channel）

流程要把结果送出去（邮件 / IM），走 `fountain::f_llm.channel` 的统一接口，不直接依赖 `f_email`。

| 组件 | 说明 |
|---|---|
| `Channel` | 平台无关接口：`platform` / `account` / `send` / `receive` / `close` |
| `ChannelMediator` | 中介者：按 `(platform, account)` 寻址；同平台多账号；账号留空仅当该平台只有一个实例才回落 |
| `ChannelProviders`（`ChannelMediator.registerProvider`） | 平台名 → 工厂，**各实现用文件顶层 `let` 自动注册**（Cangjie 无 static initializer） |
| `ChannelBootstrap` | 读 `llm_channels` 逐条建实例并登记；**单条非法只跳过并记录，不中断启动** |
| `EmailChannel` / `FEmailTransport` | 已实现平台：`email`，基于 `f_email`（SMTP 发、IMAP 收） |

```bash
export llm_channels='[{"platform":"email","account":"work","from":"bot@example.com",
  "user":"bot@example.com","password":"***",
  "smtpHost":"smtp.example.com","smtpPort":465,
  "imapHost":"imap.example.com","imapPort":993}]'
```

流程内通过两个工具访问（JIT 里 `loomCallTool`，模型工具循环同样可用）：

| 工具 | 参数 | 返回 |
|---|---|---|
| `channelSend` | `platform, account?, to, subject, text?, html?, attachments?: [{filename, path}]` | `{"ok":true,"messageId":…}` 或 `{"ok":false,"error":…}` |
| `channelInbox` | `platform, account?, limit?, downloadDir?` | 消息数组 JSON（含附件 `filename/size/path/saved/error`） |

附件语义：

- 发送：按**路径**给出，且必须落在 `llm_channelSendRoots`（或回落 `llm_fileSandboxPath`）内、是普通文件；路径不存在或越界都整封失败，不发出缺附件的信。
- 接收：默认只给元数据；给 `downloadDir` 才落盘，文件名只取最后一段（`/`、`\` 都当分隔符），同名顺延 `-2`，不覆盖已有文件；进程内并发落盘由 `AttachmentSink` 的锁串行化。
- 收信失败：一封都没取到就抛异常（工具层转 `ok:false`）；已取到部分时保留部分，不丢已读内容。
- 单条附件读取或落盘失败只标记该附件（`saved=false` + `error`），不中断整批。
- 装配：`null` 按空串处理；端口必须落在 `1..65535`；email 必填 `user` / `smtpHost`；`tls` 只接受空串或 `ssl`。任一条不满足就**跳过该条并记错**，不装坏实例。

平台 `wechat` / `wecom` / `dingtalk` / `feishu` 只有常量、没有实现：`platforms()` 不列它们，调用时报 `channel platform not supported`。

## Supervisor（流程路由）

流程攒多以后，调用方不该再记「这段活该找哪个流程」。Supervisor 把已编译流程注册成路由目标，
由模型判定一段描述落到哪条流程，再把描述作为事件投递进去。

**两个开关**（都只在启动时读一次）：

| 配置项 | 默认 | 作用 |
|---|---|---|
| `llm_supervisor` | `false` | 打开流程路由；关闭时不注册、不选路、**不产生任何额外模型调用** |
| `llm_loomOnNoUsable` | `false` | 没有可用流程时自动编排新流程；仅 `llm_supervisor=true` 时生效 |

关闭态是零开销的：`Supervisor.tap/untap` 首行判断「有没有装」，没装直接 return。

### 路由表

| 项 | 说明 |
|---|---|
| 一条路由 | 流程名、描述、**唯一事件名 `sv/<流程名>`**、状态 |
| 注册时机 | `LoomService.execute` / `confirmFlow` 落库后自动登记；`LoomService.delete` 自动摘除 |
| 不登记的状态 | `clarifying`（没有源码、也无法执行） |
| 幂等 | 同名流程重复登记只更新描述/状态，不产生第二条 |
| 并发 | 表由 `Mutex` 保护，与 `LoomRegistry` 一致 |
| 初始化 | `LoomWiring.wire` 在开关打开时用 `LoomRegistry.compiledFlows()` 播种（重启后从存储恢复的流程也在此进来） |
| 存储不可用 | 恢复失败不阻断启动：`ReloadResult.restoreFailed=true` 并继续，路由表为空、流程服务照常可用；装配后可用 `LoomWiring.lastReload()` 读到该结果 |
| 陈旧路由 | 派发前二次校验发现流程已不是 `compiled` → **先摘除该路由**再返回「没有可完成此工作的流程」，不会被反复选中 |
| 宿主 | `LoomWiring.wire(host:)` 优先；已安装宿主不会被默认宿主覆盖 |
| 持久化 | **不落库**：路由表是流程库的派生视图，避免双份真相 |

事件名用 `sv/` 前缀，与 `LoomRunner` 内部的 `loom/<name>#<seq>` 流程 tag 区分开——日志里一眼能看出
「这是外部派发」还是「这是内部步骤」。

### 派发

```cangjie
let outcome = Supervisor.current().getOrThrow().dispatch('把今天的提交汇总一下')
// outcome.kind = dispatched | created | noUsableFlow | clarifying
// outcome.flow / outcome.event / outcome.result
```

1. 取 `routable()`（只含 `compiled`）；
2. 拼提示词：每条流程的「名称 / 描述 / 事件名」+ 需求原文，要求只输出 `{"flow":"<名称>"}`；
3. 解析回落（`Planner.stripFence` + JSON）：非 JSON、缺 `flow` 字段、空串、名字不在候选内——**一律按无可用流程处理，不抛错**；
4. 命中后在流程库**二次确认状态**（路由表可能落后，比如刚被改回 `pending`）；
5. 以 `StartEvent(category: 'supervisor', tag: <名称>, name: 'sv/<名称>', data: <描述>)` 执行，
   描述经 `{start.output}` 进入首步。

选路阶段模型调用抛异常也按无可用流程处理；派发阶段的执行异常原样抛出（执行失败是真实失败）。

### 无可用流程

| `llm_loomOnNoUsable` | 行为 |
|---|---|
| `false` | 立即返回，消息固定为「没有可完成此工作的流程」，不建流程、不执行 |
| `true` | 生成名字 `auto-<秒级时间戳>`（撞名顺延 `-2`、`-3`…）→ `execute(dryRun=false)` → `confirmFlow` → 登记 → 派发；编排落到 `clarifying` 则**不登记、不执行**，把问题交回调用方 |

### 限制

- 路由表不持久化：进程重启后由流程库重建，因此「表里有什么」永远等于「库里有什么（可执行的）」；
- 选路是单轮提示词 + 单值输出，没有 top-k 候选与置信度；
- 一次派发只落一条流程，不做多流程串联；
- **不暴露为模型可调用的工具**（有意）：派发由调用方（宿主 / 定时任务 / 外部接口）发起，
  避免流程内部再转派导致「一个需求被两条流程各跑一遍」；确实需要转派时由调用方再调一次 `dispatch`。

## 工具

| 工具 | 关键参数 | 行为 |
|---|---|---|
| `loomExecute` | `name, description, tools?, mcps?, persona?, confirm?, execute?, parallel?` | `confirm=false` 返回计划与闭包原文；`confirm=true` 编译标 compiled；`execute=true` 顺带跑一次 |
| `loomDelete` | `name` | 从注册表与库中移除 |
| `memoryCall` | `op`(search/add/remove) + `payload` JSON | 读写长期记忆，与 `loomStore("memory", …)` 同一条网关 |
| `knowledgeIngest` | `docId, title, content` | 写入知识库，可用 `knowledge.search` 检索 |
| `loomStoreCall` | `kind, op, payload` | **通用入口**：与 `loomStore(kind, op, payload)` 完全同源，`kind=tool` 的步骤靠它读知识/经验、加载技能 |
| `listTools` | `offset, limit` | 列出已注册工具（名称 + 描述） |
| `searchTools` | `query, topK` | 关键词检索工具：名称命中 3 分、描述命中 1 分 |
| `skillImport` | `path` | 导入技能包目录（`skill.json` + `details.md`），同名 title 幂等 |
| `scheduleCreate` | `name, cron, payload?` | 注册（或替换同名）定时任务，到点执行同名 loom 流程 |
| `scheduleDelete` | `name` | 取消定时任务 |

工具元数据直接取自 `FunctionMediator.definition(name)`，不另建索引——「注册了什么」与「能检索到什么」永远一致。

## 能力清单（编排提示词自动附带）

模型不知道宿主有什么，就会虚构工具名，或把本该自动查的事写成澄清问题。因此 `Planner` 在拼 system prompt 时**无条件追加** `PromptCapabilities.render()`：

```
可用能力（运行期按需调用，禁止虚构不存在的工具名）：
- loomCallTool(name, argsJson)：调用已注册的 tool_call 或 MCP 工具
- loomCallLlm(model, system, input)：调用大模型
- loomStore(kind, op, payload)：
  kind = memory | knowledge | skill | experience | prompt | character | evolution
  op   = search | get | list | load | add | upsert | remove | docIds | count | latest | put | set | reset | by_skill
- 计划的 persona 可写提示词名（取 prompt.latest 正文）或字面文本，执行时会拼在每次模型调用的 system 前
已注册工具：[memoryCall, listTools, …]
步骤需要事实时，优先排一个调用上述能力的步骤去查，不要先问用户。
```

| 规则 | 说明 |
|---|---|
| 自定义提示词也追加 | 开发者传的 system 原样保留，清单接在末尾 |
| 默认全量 | 取 `FunctionMediator.names()`（含 MCP 注册进来的工具） |
| 可收窄 | 任务描述给 `tools` 白名单时只列这些 |
| 动态 | 运行时新注册的工具，下一次规划即可见 |

## 定时任务

`f_ticktock` 的 cron 是**七段式**：`秒 分 时 天 月 星期 年`，通配符只支持 `*`。

```cangjie
// 方式一：到点执行一整条流程（payload 写进 StartEvent.data）
// 工具通道（流程内或模型调用）
loomCallTool("scheduleCreate",
    '{"name":"daily","cron":"0 0 9 * * * *","payload":"{\\"range\\":\\"today\\"}"}')

// 直接调 API：call 接收参数对象，不是 JSON 字符串
let param = ScheduleCreateParam()
param.name = 'daily'
param.cron = '0 0 9 * * * *'
param.payload = '{"range":"today"}'
let _ = ScheduleCreateFunction().call(param)
// 到点 → LoomService.executeNow(name, host, StartEvent(..., data: payload))

// 方式二：只跑某一步（JIT 闭包包成 () -> Unit）
JitTicktockTask.create('sync-job', '0 0 9 * * * *', step, scheduler, payload: 'hello')
```

`ScheduleCreateParam` / `ScheduleDeleteParam` 的字段由 `@DataAssist[props fields]` 生成读写属性；`call` 返回 `FunctionResult`。

| 约定 | 原因 |
|---|---|
| 定时任务执行**完整流程**，不是单步 | `Ticktock` 任务体是 `() -> Unit`，无事件进出；单步调度要么假事件、要么套迷你 Flow，等于一步流程 |
| `JitTicktockTask` 丢弃返回值 | 成果由**副作用**（写库、发消息、落产物）体现，没人消费返回值 |
| 异常全吞 | 抛到调度线程会中断后续 tick |
| `{start.output}` | 取**进入当前步骤的事件**的 `data`；第一步即 payload，后续步骤等价于上一步输出 |

## 后台任务与超时

| 能力 | 入口 | 说明 |
|---|---|---|
| 记忆记录 | `MemoryRecorderTask.record(gateway, userId, ns, title, text)` | 写一条记忆，返回 id；`recordWithTimeout` 加超时保护 |
| 技能演进 | `SkillEvolutionTask.evolve(chat, store, title, usage)` | 现有正文 + 近期使用 → 模型合并 → 版本 +1 |
| 超时包装 | `LoomTimeout.call({ => … }, 3000)` | 正常返回结果、超时返回 `timeout after Nms`、异常返回 `error: …` |

`LoomTimeout` 的语义是「**调用方按时返回**」：Cangjie 无法强杀线程，被调用方会在后台自行结束；对流程来说足够——这一步记为失败，不会挂死整条流程。

## 装配

宿主在 `StoreWiring.wire()` 之后调用一次：

```cangjie
LoomWiring.wire({ model, system, user => /* 调 LLM；model 为空串时用默认模型 */ },
                plannerModel: 'chat-pro')
```

- 存储按 `llm_metaStore` 选（与 `MetaStore` 共用）：`f_store`（默认）/ `memory` / `postgres` / `mysql`，未知取值直接抛错；
- `LoomWiring.wire` 内部会 `restore()` 并重编译 `compiled` 流程，并安装 `DefaultLoomHost` 与存储网关；
- 存储网关**懒建一次**：装配阶段不连存储，首次 `loomStore` / 工具调用时创建，之后 `loomStore`、`memoryCall`、`knowledgeIngest`、技能演进读取共用同一实例；
- 测试可传 `store:` 注入内存实现、传 `gateway:` 注入自定义网关，避免占用默认数据目录；
- 工具调用通过 `LoomServices.current()` 取服务实例。

## 临时上下文与记忆提炼

流程执行期每次通过 `loomCallLlm` 与大模型交互，都会往 `LoomContextLog` 记一条：

```cangjie
LlmTurn(model, system, input, output)
```

记录的生命周期严格绑在一次执行上：

```
LoomRunner.runCompiled
  ├─ begin()                 清空并激活
  ├─ … 步骤执行，每次 callLlm 追加一条 …
  └─ finally
       ├─ snapshot()         取快照
       ├─ clear()            关闭记录（提炼阶段的模型请求不会被记进来）
       ├─ unbind()
       └─ LoomMemoryExtractor.extract(plan.name, turns, host, policy, outcome: 'success' | 'failed')
       ```

       单次执行最多保留 `LoomContextLog.MAX_TURNS`（200）轮，超出丢最旧的——长流程下快照不会无限增长，
       提炼只需要「开头几步 + 最后几步」的代表性上下文。


提炼结果写两条记忆，都走 `memory.add`：

| 标题 | kind | 内容 |
|---|---|---|
| `流程 <name> 记忆` | `note` | 首行 `结果：success/failed`，其后各轮 system/input/output 摘要 |
| `流程 <name> 经验` | 成功 `experience` / 失败 `experience_failed` | 首行结果标记 + 交互次数 + 最后一次输出摘要 |

**为什么用 kind 区分成败**：记忆记录没有 `outcome` 字段，而 `kind` 本来就可查——统计成功率、筛「只拿成功经验做演进样本」时，直接按 kind 过滤即可，不用解析内容文本。失败流程同样会写经验（`LoomRunner` 在 `catch` 里记下 `failed` 再原样抛出），否则最该学的失败案例反而丢了。

策略由 `LoomMemoryPolicy` 控制：

| 字段 | 默认 | 说明 |
|---|---|---|
| `enabled` | `true` | 关闭后连临时上下文都不记 |
| `userId` / `namespace` | `0` / `loom` | 记忆归属 |
| `maxTurns` | `20` | 摘要只取最近 N 轮，防止长流程把记忆撑爆 |
| `summarize` | `false` | `true` 时让模型读摘要并返回 `{"memory":"…","experience":"…"}` |
| `model` | `''` | `summarize=true` 时必填，走 `host.callLlm` |
| `writeKnowledge` | `false` | `true` 时把记忆摘要再写一份知识文档，docId 为 `loom:<流程>:<序号>`（序号递增，避免重复执行互相覆盖） |

装配：

```cangjie
LoomWiring.wire(chat, plannerModel: 'chat-pro',
                memoryPolicy: LoomMemoryPolicy(userId: 7, namespace: 'work',
                                               summarize: true, model: 'deepseek-flash'))
```

两条兜底：**模型返回的 JSON 解析失败**时回落到规则提炼；**存储未装配或写失败**时不影响流程结果（提炼失败被吞掉，流程照常返回）。

## 经验 → 技能演进

经验在写下来时**不绑定技能**：写入时往往还不知道它属于谁，而且技能可能尚不存在。绑定留到演进阶段做。

**流程结束只写记忆/经验/知识，不碰技能**——技能的一切改动都由 `SkillEvolutionJob` 统一执行（有专门用例守这条）。

每轮任务按固定顺序做两件事：

1. **先演进已有技能**：把「上次执行之后新增」的成功经验与知识归到现有技能，够样本就改正文；
2. **再提炼新技能**：归不上的素材聚成簇，够大就起名建档。

先演进再新建，是为了让「本可并入现有技能」的素材优先被吸收，避免同一主题既改旧技能又建新技能。

| 阶段 | 组件 | 作用 |
|---|---|---|
| 落经验 | `LoomMemoryExtractor` | 成功写 `kind=experience`，失败写 `kind=experience_failed` |
| 读经验 | `loomStore("experience","search"/"list")` | 不指定 `kind` 时**同时覆盖**两类经验；显式 `kind` 时以显式值为准 |
| 分页缺省 | `memory.list` / `knowledge.docIds` | 不传 `limit` 或传 `<=0` 时按 50 条处理，不会静默返回空数组 |
| 水位线 | `EvolutionStateStore.lastRunAt / markRun` | 只处理 `at > 水位线` 的素材；**水位线推进到「本轮处理过的最大 `at`」**（不是当前时间），单轮 `load` 的 500 条只是批大小，超量素材下一轮继续；只前进不后退 |
| 归属发现 | `SkillMatcher.assign` | 素材池 = 成功经验 + 知识 → 已有技能（向量/关键词最近邻）；剩下的彼此聚类 → 新技能候选 |
| 触发判定 | `SkillEvolutionPolicy.decide` | 样本数、成功率、冷却期（**门禁失败后冷却期翻倍**） |
| A/B 门禁 | `SkillGate.evaluate` | 用技能自带样例分别跑旧版/新版，`新版 ≥ 旧版` 且达 `minScore` 才放行 |
| 落库 | `SkillEvolutionJob.run` | 版本 +1；同时把该技能冷却期状态写回 `EvolutionStateStore` |
| 新建技能 | `SkillNamer.propose` | 簇够大且 `nameCandidates: true` 时让模型起名 + 写正文 + **至少一条样例**，`version=1` 落库；缺样例或名字不合法都不建 |
| 报告留档 | `SkillEvolutionLedger` | 每轮 evolved / created / rejected / skipped 落独立表，可回读 |

技能样例来自技能包 `skill.json` 的 `samples`（导入时存进 `functions`）：

```json
{"samples":[{"input":"写日报","expect":"三段式"}]}
```

**没有样例时不落库**——无据可依的演进会污染技能库，宁可人工确认。

取数入口：经验写入时不绑定技能，所以只按 `kind` 取，归属交给匹配阶段：

```cangjie
let input = SkillEvolutionJob.load(gateway, userId: 7, namespace: 'work')
// input.successes = kind=experience，input.failures = kind=experience_failed
```

失败经验也会被 `SkillMatcher` 归属到技能，用来算**该技能**的成功率——不同技能难度差很多，拿全局成败冒充会误判。

注册成定时任务：

不必手写注册——装配时给个 cron 即可（`LoomSchedules` 未安装则跳过，不影响启动）：

```cangjie
LoomWiring.wire(chat, plannerModel: 'chat-pro',
                evolutionCron: '0 0 3 * * * *',      // 空串 = 不启用
                evolutionUserId: 7,
                evolutionNamespace: 'work',
                evolutionNameCandidates: true,
                skillEmbedder: SkillCatalog.embeddingEncoder('bge-m3'))
```

也可以手工注册：

```cangjie
// chat 是 (system, user) -> String；host.callLlm 是 (model, system, input) 三参，需要适配
let evolveChat = { system: String, user: String => host.callLlm(model, system, user) }
SkillEvolutionJob.schedule('nightly-skill', '0 0 3 * * * *', TicktockScheduler(),
    { => Stores.meta().skills.list() },
    { => SkillEvolutionJob.load(LoomStoreGateway(), 7, 'work') },
    evolveChat, EvolutionStateStores.current(),
    nameCandidates: true, ledger: EvolutionStores.current(),
    lease: EvolutionLeases.current(),
    embedder: SkillCatalog.embeddingEncoder('bge-m3'),
    clock: { => DateTime.now().toUnixTimeStamp().toSeconds() })
```

状态存储跟随 `llm_metaStore`：`f_store`（默认）/ `memory` / `postgres` / `mysql`（表 `llm_skill_evolution_state`，水位线用保留行 `__run__`）。

状态里还存一份**已消费的知识 docId**，防止同一批知识每轮重复参与聚类：

| 后端 | 存放位置 |
|---|---|
| `f_store` | 键 `f_llm:evo-state:kn:{docId}` |
| `memory` | 进程内集合（重启丢失，测试用） |
| `postgres` / `mysql` | 表 `llm_skill_evolution_knowledge(doc_id, processed_at)` |

`SkillEvolutionJob.run` 跑完把本轮用到的 `source`（知识 docId）写进去；下一轮先对这**批候选**调用 `processedAmong(docIds)`，把已消费的剔掉。

注意这里用的是**成员判定**而不是「取全部已消费集合再求差」：

| 做法 | 查询规模 | 记录累积后的后果 |
|---|---|---|
| 全量读取 | O(已消费总数) | 超过实现上限会被截断，老记录被误判成「没消费过」，重新聚类 |
| `processedAmong`（现行） | O(本次候选数) | 与历史累积量无关，不会截断 |

`processedAmong` 在各后端的实现：SQL 用 `WHERE doc_id IN (...)`（`meet(...).IN(...)` 绑定参数），`f_store` 按 `kn:{docId}` 点查，内存实现查集合。四种后端行为一致，有 IT 用例守着；`processedKnowledge()`（全量）保留给运维查看，注释里标明不要用于去重。

### 多进程：每日租约

任务一天只跑一次，但要保证**只有一个进程真正执行**。做法是存一个「时间型 UUID」，用日期级乐观锁：

| 向量存储（`llm_memoryStore`） | 租约存放 | 互斥强度 |
|---|---|---|
| `mysql` / `postgres` | 单行表 `llm_evolution_lease` | `UPDATE ... WHERE lease_value = 旧值` 的条件写，真正 CAS |
| `f_hydra` | 本地向量记录（全 0 向量，payload 存 UUID） | 本地存储，单进程无需跨进程 |
| `fhydra` | 远程向量记录（全 0 向量） | 先写后读校验 |
| 其它（`memory`） | f_store / 内存 | 单进程 |

用全 0 向量存租约，是因为租约不该被任何语义检索命中：全 0 向量与任何查询的余弦相似度都是 0。

流程：

```
启动 → EvolutionLeases.bootstrap()：租约不存在就写一次时间型 UUID
每天定时触发 → acquire(now)
   ├─ 租约的日期 == 今天 → 返回空串 → 本进程放弃
   └─ 租约的日期 < 今天 → 生成新 UUID，按旧值 CAS 覆盖
        ├─ CAS 成功 → 抢到本次执行权
        └─ CAS 失败（别人先改）→ 放弃
```

因为记忆/经验/知识所有进程都能读到，谁执行这一轮结果都一样。

`saveTime` 在记忆记录里已暴露，水位线按真实时间比较（旧网关缺这个字段时退化为按 id）。

## 人格与提示词

`FlowPlan.persona` 有两种写法，执行期由 `LoomRunner.resolvePersona` 解析：

| 写法 | 行为 |
|---|---|
| 提示词名（如 `reviewer`） | 先查 `prompt.latest`，命中则取 `content` 作为人格文本 |
| 字面文本（如 `只挑错，不夸奖`） | 查不到就按原文使用 |
| 空 | 回落到该用户 `character.get(userId)` 的 `characterKey`，再按提示词名解析 |

**解析是三级回落**（`LoomRunner.resolvePersona`）：

```
1. prompt 库：prompt.latest(name) 命中且 content 非空 → 用它
2. 内置角色正文：PredefinedCharacters.bodyOf(name) 非空 → 用它
3. 字面文本：以上都没有，且 name 不是已知角色 key → 把入参当正文
```

第 2 级是必须的：`characterKey` 是 `rigorous` 这类**预定义 key**，设计里每个 key 都配了正文。
没有这一级时，库里找不到同名提示词就会把 `rigorous` 这个单词直接塞进 system——比不设置更糟。

**「无正文」的三种情况走同一判据**：`persona` 写 `custom` 或 `default`、提示词条目 `content` 为空、
已知角色 `bodyOf` 为空——都表示「本级没有正文」，继续下沉；已知角色最终无正文时**不注入**，
不再退化成把关键字塞进 system（`PredefinedCharacters.isKnown` 判定）。

**`character.prompts` 作为附加要求追加**（如「回答不超过 300 字，用中文」），与本次风格无关，
只要该用户有 character 记录且 `prompts` 非空就拼在人格正文之后：

```
<人格正文（三级解析结果）>

<character.prompts>

<步骤自己的 system>
```

解析结果通过 `LoomHostApi.setPersona` 挂到本次执行上；执行结束 `clearPersona()` 复位。

**归属用户**取自 `LoomCharacterScope`（`LoomWiring.wire(characterUserId:)` 安装），未安装才回落 `LoomMemoryPolicy.userId` —— 人格是提示词诉求，不再被记忆开关与默认 `userId=0` 绑架。

## 技能注入

技能有两种加载方式：

| 方式 | 用法 | 说明 |
|---|---|---|
| 显式 | `LoomRunner.run(..., skills: ['日报助手'])` 或 `LoomService.executeNow(..., skills: [...])` | 按标题加载，顺序固定；`executeNow` 的参数优先于计划 |
| 计划 | 计划 JSON 里写 `"skills": ["日报助手"]` | 编译后由 `executeNow` 透传给 `LoomRunner`，重启回放也生效 |
| 自动 | 都不给，`LoomMemoryPolicy.autoSkills = true`（默认） | 用「计划备注 + 起始输入」去 `SkillCatalog` 检索，取 `skillTopK`（默认 3）条 |

`SkillCatalog` 的检索方式：

| 模式 | 条件 | 打分 |
|---|---|---|
| 向量 | 传入编码器：`skillEmbedder: Some({ text => DefaultEmbedder().embed(text) })` | 余弦相似度，向量按 `标题#版本` 缓存 |
| 关键词 | 没传编码器，或编码失败 | 词面包含 / 字符命中比例 / 标题被任务描述覆盖的比例 |

编码器的两种来源，选错了会「装了编码器却在跑关键词」：

| 来源 | 依赖 | 适用 |
|---|---|---|
| `SkillCatalog.embeddingEncoder('bge-m3')` | `LLMConfs` 里有同名平台配置，没有就抛异常 → 静默降级 | 已配置模型平台 |
| `{ text => DefaultEmbedder().embed(text) }` | 只读 `llm_embeddingUrl` | 本机/自建 BGE-M3 |

编码失败会**整体退回关键词**，不会因为一次 embedding 服务抖动就让技能不可用。

代价是「装了编码器却在跑关键词」这种配置错误看不出来（实测踩过：`embeddingEncoder` 依赖 `LLMConfs` 平台配置，
没配就抛异常、静默降级）。排障与评测请读 `SkillCatalog.embedFailureDetail()`：返回
`(query 侧失败数, 技能侧失败数)`，`SkillCatalog.reset()` 时归零。

加载后按标题 `skill.load` 取正文，拼成注入块：

```
<人格/提示词正文>

可用技能：
- 日报助手：先列三段式，再给数据
<步骤自己的 system>
```

未命中的技能标题直接跳过（不报错），执行结束 `clearSkills()` 复位。

这样「技能」不必再靠模型自己想起来去查——编排时把要用的技能列出来即可。

## 执行语义

`LoomRunner` 用 `ImmediateFlow` 组装：每个步骤是一个 `QueuedClosureTask`，结果按计划的边改写事件名并回灌派发器。

| 场景 | 行为 |
|---|---|
| 单后继 | 结果事件名改写为后继步骤 id |
| 分叉（出度 > 1） | 返回 `MultiEvent`（name 必须是 `EventType.Multi.toString()`），由 `registerMultiEventTask` 注册的 Multi 执行器逐条 emit |
| 汇聚（入度 > 1） | `JoinBarrier` 计数，所有前驱事件到齐才执行一次；未到齐的事件返回 `DummyEvent` 被派发循环跳过 |
| 汇合数据 | 取**最后到达**的那条事件的数据（不做多路合并） |
| 收尾 | 出度为 0 的步骤返回 `End` 事件（name = `EventType.End.toString()`） |

**并发开关（三级可控）**

| 层级 | 入口 | 说明 |
|---|---|---|
| 开发者（代码） | `LoomRunner.run(..., parallel: true)` | 直接指定本轮执行是否并发 |
| 开发者（装配） | `LoomService.executeNow(..., parallel: true)` | 单次执行覆盖计划里的值 |
| 模型（计划） | 计划 JSON 的 `"parallel": true`，或 `loomExecute` 的 `parallel:"true"` | 请求级开关会并入计划，模型也可自行决定 |
| 重启恢复 | `LoomBootstrap.startup` + `LoomService.executeNow` | 重编译后按计划里的 `parallel` 值执行，不需要再传参 |

生效规则：`计划.parallel || 调用方 parallel`。并发走 `AsyncFlow`（分叉分支并行），同步走 `ImmediateFlow`。

其它约定：

- 流程级没有走 JIT：`CodeGen.flowSource` 只作预览/落库原文；
- 所有步骤都由 f_jit 编译：`jit` 编译整段语句，`tool`/`mcp` 编译成 `loomCallTool(...)`，`llm` 编译成 `loomCallLlm(...)`；模板替换（`{step.output}`）与事件包装留在原生侧；
- `http` 步骤**尚未实现**，`validate()` 会直接拒绝，不会被当成 `llm` 静默执行；
- 模板 `{stepId.output}` 由 `LoomHostApi` 的跨步骤输出表替换，**渲染是单遍扫描、锁外执行**：锁内只拷贝已产出步骤的快照，替换在锁外一次扫完（不再对每个步骤全串 `replace`）。未命中的占位符原样保留；
- 每次执行用 `loom/{name}#{seq}` 作为流程 tag，执行完 `flow.remove()` 释放派发器——否则重复执行同一计划会撞上 `StartExecutor has already been registered`。

## 执行上下文、取消与工具授权（vHarness 机制）

参考 `doc/vharness/loom-improvements.md`，loom 的执行运行态从进程级静态变量迁到了**每执行上下文**，并补齐失败收敛、超时吊销、工具授权与流程定义版本（对应 OpenSpec 变更 `vharness`）。

### 每执行上下文

- 一次 `LoomRunner.run*` / `runHandle` 创建一个 `LoomExecution`：持有本次执行的 host、步骤输出表（原 `LoomHostApi.values`）、启动时 pin 的人格/技能/策略快照、对话上下文（原 `LoomContextLog.turns`）、工具白名单、配额、代次（`epoch`）与可选的 `LoomExecutionObserver`。
- 步骤在 `LoomRunner.bodyOf` 中通过 `LoomExecutionContext.enter/exit` 绑定到执行线程（线程局部帧栈，支持并发流程与流程内嵌套执行）；`LoomHostApi.callLlm/callTool/taskEvent/render` 与 `LoomContextLog` 静态方法优先读当前帧的执行上下文。
- **legacy 回落**：没有执行帧时（测试/脚本直接 `LoomHostApi.bind(host)` 后调 JIT 步骤），仍走旧的进程级槽位；`LoomRunner` 不再调用 `bind/unbind/setPersona/clearPersona/setSkills/clearSkills`/`LoomContextLog.begin/clear`。
- `JitTicktockTask.create(..., host: Some(host))` 每次触发也创建独立执行上下文；不传 `host` 时保持旧路径（依赖外部 `bind`）。

### 失败与取消的配对结算

- 步骤抛异常或执行被取消时，`LoomRunner` 把该步骤记为 `failed`/`cancelled`，并沿出边把后继标记为 `blocked`（墓碑传播）：后继步骤体不执行，但仍发出事件让汇聚屏障（`JoinBarrier`）结算；sink 仍发出 `End` 事件，因此 `parallel: true` 分支异常不再让 `waiter.get()` 永久阻塞。
- 流程结束后：有首个失败则原样抛出该异常；仅被取消则抛 `LoomException('loom flow cancelled: <name>')`；`finally` 仍以 `failed`/`cancelled` 结果提炼记忆与经验。
- 取消/超时是**协作式**的：已经进入外部 I/O（LLM/工具/宿主回调）的步骤无法被强杀，会在返回后的检查点发现代次已变并丢弃结果（计入 `droppedLate`）；不保证外部副作用回滚。

### 超时与取消

| 能力 | 用法 | 语义 |
|---|---|---|
| `LoomTimeout.call(action, timeoutMs, token: ...)` | 超时返回 `timeout after Nms`，并在超时时取消传入的 `LoomCancelToken` | `TimeoutBox` 字段加锁；超时后动作继续在后台收尾，但检查到令牌取消就应放弃写外部状态 |
| `MemoryRecorderTask.recordWithTimeout` / `recordWithToken` | 定时记忆写入 | 超时/已取消的令牌下放弃写入，不产生迟到记录 |
| `LoomRunner.runHandle(plan, host, input, ...)` | 返回 `LoomExecutionHandle` | 驱动线程运行流程；`handle.execution.cancel()` 单调推进 epoch；`handle.wait(timeoutMs!)` 限时等待并返回事件/抛出流程错误/超时返回 `None` |
| `LoomRunner.run/runCompiled`、`LoomService.executeNow` 的 `timeoutMs` | `timeoutMs: 60000` | 到点后调用方有界返回并抛 `loom flow timeout: <name> after Nms`，后台在检查点收尾；已结束则正常返回 |

检查点：步骤入口/出口、`callLlm` 调用前后、`callTool` 授权/消费时。

### 执行点工具授权与配额

- **白名单**：`flow.tools` / `flow.mcps` 都是逗号分隔的工具名。两者都为空 = 未声明白名单（保持既有不限制行为）；任一非空时：
  - `confirmFlow` 在编译前用 `ToolScope.verifyPlanNames` 拒绝白名单外的 `tool`/`mcp` 步骤；
  - `executeNow` 把白名单 pin 进执行上下文，运行时 `LoomHostApi.callTool`（包含 `jit` 片段里的 `loomCallTool`）对白名单外调用抛 `tool <name> is not allowed in flow <name> ...`。
- **一次性能力**：每次上下文工具调用经 `LoomExecution.authorizeTool → claimTool`：`LoomActionCap` 绑定 `executionId + epoch + tool + argsJson`，只能消费一次；取消、代次过期、参数或工具名变化、重复消费都抛 `invalid or expired loom tool capability`。
- **配额**：`LoomExecutionLimits(maxLlmCalls!, maxToolCalls!)`（默认 `-1` 不限制）在 `LoomRunner.run/runCompiled/runHandle` 与 `LoomService.executeNow` 可选传入；超限在调用宿主前 fail-closed 抛 `loom llm/tool quota exceeded`。
- **LLM 工具循环**：`LLMToolLoop.run(..., guard: Some(guard))` 可选传入 `ToolLoopGuard`：`beforeCall` 抛异常 → 该调用结果为 `[工具调用失败] name: ...` 并继续配对；`isCancelled()` 为真 → 剩余调用补 `[工具调用已取消]` 的 `ToolMessage`、`finishReason='cancelled'` 且不再请求模型。

### 流程定义提交门控与版本

- `LoomFlow.version` 由 `LoomRegistry` 在每次成功写入时 +1（进程内计数，不落库）。
- `LoomRegistry.put/update/remove` 先成功写 store 再发布内存：store 抛错时内存保持旧值；`get` 与 `compiledFlows` 返回深拷贝快照，外部改快照不影响注册表；`update(name, transform)` 在同一把锁内原子读改写；`restore` 把无版本记录归一为 1。
- `LoomService`：
  - `confirmFlow` 拒绝 `clarifying`（抛 `loom flow is clarifying, cannot compile`），编译失败保持原状态；
  - `execute` 对同名已 `compiled` 流程默认抛 `loom flow already compiled`，需显式 `overwrite: true`；`pending`/`clarifying`/`failed` 仍可重新编排覆盖；
  - `executeNowIf(name, version, ...)` 原子校验存在、`compiled` 与版本（`version<=0` 不校验版本），不满足返回 `None`。
- `Supervisor` 路由记录登记时的流程版本（`SupervisorRoute.version`，`tap`/`install` 自动带入）；`dispatch` 选路后用 `executeNowIf` 校验，失败即摘除陈旧路由并返回 `noUsableFlow`（路由版本为 0 的手工登记只做状态校验）。

### 生命周期、观测与装配

- **定时任务重入守卫**：`LoomTaskGate` 按任务名（步骤 `jit:<name>`、流程 `flow:<name>`）记录运行中标记；上一轮未结束时下一轮触发跳过并记 warn；步骤/流程异常记 warn 不穿透调度线程。
- **执行观察者**：`LoomRunner.run/runCompiled/runHandle`/`LoomService.executeNow` 可选 `observer: Some(observer)`，流程结束时收到 `LoomExecutionSummary(executionId, flowName, outcome, llmCalls, toolCalls, droppedLate, errorMessage)`；观察者抛异常只记 warn，不影响流程结果。
- **`LoomWiring.reset()`**：清理 `Supervisor`、`LoomServices`、`LoomSchedules`、`LoomMemoryPolicy`、`LoomCharacterScope`、`SkillCatalog`、`LoomHostApi` 的网关与 legacy 绑定。

### 已知边界（vharness）

| 项 | 说明 |
|---|---|
| 取消是协作式 | 已进入外部 I/O 的步骤等其返回后在检查点丢弃结果；不中断外部调用、不回滚已发生的副作用 |
| 流程版本仅进程内 | `LoomFlow.version` 不落 SQL/store，多进程同时写流程定义仍可能后写覆盖（跨进程 CAS 留待后续） |
| legacy 绑定仅限直接步骤调用 | `LoomHostApi.bind` 只服务测试/脚本直接调 JIT 步骤；`LoomRunner` 执行的流程不读 legacy 槽位 |
| 白名单空白名单语义 | `tools` 与 `mcps` 都为空 = 不限制（兼容存量流程）；要禁用工具需显式声明一个不存在的占位名或收紧流程 |

## 存储

流程定义存**源码与状态**，不存编译产物（`JitFunction` 不可序列化），启动时重新编译。

### 四种实现，与 MetaStore 共用 `llm_metaStore`

| 取值 | 实现 | 位置 |
|---|---|---|
| `f_store`（默认，不指定也是它） | `FStoreLoomStore` | `llm_metaStorePath`（相对部署目录） |
| `memory` / `inMemory` | `MemoryLoomStore` | 进程内，重启即失 |
| `postgres` | `PostgresLoomStore` | `llm_loom_flow` 表 |
| `mysql` | `MySqlLoomStore` | `llm_loom_flow` 表 |

选哪个由 `LoomBootstrap.storeFor(llm_metaStore)` 决定；未知取值直接抛错并列出可用值，不静默兜底。

### 内存层 + 持久化层

`LoomRegistry` 内存里有一份 `HashMap<String, LoomFlow>`（`Mutex` 保护），`put`/`remove` **双写** store；`restore()` 启动时按 100 条分页把库里的流程拉回内存。

### SQL 版（`llm_loom_flow`）

| 列 | 说明 |
|---|---|
| `name` PK | 流程标识 |
| `plan_json` / `flow_source` / `step_sources` | 计划与源码 |
| `status` / `round` / `questions_json` | 状态机与澄清 |
| `tools` / `mcps` | 白名单（逗号分隔） |
| `created_time` / `update_time` | upsert 时刷新 |

- 写：PG `ON CONFLICT (name) DO UPDATE`，MySQL `ON DUPLICATE KEY UPDATE`；
- 读：`WHERE name = ?`；`list` 按 `name` 排序分页（PG `LIMIT ? OFFSET ?`，MySQL `LIMIT ?, ?`）；
- 删：先查存在再 `DELETE`，返回真实 `Bool`。

`step_sources` **不用 JSON**：`id\u0001source` 以 `\u0002` 分隔。源码里全是引号与换行，用 JSON 要完整转义/反转义（历史上被转义 bug 咬过），控制字符在仓颉源码里不会出现，比 JSON 更省事且无损。

### `loomStore` 网关（`LoomStoreGateway`）

`loomStore(kind, op, payload)` 是 JIT 步骤访问记忆/知识/技能的入口，装配时由 `LoomWiring` 自动安装。

| kind | op | payload | 返回 |
|---|---|---|---|
| `knowledge` | `docIds` | `{"offset":0,"limit":50}` | JSON 字符串数组 |
| `knowledge` | `get` | `{"docId":"d1"}` | 文档 JSON，未命中 `''` |
| `knowledge` | `upsert` | `{"docId":"d1","title":"t","content":"…"}` | `ok` |
| `knowledge` | `remove` | `{"docId":"d1"}` | `true/false` |
| `knowledge` | `search` | `{"text":"cangjie","limit":5}` | `[{docId,seq,score,content}]` |
| `memory` | `search` | `{"userId":1,"namespace":"n","text":"…","topK":5}` | `[{id,title,content,kind,score}]`（带正文，流程里可直接喂模型） |
| `memory` | `add` | `{"userId":1,"namespace":"n","title":"t","content":"c","kind":"fact"}` | 记录 id |
| `memory` | `remove` | `{"userId":1,"id":2}` | `true/false` |
| `skill` | `count` | `{}` | 整数 |
| `skill` | `get` / `list` | `{"id":3}` / `{}` | 技能 JSON / 数组 |
| `skill` | `load` | `{"title":"日报助手"}` | 按标题加载技能（技能 JSON，未命中 `''`） |
| `skill` | `upsert` | `{"id"?, "title","details","functions","version"?}` | 技能 id |
| `skill` | `remove` | `{"id":3}` | `true/false` |
| `memory` | `get` / `list` | `{"userId","id"}` / `{"userId","namespace","offset","limit","kind"?}` | 记录 / 数组；带 `kind` 时走 `MemoryStore.listByKind`，**先过滤再分页**（PG/MySQL 下推到 SQL） |
| `experience` | 同 `memory` | 同上，`kind` 缺省 `experience` | 同上 |
| `prompt` | `latest` / `get` | `{"name"}` / `{"name","version"}` | `{name,version,content}`，未命中 `''` |
| `prompt` | `put` | `{"name","content","version"?}` | 版本号（缺省自动 +1） |
| `prompt` | `remove` | `{"name":"x","version":2}` | `true/false`；**必须给版本**（`version<=0` 抛错） |
| `character` | `get` | `{"userId":1}` | `{userId,characterKey,prompts}`，未命中 `''` |
| `character` | `set` / `reset` | `{"userId","characterKey","prompts"}` / `{"userId"}` | `ok` |
| `evolution` | `list` / `by_skill` | `{"offset","limit"}` / `{"skill","limit"}` | `[{id,skill,action,detail,at}]` |

`evolution` **流程内只读**：报告由后台演进任务写入，模型不该改审计记录，所以网关不提供 `save`（能力清单里也只列查询 op）。

`evolution` 是**独立表**（`EvolutionStore`），实现跟随 `llm_metaStore`：

| 配置值 | 实现 | 存储 |
|---|---|---|
| `f_store`（默认） | `FStoreEvolutionStore` | 键 `f_llm:evolution:data:{id}` + 两个索引（`idx:` 按技能、`time:` 按时间） |
| `memory` | `InMemoryEvolutionStore` | 进程内 |
| `postgres` | `PostgresEvolutionStore` | 表 `llm_skill_evolution`（首次写入自动建表） |
| `mysql` | `MySqlEvolutionStore` | 表 `llm_skill_evolution`（首次写入自动建表） |

审计只按「技能 + 时间」查，不做向量检索，因此不依赖 `f_hydra`。SQL 版的 `id` 由应用层用 `MAX(id)+1` 分配（表里无自增列），PG/MySQL 写入口径一致，也不依赖各驱动对 `RETURNING` / `LAST_INSERT_ID()` 的支持差异。

流程内也能查报告（JIT 步骤直接调用，与其它 store 同一个入口，只读）：

```cangjie
let s1_result = loomStore("evolution", "by_skill", "{\"skill\":\"日报助手\",\"limit\":5}")
// → [{"id":1,"skill":"日报助手","action":"evolved","detail":"v1 -> v2","at":10}]
```

hydra 部署下，记忆按 kind 查询是**服务端过滤**：`kind` 写进记录的 `filters`，f_hydra 用 `h:{collection}:f:kind:{value}:{id}` 倒排保存，`ids` RPC 带 `filters` 时直接走倒排返回命中 id，客户端不再翻页自己过滤。

倒排字段白名单默认 `kind` / `save_day` / `tags`，由 `hydra_filterFields`（逗号分隔）配置。改完重启即可：`HydraRpc.configure()` → `applyFilterFields` 会与持久化的上一份白名单比对，不同就枚举已登记集合自动重建倒排，配置没变则不做扫描。

三条限制（详见 `f_hydra/README.md`「已知限制」）：重建是**全量扫描**、**非原子**（崩溃留中间态，下次启动会重扫自愈）、过滤值里的 `,` 表示**多值 OR** 而不是单个值。

**建表与索引在启动时完成**：`LoomWiring.wire` 调 `EvolutionStores.bootstrap()` → `ensureSchema()`。PG 建表后加 `idx_evo_skill (skill_title, at_time DESC)`，MySQL 的索引随 DDL 一起建。失败不阻断启动（库可能比应用晚就绪，首次读写还会再试）。

**`f_store` 没有二级索引，用「条件键 → 数据键」自己造一个**：

```
f_llm:evolution:data:{id}                             → skillTitle ⋯ action ⋯ at ⋯ detail
f_llm:evolution:idx:{标题长度}:{标题}:{补零at}:{补零id}   → f_llm:evolution:data:{id}   （bySkill）
f_llm:evolution:time:{补零at}:{补零id}                 → f_llm:evolution:data:{id}   （list）
```

`list` 也走时间索引：写入序与时间序不一致时（补写历史记录、时钟回拨）仍按时间倒序，`offset`/`limit` 也作用在时间序上。

`bySkill` 扫 `idx:{长度}:{标题}:` 前缀、`list` 扫 `time:` 前缀，键里补零让字典序等于时间序，倒着取就是最近的在前；标题长度放在前面，避免 `a:b` 与 `a` 这类标题互相污染前缀。新系统尚未发布，不存在「无索引的旧记录」，所以没有回填与退化路径——查不到就是没有。

未列出的 op 一律抛错，不静默返回空值。

### f_store 版（键布局）

按字段拆键，进一步绕开拼接与转义：

```
f_llm:loom:index:{name}      → 空值，仅用于列举
f_llm:loom:data:{name}:h     → status \u0003 round \u0003 tools \u0003 mcps
f_llm:loom:data:{name}:d     → description
f_llm:loom:data:{name}:p     → planJson
f_llm:loom:data:{name}:f     → flowSource
f_llm:loom:data:{name}:q     → questionsJson
f_llm:loom:data:{name}:s     → stepSources（同上编码）
```

`remove` 扫描 `f_llm:loom:data:{name}:` 前缀清空全部字段，再删索引键。

### 状态与恢复

| 状态 | 含义 |
|---|---|
| `clarifying` | Planner 判定有歧义，存问题、无源码 |
| `pending` | 已生成源码，未编译 |
| `compiled` | 编译通过，可执行 |
| `failed` | 启动重编译失败，需人工修 |

`LoomBootstrap.startup` 只重编译 `compiled` 的流程；单条失败标 `failed`，不影响其它。

### 已知边界

| 项 | 说明 |
|---|---|
| 无并发控制 | 后写覆盖先写，没有版本号/乐观锁（loom 写入频率极低） |
| 无历史版本 | 只保留最新源码，改坏了靠重新规划 |
| `remove` 非原子 | 先查后删；库侧删除本身幂等 |
| 名称即主键 | 没有租户/命名空间，多租户需在 `name` 里加前缀 |
| DDL 注释有 `blocked` | 注释列 5 个状态，代码只用 4 个 |

## 已知边界

| 项 | 说明 |
|---|---|
| 并行默认关闭 | 不传 `parallel` 时用 `ImmediateFlow` 顺序 emit；`parallel=true` 才换 `AsyncFlow` |
| 汇聚数据 | 汇合步骤只拿最后到达的那条数据，不做多路合并 |
| 汇聚计数 | `JoinBarrier` 计数在单次执行内有效；执行结束不复位（流程不重入） |
| `confirm` 后自动执行 | 需要显式调用 `LoomService.executeNow`，`loomExecute` 不自动执行 |
| 真实宿主 | `DefaultLoomHost` 的工具通道接 `FunctionMediator`，模型通道由装配方注入；没有内置 LLM 客户端 |
| `step_sources` 编码 | 存 `id\u0001source`、`\u0002` 分隔（不是 JSON）：避免源码引号/换行的转义问题 |

### A2A 桥

- 开关：`llm_a2aEnabled`（默认 false，见 `LLMConfig.a2aEnabled()`）；关闭时不注册任何 A2A 方法；
- 服务端：`SupervisorAgent <: A2aExecutor` 把 `dispatch(prompt)` 的结果映射成任务终态；
- 客户端：`LoomA2aClient.ask(url, text)`；工具 `a2aCall` 供流程调用外部代理；
- 装配：`LoomWiring.wire` 末尾 `LoomA2a.startIfEnabled()`，幂等（重复调用不会换掉任务存储）。
