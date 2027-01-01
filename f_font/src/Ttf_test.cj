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
import fountain::f_font.ttf.*

@Test
public class TtfTest {
    @TestCase
    public func parseAndRejectBadInput(): Unit {
        let font = makeBasicFont()
        let parsed = TrueTypeFont.parse(font)
        @Assert(parsed.unitsPerEm() == 1000)
        @Assert(parsed.glyphCount() == 4)

        let short = Array<Byte>(8, repeat: 0)
        expectFontError({ => TrueTypeFont.parse(short) }, "InvalidFont")

        let badMagic = copyBytes(font)
        badMagic[0] = 0xDE
        badMagic[1] = 0xAD
        badMagic[2] = 0xBE
        badMagic[3] = 0xEF
        expectFontError({ => TrueTypeFont.parse(badMagic) }, "InvalidFont")

        let ttc = copyBytes(font)
        ttc[0] = 0x74
        ttc[1] = 0x74
        ttc[2] = 0x63
        ttc[3] = 0x66
        expectFontError({ => TrueTypeFont.parse(ttc) }, "Unsupported")

        let woff = copyBytes(font)
        woff[0] = 0x77
        woff[1] = 0x4F
        woff[2] = 0x46
        woff[3] = 0x46
        expectFontError({ => TrueTypeFont.parse(woff) }, "Unsupported")

        let otto = copyBytes(font)
        otto[0] = 0x4F
        otto[1] = 0x54
        otto[2] = 0x54
        otto[3] = 0x4F
        expectFontError({ => TrueTypeFont.parse(otto) }, "Unsupported")

        // 破坏 glyf 表 tag → 缺少必需表
        let missing = copyBytes(font)
        let numTables = Int64(missing[4]) * 256 + Int64(missing[5])
        for (i in 0..numTables) {
            let rec = 12 + i * 16
            if (missing[rec] == UInt8(ord("g")) && missing[rec + 1] == UInt8(ord("l")) &&
                missing[rec + 2] == UInt8(ord("y")) && missing[rec + 3] == UInt8(ord("f"))) {
                missing[rec] = UInt8(ord("x"))
            }
        }
        expectFontError({ => TrueTypeFont.parse(missing) }, "InvalidFont")
    }

    @TestCase
    public func cmapFormats(): Unit {
        let f4 = TrueTypeFont.parse(makeBasicFont(longLoca: false, cmapFormat: 4))
        @Assert(f4.glyphIndex(0x41) == Some(1))
        @Assert(f4.glyphIndex(0x42) == Some(2))
        @Assert(f4.glyphIndex(0x20) == Some(3))
        @Assert(f4.glyphIndex(0x43).isNone())
        @Assert(f4.glyphIndex(0x10FFFF).isNone())
        @Assert(f4.glyphIndex(-1).isNone())

        let f12 = TrueTypeFont.parse(makeBasicFont(cmapFormat: 12))
        @Assert(f12.glyphIndex(0x41) == Some(1))
        @Assert(f12.glyphIndex(0x42) == Some(2))
        @Assert(f12.glyphIndex(0x43).isNone())

        // cmap12 超 BMP
        let b = TtfFontBuilder()
        b.cmapFormat = 12
        b.addGlyph(TtfGlyph.blank())
        b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        b.advance(0, 500).advance(1, 500).advance(2, 500)
        b.map(0x41, 1).map(0x1F600, 2)
        let f12b = TrueTypeFont.parse(b.build())
        @Assert(f12b.glyphIndex(0x1F600) == Some(2))
        @Assert(f12b.glyphIndex(0x1F601).isNone())

        // cmap4 + glyphIdArray
        let b2 = TtfFontBuilder()
        b2.cmapFormat = 4
        b2.useGlyphIdArray = true
        b2.addGlyph(TtfGlyph.blank())
        b2.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        b2.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        b2.advance(0, 500).advance(1, 500).advance(2, 500)
        b2.map(0x41, 1).map(0x43, 2)
        let f4b = TrueTypeFont.parse(b2.build())
        @Assert(f4b.glyphIndex(0x41) == Some(1))
        @Assert(f4b.glyphIndex(0x42).isNone())
        @Assert(f4b.glyphIndex(0x43) == Some(2))

        // 符号子表与 Unicode 子表并存：优先 Unicode（平台 3 编码 1）
        let bd = TtfFontBuilder()
        bd.addGlyph(TtfGlyph.blank())
        bd.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        bd.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        bd.advance(0, 500).advance(1, 500).advance(2, 500)
        bd.mapSymbol(0x41, 2).map(0x41, 1)
        let dual = TrueTypeFont.parse(bd.build())
        @Assert(dual.glyphIndex(0x41) == Some(1))

        // 不支持的 cmap 格式
        let b3 = TtfFontBuilder()
        b3.cmapFormat = 6
        b3.addGlyph(TtfGlyph.blank())
        b3.map(0x41, 0)
        expectFontError({ => TrueTypeFont.parse(b3.build()) }, "Unsupported")
    }

    @TestCase
    public func metricsHmtxKernAndOs2(): Unit {
        let font = makeBasicFont()
        let parsed = TrueTypeFont.parse(font)
        @Assert(parsed.advanceWidth(0) == 600.0)
        @Assert(parsed.advanceWidth(1) == 500.0)
        @Assert(parsed.advanceWidth(3) == 250.0)
        expectFontError({ => parsed.advanceWidth(4) }, "InvalidFont")
        expectFontError({ => parsed.advanceWidth(-1) }, "InvalidFont")

        let m = parsed.metrics()
        @Assert(m.unitsPerEm == 1000 && m.ascent == 800.0 && m.descent == 200.0 && m.lineGap == 0.0)
        @Assert(m.xHeight == Some(500.0) && m.capHeight == Some(700.0))

        // hmtx 尾部复用
        let b = TtfFontBuilder()
        b.hMetricsCount = 2
        b.addGlyph(TtfGlyph.blank())
        b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        b.advance(0, 600).advance(1, 450)
        let tail = TrueTypeFont.parse(b.build())
        @Assert(tail.advanceWidth(0) == 600.0)
        @Assert(tail.advanceWidth(1) == 450.0)
        @Assert(tail.advanceWidth(2) == 450.0)

        // 无 OS/2
        let bNoOs2 = TtfFontBuilder()
        bNoOs2.includeOs2 = false
        bNoOs2.addGlyph(TtfGlyph.blank())
        let noOs2 = TrueTypeFont.parse(bNoOs2.build())
        @Assert(noOs2.metrics().xHeight.isNone())
        @Assert(noOs2.metrics().capHeight.isNone())

        // kern 表
        let bk = TtfFontBuilder()
        bk.includeKern = true
        bk.addGlyph(TtfGlyph.blank())
        bk.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        bk.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        bk.advance(0, 500).advance(1, 500).advance(2, 500)
        bk.kern(1, 2, -50)
        let kerned = TrueTypeFont.parse(bk.build())
        @Assert(kerned.kern(1, 2) == -50.0)
        @Assert(kerned.kern(1, 1) == 0.0)
        @Assert(kerned.kern(-1, 2) == 0.0)
        @Assert(parsed.kern(1, 2) == 0.0)
    }

    @TestCase
    public func simpleAndCompositeOutlines(): Unit {
        let font = makeBasicFont()
        let parsed = TrueTypeFont.parse(font)
        let o1 = parsed.glyphOutline(1)
        @Assert(o1.isSome())
        let outline = o1.getOrThrow()
        @Assert(outline.contours.size == 1)
        @Assert(outline.pointCount() == 4)
        let bounds = outline.bounds.getOrThrow()
        @Assert(bounds.x == 100.0 && bounds.y == 0.0 && bounds.width == 400.0 && bounds.height == 700.0)
        // 点顺序：(100,0),(500,0),(500,700),(100,700)
        @Assert(outline.contours[0][1].x == 500.0 && outline.contours[0][3].y == 700.0)

        let blank = parsed.glyphOutline(3).getOrThrow()
        @Assert(blank.isEmpty())
        @Assert(blank.bounds.isNone())
        expectFontError({ => parsed.glyphOutline(4) }, "InvalidFont")

        // 曲线点：离线点保留 onCurve=false
        let bc = TtfFontBuilder()
        bc.addGlyph(TtfGlyph.single([
            OutlinePoint(0.0, 0.0, true),
            OutlinePoint(100.0, 200.0, false),
            OutlinePoint(200.0, 0.0, true)
        ]))
        let curveFont = TrueTypeFont.parse(bc.build())
        let curve = curveFont.glyphOutline(0).getOrThrow()
        @Assert(curve.contours[0].size == 3)
        @Assert(!curve.contours[0][1].onCurve)
        @Assert(curve.contours[0][2].onCurve)

        // 复合字形偏移
        let bcomp = TtfFontBuilder()
        bcomp.addGlyph(TtfGlyph.blank())
        bcomp.addGlyph(TtfGlyph.single(squareContour(100.0, 0.0, 400.0, 700.0)))
        bcomp.addGlyph(TtfGlyph.composite([TtfComponent(1, dx: 100.0, dy: 50.0)]))
        let compFont = TrueTypeFont.parse(bcomp.build())
        let comp = compFont.glyphOutline(2).getOrThrow()
        @Assert(comp.contours.size == 1 && comp.pointCount() == 4)
        let cb = comp.bounds.getOrThrow()
        @Assert(cb.x == 200.0 && cb.y == 50.0 && cb.width == 300.0 && cb.height == 700.0)
        @Assert(comp.contours[0][0].x == 200.0 && comp.contours[0][0].y == 50.0)

        // 复合字形缩放
        let bscale = TtfFontBuilder()
        bscale.addGlyph(TtfGlyph.blank())
        bscale.addGlyph(TtfGlyph.single(squareContour(100.0, 0.0, 400.0, 700.0)))
        bscale.addGlyph(TtfGlyph.composite([TtfComponent(1, dx: 10.0, dy: 20.0, sx: 0.5, sy: 0.5)]))
        let scaleFont = TrueTypeFont.parse(bscale.build())
        let scaled = scaleFont.glyphOutline(2).getOrThrow()
        let sb = scaled.bounds.getOrThrow()
        @Assert(sb.x == 60.0 && sb.y == 20.0 && sb.width == 150.0 && sb.height == 350.0)

        // 复合字形 2x2 变换（旋转 90°：x' = -y, y' = x）
        let brot = TtfFontBuilder()
        brot.addGlyph(TtfGlyph.blank())
        brot.addGlyph(TtfGlyph.single(squareContour(100.0, 0.0, 400.0, 700.0)))
        brot.addGlyph(TtfGlyph.composite([TtfComponent(1, a: 0.0, b: 1.0, c: -1.0, d: 0.0)]))
        let rotFont = TrueTypeFont.parse(brot.build())
        let rot = rotFont.glyphOutline(2).getOrThrow()
        let rb = rot.bounds.getOrThrow()
        @Assert(rb.x == -700.0 && rb.y == 100.0 && rb.width == 700.0 && rb.height == 300.0)

        // 循环引用 → InvalidFont
        let bcycle = TtfFontBuilder()
        bcycle.addGlyph(TtfGlyph.composite([TtfComponent(0, dx: 1.0)]))
        let cycleFont = TrueTypeFont.parse(bcycle.build())
        expectFontError({ => cycleFont.glyphOutline(0) }, "InvalidFont")

        // 递归深度上限
        let bdeep = TtfFontBuilder()
        bdeep.addGlyph(TtfGlyph.blank())
        bdeep.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 100.0, 100.0)))
        bdeep.addGlyph(TtfGlyph.composite([TtfComponent(1)]))
        bdeep.addGlyph(TtfGlyph.composite([TtfComponent(2)]))
        bdeep.addGlyph(TtfGlyph.composite([TtfComponent(3)]))
        let deepFont = TrueTypeFont.parse(bdeep.build())
        let deepOk = deepFont.glyphOutline(4)
        @Assert(deepOk.isSome())
        let lim = FontLimits(maxCompositeDepth: 2)
        let deepFont2 = TrueTypeFont.parse(bdeep.build(), limits: lim)
        expectFontError({ => deepFont2.glyphOutline(4) }, "InvalidFont")
    }

    @TestCase
    public func limitsAndMalformedGlyph(): Unit {
        let font = makeBasicFont()
        expectFontError({ => TrueTypeFont.parse(font, limits: FontLimits(maxFontBytes: 10)) }, "SizeLimit")
        expectFontError({ => TrueTypeFont.parse(font, limits: FontLimits(maxGlyphs: 2)) }, "SizeLimit")

        let parsed = TrueTypeFont.parse(font)
        let smallPoints = FontLimits(maxPointsPerGlyph: 2)
        let parsedSmall = TrueTypeFont.parse(font, limits: smallPoints)
        expectFontError({ => parsedSmall.glyphOutline(1) }, "SizeLimit")

        // cmap 段数限制（A、B、space + 哨兵段 = 4 段）
        expectFontError({ => TrueTypeFont.parse(font, limits: FontLimits(maxCmapSegments: 2)) }, "SizeLimit")

        // kern 字对数限制
        let bk = TtfFontBuilder()
        bk.includeKern = true
        bk.addGlyph(TtfGlyph.blank())
        bk.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 400.0)))
        bk.advance(0, 500).advance(1, 500)
        bk.kern(0, 1, -20)
        bk.kern(1, 0, -30)
        expectFontError({ => TrueTypeFont.parse(bk.build(), limits: FontLimits(maxKernPairs: 1)) }, "SizeLimit")

        // 损坏单字形：把 glyf 首个字形 instructionLength 改为 0xFFFF → outline 返回 None
        let bad = copyBytes(font)
        let glyfOff = findTableOffset(bad, "glyf")
        @Assert(glyfOff >= 0)
        bad[glyfOff + 12] = 0xFF
        bad[glyfOff + 13] = 0xFF
        let broken = TrueTypeFont.parse(bad)
        let brokenOutline = broken.glyphOutline(0)
        @Assert(brokenOutline.isNone())
        // 其他字形仍可解析
        @Assert(broken.glyphOutline(1).isSome())
    }
}

func ord(ch: String): Int64 {
    let bytes = ch.toArray()
    if (bytes.size == 0) { 0 } else { Int64(bytes[0]) }
}
