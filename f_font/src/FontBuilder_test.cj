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

import std.math.*
import std.collection.ArrayList
import fountain::f_font.ttf.*

class ByteWriter {
    let buf = ArrayList<Byte>()

    func u8(v: Int64): Unit {
        this.buf.add(UInt8(v & 0xFF))
    }

    func u16(v: Int64): Unit {
        this.u8((v >> 8) & 0xFF)
        this.u8(v & 0xFF)
    }

    func i16(v: Int64): Unit {
        this.u16(if (v < 0) { v + 65536 } else { v })
    }

    func u32(v: Int64): Unit {
        this.u16((v >> 16) & 0xFFFF)
        this.u16(v & 0xFFFF)
    }

    func bytes(arr: Array<Byte>): Unit {
        for (b in arr) {
            this.buf.add(b)
        }
    }

    func zeros(n: Int64): Unit {
        for (_ in 0..n) {
            this.buf.add(0)
        }
    }

    func toArray(): Array<Byte> {
        this.buf.toArray()
    }

    func size(): Int64 {
        this.buf.size
    }
}

class TtfComponent {
    let glyphId: Int64
    let dx: Float64
    let dy: Float64
    let sx: Float64
    let sy: Float64
    let a: Float64
    let b: Float64
    let c: Float64
    let d: Float64

    init(glyphId: Int64, dx!: Float64 = 0.0, dy!: Float64 = 0.0, sx!: Float64 = 1.0, sy!: Float64 = 1.0,
        a!: Float64 = 1.0, b!: Float64 = 0.0, c!: Float64 = 0.0, d!: Float64 = 1.0) {
        this.glyphId = glyphId
        this.dx = dx
        this.dy = dy
        this.sx = sx
        this.sy = sy
        this.a = a
        this.b = b
        this.c = c
        this.d = d
    }
}

class TtfGlyph {
    let contours: Array<Array<OutlinePoint>>
    let components: Array<TtfComponent>
    let empty: Bool

    init(contours: Array<Array<OutlinePoint>>, components: Array<TtfComponent>, empty: Bool) {
        this.contours = contours
        this.components = components
        this.empty = empty
    }

    static func simple(contours: Array<Array<OutlinePoint>>): TtfGlyph {
        TtfGlyph(contours, Array<TtfComponent>(), false)
    }

    static func single(contour: Array<OutlinePoint>): TtfGlyph {
        TtfGlyph([contour], Array<TtfComponent>(), false)
    }

    static func composite(components: Array<TtfComponent>): TtfGlyph {
        TtfGlyph(Array<Array<OutlinePoint>>(), components, false)
    }

    static func blank(): TtfGlyph {
        TtfGlyph(Array<Array<OutlinePoint>>(), Array<TtfComponent>(), true)
    }
}

class TtfMapping {
    let codePoint: Int64
    let glyphId: Int64
    init(codePoint: Int64, glyphId: Int64) {
        this.codePoint = codePoint
        this.glyphId = glyphId
    }
}

class TtfKernPair {
    let left: Int64
    let right: Int64
    let value: Int64
    init(left: Int64, right: Int64, value: Int64) {
        this.left = left
        this.right = right
        this.value = value
    }
}

class TtfFontBuilder {
    let glyphDefs = ArrayList<TtfGlyph>()
    let mappings = ArrayList<TtfMapping>()
    let symbolMappings = ArrayList<TtfMapping>()
    let kernPairs = ArrayList<TtfKernPair>()
    let advances = ArrayList<Int64>()
    var unitsPerEm: Int64 = 1000
    var ascender: Int64 = 800
    var descender: Int64 = -200
    var lineGap: Int64 = 0
    var cmapFormat: Int64 = 4
    var useGlyphIdArray: Bool = false
    var includeKern: Bool = false
    var includeOs2: Bool = true
    var xHeight: Int64 = 500
    var capHeight: Int64 = 700
    var longLoca: Bool = true
    var hMetricsCount: Int64 = -1
    var gsubTable: Array<Byte> = Array<Byte>()
    var gposTable: Array<Byte> = Array<Byte>()
    let verticalAdvances = ArrayList<Int64>()

    init() {}

    func addGlyph(glyph: TtfGlyph): Int64 {
        this.glyphDefs.add(glyph)
        this.glyphDefs.size - 1
    }

    func advance(glyphId: Int64, width: Int64): TtfFontBuilder {
        while (this.advances.size <= glyphId) {
            this.advances.add(500)
        }
        this.advances[glyphId] = width
        this
    }

    func verticalAdvance(glyphId: Int64, height: Int64): TtfFontBuilder {
        while (this.verticalAdvances.size <= glyphId) {
            this.verticalAdvances.add(500)
        }
        this.verticalAdvances[glyphId] = height
        this
    }

    func map(codePoint: Int64, glyphId: Int64): TtfFontBuilder {
        this.mappings.add(TtfMapping(codePoint, glyphId))
        this
    }

    func mapSymbol(codePoint: Int64, glyphId: Int64): TtfFontBuilder {
        this.symbolMappings.add(TtfMapping(codePoint, glyphId))
        this
    }

    func kern(left: Int64, right: Int64, value: Int64): TtfFontBuilder {
        this.kernPairs.add(TtfKernPair(left, right, value))
        this.includeKern = true
        this
    }

    func build(): Array<Byte> {
        let glyfBytes = ArrayList<Byte>()
        let offsets = ArrayList<Int64>()
        for (g in this.glyphDefs) {
            offsets.add(glyfBytes.size)
            if (g.empty) {
                continue
            }
            var data: Array<Byte>
            if (g.components.size > 0) {
                data = encodeComposite(g.components)
            } else {
                data = encodeSimple(g.contours)
            }
            for (b in data) {
                glyfBytes.add(b)
            }
            while (glyfBytes.size % 2 != 0) {
                glyfBytes.add(0)
            }
        }
        offsets.add(glyfBytes.size)
        let numGlyphs = this.glyphDefs.size
        let locaWriter = ByteWriter()
        for (off in offsets) {
            if (this.longLoca) {
                locaWriter.u32(off)
            } else {
                locaWriter.u16(off / 2)
            }
        }
        let hCount = if (this.hMetricsCount > 0) { this.hMetricsCount } else { numGlyphs }
        let hmtxWriter = ByteWriter()
        for (g in 0..hCount) {
            let adv = if (g < this.advances.size) { this.advances[g] } else { 500 }
            hmtxWriter.u16(adv)
            hmtxWriter.i16(0)
        }
        let head = encodeHead(this.unitsPerEm, if (this.longLoca) { 1 } else { 0 })
        let hhea = encodeHhea(this.ascender, this.descender, this.lineGap, hCount)
        let maxp = encodeMaxp(numGlyphs)
        let cmap = if (this.symbolMappings.size > 0) {
            encodeCmapDual(this.symbolMappings, this.mappings)
        } else {
            encodeCmap(this.cmapFormat, this.mappings, this.useGlyphIdArray)
        }
        let tables = ArrayList<String>()
        let tableData = ArrayList<Array<Byte>>()
        tables.add("head")
        tableData.add(head)
        tables.add("hhea")
        tableData.add(hhea)
        tables.add("maxp")
        tableData.add(maxp)
        tables.add("hmtx")
        tableData.add(hmtxWriter.toArray())
        tables.add("loca")
        tableData.add(locaWriter.toArray())
        tables.add("glyf")
        tableData.add(glyfBytes.toArray())
        tables.add("cmap")
        tableData.add(cmap)
        if (this.includeKern) {
            tables.add("kern")
            tableData.add(encodeKern(this.kernPairs))
        }
        if (this.includeOs2) {
            tables.add("OS/2")
            tableData.add(encodeOs2(this.xHeight, this.capHeight))
        }
        if (this.gsubTable.size > 0) {
            tables.add("GSUB")
            tableData.add(this.gsubTable)
        }
        if (this.gposTable.size > 0) {
            tables.add("GPOS")
            tableData.add(this.gposTable)
        }
        if (this.verticalAdvances.size > 0) {
            let vh = ByteWriter()
            vh.u32(0x00010000)
            vh.i16(this.ascender)
            vh.i16(this.descender)
            vh.i16(this.lineGap)
            vh.u16(1200)
            vh.i16(0)
            vh.i16(0)
            vh.i16(0)
            vh.i16(1)
            vh.i16(0)
            vh.i16(0)
            vh.zeros(8)
            vh.i16(0)
            vh.u16(numGlyphs)
            let vm = ByteWriter()
            for (g in 0..numGlyphs) {
                let adv = if (g < this.verticalAdvances.size) { this.verticalAdvances[g] } else { 500 }
                vm.u16(adv)
                vm.i16(0)
            }
            tables.add("vhea")
            tableData.add(vh.toArray())
            tables.add("vmtx")
            tableData.add(vm.toArray())
        }
        let numTables = tables.size
        let headerSize = 12 + numTables * 16
        let tableOffsets = ArrayList<Int64>()
        let total = ArrayList<Int64>()
        var cursor = headerSize
        for (i in 0..numTables) {
            cursor = (cursor + 3) / 4 * 4
            tableOffsets.add(cursor)
            let len = tableData[i].size
            total.add(len)
            cursor += len
        }
        let out = ByteWriter()
        out.u32(0x00010000)
        out.u16(numTables)
        out.u16(0)
        out.u16(0)
        out.u16(0)
        for (i in 0..numTables) {
            let tagBytes = tables[i].toArray()
            for (k in 0..4) {
                out.u8(if (k < tagBytes.size) { Int64(tagBytes[k]) } else { 0x20 })
            }
            out.u32(0)
            out.u32(tableOffsets[i])
            out.u32(total[i])
        }
        for (i in 0..numTables) {
            while (out.size() < tableOffsets[i]) {
                out.u8(0)
            }
            out.bytes(tableData[i])
        }
        out.toArray()
    }
}

func encodeHead(unitsPerEm: Int64, locFormat: Int64): Array<Byte> {
    let w = ByteWriter()
    w.u32(0x00010000)
    w.u32(0)
    w.u32(0)
    w.u32(0x5F0F3CF5)
    w.u16(0)
    w.u16(unitsPerEm)
    w.u32(0)
    w.u32(0)
    w.u32(0)
    w.u32(0)
    w.i16(-500)
    w.i16(-500)
    w.i16(1500)
    w.i16(1500)
    w.u16(0)
    w.u16(8)
    w.i16(2)
    w.i16(locFormat)
    w.i16(0)
    w.toArray()
}

func encodeHhea(ascender: Int64, descender: Int64, lineGap: Int64, numberOfHMetrics: Int64): Array<Byte> {
    let w = ByteWriter()
    w.u32(0x00010000)
    w.i16(ascender)
    w.i16(descender)
    w.i16(lineGap)
    w.u16(1500)
    w.i16(0)
    w.i16(0)
    w.i16(1500)
    w.i16(1)
    w.i16(0)
    w.i16(0)
    w.zeros(8)
    w.i16(0)
    w.u16(numberOfHMetrics)
    w.toArray()
}

func encodeMaxp(numGlyphs: Int64): Array<Byte> {
    let w = ByteWriter()
    w.u32(0x00010000)
    w.u16(numGlyphs)
    w.zeros(26)
    w.toArray()
}

func encodeSimple(contours: Array<Array<OutlinePoint>>): Array<Byte> {
    let endPts = ArrayList<Int64>()
    let pts = ArrayList<OutlinePoint>()
    for (contour in contours) {
        for (p in contour) {
            pts.add(p)
        }
        endPts.add(pts.size - 1)
    }
    if (pts.size == 0) {
        return Array<Byte>()
    }
    var minX = Float64.Max
    var minY = Float64.Max
    var maxX = Float64.Min
    var maxY = Float64.Min
    for (p in pts) {
        let ix = Float64(Int64(if (p.x < 0.0) { -floor(-p.x) } else { floor(p.x) }))
        let iy = Float64(Int64(if (p.y < 0.0) { -floor(-p.y) } else { floor(p.y) }))
        if (ix < minX) { minX = ix }
        if (ix > maxX) { maxX = ix }
        if (iy < minY) { minY = iy }
        if (iy > maxY) { maxY = iy }
    }
    let w = ByteWriter()
    w.i16(contours.size)
    w.i16(Int64(minX))
    w.i16(Int64(minY))
    w.i16(Int64(maxX))
    w.i16(Int64(maxY))
    for (ep in endPts) {
        w.u16(ep)
    }
    w.u16(0)
    for (p in pts) {
        w.u8(if (p.onCurve) { 0x01 } else { 0x00 })
    }
    var prevX = 0.0
    for (p in pts) {
        let ix = Float64(Int64(if (p.x < 0.0) { -floor(-p.x) } else { floor(p.x) }))
        w.i16(Int64(ix - prevX))
        prevX = ix
    }
    var prevY = 0.0
    for (p in pts) {
        let iy = Float64(Int64(if (p.y < 0.0) { -floor(-p.y) } else { floor(p.y) }))
        w.i16(Int64(iy - prevY))
        prevY = iy
    }
    w.toArray()
}

func encodeComposite(comps: Array<TtfComponent>): Array<Byte> {
    let w = ByteWriter()
    w.i16(-1)
    w.i16(0)
    w.i16(0)
    w.i16(0)
    w.i16(0)
    for (i in 0..comps.size) {
        let c = comps[i]
        var flags = 0x0001 | 0x0002
        let sameScale = c.sx == c.sy
        let isTwoByTwo = c.a != 1.0 || c.b != 0.0 || c.c != 0.0 || c.d != 1.0
        if (isTwoByTwo) {
            flags = flags | 0x0080
        } else if (sameScale && c.sx != 1.0) {
            flags = flags | 0x0008
        } else if (!sameScale) {
            flags = flags | 0x0040
        }
        if (i + 1 < comps.size) {
            flags = flags | 0x0020
        }
        w.u16(flags)
        w.u16(c.glyphId)
        w.i16(Int64(c.dx))
        w.i16(Int64(c.dy))
        if (isTwoByTwo) {
            w.i16(Int64(round(c.a * 16384.0)))
            w.i16(Int64(round(c.b * 16384.0)))
            w.i16(Int64(round(c.c * 16384.0)))
            w.i16(Int64(round(c.d * 16384.0)))
        } else if (sameScale && c.sx != 1.0) {
            w.i16(Int64(round(c.sx * 16384.0)))
        } else if (!sameScale) {
            w.i16(Int64(round(c.sx * 16384.0)))
            w.i16(Int64(round(c.sy * 16384.0)))
        }
    }
    w.toArray()
}

class CmapSeg {
    let start: Int64
    let end: Int64
    let delta: Int64
    let rangeOffset: Int64
    init(start: Int64, end: Int64, delta: Int64, rangeOffset: Int64) {
        this.start = start
        this.end = end
        this.delta = delta
        this.rangeOffset = rangeOffset
    }
}

func encodeCmap(format: Int64, mappings: ArrayList<TtfMapping>, useGlyphIdArray: Bool): Array<Byte> {
    if (format == 12) {
        let w = ByteWriter()
        w.u16(0)
        w.u16(1)
        w.u16(3)
        w.u16(10)
        w.u32(12)
        let sub = ByteWriter()
        let sorted = sortMappings(mappings)
        let groups = ArrayList<CmapSeg>()
        for (m in sorted) {
            let delta = m.glyphId - m.codePoint
            if (groups.size > 0 && groups[groups.size - 1].end + 1 == m.codePoint &&
                groups[groups.size - 1].delta == delta) {
                let last = groups[groups.size - 1]
                groups[groups.size - 1] = CmapSeg(last.start, m.codePoint, delta, 0)
            } else {
                groups.add(CmapSeg(m.codePoint, m.codePoint, delta, 0))
            }
        }
        let length = 16 + groups.size * 12
        sub.u16(12)
        sub.u16(0)
        sub.u32(length)
        sub.u32(0)
        sub.u32(groups.size)
        for (g in groups) {
            sub.u32(g.start)
            sub.u32(g.end)
            sub.u32(g.start + g.delta)
        }
        w.bytes(sub.toArray())
        w.toArray()
    } else if (format == 4) {
        let w = ByteWriter()
        w.u16(0)
        w.u16(1)
        w.u16(3)
        w.u16(1)
        w.u32(12)
        w.bytes(encodeCmap4Sub(mappings, useGlyphIdArray))
        w.toArray()
    } else {
        // 未知格式（用于 Unsupported 测试）：format 6 最小子表
        let w = ByteWriter()
        w.u16(0)
        w.u16(1)
        w.u16(3)
        w.u16(1)
        w.u32(12)
        let sub = ByteWriter()
        sub.u16(format)
        sub.u16(10)
        sub.u16(0)
        sub.u16(0)
        sub.u16(0)
        w.bytes(sub.toArray())
        w.toArray()
    }
}

func sortMappings(mappings: ArrayList<TtfMapping>): Array<TtfMapping> {
    let arr = mappings.toArray()
    for (i in 1..arr.size) {
        var j = i
        while (j > 0 && arr[j - 1].codePoint > arr[j].codePoint) {
            let tmp = arr[j - 1]
            arr[j - 1] = arr[j]
            arr[j] = tmp
            j -= 1
        }
    }
    arr
}

func encodeKern(pairs: ArrayList<TtfKernPair>): Array<Byte> {
    let w = ByteWriter()
    w.u16(0)
    w.u16(1)
    let subLen = 14 + pairs.size * 6
    w.u16(0)
    w.u16(subLen)
    w.u16(0x0001)
    w.u16(pairs.size)
    w.u16(0)
    w.u16(0)
    w.u16(0)
    for (p in pairs) {
        w.u16(p.left)
        w.u16(p.right)
        w.i16(p.value)
    }
    w.toArray()
}

func encodeOs2(xHeight: Int64, capHeight: Int64): Array<Byte> {
    let w = ByteWriter()
    w.u16(2)
    w.zeros(94)
    let arr = w.toArray()
    setU16At(arr, 2 + 84, xHeight)
    setU16At(arr, 2 + 86, capHeight)
    arr
}

func setU16At(arr: Array<Byte>, off: Int64, value: Int64): Unit {
    let v = if (value < 0) { value + 65536 } else { value }
    arr[off] = UInt8((v >> 8) & 0xFF)
    arr[off + 1] = UInt8(v & 0xFF)
}

func copyBytes(arr: Array<Byte>): Array<Byte> {
    let out = Array<Byte>(arr.size, repeat: 0)
    for (i in 0..arr.size) {
        out[i] = arr[i]
    }
    out
}

/** 方形字形轮廓（字体单位）。 */
func squareContour(x0: Float64, y0: Float64, x1: Float64, y1: Float64): Array<OutlinePoint> {
    [
        OutlinePoint(x0, y0, true),
        OutlinePoint(x1, y0, true),
        OutlinePoint(x1, y1, true),
        OutlinePoint(x0, y1, true)
    ]
}

/** 标准测试字体：字形 0 = .notdef 方框，1 = A，2 = B，3 = 空格（空字形），cmap 映射 A/B/space。 */
func makeBasicFont(longLoca!: Bool = true, cmapFormat!: Int64 = 4, useGlyphIdArray!: Bool = false): Array<Byte> {
    let b = TtfFontBuilder()
    b.longLoca = longLoca
    b.cmapFormat = cmapFormat
    b.useGlyphIdArray = useGlyphIdArray
    b.addGlyph(TtfGlyph.single(squareContour(100.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(100.0, 0.0, 500.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.blank())
    b.advance(0, 600).advance(1, 500).advance(2, 500).advance(3, 250)
    b.map(0x41, 1).map(0x42, 2).map(0x20, 3)
    b.build()
}

/** 断言执行抛出指定 kind 的 FontException。 */
func expectFontError(action: () -> Unit, kind: String): Unit {
    var caught = false
    try {
        action()
    } catch (e: FontException) {
        caught = true
        if (e.kind.toString() != kind) {
            @Assert(false)
        }
    }
    if (!caught) {
        @Assert(false)
    }
}

/** 在字节数组中查找表记录偏移（用于损坏字形数据测试）。 */
func findTableOffset(font: Array<Byte>, tag: String): Int64 {
    let numTables = Int64(font[4]) * 256 + Int64(font[5])
    let tb = tag.toArray()
    for (i in 0..numTables) {
        let rec = 12 + i * 16
        var same = true
        for (k in 0..4) {
            if (font[rec + k] != tb[k]) { same = false }
        }
        if (same) {
            let off = Int64(font[rec + 8]) * 16777216 + Int64(font[rec + 9]) * 65536 + Int64(font[rec + 10]) * 256 + Int64(font[rec + 11])
            return off
        }
    }
    -1
}

func encodeCmap4Sub(mappings: ArrayList<TtfMapping>, useGlyphIdArray: Bool): Array<Byte> {
    let sorted = sortMappings(mappings)
    let segments = ArrayList<CmapSeg>()
    let glyphArray = ArrayList<Int64>()
    if (useGlyphIdArray && sorted.size > 0) {
        let minCp = sorted[0].codePoint
        let maxCp = sorted[sorted.size - 1].codePoint
        let len = maxCp - minCp + 1
        for (_ in 0..len) { glyphArray.add(0) }
        for (m in sorted) {
            glyphArray[m.codePoint - minCp] = m.glyphId
        }
        segments.add(CmapSeg(minCp, maxCp, 0, 0))
    } else {
        for (m in sorted) {
            let delta = m.glyphId - m.codePoint
            if (segments.size > 0 && segments[segments.size - 1].end + 1 == m.codePoint &&
                segments[segments.size - 1].delta == delta) {
                let last = segments[segments.size - 1]
                segments[segments.size - 1] = CmapSeg(last.start, m.codePoint, delta, 0)
            } else {
                segments.add(CmapSeg(m.codePoint, m.codePoint, delta, 0))
            }
        }
    }
    if (segments.size == 0 || segments[segments.size - 1].end != 0xFFFF) {
        segments.add(CmapSeg(0xFFFF, 0xFFFF, 1, 0))
    }
    let segCount = segments.size
    let length = 16 + segCount * 8 + glyphArray.size * 2
    let sub = ByteWriter()
    sub.u16(4)
    sub.u16(length)
    sub.u16(0)
    sub.u16(segCount * 2)
    sub.u16(0)
    sub.u16(0)
    sub.u16(0)
    for (sg in segments) {
        sub.u16(sg.end)
    }
    sub.u16(0)
    for (sg in segments) {
        sub.u16(sg.start)
    }
    for (sg in segments) {
        sub.i16(sg.delta)
    }
    for (i in 0..segCount) {
        if (useGlyphIdArray && i == 0 && glyphArray.size > 0) {
            sub.u16(segCount * 2)
        } else {
            sub.u16(0)
        }
    }
    for (g in glyphArray) {
        sub.u16(g)
    }
    sub.toArray()
}

func encodeCmapDual(symbol: ArrayList<TtfMapping>, unicode: ArrayList<TtfMapping>): Array<Byte> {
    let sub1 = encodeCmap4Sub(symbol, false)
    let sub2 = encodeCmap4Sub(unicode, false)
    let w = ByteWriter()
    w.u16(0)
    w.u16(2)
    w.u16(3)
    w.u16(0)
    w.u32(20)
    w.u16(3)
    w.u16(1)
    w.u32(20 + sub1.size)
    w.bytes(sub1)
    w.bytes(sub2)
    w.toArray()
}
