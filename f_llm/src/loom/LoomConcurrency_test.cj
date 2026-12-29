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

class CcCountBox {
    public var value: Int64 = 0
}

class CcCountingHost <: LoomHost {
    private let mutex = Mutex()
    private let counts = HashMap<String, Int64>()
    private let explode: String

    public init(explode!: String = '') {
        this.explode = explode
    }

    public func render(template: String, e: Event): String {
        template
    }

    public func callTool(name: String, argsJson: String): String {
        synchronized(mutex) {
            counts[name] = (counts.get(name) ?? 0) + 1
        }
        if (!explode.isEmpty() && name == explode) {
            throw IllegalStateException('boom-failed')
        }
        'ok-${name}'
    }

    public func callLlm(model: String, system: String, input: String): String {
        input
    }

    public func countOf(name: String): Int64 {
        let box = CcCountBox()
        synchronized(mutex) {
            box.value = counts.get(name) ?? 0
        }
        box.value
    }
}

@Test
class LoomConcurrency_test {
    private static func start(): Event {
        StartEvent(category: 'loom', tag: 'p', name: 'a', data: 'go')
    }

    private static func diamond(): FlowPlan {
        let plan = FlowPlan('diamond-fail')
        let names = ['a', 'b', 'c', 'd']
        for (id in names) {
            let step = StepPlan(id, 'tool')
            step.tool = 'echo'
            if (id == 'b') {
                step.tool = 'boom'
            } else if (id == 'd') {
                step.tool = 'sink'
            }
            step.args = '{}'
            plan.steps.add(step)
        }
        plan.edges.add(EdgePlan('a', 'b'))
        plan.edges.add(EdgePlan('a', 'c'))
        plan.edges.add(EdgePlan('b', 'd'))
        plan.edges.add(EdgePlan('c', 'd'))
        plan
    }

    @TestCase
    func testParallelBranchFailureDoesNotHang(): Unit {
        let host = CcCountingHost(explode: 'boom')
        let plan = diamond()
        let outcome = LoomTimeout.call({ =>
            try {
                let ev = LoomRunner().run(plan, host, start(), parallel: true)
                'result:${ev.name}'
            } catch (e: Exception) {
                'error:${e.message}'
            }
        }, 1500)
        @Expect(outcome, 'error:boom-failed')
        @Expect(host.countOf('boom'), 1)
        @Expect(host.countOf('echo') >= 1, true)
        @Expect(host.countOf('sink'), 0)
    }

    @TestCase
    func testSyncBranchFailureStillRethrows(): Unit {
        let host = CcCountingHost(explode: 'boom')
        let plan = diamond()
        var message = ''
        try {
            let _ = LoomRunner().run(plan, host, start(), parallel: false)
        } catch (e: Exception) {
            message = e.message
        }
        @Expect(message, 'boom-failed')
        @Expect(host.countOf('boom'), 1)
        // 同步模式两个分支各自独立执行：a 与 c 都会调用 echo，b 失败只让汇聚点 d 跳过
        @Expect(host.countOf('echo'), 2)
        @Expect(host.countOf('sink'), 0)
    }
}
