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
package fountain::f_gfx.bench

import std.math.*
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*
import fountain::f_gfx.shapes.*
import fountain::f_gfx.raster.*
import fountain::f_gfx.scene3d.*

public class BenchResult <: ToString {
    public let name: String
    public let budgetMs: Float64
    public let medianMs: Float64
    public let p95Ms: Float64
    public let passed: Bool
    public let samples: Int64

    public init(name: String, budgetMs: Float64, medianMs: Float64, p95Ms: Float64, samples: Int64) {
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

public func measureMs(fn: () -> Unit): Float64 {
    let t0 = MonoTime.now()
    fn()
    let dur = MonoTime.now() - t0
    Float64(dur.toNanoseconds()) / 1000000.0
}

public func runBench(name: String, budgetMs: Float64, fn: () -> Unit, runs!: Int64 = 5, warmup!: Int64 = 1): BenchResult {
    for (_ in 0..warmup) { fn() }
    let samples = ArrayList<Float64>()
    for (_ in 0..runs) {
        samples.add(measureMs(fn))
    }
    // 插入排序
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
    let res = BenchResult(name, budgetMs, median, p95, runs)
    println(res.toString())
    res
}

public func typical2DScene(): DrawScene {
    let c = Canvas()
    let _ = c.fillRect(Rect(0.0, 0.0, 1024.0, 1024.0), Brush.solid(Color(0.94, 0.94, 0.96)))
    for (i in 0..20) {
        let col = Color(0.2, 0.45 + Float64(i % 3) * 0.1, 0.8)
        let _ = c.fillRoundedRect(Rect(40.0 + Float64(i % 5) * 190.0, 60.0 + Float64(i / 5) * 180.0, 140.0, 36.0), 8.0, Brush.solid(col))
    }
    let g1 = Brush.linear(Point2(40.0, 800.0), Point2(240.0, 800.0), [GradientStop(0.0, Color.RED), GradientStop(1.0, Color.BLUE)])
    let _ = c.fillRect(Rect(40.0, 800.0, 200.0, 40.0), g1)
    let g2 = Brush.radial(Point2(500.0, 820.0), 100.0, [GradientStop(0.0, Color.WHITE), GradientStop(1.0, Color(0.2, 0.2, 0.2))])
    let _ = c.fillRect(Rect(400.0, 800.0, 200.0, 40.0), g2)
    let _ = c.fillRect(Rect(700.0, 800.0, 200.0, 40.0), Brush.solid(Color(0.1, 0.7, 0.3)))
    c.build()
}

@Test
public class GfxBenchTest {
    @TestCase
    public func benchTypical2D(): Unit {
        let scene = typical2DScene()
        let target = Bitmap(1024, 1024)
        let res = runBench("2d-typical-1024", 50.0, { => CpuRasterizer().render(scene, target) }, runs: 5, warmup: 1)
        @Assert(res.passed)
    }

    @TestCase
    public func benchHoverAndTextScroll(): Unit {
        let target = Bitmap(1024, 1024)
        let bg = Canvas()
        let _ = bg.fillRect(Rect(0.0, 0.0, 1024.0, 1024.0), Brush.solid(Color(0.9, 0.9, 0.9)))
        CpuRasterizer().render(bg.build(), target)
        let hover = Canvas()
        let _ = hover.fillRoundedRect(Rect(100.0, 100.0, 120.0, 36.0), 8.0, Brush.solid(Color(0.2, 0.5, 0.9)))
        let hoverScene = hover.build()
        let hoverRes = runBench("2d-hover-dirty", 2.0, { =>
            CpuRasterizer().renderDirty(hoverScene, target, Rect(100.0, 100.0, 120.0, 36.0))
        }, runs: 20, warmup: 2)
        @Assert(hoverRes.passed)

        let glyph = Bitmap(6, 12)
        glyph.fill(Rgba8(255, 255, 255, alpha: 255))
        let glyphs = ArrayList<TextGlyph>()
        for (i in 0..60) {
            glyphs.add(TextGlyph(bitmap: Some(glyph), x: Float64(i * 8), y: 4.0, advance: 6.0))
        }
        let run = TextRun(glyphs.toArray(), color: Color.BLACK)
        let strip = Canvas()
        let _ = strip.fillRect(Rect(0.0, 0.0, 1024.0, 24.0), Brush.solid(Color(0.95, 0.95, 0.95)))
        let _ = strip.drawText(run)
        let stripScene = strip.build()
        let textRes = runBench("2d-text-scroll-line", 16.0, { =>
            CpuRasterizer().renderDirty(stripScene, target, Rect(0.0, 200.0, 1024.0, 24.0))
        }, runs: 10, warmup: 2)
        @Assert(textRes.passed)
    }

    @TestCase
    public func benchGlassAnd3D(): Unit {
        let template = Bitmap(256, 256)
        for (y in 0..256) {
            for (x in 0..256) {
                template.setPixel(x, y, if (((x / 8) + (y / 8)) % 2 == 0) { Rgba8(20, 30, 40) } else { Rgba8(220, 230, 240) })
            }
        }
        let gs = GlassStyle(blurRadius: 12.0, tint: Color(0.5, 0.65, 0.9, alpha: 0.35), quality: Low, highlight: 0.0)
        let gc = Canvas()
        let _ = gc.drawGlass(Rect(0.0, 0.0, 256.0, 256.0), 16.0, gs)
        let gScene = gc.build()
        let gRes = runBench("glass-frosted-256", 8.0, { =>
            let t = template.clone()
            CpuRasterizer().render(gScene, t)
        }, runs: 5, warmup: 1)
        @Assert(gRes.passed)

        let cam = Camera.perspective(45.0 * Float64.getPI() / 180.0, 1.0, 0.5, 20.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let scene = Scene3D(camera: cam, viewportWidth: 512, viewportHeight: 512)
        scene.add(sphere(Point3(0.0, 0.0, 0.0), 1.0, segmentsU: 64, segmentsV: 33)
            .withMaterial(Material(color: Color(0.75, 0.8, 0.85), lighting: true)))
        let res3d = runBench("3d-sphere-4k-512", 30.0, { =>
            let _ = scene.renderToBitmap()
        }, runs: 5, warmup: 1)
        @Assert(res3d.passed)
    }

    @TestCase
    public func statsAndDegradeDiagnostics(): Unit {
        let c = Canvas()
        let _ = c.fillRect(Rect(0.0, 0.0, 8.0, 8.0), Brush.solid(Color.RED))
        let scene = c.build()
        let b0 = Bitmap(8, 8)
        let r0 = CpuRasterizer().render(scene, b0)
        @Assert(r0.commands == 1 && r0.dirtyArea == 64 && r0.pixelsDrawn > 0)
        let b1 = Bitmap(8, 8)
        let offRaster = CpuRasterizer()
        offRaster.diagnosticsEnabled = false
        let r1 = offRaster.render(scene, b1)
        @Assert(r1.commands == 1 && r1.fillNs == 0)
        let deg = RenderStats()
        deg.markGlassDegraded("test")
        @Assert(deg.degraded && deg.glassDegraded && deg.degradedReasons.size == 1)
    }
}
