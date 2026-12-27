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

class VhFlag {
    private let mutex = Mutex()
    private var value: Bool = false

    public func set(): Unit {
        synchronized(mutex) {
            value = true
        }
    }

    public func get(): Bool {
        let box = VhBoolHolder()
        synchronized(mutex) {
            box.value = value
        }
        box.value
    }
}

class VhBoolHolder {
    public var value: Bool = false
}

class VhTextHolder {
    public var value: String = ''
}

/** 隔离测试用宿主：可阻塞第一次 LLM 调用、记录 system 与调用次数 */
class VhIsolationHost <: LoomHost {
    private let mutex = Mutex()
    private var calls: Int64 = 0
    private var systemText: String = ''
    private let entered: VhFlag
    private let release: VhFlag
    private let blockFirst: Bool
    private var blocked: Bool = false
    private let nested: ?() -> Unit

    public init(entered!: VhFlag, release!: VhFlag, blockFirst!: Bool = false, nested!: ?() -> Unit = None) {
        this.entered = entered
        this.release = release
        this.blockFirst = blockFirst
        this.nested = nested
    }

    public func render(template: String, e: Event): String {
        template
    }

    public func callTool(name: String, argsJson: String): String {
        synchronized(mutex) {
            calls++
        }
        argsJson
    }

    public func callLlm(model: String, system: String, input: String): String {
        let shouldBlock = VhBoolHolder()
        synchronized(mutex) {
            calls++
            systemText = system
            if (blockFirst && !blocked) {
                blocked = true
                shouldBlock.value = true
            }
        }
        match (nested) {
            case Some(fn) => fn()
            case None => ()
        }
        if (shouldBlock.value) {
            entered.set()
            var waited: Int64 = 0
            while (!release.get() && waited < 5000) {
                sleep(Duration.millisecond * 5)
                waited += 5
            }
        }
        'out-${input}'
    }

    public func callCount(): Int64 {
        let box = VhIntHolder()
        synchronized(mutex) {
            box.value = calls
        }
        box.value
    }

    public func lastSystem(): String {
        let box = VhTextHolder()
        synchronized(mutex) {
            box.value = systemText
        }
        box.value
    }
}

class VhIntHolder {
    public var value: Int64 = 0
}

@Test
class LoomExecution_test {
    private static func start(tag: String): Event {
        StartEvent(category: 'loom', tag: tag, name: 'a1', data: 'go')
    }

    private static func twoLlmPlan(name: String, persona: String, s1: String, s2: String): FlowPlan {
        let plan = FlowPlan(name)
        plan.persona = persona
        let one = StepPlan('a1', 'llm')
        one.model = 'm'
        one.system = s1
        one.input = 'I1'
        let two = StepPlan('a2', 'llm')
        two.model = 'm'
        two.system = s2
        two.input = 'I2'
        plan.steps.add(one)
        plan.steps.add(two)
        plan.edges.add(EdgePlan('a1', 'a2'))
        plan
    }

    private static func resultData(event: Event): String {
        match (event as DataEvent) {
            case Some(item) => match (item.data as String) {
                case Some(text) => text
                case None => ''
            }
            case None => ''
        }
    }

    @TestCase
    func testConcurrentFlowsDoNotShareRunState(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        LoomCharacterScope.reset()
        LoomHostApi.unbind()
        try {
            let entered = VhFlag()
            let release = VhFlag()
            let hostA = VhIsolationHost(entered: entered, release: release, blockFirst: true)
            let hostB = VhIsolationHost(entered: VhFlag(), release: VhFlag())
            let planA = twoLlmPlan('flow-a', 'PA', 'SA1', 'SA2')
            let planB = twoLlmPlan('flow-b', 'PB', 'SB1', 'SB2')

            let err = VhTextHolder()
            let out = VhTextHolder()
            let future = spawn { =>
                try {
                    let ev = LoomRunner().run(planA, hostA, start('flow-a'))
                    out.value = resultData(ev)
                } catch (e: Exception) {
                    err.value = e.message
                }
            }

            var waited: Int64 = 0
            while (!entered.get() && waited < 3000) {
                sleep(Duration.millisecond * 5)
                waited += 5
            }
            @Expect(entered.get(), true)

            let evB = LoomRunner().run(planB, hostB, start('flow-b'))
            @Expect(resultData(evB), 'out-I2')

            release.set()
            future.get()

            @Expect(err.value, '')
            @Expect(out.value, 'out-I2')
            @Expect(hostA.callCount(), 2)
            @Expect(hostB.callCount(), 2)
            @Expect(hostA.lastSystem().contains('PA'), true)
            @Expect(hostA.lastSystem().contains('PB'), false)
            @Expect(hostB.lastSystem().contains('PB'), true)
        } finally {
            LoomMemoryPolicy.reset()
            LoomHostApi.unbind()
        }
    }

    @TestCase
    func testNestedFlowRestoresOuterContext(): Unit {
        LoomMemoryPolicy.install(LoomMemoryPolicy(enabled: false))
        LoomCharacterScope.reset()
        LoomHostApi.unbind()
        try {
            let hostB = VhIsolationHost(entered: VhFlag(), release: VhFlag())
            let planB = twoLlmPlan('inner', 'PB', 'SB1', 'SB2')
            let innerRan = VhFlag()
            let nested = { =>
                if (!innerRan.get()) {
                    innerRan.set()
                    let innerEvent = LoomRunner().run(planB, hostB, start('inner'))
                    let _ = innerEvent
                }
            }
            let hostA = VhIsolationHost(entered: VhFlag(), release: VhFlag(), nested: nested)
            let planA = twoLlmPlan('outer', 'PA', 'SA1', 'SA2')

            let err = VhTextHolder()
            let out = VhTextHolder()
            try {
                let ev = LoomRunner().run(planA, hostA, start('outer'))
                out.value = resultData(ev)
            } catch (e: Exception) {
                err.value = e.message
            }

            @Expect(err.value, '')
            @Expect(out.value, 'out-I2')
            @Expect(hostA.callCount(), 2)
            @Expect(hostB.callCount(), 2)
            @Expect(hostA.lastSystem().contains('PA'), true)
        } finally {
            LoomMemoryPolicy.reset()
            LoomHostApi.unbind()
        }
    }
}
