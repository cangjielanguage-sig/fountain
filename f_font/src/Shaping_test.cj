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
import fountain::f_font.font.*
import fountain::f_font.shape.*

func makeCjkFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 900.0, 900.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 900.0, 900.0)))
    b.advance(0, 1000).advance(1, 1000).advance(2, 1000)
    b.map(0x4E2D, 1).map(0x6587, 2)
    b.build()
}

func makeKernFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.includeKern = true
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.advance(0, 600).advance(1, 500).advance(2, 500)
    b.map(0x41, 1).map(0x42, 2)
    b.kern(1, 2, -50)
    b.build()
}

@Test
public class ShapingTest {
    @TestCase
    public func registryRegisterResolve(): Unit {
        let bytes = makeBasicFont()
        let font1 = TrueTypeFont.parse(bytes)
        let font2 = TrueTypeFont.parse(bytes)
        let font3 = TrueTypeFont.parse(bytes)
        let reg = FontRegistry()
        let f300 = reg.register(font1, "Sans", weight: 300)
        let f400 = reg.register(font2, "Sans", weight: 400)
        let f700 = reg.register(font3, "Sans", weight: 700)
        @Assert(f300.id != f400.id && f400.id != f700.id)
        @Assert(reg.resolve("Sans", weight: 600).getOrThrow().id == f700.id)
        @Assert(reg.resolve("Sans", weight: 350).getOrThrow().id == f400.id)
        // 差值相同取更大字重：weight 500 → 400 与 700 差值 100 vs 200? 用 550：与 400 差 150，与 700 差 150 → 取 700
        @Assert(reg.resolve("Sans", weight: 550).getOrThrow().id == f700.id)
        // 斜体缺失回退同族正体
        let italic = reg.resolve("Sans", weight: 400, slant: FontSlant.Italic)
        @Assert(italic.isSome() && italic.getOrThrow().id == f400.id)
        @Assert(reg.resolve("Unknown").isNone())
        // 非法元数据
        expectFontError({ => reg.register(TrueTypeFont.parse(bytes), "", weight: 400) }, "InvalidArgument")
        expectFontError({ => reg.register(TrueTypeFont.parse(bytes), "X", weight: 0) }, "InvalidArgument")
    }

    @TestCase
    public func fallbackChainAndMissingGlyph(): Unit {
        let reg = FontRegistry()
        let latin = reg.register(TrueTypeFont.parse(makeBasicFont()), "Latin")
        let cjk = reg.register(TrueTypeFont.parse(makeCjkFont()), "CJK")
        reg.setDefaultFallback(["CJK"])
        let chain = reg.resolveChain("Latin")
        @Assert(chain.size == 2 && chain[0].id == latin.id && chain[1].id == cjk.id)
        let shaper = BasicShaper()
        let style = TextStyle("Latin", 100.0)
        let shaped = shaper.shape("A中文", style, reg)
        @Assert(shaped.glyphs.size == 3)
        @Assert(shaped.glyphs[0].fontId == latin.id && shaped.glyphs[0].glyphId == 1 && !shaped.glyphs[0].missing)
        @Assert(shaped.glyphs[1].fontId == cjk.id && shaped.glyphs[1].glyphId == 1)
        @Assert(shaped.glyphs[2].fontId == cjk.id && shaped.glyphs[2].glyphId == 2)
        @Assert(shaped.missingCount == 0)
        // 前进宽度：A=500*0.1=50，中=1000*0.1=100
        @Assert(close(shaped.glyphs[0].xAdvance, 50.0))
        @Assert(close(shaped.glyphs[1].xAdvance, 100.0))
        @Assert(close(shaped.width, 250.0))

        // 全部缺失：使用主字体 .notdef 并标记
        let reg2 = FontRegistry()
        let onlyLatin = reg2.register(TrueTypeFont.parse(makeBasicFont()), "Latin")
        let missing = shaper.shape("中", style, reg2)
        @Assert(missing.glyphs[0].missing)
        @Assert(missing.glyphs[0].glyphId == 0)
        @Assert(missing.glyphs[0].fontId == onlyLatin.id)
        @Assert(close(missing.glyphs[0].xAdvance, 60.0))
        @Assert(missing.missingCount == 1)

        // 回退顺序：多个回退字体都有该码点时取靠前者
        let reg3 = FontRegistry()
        reg3.register(TrueTypeFont.parse(makeBasicFont()), "Latin")
        let cjkA = reg3.register(TrueTypeFont.parse(makeCjkFont()), "CJK-A")
        reg3.register(TrueTypeFont.parse(makeCjkFont()), "CJK-B")
        reg3.setFamilyFallback("Latin", ["CJK-A", "CJK-B"])
        let r3 = shaper.shape("中", style, reg3)
        @Assert(r3.glyphs[0].fontId == cjkA.id)
    }

    @TestCase
    public func basicShaperAdvancesKerningAndStyle(): Unit {
        let reg = FontRegistry()
        reg.register(TrueTypeFont.parse(makeBasicFont()), "Sans")
        let shaper = BasicShaper()
        let style = TextStyle("Sans", 100.0)
        let shaped = shaper.shape("AB", style, reg)
        @Assert(shaped.glyphs.size == 2)
        @Assert(shaped.glyphs[0].cluster == 0 && shaped.glyphs[1].cluster == 1)
        @Assert(shaped.glyphs[0].codePoint == 65 && shaped.glyphs[1].codePoint == 66)
        @Assert(close(shaped.glyphs[0].xAdvance, 50.0))
        @Assert(close(shaped.glyphs[1].xAdvance, 50.0))
        @Assert(close(shaped.width, 100.0))
        @Assert(close(shaped.ascent, 80.0))
        @Assert(close(shaped.descent, 20.0))
        @Assert(shaped.glyphs[0].xOffset == 0.0 && shaped.glyphs[0].yOffset == 0.0)

        // 字母间距
        let spaced = shaper.shape("AB", TextStyle("Sans", 100.0, letterSpacing: 5.0), reg)
        @Assert(close(spaced.glyphs[0].xAdvance, 55.0))
        @Assert(close(spaced.width, 110.0))

        // kerning
        let regK = FontRegistry()
        regK.register(TrueTypeFont.parse(makeKernFont()), "Kern")
        let kerned = shaper.shape("AB", TextStyle("Kern", 100.0), regK)
        @Assert(close(kerned.glyphs[0].xAdvance, 45.0))
        @Assert(close(kerned.glyphs[1].xAdvance, 50.0))
        @Assert(close(kerned.width, 95.0))

        // 未登记族 → InvalidArgument
        expectFontError({ => shaper.shape("A", TextStyle("Nope", 16.0), reg) }, "InvalidArgument")
    }

    @TestCase
    public func styleValidation(): Unit {
        expectFontError({ => TextStyle("Sans", 0.0) }, "InvalidArgument")
        expectFontError({ => TextStyle("Sans", -1.0) }, "InvalidArgument")
        expectFontError({ => TextStyle("Sans", 16.0, letterSpacing: -0.5) }, "InvalidArgument")
        expectFontError({ => TextStyle("Sans", 16.0, lineHeight: 0.0) }, "InvalidArgument")
        expectFontError({ => TextStyle("Sans", 16.0, weight: 0) }, "InvalidArgument")
        let ok = TextStyle("Sans", 16.0, weight: 600, slant: FontSlant.Italic, letterSpacing: 1.0, lineHeight: 1.5)
        @Assert(ok.fontSizePx == 16.0 && ok.weight == 600 && ok.letterSpacing == 1.0)
    }
}

func close(a: Float64, b: Float64): Bool {
    let d = a - b
    (if (d < 0.0) { -d } else { d }) < 1e-6
}
