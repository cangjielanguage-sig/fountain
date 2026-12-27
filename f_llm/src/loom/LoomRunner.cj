/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
 */
package fountain::f_llm.loom

import std.collection.*
import std.sync.*
import fountain::f_data.*
import fountain::f_log.*
import fountain::f_egraph.base.*
import fountain::f_llm.store.*

/** 记录最后一个步骤的输出（多线程下用锁保护） */
class LastEventBox {
    private let mutex = Mutex()
    private var last: ?Event = None

    public func set(event: Event): Unit {
        synchronized(mutex) {
            last = Some(event)
        }
    }

    public func get(): ?Event {
        let box = EventBox()
        synchronized(mutex) {
            box.value = last
        }
        box.value
    }
}

class EventBox {
    public var value: ?Event = None
}

class JudgeBox {
    public var value: Bool = false
}

class SeqBox {
    public var value: Int64 = 0
}

/** 本次执行的结果：正常走完为 success，抛异常为 failed */
class OutcomeBox {
    public var value: String = 'success'
}

/**
 * 汇聚屏障：入度 > 1 的步骤要等所有前驱事件到齐才执行。
 *
 * `AsyncFlow` 下分支并发到达，计数必须在锁内维护。
 */
class JoinBarrier {
    private let mutex = Mutex()
    private let expected: HashMap<String, Int64>
    private var arrived = HashMap<String, Int64>()

    init(expected: HashMap<String, Int64>) {
        this.expected = expected
    }

    public func release(id: String): Bool {
        let box = JudgeBox()
        synchronized(mutex) {
            let need = expected.get(id) ?? 1
            if (need <= 1) {
                box.value = true
            } else {
                let current = (arrived.get(id) ?? 0) + 1
                if (current >= need) {
                    arrived[id] = 0
                    box.value = true
                } else {
                    arrived[id] = current
                    box.value = false
                }
            }
        }
        box.value
    }
}

/**
 * 流程执行器（§9.6 的执行段）。
 *
 * 每个步骤是一个 `QueuedClosureTask`，结果按计划的边改写成**下一个步骤 id** 的事件；
 * 出度为 0 的步骤改写成 `End` 事件收尾。分叉返回 `MultiEvent`，汇聚用 [JoinBarrier] 等齐。
 *
 * 两种派发方式：
 * - `parallel = false`（默认）：`ImmediateFlow`，同步派发，分叉按顺序 emit；
 * - `parallel = true`：`AsyncFlow`，分叉的分支可并发执行，`start` 后 `get()` 等结束。
 */
public class LoomRunner {
    private let compiler: LoomCompiler

    public init(compiler!: LoomCompiler = LoomCompiler()) {
        this.compiler = compiler
    }

    /**
     * @param input 起始事件（通常是 StartEvent）
     * @param parallel 是否用 `AsyncFlow` 并发执行分叉
     * @return 最后一个步骤产出的事件（名字为步骤 id）
     */
    public func run(plan: FlowPlan, host: LoomHost, input: Event, parallel!: Bool = false,
        skills!: Array<String> = Array<String>(), allowedTools!: ?HashSet<String> = None,
        limits!: ?LoomExecutionLimits = None, observer!: ?LoomExecutionObserver = None,
        timeoutMs!: ?Int64 = None): Event {
        plan.validate()
        let order = topologicalOrder(plan)
        if (order.isEmpty()) {
            throw LoomException('loom plan has no steps to run')
        }
        let steps = compiler.compileSteps(plan)
        runCompiled(plan, steps, host, input, parallel: parallel, skills: skills, allowedTools: allowedTools,
            limits: limits, observer: observer, timeoutMs: timeoutMs)
    }

    /** 用已编译好的步骤闭包执行（`LoomProgram` 复用，避免重复编译）；timeoutMs 到点有界返回 */
    public func runCompiled(plan: FlowPlan, steps: HashMap<String, (Event) -> Event>, host: LoomHost, input: Event,
        parallel!: Bool = false, skills!: Array<String> = Array<String>(),
        allowedTools!: ?HashSet<String> = None, limits!: ?LoomExecutionLimits = None,
        observer!: ?LoomExecutionObserver = None, timeoutMs!: ?Int64 = None): Event {
        match (timeoutMs) {
            case Some(ms) =>
                let waitMs = if (ms < 0) {
                    0
                } else {
                    ms
                }
                let handle = startHandle(plan, steps, host, input, parallel: parallel, skills: skills,
                    allowedTools: allowedTools, limits: limits, observer: observer)
                match (handle.wait(timeoutMs: waitMs)) {
                    case Some(event) => return event
                    case None =>
                        handle.cancel()
                        throw LoomException('loom flow timeout: ${plan.name} after ${waitMs}ms')
                }
            case None => ()
        }
        let execution = prepareExecution(plan, host, input, skills: skills, allowedTools: allowedTools,
            limits: limits, observer: observer)
        executeWith(plan, steps, execution, input, parallel: parallel)
    }

    /** 异步执行句柄：驱动线程运行流程，支持外部 cancel 与限时 wait */
    public func runHandle(plan: FlowPlan, host: LoomHost, input: Event, parallel!: Bool = false,
        skills!: Array<String> = Array<String>(), allowedTools!: ?HashSet<String> = None,
        limits!: ?LoomExecutionLimits = None, observer!: ?LoomExecutionObserver = None): LoomExecutionHandle {
        plan.validate()
        let order = topologicalOrder(plan)
        if (order.isEmpty()) {
            throw LoomException('loom plan has no steps to run')
        }
        let steps = compiler.compileSteps(plan)
        startHandle(plan, steps, host, input, parallel: parallel, skills: skills, allowedTools: allowedTools,
            limits: limits, observer: observer)
    }

    private func startHandle(plan: FlowPlan, steps: HashMap<String, (Event) -> Event>, host: LoomHost,
        input: Event, parallel!: Bool, skills!: Array<String>, allowedTools!: ?HashSet<String>,
        limits!: ?LoomExecutionLimits, observer!: ?LoomExecutionObserver): LoomExecutionHandle {
        let execution = prepareExecution(plan, host, input, skills: skills, allowedTools: allowedTools,
            limits: limits, observer: observer)
        let handle = LoomExecutionHandle(execution)
        spawn { =>
            try {
                let event = executeWith(plan, steps, execution, input, parallel: parallel)
                handle.complete(Some(event), None)
            } catch (error: Exception) {
                handle.complete(None, Some(error))
            }
        }
        handle
    }

    /** 解析 persona/skills/policy 并 pin 进本次执行的上下文（不触碰进程级 legacy 槽位） */
    private func prepareExecution(plan: FlowPlan, host: LoomHost, input: Event, skills!: Array<String>,
        allowedTools!: ?HashSet<String>, limits!: ?LoomExecutionLimits,
        observer!: ?LoomExecutionObserver): LoomExecution {
        // 计划指定的「人格/提示词」：先按提示词名查库，查不到就当字面文本；
        // persona 为空时回落到该用户 character 里记录的 key
        // 人格归属独立于记忆策略：装了就用人格作用域，没装才回落策略里的 userId
        let userId = match (LoomCharacterScope.current()) {
            case Some(value) => value
            case None => LoomMemoryPolicy.effective().userId
        }
        let character = characterOf(userId)
        var personaKey = plan.persona
        if (personaKey.trimAscii().isEmpty()) {
            // 计划没指定风格 → 用该用户 character 里选的预定义人格
            personaKey = match (character) {
                case Some(record) => record.characterKey
                case None => ''
            }
        }
        // 三级解析：prompt 库 → 内置角色正文 → 字面文本。
        // `custom` / `default` 是特例：正文只来自 character.prompts 或不注入，
        // 不能把关键字本身当人格塞进 system
        let personaLower = personaKey.trimAscii().toAsciiLower()
        var persona = if (personaLower == 'custom' || personaLower == 'default') {
            ''
        } else {
            resolvePersona(personaKey)
        }
        // character.prompts 是用户级附加要求（语言、篇幅等），与本次风格无关，非空就追加
        let extra = match (character) {
            case Some(record) => record.prompts.trimAscii()
            case None => ''
        }
        if (!extra.isEmpty()) {
            persona = if (persona.isEmpty()) {
                extra
            } else {
                '${persona}\n\n${extra}'
            }
        }
        // 技能：显式给了标题就按标题加载；没给就按任务描述自动挑（SkillCatalog）
        let policy = LoomMemoryPolicy.effective()
        let taskText = taskTextOf(plan, input)
        let selected = ArrayList<String>()
        for (title in skills) {
            selected.add(title)
        }
        var skillBlock = resolveSkills(selected)
        // 显式标题全部没命中（写错名/库里改名）时回落自动检索：
        // 判据是「解析结果为空」，而不是「入参为空」——否则等于一个技能都不注入
        if (skillBlock.isEmpty() && policy.autoSkills) {
            let hints = ArrayList<String>()
            for (hit in SkillCatalog.search(taskText, topK: policy.skillTopK, minScore: policy.skillMinScore)) {
                hints.add(hit.title)
            }
            skillBlock = resolveSkills(hints)
        }
        // vharness：一次执行一个上下文，启动时 pin 住人格/技能/策略/白名单/预算
        let execution = LoomExecution(LoomExecutionContext.allocateId(), plan.name, host, persona: persona,
            skills: skillBlock, policy: policy, allowedTools: allowedTools, limits: limits, observer: observer)
        if (policy.enabled) {
            execution.beginLog()
        }
        execution
    }

    /** 用给定执行上下文驱动整条流程（同步/并行共用；负责失败收敛、记忆提炼与观察者通知） */
    private func executeWith(plan: FlowPlan, steps: HashMap<String, (Event) -> Event>, execution: LoomExecution,
        input: Event, parallel!: Bool): Event {
        let order = topologicalOrder(plan)
        let successors = successorsOf(plan)
        let barrier = JoinBarrier(indegreesOf(plan))
        let record = LastEventBox()
        let tag = nextTag(plan.name)

        let bodies = HashMap<String, (Event) -> Event>()
        let producing = HashMap<String, Array<String>>()
        for (id in order) {
            let compiled = match (steps.get(id)) {
                case Some(value) => value
                case None => throw LoomException('loom step is not compiled: ${id}')
            }
            let next = successors.get(id) ?? ArrayList<String>()
            let sink = next.isEmpty()
            producing[id] = if (sink) {
                [EventType.End.toString()]
            } else {
                next.toArray()
            }
            bodies[id] = bodyOf(id, next, sink, compiled, barrier, record, execution)
        }

        var outcome = 'success'
        try {
            if (parallel) {
                runAsync(plan, order, bodies, producing, tag, input, execution)
            } else {
                runSync(plan, order, bodies, producing, tag, input)
            }
            match (execution.firstError()) {
                case Some(error) => throw error
                case None => ()
            }
            if (execution.isCancelled()) {
                throw LoomException('loom flow cancelled: ${plan.name}')
            }
        } catch (error: Exception) {
            outcome = execution.outcome()
            if (outcome == 'success') {
                outcome = 'failed'
            }
            throw error
        } finally {
            finishExecution(plan, execution, outcome)
        }
        match (record.get()) {
            case Some(event) => event
            case None => DummyEvent.instance
        }
    }

    /** 收尾：快照并关闭上下文日志 → 提炼记忆/经验 → 通知可选观察者（观察者失败不影响流程） */
    private func finishExecution(plan: FlowPlan, execution: LoomExecution, outcome: String): Unit {
        let turns = execution.snapshotTurns()
        execution.closeLog()
        let policy = execution.policy
        let host = execution.host
        if (policy.enabled && !turns.isEmpty()) {
            try {
                let written = LoomMemoryExtractor.extract(plan.name, turns, host, policy, outcome: outcome)
                if (written == 0 && policy.enabled) {
                    // 提炼「成功但一条没写」是最难查的静默失败：留一条 warn 便于定位
                    LoggerFactory
                        .getLogger<LoomRunner>()
                        .warn('loom extract wrote nothing: flow=${plan.name}, turns=${turns.size}')
                }
            } catch (error: Exception) {
                // 记忆提炼失败不影响流程结果，但必须留痕
                LoggerFactory
                    .getLogger<LoomRunner>()
                    .warn('loom extract failed: flow=${plan.name}, ${error.message}')
            }
        }
        match (execution.observer) {
            case Some(observer) =>
                try {
                    observer.onComplete(execution.summary())
                } catch (error: Exception) {
                    LoggerFactory
                        .getLogger<LoomRunner>()
                        .warn('loom observer failed: flow=${plan.name}, ${error.message}')
                }
            case None => ()
        }
    }

    private func runSync(plan: FlowPlan, order: ArrayList<String>, bodies: HashMap<String, (Event) -> Event>,
        producing: HashMap<String, Array<String>>, tag: String, input: Event): Unit {
        let flow = ImmediateFlow(category: 'loom', tag: tag)
        flow.registerStart(order[0])
        for (id in order) {
            flow.registerTask(QueuedClosureTask(id, [id], producing[id], flow.getDispatcher(), bodies[id]))
        }
        flow.registerEnd()
        try {
            match (input as DataEvent) {
                case Some(event) => flow.start(event.data)
                case None => flow.start(input)
            }
        } finally {
            release(flow)
        }
    }

    private static let asyncInitMutex = Mutex()
    private static var asyncReady = false

    /** `AsyncFlow` 依赖全局 `AsyncDispatcher`，首次使用前初始化一次 */
    private static func ensureAsyncDispatcher(): Unit {
        synchronized(asyncInitMutex) {
            if (!asyncReady) {
                AsyncFlow.initDispatcher()
                asyncReady = true
            }
        }
    }

    private func runAsync(plan: FlowPlan, order: ArrayList<String>, bodies: HashMap<String, (Event) -> Event>,
        producing: HashMap<String, Array<String>>, tag: String, input: Event, execution: LoomExecution): Unit {
        ensureAsyncDispatcher()
        let flow = AsyncFlow(category: 'loom', tag: tag)
        flow.registerStart(order[0])
        for (id in order) {
            flow.registerTask(QueuedClosureTask(id, [id], producing[id], flow.getDispatcher(), bodies[id]))
        }
        flow.registerEnd()
        try {
            match (input as DataEvent) {
                case Some(event) => let _ = flow.start(event.data)
                case None => let _ = flow.start(input)
            }
            // 用本执行自己的结束闸门等待 sink 的 End 或墓碑传播终点：
            // 不再依赖 AsyncDispatcher 的全局 get（weakref/共享条件变量在多流程下会串扰）
            execution.waitEnded()
        } finally {
            release(flow)
        }
    }

    private static func release(flow: Flow<EndExecutorGetter>): Unit {
        ()
    }

    private static func release(flow: AsyncFlow): Unit {
        try {
            flow.remove()
        } catch (error: Exception) {
            ()
        }
    }

    private static func release(flow: ImmediateFlow): Unit {
        try {
            flow.remove()
        } catch (error: Exception) {
            ()
        }
    }

    /** 失败/取消的墓碑沿出边传播：后继先被标记 blocked，汇聚屏障仍能结算 */
    private static func propagateBlocked(e: Event, next: ArrayList<String>, sink: Bool,
        execution: LoomExecution): Event {
        if (sink) {
            execution.markEnded()
            return DataEvent(eventType: EventType.End, category: e.category, tag: e.tag, name: EventType
                .End
                .toString(), data: '')
        }
        for (target in next) {
            execution.markBlocked(target)
        }
        if (next.size == 1) {
            return DataEvent(eventType: EventType.Task, category: e.category, tag: e.tag, name: next[0], data: '')
        }
        let events = ArrayList<Event>()
        for (target in next) {
            events.add(
                DataEvent(eventType: EventType.Task, category: e.category, tag: e.tag, name: target, data: ''))
        }
        MultiEvent(category: e.category, tag: e.tag, name: EventType.Multi.toString(), events: events)
    }

    /** 单步骤的任务体：屏障 → 执行 → 按边改写事件名；失败/取消按墓碑传播 */
    private static func bodyOf(id: String, next: ArrayList<String>, sink: Bool, compiled: (Event) -> Event,
        barrier: JoinBarrier, record: LastEventBox, execution: LoomExecution): (Event) -> Event {
        {
            e: Event =>
                // 汇聚节点：前驱没到齐就吞掉本次事件（Dummy 会被派发循环跳过）
                if (!barrier.release(id)) {
                    return DummyEvent.instance
                }
                if (execution.isCancelled()) {
                    execution.markStep(id, 'cancelled')
                    return propagateBlocked(e, next, sink, execution)
                }
                if (execution.isBlocked(id)) {
                    execution.markStep(id, 'skipped')
                    return propagateBlocked(e, next, sink, execution)
                }
                let birth = execution.epoch()
                LoomExecutionContext.enter(execution, birthEpoch: birth)
                var failed: ?Exception = None
                var produced: ?Event = None
                try {
                    produced = Some(compiled(e))
                } catch (error: Exception) {
                    failed = Some(error)
                } finally {
                    LoomExecutionContext.exit()
                }
                match (failed) {
                    case Some(error) =>
                        if (execution.isCancelled()) {
                            execution.markStep(id, 'cancelled')
                        } else {
                            execution.markStep(id, 'failed')
                            execution.recordFailure(error)
                        }
                        return propagateBlocked(e, next, sink, execution)
                    case None => ()
                }
                if (execution.isCancelled() || execution.epoch() != birth) {
                    execution.noteDroppedLate()
                    execution.markStep(id, 'cancelled')
                    return propagateBlocked(e, next, sink, execution)
                }
                let result = produced.getOrThrow()
                record.set(result)
                execution.markStep(id, 'ok')
                let data = match (result as DataEvent) {
                    case Some(event) => event.data
                    case None => ''
                }
                if (sink) {
                    execution.markEnded()
                    DataEvent(eventType: EventType.End, category: e.category, tag: e.tag, name: EventType
                        .End
                        .toString(), data: data)
                } else if (next.size == 1) {
                    DataEvent(eventType: EventType.Task, category: e.category, tag: e.tag, name: next[0], data: data)
                } else {
                    // 分叉：交给 registerMultiEventTask 注册的 Multi 执行器逐条 emit
                    let events = ArrayList<Event>()
                    for (target in next) {
                        events.add(
                            DataEvent(eventType: EventType.Task, category: e.category, tag: e.tag, name: target,
                                data: data))
                    }
                    MultiEvent(category: e.category, tag: e.tag, name: EventType.Multi.toString(), events: events)
                }
        }
    }

    private static let tagMutex = Mutex()
    private static var tagSeq: Int64 = 0

    /** 每次执行用一个新 tag，避免复用全局缓存里的旧派发器 */
    private static func nextTag(name: String): String {
        let box = SeqBox()
        synchronized(tagMutex) {
            tagSeq++
            box.value = tagSeq
        }
        '${name}#${box.value}'
    }

    /**
     * 解析计划里的 `persona`：先按「提示词名」查 `prompt.latest`，命中的取 content；
     * 查不到（或存储未装配）就当字面人格文本用。
     */
    private static func resolvePersona(value: String): String {
        if (value.trimAscii().isEmpty()) {
            return ''
        }
        try {
            let text = LoomHostApi.callStore('prompt', 'latest', '{\"name\":${FlowPlan.jsonQuote(value)}}')
            if (!text.trimAscii().isEmpty()) {
                match (JsonValue.fromStr(text) as JsonObject) {
                    case Some(json) => match (json.get('content')) {
                        case Some(field) => match (field as JsonString) {
                            // 空 content 视为「本级无内容」，继续下沉到内置/字面
                            case Some(item) =>
                                if (!item.value.trimAscii().isEmpty()) {
                                    return item.value
                                }
                            case None => ()
                        }
                        case None => ()
                    }
                    case None => ()
                }
            }
        } catch (error: Exception) {
            ()
        }
        // 第二级：predefined 角色正文。命中就返回，避免把 key 当成正文塞进 system
        let builtin = PredefinedCharacters.bodyOf(value)
        if (!builtin.isEmpty()) {
            return builtin
        }
        // 已知角色但没有正文（例如 `default`）：表示「就是不注入」，不再退化成字面
        if (PredefinedCharacters.isKnown(value)) {
            return ''
        }
        // 第三级：字面文本（调用方写的就是提示词正文）
        value
    }

    /** 用户当前的人格记录（未设置或未装配商店时返回 None） */
    private static func characterOf(userId: Int64): ?Character {
        if (userId <= 0) {
            return None
        }
        try {
            let raw = LoomHostApi.callStore('character', 'get', '{\"userId\":${userId}}')
            if (raw.trimAscii().isEmpty()) {
                return None
            }
            match (JsonValue.fromStr(raw) as JsonObject) {
                case Some(json) => return Some(Character(userId, fieldOf(json, 'characterKey'), fieldOf(json, 'prompts')))
                case None => return None
            }
        } catch (error: Exception) {
            ()
        }
        None
    }

    /** 自动挑技能用的任务文本：计划备注 + 起始输入 */
    private static func taskTextOf(plan: FlowPlan, input: Event): String {
        var text = plan.notes
        match (input as DataEvent) {
            case Some(event) =>
                let value = dataText(event.data)
                if (!value.isEmpty()) {
                    text = if (text.isEmpty()) {
                        value
                    } else {
                        '${text}\n${value}'
                    }
                }
            case None => ()
        }
        text
    }

    private static func dataText(data: Any): String {
        // 只有字符串才是可检索的任务描述；其它类型（结构化数据）不参与技能匹配
        match (data as String) {
            case Some(value) => value
            case None => ''
        }
    }

    /** 按标题把技能正文拼成注入块；未命中的技能直接跳过 */
    private static func resolveSkills(titles: ArrayList<String>): String {
        var text = ''
        for (title in titles) {
            try {
                let raw = LoomHostApi.callStore('skill', 'load', '{\"title\":${FlowPlan.jsonQuote(title)}}')
                if (raw.trimAscii().isEmpty()) {
                    continue
                }
                match (JsonValue.fromStr(raw) as JsonObject) {
                    case Some(json) =>
                        let details = fieldOf(json, 'details')
                        if (!details.isEmpty()) {
                            text += '- ${title}：${details}\n'
                        }
                    case None => ()
                }
            } catch (error: Exception) {
                ()
            }
        }
        text
    }

    private static func fieldOf(json: JsonObject, key: String): String {
        match (json.get(key)) {
            case Some(value) => match (value as JsonString) {
                case Some(text) => text.value
                case None => ''
            }
            case None => ''
        }
    }

    /** 每个步骤的后继列表（保持计划中的顺序） */
    private static func successorsOf(plan: FlowPlan): HashMap<String, ArrayList<String>> {
        let result = HashMap<String, ArrayList<String>>()
        for (edge in plan.edges) {
            let list = result.get(edge.from) ?? ArrayList<String>()
            list.add(edge.to)
            result[edge.from] = list
        }
        result
    }

    /** 每个步骤的入度：> 1 表示汇聚节点，需要屏障 */
    private static func indegreesOf(plan: FlowPlan): HashMap<String, Int64> {
        let result = HashMap<String, Int64>()
        for (step in plan.steps) {
            result[step.id] = 0
        }
        for (edge in plan.edges) {
            result[edge.to] = (result.get(edge.to) ?? 0) + 1
        }
        result
    }

    /** Kahn 拓扑排序；有环时抛错（`validate` 只查自环与缺失端点） */
    public static func topologicalOrder(plan: FlowPlan): ArrayList<String> {
        let indegree = HashMap<String, Int64>()
        let next = HashMap<String, ArrayList<String>>()
        for (item in plan.steps) {
            indegree[item.id] = 0
        }
        for (edge in plan.edges) {
            let list = next.get(edge.from) ?? ArrayList<String>()
            list.add(edge.to)
            next[edge.from] = list
            indegree[edge.to] = (indegree.get(edge.to) ?? 0) + 1
        }
        let ready = ArrayList<String>()
        for (item in plan.steps) {
            if ((indegree.get(item.id) ?? 0) == 0) {
                ready.add(item.id)
            }
        }
        let order = ArrayList<String>()
        while (!ready.isEmpty()) {
            let current = ready.remove(at: 0)
            order.add(current)
            match (next.get(current)) {
                case Some(items) => for (item in items) {
                    let left = (indegree.get(item) ?? 0) - 1
                    indegree[item] = left
                    if (left == 0) {
                        ready.add(item)
                    }
                }
                case None => ()
            }
        }
        if (order.size != plan.steps.size) {
            throw LoomException('loom plan contains a cycle, cannot execute')
        }
        order
    }
}
