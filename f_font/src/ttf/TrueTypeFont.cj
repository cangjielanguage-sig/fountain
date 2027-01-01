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
package fountain::f_font.ttf

import std.collection.{ArrayList, HashMap}
import fountain::f_gfx.geom.Rect

public struct OutlinePoint {
    public let x: Float64
    public let y: Float64
    public let onCurve: Bool

    public init(x: Float64, y: Float64, onCurve: Bool) {
        this.x = x
        this.y = y
        this.onCurve = onCurve
    }
}

/** 字形轮廓（字体单位，y 轴向上）；空字形 `contours` 为空、`bounds = None`。 */
public class GlyphOutline {
    public let contours: Array<Array<OutlinePoint>>
    public let bounds: Option<Rect>

    public init(contours: Array<Array<OutlinePoint>>, bounds: Option<Rect>) {
        this.contours = contours
        this.bounds = bounds
    }

    public func isEmpty(): Bool {
        this.contours.size == 0
    }

    public func pointCount(): Int64 {
        var total = 0
        for (c in this.contours) {
            total += c.size
        }
        total
    }
}

/** 未缩放字体度量（字体单位）。ascent 与 descent 均为正值。 */
public class FontMetrics {
    public let unitsPerEm: Int64
    public let ascent: Float64
    public let descent: Float64
    public let lineGap: Float64
    public let xHeight: Option<Float64>
    public let capHeight: Option<Float64>

    public init(
        unitsPerEm: Int64,
        ascent: Float64,
        descent: Float64,
        lineGap: Float64,
        xHeight: Option<Float64>,
        capHeight: Option<Float64>
    ) {
        this.unitsPerEm = unitsPerEm
        this.ascent = ascent
        this.descent = descent
        this.lineGap = lineGap
        this.xHeight = xHeight
        this.capHeight = capHeight
    }
}

class FontTableRecord {
    let offset: Int64
    let length: Int64
    init(offset: Int64, length: Int64) {
        this.offset = offset
        this.length = length
    }
}

class CmapFormat4 {
    let endCodes: Array<Int64>
    let startCodes: Array<Int64>
    let idDeltas: Array<Int64>
    let idRangeOffsets: Array<Int64>
    let glyphIdArrayBaseAbs: Int64
    let segCount: Int64

    init(endCodes: Array<Int64>, startCodes: Array<Int64>, idDeltas: Array<Int64>, idRangeOffsets: Array<Int64>,
        glyphIdArrayBaseAbs: Int64) {
        this.endCodes = endCodes
        this.startCodes = startCodes
        this.idDeltas = idDeltas
        this.idRangeOffsets = idRangeOffsets
        this.glyphIdArrayBaseAbs = glyphIdArrayBaseAbs
        this.segCount = endCodes.size
    }
}

class CmapFormat12 {
    let startChars: Array<Int64>
    let endChars: Array<Int64>
    let startGlyphs: Array<Int64>
    let groupCount: Int64

    init(startChars: Array<Int64>, endChars: Array<Int64>, startGlyphs: Array<Int64>) {
        this.startChars = startChars
        this.endChars = endChars
        this.startGlyphs = startGlyphs
        this.groupCount = startChars.size
    }
}

/** TrueType 字体：解析 `cmap`(4/12)、`glyf`（简单/复合）、`hmtx`、`loca`、`head`、`hhea`、`maxp`、`kern`(0)、可选 `OS/2`。 */
public class TrueTypeFont {
    private let full: FontReader
    private let limits: FontLimits
    private let tables: HashMap<String, FontTableRecord>
    private let unitsPerEmValue: Int64
    private let indexToLocFormat: Int64
    private let numGlyphs: Int64
    private let numberOfHMetrics: Int64
    private let ascenderValue: Int64
    private let descenderValue: Int64
    private let lineGapValue: Int64
    private let hmtxOffset: Int64
    private let locaOffset: Int64
    private let glyfOffset: Int64
    private let cmap4: Option<CmapFormat4>
    private let cmap12: Option<CmapFormat12>
    private let kernPairs: HashMap<Int64, Float64>
    private let xHeightValue: Option<Float64>
    private let capHeightValue: Option<Float64>
    private let outlineCache: HashMap<Int64, Option<GlyphOutline>>
    private let gsubLigatures: HashMap<String, Int64>
    private let gsubMaxComponents: Int64
    private let gsubSingles: HashMap<Int64, Int64>
    private let vmtxOffset: Int64
    private let numLongVerMetrics: Int64

    private init(
        full: FontReader,
        limits: FontLimits,
        tables: HashMap<String, FontTableRecord>,
        unitsPerEmValue: Int64,
        indexToLocFormat: Int64,
        numGlyphs: Int64,
        numberOfHMetrics: Int64,
        ascenderValue: Int64,
        descenderValue: Int64,
        lineGapValue: Int64,
        hmtxOffset: Int64,
        locaOffset: Int64,
        glyfOffset: Int64,
        cmap4: Option<CmapFormat4>,
        cmap12: Option<CmapFormat12>,
        kernPairs: HashMap<Int64, Float64>,
        xHeightValue: Option<Float64>,
        capHeightValue: Option<Float64>,
        gsubLigatures: HashMap<String, Int64>,
        gsubMaxComponents: Int64,
        gsubSingles: HashMap<Int64, Int64>,
        vmtxOffset: Int64,
        numLongVerMetrics: Int64
    ) {
        this.full = full
        this.limits = limits
        this.tables = tables
        this.unitsPerEmValue = unitsPerEmValue
        this.indexToLocFormat = indexToLocFormat
        this.numGlyphs = numGlyphs
        this.numberOfHMetrics = numberOfHMetrics
        this.ascenderValue = ascenderValue
        this.descenderValue = descenderValue
        this.lineGapValue = lineGapValue
        this.hmtxOffset = hmtxOffset
        this.locaOffset = locaOffset
        this.glyfOffset = glyfOffset
        this.cmap4 = cmap4
        this.cmap12 = cmap12
        this.kernPairs = kernPairs
        this.xHeightValue = xHeightValue
        this.capHeightValue = capHeightValue
        this.outlineCache = HashMap<Int64, Option<GlyphOutline>>()
        this.gsubLigatures = gsubLigatures
        this.gsubMaxComponents = gsubMaxComponents
        this.gsubSingles = gsubSingles
        this.vmtxOffset = vmtxOffset
        this.numLongVerMetrics = numLongVerMetrics
    }

    public static func parse(bytes: Array<Byte>, limits!: FontLimits = FONT_DEFAULT_LIMITS): TrueTypeFont {
        if (bytes.size > limits.maxFontBytes) {
            throw FontException(SizeLimit, "字体字节数超过上限：${bytes.size} > ${limits.maxFontBytes}")
        }
        if (bytes.size < 12) {
            throw FontException(InvalidFont, "字体数据过短：${bytes.size} 字节")
        }
        let full = FontReader(bytes, 0, bytes.size)
        let magic = full.u32(0)
        let MAGIC_TRUE = 0x00010000
        let MAGIC_TRUE_STR = 0x74727565
        let MAGIC_TTC = 0x74746366
        let MAGIC_WOFF = 0x774F4646
        let MAGIC_WOFF2 = 0x774F4632
        let MAGIC_OTTO = 0x4F54544F
        if (magic == MAGIC_TTC) {
            throw FontException(Unsupported, "不支持 .ttc 字体集合")
        }
        if (magic == MAGIC_WOFF || magic == MAGIC_WOFF2) {
            throw FontException(Unsupported, "不支持 WOFF/WOFF2 字体")
        }
        if (magic == MAGIC_OTTO) {
            throw FontException(Unsupported, "不支持 CFF/OTF 字体")
        }
        if (magic != MAGIC_TRUE && magic != MAGIC_TRUE_STR) {
            throw FontException(InvalidFont, "非 TrueType 字体魔数：0x${magic}")
        }
        let numTables = full.u16(4)
        if (numTables <= 0 || 12 + numTables * 16 > bytes.size) {
            throw FontException(InvalidFont, "表目录越界：numTables=${numTables}")
        }
        let tables = HashMap<String, FontTableRecord>()
        for (i in 0..numTables) {
            let recOff = 12 + i * 16
            let tagBytes = full.copyBytes(recOff, 4)
            let tag = String.fromUtf8(tagBytes)
            let offset = full.u32(recOff + 8)
            let length = full.u32(recOff + 12)
            if (offset < 0 || length < 0 || offset > bytes.size || length > bytes.size - offset) {
                throw FontException(InvalidFont, "表 ${tag} 范围越界：offset=${offset}, length=${length}")
            }
            tables.add(tag, FontTableRecord(offset, length))
        }
        if (tables.get("CFF ").isSome() || tables.get("CFF2").isSome()) {
            throw FontException(Unsupported, "不支持 CFF 轮廓字体")
        }
        let required = ["head", "hhea", "maxp", "hmtx", "loca", "glyf", "cmap"]
        for (tag in required) {
            match (tables.get(tag)) {
                case Some(_) => ()
                case None => throw FontException(InvalidFont, "缺少必需表：${tag}")
            }
        }

        let headRec = tables.get("head").getOrThrow()
        let head = full.sub(headRec.offset, headRec.length)
        if (headRec.length < 54) {
            throw FontException(InvalidFont, "head 表长度不足：${headRec.length}")
        }
        let unitsPerEm = head.u16(18)
        if (unitsPerEm < 16 || unitsPerEm > 16384) {
            throw FontException(InvalidFont, "unitsPerEm 非法：${unitsPerEm}")
        }
        let indexToLocFormat = head.i16(50)
        if (indexToLocFormat != 0 && indexToLocFormat != 1) {
            throw FontException(InvalidFont, "indexToLocFormat 非法：${indexToLocFormat}")
        }

        let maxpRec = tables.get("maxp").getOrThrow()
        let maxp = full.sub(maxpRec.offset, maxpRec.length)
        if (maxpRec.length < 6) {
            throw FontException(InvalidFont, "maxp 表长度不足：${maxpRec.length}")
        }
        let numGlyphs = maxp.u16(4)
        if (numGlyphs <= 0) {
            throw FontException(InvalidFont, "字形数为 0")
        }
        if (numGlyphs > limits.maxGlyphs) {
            throw FontException(SizeLimit, "字形数超过上限：${numGlyphs} > ${limits.maxGlyphs}")
        }

        let hheaRec = tables.get("hhea").getOrThrow()
        let hhea = full.sub(hheaRec.offset, hheaRec.length)
        if (hheaRec.length < 36) {
            throw FontException(InvalidFont, "hhea 表长度不足：${hheaRec.length}")
        }
        let ascender = hhea.i16(4)
        let descender = hhea.i16(6)
        let lineGap = hhea.i16(8)
        let numberOfHMetrics = hhea.u16(34)
        if (numberOfHMetrics <= 0 || numberOfHMetrics > numGlyphs) {
            throw FontException(InvalidFont, "numberOfHMetrics 非法：${numberOfHMetrics}")
        }

        let hmtxRec = tables.get("hmtx").getOrThrow()
        if (hmtxRec.length < numberOfHMetrics * 4) {
            throw FontException(InvalidFont, "hmtx 表长度不足：${hmtxRec.length}")
        }
        let locaRec = tables.get("loca").getOrThrow()
        let locaEntry = if (indexToLocFormat == 0) { 2 } else { 4 }
        if (locaRec.length < (numGlyphs + 1) * locaEntry) {
            throw FontException(InvalidFont, "loca 表长度不足：${locaRec.length}")
        }
        let glyfRec = tables.get("glyf").getOrThrow()
        let cmapRec = tables.get("cmap").getOrThrow()

        // cmap：选择最佳 Unicode 子表
        let cmapReader = full.sub(cmapRec.offset, cmapRec.length)
        if (cmapRec.length < 4) {
            throw FontException(InvalidFont, "cmap 表过短")
        }
        let cmapTables = cmapReader.u16(2)
        var bestScore = 0
        var bestFormat = 0
        var bestOffset = 0
        var bestLength = 0
        for (i in 0..cmapTables) {
            let recOff = 4 + i * 8
            if (recOff + 8 > cmapRec.length) {
                throw FontException(InvalidFont, "cmap 子表目录越界")
            }
            let platform = cmapReader.u16(recOff)
            let encoding = cmapReader.u16(recOff + 2)
            let subOffset = cmapReader.u32(recOff + 4)
            if (subOffset < 0 || subOffset + 2 > cmapRec.length) {
                continue
            }
            let format = cmapReader.u16(subOffset)
            var score = 0
            if (format == 12) {
                if (platform == 3 && encoding == 10) { score = 40 }
                else if (platform == 0) { score = 30 }
            } else if (format == 4) {
                if (platform == 3 && encoding == 1) { score = 20 }
                else if (platform == 0) { score = 10 }
            }
            if (score > bestScore) {
                bestScore = score
                bestFormat = format
                bestOffset = subOffset
                bestLength = cmapRec.length - subOffset
            }
        }
        if (bestScore == 0) {
            throw FontException(Unsupported, "没有可用的 Unicode cmap 子表（需要格式 4 或 12）")
        }
        var cmap12Opt: Option<CmapFormat12> = None
        var cmap4Opt: Option<CmapFormat4> = None
        let subAbs = cmapRec.offset + bestOffset
        if (bestFormat == 12) {
            let len = cmapReader.u32(bestOffset + 4)
            if (len < 16 || len > bestLength) {
                throw FontException(InvalidFont, "cmap 格式 12 长度非法：${len}")
            }
            let sub = full.sub(subAbs, len)
            let nGroups = sub.u32(12)
            if (nGroups < 0 || nGroups > limits.maxCmapSegments) {
                if (nGroups > limits.maxCmapSegments) {
                    throw FontException(SizeLimit, "cmap 组数超过上限：${nGroups} > ${limits.maxCmapSegments}")
                }
                throw FontException(InvalidFont, "cmap 格式 12 组数非法：${nGroups}")
            }
            if (16 + nGroups * 12 > len) {
                throw FontException(InvalidFont, "cmap 格式 12 数据截断")
            }
            let starts = Array<Int64>(nGroups, repeat: 0)
            let ends = Array<Int64>(nGroups, repeat: 0)
            let glyphs = Array<Int64>(nGroups, repeat: 0)
            for (g in 0..nGroups) {
                let off = 16 + g * 12
                starts[g] = sub.u32(off)
                ends[g] = sub.u32(off + 4)
                glyphs[g] = sub.u32(off + 8)
                if (starts[g] > ends[g]) {
                    throw FontException(InvalidFont, "cmap 格式 12 段范围非法")
                }
            }
            cmap12Opt = Some(CmapFormat12(starts, ends, glyphs))
        } else {
            let len = cmapReader.u16(bestOffset + 2)
            if (len < 16 || len > bestLength) {
                throw FontException(InvalidFont, "cmap 格式 4 长度非法：${len}")
            }
            let sub = full.sub(subAbs, len)
            let segCountX2 = sub.u16(6)
            if (segCountX2 <= 0 || (segCountX2 % 2) != 0) {
                throw FontException(InvalidFont, "cmap 格式 4 segCount 非法")
            }
            let segCount = segCountX2 / 2
            if (segCount > limits.maxCmapSegments) {
                throw FontException(SizeLimit, "cmap 段数超过上限：${segCount} > ${limits.maxCmapSegments}")
            }
            let requiredBytes = 16 + segCount * 8
            if (requiredBytes > len) {
                throw FontException(InvalidFont, "cmap 格式 4 数据截断")
            }
            let endCodes = Array<Int64>(segCount, repeat: 0)
            let startCodes = Array<Int64>(segCount, repeat: 0)
            let idDeltas = Array<Int64>(segCount, repeat: 0)
            let idRangeOffsets = Array<Int64>(segCount, repeat: 0)
            let endBase = 14
            let startBase = 16 + segCount * 2
            let deltaBase = 16 + segCount * 4
            let rangeBase = 16 + segCount * 6
            for (s in 0..segCount) {
                endCodes[s] = sub.u16(endBase + s * 2)
                startCodes[s] = sub.u16(startBase + s * 2)
                idDeltas[s] = sub.i16(deltaBase + s * 2)
                idRangeOffsets[s] = sub.u16(rangeBase + s * 2)
                if (startCodes[s] > endCodes[s]) {
                    throw FontException(InvalidFont, "cmap 格式 4 段范围非法")
                }
            }
            cmap4Opt = Some(CmapFormat4(endCodes, startCodes, idDeltas, idRangeOffsets, subAbs + rangeBase))
        }

        // kern（可选，格式 0）
        let kernPairs = HashMap<Int64, Float64>()
        match (tables.get("kern")) {
            case Some(kr) =>
                if (kr.length >= 4) {
                    let kern = full.sub(kr.offset, kr.length)
                    let version = kern.u16(0)
                    if (version == 0) {
                        let nTables = kern.u16(2)
                        var off = 4
                        for (_ in 0..nTables) {
                            if (off + 6 > kr.length) { break }
                            let subVersion = kern.u16(off)
                            let subLen = kern.u16(off + 2)
                            let coverage = kern.u16(off + 4)
                            if (subLen < 6 || off + subLen > kr.length) { break }
                            let format = (coverage >> 8) & 0xFF
                            let horizontal = (coverage & 1) != 0
                            if (subVersion == 0 && format == 0 && horizontal && subLen >= 14) {
                                let nPairs = kern.u16(off + 6)
                                if (nPairs > limits.maxKernPairs) {
                                    throw FontException(SizeLimit, "kern 字对数超过上限：${nPairs} > ${limits.maxKernPairs}")
                                }
                                if (14 + nPairs * 6 > subLen) {
                                    throw FontException(InvalidFont, "kern 子表数据截断")
                                }
                                for (p in 0..nPairs) {
                                    let po = off + 14 + p * 6
                                    let left = kern.u16(po)
                                    let right = kern.u16(po + 2)
                                    let value = kern.i16(po + 4)
                                    let key = left * 65536 + right
                                    if (kernPairs.get(key).isNone()) {
                                        kernPairs.add(key, Float64(value))
                                    }
                                }
                            }
                            off += subLen
                        }
                    }
                }
            case None => ()
        }

        // OS/2（可选）
        var xHeightOpt: Option<Float64> = None
        var capHeightOpt: Option<Float64> = None
        match (tables.get("OS/2")) {
            case Some(os2) =>
                if (os2.length >= 90) {
                    let os2r = full.sub(os2.offset, os2.length)
                    let version = os2r.u16(0)
                    if (version >= 2) {
                        xHeightOpt = Some(Float64(os2r.i16(86)))
                        capHeightOpt = Some(Float64(os2r.i16(88)))
                    }
                }
            case None => ()
        }

        var gsubLigatures = HashMap<String, Int64>()
        var gsubMaxComponents: Int64 = 0
        var gsubSingles = HashMap<Int64, Int64>()
        match (tables.get("GSUB")) {
            case Some(gsubRec) =>
                try {
                    let parsed = parseGsubLigatures(full.sub(gsubRec.offset, gsubRec.length), limits)
                    gsubLigatures = parsed[0]
                    gsubMaxComponents = parsed[1]
                    gsubSingles = parsed[2]
                } catch (e: FontException) {
                    gsubLigatures = HashMap<String, Int64>()
                    gsubMaxComponents = 0
                    gsubSingles = HashMap<Int64, Int64>()
                }
            case None => ()
        }
        var vmtxOffset: Int64 = 0
        var numLongVerMetrics: Int64 = 0
        match ((tables.get("vhea"), tables.get("vmtx"))) {
            case (Some(vh), Some(vm)) =>
                if (vh.length >= 36 && vm.length >= 4) {
                    let vhr = full.sub(vh.offset, vh.length)
                    let n = vhr.u16(34)
                    if (n > 0) {
                        vmtxOffset = vm.offset
                        numLongVerMetrics = n
                    }
                }
            case _ => ()
        }

        TrueTypeFont(full, limits, tables, unitsPerEm, indexToLocFormat, numGlyphs, numberOfHMetrics,
            ascender, descender, lineGap, hmtxRec.offset, locaRec.offset, glyfRec.offset,
            cmap4Opt, cmap12Opt, kernPairs, xHeightOpt, capHeightOpt, gsubLigatures, gsubMaxComponents,
            gsubSingles, vmtxOffset, numLongVerMetrics)
    }

    public func unitsPerEm(): Int64 {
        this.unitsPerEmValue
    }

    public func glyphCount(): Int64 {
        this.numGlyphs
    }

    public func metrics(): FontMetrics {
        FontMetrics(this.unitsPerEmValue, Float64(this.ascenderValue), Float64(-this.descenderValue),
            Float64(this.lineGapValue), this.xHeightValue, this.capHeightValue)
    }

    public func ascent(): Float64 {
        Float64(this.ascenderValue)
    }

    public func descent(): Float64 {
        Float64(-this.descenderValue)
    }

    public func lineGap(): Float64 {
        Float64(this.lineGapValue)
    }

    /** 字符到字形映射；未映射返回 `None`（不返回字形 0）。 */
    public func glyphIndex(codePoint: Int64): Option<Int64> {
        if (codePoint < 0 || codePoint > 0x10FFFF) {
            return None
        }
        match (this.cmap12) {
            case Some(c) =>
                match (lookup12(c, codePoint)) {
                    case Some(g) => return Some(g)
                    case None => ()
                }
            case None => ()
        }
        match (this.cmap4) {
            case Some(c) =>
                match (lookup4(this.full, c, codePoint)) {
                    case Some(g) => return Some(g)
                    case None => ()
                }
            case None => ()
        }
        None
    }

    /** 水平前进宽度（字体单位）；越界 `glyphId` 抛 `InvalidFont`。 */
    public func advanceWidth(glyphId: Int64): Float64 {
        if (glyphId < 0 || glyphId >= this.numGlyphs) {
            throw FontException(InvalidFont, "glyphId 越界：${glyphId}")
        }
        let metricIndex = if (glyphId < this.numberOfHMetrics) { glyphId } else { this.numberOfHMetrics - 1 }
        let off = this.hmtxOffset + metricIndex * 4
        Float64(this.full.u16(off))
    }

    /** GSUB 连字查询：后续组件 glyph 列表匹配时返回连字 glyph（无则 None）。 */
    public func ligatureGlyph(firstGlyph: Int64, components: Array<Int64>): Option<Int64> {
        if (components.size == 0 || components.size > this.gsubMaxComponents) { return None }
        let sb = StringBuilder()
        sb.append("${firstGlyph}")
        for (c in components) {
            sb.append(":")
            sb.append("${c}")
        }
        this.gsubLigatures.get(sb.toString())
    }

    /** GSUB 连字最大后续组件数（0 表示无连字表）。 */
    public func ligatureMaxComponents(): Int64 {
        this.gsubMaxComponents
    }

    /** GSUB type 1 单替换（无映射返回原 glyph）。 */
    public func singleSubstitution(glyphId: Int64): Int64 {
        match (this.gsubSingles.get(glyphId)) {
            case Some(v) => v
            case None => glyphId
        }
    }

    /** 纵向 advance（字体单位）；无 vhea/vmtx 或未初始化返回 0 由调用方回退字号。 */
    public func verticalAdvance(glyphId: Int64): Float64 {
        if (this.vmtxOffset <= 0 || this.numLongVerMetrics <= 0) { return 0.0 }
        if (glyphId < 0 || glyphId >= this.numGlyphs) { return 0.0 }
        let idx = if (glyphId < this.numLongVerMetrics) { glyphId } else { this.numLongVerMetrics - 1 }
        Float64(this.full.u16(this.vmtxOffset + idx * 4))
    }

    /** 字距调整值（字体单位）；无表/无字对返回 0。 */
    public func kern(leftGlyph: Int64, rightGlyph: Int64): Float64 {
        if (leftGlyph < 0 || rightGlyph < 0 || leftGlyph >= this.numGlyphs || rightGlyph >= this.numGlyphs) {
            return 0.0
        }
        match (this.kernPairs.get(leftGlyph * 65536 + rightGlyph)) {
            case Some(v) => v
            case None => 0.0
        }
    }

    /** 字形轮廓；空字形返回空轮廓（`Some`），单个字形数据损坏返回 `None`，越界 `glyphId` 抛 `InvalidFont`。 */
    public func glyphOutline(glyphId: Int64): Option<GlyphOutline> {
        if (glyphId < 0 || glyphId >= this.numGlyphs) {
            throw FontException(InvalidFont, "glyphId 越界：${glyphId}")
        }
        match (this.outlineCache.get(glyphId)) {
            case Some(cached) => return cached
            case None => ()
        }
        let parsed = this.outlineInternal(glyphId, 0)
        this.outlineCache.add(glyphId, parsed)
        parsed
    }

    private func locaAt(index: Int64): Int64 {
        if (this.indexToLocFormat == 0) {
            Int64(this.full.u16(this.locaOffset + index * 2)) * 2
        } else {
            this.full.u32(this.locaOffset + index * 4)
        }
    }

    private func outlineInternal(glyphId: Int64, depth: Int64): Option<GlyphOutline> {
        let start = this.locaAt(glyphId)
        let end = this.locaAt(glyphId + 1)
        if (end <= start) {
            return Some(GlyphOutline(Array<Array<OutlinePoint>>(), None))
        }
        let glyfLen = this.glyfOffset + end
        let glyfRecLen = end - start
        let glyfAbsStart = this.glyfOffset + start
        if (start < 0 || end < start || glyfAbsStart + glyfRecLen > this.full.length) {
            return None
        }
        let r = FontReader(this.full.data, glyfAbsStart, glyfRecLen)
        if (glyfRecLen < 10) {
            return None
        }
        let numberOfContours = r.i16(0)
        if (numberOfContours >= 0) {
            return parseSimpleGlyph(r, numberOfContours, this.limits)
        }
        return this.parseCompositeGlyph(r, depth)
    }

    private func parseCompositeGlyph(r: FontReader, depth: Int64): Option<GlyphOutline> {
        if (depth >= this.limits.maxCompositeDepth) {
            throw FontException(InvalidFont, "复合字形递归超过上限：${this.limits.maxCompositeDepth}")
        }
        let contours = ArrayList<Array<OutlinePoint>>()
        var minX = Float64.Max
        var minY = Float64.Max
        var maxX = Float64.Min
        var maxY = Float64.Min
        var anyPoint = false
        var off = 10
        var more = true
        var guard = 0
        while (more) {
            guard += 1
            if (guard > this.limits.maxPointsPerGlyph) {
                throw FontException(InvalidFont, "复合字形组件过多")
            }
            if (off + 4 > r.length) {
                throw FontException(InvalidFont, "复合字形数据截断")
            }
            let flags = r.u16(off)
            let compGlyph = r.u16(off + 2)
            off += 4
            if (compGlyph < 0 || compGlyph >= this.numGlyphs) {
                throw FontException(InvalidFont, "复合字形组件索引越界：${compGlyph}")
            }
            let ARG_1_AND_2_ARE_WORDS = 0x0001
            let ARGS_ARE_XY_VALUES = 0x0002
            let WE_HAVE_A_SCALE = 0x0008
            let MORE_COMPONENTS = 0x0020
            let WE_HAVE_AN_X_AND_Y_SCALE = 0x0040
            let WE_HAVE_A_TWO_BY_TWO = 0x0080
            var arg1 = 0.0
            var arg2 = 0.0
            if ((flags & ARG_1_AND_2_ARE_WORDS) != 0) {
                if (off + 4 > r.length) { throw FontException(InvalidFont, "复合字形参数截断") }
                arg1 = Float64(r.i16(off))
                arg2 = Float64(r.i16(off + 2))
                off += 4
            } else {
                if (off + 2 > r.length) { throw FontException(InvalidFont, "复合字形参数截断") }
                arg1 = Float64(r.i8(off))
                arg2 = Float64(r.i8(off + 1))
                off += 2
            }
            if ((flags & ARGS_ARE_XY_VALUES) == 0) {
                throw FontException(InvalidFont, "不支持按点对齐的复合字形组件")
            }
            var a = 1.0
            var b = 0.0
            var c = 0.0
            var d = 1.0
            if ((flags & WE_HAVE_A_SCALE) != 0) {
                if (off + 2 > r.length) { throw FontException(InvalidFont, "复合字形变换截断") }
                let s = r.f2dot14(off)
                off += 2
                a = s
                d = s
            } else if ((flags & WE_HAVE_AN_X_AND_Y_SCALE) != 0) {
                if (off + 4 > r.length) { throw FontException(InvalidFont, "复合字形变换截断") }
                a = r.f2dot14(off)
                d = r.f2dot14(off + 2)
                off += 4
            } else if ((flags & WE_HAVE_A_TWO_BY_TWO) != 0) {
                if (off + 8 > r.length) { throw FontException(InvalidFont, "复合字形变换截断") }
                a = r.f2dot14(off)
                b = r.f2dot14(off + 2)
                c = r.f2dot14(off + 4)
                d = r.f2dot14(off + 6)
                off += 8
            }
            match (this.outlineInternal(compGlyph, depth + 1)) {
                case Some(child) =>
                    for (contour in child.contours) {
                        let moved = Array<OutlinePoint>(contour.size, repeat: OutlinePoint(0.0, 0.0, true))
                        for (pi in 0..contour.size) {
                            let p = contour[pi]
                            let nx = a * p.x + c * p.y + arg1
                            let ny = b * p.x + d * p.y + arg2
                            moved[pi] = OutlinePoint(nx, ny, p.onCurve)
                            if (!anyPoint) {
                                minX = nx; maxX = nx; minY = ny; maxY = ny
                                anyPoint = true
                            } else {
                                if (nx < minX) { minX = nx }
                                if (nx > maxX) { maxX = nx }
                                if (ny < minY) { minY = ny }
                                if (ny > maxY) { maxY = ny }
                            }
                        }
                        contours.add(moved)
                    }
                case None => return None
            }
            more = (flags & MORE_COMPONENTS) != 0
        }
        let bounds: Option<Rect> = if (anyPoint) { Some(Rect(minX, minY, maxX - minX, maxY - minY)) } else { None }
        Some(GlyphOutline(contours.toArray(), bounds))
    }

    private func parseSimpleGlyph(r: FontReader, numberOfContours: Int64, limits: FontLimits): Option<GlyphOutline> {
        if (numberOfContours == 0) {
            return Some(GlyphOutline(Array<Array<OutlinePoint>>(), None))
        }
        try {
            let endPtsOff = 10
            if (endPtsOff + numberOfContours * 2 > r.length) {
                return None
            }
            let endPts = Array<Int64>(numberOfContours, repeat: 0)
            for (i in 0..numberOfContours) {
                endPts[i] = r.u16(endPtsOff + i * 2)
                if (i > 0 && endPts[i] <= endPts[i - 1]) {
                    return None
                }
            }
            let pointCount = endPts[numberOfContours - 1] + 1
            if (pointCount <= 0) {
                return None
            }
            if (pointCount > limits.maxPointsPerGlyph) {
                throw FontException(SizeLimit, "单字形点数超过上限：${pointCount} > ${limits.maxPointsPerGlyph}")
            }
            var off = endPtsOff + numberOfContours * 2
            if (off + 2 > r.length) {
                return None
            }
            let instrLen = r.u16(off)
            off += 2 + instrLen
            if (off > r.length) {
                return None
            }
            let flags = Array<Int64>(pointCount, repeat: 0)
            var fi = 0
            while (fi < pointCount) {
                if (off >= r.length) {
                    return None
                }
                let flag = r.u8(off)
                off += 1
                flags[fi] = flag
                fi += 1
                if ((flag & 0x08) != 0) {
                    if (off >= r.length) {
                        return None
                    }
                    let rep = r.u8(off)
                    off += 1
                    for (_ in 0..rep) {
                        if (fi >= pointCount) {
                            return None
                        }
                        flags[fi] = flag
                        fi += 1
                    }
                }
            }
            let xs = Array<Float64>(pointCount, repeat: 0.0)
            var cur = 0.0
            for (i in 0..pointCount) {
                let flag = flags[i]
                let isShort = (flag & 0x02) != 0
                let sameOrPositive = (flag & 0x10) != 0
                if (isShort) {
                    if (off >= r.length) { return None }
                    let d = Float64(r.u8(off))
                    off += 1
                    cur += if (sameOrPositive) { d } else { -d }
                } else if (!sameOrPositive) {
                    if (off + 2 > r.length) { return None }
                    cur += Float64(r.i16(off))
                    off += 2
                }
                xs[i] = cur
            }
            let ys = Array<Float64>(pointCount, repeat: 0.0)
            cur = 0.0
            for (i in 0..pointCount) {
                let flag = flags[i]
                let isShort = (flag & 0x04) != 0
                let sameOrPositive = (flag & 0x20) != 0
                if (isShort) {
                    if (off >= r.length) { return None }
                    let d = Float64(r.u8(off))
                    off += 1
                    cur += if (sameOrPositive) { d } else { -d }
                } else if (!sameOrPositive) {
                    if (off + 2 > r.length) { return None }
                    cur += Float64(r.i16(off))
                    off += 2
                }
                ys[i] = cur
            }
            let contours = Array<Array<OutlinePoint>>(numberOfContours, repeat: Array<OutlinePoint>())
            var startIdx = 0
            var minX = Float64.Max
            var minY = Float64.Max
            var maxX = Float64.Min
            var maxY = Float64.Min
            for (ci in 0..numberOfContours) {
                let endIdx = endPts[ci]
                let len = endIdx - startIdx + 1
                if (len <= 0) {
                    return None
                }
                let pts = Array<OutlinePoint>(len, repeat: OutlinePoint(0.0, 0.0, true))
                for (k in 0..len) {
                    let idx = startIdx + k
                    let onCurve = (flags[idx] & 0x01) != 0
                    let px = xs[idx]
                    let py = ys[idx]
                    pts[k] = OutlinePoint(px, py, onCurve)
                    if (px < minX) { minX = px }
                    if (px > maxX) { maxX = px }
                    if (py < minY) { minY = py }
                    if (py > maxY) { maxY = py }
                }
                contours[ci] = pts
                startIdx = endIdx + 1
            }
            Some(GlyphOutline(contours, Some(Rect(minX, minY, maxX - minX, maxY - minY))))
        } catch (e: FontException) {
            if (e.kind.toString() == "SizeLimit") {
                throw e
            }
            None
        }
    }
}

func lookup12(c: CmapFormat12, cp: Int64): Option<Int64> {
    var lo = 0
    var hi = c.groupCount - 1
    while (lo <= hi) {
        let mid = (lo + hi) / 2
        if (cp < c.startChars[mid]) {
            hi = mid - 1
        } else if (cp > c.endChars[mid]) {
            lo = mid + 1
        } else {
            let gid = c.startGlyphs[mid] + (cp - c.startChars[mid])
            return if (gid == 0) { None } else { Some(gid) }
        }
    }
    None
}

func lookup4(full: FontReader, c: CmapFormat4, cp: Int64): Option<Int64> {
    for (i in 0..c.segCount) {
        if (cp <= c.endCodes[i]) {
            if (cp < c.startCodes[i]) {
                return None
            }
            let delta = c.idDeltas[i]
            let ro = c.idRangeOffsets[i]
            if (ro == 0) {
                let gid = (cp + delta) & 0xFFFF
                return if (gid == 0) { None } else { Some(gid) }
            }
            let addr = c.glyphIdArrayBaseAbs + i * 2 + ro + (cp - c.startCodes[i]) * 2
            if (addr < 0 || addr + 2 > full.length) {
                return None
            }
            let raw = full.u16(addr)
            if (raw == 0) {
                return None
            }
            let gid = (raw + delta) & 0xFFFF
            return if (gid == 0) { None } else { Some(gid) }
        }
    }
    None
}

func gsubCoverageIndex(r: FontReader, covOff: Int64, glyphId: Int64): Option<Int64> {
    if (covOff < 0 || covOff + 4 > r.length) { return None }
    let fmt = r.u16(covOff)
    if (fmt == 1) {
        let count = r.u16(covOff + 2)
        if (count < 0 || count > 65535 || covOff + 4 + count * 2 > r.length) { return None }
        for (i in 0..count) {
            if (r.u16(covOff + 4 + i * 2) == glyphId) { return Some(i) }
        }
        return None
    }
    if (fmt == 2) {
        let count = r.u16(covOff + 2)
        if (count < 0 || count > 65535 || covOff + 4 + count * 6 > r.length) { return None }
        for (i in 0..count) {
            let base = covOff + 4 + i * 6
            let start = r.u16(base)
            let end = r.u16(base + 2)
            let startIdx = r.u16(base + 4)
            if (glyphId >= start && glyphId <= end) {
                return Some(startIdx + (glyphId - start))
            }
        }
        return None
    }
    None
}

func parseGsubLigatures(gsub: FontReader, limits: FontLimits):
    (HashMap<String, Int64>, Int64, HashMap<Int64, Int64>) {
    let ligs = HashMap<String, Int64>()
    let singles = HashMap<Int64, Int64>()
    var maxComponents: Int64 = 0
    if (gsub.length < 10) { return (ligs, maxComponents, singles) }
    let lookupListOff = gsub.u16(8)
    if (lookupListOff <= 0 || lookupListOff + 2 > gsub.length) { return (ligs, maxComponents, singles) }
    let lookupCount = gsub.u16(lookupListOff)
    if (lookupCount < 0 || lookupCount > 4096) { return (ligs, maxComponents, singles) }
    // FeatureList：仅启用 liga/rlig/calt/dlig/ccmp 等特性引用的 lookup
    let enabledLookups = ArrayList<Int64>()
    let featureListOff = gsub.u16(6)
    var hasFeatureInfo = false
    if (featureListOff > 0 && featureListOff + 2 <= gsub.length) {
        let featureCount = gsub.u16(featureListOff)
        if (featureCount > 0 && featureCount < 1024) {
            let enabledTags = ["liga", "rlig", "calt", "dlig", "ccmp", "clig"]
            for (fi in 0..featureCount) {
                let rec = featureListOff + 2 + fi * 6
                if (rec + 6 > gsub.length) { break }
                let tag = String.fromUtf8(gsub.copyBytes(rec, 4))
                let featOff = featureListOff + gsub.u16(rec + 4)
                if (featOff + 4 > gsub.length) { continue }
                var on = false
                for (t in enabledTags) { if (t == tag) { on = true } }
                if (!on) { continue }
                hasFeatureInfo = true
                let lc = gsub.u16(featOff + 2)
                for (k in 0..lc) {
                    let pos = featOff + 4 + k * 2
                    if (pos + 2 > gsub.length) { break }
                    enabledLookups.add(gsub.u16(pos))
                }
            }
            // 若存在 FeatureList 但未声明任何启用特性，则禁用全部特性 lookup（回退空）
            if (!hasFeatureInfo) { return (ligs, maxComponents, singles) }
        }
    }
    for (li in 0..lookupCount) {
        if (hasFeatureInfo) {
            var selected = false
            for (x in enabledLookups) { if (x == li) { selected = true } }
            if (!selected) { continue }
        }
        let lo = lookupListOff + 2 + li * 2
        if (lo + 2 > gsub.length) { break }
        let lookupOff = lookupListOff + gsub.u16(lo)
        if (lookupOff < 0 || lookupOff + 6 > gsub.length) { continue }
        let lookupType = gsub.u16(lookupOff)
        if (lookupType != 1 && lookupType != 4) { continue }
        let subCount = gsub.u16(lookupOff + 4)
        if (subCount < 0 || subCount > 1024) { continue }
        for (si in 0..subCount) {
            let so = lookupOff + 6 + si * 2
            if (so + 2 > gsub.length) { break }
            let subOff = lookupOff + gsub.u16(so)
            if (subOff < 0 || subOff + 6 > gsub.length) { continue }
            let fmt = gsub.u16(subOff)
            if (lookupType == 1) {
                if (fmt != 1) { continue }
                let covOff = subOff + gsub.u16(subOff + 2)
                let deltaGlyph = gsub.i16(subOff + 4)
                let covFmt = gsub.u16(covOff)
                var nCov: Int64 = 0
                if (covFmt == 1) { nCov = gsub.u16(covOff + 2) }
                else if (covFmt == 2) {
                    let rc = gsub.u16(covOff + 2)
                    for (ri in 0..rc) {
                        if (covOff + 4 + ri * 6 + 6 > gsub.length) { break }
                        let st = gsub.u16(covOff + 4 + ri * 6)
                        let en = gsub.u16(covOff + 4 + ri * 6 + 2)
                        for (g in st..(en + 1)) {
                            if (singles.get(g).isNone()) { singles.add(g, g + deltaGlyph) }
                        }
                    }
                    continue
                }
                for (ci in 0..nCov) {
                    match (gsubCoverageGlyphId(gsub, covOff, ci)) {
                        case Some(g) =>
                            if (singles.get(g).isNone()) { singles.add(g, g + deltaGlyph) }
                        case None => ()
                    }
                }
                continue
            }
            if (lookupType == 4) {
                if (fmt != 1) { continue }
                let covOff = subOff + gsub.u16(subOff + 2)
                let ligSetCount = gsub.u16(subOff + 4)
                if (ligSetCount < 0 || ligSetCount > 65535 || subOff + 6 + ligSetCount * 2 > gsub.length) { continue }
                for (ci in 0..ligSetCount) {
                    let glyphId = gsubCoverageGlyphId(gsub, covOff, ci)
                    if (glyphId.isNone()) { continue }
                    let firstGlyph = glyphId.getOrThrow()
                    let setOff = subOff + gsub.u16(subOff + 6 + ci * 2)
                    if (setOff < 0 || setOff + 2 > gsub.length) { continue }
                    let ligCount = gsub.u16(setOff)
                    if (ligCount < 0 || ligCount > 65535 || setOff + 2 + ligCount * 2 > gsub.length) { continue }
                    for (lj in 0..ligCount) {
                        let ligOff = setOff + gsub.u16(setOff + 2 + lj * 2)
                        if (ligOff < 0 || ligOff + 4 > gsub.length) { continue }
                        let ligGlyph = gsub.u16(ligOff)
                        let compCount = gsub.u16(ligOff + 2)
                        if (compCount < 2 || compCount > 16 || ligOff + 4 + (compCount - 1) * 2 > gsub.length) {
                            continue
                        }
                        let sb = StringBuilder()
                        sb.append("${firstGlyph}")
                        for (k in 1..compCount) {
                            sb.append(":")
                            sb.append("${gsub.u16(ligOff + 4 + (k - 1) * 2)}")
                        }
                        let key = sb.toString()
                        if (ligs.get(key).isNone()) { ligs.add(key, ligGlyph) }
                        if (compCount - 1 > maxComponents) { maxComponents = compCount - 1 }
                    }
                }
            }
        }
    }
    (ligs, maxComponents, singles)
}

func gsubCoverageGlyphId(r: FontReader, covOff: Int64, index: Int64): Option<Int64> {
    if (covOff < 0 || covOff + 4 > r.length) { return None }
    let fmt = r.u16(covOff)
    if (fmt == 1) {
        let count = r.u16(covOff + 2)
        if (index < 0 || index >= count || covOff + 4 + index * 2 + 2 > r.length) { return None }
        return Some(r.u16(covOff + 4 + index * 2))
    }
    if (fmt == 2) {
        let count = r.u16(covOff + 2)
        if (count < 0 || count > 65535 || covOff + 4 + count * 6 > r.length) { return None }
        for (i in 0..count) {
            let base = covOff + 4 + i * 6
            let start = r.u16(base)
            let end = r.u16(base + 2)
            let startIdx = r.u16(base + 4)
            let range = end - start + 1
            if (index >= startIdx && index < startIdx + range) {
                return Some(start + (index - startIdx))
            }
        }
    }
    None
}
