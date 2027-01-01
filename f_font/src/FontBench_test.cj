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
package fountain::f_font

import std.collection.ArrayList
import std.math.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.Bitmap
import fountain::f_font.ttf.*
import fountain::f_font.font.*
import fountain::f_font.shape.*
import fountain::f_font.layout.*
import fountain::f_font.glyph.*

public class FontBenchResult <: ToString {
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

public func measureMs(fn: () -> Unit): Float64 {
    let t0 = MonoTime.now()
    fn()
    let dur = MonoTime.now() - t0
    Float64(dur.toNanoseconds()) / 1000000.0
}

public func runFontBench(name: String, budgetMs: Float64, fn: () -> Unit, runs!: Int64 = 5,
    warmup!: Int64 = 1, gate!: Bool = true): FontBenchResult {
    for (_ in 0..warmup) { fn() }
    let samples = ArrayList<Float64>()
    for (_ in 0..runs) {
        samples.add(measureMs(fn))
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
    let res = FontBenchResult(name, budgetMs, median, p95, runs, gate)
    println(res.toString())
    res
}

func makeComplexGlyphFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    let pts = ArrayList<OutlinePoint>()
    // 40 个点的复杂闭合轮廓（含离线点与折返）
    for (i in 0..40) {
        let x = Float64(i) * 20.0
        let y = if (i % 2 == 0) { 700.0 } else { 100.0 }
        let onCurve = (i % 5) != 0
        pts.add(OutlinePoint(x, y, onCurve))
    }
    b.addGlyph(TtfGlyph.single(pts.toArray()))
    b.advance(0, 800).advance(1, 800)
    b.map(0x4E2D, 1)
    b.build()
}

func makeCjkBenchFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 900.0, 900.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 900.0, 900.0)))
    b.advance(0, 1000).advance(1, 1000).advance(2, 1000)
    b.map(0x4E2D, 1).map(0x6587, 2)
    b.build()
}

@Test
public class FontBenchTest {
    @TestCase
    public func benchmarkGlyphRaster32(): Unit {
        let font = TrueTypeFont.parse(makeComplexGlyphFont())
        let raster = GlyphRasterizer()
        let first = raster.rasterize(font, 1, 32.0)
        @Assert(first.isSome())
        // 固定输入：每次量化到 0.25px 并栅格化（不复用缓存）
        let res = runFontBench("glyph-raster-32", 0.5, { => let _ = raster.rasterize(font, 1, 32.0) },
            runs: 15, warmup: 3)
        @Assert(res.passed)
    }

    @TestCase
    public func benchmarkShapeLayoutCjk1000(): Unit {
        let reg = FontRegistry()
        reg.register(TrueTypeFont.parse(makeCjkBenchFont()), "CJK")
        let style = TextStyle("CJK", 16.0, lineHeight: 1.5)
        let layoutEngine = TextLayout()
        let base = "中文"
        var text = ""
        for (_ in 0..500) {
            text = text + base
        }
        @Assert(text.toRuneArray().size == 1000)
        let benchText = text
        let res = runFontBench("shape-layout-1000cjk", 8.0, { =>
            let _ = layoutEngine.layout(benchText, style, reg, maxWidth: Some(800.0))
        }, runs: 7, warmup: 2)
        @Assert(res.passed)
        let res2 = runFontBench("shape-layout-1000cjk-repeat", 8.0, { =>
            let _ = layoutEngine.layout(benchText, style, reg, maxWidth: Some(800.0))
        }, runs: 5, warmup: 1)
        @Assert(res2.passed)
    }

    @TestCase
    public func benchmarkCacheLookup(): Unit {
        let cache = GlyphCache(maxBytes: 1024 * 1024)
        let key = cache.key(1, 1, 64)
        cache.store(key, makeSmallBitmap())
        let hitsBefore = cache.hits()
        let res = runFontBench("glyph-cache-lookup-1000", 1.0, { =>
            for (_ in 0..1000) {
                let _ = cache.lookup(key)
            }
        }, runs: 7, warmup: 2)
        @Assert(res.passed)
        // 命中不触发栅格化
        @Assert(cache.rasterizedCount == 0)
        @Assert(cache.hits() - hitsBefore >= 1000)
    }

    @TestCase
    public func reportFieldsAndNonGate(): Unit {
        let res = runFontBench("report-check", 1000.0, { => benchNoop() }, runs: 3, warmup: 1)
        @Assert(res.samples == 3)
        @Assert(res.medianMs >= 0.0 && res.p95Ms >= res.medianMs)
        @Assert(res.passed && res.gate)
        let nonGate = runFontBench("report-non-gate", 1000.0, { => benchNoop() }, runs: 2,
            warmup: 0, gate: false)
        @Assert(!nonGate.gate)
        @Assert(nonGate.toString().contains("non-gate"))
    }
}

func makeSmallBitmap(): Bitmap {
    Bitmap(8, 8)
}

func benchNoop(): Unit {}
