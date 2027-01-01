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
import fountain::f_gfx.base.Bitmap
import fountain::f_gfx.geom.Color
import fountain::f_gfx.raster.{Canvas, Brush, CpuRasterizer}
import fountain::f_gfx.geom.Rect
import fountain::f_font.ttf.*
import fountain::f_font.font.*
import fountain::f_font.shape.*
import fountain::f_font.layout.*
import fountain::f_font.glyph.*

func setupGlyph(): (FontRegistry, TextStyle, TextLayout, GlyphCache) {
    let reg = FontRegistry()
    reg.register(TrueTypeFont.parse(makeBasicFont()), "Sans")
    let style = TextStyle("Sans", 100.0, lineHeight: 1.5)
    let cache = GlyphCache()
    (reg, style, TextLayout(), cache)
}

@Test
public class GlyphTest {
    @TestCase
    public func rasterizerCoverageAndHole(): Unit {
        let font = TrueTypeFont.parse(makeBasicFont())
        let raster = GlyphRasterizer()
        let bmpOpt = raster.rasterize(font, 1, 100.0)
        @Assert(bmpOpt.isSome())
        let bmp = bmpOpt.getOrThrow()
        @Assert(bmp.width == 40 && bmp.height == 70)
        let center = bmp.pixel(20, 35)
        @Assert(center.alpha == 255 && center.red == 255)
        @Assert(bmp.pixel(0, 0).alpha == 255)

        // 非整数边界抗锯齿
        let bb = TtfFontBuilder()
        bb.addGlyph(TtfGlyph.blank())
        bb.addGlyph(TtfGlyph.single(squareContour(105.0, 0.0, 395.0, 700.0)))
        bb.advance(0, 500).advance(1, 500)
        let aaFont = TrueTypeFont.parse(bb.build())
        let aa = raster.rasterize(aaFont, 1, 100.0).getOrThrow()
        @Assert(aa.width == 30 && aa.height == 70)
        let edge = aa.pixel(0, 30).alpha
        @Assert(edge > 100 && edge < 160)
        @Assert(aa.pixel(15, 30).alpha == 255)

        // 内孔（非零环绕）：外轮廓逆时针、内孔顺时针
        let bh = TtfFontBuilder()
        bh.addGlyph(TtfGlyph.blank())
        bh.addGlyph(TtfGlyph.simple([
            squareContour(0.0, 0.0, 600.0, 600.0),
            [
                OutlinePoint(200.0, 200.0, true),
                OutlinePoint(200.0, 400.0, true),
                OutlinePoint(400.0, 400.0, true),
                OutlinePoint(400.0, 200.0, true)
            ]
        ]))
        bh.advance(0, 500).advance(1, 500)
        let holeFont = TrueTypeFont.parse(bh.build())
        let hb = raster.rasterize(holeFont, 1, 100.0).getOrThrow()
        @Assert(hb.width == 60 && hb.height == 60)
        @Assert(hb.pixel(30, 30).alpha == 0)
        @Assert(hb.pixel(10, 10).alpha == 255)

        // 二次曲线轮廓与确定性
        let bq = TtfFontBuilder()
        bq.addGlyph(TtfGlyph.blank())
        bq.addGlyph(TtfGlyph.single([
            OutlinePoint(0.0, 0.0, true),
            OutlinePoint(100.0, 300.0, false),
            OutlinePoint(300.0, 300.0, false),
            OutlinePoint(400.0, 0.0, true),
            OutlinePoint(400.0, 500.0, true),
            OutlinePoint(0.0, 500.0, true)
        ]))
        bq.advance(0, 500).advance(1, 500)
        let curveFont = TrueTypeFont.parse(bq.build())
        let q1 = raster.rasterize(curveFont, 1, 50.0).getOrThrow()
        let q2 = raster.rasterize(curveFont, 1, 50.0).getOrThrow()
        @Assert(q1.equalsBitmap(q2))
        var nonZero = 0
        for (i in 0..q1.pixels.size) {
            if (i % 4 == 3 && q1.pixels[i] > 0) { nonZero += 1 }
        }
        @Assert(nonZero > 0)

        // 空字形与非正尺寸
        let empty = raster.rasterize(font, 3, 100.0)
        @Assert(empty.isNone())
        expectFontError({ => raster.rasterize(font, 1, 0.0) }, "InvalidArgument")
        expectFontError({ => raster.rasterize(font, 1, -2.0) }, "InvalidArgument")
        expectFontError({ => raster.rasterize(font, 99, 100.0) }, "InvalidFont")

        @Assert(quantizeSizePx(16.0) == 64)
        @Assert(quantizeSizePx(16.1) == 64)
        @Assert(quantizeSizePx(16.2) == 65)
    }

    @TestCase
    public func rasterizerKeepsThinHorizontalStrokeBetweenRows(): Unit {
        // 细横画高度约 0.5px 且恰好落在相邻两行像素中心之间：单条中心采样线会整段漏画（如 14px 下的「框」）
        let b = TtfFontBuilder()
        b.addGlyph(TtfGlyph.blank())
        b.addGlyph(TtfGlyph.single(squareContour(100.0, 64.0, 900.0, 100.0)))
        b.advance(0, 1000).advance(1, 1000)
        let font = TrueTypeFont.parse(b.build())
        let raster = GlyphRasterizer()
        let bmp = raster.rasterize(font, 1, 14.0).getOrThrow()
        @Assert(bmp.height == 2)
        var row0 = 0
        var row1 = 0
        for (x in 0..bmp.width) {
            row0 += Int64(bmp.pixel(x, 0).alpha)
            row1 += Int64(bmp.pixel(x, 1).alpha)
        }
        @Assert(row0 > 0 && row1 > 0)
    }

    @TestCase
    public func glyphCacheLimits(): Unit {
        let cache = GlyphCache(maxBytes: 800)
        let k1 = cache.key(1, 1, 64)
        let k2 = cache.key(1, 2, 64)
        let k3 = cache.key(1, 3, 64)
        let b1 = Bitmap(10, 10)
        let b2 = Bitmap(10, 10)
        let b3 = Bitmap(10, 10)
        @Assert(cache.lookup(k1).isNone())
        cache.store(k1, b1)
        cache.store(k2, b2)
        @Assert(cache.lookup(k1).isSome())
        @Assert(cache.usedBytes() == 800)
        cache.store(k3, b3)
        @Assert(cache.usedBytes() <= 800)
        @Assert(cache.lookup(k1).isNone())
        @Assert(cache.lookup(k2).isSome())
        @Assert(cache.hits() >= 1 && cache.misses() >= 1)

        let tiny = GlyphCache(maxBytes: 100)
        tiny.store(tiny.key(1, 1, 64), Bitmap(10, 10))
        @Assert(tiny.usedBytes() == 0 && tiny.lookup(tiny.key(1, 1, 64)).isNone())

        cache.clear()
        @Assert(cache.usedBytes() == 0 && cache.size() == 0)
    }

    @TestCase
    public func textRunBuilderPlacement(): Unit {
        let reg = FontRegistry()
        let face = reg.register(TrueTypeFont.parse(makeBasicFont()), "Sans")
        let style = TextStyle("Sans", 100.0, lineHeight: 1.5)
        let layoutEngine = TextLayout()
        let cache = GlyphCache()
        let builder = TextRunBuilder(reg, cache: cache)
        let layout = layoutEngine.layout("AB", style, reg)
        let runs = builder.build(layout, 10.0, 20.0, Color.RED)
        @Assert(runs.size == 1)
        let glyphs = runs[0].glyphs
        @Assert(glyphs.size == 2)
        @Assert(glyphs[0].bitmap.isSome() && glyphs[1].bitmap.isSome())
        @Assert(close(glyphs[0].x, 20.0) && close(glyphs[0].y, 30.0))
        @Assert(close(glyphs[0].advance, 50.0))
        @Assert(close(glyphs[1].x, 60.0) && close(glyphs[1].y, 30.0))
        @Assert(close(glyphs[1].advance, 50.0))
        @Assert(cache.rasterizedCount == 2)
        @Assert(runs[0].color.red == Color.RED.red)

        // 多行与空行
        let multi = layoutEngine.layout("A\n\nB", style, reg)
        let multiRuns = builder.build(multi, 10.0, 20.0, Color.BLACK)
        @Assert(multiRuns.size == 3)
        @Assert(multiRuns[1].glyphs.size == 0)
        @Assert(close(multiRuns[2].glyphs[0].x, 10.0))
        @Assert(close(multiRuns[2].glyphs[0].y, 30.0 + 300.0))
        // 缓存命中：再建一次不增加栅格化数
        let before = cache.rasterizedCount
        let again = builder.build(layout, 10.0, 20.0, Color.BLUE)
        @Assert(cache.rasterizedCount == before)
        @Assert(close(again[0].glyphs[0].x, 20.0))

        // 缺失字形：bitmap = None，保留前进量
        let missLayout = layoutEngine.layout("AZ", style, reg)
        let missRuns = builder.build(missLayout, 0.0, 0.0, Color.BLACK)
        @Assert(missRuns[0].glyphs.size == 2)
        @Assert(missRuns[0].glyphs[1].bitmap.isNone())
        @Assert(close(missRuns[0].glyphs[1].advance, 60.0))

        // 未登记 fontId 防御：解析后字体存在于 registry，这里只检查基础路径
        @Assert(face.id >= 1)
    }

    @TestCase
    public func integrationWithGfxCanvas(): Unit {
        let reg = FontRegistry()
        reg.register(TrueTypeFont.parse(makeBasicFont()), "Sans")
        let style = TextStyle("Sans", 100.0)
        let layout = TextLayout().layout("AB", style, reg)
        let runs = TextRunBuilder(reg).build(layout, 0.0, 0.0, Color.RED)
        let canvas = Canvas()
        canvas.fillRect(Rect(0.0, 0.0, 120.0, 120.0), Brush.solid(Color.WHITE))
        canvas.drawText(runs[0])
        let scene = canvas.build()
        let target = Bitmap(120, 120)
        let stats = CpuRasterizer().render(scene, target)
        @Assert(stats.skippedGlyphs == 0)
        // 字形 A 的位图原点 (10, 10)，中心像素应为红色
        let p = target.pixel(30, 50)
        @Assert(p.red >= 200 && p.green <= 60 && p.blue <= 60)
        let bg = target.pixel(5, 5)
        @Assert(bg.red == 255 && bg.green == 255 && bg.blue == 255)

        // 缺失字形计入 skippedGlyphs
        let missLayout = TextLayout().layout("AZ", style, reg)
        let missRuns = TextRunBuilder(reg).build(missLayout, 0.0, 0.0, Color.BLACK)
        let canvas2 = Canvas()
        canvas2.drawText(missRuns[0])
        let target2 = Bitmap(160, 120)
        let stats2 = CpuRasterizer().render(canvas2.build(), target2)
        @Assert(stats2.skippedGlyphs == 1)
    }
}
