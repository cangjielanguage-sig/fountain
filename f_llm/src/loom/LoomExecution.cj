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
import std.time.*
import fountain::f_egraph.base.*

/** 执行级配额：默认 -1 表示不限制 */
public class LoomExecutionLimits {
    public let maxLlmCalls: Int64
    public let maxToolCalls: Int64

    public init(maxLlmCalls!: Int64 = -1, maxToolCalls!: Int64 = -1) {
        this.maxLlmCalls = maxLlmCalls
        this.maxToolCalls = maxToolCalls
    }
}

/** 一次工具调用的一次性能力：绑定执行、代次、工具名与已批准参数 */
public class LoomActionCap {
    public let executionId: Int64
    public let epoch: Int64
    public let tool: String
    public let argsJson: String
    var consumed: Bool = false

    init(executionId: Int64, epoch: Int64, tool: String, argsJson: String) {
        this.executionId = executionId
        this.epoch = epoch
        this.tool = tool
        this.argsJson = argsJson
    }
}

/** 执行结束摘要（观察者用） */
public class LoomExecutionSummary {
    public let executionId: Int64
    public let flowName: String
    public let outcome: String
    public let llmCalls: Int64
    public let toolCalls: Int64
    public let droppedLate: Int64
    public let errorMessage: String

    public init(executionId: Int64, flowName: String, outcome: String, llmCalls: Int64, toolCalls: Int64,
        droppedLate: Int64, errorMessage: String) {
        this.executionId = executionId
        this.flowName = flowName
        this.outcome = outcome
        this.llmCalls = llmCalls
        this.toolCalls = toolCalls
        this.droppedLate = droppedLate
        this.errorMessage = errorMessage
    }
}

public interface LoomExecutionObserver {
    func onComplete(summary: LoomExecutionSummary): Unit
}

/** 一次流程执行的运行态（对应 vHarness 的每 session 状态核） */
public class LoomExecution {
    public let id: Int64
    public let flowName: String
    public let host: LoomHost
    public let persona: String
    public let skills: String
    public let policy: LoomMemoryPolicy
    public let allowedTools: ?HashSet<String>
    public let limits: LoomExecutionLimits
    public let observer: ?LoomExecutionObserver

    private let mutex = Mutex()
    private var epochValue: Int64 = 0
    private var cancelled: Bool = false
    private let outputs = HashMap<String, String>()
    private var turns = ArrayList<LlmTurn>()
    private var logActive: Bool = false
    private let blocked = HashMap<String, Int64>()
    private let stepStates = HashMap<String, String>()
    private var failure: ?Exception = None
    private var llmCalls: Int64 = 0
    private var toolCalls: Int64 = 0
    private var droppedLate: Int64 = 0
    private let endLatch = LoomEndLatch()

    public init(id: Int64, flowName: String, host: LoomHost, persona!: String = '', skills!: String = '',
        policy!: LoomMemoryPolicy = LoomMemoryPolicy(), allowedTools!: ?HashSet<String> = None,
        limits!: ?LoomExecutionLimits = None, observer!: ?LoomExecutionObserver = None) {
        this.id = id
        this.flowName = flowName
        this.host = host
        this.persona = persona
        this.skills = skills
        this.policy = policy
        this.allowedTools = allowedTools
        this.limits = limits ?? LoomExecutionLimits()
        this.observer = observer
    }

    // ---- 代次与取消 ----

    public func epoch(): Int64 {
        let box = ExecIntBox()
        synchronized(mutex) {
            box.value = epochValue
        }
        box.value
    }

    public func isCancelled(): Bool {
        let box = ExecBoolBox()
        synchronized(mutex) {
            box.value = cancelled
        }
        box.value
    }

    public func cancel(): Unit {
        synchronized(mutex) {
            cancelled = true
            epochValue++
        }
    }

    // ---- 输出表（原先的 LoomHostApi.values） ----

    public func recordOutput(name: String, text: String): Unit {
        synchronized(mutex) {
            if (!cancelled) {
                outputs[name] = text
            }
        }
    }

    public func outputOf(name: String): ?String {
        let box = ExecOptTextBox()
        synchronized(mutex) {
            box.value = outputs.get(name)
        }
        box.value
    }

    public func snapshotOutputs(): HashMap<String, String> {
        let box = ExecValuesBox()
        synchronized(mutex) {
            let copy = HashMap<String, String>()
            for ((key, value) in outputs) {
                copy[key] = value
            }
            box.value = copy
        }
        box.value
    }

    // ---- 对话上下文（原先的 LoomContextLog） ----

    public func beginLog(): Unit {
        synchronized(mutex) {
            turns = ArrayList<LlmTurn>()
            logActive = true
        }
    }

    public func recordTurn(turn: LlmTurn): Unit {
        synchronized(mutex) {
            if (!logActive) {
                return
            }
            if (Int64(turns.size) >= LoomContextLog.MAX_TURNS) {
                let start = turns.size - (LoomContextLog.MAX_TURNS - 1)
                turns = turns[start..]
            }
            turns.add(turn)
        }
    }

    public func snapshotTurns(): ArrayList<LlmTurn> {
        let box = ExecTurnsBox()
        synchronized(mutex) {
            box.value = turns.clone()
        }
        box.value
    }

    public func closeLog(): Unit {
        synchronized(mutex) {
            turns = ArrayList<LlmTurn>()
            logActive = false
        }
    }

    public func isLogActive(): Bool {
        let box = ExecBoolBox()
        synchronized(mutex) {
            box.value = logActive
        }
        box.value
    }

    // ---- 工具白名单、能力与配额 ----

    public func isToolAllowed(name: String): Bool {
        match (allowedTools) {
            case Some(allowed) => allowed.contains(name)
            case None => true
        }
    }

    public func authorizeTool(name: String, argsJson: String): LoomActionCap {
        let box = ExecCapBox()
        synchronized(mutex) {
            if (cancelled) {
                throw LoomException('loom execution cancelled')
            }
            match (allowedTools) {
                case Some(allowed) =>
                    if (!allowed.contains(name)) {
                        throw LoomException(
                            'tool ${name} is not allowed in flow ${flowName} (outside flow whitelist)')
                    }
                case None => ()
            }
            if (limits.maxToolCalls >= 0 && toolCalls >= limits.maxToolCalls) {
                throw LoomException('loom tool quota exceeded: ${limits.maxToolCalls} (flow ${flowName})')
            }
            toolCalls++
            box.value = Some(LoomActionCap(id, epochValue, name, argsJson))
        }
        box.value.getOrThrow()
    }

    /** 消费一次性能力：绑定执行、代次、工具名与参数字节，只能消费一次 */
    public func claimTool(cap: LoomActionCap, name: String, argsJson: String): Unit {
        synchronized(mutex) {
            if (cap.executionId != id || cap.consumed || cap.epoch != epochValue || cancelled
                || cap.tool != name || cap.argsJson != argsJson) {
                throw LoomException('invalid or expired loom tool capability: ${name}')
            }
            cap.consumed = true
        }
    }

    public func checkAndCountLlm(): Unit {
        synchronized(mutex) {
            if (cancelled) {
                throw LoomException('loom execution cancelled')
            }
            if (limits.maxLlmCalls >= 0 && llmCalls >= limits.maxLlmCalls) {
                throw LoomException('loom llm quota exceeded: ${limits.maxLlmCalls} (flow ${flowName})')
            }
            llmCalls++
        }
    }

    public func llmCallCount(): Int64 {
        let box = ExecIntBox()
        synchronized(mutex) {
            box.value = llmCalls
        }
        box.value
    }

    public func toolCallCount(): Int64 {
        let box = ExecIntBox()
        synchronized(mutex) {
            box.value = toolCalls
        }
        box.value
    }

    public func noteDroppedLate(): Unit {
        synchronized(mutex) {
            droppedLate++
        }
    }

    public func droppedLateCount(): Int64 {
        let box = ExecIntBox()
        synchronized(mutex) {
            box.value = droppedLate
        }
        box.value
    }

    // ---- 步骤状态 / 墓碑传播 / 首个失败 ----

    public func markBlocked(stepId: String): Unit {
        synchronized(mutex) {
            blocked[stepId] = (blocked.get(stepId) ?? 0) + 1
        }
    }

    public func isBlocked(stepId: String): Bool {
        let box = ExecBoolBox()
        synchronized(mutex) {
            box.value = (blocked.get(stepId) ?? 0) > 0
        }
        box.value
    }

    public func markStep(stepId: String, state: String): Unit {
        synchronized(mutex) {
            stepStates[stepId] = state
        }
    }

    public func stepState(stepId: String): String {
        let box = ExecTextBox()
        synchronized(mutex) {
            box.value = stepStates.get(stepId) ?? ''
        }
        box.value
    }

    public func recordFailure(error: Exception): Unit {
        synchronized(mutex) {
            match (failure) {
                case None => failure = Some(error)
                case Some(_) => ()
            }
        }
    }

    public func firstError(): ?Exception {
        let box = ExecErrorBox()
        synchronized(mutex) {
            box.value = failure
        }
        box.value
    }

    public func outcome(): String {
        let box = ExecTextBox()
        synchronized(mutex) {
            if (cancelled) {
                box.value = 'cancelled'
            } else {
                match (failure) {
                    case Some(_) => box.value = 'failed'
                    case None => box.value = 'success'
                }
            }
        }
        box.value
    }

    public func summary(): LoomExecutionSummary {
        let box = ExecSummaryBox()
        synchronized(mutex) {
            let outcomeText = if (cancelled) {
                'cancelled'
            } else if (failure.isSome()) {
                'failed'
            } else {
                'success'
            }
            let errorText = match (failure) {
                case Some(error) => error.message
                case None => ''
            }
            box.value = LoomExecutionSummary(id, flowName, outcomeText, llmCalls, toolCalls, droppedLate, errorText)
        }
        box.value
    }

    /** 标记流程已走到终点（sink 发出 End 或墓碑传播结束），唤醒 runAsync 等待 */
    func markEnded(): Unit {
        endLatch.mark()
    }

    /** 等待本次流程结束（替代 AsyncDispatcher 的全局 get 等待，避免跨流程串扰） */
    func waitEnded(): Unit {
        endLatch.wait()
    }
}

/** 每执行独立的结束闸门：条件变量只服务本执行，不受进程级其他 AsyncFlow 通知影响 */
class LoomEndLatch {
    private let mutex = Mutex()
    private let condition: Condition
    private var ended: Bool = false

    init() {
        this.condition = synchronized(mutex) {
            mutex.condition()
        }
    }

    func mark(): Unit {
        synchronized(mutex) {
            ended = true
            condition.notifyAll()
        }
    }

    func wait(): Unit {
        synchronized(mutex) {
            while (!ended) {
                condition.wait()
            }
        }
    }
}

class ExecIntBox {
    public var value: Int64 = 0
}

class ExecBoolBox {
    public var value: Bool = false
}

class ExecTextBox {
    public var value: String = ''
}

class ExecOptTextBox {
    public var value: ?String = None
}

class ExecValuesBox {
    public var value: HashMap<String, String> = HashMap<String, String>()
}

class ExecTurnsBox {
    public var value: ArrayList<LlmTurn> = ArrayList<LlmTurn>()
}

class ExecCapBox {
    public var value: ?LoomActionCap = None
}

class ExecErrorBox {
    public var value: ?Exception = None
}

class ExecSummaryBox {
    public var value: LoomExecutionSummary = LoomExecutionSummary(0, '', 'success', 0, 0, 0, '')
}

class LoomFrame {
    let execution: LoomExecution
    let birthEpoch: Int64

    init(execution: LoomExecution, birthEpoch: Int64) {
        this.execution = execution
        this.birthEpoch = birthEpoch
    }
}

/** 每线程执行帧栈：支持并发流程与流程内嵌套执行 */
public class LoomExecutionContext {
    private static let local = ThreadLocal<ArrayList<LoomFrame>>()
    private static let idMutex = Mutex()
    private static var nextExecutionId: Int64 = 0

    private init() {
    }

    static func allocateId(): Int64 {
        let box = ExecIntBox()
        synchronized(idMutex) {
            nextExecutionId++
            box.value = nextExecutionId
        }
        box.value
    }

    public static func enter(execution: LoomExecution, birthEpoch!: Int64 = 0): Unit {
        let stack = match (local.get()) {
            case Some(value) => value
            case None =>
                let created = ArrayList<LoomFrame>()
                created
        }
        stack.add(LoomFrame(execution, birthEpoch))
        local.set(Some(stack))
    }

    public static func exit(): Unit {
        match (local.get()) {
            case Some(stack) =>
                if (!stack.isEmpty()) {
                    stack.remove(at: stack.size - 1)
                }
                if (stack.isEmpty()) {
                    local.set(None)
                } else {
                    local.set(Some(stack))
                }
            case None => ()
        }
    }

    static func currentFrame(): ?LoomFrame {
        match (local.get()) {
            case Some(stack) =>
                if (stack.isEmpty()) {
                    None
                } else {
                    Some(stack[stack.size - 1])
                }
            case None => None
        }
    }

    public static func currentExecution(): ?LoomExecution {
        match (currentFrame()) {
            case Some(frame) => Some(frame.execution)
            case None => None
        }
    }

    public static func currentEpoch(): ?Int64 {
        match (currentFrame()) {
            case Some(frame) => Some(frame.birthEpoch)
            case None => None
        }
    }
}

/** 异步流程句柄：支持外部取消与限时等待（vharness 变更的过渡占位） */
public class LoomExecutionHandle {
    public let execution: LoomExecution
    private let mutex = Mutex()
    private let condition: Condition
    private var done: Bool = false
    private var finalEvent: ?Event = None
    private var finalError: ?Exception = None

    init(execution: LoomExecution) {
        this.execution = execution
        this.condition = synchronized(mutex) {
            mutex.condition()
        }
    }

    public func cancel(): Unit {
        execution.cancel()
    }

    public func isDone(): Bool {
        let box = ExecBoolBox()
        synchronized(mutex) {
            box.value = done
        }
        box.value
    }

    public func wait(timeoutMs!: Int64 = -1): ?Event {
        let start = MonoTime.now()
        while (true) {
            let box = ExecBoolBox()
            let expired = ExecBoolBox()
            synchronized(mutex) {
                if (!done) {
                    if (timeoutMs >= 0) {
                        let elapsedMs = (MonoTime.now() - start).toMilliseconds()
                        let remaining = timeoutMs - elapsedMs
                        if (remaining <= 0) {
                            expired.value = true
                        } else {
                            condition.wait(timeout: Duration.millisecond * remaining)
                        }
                    } else {
                        condition.wait()
                    }
                }
                box.value = done
            }
            if (box.value) {
                break
            }
            if (expired.value) {
                return None
            }
        }
        let result = ExecEventResultBox()
        let error = ExecErrorBox()
        synchronized(mutex) {
            result.value = finalEvent
            error.value = finalError
        }
        match (error.value) {
            case Some(caught) => throw caught
            case None => ()
        }
        result.value
    }

    func complete(event: ?Event, error: ?Exception): Unit {
        synchronized(mutex) {
            done = true
            finalEvent = event
            finalError = error
            condition.notifyAll()
        }
    }
}

class ExecEventResultBox {
    public var value: ?Event = None
}
