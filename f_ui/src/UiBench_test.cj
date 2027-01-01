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

import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.*
import fountain::f_ui.reactive.*
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_ui.events.*
import fountain::f_ui.runtime.*

public class UiBenchResult <: ToString {
    public let name: String
    public let budgetMs: Float64
    public let medianMs: Float64
    public let p95Ms: Float64
    public let passed: Bool
    public let samples: Int64
    public let gate: Bool

    public init(name: String, budgetMs: Float64, medianMs: Float64, p95Ms: Float64, samples: Int64, gate: Bool) {
        this.name = name
        this.budgetMs = budgetMs
        this.medianMs = medianMs
        this.p95Ms = p95Ms
        this.samples = samples
        this.gate = gate
        this.passed = medianMs <= budgetMs
    }

    public func toString(): String {
        let tag = if (this.gate) { "[bench]" } else { "[bench][non-gate]" }
        "${tag} ${this.name}: median=${this.medianMs}ms p95=${this.p95Ms}ms budget=${this.budgetMs}ms samples=${this.samples} gated=${this.gate} passed=${this.passed}"
    }
}

public func measureUiMs(fn: () -> Unit): Float64 {
    let t0 = MonoTime.now()
    fn()
    let dur = MonoTime.now() - t0
    Float64(dur.toNanoseconds()) / 1000000.0
}

public func runUiBench(name: String, budgetMs: Float64, fn: () -> Unit, runs!: Int64 = 5,
    warmup!: Int64 = 1, gate!: Bool = true): UiBenchResult {
    for (_ in 0..warmup) { fn() }
    let samples = ArrayList<Float64>()
    for (_ in 0..runs) {
        samples.add(measureUiMs(fn))
    }
    for (i in 1..samples.size) {
        var j = i
        while (j > 0 && samples[j - 1] > samples[j]) {
            let tmp = samples[j - 1]
            samples[j - 1] = samples[j]
            samples[j] = tmp
            j -= 1
        }
    }
    let median = samples[samples.size / 2]
    let p95 = samples[(samples.size * 95 / 100)]
    let res = UiBenchResult(name, budgetMs, median, p95, runs, gate)
    println(res.toString())
    res
}

func buildThousandNodeView(label: Signal<String>): Widget {
    let rows = ArrayList<Widget>()
    for (r in 0..100) {
        let cells = ArrayList<Widget>()
        for (c in 0..9) {
            if (r == 0 && c == 0) {
                cells.add(Text(label.value))
            } else {
                let s = if ((r + c) % 2 == 0) { "A" } else { "B" }
                cells.add(Text(s))
            }
        }
        let btn = Button("A", modifier: Modifier.empty().size(Vp(60.0), Vp(28.0)))
        cells.add(btn)
        rows.add(Row(cells.toArray(), gap: Vp(4.0)))
    }
    Column(rows.toArray(), gap: Vp(2.0))
}

func uiBenchNoop(): Unit {}

@Test
public class UiBenchTest {
    @TestCase
    public func benchmarkIncrementalUpdate1000(): Unit {
        let label = Signal<String>("A")
        let tick = Signal<Int64>(0)
        let app = UiApp({ => buildThousandNodeView(label) }, options: baseOptions(width: 1024.0, height: 768.0))
        app.frame()
        let beforeMeasures = app.stats().textMeasureCount
        let beforeLayouts = app.stats().layouts
        let beforeRebuilds = app.stats().rebuilds
        let toggle = [0]
        let res = runUiBench("ui-incremental-1000", 4.0, { =>
            if (toggle[0] == 0) {
                toggle[0] = 1
                label.value = "B"
            } else {
                toggle[0] = 0
                label.value = "A"
            }
            app.frame()
        }, runs: 5, warmup: 1)
        @Assert(res.passed)
        @Assert(app.stats().textMeasureCount == beforeMeasures)
        @Assert(app.stats().rebuilds - beforeRebuilds <= 6)
        @Assert(app.stats().layouts - beforeLayouts <= 18)
    }

    @TestCase
    public func benchmarkHoverPaint1000(): Unit {
        let label = Signal<String>("A")
        let tick = Signal<Int64>(0)
        let app = UiApp({ => buildThousandNodeView(label) }, options: baseOptions(width: 1024.0, height: 768.0))
        app.frame()
        let btnSem = semanticsOf(app, "button", "A").getOrThrow()
        let cx = btnSem.bounds.x + btnSem.bounds.width / 2.0
        let cy = btnSem.bounds.y + btnSem.bounds.height / 2.0
        let beforePaints = app.stats().paints
        let beforeLayouts = app.stats().layouts
        let beforeRebuilds = app.stats().rebuilds
        let beforeMeasures = app.stats().textMeasureCount
        let toggle = [0]
        let res = runUiBench("ui-hover-paint-1000", 2.0, { =>
            if (toggle[0] == 0) {
                toggle[0] = 1
                app.dispatchPointer(PointerEvent(PointerKind.Move, cx, cy))
            } else {
                toggle[0] = 0
                app.dispatchPointer(PointerEvent(PointerKind.Move, 1023.0, 767.0))
            }
            app.frame()
        }, runs: 5, warmup: 1)
        @Assert(res.passed)
        @Assert(app.stats().rebuilds == beforeRebuilds)
        @Assert(app.stats().layouts == beforeLayouts)
        @Assert(app.stats().textMeasureCount == beforeMeasures)
        @Assert(app.stats().paints >= beforePaints + 6)
    }

    @TestCase
    public func benchmarkColdMount1000(): Unit {
        let label = Signal<String>("A")
        let tick = Signal<Int64>(0)
        let res = runUiBench("ui-cold-mount-1000", 20.0, { =>
            let app = UiApp({ => buildThousandNodeView(label) },
                options: UiOptions(viewportWidthVp: 1024.0, viewportHeightVp: 768.0,
                    textEngine: Some(newUiEngine())))
            app.frame()
        }, runs: 5, warmup: 1)
        @Assert(res.passed)
        // 每个文本节点单帧测量次数至多一次：通过统计文本节点数与测量缓存未命中数验证
        let app = UiApp({ => buildThousandNodeView(label) },
            options: UiOptions(viewportWidthVp: 1024.0, viewportHeightVp: 768.0,
                textEngine: Some(newUiEngine())))
        app.frame()
        var textNodes = 0
        for (s in app.semantics()) {
            if (s.role == "text") { textNodes += 1 }
        }
        // 只有 "A" 与 "B" 两种文本首次测量，其余命中缓存
        @Assert(app.stats().textMeasureCount <= textNodes)
        @Assert(app.stats().textMeasureCount <= 3)
    }

    @TestCase
    public func reportFieldsAndNonGate(): Unit {
        let res = runUiBench("report-check", 1000.0, { => uiBenchNoop() }, runs: 3, warmup: 1)
        @Assert(res.samples == 3 && res.medianMs >= 0.0 && res.p95Ms >= res.medianMs && res.passed && res.gate)
        let nonGate = runUiBench("report-non-gate", 1000.0, { => uiBenchNoop() }, runs: 2, warmup: 0, gate: false)
        @Assert(!nonGate.gate && nonGate.toString().contains("non-gate"))
    }
}
