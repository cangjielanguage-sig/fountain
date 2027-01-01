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

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.geom.Color
import fountain::f_font.ttf.*
import fountain::f_font.font.*
import fountain::f_font.shape.*
import fountain::f_font.layout.*
import fountain::f_font.glyph.*
import fountain::f_font.engine.*

@Test
public class EngineTest {
    @TestCase
    public func engineFlowCacheAndStats(): Unit {
        let engine = TextEngine()
        let face = engine.register(makeBasicFont(), "Sans")
        let style = TextStyle("Sans", 100.0, lineHeight: 1.5)
        @Assert(engine.stats.parseNs >= 0)
        let layout = engine.layout("AB", style)
        @Assert(layout.lines.size == 1)
        let runs = engine.buildRuns(layout, 10.0, 20.0, Color.BLACK)
        @Assert(runs.size == 1 && runs[0].glyphs.size == 2)
        @Assert(engine.stats.layoutNs >= 0)
        @Assert(engine.stats.rasterNs >= 0)
        @Assert(engine.stats.rasterizedGlyphs == 2)
        @Assert(engine.stats.cacheMisses == 2 && engine.stats.cacheHits == 0)
        @Assert(engine.stats.cacheBytes > 0)

        let runs2 = engine.buildRuns(layout, 10.0, 20.0, Color.BLACK)
        @Assert(engine.stats.cacheHits == 2)
        @Assert(engine.stats.rasterizedGlyphs == 2)
        @Assert(runs2[0].glyphs[0].x == runs[0].glyphs[0].x)

        let missLayout = engine.layout("AZ", style)
        @Assert(missLayout.missingGlyphs == 1)
        @Assert(engine.stats.missingGlyphs == 1)

        let direct = engine.rasterize(face.id, 1, 100.0)
        @Assert(direct.isSome())
        let hitsBefore = engine.stats.cacheHits
        let direct2 = engine.rasterize(face.id, 1, 100.0)
        @Assert(direct2.isSome() && engine.stats.cacheHits == hitsBefore + 1)
        @Assert(engine.rasterize(999, 1, 100.0).isNone())

        let shared = engine.shape("AB", style)
        @Assert(shared.glyphs.size == 2 && engine.stats.shapeNs >= 0)

        engine.setDefaultFallback(["MissingFamily"])
        engine.setFamilyFallback("Sans", ["Other"])
        engine.clearCache()
        @Assert(engine.stats.cacheBytes == 0)
    }

    @TestCase
    public func diagnosticsDisabled(): Unit {
        let style = TextStyle("Sans", 100.0, lineHeight: 1.5)
        let on = TextEngine()
        on.register(makeBasicFont(), "Sans")
        let layoutOn = on.layout("AB", style)
        let runsOn = on.buildRuns(layoutOn, 10.0, 20.0, Color.BLACK)

        let off = TextEngine()
        off.diagnosticsEnabled = false
        off.register(makeBasicFont(), "Sans")
        let layoutOff = off.layout("AB", style)
        let runsOff = off.buildRuns(layoutOff, 10.0, 20.0, Color.BLACK)
        let missOff = off.layout("AZ", style)
        @Assert(missOff.missingGlyphs == 1)
        @Assert(off.stats.parseNs == 0 && off.stats.shapeNs == 0 && off.stats.layoutNs == 0 &&
            off.stats.rasterNs == 0)
        @Assert(off.stats.rasterizedGlyphs == 0 && off.stats.cacheHits == 0 && off.stats.cacheMisses == 0)
        @Assert(off.stats.missingGlyphs == 0 && off.stats.cacheBytes == 0)
        @Assert(runsOff.size == runsOn.size)
        @Assert(runsOff[0].glyphs.size == runsOn[0].glyphs.size)
        @Assert(runsOff[0].glyphs[0].x == runsOn[0].glyphs[0].x)
        @Assert(runsOff[0].glyphs[0].y == runsOn[0].glyphs[0].y)
        @Assert(runsOff[0].glyphs[0].bitmap.isSome() == runsOn[0].glyphs[0].bitmap.isSome())
        off.clearCache()
        @Assert(off.stats.cacheBytes == 0)
    }

    @TestCase
    public func multiFontFallbackEndToEnd(): Unit {
        let engine = TextEngine()
        engine.register(makeBasicFont(), "Latin")
        engine.register(makeCjkFont(), "CJK")
        engine.setDefaultFallback(["CJK"])
        let style = TextStyle("Latin", 100.0, lineHeight: 1.5)
        let layout = engine.layout("A中文B", style, maxWidth: Some(180.0))
        @Assert(layout.lines.size >= 1)
        @Assert(layout.missingGlyphs == 0)
        let runs = engine.buildRuns(layout, 0.0, 0.0, Color.BLACK)
        @Assert(runs.size == layout.lines.size)
        var glyphsWithBitmap = 0
        for (r in runs) {
            for (g in r.glyphs) {
                if (g.bitmap.isSome()) { glyphsWithBitmap += 1 }
            }
        }
        @Assert(glyphsWithBitmap == 4)
        @Assert(engine.stats.rasterizedGlyphs == 4)
        // 第二次构建全部命中缓存
        engine.buildRuns(layout, 0.0, 0.0, Color.BLACK)
        @Assert(engine.stats.rasterizedGlyphs == 4)
        @Assert(engine.stats.cacheHits == 4)
    }
}
