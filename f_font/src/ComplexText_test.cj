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
import fountain::f_font.engine.TextEngine
import fountain::f_font.layout.*
import fountain::f_gfx.geom.Color

func encodeGsubSingleLigature(firstGlyph: Int64, components: Array<Int64>, ligGlyph: Int64): Array<Byte> {
    let w = ByteWriter()
    w.u32(0x00010000)
    w.u16(10)
    w.u16(12)
    w.u16(14)
    // ScriptList (empty)
    w.u16(0)
    // FeatureList (empty)
    w.u16(0)
    // LookupList
    w.u16(1)
    w.u16(4)
    // Lookup type 4
    w.u16(4)
    w.u16(0)
    w.u16(1)
    w.u16(8)
    // LigatureSubst format 1
    let ligSetCount = 1
    let ligSetOff = 6 + ligSetCount * 2
    let ligOffInSet = 4
    let compCount = components.size + 1
    let covOff = ligSetOff + 2 + 2 + 2 + compCount * 2
    w.u16(1)
    w.u16(covOff)
    w.u16(ligSetCount)
    w.u16(ligSetOff)
    // LigatureSet
    w.u16(1)
    w.u16(ligOffInSet)
    // Ligature
    w.u16(ligGlyph)
    w.u16(compCount)
    for (c in components) { w.u16(c) }
    // Coverage format 1
    w.u16(1)
    w.u16(1)
    w.u16(firstGlyph)
    w.toArray()
}

func makeLigatureFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 300.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 700.0, 700.0)))
    b.advance(0, 600).advance(1, 400).advance(2, 300).advance(3, 700)
    b.map(0x66, 1).map(0x69, 2)
    b.gsubTable = encodeGsubSingleLigature(1, [2], 3)
    b.build()
}

func makeBidiFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 600.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 600.0, 700.0)))
    b.advance(0, 600).advance(1, 500).advance(2, 600).advance(3, 600)
    b.map(0x41, 1).map(0x5D0, 2).map(0x5D1, 3)
    b.build()
}

func makeColumnFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.blank())
    b.advance(0, 600).advance(1, 500).advance(2, 500).advance(3, 500)
    b.map(0x41, 1).map(0x42, 2).map(0x43, 3)
    b.build()
}

@Test
public class ComplexTextTest {
    @TestCase
    public func gsubLigatureLongestMatch(): Unit {
        let engine = TextEngine()
        engine.register(makeLigatureFont(), "Lig")
        let style = TextStyle("Lig", 100.0)
        let shaped = engine.shape("fi", style)
        @Assert(shaped.glyphs.size == 1)
        @Assert(shaped.glyphs[0].glyphId == 3 && shaped.glyphs[0].cluster == 0)
        @Assert(close(shaped.glyphs[0].xAdvance, 70.0) && close(shaped.width, 70.0))
        // 不匹配连字时保持两字形
        let plain = engine.shape("ff", style)
        @Assert(plain.glyphs.size == 2)
        let lay = engine.layout("fi", style)
        @Assert(lay.lines.size == 1 && lay.lines[0].glyphs.size == 1 && close(lay.width, 70.0))
    }

    @TestCase
    public func bidiRunsVisualOrder(): Unit {
        let engine = TextEngine()
        engine.register(makeBidiFont(), "Bidi")
        let style = TextStyle("Bidi", 100.0)
        let ltr = engine.layout("Aאב", style)
        @Assert(!ltr.baseRtl)
        let g1 = ltr.lines[0].glyphs
        @Assert(g1.size == 3)
        @Assert(g1[0].codePoint == 0x41 && g1[1].codePoint == 0x5D1 && g1[2].codePoint == 0x5D0)
        @Assert(g1[0].cluster == 0 && g1[1].cluster == 2 && g1[2].cluster == 1)
        @Assert(close(ltr.width, 170.0))
        let rtl = engine.layout("אבA", style)
        @Assert(rtl.baseRtl)
        let g2 = rtl.lines[0].glyphs
        @Assert(g2.size == 3)
        @Assert(g2[0].codePoint == 0x41 && g2[1].codePoint == 0x5D1 && g2[2].codePoint == 0x5D0)
        @Assert(g2[0].cluster == 2 && g2[1].cluster == 1 && g2[2].cluster == 0)
    }

    @TestCase
    public func verticalLayoutAndGlyphPositions(): Unit {
        let engine = TextEngine()
        engine.register(makeColumnFont(), "Col")
        let style = TextStyle("Col", 20.0, lineHeight: 1.5, writingMode: WritingMode.Vertical)
        let lay = engine.layout("AB\nC", style)
        @Assert(lay.writingMode.toString() == "Vertical")
        @Assert(lay.lines.size == 2)
        @Assert(close(lay.width, 60.0) && close(lay.height, 40.0))
        let runs = engine.buildRuns(lay, 10.0, 5.0, Color.BLACK)
        @Assert(runs.size == 2)
        // 第一列（AB）在右侧 x=40；第二列（C）在左侧 x=10
        @Assert(runs[0].glyphs.size == 2 && runs[1].glyphs.size == 1)
        @Assert(close(runs[0].glyphs[0].x, 40.0) && close(runs[1].glyphs[0].x, 10.0))
        @Assert(runs[0].glyphs[1].y > runs[0].glyphs[0].y)
    }
}

func writeTag(w: ByteWriter, tag: String): Unit {
    let b = tag.toArray()
    for (i in 0..4) {
        w.u8(if (i < b.size) { Int64(b[i]) } else { 0 })
    }
}

func encodeSingleSubstLookup(fromGlyph: Int64, toGlyph: Int64): Array<Byte> {
    let w = ByteWriter()
    w.u16(1)
    w.u16(0)
    w.u16(1)
    w.u16(8)
    w.u16(1)
    w.u16(6)
    w.i16(toGlyph - fromGlyph)
    w.u16(1)
    w.u16(1)
    w.u16(fromGlyph)
    w.toArray()
}

func encodeLigatureLookup(firstGlyph: Int64, component: Int64, ligGlyph: Int64): Array<Byte> {
    let w = ByteWriter()
    w.u16(4)
    w.u16(0)
    w.u16(1)
    w.u16(8)
    w.u16(1)
    w.u16(18)
    w.u16(1)
    w.u16(8)
    w.u16(1)
    w.u16(4)
    w.u16(ligGlyph)
    w.u16(2)
    w.u16(component)
    w.u16(1)
    w.u16(1)
    w.u16(firstGlyph)
    w.toArray()
}

func encodeGsubWithFeatures(): Array<Byte> {
    let l0 = encodeSingleSubstLookup(1, 5)
    let l1 = encodeSingleSubstLookup(4, 6)
    let l2 = encodeLigatureLookup(1, 2, 3)
    let lookupCount = 3
    let lookupListSize = 2 + lookupCount * 2 + l0.size + l1.size + l2.size
    let scriptListOff = 10
    let scriptListSize = 20
    let featureListOff = scriptListOff + scriptListSize
    let featureListSize = 2 + 2 * 6 + 6 + 8
    let lookupListOff = featureListOff + featureListSize
    let w = ByteWriter()
    w.u32(0x00010000)
    w.u16(scriptListOff)
    w.u16(featureListOff)
    w.u16(lookupListOff)
    w.u16(1)
    writeTag(w, "latn")
    w.u16(8)
    w.u16(4)
    w.u16(0)
    w.u16(0)
    w.u16(0xFFFF)
    w.u16(1)
    w.u16(1)
    w.u16(2)
    writeTag(w, "salt")
    w.u16(14)
    writeTag(w, "liga")
    w.u16(20)
    w.u16(0)
    w.u16(1)
    w.u16(0)
    w.u16(0)
    w.u16(2)
    w.u16(1)
    w.u16(2)
    w.u16(lookupCount)
    w.u16(8)
    w.u16(8 + l0.size)
    w.u16(8 + l0.size + l1.size)
    w.bytes(l0)
    w.bytes(l1)
    w.bytes(l2)
    let out = w.toArray()
    if (out.size != lookupListOff + lookupListSize) {
        throw FontException(InvalidArgument, "GSUB 测试表长度不一致：${out.size} vs ${lookupListOff + lookupListSize}")
    }
    out
}

func makeFeatureGsubFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 300.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 700.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 500.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 250.0, 700.0)))
    b.advance(0, 600).advance(1, 400).advance(2, 300).advance(3, 700)
    b.advance(4, 400).advance(5, 500).advance(6, 250)
    b.map(0x66, 1).map(0x69, 2).map(0x64, 4)
    b.gsubTable = encodeGsubWithFeatures()
    b.build()
}

func makeBidiLatinFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 600.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 600.0, 700.0)))
    b.advance(0, 600).advance(1, 500).advance(2, 500).advance(3, 600).advance(4, 600)
    b.map(0x41, 1).map(0x42, 2).map(0x5D0, 3).map(0x5D1, 4)
    b.build()
}

func makeVerticalMetricsFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.advance(0, 500).advance(1, 500).advance(2, 500)
    b.verticalAdvance(0, 500).verticalAdvance(1, 300).verticalAdvance(2, 1600)
    b.map(0x41, 1)
    b.map(0x4E2D, 2)
    b.build()
}

@Test
public class ComplexTextAdvancedTest {
    @TestCase
    public func gsubFeatureFilteringAndSingleSubstitution(): Unit {
        let engine = TextEngine()
        engine.register(makeFeatureGsubFont(), "Feat")
        let style = TextStyle("Feat", 100.0)
        let fi = engine.shape("fi", style)
        @Assert(fi.glyphs.size == 1 && fi.glyphs[0].glyphId == 3 && close(fi.glyphs[0].xAdvance, 70.0))
        let f = engine.shape("f", style)
        @Assert(f.glyphs.size == 1 && f.glyphs[0].glyphId == 1 && close(f.glyphs[0].xAdvance, 40.0))
        let d = engine.shape("d", style)
        @Assert(d.glyphs.size == 1 && d.glyphs[0].glyphId == 6 && close(d.glyphs[0].xAdvance, 25.0))
    }

    @TestCase
    public func bidiExplicitEmbeddingAndOverride(): Unit {
        let engine = TextEngine()
        engine.register(makeBidiLatinFont(), "BidiLat")
        let style = TextStyle("BidiLat", 100.0)
        let rle = Rune(0x202B).toString()
        let pdf = Rune(0x202C).toString()
        let rlo = Rune(0x202E).toString()
        let lay = engine.layout("A" + rle + "Aאב" + pdf + "B", style)
        let g = lay.lines[0].glyphs
        @Assert(g.size == 5)
        @Assert(g[0].codePoint == 0x41 && g[1].codePoint == 0x5D1 && g[2].codePoint == 0x5D0 &&
            g[3].codePoint == 0x41 && g[4].codePoint == 0x42)
        @Assert(g[0].cluster == 0 && g[1].cluster == 4 && g[2].cluster == 3 && g[3].cluster == 2 &&
            g[4].cluster == 6)
        let lay2 = engine.layout("A" + rlo + "AB" + pdf + "B", style)
        let g2 = lay2.lines[0].glyphs
        @Assert(g2.size == 4)
        @Assert(g2[0].codePoint == 0x41 && g2[1].codePoint == 0x42 && g2[2].codePoint == 0x41 &&
            g2[3].codePoint == 0x42)
        @Assert(g2[0].cluster == 0 && g2[1].cluster == 3 && g2[2].cluster == 2 && g2[3].cluster == 5)
    }

    @TestCase
    public func verticalVmtxMetricsAndGlyphRotation(): Unit {
        let engine = TextEngine()
        engine.register(makeVerticalMetricsFont(), "Vert")
        let lay = engine.layout("A中", TextStyle("Vert", 20.0, writingMode: WritingMode.Vertical))
        @Assert(close(lay.width, 24.0) && close(lay.height, 38.0))
        let lay2 = engine.layout("A\n中", TextStyle("Vert", 20.0, lineHeight: 1.0, writingMode: WritingMode.Vertical))
        @Assert(close(lay2.height, 32.0))
        let runs = engine.buildRuns(lay2, 0.0, 0.0, Color.BLACK)
        @Assert(runs.size == 2)
        let latin = runs[0].glyphs[0].bitmap.getOrThrow()
        let cjk = runs[1].glyphs[0].bitmap.getOrThrow()
        @Assert(latin.width > latin.height && cjk.height > cjk.width)
    }
}
