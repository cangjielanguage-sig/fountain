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
package fountain::f_font.glyph

import std.math.*
import std.collection.ArrayList
import fountain::f_gfx.base.{Bitmap, quantize}
import fountain::f_gfx.geom.{Color, Rect}
import fountain::f_gfx.raster.{ContentCache, TextRun, TextGlyph}
import fountain::f_font.ttf.*
import fountain::f_font.font.*
import fountain::f_font.layout.*

/** 把像素字号量化为 1/4 像素步长；非正字号抛 `InvalidArgument`。 */
public func quantizeSizePx(sizePx: Float64): Int64 {
    if (sizePx <= 0.0) {
        throw FontException(InvalidArgument, "字号必须为正：${sizePx}")
    }
    let q = Int64(round(sizePx * 4.0))
    if (q <= 0) {
        throw FontException(InvalidArgument, "字号过小：${sizePx}")
    }
    q
}

/** 字形位图缓存：复用 `f_gfx.raster.ContentCache` 的字节上限与淘汰语义。 */
public class GlyphCache {
    let cache: ContentCache
    public let maxBytes: Int64
    public var rasterizedCount: Int64 = 0

    public init(maxBytes!: Int64 = 8 * 1024 * 1024) {
        this.maxBytes = if (maxBytes < 1) { 1 } else { maxBytes }
        this.cache = ContentCache(maxBytes: this.maxBytes)
    }

    public func key(fontId: Int64, glyphId: Int64, sizeQ: Int64): String {
        "${fontId}:${glyphId}:${sizeQ}"
    }

    public func lookup(key: String): Option<Bitmap> {
        this.cache.get(key)
    }

    public func store(key: String, bitmap: Bitmap): Unit {
        this.cache.put(key, bitmap)
    }

    public func hits(): Int64 { this.cache.hits }
    public func misses(): Int64 { this.cache.misses }
    public func usedBytes(): Int64 { this.cache.usedBytes }
    public func size(): Int64 { this.cache.size() }

    public func clear(): Unit {
        this.cache.clear()
    }
}

class Edge {
    let x0: Float64
    let y0: Float64
    let x1: Float64
    let y1: Float64
    init(x0: Float64, y0: Float64, x1: Float64, y1: Float64) {
        this.x0 = x0
        this.y0 = y0
        this.x1 = x1
        this.y1 = y1
    }
}

class Crossing {
    let x: Float64
    let dir: Int64
    init(x: Float64, dir: Int64) {
        this.x = x
        this.dir = dir
    }
}

class OutlinePoint2 {
    let x: Float64
    let y: Float64
    let onCurve: Bool
    init(x: Float64, y: Float64, onCurve: Bool) {
        this.x = x
        this.y = y
        this.onCurve = onCurve
    }
}

/** 解析覆盖率抗锯齿栅格化：轮廓 → 像素空间 → 二次曲线扁平化 → 扫描线非零环绕覆盖率。 */
public class GlyphRasterizer {
    public let limits: FontLimits

    public init(limits!: FontLimits = FONT_DEFAULT_LIMITS) {
        this.limits = limits
    }

    public func rasterize(font: TrueTypeFont, glyphId: Int64, sizePx: Float64): Option<Bitmap> {
        let sizeQ = quantizeSizePx(sizePx)
        let effSize = Float64(sizeQ) / 4.0
        let outlineOpt = font.glyphOutline(glyphId)
        let outline = match (outlineOpt) {
            case Some(o) => o
            case None => return None
        }
        if (outline.isEmpty()) {
            return None
        }
        let scale = effSize / Float64(font.unitsPerEm())
        let edges = flattenOutline(outline, scale)
        if (edges.size == 0) {
            return None
        }
        // 计算像素空间包围盒
        var minX = Float64.Max
        var minY = Float64.Max
        var maxX = Float64.Min
        var maxY = Float64.Min
        for (e in edges) {
            if (e.x0 < minX) { minX = e.x0 }
            if (e.x0 > maxX) { maxX = e.x0 }
            if (e.y0 < minY) { minY = e.y0 }
            if (e.y0 > maxY) { maxY = e.y0 }
            if (e.x1 < minX) { minX = e.x1 }
            if (e.x1 > maxX) { maxX = e.x1 }
            if (e.y1 < minY) { minY = e.y1 }
            if (e.y1 > maxY) { maxY = e.y1 }
        }
        let originX = Int64(floor(minX))
        let originY = Int64(floor(minY))
        var width = Int64(ceil(maxX)) - originX
        var height = Int64(ceil(maxY)) - originY
        if (width <= 0) { width = 1 }
        if (height <= 0) { height = 1 }
        let MAX_GLYPH_PIXELS = 4 * 1024 * 1024
        if (width > 8192 || height > 8192 || width > MAX_GLYPH_PIXELS / height) {
            throw FontException(SizeLimit, "字形位图尺寸超过上限：${width}x${height}")
        }
        let bmp = Bitmap(width, height)
        let coverage = Array<Float64>(width, repeat: 0.0)
        // 纵向子扫描线超采样：每像素行取 SUB 条采样线求平均，避免细横画（<1px，落在两行采样线之间）整段丢失
        let SUB: Int64 = 8
        let invSub = 1.0 / Float64(SUB)
        for (ry in 0..height) {
            for (p in 0..width) { coverage[p] = 0.0 }
            let bandTop = Float64(originY + ry)
            let bandBottom = bandTop + 1.0
            // 先筛出与本行带相交的边，再对各子采样线求交点
            let rowEdges = ArrayList<Edge>()
            for (e in edges) {
                let lo = minF(e.y0, e.y1)
                let hi = maxF(e.y0, e.y1)
                if (lo < bandBottom && hi > bandTop) { rowEdges.add(e) }
            }
            if (rowEdges.size == 0) { continue }
            for (sy in 0..SUB) {
                let cy = bandTop + (Float64(sy) + 0.5) * invSub
                let crossings = ArrayList<Crossing>()
                for (e in rowEdges) {
                    // 半开区间避免共享顶点重复计数
                    if (e.y0 <= cy && cy < e.y1) {
                        let x = e.x0 + (cy - e.y0) * (e.x1 - e.x0) / (e.y1 - e.y0)
                        crossings.add(Crossing(x - Float64(originX), 1))
                    } else if (e.y1 <= cy && cy < e.y0) {
                        let x = e.x0 + (cy - e.y0) * (e.x1 - e.x0) / (e.y1 - e.y0)
                        crossings.add(Crossing(x - Float64(originX), -1))
                    }
                }
                if (crossings.size == 0) { continue }
                // 按 x 升序插入排序
                for (i in 1..crossings.size) {
                    var j = i
                    while (j > 0 && crossings[j - 1].x > crossings[j].x) {
                        let tmp = crossings[j - 1]
                        crossings[j - 1] = crossings[j]
                        crossings[j] = tmp
                        j -= 1
                    }
                }
                var winding = 0
                var ci = 0
                while (ci + 1 < crossings.size) {
                    winding += crossings[ci].dir
                    if (winding != 0) {
                        let xa = crossings[ci].x
                        let xb = crossings[ci + 1].x
                        if (xb > xa) {
                            var p = Int64(floor(xa))
                            if (p < 0) { p = 0 }
                            let endP = minInt(width, Int64(ceil(xb)))
                            while (p < endP) {
                                let lo = maxF(xa, Float64(p))
                                let hi = minF(xb, Float64(p + 1))
                                if (hi > lo) {
                                    coverage[p] += hi - lo
                                }
                                p += 1
                            }
                        }
                    }
                    ci += 1
                }
            }
            let rowBase = ry * width * 4
            for (p in 0..width) {
                let c = coverage[p] * invSub
                if (c <= 0.0) { continue }
                let alpha = quantize(if (c > 1.0) { 1.0 } else { c })
                if (alpha == 0) { continue }
                let idx = rowBase + p * 4
                bmp.pixels[idx] = 255
                bmp.pixels[idx + 1] = 255
                bmp.pixels[idx + 2] = 255
                bmp.pixels[idx + 3] = alpha
            }
        }
        Some(bmp)
    }
}

/** 轮廓栅格化原点与扁平化（供 `TextRunBuilder` 与覆盖层对齐）。 */
func flattenOutline(outline: GlyphOutline, scale: Float64): ArrayList<Edge> {
    let edges = ArrayList<Edge>()
    for (contour in outline.contours) {
        let n = contour.size
        if (n == 0) { continue }
        // 转换为像素坐标（y 向下）：px = x*scale, py = -y*scale
        let pts = ArrayList<OutlinePoint2>()
        for (p in contour) {
            pts.add(OutlinePoint2(p.x * scale, -p.y * scale, p.onCurve))
        }
        if (!pts[0].onCurve) {
            let last = pts[n - 1]
            let first = pts[0]
            let vx = (last.x + first.x) * 0.5
            let vy = (last.y + first.y) * 0.5
            let shifted = ArrayList<OutlinePoint2>()
            shifted.add(OutlinePoint2(vx, vy, true))
            for (p in pts) { shifted.add(p) }
            flattenContour(shifted, edges)
        } else {
            flattenContour(pts, edges)
        }
    }
    edges
}

func flattenContour(pts: ArrayList<OutlinePoint2>, edges: ArrayList<Edge>): Unit {
    let n = pts.size
    if (n < 2) { return }
    var cur = pts[0]
    var i = 1
    var guard = 0
    let maxSteps = n * 2 + 4
    while (i <= n && guard < maxSteps) {
        guard += 1
        let p = if (i == n) { pts[0] } else { pts[i] }
        if (p.onCurve) {
            addLineEdge(edges, cur.x, cur.y, p.x, p.y)
            cur = p
            i += 1
        } else {
            let next = if (i + 1 >= n) { pts[0] } else { pts[i + 1] }
            if (next.onCurve) {
                flattenQuad(edges, cur.x, cur.y, p.x, p.y, next.x, next.y, 0)
                cur = next
                i += 2
            } else {
                let mx = (p.x + next.x) * 0.5
                let my = (p.y + next.y) * 0.5
                flattenQuad(edges, cur.x, cur.y, p.x, p.y, mx, my, 0)
                cur = OutlinePoint2(mx, my, true)
                i += 1
            }
        }
    }
}

func addLineEdge(edges: ArrayList<Edge>, x0: Float64, y0: Float64, x1: Float64, y1: Float64): Unit {
    if (absF(y1 - y0) < 1e-9 && absF(x1 - x0) < 1e-9) {
        return
    }
    edges.add(Edge(x0, y0, x1, y1))
}

func flattenQuad(edges: ArrayList<Edge>, x0: Float64, y0: Float64, cx: Float64, cy: Float64,
    x1: Float64, y1: Float64, depth: Int64): Unit {
    let dx = x1 - x0
    let dy = y1 - y0
    let cross = absF(dx * (cy - y0) - dy * (cx - x0))
    let len = sqrt(dx * dx + dy * dy)
    var flat = true
    if (len > 1e-9) {
        flat = cross / len <= 0.2
    } else {
        let d1 = sqrt((cx - x0) * (cx - x0) + (cy - y0) * (cy - y0))
        let d2 = sqrt((x1 - cx) * (x1 - cx) + (y1 - cy) * (y1 - cy))
        flat = maxF(d1, d2) <= 0.2
    }
    if (flat || depth >= 12) {
        addLineEdge(edges, x0, y0, x1, y1)
        return
    }
    let m01x = (x0 + cx) * 0.5
    let m01y = (y0 + cy) * 0.5
    let m12x = (cx + x1) * 0.5
    let m12y = (cy + y1) * 0.5
    let mx = (m01x + m12x) * 0.5
    let my = (m01y + m12y) * 0.5
    flattenQuad(edges, x0, y0, m01x, m01y, mx, my, depth + 1)
    flattenQuad(edges, mx, my, m12x, m12y, x1, y1, depth + 1)
}

/** 把段落布局组装为 `f_gfx` 文本行（每行一个 `TextRun`）。 */
public class TextRunBuilder {
    let registry: FontRegistry
    let cache: GlyphCache
    let rasterizer: GlyphRasterizer

    public init(registry: FontRegistry, cache!: GlyphCache = GlyphCache(), rasterizer!: GlyphRasterizer = GlyphRasterizer()) {
        this.registry = registry
        this.cache = cache
        this.rasterizer = rasterizer
    }

    public func build(layout: ParagraphLayout, originX: Float64, originY: Float64, color: Color): Array<TextRun> {
        if (layout.writingMode.toString() == "Vertical") {
            return this.buildVertical(layout, originX, originY, color)
        }
        let sizeQ = quantizeSizePx(layout.fontSizePx)
        let effSize = Float64(sizeQ) / 4.0
        let runs = ArrayList<TextRun>()
        for (line in layout.lines) {
            let glyphs = ArrayList<TextGlyph>()
            var penX = 0.0
            for (g in line.glyphs) {
                match (this.registry.face(g.fontId)) {
                    case Some(face) =>
                        let scale = effSize / Float64(face.font.unitsPerEm())
                        var bitmapOpt: Option<Bitmap> = None
                        var bx = 0.0
                        var by = 0.0
                        if (!g.missing) {
                            match (face.font.glyphOutline(g.glyphId)) {
                                case Some(outline) =>
                                    if (!outline.isEmpty()) {
                                        bitmapOpt = this.rasterizeCached(face.id, face.font, g.glyphId, sizeQ)
                                        match (outline.bounds) {
                                            case Some(b) =>
                                                bx = floor(b.x * scale)
                                                by = floor(-(b.y + b.height) * scale)
                                            case None => ()
                                        }
                                    }
                                case None => ()
                            }
                        }
                        let gx = round(originX + penX) + bx
                        let gy = round(originY + line.baselineY) + by
                        glyphs.add(TextGlyph(bitmap: bitmapOpt, x: gx, y: gy, advance: g.xAdvance))
                    case None => ()
                }
                penX += g.xAdvance
            }
            runs.add(TextRun(glyphs.toArray(), color: color))
        }
        runs.toArray()
    }

    func buildVertical(layout: ParagraphLayout, originX: Float64, originY: Float64, color: Color): Array<TextRun> {
        let sizeQ = quantizeSizePx(layout.fontSizePx)
        let effSize = Float64(sizeQ) / 4.0
        let runs = ArrayList<TextRun>()
        let colCount = layout.lines.size
        for (ci in 0..layout.lines.size) {
            let line = layout.lines[ci]
            let glyphs = ArrayList<TextGlyph>()
            let colX = originX + Float64(colCount - 1 - ci) * layout.lineHeightPx
            var penY = 0.0
            for (g in line.glyphs) {
                let adv = if (g.yAdvance > 0.0) { g.yAdvance } else { layout.fontSizePx }
                match (this.registry.face(g.fontId)) {
                    case Some(face) =>
                        let scale = effSize / Float64(face.font.unitsPerEm())
                        var bitmapOpt: Option<Bitmap> = None
                        var bx = 0.0
                        var by = 0.0
                        if (!g.missing) {
                            match (face.font.glyphOutline(g.glyphId)) {
                                case Some(outline) =>
                                    if (!outline.isEmpty()) {
                                        let base = this.rasterizeCached(face.id, face.font, g.glyphId, sizeQ)
                                        if (isVerticalRotateCp(g.codePoint)) {
                                            match (base) {
                                                case Some(bm) =>
                                                    let rot = rotateBitmap90(bm)
                                                    bitmapOpt = Some(rot)
                                                    bx = floor((adv - Float64(rot.width)) / 2.0)
                                                    by = floor((layout.lineHeightPx - Float64(rot.height)) / 2.0)
                                                case None => ()
                                            }
                                        } else {
                                            bitmapOpt = base
                                            match (outline.bounds) {
                                                case Some(b) =>
                                                    bx = floor(b.x * scale)
                                                    by = floor(-(b.y + b.height) * scale)
                                                case None => ()
                                            }
                                        }
                                    }
                                case None => ()
                            }
                        }
                        let gx = round(colX) + bx
                        let gy = round(originY + penY + layout.ascent) + by
                        glyphs.add(TextGlyph(bitmap: bitmapOpt, x: gx, y: gy, advance: g.xAdvance))
                    case None => ()
                }
                penY += adv
            }
            runs.add(TextRun(glyphs.toArray(), color: color))
        }
        runs.toArray()
    }

    func rasterizeCached(fontId: Int64, font: TrueTypeFont, glyphId: Int64, sizeQ: Int64): Option<Bitmap> {
        let key = this.cache.key(fontId, glyphId, sizeQ)
        match (this.cache.lookup(key)) {
            case Some(b) => return Some(b)
            case None => ()
        }
        let rendered = this.rasterizer.rasterize(font, glyphId, Float64(sizeQ) / 4.0)
        match (rendered) {
            case Some(b) =>
                this.cache.store(key, b)
                this.cache.rasterizedCount += 1
                Some(b)
            case None => None
        }
    }
}

func minF(a: Float64, b: Float64): Float64 { if (a < b) { a } else { b } }
func maxF(a: Float64, b: Float64): Float64 { if (a > b) { a } else { b } }
func absF(v: Float64): Float64 { if (v < 0.0) { -v } else { v } }
func minInt(a: Int64, b: Int64): Int64 { if (a < b) { a } else { b } }

func isVerticalRotateCp(cp: Int64): Bool {
    let cjk = (cp >= 0x2E80 && cp <= 0x9FFF) || (cp >= 0x3000 && cp <= 0x30FF) ||
        (cp >= 0x3100 && cp <= 0x312F) || (cp >= 0xAC00 && cp <= 0xD7AF) ||
        (cp >= 0xFF00 && cp <= 0xFFEF) || (cp >= 0xF900 && cp <= 0xFAFF)
    !cjk
}

func rotateBitmap90(src: Bitmap): Bitmap {
    let outW = src.height
    let outH = src.width
    let dst = Bitmap(outW, outH)
    for (y in 0..src.height) {
        for (x in 0..src.width) {
            // 顺时针 90°: (x,y) -> (height-1-y, x)
            dst.setPixel(src.height - 1 - y, x, src.pixel(x, y))
        }
    }
    dst
}
