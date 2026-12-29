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
import fountain::f_base.StringGenerator
import fountain::f_egraph.base.*

/** `loomExecute` 的返回：要么是预览，要么是澄清问题 */
public class LoomResult {
    public let status: String
    public let name: String
    public let planJson: String
    public let stepSources: HashMap<String, String>
    public let flowSource: String
    public let questions: ArrayList<ClarifyQuestion>

    public init(status: String, name: String, planJson!: String = '',
        stepSources!: HashMap<String, String> = HashMap<String, String>(), flowSource!: String = '',
        questions!: ArrayList<ClarifyQuestion> = ArrayList<ClarifyQuestion>()) {
        this.status = status
        this.name = name
        this.planJson = planJson
        this.stepSources = stepSources
        this.flowSource = flowSource
        this.questions = questions
    }

    public prop needsClarification: Bool {
        get() {
            status == 'clarifying'
        }
    }
}

/**
 * loom 的编排入口（§9.6「预览 → 确认 → 编译」）。
 *
 * - `confirm=false`：只调 Planner + CodeGen，落 `pending`，返回闭包原文（不编译）；
 * - `confirm=true`：按 name 取已存的 pending，编译步骤闭包，成功后标 `compiled`；
 * - 澄清：Planner 返回 `need_clarification` 时存 `clarifying`，不生成源码。
 *
 * 与工具层解耦：`LoomFunctions` 只是本类的薄封装，业务侧也可直接调用。
 */
public class LoomService {
    private let planner: Planner
    private let registry: LoomRegistry
    private let compiler: LoomCompiler

    public init(planner: Planner, registry: LoomRegistry, compiler!: ?LoomCompiler = None) {
        this.planner = planner
        this.registry = registry
        this.compiler = match (compiler) {
            case Some(value) => value
            case None => LoomCompiler()
        }
    }

    public func execute(request: LoomRequest, confirm!: Bool = false, overwrite!: Bool = false): LoomResult {
        if (confirm) {
            return confirmFlow(request.name)
        }
        match (registry.get(request.name)) {
            case Some(existing) =>
                if (existing.status == LoomStatus.COMPILED && !overwrite) {
                    throw LoomException('loom flow already compiled: ${request.name}; pass overwrite=true to replace')
                }
            case None => ()
        }
        let planned = planner.plan(request)
        if (planned.status == 'need_clarification') {
            let flow = LoomFlow(request.name, description: request.description)
            flow.mark(LoomStatus.CLARIFYING)
            flow.round = planned.round
            flow.questionsJson = questionsJson(planned.questions)
            flow.tools = join(request.tools)
            flow.mcps = join(request.mcps)
            registry.put(flow)
            // Supervisor 开启时同步登记（未安装则是无操作）
            Supervisor.tap(flow)
            return LoomResult('clarifying', request.name, questions: planned.questions)
        }
        let plan = planned.plan.getOrThrow()
        let generated = CodeGen.generate(plan)
        let flow = LoomFlow(request.name, description: request.description)
        flow.planJson = generated.planJson
        flow.flowSource = generated.flowSource
        flow.stepSources = generated.stepSources
        flow.round = plan.round
        flow.tools = join(request.tools)
        flow.mcps = join(request.mcps)
        flow.mark(LoomStatus.PENDING)
        registry.put(flow)
        // Supervisor 开启时同步登记（未安装则是无操作）
        Supervisor.tap(flow)
        LoomResult('pending', request.name, planJson: flow.planJson, stepSources: flow.stepSources,
            flowSource: flow.flowSource)
    }

    /** 编译已存的 pending 流程；失败保持原状态并抛错（源码已可复现） */
    public func confirmFlow(name: String): LoomResult {
        let flow = match (registry.get(name)) {
            case Some(value) => value
            case None => throw LoomException('loom flow not found: ${name}')
        }
        if (flow.status == LoomStatus.CLARIFYING) {
            throw LoomException('loom flow is clarifying, cannot compile: ${name}')
        }
        if (flow.status != LoomStatus.PENDING && flow.status != LoomStatus.FAILED
            && flow.status != LoomStatus.COMPILED) {
            throw LoomException('loom flow state is not compilable: ${name} (status=${flow.status})')
        }
        let plan = Planner.parse(flow.planJson, LoomBootstrap.requestOf(flow))
        let target = plan.plan.getOrThrow()
        let allowed = ToolScope.parseWhitelist(flow.tools, flow.mcps)
        ToolScope.verifyPlanNames(target, allowed)
        compiler.compileSteps(target)
        flow.mark(LoomStatus.COMPILED)
        registry.put(flow)
        // 编译成功即可被路由到（状态由 tap 一并带过去）
        Supervisor.tap(flow)
        LoomResult('compiled', name, planJson: flow.planJson, stepSources: flow.stepSources, flowSource: flow.flowSource)
    }

    /** 编译成功后可立即执行一次（§9.6 的「可选立即执行」） */
    public func executeNow(name: String, host: LoomHost, input: Event, parallel!: Bool = false,
        skills!: Array<String> = Array<String>(), limits!: ?LoomExecutionLimits = None,
        observer!: ?LoomExecutionObserver = None, timeoutMs!: ?Int64 = None): Event {
        let flow = match (registry.get(name)) {
            case Some(value) => value
            case None => throw LoomException('loom flow not found: ${name}')
        }
        if (flow.status != LoomStatus.COMPILED) {
            throw LoomException('loom flow is not compiled: ${name} (status=${flow.status})')
        }
        runFlow(flow, name, host, input, parallel: parallel, skills: skills, limits: limits, observer: observer,
            timeoutMs: timeoutMs)
    }

    /**
     * 按期望版本执行：流程不存在、未编译或版本不一致时返回 None（不抛错），
     * 供 Supervisor 在原子校验后决定是否摘除陈旧路由。
     */
    public func executeNowIf(name: String, version: Int64, host: LoomHost, input: Event, parallel!: Bool = false,
        skills!: Array<String> = Array<String>(), limits!: ?LoomExecutionLimits = None,
        observer!: ?LoomExecutionObserver = None, timeoutMs!: ?Int64 = None): ?Event {
        let flow = match (registry.get(name)) {
            case Some(value) => value
            case None => return None
        }
        if (flow.status != LoomStatus.COMPILED) {
            return None
        }
        if (version > 0 && flow.version != version) {
            return None
        }
        Some(runFlow(flow, name, host, input, parallel: parallel, skills: skills, limits: limits, observer: observer,
            timeoutMs: timeoutMs))
    }

    private func runFlow(flow: LoomFlow, name: String, host: LoomHost, input: Event, parallel!: Bool,
        skills!: Array<String>, limits!: ?LoomExecutionLimits, observer!: ?LoomExecutionObserver,
        timeoutMs!: ?Int64): Event {
        let planned = Planner.parse(flow.planJson, LoomBootstrap.requestOf(flow))
        let plan = planned.plan.getOrThrow()
        let allowed = ToolScope.parseWhitelist(flow.tools, flow.mcps)
        ToolScope.verifyPlanNames(plan, allowed)
        // 技能优先级：调用方显式 > 计划声明 > 执行期自动检索
        let chosen = if (skills.size > 0) {
            skills
        } else {
            plan.skills.toArray()
        }
        // 计划声明或调用方显式要求，任一为真就并发；默认同步
        LoomRunner(compiler: compiler).run(plan, host, input, parallel: plan.parallel || parallel, skills: chosen,
            allowedTools: allowed, limits: limits, observer: observer, timeoutMs: timeoutMs)
    }

    public func delete(name: String): Bool {
        let removed = registry.remove(name)
        // 流程没了，路由也要摘掉，否则派发会指向一个不存在的流程
        Supervisor.untap(name)
        removed
    }

    public func status(name: String): String {
        match (registry.get(name)) {
            case Some(flow) => flow.status
            case None => ''
        }
    }

    private static func join(values: Array<String>): String {
        String.join(values, delimiter: ",")
    }

    private static func questionsJson(questions: ArrayList<ClarifyQuestion>): String {
        let text = StringGenerator()
        text.append(r'[')
        for (index in 0..questions.size) {
            if (index > 0) {
                text.append(r',')
            }
            let item = questions[index]
            text.append("{\"id\":")
                .append(FlowPlan.jsonQuote(item.id))
                .append(",\"question\":")
                .append(FlowPlan.jsonQuote(item.question))
                .append(",\"blocking\":")
                .append(item.blocking)
                .append("}")
        }
        text.append(r']')
        text.toString()
    }
}
