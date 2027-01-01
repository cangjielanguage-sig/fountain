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
package fountain::f_view_core

import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.Vp
import fountain::f_ui.style.Modifier
import fountain::f_ui.widgets.*
import fountain::f_view_core.events.*
import fountain::f_view_core.platform.*
import fountain::f_view_core.session.*

public class ViewBenchResult <: ToString {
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

public func measureViewMs(fn: () -> Unit): Float64 {
    let t0 = MonoTime.now()
    fn()
    let dur = MonoTime.now() - t0
    Float64(dur.toNanoseconds()) / 1000000.0
}

public func runViewBench(name: String, budgetMs: Float64, fn: () -> Unit, runs!: Int64 = 5,
    warmup!: Int64 = 1, gate!: Bool = true): ViewBenchResult {
    for (_ in 0..warmup) { fn() }
    let samples = ArrayList<Float64>()
    for (_ in 0..runs) {
        samples.add(measureViewMs(fn))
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
    let res = ViewBenchResult(name, budgetMs, median, p95, runs, gate)
    println(res.toString())
    res
}

func viewBenchNoop(): Unit {}

func benchView(clicks: () -> Unit): Widget {
    let rows = ArrayList<Widget>()
    for (r in 0..10) {
        let cells = ArrayList<Widget>()
        for (c in 0..4) {
            if (r == 0 && c == 0) {
                cells.add(Button("A", onClick: clicks, modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))))
            } else if (c == 0) {
                cells.add(Button("B", modifier: Modifier.empty().size(Vp(80.0), Vp(40.0))))
            } else {
                cells.add(Text(if ((r + c) % 2 == 0) { "A" } else { "B" }))
            }
        }
        rows.add(Row(cells.toArray(), gap: Vp(4.0)))
    }
    Column(rows.toArray(), gap: Vp(2.0))
}

func normalizeAndQueueBatch(events: Array<PlatformEvent>, queue: InputQueue, lastX: Float64, lastY: Float64): Unit {
    for (ev in events) {
        match (normalizePointer(ev, 1.0)) {
            case Some(p) => queue.pushPointer(p)
            case None => ()
        }
    }
    let out = queue.drain()
    @Assert(out.size == 1)
    let p = out[0].pointer.getOrThrow()
    @Assert(nearView(p.x, lastX) && nearView(p.y, lastY))
}

@Test
public class FViewCoreBenchTest {
    @TestCase
    public func benchmarkNormalize10k(): Unit {
        let events = Array<PlatformEvent>(10000, repeat: PlatformEvent.pointerMove(0.0, 0.0))
        for (i in 0..10000) {
            events[i] = PlatformEvent.pointerMove(Float64(i % 400), Float64(i % 300))
        }
        let queue = InputQueue(capacity: 1024)
        let lastX = Float64(9999 % 400)
        let lastY = Float64(9999 % 300)
        let res = runViewBench("view-normalize-10k", 2.0, { =>
            normalizeAndQueueBatch(events, queue, lastX, lastY)
        }, runs: 7, warmup: 2)
        @Assert(res.passed)
    }

    @TestCase
    public func benchmarkIdleFrames1000(): Unit {
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 400, heightPx: 300))
        let session = ViewSession({ => benchView({ => viewBenchNoop() }) }, driver)
        @Assert(session.frame().toString() == "Presented")
        let presentsBefore = driver.presentCount()
        let paintsBefore = session.app().stats().paints
        let layoutsBefore = session.app().stats().layouts
        let rebuildsBefore = session.app().stats().rebuilds
        let res = runViewBench("view-idle-1000", 3.0, { =>
            for (_ in 0..1000) {
                let r = session.frame(timeoutMs: 0)
                @Assert(r.toString() == "Idle")
            }
        }, runs: 5, warmup: 1)
        @Assert(res.passed)
        @Assert(driver.presentCount() == presentsBefore)
        @Assert(session.app().stats().paints == paintsBefore &&
            session.app().stats().layouts == layoutsBefore && session.app().stats().rebuilds == rebuildsBefore)
    }

    @TestCase
    public func benchmarkInteractiveAndHoverFrames(): Unit {
        let clicks = [0]
        let driver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 400, heightPx: 300))
        let session = ViewSession({ => benchView({ => clicks[0] += 1 }) }, driver)
        @Assert(session.frame().toString() == "Presented")
        let btn = findButtonSemantics(session.app(), "A")
        let (cx, cy) = buttonCenter(btn)
        let clicksBefore = clicks[0]
        let presentsBefore = driver.presentCount()
        let clickRes = runViewBench("view-interactive-frame", 8.0, { =>
            driver.push(PlatformEvent.pointerDown(cx, cy))
            driver.push(PlatformEvent.pointerUp(cx, cy))
            @Assert(session.frame(timeoutMs: 0).toString() == "Presented")
        }, runs: 5, warmup: 1)
        @Assert(clickRes.passed)
        @Assert(clicks[0] - clicksBefore == 6)
        @Assert(driver.presentCount() - presentsBefore == 6)

        // 悬停绘制帧：不重建不重排
        let hoverDriver = FakePlatformDriver(metrics: WindowMetrics(widthPx: 400, heightPx: 300))
        let hoverSession = ViewSession({ => benchView({ => viewBenchNoop() }) }, hoverDriver)
        @Assert(hoverSession.frame().toString() == "Presented")
        let btn2 = findButtonSemantics(hoverSession.app(), "A")
        let (hx, hy) = buttonCenter(btn2)
        let rebuilds0 = hoverSession.app().stats().rebuilds
        let layouts0 = hoverSession.app().stats().layouts
        let toggle = [0]
        let hoverRes = runViewBench("view-hover-frame", 8.0, { =>
            if (toggle[0] == 0) {
                toggle[0] = 1
                hoverDriver.push(PlatformEvent.pointerMove(hx, hy))
            } else {
                toggle[0] = 0
                hoverDriver.push(PlatformEvent.pointerMove(390.0, 290.0))
            }
            @Assert(hoverSession.frame(timeoutMs: 0).toString() == "Presented")
        }, runs: 5, warmup: 1)
        @Assert(hoverRes.passed)
        @Assert(hoverSession.app().stats().rebuilds == rebuilds0 &&
            hoverSession.app().stats().layouts == layouts0)
    }

    @TestCase
    public func reportFieldsAndNonGate(): Unit {
        let res = runViewBench("report-check", 1000.0, { => viewBenchNoop() }, runs: 3, warmup: 1)
        @Assert(res.samples == 3 && res.medianMs >= 0.0 && res.p95Ms >= res.medianMs && res.passed && res.gate)
        let nonGate = runViewBench("report-non-gate", 1000.0, { => viewBenchNoop() }, runs: 2,
            warmup: 0, gate: false)
        @Assert(!nonGate.gate && nonGate.toString().contains("non-gate"))
    }
}
