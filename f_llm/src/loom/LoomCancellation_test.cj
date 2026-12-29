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
import std.unittest.*
import std.unittest.testmacro.*

import fountain::f_egraph.base.*

class CancelBoolBox {
    public var value: Bool = false
}

class CancelIntBox {
    public var value: Int64 = 0
}

class CancelHost <: LoomHost {
    private let mutex = Mutex()
    private var calls: Int64 = 0
    private var enteredFlag: Bool = false
    private let sleepMs: Int64

    public init(sleepMs!: Int64 = 0) {
        this.sleepMs = sleepMs
    }

    public func render(template: String, e: Event): String {
        template
    }

    public func callTool(name: String, argsJson: String): String {
        argsJson
    }

    public func callLlm(model: String, system: String, input: String): String {
        synchronized(mutex) {
            calls++
            enteredFlag = true
        }
        if (sleepMs > 0) {
            sleep(Duration.millisecond * sleepMs)
        }
        'out-${input}'
    }

    public func callCount(): Int64 {
        let box = CancelIntBox()
        synchronized(mutex) {
            box.value = calls
        }
        box.value
    }

    public func entered(): Bool {
        let box = CancelBoolBox()
        synchronized(mutex) {
            box.value = enteredFlag
        }
        box.value
    }
}

class SummaryObserver <: LoomExecutionObserver {
    private let mutex = Mutex()
    private var latestSummary: ?LoomExecutionSummary = None
    private let shouldThrow: Bool

    public init(shouldThrow!: Bool = false) {
        this.shouldThrow = shouldThrow
    }

    public func onComplete(summary: LoomExecutionSummary): Unit {
        synchronized(mutex) {
            latestSummary = Some(summary)
        }
        if (shouldThrow) {
            throw IllegalStateException('observer boom')
        }
    }

    public func latest(): ?LoomExecutionSummary {
        let box = CancelSummaryBox()
        synchronized(mutex) {
            box.value = latestSummary
        }
        box.value
    }
}

class CancelSummaryBox {
    public var value: ?LoomExecutionSummary = None
}

@Test
class LoomCancellation_test {
    private static func start(tag: String): Event {
        StartEvent(category: 'loom', tag: tag, name: 'a1', data: 'go')
    }

    private static func twoStepPlan(name: String): FlowPlan {
        let plan = FlowPlan(name)
        let one = StepPlan('a1', 'llm')
        one.model = 'm'
        one.system = 'S1'
        one.input = 'I1'
        let two = StepPlan('a2', 'llm')
        two.model = 'm'
        two.system = 'S2'
        two.input = 'I2'
        plan.steps.add(one)
        plan.steps.add(two)
        plan.edges.add(EdgePlan('a1', 'a2'))
        plan
    }

    private static func oneStepPlan(name: String): FlowPlan {
        let plan = FlowPlan(name)
        let one = StepPlan('a1', 'llm')
        one.model = 'm'
        one.system = 'S1'
        one.input = 'I1'
        plan.steps.add(one)
        plan
    }

    @TestCase
    func testExternalCancelInterruptsInFlightCall(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        LoomCharacterScope.reset()
        LoomHostApi.unbind()
        try {
            let host = CancelHost(sleepMs: 200)
            let handle = LoomRunner().runHandle(twoStepPlan('cancel-flow'), host, start('cancel-flow'))

            var waited: Int64 = 0
            while (!host.entered() && waited < 1000) {
                sleep(Duration.millisecond * 5)
                waited += 5
            }
            @Expect(host.entered(), true)
            handle.cancel()

            var message = ''
            try {
                let _ = handle.wait(timeoutMs: 3000)
            } catch (e: Exception) {
                message = e.message
            }
            @Expect(message.contains('cancelled'), true)
            @Expect(host.callCount(), 1)
            @Expect(handle.execution.snapshotTurns().size, 0)
            @Expect(handle.execution.outputOf('a1').isNone(), true)
            @Expect(handle.execution.droppedLateCount() >= 1, true)
        } finally {
            LoomMemoryPolicy.reset()
            LoomHostApi.unbind()
        }
    }

    @TestCase
    func testTimeoutReturnsBounded(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        LoomCharacterScope.reset()
        LoomHostApi.unbind()
        try {
            let host = CancelHost(sleepMs: 300)
            let before = MonoTime.now()
            var message = ''
            try {
                let _ = LoomRunner().run(twoStepPlan('timeout-flow'), host, start('timeout-flow'), timeoutMs: 60)
            } catch (e: Exception) {
                message = e.message
            }
            let elapsed = (MonoTime.now() - before).toMilliseconds()
            @Expect(message.contains('loom flow timeout'), true)
            @Expect(elapsed < 250, true)
            @Expect(host.callCount(), 1)
            sleep(Duration.millisecond * 320)
        } finally {
            LoomMemoryPolicy.reset()
            LoomHostApi.unbind()
        }
    }

    @TestCase
    func testObserverSummaryAndExceptionIsolation(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        LoomCharacterScope.reset()
        LoomHostApi.unbind()
        try {
            let successObserver = SummaryObserver()
            let host = CancelHost(sleepMs: 0)
            let _ = LoomRunner().run(oneStepPlan('obs-success'), host, start('obs-success'),
                observer: successObserver)
            let success = successObserver.latest().getOrThrow()
            @Expect(success.flowName, 'obs-success')
            @Expect(success.outcome, 'success')
            @Expect(success.llmCalls, 1)
            @Expect(success.toolCalls, 0)

            let throwing = SummaryObserver(shouldThrow: true)
            let ev = LoomRunner().run(oneStepPlan('obs-throw'), host, start('obs-throw'), observer: throwing)
            @Expect(ev.name, 'a1')

            let cancelObserver = SummaryObserver()
            let slow = CancelHost(sleepMs: 200)
            let handle = LoomRunner().runHandle(twoStepPlan('obs-cancel'), slow, start('obs-cancel'),
                observer: cancelObserver)
            var waited: Int64 = 0
            while (!slow.entered() && waited < 1000) {
                sleep(Duration.millisecond * 5)
                waited += 5
            }
            handle.cancel()
            try {
                let _ = handle.wait(timeoutMs: 3000)
            } catch (e: Exception) {
                let _ = e.message
            }
            let cancelled = cancelObserver.latest().getOrThrow()
            @Expect(cancelled.outcome, 'cancelled')
            @Expect(cancelled.droppedLate >= 1, true)
        } finally {
            LoomMemoryPolicy.reset()
            LoomHostApi.unbind()
        }
    }

    @TestCase
    func testWiringResetClearsSingletons(): Unit {
        let registry = LoomRegistry()
        let service = LoomService(Planner({ _, _ => '' }), registry)
        let host = CancelHost()
        LoomServices.install(service)
        LoomServices.installHost(host)
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        LoomCharacterScope.install(9)
        LoomHostApi.bind(host)
        LoomHostApi.installStore({ _, _, _ => '[]' })
        let _ = Supervisor.install(service, host, { _, _ => '' })
        try {
            LoomWiring.reset()
            @Expect(LoomServices.current().isNone(), true)
            @Expect(LoomServices.currentHost().isNone(), true)
            @Expect(Supervisor.current().isNone(), true)
            @Expect(LoomCharacterScope.current().isNone(), true)
            var toolMessage = ''
            try {
                LoomHostApi.callTool('echo', '{}')
            } catch (e: Exception) {
                toolMessage = e.message
            }
            @Expect(toolMessage.contains('not bound'), true)
            var storeMessage = ''
            try {
                LoomHostApi.callStore('memory', 'list', '{}')
            } catch (e: Exception) {
                storeMessage = e.message
            }
            @Expect(storeMessage.contains('not installed'), true)
        } finally {
            LoomWiring.reset()
        }
    }
}
