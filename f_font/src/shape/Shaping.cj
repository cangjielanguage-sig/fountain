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
package fountain::f_font.shape

import std.collection.ArrayList
import fountain::f_font.ttf.*
import fountain::f_font.font.*

/** 书写模式：水平左到右或竖排（列从右向左）。 */
public enum WritingMode {
    | Horizontal
    | Vertical

    public func toString(): String {
        match (this) {
            case Horizontal => "Horizontal"
            case Vertical => "Vertical"
        }
    }
}

/** 文本样式：`fontSizePx` 为像素字号；`lineHeight` 为行高倍数。 */
public class TextStyle {
    public let family: String

    public let fontSizePx: Float64
    public let weight: Int64
    public let slant: FontSlant
    public let letterSpacing: Float64
    public let lineHeight: Float64
    public let writingMode: WritingMode
    public let scriptTag: String
    public let languageTag: String

    public init(family: String, fontSizePx: Float64, weight!: Int64 = 400,
        slant!: FontSlant = FontSlant.Upright, letterSpacing!: Float64 = 0.0, lineHeight!: Float64 = 1.2,
        writingMode!: WritingMode = WritingMode.Horizontal, scriptTag!: String = "", languageTag!: String = "") {
        if (fontSizePx <= 0.0) {
            throw FontException(InvalidArgument, "字号必须为正：${fontSizePx}")
        }
        if (letterSpacing < 0.0) {
            throw FontException(InvalidArgument, "字母间距不能为负：${letterSpacing}")
        }
        if (lineHeight <= 0.0) {
            throw FontException(InvalidArgument, "行高倍数必须为正：${lineHeight}")
        }
        if (weight < 1) {
            throw FontException(InvalidArgument, "字重必须 >= 1：${weight}")
        }
        this.family = family
        this.fontSizePx = fontSizePx
        this.weight = weight
        this.slant = slant
        this.letterSpacing = letterSpacing
        this.lineHeight = lineHeight
        this.writingMode = writingMode
        this.scriptTag = scriptTag
        this.languageTag = languageTag
    }
}

public class ShapedGlyph {
    public let fontId: Int64
    public let glyphId: Int64
    public let codePoint: Int64
    public let cluster: Int64
    public let xAdvance: Float64
    public let xOffset: Float64
    public let yOffset: Float64
    public let missing: Bool
    public let yAdvance: Float64

    public init(fontId: Int64, glyphId: Int64, codePoint: Int64, cluster: Int64, xAdvance: Float64,
        xOffset!: Float64 = 0.0, yOffset!: Float64 = 0.0, missing!: Bool = false, yAdvance!: Float64 = 0.0) {
        this.fontId = fontId
        this.glyphId = glyphId
        this.codePoint = codePoint
        this.cluster = cluster
        this.xAdvance = xAdvance
        this.xOffset = xOffset
        this.yOffset = yOffset
        this.missing = missing
        this.yAdvance = yAdvance
    }

    public func withCluster(cluster: Int64): ShapedGlyph {
        ShapedGlyph(this.fontId, this.glyphId, this.codePoint, cluster, this.xAdvance,
            xOffset: this.xOffset, yOffset: this.yOffset, missing: this.missing, yAdvance: this.yAdvance)
    }
}

public class ShapedText {
    public let glyphs: Array<ShapedGlyph>
    public let width: Float64
    public let ascent: Float64
    public let descent: Float64
    public let missingCount: Int64

    public init(glyphs: Array<ShapedGlyph>, width: Float64, ascent: Float64, descent: Float64,
        missingCount: Int64) {
        this.glyphs = glyphs
        this.width = width
        this.ascent = ascent
        this.descent = descent
        this.missingCount = missingCount
    }
}

/** 可替换整形器接口；默认实现为 `BasicShaper`，复杂整形（阶段 5.4）实现同一接口。 */
public interface TextShaper {
    func shape(text: String, style: TextStyle, registry: FontRegistry): ShapedText
}

/** 基础水平整形：逐码点映射、同字体 `kern` 字距、字距与字母间距、放置标记。 */
public class BasicShaper <: TextShaper {
    public init() {}

    public func shape(text: String, style: TextStyle, registry: FontRegistry): ShapedText {
        let chain = registry.resolveChain(style.family, weight: style.weight, slant: style.slant)
        if (chain.size == 0) {
            throw FontException(InvalidArgument, "未登记字体族：${style.family}")
        }
        let vertical = match (style.writingMode) {
            case Vertical => true
            case Horizontal => false
        }
        let runes = text.toRuneArray()
        let n = runes.size
        let chosen = Array<FontFace>(n, repeat: chain[0])
        let gids = Array<Int64>(n, repeat: 0)
        let missingFlags = Array<Bool>(n, repeat: false)
        for (i in 0..n) {
            let cp = Int64(UInt32(runes[i]))
            var found = false
            for (f in chain) {
                match (f.font.glyphIndex(cp)) {
                    case Some(g) =>
                        chosen[i] = f
                        gids[i] = g
                        found = true
                        break
                    case None => ()
                }
            }
            if (!found) {
                chosen[i] = chain[0]
                gids[i] = 0
                missingFlags[i] = true
            }
        }
        let resolved = Array<ResolvedGsub>(chain.size, { k =>
            chain[k].font.resolvedGsub(style.scriptTag, style.languageTag, vertical) })
        // GSUB type 1 单替换（按所选脚本/语言系统/书写模式）
        for (i in 0..n) {
            if (!missingFlags[i]) {
                gids[i] = resolvedForFace(chosen[i], chain, resolved).singleSub(gids[i])
            }
        }
        let advs = Array<Float64>(n, repeat: 0.0)
        for (i in 0..n) {
            let scale = style.fontSizePx / Float64(chosen[i].font.unitsPerEm())
            advs[i] = chosen[i].font.advanceWidth(gids[i]) * scale + style.letterSpacing
        }
        let xOffs = Array<Float64>(n, repeat: 0.0)
        let yOffs = Array<Float64>(n, repeat: 0.0)
        // 成对定位：优先 GPOS kern/vkrn，无匹配回退 kern 表
        for (i in 1..n) {
            if (missingFlags[i - 1] || missingFlags[i] || chosen[i - 1].id != chosen[i].id) { continue }
            let scale = style.fontSizePx / Float64(chosen[i].font.unitsPerEm())
            match (chosen[i].font.gposAdjust(gids[i - 1], gids[i], script: style.scriptTag,
                langSys: style.languageTag)) {
                case Some(adj) =>
                    xOffs[i - 1] += adj.xPlacement * scale
                    yOffs[i - 1] += adj.yPlacement * scale
                    advs[i - 1] += adj.xAdvance * scale
                    xOffs[i] += adj.xPlacement2 * scale
                    yOffs[i] += adj.yPlacement2 * scale
                    advs[i] += adj.xAdvance2 * scale
                case None =>
                    advs[i - 1] += chosen[i].font.kern(gids[i - 1], gids[i]) * scale
            }
        }
        let glyphs = ArrayList<ShapedGlyph>()
        var width = 0.0
        var missing = 0
        var i = 0
        while (i < n) {
            let cp = Int64(UInt32(runes[i]))
            var ligGlyph: Option<Int64> = None
            var ligCount: Int64 = 1
            let maxFollowing = min(n - i - 1, resolvedForFace(chosen[i], chain, resolved).maxComponents)
            var tryCount = maxFollowing
            while (tryCount >= 1) {
                var ok = true
                let comps = Array<Int64>(tryCount, repeat: 0)
                for (j in 0..tryCount) {
                    if (missingFlags[i + 1 + j] || chosen[i + 1 + j].id != chosen[i].id) {
                        ok = false
                        break
                    }
                    comps[j] = gids[i + 1 + j]
                }
                if (ok) {
                    match (resolvedForFace(chosen[i], chain, resolved).ligature(gids[i], comps)) {
                        case Some(lg) =>
                            ligGlyph = Some(lg)
                            ligCount = tryCount + 1
                            break
                        case None => ()
                    }
                }
                tryCount -= 1
            }
            match (ligGlyph) {
                case Some(lg) where !missingFlags[i] && ligCount > 1 =>
                    let scale = style.fontSizePx / Float64(chosen[i].font.unitsPerEm())
                    let adv = chosen[i].font.advanceWidth(lg) * scale + style.letterSpacing
                    let yadv = chosen[i].font.verticalAdvance(lg)
                    let ypx = if (yadv > 0.0) { yadv * scale } else { style.fontSizePx }
                    glyphs.add(ShapedGlyph(chosen[i].id, lg, cp, Int64(i), adv, missing: false, yAdvance: ypx))
                    width += adv
                    i += ligCount
                case _ =>
                    let yadv = chosen[i].font.verticalAdvance(gids[i])
                    let scaleY = style.fontSizePx / Float64(chosen[i].font.unitsPerEm())
                    let ypx = if (yadv > 0.0) { yadv * scaleY } else { style.fontSizePx }
                    glyphs.add(ShapedGlyph(chosen[i].id, gids[i], cp, Int64(i), advs[i], xOffset: xOffs[i],
                        yOffset: yOffs[i], missing: missingFlags[i], yAdvance: ypx))
                    width += advs[i]
                    if (missingFlags[i]) { missing += 1 }
                    i += 1
            }
        }
        let metrics = chain[0].font.metrics()
        let primaryScale = style.fontSizePx / Float64(metrics.unitsPerEm)
        ShapedText(glyphs.toArray(), width, metrics.ascent * primaryScale, metrics.descent * primaryScale, missing)
    }
}

func resolvedForFace(face: FontFace, chain: Array<FontFace>, resolved: Array<ResolvedGsub>): ResolvedGsub {
    for (k in 0..chain.size) {
        if (chain[k].id == face.id) { return resolved[k] }
    }
    resolved[0]
}
