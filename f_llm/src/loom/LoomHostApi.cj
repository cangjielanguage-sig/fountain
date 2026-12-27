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
import fountain::f_egraph.base.*

/**
 * 生成源码调用的静态宿主入口。
 *
 * 为什么不用 `host` 参数：JIT 编译的步骤闭包形参越少越好，`host` 作为接口参数
 * 需要额外注册；这里的静态入口在编译前绑定一次，生成的代码只依赖类名。
 *
 * 约束：**单线程使用**。执行前 `bind`，执行完 `unbind`；并发流程需各自持有独立进程
 * 或改为显式传参（当前 loom 的执行模型是单流程串行）。
 */
/** `synchronized` 的块是 Unit 语义，返回值用持有者带出 */
class TextBox {
    public var value: String = ''
}

class GatewayBox {
    public var value: ?(String, String, String) -> String = None
}

class HostBox {
    public var value: ?LoomHost = None
}

/** 渲染用的快照：锁内拷贝、锁外替换 */
class ValuesBox {
    public var value: HashMap<String, String> = HashMap<String, String>()
}

public class LoomHostApi {
    private static let mutex = Mutex()
    private static var current: ?LoomHost = None
    /** 已执行步骤的输出：`{id.output}` 模板从这里取值 */
    private static var values = HashMap<String, String>()

    private init() {
    }

    public static func bind(host: LoomHost): Unit {
        synchronized(mutex) {
            current = Some(host)
            values = HashMap<String, String>()
        }
    }

    public static func unbind(): Unit {
        synchronized(mutex) {
            current = None
            values = HashMap<String, String>()
        }
    }

    /**
     * 模板替换：`{stepId.output}` 换成该步骤已产出的数据，`{start.output}` 换成进入本步骤的事件数据。
     *
     * 未命中的占位符原样保留——让模型/开发者看到「这里没取到值」，比静默替换成空串好排错。
     */
    public static func render(template: String, e: Event): String {
        // 事件本身的数据：定时任务/外部触发时由 `StartEvent.data` 携带
        let fromEvent = match (e as DataEvent) {
            case Some(event) => textOf(event.data)
            case None => ''
        }
        // 只在锁内拷贝快照，替换放到锁外：渲染是纯字符串工作，不该占着全局锁
        let box = ValuesBox()
        match (LoomExecutionContext.currentExecution()) {
            case Some(execution) => box.value = execution.snapshotOutputs()
            case None =>
                synchronized(mutex) {
                    let copy = HashMap<String, String>()
                    for ((name, value) in values) {
                        copy[name] = value
                    }
                    box.value = copy
                }
        }
        let snapshot = box.value
        // 单遍扫描：原来每个已产出步骤都要全串 replace 一次，步数一多就是 O(步数 × 模板长度)
        let out = StringBuilder()
        var index = 0
        let size = template.size
        while (index < size) {
            // 找下一个 '{'
            var open = index
            while (open < size && template[open] != 123u8) {
                open++
            }
            if (open >= size) {
                out.append(template[index..])
                break
            }
            if (open > index) {
                out.append(template[index..open])
            }
            // 找配对的 '}'
            var close = open + 1
            while (close < size && template[close] != 125u8) {
                close++
            }
            if (close >= size) {
                out.append(template[open..])
                break
            }
            let token = template[open + 1..close]
            var handled = false
            if (token == 'start.output') {
                // 与原 replace 一致：事件没有数据时保持占位符原样
                if (!fromEvent.isEmpty()) {
                    out.append(fromEvent)
                    handled = true
                }
            } else if (token.size > 7 && token[token.size - 7..] == '.output') {
                let name = token[..token.size - 7]
                // 名字里不能再有花括号/引号，否则说明这个 `{` 只是 JSON 之类的外层括号
                if (!name.contains('{') && !name.contains('}') && !name.contains('"')) {
                    match (snapshot.get(name)) {
                        // 命中就替换（值可能是空串，与原 replace 行为一致）
                        case Some(value) =>
                            out.append(value)
                            handled = true
                        case None => ()
                    }
                }
            }
            if (handled) {
                index = close + 1
            } else {
                // 不是占位符：只吐这个 `{`，让后面的 `{` 还有机会被识别（JSON 里再嵌模板）
                out.append(template[open..open + 1])
                index = open + 1
            }
        }
        out.toString()
    }

    private static func currentHost(): ?LoomHost {
        let box = HostBox()
        synchronized(mutex) {
            box.value = current
        }
        box.value
    }

    private static func composeSystem(persona: String, skills: String, system: String): String {
        var prefix = persona
        if (!skills.isEmpty()) {
            prefix = if (prefix.isEmpty()) {
                '可用技能：\n${skills}'
            } else {
                '${prefix}\n\n可用技能：\n${skills}'
            }
        }
        if (prefix.isEmpty()) {
            system
        } else if (system.isEmpty()) {
            prefix
        } else {
            '${prefix}\n${system}'
        }
    }

    public static func callTool(name: String, argsJson: String): String {
        match (LoomExecutionContext.currentExecution()) {
            case Some(execution) =>
                try {
                    let cap = execution.authorizeTool(name, argsJson)
                    execution.claimTool(cap, name, argsJson)
                    return execution.host.callTool(name, argsJson)
                } catch (e: Exception) {
                    // JIT 会把跨边界异常包装成通用错误；先在执行上下文记下原始异常，失败信息才不丢
                    if (!execution.isCancelled()) {
                        execution.recordFailure(e)
                    }
                    throw e
                }
            case None => ()
        }
        match (currentHost()) {
            case Some(host) => host.callTool(name, argsJson)
            case None => throw LoomException('loom host is not bound, cannot call tool: ${name}')
        }
    }

    /** 存储网关：由装配方注入（记忆/知识/经验的读写都走它） */
    private static var storeGateway: ?(String, String, String) -> String = None

    public static func installStore(gateway: (String, String, String) -> String): Unit {
        synchronized(mutex) {
            storeGateway = Some(gateway)
        }
    }

    public static func resetStore(): Unit {
        synchronized(mutex) {
            storeGateway = None
        }
    }

    /** `kind` ∈ memory|knowledge|skill|experience，`op` 由网关解释，`payload` 为 JSON */
    public static func callStore(kind: String, op: String, payload: String): String {
        let box = GatewayBox()
        synchronized(mutex) {
            box.value = storeGateway
        }
        match (box.value) {
            case Some(fn) => fn(kind, op, payload)
            case None => throw LoomException('loom store gateway is not installed: ${kind}.${op}')
        }
    }

    public static func callLlm(model: String, system: String, input: String): String {
        match (LoomExecutionContext.currentFrame()) {
            case Some(frame) =>
                let execution = frame.execution
                try {
                    execution.checkAndCountLlm()
                } catch (e: Exception) {
                    if (!execution.isCancelled()) {
                        execution.recordFailure(e)
                    }
                    throw e
                }
                // 计划指定的人格/提示词与技能：拼在 system 前面，空则不影响
                let fullSystem = composeSystem(execution.persona, execution.skills, system)
                var output = ''
                try {
                    output = execution.host.callLlm(model, fullSystem, input)
                } catch (e: Exception) {
                    // JIT 会把跨边界异常包装成通用错误；先记原始异常以免失败原因被覆盖
                    if (!execution.isCancelled()) {
                        execution.recordFailure(e)
                    }
                    throw e
                }
                if (execution.isCancelled() || execution.epoch() != frame.birthEpoch) {
                    execution.noteDroppedLate()
                    throw LoomException('loom execution cancelled')
                }
                // 临时上下文：记步骤自身的 system（人格与技能是执行期注入，不当成对话事实）
                execution.recordTurn(LlmTurn(model, system, input, output))
                return output
            case None => ()
        }
        // legacy 路径：流程执行外直接调用（测试/脚本）
        let persona = currentPersonaText()
        let skills = currentSkillsText()
        let fullSystem = composeSystem(persona, skills, system)
        match (currentHost()) {
            case Some(host) =>
                let output = host.callLlm(model, fullSystem, input)
                LoomContextLog.record(LlmTurn(model, system, input, output))
                output
            case None => throw LoomException('loom host is not bound, cannot call llm: ${model}')
        }
    }

    /** 本次流程生效的人格/提示词文本（已解析） */
    private static var personaText: String = ''

    public static func setPersona(text: String): Unit {
        synchronized(mutex) {
            personaText = text
        }
    }

    public static func clearPersona(): Unit {
        synchronized(mutex) {
            personaText = ''
        }
    }

    public static func currentPersonaText(): String {
        let box = TextBox()
        synchronized(mutex) {
            box.value = personaText
        }
        box.value
    }

    /** 本次流程加载的技能正文（`标题：正文` 逐行拼接） */
    private static var skillText: String = ''

    public static func setSkills(text: String): Unit {
        synchronized(mutex) {
            skillText = text
        }
    }

    public static func clearSkills(): Unit {
        synchronized(mutex) {
            skillText = ''
        }
    }

    public static func currentSkillsText(): String {
        let box = TextBox()
        synchronized(mutex) {
            box.value = skillText
        }
        box.value
    }

    /**
     * 生成事件：f_jit 不支持命名实参，所以由宿主代建 `TaskEvent`。
     *
     * 同时把输出记进 `values`，供后续步骤的 `{id.output}` 模板取值。
     */
    public static func taskEvent(e: Event, name: String, data: Any): Event {
        let text = textOf(data)
        match (LoomExecutionContext.currentFrame()) {
            case Some(frame) =>
                if (!frame.execution.isCancelled() && frame.execution.epoch() == frame.birthEpoch) {
                    frame.execution.recordOutput(name, text)
                }
            case None =>
                synchronized(mutex) {
                    values[name] = text
                }
        }
        TaskEvent(category: e.category, tag: e.tag, name: name, data: data)
    }

    /** 供测试/诊断：某步骤当前记录的输出 */
    public static func valueOf(name: String): String {
        match (LoomExecutionContext.currentExecution()) {
            case Some(execution) => return execution.outputOf(name) ?? ''
            case None => ()
        }
        let box = TextBox()
        synchronized(mutex) {
            box.value = values.get(name) ?? ''
        }
        box.value
    }

    private static func textOf(data: Any): String {
        match (data as String) {
            case Some(text) => text
            case None => match (data as Int64) {
                case Some(number) => number.toString()
                case None => ''
            }
        }
    }
}
