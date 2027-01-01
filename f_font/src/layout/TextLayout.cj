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
package fountain::f_font.layout

import std.collection.ArrayList
import fountain::f_font.ttf.*
import fountain::f_font.font.*
import fountain::f_font.shape.*

public class TextLine {
    public let glyphs: Array<ShapedGlyph>
    public let startCluster: Int64
    public let endCluster: Int64
    public let width: Float64
    public let baselineY: Float64
    public let hardBreak: Bool
    public let missingCount: Int64

    public init(glyphs: Array<ShapedGlyph>, startCluster: Int64, endCluster: Int64, width: Float64,
        baselineY: Float64, hardBreak: Bool, missingCount: Int64) {
        this.glyphs = glyphs
        this.startCluster = startCluster
        this.endCluster = endCluster
        this.width = width
        this.baselineY = baselineY
        this.hardBreak = hardBreak
        this.missingCount = missingCount
    }
}

public class ParagraphLayout {
    public let lines: Array<TextLine>
    public let width: Float64
    public let height: Float64
    public let overflow: Bool
    public let missingGlyphs: Int64
    public let fontSizePx: Float64
    public let lineHeightPx: Float64
    public let ascent: Float64
    public let descent: Float64
    public let writingMode: WritingMode
    public let baseRtl: Bool

    public init(lines: Array<TextLine>, width: Float64, height: Float64, overflow: Bool,
        missingGlyphs: Int64, fontSizePx: Float64, lineHeightPx: Float64, ascent: Float64, descent: Float64,
        writingMode!: WritingMode = WritingMode.Horizontal, baseRtl!: Bool = false) {
        this.lines = lines
        this.width = width
        this.height = height
        this.overflow = overflow
        this.missingGlyphs = missingGlyphs
        this.fontSizePx = fontSizePx
        this.lineHeightPx = lineHeightPx
        this.ascent = ascent
        this.descent = descent
        this.writingMode = writingMode
        this.baseRtl = baseRtl
    }
}

class TextSegment {
    let runes: Array<Rune>
    let text: String
    let startCluster: Int64

    init(runes: Array<Rune>, text: String, startCluster: Int64) {
        this.runes = runes
        this.text = text
        this.startCluster = startCluster
    }
}

/** 段落断行与布局：贪心换行、简化 CJK 禁则、显式换行、超长硬断。 */
public class TextLayout {
    let shaper: TextShaper

    public init(shaper!: TextShaper = BasicShaper()) {
        this.shaper = shaper
    }

    public func layout(text: String, style: TextStyle, registry: FontRegistry,
        maxWidth!: Option<Float64> = None): ParagraphLayout {
        var limitGiven = false
        var limit = 0.0
        match (maxWidth) {
            case Some(w) =>
                if (w <= 0.0) {
                    throw FontException(InvalidArgument, "最大行宽必须为正：${w}")
                }
                limit = w
                limitGiven = true
            case None => ()
        }
        let lineHeightPx = style.fontSizePx * style.lineHeight
        if (text.isEmpty()) {
            return ParagraphLayout(Array<TextLine>(), 0.0, 0.0, false, 0, style.fontSizePx, lineHeightPx, 0.0, 0.0,
                writingMode: style.writingMode)
        }
        let segments = splitSegments(text)
        var paraBaseRtl = false
        var paraBaseSet = false
        for (seg in segments) {
            if (!paraBaseSet) {
                let d = segmentBaseRtl(seg)
                if (d.isSome()) {
                    paraBaseRtl = d.getOrThrow()
                    paraBaseSet = true
                }
            }
        }
        if (style.writingMode.toString() == "Vertical") {
            return layoutVertical(this.shaper, segments, style, registry, lineHeightPx, paraBaseRtl)
        }
        let allLines = ArrayList<TextLine>()
        var overflow = false
        var totalMissing = 0
        var ascent = 0.0
        var descent = 0.0
        var ascentSet = false
        var lineCounter = 0
        for (seg in segments) {
            let shaped = this.shaper.shape(seg.text, style, registry)
            if (!ascentSet) {
                ascent = shaped.ascent
                descent = shaped.descent
                ascentSet = true
            }
            let remapped = ArrayList<ShapedGlyph>()
            for (g in shaped.glyphs) {
                remapped.add(g.withCluster(seg.startCluster + g.cluster))
            }
            let absShaped = ShapedText(remapped.toArray(), shaped.width, shaped.ascent, shaped.descent, shaped.missingCount)
            let segRtl = match (segmentBaseRtl(seg)) { case Some(v) => v; case None => paraBaseRtl }
            let produced = layoutSegment(seg, absShaped, limitGiven, limit, lineHeightPx, ascent, lineCounter, segRtl)
            for (line in produced.lines) {
                allLines.add(line)
                lineCounter += 1
                totalMissing += line.missingCount
                if (line.hardBreak) { overflow = true }
            }
        }
        var maxW = 0.0
        for (line in allLines) {
            if (line.width > maxW) { maxW = line.width }
        }
        let height = Float64(allLines.size) * lineHeightPx
        ParagraphLayout(allLines.toArray(), maxW, height, overflow, totalMissing, style.fontSizePx, lineHeightPx,
            ascent, descent, writingMode: style.writingMode, baseRtl: paraBaseRtl)
    }
}

class SegmentLines {
    let lines: Array<TextLine>
    init(lines: Array<TextLine>) { this.lines = lines }
}

func splitSegments(text: String): Array<TextSegment> {
    let runes = text.toRuneArray()
    let result = ArrayList<TextSegment>()
    let curRunes = ArrayList<Rune>()
    var curText = StringBuilder()
    var startCluster = 0
    var i = 0
    while (i < runes.size) {
        let cp = UInt32(runes[i])
        if (cp == 13 || cp == 10) {
            result.add(TextSegment(curRunes.toArray(), curText.toString(), startCluster))
            curRunes.clear()
            curText = StringBuilder()
            if (cp == 13 && i + 1 < runes.size && UInt32(runes[i + 1]) == 10) {
                i += 2
            } else {
                i += 1
            }
            startCluster = i
            continue
        }
        if (cp == 9) {
            curRunes.add(r' ')
            curText.append(r' ')
        } else {
            curRunes.add(runes[i])
            curText.append(runes[i])
        }
        i += 1
    }
    result.add(TextSegment(curRunes.toArray(), curText.toString(), startCluster))
    result.toArray()
}

class LineBuildContext {
    let seg: TextSegment
    let glyphs: Array<ShapedGlyph>
    let widths: Array<Float64>
    let lineHeightPx: Float64
    let ascent: Float64
    let startLineIndex: Int64
    let baseRtl: Bool
    var emitted = 0
    var overflow = false

    init(seg: TextSegment, glyphs: Array<ShapedGlyph>, widths: Array<Float64>, lineHeightPx: Float64,
        ascent: Float64, startLineIndex: Int64, baseRtl!: Bool = false) {
        this.seg = seg
        this.glyphs = glyphs
        this.widths = widths
        this.lineHeightPx = lineHeightPx
        this.ascent = ascent
        this.startLineIndex = startLineIndex
        this.baseRtl = baseRtl
    }

    func emit(start: Int64, end: Int64, width: Float64, hard: Bool): TextLine {
        let lineGlyphs = ArrayList<ShapedGlyph>()
        var missing = 0
        for (g in this.glyphs) {
            let rel = g.cluster - this.seg.startCluster
            if (rel >= start && rel < end) {
                lineGlyphs.add(g)
                if (g.missing) { missing += 1 }
            }
        }
        let baselineY = Float64(this.startLineIndex + this.emitted) * this.lineHeightPx + this.ascent
        this.emitted += 1
        let ordered = reorderBidi(lineGlyphs.toArray(), this.baseRtl)
        TextLine(ordered, this.seg.startCluster + start, this.seg.startCluster + end, width,
            baselineY, hard, missing)
    }
}

func layoutSegment(seg: TextSegment, shaped: ShapedText, limitGiven: Bool, limit: Float64,
    lineHeightPx: Float64, ascent: Float64, startLineIndex: Int64, baseRtl: Bool): SegmentLines {
    let m = seg.runes.size
    let widths = Array<Float64>(m, repeat: 0.0)
    for (g in shaped.glyphs) {
        let rel = g.cluster - seg.startCluster
        if (rel >= 0 && rel < m) {
            widths[rel] += g.xAdvance
        }
    }
    let ctx = LineBuildContext(seg, shaped.glyphs, widths, lineHeightPx, ascent, startLineIndex, baseRtl: baseRtl)
    if (m == 0) {
        return SegmentLines([ctx.emit(0, 0, 0.0, false)])
    }
    if (!limitGiven) {
        return SegmentLines([ctx.emit(0, m, measureRange(seg.runes, widths, 0, m), false)])
    }
    let lines = ArrayList<TextLine>()
    var lineStart = 0
    while (lineStart < m) {
        var i = lineStart
        var visible = 0.0
        var pending = 0.0
        var seen = false
        var lastBreak = -1
        var lastBreakWidth = 0.0
        var broke = false
        while (i < m) {
            let cp = Int64(UInt32(seg.runes[i]))
            let w = widths[i]
            if (isSpaceCp(cp)) {
                pending += w
            } else {
                visible += pending + w
                pending = 0.0
                seen = true
            }
            if (i + 1 < m) {
                let nextCp = Int64(UInt32(seg.runes[i + 1]))
                if (canBreakBetween(cp, nextCp)) {
                    lastBreak = i + 1
                    lastBreakWidth = visible
                }
            }
            if (seen && visible > limit) {
                if (lastBreak > lineStart && lastBreakWidth <= limit) {
                    lines.add(ctx.emit(lineStart, lastBreak, lastBreakWidth, false))
                    lineStart = lastBreak
                    broke = true
                    break
                }
                let prevCp = if (i > lineStart) { Int64(UInt32(seg.runes[i - 1])) } else { -1 }
                if (isForbiddenLineStart(cp) || (i > lineStart && isForbiddenLineEnd(prevCp))) {
                    if (i - 1 > lineStart) {
                        let cut = i - 1
                        let wcut = measureRange(seg.runes, widths, lineStart, cut)
                        lines.add(ctx.emit(lineStart, cut, wcut, true))
                        lineStart = cut
                        ctx.overflow = true
                        broke = true
                        break
                    }
                    let endI = if (i + 1 <= m) { i + 1 } else { m }
                    let wI = measureRange(seg.runes, widths, lineStart, endI)
                    lines.add(ctx.emit(lineStart, endI, wI, true))
                    lineStart = endI
                    ctx.overflow = true
                    broke = true
                    break
                }
                if (i > lineStart) {
                    let wrange = measureRange(seg.runes, widths, lineStart, i)
                    lines.add(ctx.emit(lineStart, i, wrange, true))
                    lineStart = i
                    ctx.overflow = true
                    broke = true
                    break
                }
                let wrange = measureRange(seg.runes, widths, lineStart, i + 1)
                lines.add(ctx.emit(lineStart, i + 1, wrange, true))
                lineStart = i + 1
                ctx.overflow = true
                broke = true
                break
            }
            i += 1
        }
        if (!broke) {
            let wrange = measureRange(seg.runes, widths, lineStart, m)
            lines.add(ctx.emit(lineStart, m, wrange, false))
            lineStart = m
        }
    }
    SegmentLines(lines.toArray())
}

func measureRange(runes: Array<Rune>, widths: Array<Float64>, start: Int64, end: Int64): Float64 {
    var s = start
    while (s < end && isSpaceCp(Int64(UInt32(runes[s])))) {
        s += 1
    }
    var e = end
    while (e > s && isSpaceCp(Int64(UInt32(runes[e - 1])))) {
        e -= 1
    }
    var total = 0.0
    for (i in s..e) {
        total += widths[i]
    }
    total
}

func isSpaceCp(cp: Int64): Bool {
    cp == 0x20 || cp == 0x09
}

func isCjkCp(cp: Int64): Bool {
    (cp >= 0x2E80 && cp <= 0x9FFF) ||
        (cp >= 0x3000 && cp <= 0x303F) ||
        (cp >= 0xAC00 && cp <= 0xD7AF) ||
        (cp >= 0xF900 && cp <= 0xFAFF) ||
        (cp >= 0xFE30 && cp <= 0xFE4F) ||
        (cp >= 0xFF00 && cp <= 0xFFEF) ||
        (cp >= 0x20000 && cp <= 0x2FA1F)
}

func isForbiddenLineStart(cp: Int64): Bool {
    match (cp) {
        case 0x2C | 0x2E | 0x3A | 0x3B | 0x3F | 0x21 | 0x29 | 0x5D | 0x7D => true
        case 0x3001 | 0x3002 | 0xFF0C | 0xFF0E | 0xFF1A | 0xFF1B | 0xFF1F | 0xFF01 => true
        case 0xFF09 | 0xFF3D | 0xFF5D | 0x300D | 0x300F | 0x3011 | 0x3015 => true
        case 0x300B | 0x3009 | 0x3017 | 0x201D | 0x2019 | 0x2026 | 0x2014 | 0x2015 => true
        case 0xFF5E | 0x00B7 | 0x30FB | 0xFF64 | 0xFF63 => true
        case _ => false
    }
}

func isForbiddenLineEnd(cp: Int64): Bool {
    match (cp) {
        case 0x28 | 0x5B | 0x7B => true
        case 0xFF08 | 0xFF3B | 0xFF5B | 0x300C | 0x300E | 0x3010 | 0x3014 => true
        case 0x300A | 0x3008 | 0x3016 | 0x201C | 0x2018 => true
        case _ => false
    }
}

func canBreakBetween(prev: Int64, next: Int64): Bool {
    if (isForbiddenLineStart(next) || isForbiddenLineEnd(prev)) {
        return false
    }
    if (isSpaceCp(prev)) {
        return true
    }
    if (prev == 0x2D) {
        return true
    }
    if (isCjkCp(prev) && isCjkCp(next)) {
        return true
    }
    false
}


func isBidiRtl(cp: Int64): Bool {
    (cp >= 0x590 && cp <= 0x5FF) || (cp >= 0x600 && cp <= 0x6FF) ||
        (cp >= 0x700 && cp <= 0x74F) || (cp >= 0x750 && cp <= 0x77F) ||
        (cp >= 0xFB1D && cp <= 0xFDFF) || (cp >= 0xFE70 && cp <= 0xFEFF) ||
        (cp >= 0x10800 && cp <= 0x10FFF) || (cp >= 0x1E800 && cp <= 0x1EFFF)
}

func isBidiNeutral(cp: Int64): Bool {
    cp == 32 || (cp >= 9 && cp <= 13) || (cp >= 33 && cp <= 47) || (cp >= 58 && cp <= 64) ||
        (cp >= 91 && cp <= 96) || (cp >= 123 && cp <= 126) || cp == 0x00A0 ||
        (cp >= 0x2000 && cp <= 0x206F) || (cp >= 0x3000 && cp <= 0x303F)
}

func segmentBaseRtl(seg: TextSegment): Option<Bool> {
    for (r in seg.runes) {
        let cp = Int64(UInt32(r))
        if (isBidiNeutral(cp)) { continue }
        return Some(isBidiRtl(cp))
    }
    None
}

/** UAX#9 核心规则风格：显式嵌入/覆盖、隐式级别与 L2 按级别反转。 */
func reorderBidi(glyphs: Array<ShapedGlyph>, baseRtl: Bool): Array<ShapedGlyph> {
    if (glyphs.size == 0) { return glyphs }
    let baseLevel: Int64 = if (baseRtl) { 1 } else { 0 }
    let outGlyphs = ArrayList<ShapedGlyph>()
    let levels = ArrayList<Int64>()
    let dirs = ArrayList<Int64>() // 1=L, -1=R, 0=neutral, 2=EN/AN
    // 显式嵌入栈（level, override: 0 none, 1 L, -1 R, 2 isolate?）
    let stackLevel = ArrayList<Int64>()
    let stackOverride = ArrayList<Int64>()
    stackLevel.add(baseLevel)
    stackOverride.add(0)
    var lastStrong: Int64 = if (baseRtl) { -1 } else { 1 }
    for (g in glyphs) {
        let cp = g.codePoint
        // 显式控制字符：LRE/RLE/LRO/RLO/PDF/LRI/RLI/FSI/PDI
        if (cp == 0x202A || cp == 0x202D || cp == 0x2066 || cp == 0x2068) {
            let cur = stackLevel[stackLevel.size - 1]
            let nl = if (cur % 2 == 0) { cur + 2 } else { cur + 1 }
            stackLevel.add(nl)
            stackOverride.add(if (cp == 0x202D) { 1 } else { 0 })
            continue
        }
        if (cp == 0x202B || cp == 0x202E || cp == 0x2067) {
            let cur = stackLevel[stackLevel.size - 1]
            let nl = if (cur % 2 == 0) { cur + 1 } else { cur + 2 }
            stackLevel.add(nl)
            stackOverride.add(if (cp == 0x202E) { -1 } else { 0 })
            continue
        }
        if (cp == 0x202C || cp == 0x2069) {
            if (stackLevel.size > 1) {
                stackLevel.remove(at: stackLevel.size - 1)
                stackOverride.remove(at: stackOverride.size - 1)
            }
            continue
        }
        let curLevel = stackLevel[stackLevel.size - 1]
        let ov = stackOverride[stackOverride.size - 1]
        var d: Int64
        if (ov == 1) { d = 1 }
        else if (ov == -1) { d = -1 }
        else if (cp >= 0x30 && cp <= 0x39) { d = 2 }
        else if (isBidiNeutral(cp)) { d = 0 }
        else if (isBidiRtl(cp)) { d = -1 }
        else { d = 1 }
        if (d == 1 || d == -1) { lastStrong = d }
        outGlyphs.add(g)
        levels.add(curLevel)
        dirs.add(d)
    }
    // 隐式级别 I1/I2
    for (i in 0..outGlyphs.size) {
        var lv = levels[i]
        let d = dirs[i]
        var eff = d
        if (eff == 0) { eff = lastStrongFor(dirs.toArray(), i, baseLevel) }
        if (eff == 2) {
            lv = if (lv % 2 == 0) { lv + 2 } else { lv + 1 }
        } else if (eff == -1) {
            if (lv % 2 == 0) { lv += 1 }
        } else {
            if (lv % 2 == 1) { lv += 1 }
        }
        levels[i] = lv
    }
    // L2 从最高级别到最低奇数级别反转连续 run
    var maxLv: Int64 = 0
    var minOdd: Int64 = 999
    for (lv in levels) {
        if (lv > maxLv) { maxLv = lv }
        if (lv % 2 == 1 && lv < minOdd) { minOdd = lv }
    }
    if (minOdd > maxLv) { minOdd = maxLv + 1 }
    let arr = outGlyphs.toArray()
    let lvArr = levels.toArray()
    var lev = maxLv
    while (lev >= minOdd) {
        var i = 0
        while (i < arr.size) {
            if (lvArr[i] >= lev) {
                var j = i
                while (j < arr.size && lvArr[j] >= lev) { j += 1 }
                var a = i
                var b = j - 1
                while (a < b) {
                    let tg = arr[a]
                    arr[a] = arr[b]
                    arr[b] = tg
                    let tl = lvArr[a]
                    lvArr[a] = lvArr[b]
                    lvArr[b] = tl
                    a += 1
                    b -= 1
                }
                i = j
            } else { i += 1 }
        }
        lev -= 1
    }
    arr
}

func lastStrongFor(dirs: Array<Int64>, idx: Int64, baseLevel: Int64): Int64 {
    var i = idx - 1
    while (i >= 0) {
        if (dirs[i] == 1 || dirs[i] == -1) { return dirs[i] }
        i -= 1
    }
    if (baseLevel % 2 == 1) { -1 } else { 1 }
}

func layoutVertical(shaper: TextShaper, segments: Array<TextSegment>, style: TextStyle, registry: FontRegistry,
    lineHeightPx: Float64, baseRtl: Bool): ParagraphLayout {
    let lines = ArrayList<TextLine>()
    var maxHeight: Float64 = 0.0
    var totalMissing: Int64 = 0
    var asc = 0.0
    var desc = 0.0
    var ascSet = false
    for (seg in segments) {
        let shaped = shaper.shape(seg.text, style, registry)
        if (!ascSet) {
            asc = shaped.ascent
            desc = shaped.descent
            ascSet = true
        }
        let remapped = ArrayList<ShapedGlyph>()
        for (g in shaped.glyphs) {
            remapped.add(g.withCluster(seg.startCluster + g.cluster))
        }
        let segRtl = match (segmentBaseRtl(seg)) { case Some(v) => v; case None => baseRtl }
        let ordered = reorderBidi(remapped.toArray(), segRtl)
        var colH = 0.0
        for (g in ordered) {
            colH += if (g.yAdvance > 0.0) { g.yAdvance } else { style.fontSizePx }
        }
        if (colH > maxHeight) { maxHeight = colH }
        totalMissing += shaped.missingCount
        lines.add(TextLine(ordered, seg.startCluster, seg.startCluster + seg.runes.size, lineHeightPx, 0.0,
            false, shaped.missingCount))
    }
    let width = Float64(lines.size) * lineHeightPx
    ParagraphLayout(lines.toArray(), width, maxHeight, false, totalMissing, style.fontSizePx, lineHeightPx, asc, desc,
        writingMode: WritingMode.Vertical, baseRtl: baseRtl)
}
