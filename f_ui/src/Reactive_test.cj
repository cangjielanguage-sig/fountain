/*
Copyright (c) 2027 WuJingrun（吴京润）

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
package fountain::f_ui

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_ui.reactive.*

class TestObserver <: Observer {
    let id: Int64 = allocateObserverId()
    var count: Int64 = 0

    public func observerId(): Int64 {
        this.id
    }

    public func markDirty(): Unit {
        this.count += 1
    }
}

func expectReactiveError(action: () -> Unit): Unit {
    var caught = false
    try {
        action()
    } catch (e: ReactiveException) {
        caught = true
    }
    @Assert(caught)
}

@Test
public class ReactiveTest {
    @TestCase
    public func signalReadWriteVersion(): Unit {
        let s = Signal<Int64>(1)
        let obs = TestObserver()
        s.addObserver(obs)
        @Assert(s.value == 1 && s.version == 0)
        s.value = 2
        @Assert(s.value == 2 && s.version == 1 && obs.count == 1)
        // 相等值不通知不递增
        s.value = 2
        @Assert(s.version == 1 && obs.count == 1)
        // 只读接口读取
        let r: Readable<Int64> = s
        @Assert(r.get() == 2)
        @Assert(s.observerCount() == 1)
        s.removeObserver(obs)
        @Assert(s.observerCount() == 0)
    }

    @TestCase
    public func equalityPoliciesAndModify(): Unit {
        let mod10 = Signal<Int64>(1, compare: Some({ a: Int64, b: Int64 => (a % 10) == (b % 10) }))
        let obs = TestObserver()
        mod10.addObserver(obs)
        mod10.value = 11
        @Assert(obs.count == 0 && mod10.version == 0)
        mod10.value = 12
        @Assert(obs.count == 1 && mod10.version == 1)

        let never = neverEqualSignal<Int64>(5)
        let obs2 = TestObserver()
        never.addObserver(obs2)
        never.value = 5
        @Assert(never.version == 1 && obs2.count == 1)

        let s = Signal<Int64>(5)
        let obs3 = TestObserver()
        s.addObserver(obs3)
        s.modify({ _: Int64 => () })
        @Assert(s.version == 1 && obs3.count == 1)
        var caught = false
        try {
            s.modify({ _: Int64 => throw Exception("boom") })
        } catch (e: Exception) {
            caught = true
        }
        @Assert(caught && s.version == 1 && obs3.count == 1)
    }

    @TestCase
    public func computedLazyGlitchFreeDynamic(): Unit {
        let a = Signal<Int64>(1)
        let b = Signal<Int64>(2)
        let calls = [0]
        let sum = Computed<Int64>({ =>
            calls[0] += 1
            a.value + b.value
        })
        @Assert(calls[0] == 0)
        a.value = 3
        b.value = 4
        @Assert(calls[0] == 0)
        @Assert(sum.value == 7)
        @Assert(calls[0] == 1)
        @Assert(sum.value == 7 && calls[0] == 1)

        // 动态依赖：条件切换后旧依赖不再触发
        let flag = Signal<Bool>(true)
        let x = Signal<Int64>(1)
        let y = Signal<Int64>(100)
        let dynCalls = [0]
        let picked = Computed<Int64>({ =>
            dynCalls[0] += 1
            if (flag.value) { x.value } else { y.value }
        })
        @Assert(picked.value == 1)
        flag.value = false
        @Assert(picked.value == 100)
        let afterSwitch = dynCalls[0]
        x.value = 2
        @Assert(picked.value == 100)
        @Assert(dynCalls[0] == afterSwitch)
        y.value = 200
        @Assert(picked.value == 200)
        @Assert(dynCalls[0] == afterSwitch + 1)
    }

    @TestCase
    public func batchUntrackedAndExceptions(): Unit {
        let a = Signal<Int64>(0)
        let b = Signal<Int64>(0)
        let obs = TestObserver()
        a.addObserver(obs)
        let effectRuns = [0]
        let e = Effect({ =>
            effectRuns[0] += 1
            let _ = a.value + b.value
        })
        flushEffects()
        @Assert(effectRuns[0] == 1)
        batch({ =>
            a.value = 1
            a.value = 2
            batch({ =>
                a.value = 3
                b.value = 4
            })
        })
        @Assert(obs.count == 1)
        flushEffects()
        @Assert(effectRuns[0] == 2)
        e.dispose()

        // batch 内异常后仍能正常通知
        var caught = false
        try {
            batch({ =>
                a.value = 5
                throw Exception("fail")
            })
        } catch (ex: Exception) {
            caught = true
        }
        @Assert(caught)
        @Assert(obs.count == 2)
        a.value = 6
        @Assert(obs.count == 3)

        // untracked 不建立依赖
        let hidden = Signal<Int64>(1)
        let visible = Signal<Int64>(1)
        let c = Computed<Int64>({ =>
            let h = untracked({ => hidden.value })
            visible.value + h
        })
        @Assert(c.value == 2)
        hidden.value = 10
        @Assert(c.value == 2)
        visible.value = 2
        @Assert(c.value == 12)
    }

    @TestCase
    public func effectCoalescingReentryAndLimit(): Unit {
        let s = Signal<Int64>(0)
        let seen = [0]
        let eff = Effect({ =>
            let _ = s.value
            seen[0] += 1
        })
        flushEffects()
        @Assert(seen[0] == 1)
        batch({ =>
            s.value = 1
            s.value = 2
        })
        flushEffects()
        @Assert(seen[0] == 2)
        eff.dispose()

        // 自触发再执行一次
        let t = Signal<Int64>(0)
        let runs = [0]
        let e2 = Effect({ =>
            if (t.value < 2) {
                runs[0] += 1
                t.value = t.value + 1
            }
        })
        flushEffects()
        @Assert(runs[0] == 2 && t.value == 2)
        e2.dispose()

        // 重入超限
        let u = Signal<Int64>(0)
        let e3 = Effect({ =>
            u.value = u.value + 1
        }, maxReentry: 5)
        expectReactiveError({ => flushEffects() })
        e3.dispose()
    }

    @TestCase
    public func scopeDisposeAndChildren(): Unit {
        let s = Signal<Int64>(0)
        let runs = [0]
        let scope = Scope()
        let child = scope.child()
        let eff = child.effect({ =>
            runs[0] += 1
            let _ = s.value
        })
        flushEffects()
        @Assert(runs[0] == 1 && s.observerCount() == 1)
        scope.dispose()
        @Assert(scope.isDisposed() && child.isDisposed())
        @Assert(s.observerCount() == 0)
        s.value = 1
        flushEffects()
        @Assert(runs[0] == 1)
        // 重复释放安全
        scope.dispose()
        child.dispose()
        @Assert(s.observerCount() == 0)
    }
}
