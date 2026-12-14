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

import fountain::f_base.StringGenerator
import std.collection.*

import fountain::f_egraph.base.*

/**
 * 生成期的运行时宿主：生成的步骤源码只依赖这四个方法。
 *
 * 具体实现由 `LoomRunner`（执行）与测试替身提供；把它抽成接口是为了让
 * 「生成的源码」与「宿主实现」解耦，CodeGen 本身保持纯函数、可单测。
 */
public interface LoomHost {
    /** 把 `{step.output}` 模板替换成上一步结果 */
    func render(template: String, e: Event): String
    /** 调用已注册的工具（FunctionMediator / MCP） */
    func callTool(name: String, argsJson: String): String
    /** 调用 LLM */
    func callLlm(model: String, system: String, input: String): String
}

/** 生成产物：计划 JSON + 每步源码 + 流程源码（都不编译，供预览/落库） */
public class GeneratedFlow {
    public let planJson: String
    public let stepSources: HashMap<String, String>
    public let flowSource: String

    public init(planJson: String, stepSources: HashMap<String, String>, flowSource: String) {
        this.planJson = planJson
        this.stepSources = stepSources
        this.flowSource = flowSource
    }
}

/**
 * 计划 → 仓颉源码（§9.4 的两级 JIT 的第一半）。
 *
 * 这里只生成**闭包原文**，不编译：编译失败时要把原文原样返回给开发者定位。
 * 步骤体固定形参 `e: Event`、返回 `Event`；流程体无参，步骤通过 `LoomHostApi` 调宿主。
 */
public class CodeGen {
    private init() {
    }

    public static func generate(plan: FlowPlan, category!: String = 'loom'): GeneratedFlow {
        plan.validate()
        let steps = HashMap<String, String>()
        for(item in plan.steps){
            steps[item.id] = stepSource(item)
        }
        GeneratedFlow(plan.toJson(), steps, flowSource(plan, category: category))
    }

    /** 单个步骤的语句序列（形参 `e: Event`，返回 `Event`） */
    public static func stepSource(step: StepPlan): String {
        // 与 `LoomCompiler` 实际编译的源码保持同形：
        // tool/llm 只负责「调用」，模板渲染与事件包装留在原生侧。
        if(step.kind == 'tool' || step.kind == 'mcp'){
            return '{ args: String =>\n'
                + '  let ${step.id}_out = loomCallTool(${jsonQuote(step.tool)}, args)\n'
                + '  ${step.id}_out\n}'
        }
        if(step.kind == 'llm'){
            return '{ input: String =>\n'
                + '  let ${step.id}_out = loomCallLlm(${jsonQuote(step.model)}, '
                + '${jsonQuote(step.system)}, input)\n'
                + '  ${step.id}_out\n}'
        }
        // jit / http：素材由计划里的 input 语句片段给出，原样内联
        '{ e: Event =>\n'
            + '  // step ${step.id} (${step.kind})\n'
            + '  ${step.input}\n'
            + '  ${step.id}_result\n}'
    }

    /**
     * 流程级源码：无参 lambda，步骤体通过 `LoomHostApi` 调宿主。
     *
     * 有异步步骤用 `AsyncFlow`，否则 `ImmediateFlow`（§9.5：jit 默认同步，其余默认异步）。
     */
    public static func flowSource(plan: FlowPlan, category!: String = 'loom'): String {
        let async = hasAsync(plan)
        let flowType = if(async){ 'AsyncFlow' }else{ 'ImmediateFlow' }
        let first = firstStep(plan)
        let text = StringGenerator()
        text.append("// loom flow: ").append(plan.name).append(r'\n')
        // 步骤 lambda 与 `LoomCompiler` 编译出的源码一致，供预览与落库审计
        for(item in plan.steps){
            text.append("let step_").append(item.id).append(" = ").append(stepSource(item)).append(r'\n')
        }
        text.append("{ =>\n")
        text.append("    let flow = ").append(flowType).append("(category: ").append(jsonQuote(category))
            .append(", tag: ").append(jsonQuote(plan.name)).append(")\n")
        if(!first.isEmpty()){
            text.append("    flow.registerStart(category: ").append(jsonQuote(category))
                .append(", tag: ").append(jsonQuote(plan.name)).append(", ")
            text.append("eventName: ").append(jsonQuote(first)).append(")\n")
        }
        for(item in plan.steps){
            text.append("    flow.registerTask(").append(jsonQuote(item.id)).append(", { e =>\n")
            if(item.kind == 'tool' || item.kind == 'mcp'){
                text.append("        let ").append(item.id).append("_args = LoomHostApi.render(")
                    .append(jsonQuote(item.args)).append(", e)\n")
                text.append("        LoomHostApi.taskEvent(e, ").append(jsonQuote(item.id)).append(", ")
                text.append("step_").append(item.id).append("(").append(item.id).append("_args))\n")
            }else if(item.kind == 'llm'){
                text.append("        let ").append(item.id).append("_in = LoomHostApi.render(")
                    .append(jsonQuote(item.input)).append(", e)\n")
                text.append("        LoomHostApi.taskEvent(e, ").append(jsonQuote(item.id)).append(", ")
                text.append("step_").append(item.id).append("(").append(item.id).append("_in))\n")
            }else{
                text.append("        LoomHostApi.taskEvent(e, ").append(jsonQuote(item.id)).append(", ")
                text.append("step_").append(item.id).append("(e))\n")
            }
            text.append("    })\n")
        }
        text.append("    flow.registerEnd(category: ").append(jsonQuote(category))
            .append(", tag: ").append(jsonQuote(plan.name)).append(")\n")
        text.append("    flow.start(\"\")\n")
        text.append("    flow.get()\n")
        text.append(r'}')
        text.toString()
    }

    /** 有显式 async=true，或 auto 且不是纯计算的 jit */
    public static func hasAsync(plan: FlowPlan): Bool {
        for(item in plan.steps){
            if(item.async == 'true'){
                return true
            }
            if(item.async == 'auto' && item.kind != 'jit'){
                return true
            }
        }
        false
    }

    /** 没有入边的第一个步骤（起点） */
    private static func firstStep(plan: FlowPlan): String {
        let targets = HashMap<String, Bool>()
        for(edge in plan.edges){
            targets[edge.to] = true
        }
        for(item in plan.steps){
            if(!targets.contains(item.id)){
                return item.id
            }
        }
        if(plan.steps.size > 0){
            return plan.steps[0].id
        }
        ''
    }

    private static func jsonQuote(text: String): String {
        FlowPlan.jsonQuote(text)
    }
}
