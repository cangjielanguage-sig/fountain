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

/** 保存总是失败的流程存储 */
class CommitFailingStore <: LoomStore {
    public func save(flow: LoomFlow): Unit {
        throw LoomException('store save down')
    }

    public func get(name: String): ?LoomFlow {
        None
    }

    public func list(offset: Int64, limit: Int64): ArrayList<LoomFlow> {
        ArrayList<LoomFlow>()
    }

    public func remove(name: String): Bool {
        true
    }
}

class CommitHost <: LoomHost {
    private let mutex = Mutex()
    public var inputs: ArrayList<String> = ArrayList<String>()

    public func render(template: String, e: Event): String {
        template
    }

    public func callTool(name: String, argsJson: String): String {
        argsJson
    }

    public func callLlm(model: String, system: String, input: String): String {
        synchronized(mutex) {
            inputs.add(input)
        }
        input
    }

    public func inputCount(): Int64 {
        let box = CommitCountBox()
        synchronized(mutex) {
            box.value = Int64(inputs.size)
        }
        box.value
    }
}

class CommitCountBox {
    public var value: Int64 = 0
}

@Test
class LoomRegistryCommit_test {
    private static func jitPlan(name: String): String {
        '{"status":"planned","name":${FlowPlan.jsonQuote(name)},"steps":[{"id":"fetch","kind":"jit","input":'
            + FlowPlan.jsonQuote('let fetch_result = "A"')
            + ',"async":"false"}],"edges":[]}'
    }

    private static func llmPlan(name: String): String {
        '{"status":"planned","name":${FlowPlan.jsonQuote(name)},"steps":[{"id":"ask","kind":"llm",'
            + '"model":"m","system":"S","input":'
            + FlowPlan.jsonQuote('{start.output}')
            + ',"async":"false"}],"edges":[]}'
    }

    @TestCase
    func testPutStoreFailureLeavesMemoryUntouched(): Unit {
        let registry = LoomRegistry(store: CommitFailingStore())
        let flow = LoomFlow('x', description: 'v1')
        var message = ''
        try {
            registry.put(flow)
        } catch (e: Exception) {
            message = e.message
        }
        @Expect(message.contains('store save down'), true)
        @Expect(registry.get('x').isNone(), true)
    }

    @TestCase
    func testGetReturnsSnapshot(): Unit {
        let registry = LoomRegistry()
        let flow = LoomFlow('x', description: 'v1')
        registry.put(flow)
        let copy = registry.get('x').getOrThrow()
        copy.description = 'hacked'
        @Expect(registry.get('x').getOrThrow().description, 'v1')
        @Expect(registry.get('x').getOrThrow().version, 1)
    }

    @TestCase
    func testUpdateIsAtomicAndBumpsVersion(): Unit {
        let registry = LoomRegistry()
        let flow = LoomFlow('u', description: 'v1')
        registry.put(flow)
        let updated = registry.update('u', { item => item.description = 'v2' }).getOrThrow()
        @Expect(updated.version, 2)
        @Expect(updated.description, 'v2')
        @Expect(registry.get('u').getOrThrow().description, 'v2')
        @Expect(registry.get('u').getOrThrow().version, 2)
        @Expect(registry.update('missing', { item => () }).isNone(), true)
    }

    @TestCase
    func testExecuteAllowsOverwriteWhenExplicit(): Unit {
        let registry = LoomRegistry()
        let service = LoomService(Planner({ _, _ => jitPlan('daily') }), registry)
        let _ = service.execute(LoomRequest('daily', '第一次'))
        let _ = service.confirmFlow('daily')
        let result = service.execute(LoomRequest('daily', '第二次'), overwrite: true)
        @Expect(result.status, 'pending')
        @Expect(registry.get('daily').getOrThrow().description, '第二次')
    }

    @TestCase
    func testConfirmRejectsClarifyingState(): Unit {
        let registry = LoomRegistry()
        let flow = LoomFlow('c', description: 'd')
        flow.mark(LoomStatus.CLARIFYING)
        registry.put(flow)
        let service = LoomService(Planner({ _, _ => '' }), registry)
        var message = ''
        try {
            let _ = service.confirmFlow('c')
        } catch (e: Exception) {
            message = e.message
        }
        @Expect(message.contains('clarifying'), true)
        @Expect(registry.get('c').getOrThrow().status, LoomStatus.CLARIFYING)
    }

    @TestCase
    func testExecuteRejectsOverwritingCompiledFlow(): Unit {
        let registry = LoomRegistry()
        let service = LoomService(Planner({ _, _ => jitPlan('daily') }), registry)
        let _ = service.execute(LoomRequest('daily', '第一次'))
        let _ = service.confirmFlow('daily')
        @Expect(service.status('daily'), LoomStatus.COMPILED)
        var message = ''
        try {
            let _ = service.execute(LoomRequest('daily', '第二次'))
        } catch (e: Exception) {
            message = e.message
        }
        @Expect(message.contains('compiled'), true)
        @Expect(registry.get('daily').getOrThrow().version, 2)
    }

    @TestCase
    func testSupervisorDetectsFlowVersionChange(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        Supervisor.reset()
        LoomServices.reset()
        LoomHostApi.unbind()
        try {
            let registry = LoomRegistry()
            let plan = llmPlan('daily')
            let service = LoomService(Planner({ _, _ => plan }), registry)
            let flow = LoomFlow('daily', description: '汇总日报')
            flow.planJson = plan
            flow.mark(LoomStatus.PENDING)
            registry.put(flow)
            let _ = service.confirmFlow('daily')

            let host = CommitHost()
            let flows = ArrayList<LoomFlow>()
            flows.add(registry.get('daily').getOrThrow())
            let supervisor = Supervisor.install(service, host, { _, _ => '{"flow":"daily"}' }, flows: flows)

            // 未经 tap 直接改库：状态仍 compiled，但版本已变；路由表停留旧版本
            let changed = registry.get('daily').getOrThrow()
            changed.description = '汇总日报 v2'
            registry.put(changed)

            let outcome = supervisor.dispatch('把今天的提交汇总一下')
            @Expect(outcome.kind, SupervisorOutcome.NO_USABLE)
            @Expect(supervisor.routes().size, 0)
            @Expect(host.inputCount(), 0)
        } finally {
            Supervisor.reset()
            LoomServices.reset()
            LoomHostApi.unbind()
            LoomMemoryPolicy.reset()
        }
    }
}
