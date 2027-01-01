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
package fountain::f_view

@When[os == "Linux" && env == "gnu"]
import std.unittest.*

@When[os == "Linux" && env == "gnu"]
import std.unittest.testmacro.*

@When[os == "Linux" && env == "gnu"]
import std.collection.ArrayList

@When[os == "Linux" && env == "gnu"]
import fountain::f_gfx.base.Bitmap

@When[os == "Linux" && env == "gnu"]
import fountain::f_gfx.geom.Vp

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.style.Modifier

@When[os == "Linux" && env == "gnu"]
import fountain::f_ui.widgets.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_view_core.events.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_view_core.platform.*

@When[os == "Linux" && env == "gnu"]
import fountain::f_view_core.session.*

@When[os == "Linux" && env == "gnu"]
import std.time.MonoTime

@When[os == "Linux" && env == "gnu"]
class LinuxBenchResult <: ToString {
    let name: String
    let budgetMs: Float64
    let medianMs: Float64
    let p95Ms: Float64
    let samples: Int64
    let passed: Bool

    init(name: String, budgetMs: Float64, medianMs: Float64, p95Ms: Float64, samples: Int64) {
        this.name = name
        this.budgetMs = budgetMs
        this.medianMs = medianMs
        this.p95Ms = p95Ms
        this.samples = samples
        this.passed = medianMs <= budgetMs
    }

    public func toString(): String {
        "[bench] ${this.name}: median=${this.medianMs}ms p95=${this.p95Ms}ms budget=${this.budgetMs}ms samples=${this.samples} passed=${this.passed}"
    }
}

@When[os == "Linux" && env == "gnu"]
func runLinuxBench(name: String, budgetMs: Float64, fn: () -> Unit, runs!: Int64 = 5): LinuxBenchResult {
    for (_ in 0..1) { fn() }
    let samples = ArrayList<Float64>()
    for (_ in 0..runs) {
        let t0 = MonoTime.now()
        fn()
        let dur = MonoTime.now() - t0
        samples.add(Float64(dur.toNanoseconds()) / 1_000_000.0)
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
    let res = LinuxBenchResult(name, budgetMs, samples[samples.size / 2], samples[(samples.size * 95 / 100)],
        runs)
    println(res.toString())
    res
}

@When[os == "Linux" && env == "gnu"]
@Test
public class LinuxBenchTest {
    @TestCase
    public func benchmarkLinuxDriver(): Unit {
        if (!NativePlatformDriver.isAvailable()) {
            println("SKIP benchmarkLinuxDriver: DISPLAY 不可用")
            return
        }
        let driver = NativePlatformDriver(NativeOptions(title: "f_view-linux-bench", widthPx: 400, heightPx: 300))
        let bmp = Bitmap(400, 300)
        let frame = PresentFrame(bmp, 1, 400, 300)
        let r1 = runLinuxBench("linux-present-400x300", 3.0, { => driver.present(frame) }, runs: 5)
        @Assert(r1.passed)
        let r2 = runLinuxBench("linux-poll0-x1000", 10.0, { =>
            for (_ in 0..1000) {
                driver.pollEvents(0)
            }
        }, runs: 5)
        @Assert(r2.passed)
        driver.pollEvents(0)
        let clicks = [0]
        let view = { =>
            Column([Button("A", onClick: { => clicks[0] += 1 },
                modifier: Modifier.empty().size(Vp(80.0), Vp(40.0)))])
        }
        let session = ViewSession(view, driver)
        session.frame()
        let r3 = runLinuxBench("linux-e2e-click-frame", 16.0, { =>
            driver.injectPlatformEvent(PlatformEvent.pointerDown(40.0, 20.0))
            driver.injectPlatformEvent(PlatformEvent.pointerUp(40.0, 20.0))
            session.frame()
        }, runs: 5)
        @Assert(clicks[0] >= 5)
        @Assert(r3.passed)
        session.dispose()
        driver.dispose()
    }
}
