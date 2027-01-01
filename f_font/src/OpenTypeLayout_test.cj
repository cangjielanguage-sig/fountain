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
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_font.ttf.*
import fountain::f_font.font.*
import fountain::f_font.shape.*
import fountain::f_font.engine.TextEngine
import fountain::f_font.layout.*

class OtFeature {
    let tag: String
    let lookups: Array<Int64>

    init(tag: String, lookups: Array<Int64>) {
        this.tag = tag
        this.lookups = lookups
    }
}

class OtLang {
    let tag: String
    let features: Array<Int64>

    init(tag: String, features: Array<Int64>) {
        this.tag = tag
        this.features = features
    }
}

class OtScript {
    let tag: String
    let defaultFeatures: Array<Int64>
    let langs: Array<OtLang>

    init(tag: String, defaultFeatures: Array<Int64>, langs: Array<OtLang>) {
        this.tag = tag
        this.defaultFeatures = defaultFeatures
        this.langs = langs
    }
}

func encodeOtLangSys(features: Array<Int64>): Array<Byte> {
    let w = ByteWriter()
    w.u16(0)
    w.u16(0xFFFF)
    w.u16(features.size)
    for (f in features) { w.u16(f) }
    w.toArray()
}

func encodeOtLookup(lookupType: Int64, subtables: Array<Array<Byte>>): Array<Byte> {
    let w = ByteWriter()
    w.u16(lookupType)
    w.u16(0)
    w.u16(subtables.size)
    var off = 6 + subtables.size * 2
    for (st in subtables) {
        w.u16(off)
        off += st.size
    }
    for (st in subtables) { w.bytes(st) }
    w.toArray()
}

func encodeOtLayout(features: Array<OtFeature>, scripts: Array<OtScript>, lookups: Array<Array<Byte>>): Array<Byte> {
    let fw = ByteWriter()
    fw.u16(features.size)
    var fOff = 2 + features.size * 6
    for (f in features) {
        writeTag(fw, f.tag)
        fw.u16(fOff)
        fOff += 4 + f.lookups.size * 2
    }
    for (f in features) {
        fw.u16(0)
        fw.u16(f.lookups.size)
        for (l in f.lookups) { fw.u16(l) }
    }
    let scriptTables = ArrayList<Array<Byte>>()
    for (s in scripts) {
        let tb = ByteWriter()
        let hasDef = s.defaultFeatures.size > 0
        let hdr = 4 + s.langs.size * 6
        let defTable = encodeOtLangSys(s.defaultFeatures)
        var cur = hdr
        var defOff = 0
        if (hasDef) {
            defOff = cur
            cur += defTable.size
        }
        let langTables = ArrayList<Array<Byte>>()
        let langOffs = ArrayList<Int64>()
        for (lg in s.langs) {
            let enc = encodeOtLangSys(lg.features)
            langOffs.add(cur)
            cur += enc.size
            langTables.add(enc)
        }
        tb.u16(defOff)
        tb.u16(s.langs.size)
        for (i in 0..s.langs.size) {
            writeTag(tb, s.langs[i].tag)
            tb.u16(langOffs[i])
        }
        if (hasDef) { tb.bytes(defTable) }
        for (t in langTables) { tb.bytes(t) }
        scriptTables.add(tb.toArray())
    }
    let sw = ByteWriter()
    sw.u16(scripts.size)
    var sOff = 2 + scripts.size * 6
    for (i in 0..scripts.size) {
        writeTag(sw, scripts[i].tag)
        sw.u16(sOff)
        sOff += scriptTables[i].size
    }
    for (t in scriptTables) { sw.bytes(t) }
    let lw = ByteWriter()
    lw.u16(lookups.size)
    var lOff = 2 + lookups.size * 2
    for (lk in lookups) {
        lw.u16(lOff)
        lOff += lk.size
    }
    for (lk in lookups) { lw.bytes(lk) }
    let w = ByteWriter()
    w.u32(0x00010000)
    let scriptOff = 10
    let featureOff = scriptOff + sw.size()
    let lookupOff = featureOff + fw.size()
    w.u16(scriptOff)
    w.u16(featureOff)
    w.u16(lookupOff)
    w.bytes(sw.toArray())
    w.bytes(fw.toArray())
    w.bytes(lw.toArray())
    w.toArray()
}

func encodeSingleSubstSubtable(fromGlyph: Int64, toGlyph: Int64): Array<Byte> {
    let w = ByteWriter()
    w.u16(1)
    w.u16(6)
    w.i16(toGlyph - fromGlyph)
    w.u16(1)
    w.u16(1)
    w.u16(fromGlyph)
    w.toArray()
}

func gposValueRecordSize(vf: Int64): Int64 {
    var n: Int64 = 0
    for (b in 0..8) {
        if (((vf >> b) & 1) != 0) { n += 2 }
    }
    n
}

func writeGposValueRecord(w: ByteWriter, vf: Int64, vals: Array<Int64>): Unit {
    if ((vf & 1) != 0) { w.i16(vals[0]) }
    if ((vf & 2) != 0) { w.i16(vals[1]) }
    if ((vf & 4) != 0) { w.i16(vals[2]) }
    if ((vf & 8) != 0) { w.i16(vals[3]) }
}

func encodeGposPairFormat1(vf1: Int64, vf2: Int64, firstGlyph: Int64, secondGlyph: Int64, vals1: Array<Int64>,
    vals2: Array<Int64>): Array<Byte> {
    let w = ByteWriter()
    let size1 = gposValueRecordSize(vf1)
    let size2 = gposValueRecordSize(vf2)
    let covOffset = 12 + 2 + 2 + size1 + size2
    w.u16(1)
    w.u16(covOffset)
    w.u16(vf1)
    w.u16(vf2)
    w.u16(1)
    w.u16(12)
    w.u16(1)
    w.u16(secondGlyph)
    writeGposValueRecord(w, vf1, vals1)
    writeGposValueRecord(w, vf2, vals2)
    w.u16(1)
    w.u16(1)
    w.u16(firstGlyph)
    w.toArray()
}

func encodeClassDef1(startGlyph: Int64, classes: Array<Int64>): Array<Byte> {
    let w = ByteWriter()
    w.u16(1)
    w.u16(startGlyph)
    w.u16(classes.size)
    for (c in classes) { w.u16(c) }
    w.toArray()
}

func encodeGposPairFormat2(vf1: Int64, vf2: Int64, coverage: Array<Int64>, cd1Start: Int64, cd1Classes: Array<Int64>,
    cd2Start: Int64, cd2Classes: Array<Int64>, class1Count: Int64, class2Count: Int64,
    matrix: Array<Array<Int64>>): Array<Byte> {
    let size1 = gposValueRecordSize(vf1)
    let size2 = gposValueRecordSize(vf2)
    let recSize = size1 + size2
    let cd1 = encodeClassDef1(cd1Start, cd1Classes)
    let cd2 = encodeClassDef1(cd2Start, cd2Classes)
    let cov = ByteWriter()
    cov.u16(1)
    cov.u16(coverage.size)
    for (g in coverage) { cov.u16(g) }
    let covBytes = cov.toArray()
    let matrixSize = class1Count * class2Count * recSize
    let cd1Off = 16 + matrixSize
    let cd2Off = cd1Off + cd1.size
    let covOff = cd2Off + cd2.size
    let w = ByteWriter()
    w.u16(2)
    w.u16(covOff)
    w.u16(vf1)
    w.u16(vf2)
    w.u16(cd1Off)
    w.u16(cd2Off)
    w.u16(class1Count)
    w.u16(class2Count)
    let zeroVals: Array<Int64> = [0, 0, 0, 0]
    for (cell in matrix) {
        writeGposValueRecord(w, vf1, cell)
        if (vf2 != 0) { writeGposValueRecord(w, vf2, zeroVals) }
    }
    w.bytes(cd1)
    w.bytes(cd2)
    w.bytes(covBytes)
    w.toArray()
}

func encodeGposExtension(innerType: Int64, innerSubtable: Array<Byte>): Array<Byte> {
    let w = ByteWriter()
    w.u16(1)
    w.u16(innerType)
    w.u32(8)
    w.bytes(innerSubtable)
    w.toArray()
}

func makeOtFont(gsub: Array<Byte>, gpos: Array<Byte>, kernOnAB: Bool): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 500.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 300.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 200.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 200.0, 700.0)))
    b.advance(0, 600).advance(1, 500).advance(2, 400).advance(3, 300).advance(4, 200).advance(5, 200)
    b.map(0x41, 1).map(0x42, 2).map(0x43, 3).map(0x44, 4)
    if (gsub.size > 0) { b.gsubTable = gsub }
    if (gpos.size > 0) { b.gposTable = gpos }
    if (kernOnAB) { b.kern(1, 2, 100) }
    b.build()
}

func makeLangsysGsubFont(): Array<Byte> {
    let l0 = encodeOtLookup(1, [encodeSingleSubstSubtable(1, 4)])
    let l1 = encodeOtLookup(1, [encodeSingleSubstSubtable(1, 5)])
    let gsub = encodeOtLayout(
        [OtFeature("liga", [0]), OtFeature("calt", [1])],
        [OtScript("latn", [0], [OtLang("TRK ", [1])])],
        [l0, l1])
    makeOtFont(gsub, Array<Byte>(), false)
}

func makeVertGsubFont(): Array<Byte> {
    let l0 = encodeOtLookup(1, [encodeSingleSubstSubtable(1, 5)])
    let gsub = encodeOtLayout([OtFeature("vert", [0])], [OtScript("DFLT", [0], Array<OtLang>())], [l0])
    makeOtFont(gsub, Array<Byte>(), false)
}

func makeGposFont(lookupType: Int64, subtable: Array<Byte>, kernOnAB: Bool): Array<Byte> {
    let lookup = encodeOtLookup(lookupType, [subtable])
    let gpos = encodeOtLayout([OtFeature("kern", [0])], [OtScript("DFLT", [0], Array<OtLang>())], [lookup])
    makeOtFont(Array<Byte>(), gpos, kernOnAB)
}

func closeEnough(a: Float64, b: Float64): Bool {
    abs(a - b) < 1e-6
}

func codepoints(lay: ParagraphLayout): Array<Int64> {
    let out = ArrayList<Int64>()
    for (g in lay.lines[0].glyphs) { out.add(g.codePoint) }
    out.toArray()
}

func clusters(lay: ParagraphLayout): Array<Int64> {
    let out = ArrayList<Int64>()
    for (g in lay.lines[0].glyphs) { out.add(g.cluster) }
    out.toArray()
}

func codePointsStr(cps: Array<Int64>): String {
    let sb = StringBuilder()
    for (c in cps) {
        if (sb.toString().size > 0) { sb.append(",") }
        sb.append("U+")
        sb.append("${c}")
    }
    sb.toString()
}


func assertCps(actual: Array<Int64>, expected: Array<Int64>, label: String): Unit {
    var same = actual.size == expected.size
    if (same) {
        for (i in 0..actual.size) {
            if (actual[i] != expected[i]) { same = false }
        }
    }
    if (!same) {
        throw FontException(InvalidArgument, label + " got " + codePointsStr(actual))
    }
    @Assert(same)
}

@Test
public class OpenTypeLayoutAdvancedTest {
    @TestCase
    public func gsubScriptLanguageSystemSelection(): Unit {
        let font = TrueTypeFont.parse(makeLangsysGsubFont())
        let defTags = font.gsubFeatureTags("latn", "")
        @Assert(defTags.size == 1 && defTags[0] == "liga")
        let trkTags = font.gsubFeatureTags("latn", "TRK ")
        @Assert(trkTags.size == 1 && trkTags[0] == "calt")
        let engine = TextEngine()
        engine.registerFont(font, "Lang")
        let gDef = engine.shape("A", TextStyle("Lang", 100.0))
        @Assert(gDef.glyphs.size == 1 && gDef.glyphs[0].glyphId == 4)
        let gTrk = engine.shape("A", TextStyle("Lang", 100.0, languageTag: "TRK "))
        @Assert(gTrk.glyphs.size == 1 && gTrk.glyphs[0].glyphId == 5)
        // 显式脚本与默认回退到 latn 结果一致
        let gLatn = engine.shape("A", TextStyle("Lang", 100.0, scriptTag: "latn"))
        @Assert(gLatn.glyphs[0].glyphId == 4)
        let gUnknown = engine.shape("A", TextStyle("Lang", 100.0, scriptTag: "grek"))
        @Assert(gUnknown.glyphs[0].glyphId == 4)
    }

    @TestCase
    public func verticalVertSubstitution(): Unit {
        let font = TrueTypeFont.parse(makeVertGsubFont())
        let engine = TextEngine()
        engine.registerFont(font, "VertG")
        let h = engine.shape("A", TextStyle("VertG", 100.0))
        @Assert(h.glyphs.size == 1 && h.glyphs[0].glyphId == 1)
        let v = engine.shape("A", TextStyle("VertG", 100.0, writingMode: WritingMode.Vertical))
        @Assert(v.glyphs.size == 1 && v.glyphs[0].glyphId == 5)
        let lay = engine.layout("A", TextStyle("VertG", 20.0, writingMode: WritingMode.Vertical))
        @Assert(lay.lines.size == 1 && lay.lines[0].glyphs[0].glyphId == 5)
    }

    @TestCase
    public func gposPairAdjustFormat1AndExtension(): Unit {
        let sub = encodeGposPairFormat1(0x0F, 0x04, 1, 2, [10, -5, -80, 0], [0, 0, 40, 0])
        let font = TrueTypeFont.parse(makeGposFont(2, sub, true))
        let adj = font.gposAdjust(1, 2).getOrThrow()
        @Assert(closeEnough(adj.xPlacement, 10.0) && closeEnough(adj.yPlacement, -5.0))
        @Assert(closeEnough(adj.xAdvance, -80.0) && closeEnough(adj.xAdvance2, 40.0))
        @Assert(font.gposAdjust(2, 1).isNone())
        // GPOS 优先于 kern 表（kern(1,2)=100 → +10px 不应生效）
        let engine = TextEngine()
        engine.registerFont(font, "Gpos1")
        let ab = engine.shape("AB", TextStyle("Gpos1", 100.0))
        @Assert(ab.glyphs.size == 2)
        @Assert(closeEnough(ab.glyphs[0].xOffset, 1.0) && closeEnough(ab.glyphs[0].yOffset, -0.5))
        @Assert(closeEnough(ab.glyphs[0].xAdvance, 42.0))
        @Assert(closeEnough(ab.glyphs[1].xAdvance, 44.0))
        @Assert(closeEnough(ab.width, 86.0))
        let ba = engine.shape("BA", TextStyle("Gpos1", 100.0))
        @Assert(closeEnough(ba.width, 90.0))
        // 非 GPOS 字对回退 kern 表（此字体仅定义 (1,2)，(2,1) 无调整）
        let extSub = encodeGposExtension(2, sub)
        let extFont = TrueTypeFont.parse(makeGposFont(9, extSub, true))
        let extAdj = extFont.gposAdjust(1, 2).getOrThrow()
        @Assert(closeEnough(extAdj.xAdvance, -80.0) && closeEnough(extAdj.xPlacement2, 0.0))
        let engine2 = TextEngine()
        engine2.registerFont(extFont, "GposExt")
        let ab2 = engine2.shape("AB", TextStyle("GposExt", 100.0))
        @Assert(closeEnough(ab2.glyphs[0].xAdvance, 42.0) && closeEnough(ab2.glyphs[1].xAdvance, 44.0))
    }

    @TestCase
    public func gposPairAdjustFormat2ClassMatrix(): Unit {
        let matrix: Array<Array<Int64>> = [[0, 0, 0, 0], [0, 0, 0, 0], [0, 0, -20, 0], [0, 0, 40, 0]]
        let sub = encodeGposPairFormat2(0x04, 0, [1, 3], 1, [1, 0, 1], 2, [1, 0, 1], 2, 2, matrix)
        let font = TrueTypeFont.parse(makeGposFont(2, sub, false))
        @Assert(closeEnough(font.gposAdjust(1, 2).getOrThrow().xAdvance, 40.0))
        @Assert(closeEnough(font.gposAdjust(1, 3).getOrThrow().xAdvance, -20.0))
        // 首字形不在 Coverage 中不生效
        @Assert(font.gposAdjust(4, 2).isNone())
        let engine = TextEngine()
        engine.registerFont(font, "Gpos2")
        let ab = engine.shape("AB", TextStyle("Gpos2", 100.0))
        @Assert(closeEnough(ab.glyphs[0].xAdvance, 54.0) && closeEnough(ab.width, 94.0))
        let ac = engine.shape("AC", TextStyle("Gpos2", 100.0))
        @Assert(closeEnough(ac.glyphs[0].xAdvance, 48.0) && closeEnough(ac.width, 78.0))
        let db = engine.shape("DB", TextStyle("Gpos2", 100.0))
        @Assert(closeEnough(db.width, 60.0))
    }

    @TestCase
    public func uax9WeakTypesAndNsm(): Unit {
        let engine = TextEngine()
        engine.register(makeBidiLatinFont(), "BidiWeak")
        let style = TextStyle("BidiWeak", 100.0)
        let nsm = Rune(0x05B0).toString()
        let alef = Rune(0x05D0).toString()
        let bet = Rune(0x05D1).toString()
        let arabicAlef = Rune(0x0627).toString()
        // W1: NSM 继承前一字形类型（R），与 א 一同按 RTL run 反转
        let nsmLay = engine.layout("A" + alef + nsm, style)
        let nsmCps = codepoints(nsmLay)
        assertCps(nsmCps, [0x41, 0x05B0, 0x5D0], "NSM")
        // W7: LTR 后 EN 变 L，数字不反转
        let w7Cps = codepoints(engine.layout("A12", style))
        assertCps(w7Cps, [0x41, 0x31, 0x32], "W7")
        // W5: ET 邻接 EN 变 EN（$ 紧跟数字）
        let w5Cps = codepoints(engine.layout("A " + alef + "1$", style))
        assertCps(w5Cps, [0x41, 0x20, 0x31, 0x24, 0x5D0], "W5")
        // W2: AL 后 EN 变 AN，因而 $ 不邻接 EN，保持 ON 并取 L
        let w2Cps = codepoints(engine.layout("A " + arabicAlef + "1$", style))
        assertCps(w2Cps, [0x41, 0x20, 0x31, 0x0627, 0x24], "W2")
        // W4: EN CS EN 中 CS 变 EN，整段数字按 RTL 上下文反转
        let w4Cps = codepoints(engine.layout("A " + alef + "1.2", style))
        assertCps(w4Cps, [0x41, 0x20, 0x31, 0x2E, 0x32, 0x5D0], "W4")
    }

    @TestCase
    public func uax9BracketPairsAndIsolates(): Unit {
        let engine = TextEngine()
        engine.register(makeBidiLatinFont(), "BidiBracket")
        let style = TextStyle("BidiBracket", 100.0)
        let alef = Rune(0x05D0).toString()
        let bet = Rune(0x05D1).toString()
        let gimel = Rune(0x05D2).toString()
        let he = Rune(0x05D4).toString()
        // N0b: 括号内含 L (a) 匹配嵌入方向 L，括号取 L（尽管两侧强类型均为 R）
        let cps1 = codepoints(engine.layout("A " + alef + bet + "(" + gimel + "a" + he + ")" + bet + gimel, style))
        let expected1: Array<Int64> = [0x41, 0x20, 0x5D1, 0x5D0, 0x28, 0x5D2, 0x61, 0x5D4, 0x29, 0x5D2, 0x5D1]
        assertCps(cps1, expected1, "N0b")
        // RTL 基段落中括号内数字：N0 括号取 R，数字取级别 2
        let cps2 = codepoints(engine.layout(alef + "(1)" + bet, style))
        let expected2: Array<Int64> = [0x5D1, 0x29, 0x31, 0x28, 0x5D0]
        assertCps(cps2, expected2, "RTL digits")
        // 未配对括号退回 N1/N2
        let cps3 = codepoints(engine.layout("A (" + alef + bet, style))
        let expected3: Array<Int64> = [0x41, 0x20, 0x28, 0x5D1, 0x5D0]
        assertCps(cps3, expected3, "Unpaired")
        // X5a/X6a: RLI/PDI 作为显式控制符移除，不参与输出；隔离内 L 文本保持顺序
        let rli = Rune(0x2067).toString()
        let pdi = Rune(0x2069).toString()
        let layIso = engine.layout("A" + rli + "AB" + pdi + "B", style)
        let cps4 = codepoints(layIso)
        let expected4: Array<Int64> = [0x41, 0x41, 0x42, 0x42]
        assertCps(cps4, expected4, "Isolate")
        let cl4 = clusters(layIso)
        @Assert(cl4[0] == 0 && cl4[1] == 2 && cl4[2] == 3 && cl4[3] == 5)
    }
}
