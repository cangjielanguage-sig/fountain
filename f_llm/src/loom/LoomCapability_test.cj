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
import std.unittest.*
import std.unittest.testmacro.*

import fountain::f_egraph.base.*

class CapCountBox {
    public var value: Int64 = 0
}

class CapHost <: LoomHost {
    private let mutex = Mutex()
    private var calls: Int64 = 0
    private var llmCalls: Int64 = 0
    private var names: ArrayList<String> = ArrayList<String>()

    public func render(template: String, e: Event): String {
        template
    }

    public func callTool(name: String, argsJson: String): String {
        synchronized(mutex) {
            calls++
            names.add(name)
        }
        argsJson
    }

    public func callLlm(model: String, system: String, input: String): String {
        synchronized(mutex) {
            llmCalls++
        }
        input
    }

    public func callCount(): Int64 {
        let box = CapCountBox()
        synchronized(mutex) {
            box.value = calls
        }
        box.value
    }

    public func llmCount(): Int64 {
        let box = CapCountBox()
        synchronized(mutex) {
            box.value = llmCalls
        }
        box.value
    }
}

@Test
class LoomCapability_test {
    private func service(registry: LoomRegistry): LoomService {
        LoomService(Planner({ _, _ => '' }), registry)
    }

    private static func toolPlan(name: String, stepId: String, tool: String): String {
        '{"status":"planned","name":${FlowPlan.jsonQuote(name)},"steps":['
            + '{"id":${FlowPlan.jsonQuote(stepId)},"kind":"tool","tool":${FlowPlan.jsonQuote(tool)}}],'
            + '"edges":[]}'
    }

    private static func jitToolPlan(name: String, tool: String): String {
        '{"status":"planned","name":${FlowPlan.jsonQuote(name)},"steps":['
            + '{"id":"s","kind":"jit","input":'
            + FlowPlan.jsonQuote('let s_result = loomCallTool(${FlowPlan.jsonQuote(tool)}, "{}")')
            + ',"async":"false"}],"edges":[]}'
    }

    private static func putFlow(registry: LoomRegistry, name: String, planJson: String, tools: String): Unit {
        let flow = LoomFlow(name, description: 'capability')
        flow.planJson = planJson
        flow.tools = tools
        flow.mark(LoomStatus.PENDING)
        registry.put(flow)
    }

    private static func start(tag: String): Event {
        StartEvent(category: 'loom', tag: tag, name: 'start', data: 'go')
    }

    @TestCase
    func testConfirmRejectsToolOutsideWhitelist(): Unit {
        let registry = LoomRegistry()
        putFlow(registry, 'w', toolPlan('w', 'cmd', 'command'), 'webSearch')
        var message = ''
        try {
            let _ = service(registry).confirmFlow('w')
        } catch (e: Exception) {
            message = e.message
        }
        @Expect(message.contains('cmd'), true)
        @Expect(message.contains('command'), true)
    }

    @TestCase
    func testConfirmAllowsWhitelistedTool(): Unit {
        let registry = LoomRegistry()
        putFlow(registry, 'w2', toolPlan('w2', 'echo', 'echo'), 'echo')
        let result = service(registry).confirmFlow('w2')
        @Expect(result.status, 'compiled')
    }

    @TestCase
    func testRuntimeWhitelistRejectsDynamicToolCall(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        try {
            let registry = LoomRegistry()
            putFlow(registry, 'jitw', jitToolPlan('jitw', 'command'), 'webSearch')
            let svc = service(registry)
            let _ = svc.confirmFlow('jitw')
            let host = CapHost()
            var message = ''
            try {
                let _ = svc.executeNow('jitw', host, start('jitw'))
            } catch (e: Exception) {
                message = e.message
            }
            @Expect(message.contains('command'), true)
            @Expect(message.contains('not allowed') || message.contains('whitelist'), true)
            @Expect(host.callCount(), 0)
        } finally {
            LoomMemoryPolicy.reset()
        }
    }

    @TestCase
    func testEmptyWhitelistKeepsLegacyToolExecution(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        try {
            let registry = LoomRegistry()
            putFlow(registry, 'legacy', toolPlan('legacy', 'echo', 'echo'), '')
            let svc = service(registry)
            let _ = svc.confirmFlow('legacy')
            let host = CapHost()
            let _ = svc.executeNow('legacy', host, start('legacy'))
            @Expect(host.callCount(), 1)
        } finally {
            LoomMemoryPolicy.reset()
        }
    }

    @TestCase
    func testToolCapabilityIsSingleUse(): Unit {
        let host = CapHost()
        let execution = LoomExecution(1, 'cap-flow', host)
        let cap = execution.authorizeTool('echo', '{}')
        execution.claimTool(cap, 'echo', '{}')
        var message = ''
        try {
            execution.claimTool(cap, 'echo', '{}')
        } catch (e: Exception) {
            message = e.message
        }
        @Expect(message.contains('capability'), true)
    }

    @TestCase
    func testCapabilityInvalidAfterCancelOrArgChange(): Unit {
        let host = CapHost()
        let execution = LoomExecution(2, 'cap-cancel', host)
        let cap = execution.authorizeTool('echo', '{"a":1}')
        execution.cancel()
        var cancelledMsg = ''
        try {
            execution.claimTool(cap, 'echo', '{"a":1}')
        } catch (e: Exception) {
            cancelledMsg = e.message
        }
        @Expect(cancelledMsg.contains('capability'), true)

        let second = LoomExecution(3, 'cap-args', host)
        let cap2 = second.authorizeTool('echo', '{"a":1}')
        var argMsg = ''
        try {
            second.claimTool(cap2, 'echo', '{"a":2}')
        } catch (e: Exception) {
            argMsg = e.message
        }
        @Expect(argMsg.contains('capability'), true)
    }

    @TestCase
    func testToolQuotaRejectsSecondCall(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        try {
            let plan = FlowPlan('quota-tool')
            let one = StepPlan('a', 'tool')
            one.tool = 'echo'
            let two = StepPlan('b', 'tool')
            two.tool = 'echo'
            plan.steps.add(one)
            plan.steps.add(two)
            plan.edges.add(EdgePlan('a', 'b'))
            let host = CapHost()
            var message = ''
            try {
                let _ = LoomRunner().run(plan, host, start('quota-tool'), limits: LoomExecutionLimits(maxToolCalls: 1))
            } catch (e: Exception) {
                message = e.message
            }
            @Expect(message.contains('quota'), true)
            @Expect(host.callCount(), 1)
        } finally {
            LoomMemoryPolicy.reset()
        }
    }

    @TestCase
    func testLlmQuotaRejectsSecondCall(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        try {
            let plan = FlowPlan('quota-llm')
            let one = StepPlan('a1', 'llm')
            one.model = 'm'
            one.system = 's'
            one.input = 'i1'
            let two = StepPlan('a2', 'llm')
            two.model = 'm'
            two.system = 's'
            two.input = 'i2'
            plan.steps.add(one)
            plan.steps.add(two)
            plan.edges.add(EdgePlan('a1', 'a2'))
            let host = CapHost()
            var message = ''
            try {
                let _ = LoomRunner().run(plan, host, start('quota-llm'), limits: LoomExecutionLimits(maxLlmCalls: 1))
            } catch (e: Exception) {
                message = e.message
            }
            @Expect(message.contains('quota'), true)
            @Expect(host.llmCount(), 1)
        } finally {
            LoomMemoryPolicy.reset()
        }
    }
}
