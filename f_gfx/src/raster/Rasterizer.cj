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
package fountain::f_gfx.raster

import std.math.*
import std.time.*
import std.collection.ArrayList
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*
import fountain::f_gfx.shapes.*

public class RenderStats {
    public var commands: Int64 = 0
    public var pixelsDrawn: Int64 = 0
    public var dirtyArea: Int64 = 0
    public var fillNs: Int64 = 0
    public var strokeNs: Int64 = 0
    public var shadowNs: Int64 = 0
    public var compositeNs: Int64 = 0
    public var glassNs: Int64 = 0
    public var tessellationNs: Int64 = 0
    public var cacheHits: Int64 = 0
    public var cacheMisses: Int64 = 0
    public var glassCacheHits: Int64 = 0
    public var glassCacheMisses: Int64 = 0
    public var offscreenPeakBytes: Int64 = 0
    public var degraded: Bool = false
    public var glassDegraded: Bool = false
    public var skippedGlyphs: Int64 = 0
    public var degradedReasons: ArrayList<String> = ArrayList<String>()

    public init() {}

    public func markDegraded(reason: String): Unit {
        this.degraded = true
        this.degradedReasons.add(reason)
    }

    public func markGlassDegraded(reason: String): Unit {
        this.degraded = true
        this.glassDegraded = true
        this.degradedReasons.add(reason)
    }
}

public interface Painter {
    func render(scene: DrawScene, target: Bitmap): RenderStats
    func renderDirty(scene: DrawScene, target: Bitmap, dirty: Rect): RenderStats
}

class ClipEntry {
    let rect: Option<Rect>
    let mask: Option<Array<Float64>>
    init(rect!: Option<Rect> = None, mask!: Option<Array<Float64>> = None) {
        this.rect = rect
        this.mask = mask
    }
}

class LayerFrame {
    let parent: Bitmap
    let bitmap: Bitmap
    let opacity: Float64
    init(parent: Bitmap, bitmap: Bitmap, opacity: Float64) {
        this.parent = parent
        this.bitmap = bitmap
        this.opacity = opacity
    }
}

class RenderSession {
    let origin: MonoTime = MonoTime.now()
    var target: Bitmap
    let stats: RenderStats
    let limits: GfxLimits
    let cache: ContentCache
    let glassCache: ContentCache
    let clips: ArrayList<ClipEntry>
    let layers: ArrayList<LayerFrame>
    let dirty: Rect
    let enabled: Bool
    var glassDepth: Int64

    init(target: Bitmap, stats: RenderStats, limits: GfxLimits, cache: ContentCache, glassCache: ContentCache,
        dirty: Rect, enabled!: Bool = true, glassDepth!: Int64 = 0) {
        this.target = target
        this.stats = stats
        this.limits = limits
        this.cache = cache
        this.glassCache = glassCache
        this.clips = ArrayList<ClipEntry>()
        this.layers = ArrayList<LayerFrame>()
        this.dirty = dirty
        this.enabled = enabled
        this.glassDepth = glassDepth
    }

    func nowNs(): Int64 {
        if (!this.enabled) { return 0 }
        (MonoTime.now() - this.origin).toNanoseconds()
    }

    func clipBounds(): Rect {
        var r = Rect(0.0, 0.0, Float64(this.target.width), Float64(this.target.height))
        let d = this.dirty.normalized()
        match (r.intersect(d)) {
            case Some(x) => r = x
            case None => return Rect(0.0, 0.0, 0.0, 0.0)
        }
        for (c in this.clips) {
            match (c.rect) {
                case Some(cr) =>
                    match (r.intersect(cr)) {
                        case Some(x) => r = x
                        case None => return Rect(0.0, 0.0, 0.0, 0.0)
                    }
                case None => ()
            }
        }
        r
    }

    func insideClip(x: Int64, y: Int64): Bool {
        if (x < 0 || y < 0 || x >= this.target.width || y >= this.target.height) {
            return false
        }
        for (c in this.clips) {
            match (c.rect) {
                case Some(r) =>
                    if (Float64(x) + 0.5 < r.x || Float64(x) + 0.5 > r.x + r.width ||
                        Float64(y) + 0.5 < r.y || Float64(y) + 0.5 > r.y + r.height) {
                        return false
                    }
                case None => ()
            }
            match (c.mask) {
                case Some(m) =>
                    if (m[y * this.target.width + x] <= 0.0) { return false }
                case None => ()
            }
        }
        true
    }

    func clipAlpha(x: Int64, y: Int64): Float64 {
        var a = 1.0
        for (c in this.clips) {
            match (c.mask) {
                case Some(m) =>
                    let v = m[y * this.target.width + x]
                    if (v < a) { a = v }
                case None => ()
            }
        }
        a
    }
}

public class CpuRasterizer <: Painter {
    public let limits: GfxLimits
    public let cache: ContentCache
    public let glassCache: ContentCache
    public var diagnosticsEnabled: Bool = true

    public init(limits!: GfxLimits = GFX_DEFAULT_LIMITS, cache!: ContentCache = ContentCache(), glassCache!: ContentCache = ContentCache()) {
        this.limits = limits
        this.cache = cache
        this.glassCache = glassCache
    }

    public func render(scene: DrawScene, target: Bitmap): RenderStats {
        let dirty = Rect(0.0, 0.0, Float64(target.width), Float64(target.height))
        this.renderDirty(scene, target, dirty)
    }

    public func renderDirty(scene: DrawScene, target: Bitmap, dirty: Rect): RenderStats {
        let stats = RenderStats()
        let session = RenderSession(target, stats, this.limits, this.cache, this.glassCache, dirty, enabled: this.diagnosticsEnabled)
        let clip = session.clipBounds()
        if (clip.isEmpty()) {
            return stats
        }
        let start = session.nowNs()
        for (cmd in scene.commands) {
            stats.commands += 1
            this.drawCommand(cmd, session)
        }
        // 保证至少统计一次渲染耗时；各阶段耗时由具体路径累加
        let _ = session.nowNs() - start
        stats.dirtyArea = Int64(clip.width * clip.height)
        stats
    }

    func drawCommand(cmd: DrawCommand, s: RenderSession): Unit {
        match (cmd.kind) {
            case FillPath =>
                if (s.enabled) { s.stats.fillNs += this.timeFill(cmd, s) } else { this.fillPath(cmd, s) }
            case StrokePath =>
                if (s.enabled) { s.stats.strokeNs += this.timeStroke(cmd, s) } else { this.strokePath(cmd, s) }
            case FillRect =>
                if (s.enabled) { s.stats.fillNs += this.timeFill(cmd, s) } else { this.fillRect(cmd, s) }
            case FillRoundedRect =>
                if (s.enabled) { s.stats.fillNs += this.timeFill(cmd, s) } else { this.fillRoundedRect(cmd, s) }
            case DrawImage =>
                this.drawImage(cmd, s)
            case DrawTextRun =>
                this.drawText(cmd, s)
            case PushClipRect =>
                match (cmd.clipRect) {
                    case Some(r) => s.clips.add(ClipEntry(rect: Some(r)))
                    case None => match (cmd.rect) {
                        case Some(r) => s.clips.add(ClipEntry(rect: Some(r)))
                        case None => ()
                    }
                }
            case PushClipPath =>
                match (cmd.clipPath) {
                    case Some(p) =>
                        let mask = rasterizePathCoverage(p, s.target.width, s.target.height)
                        s.clips.add(ClipEntry(mask: Some(mask)))
                    case None => match (cmd.path) {
                        case Some(p) =>
                            let mask = rasterizePathCoverage(p, s.target.width, s.target.height)
                            s.clips.add(ClipEntry(mask: Some(mask)))
                        case None => ()
                    }
                }
            case PopClip =>
                if (s.clips.size > 0) {
                    s.clips.remove(at: s.clips.size - 1)
                }
            case PushLayer =>
                this.pushLayer(cmd.opacity, s)
            case PopLayer =>
                this.popLayer(s)
            case DrawShadow =>
                if (s.enabled) { s.stats.shadowNs += this.timeShadow(cmd, s) } else { this.drawShadow(cmd, s) }
            case DrawEffectGroup =>
                if (s.enabled) { s.stats.compositeNs += this.timeEffectGroup(cmd, s) } else { this.effectGroup(cmd, s) }
            case DrawGlass =>
                if (s.enabled) { s.stats.glassNs += this.timeGlass(cmd, s) } else { this.drawGlass(cmd, s) }
            case TransformGroup =>
                if (s.enabled) { s.stats.compositeNs += this.timeTransformGroup(cmd, s) } else { this.transformGroup(cmd, s) }
        }
    }

    func timeFill(cmd: DrawCommand, s: RenderSession): Int64 {
        let t0 = s.nowNs()
        match (cmd.kind) {
            case FillPath => this.fillPath(cmd, s)
            case FillRoundedRect => this.fillRoundedRect(cmd, s)
            case _ => this.fillRect(cmd, s)
        }
        s.nowNs() - t0
    }

    func timeStroke(cmd: DrawCommand, s: RenderSession): Int64 {
        let t0 = s.nowNs()
        this.strokePath(cmd, s)
        s.nowNs() - t0
    }

    func timeShadow(cmd: DrawCommand, s: RenderSession): Int64 {
        let t0 = s.nowNs()
        this.drawShadow(cmd, s)
        s.nowNs() - t0
    }

    func timeEffectGroup(cmd: DrawCommand, s: RenderSession): Int64 {
        let t0 = s.nowNs()
        this.effectGroup(cmd, s)
        s.nowNs() - t0
    }

    func timeGlass(cmd: DrawCommand, s: RenderSession): Int64 {
        let t0 = s.nowNs()
        this.drawGlass(cmd, s)
        s.nowNs() - t0
    }

    func timeTransformGroup(cmd: DrawCommand, s: RenderSession): Int64 {
        let t0 = s.nowNs()
        this.transformGroup(cmd, s)
        s.nowNs() - t0
    }

    /** 仿射变换组：子命令绘制到局部离屏位图，再以逆变换双线性采样合成到目标。 */
    func transformGroup(cmd: DrawCommand, s: RenderSession): Unit {
        let spec = match (cmd.groupTransform) {
            case Some(g) => g
            case None => return
        }
        let r = spec.rect.normalized()
        let w = Int64(ceil(r.width))
        let h = Int64(ceil(r.height))
        if (w <= 0 || h <= 0) { return }
        let bytes = w * h * 4
        s.stats.offscreenPeakBytes = maxInt(s.stats.offscreenPeakBytes, bytes)
        if (bytes > s.limits.maxOffscreenBytes) {
            s.stats.markDegraded("transform_group_offscreen_limit")
        }
        let inv = match (spec.transform.inverse()) {
            case Some(m) => m
            case None => return
        }
        let temp = Bitmap(w, h)
        let subDirty = Rect(0.0, 0.0, Float64(w), Float64(h))
        let sub = RenderSession(temp, s.stats, s.limits, s.cache, s.glassCache, subDirty,
            enabled: s.enabled, glassDepth: s.glassDepth + 1)
        for (child in spec.children) {
            this.drawCommand(child, sub)
        }
        let bb = spec.transform.apply(Rect(0.0, 0.0, Float64(w), Float64(h)))
        let clip = s.clipBounds()
        let cb = match (bb.intersect(clip)) {
            case Some(x) => x
            case None => return
        }
        let x0 = maxInt(0, Int64(floor(cb.x)))
        let x1 = minInt(s.target.width, Int64(ceil(cb.x + cb.width)))
        let y0 = maxInt(0, Int64(floor(cb.y)))
        let y1 = minInt(s.target.height, Int64(ceil(cb.y + cb.height)))
        for (y in y0..y1) {
            for (x in x0..x1) {
                let p = inv.apply(Point2(Float64(x) + 0.5, Float64(y) + 0.5))
                let lx = p.x - r.x
                let ly = p.y - r.y
                if (lx < -0.5 || ly < -0.5 || lx > Float64(w) - 0.5 || ly > Float64(h) - 0.5) {
                    continue
                }
                let fx = lx - 0.5
                let fy = ly - 0.5
                let ix = Int64(floor(fx))
                let iy = Int64(floor(fy))
                let tx = fx - Float64(ix)
                let ty = fy - Float64(iy)
                var sr = 0.0
                var sg = 0.0
                var sb = 0.0
                var sa = 0.0
                for (dy in 0..2) {
                    for (dx in 0..2) {
                        let px = ix + dx
                        let py = iy + dy
                        if (px >= 0 && py >= 0 && px < w && py < h) {
                            let idx = (py * w + px) * 4
                            let wx = if (dx == 0) { 1.0 - tx } else { tx }
                            let wy = if (dy == 0) { 1.0 - ty } else { ty }
                            let wgt = wx * wy
                            let a = Float64(temp.pixels[idx + 3]) / 255.0
                            sr += Float64(temp.pixels[idx]) / 255.0 * a * wgt
                            sg += Float64(temp.pixels[idx + 1]) / 255.0 * a * wgt
                            sb += Float64(temp.pixels[idx + 2]) / 255.0 * a * wgt
                            sa += a * wgt
                        }
                    }
                }
                if (sa <= 0.0001) { continue }
                let col = Color(sr / sa, sg / sa, sb / sa, alpha: sa * spec.opacity)
                this.writePixel(s, x, y, col, 1.0)
            }
        }
    }

    func writePixel(s: RenderSession, x: Int64, y: Int64, color: Color, coverage: Float64): Unit {
        if (coverage <= 0.0 || color.alpha <= 0.0) { return }
        if (!s.insideClip(x, y)) { return }
        let clipA = s.clipAlpha(x, y)
        let alpha = color.alpha * coverage * clipA
        if (alpha <= 0.0) { return }
        let t = s.target
        let idx = (y * t.width + x) * 4
        let da = Float64(t.pixels[idx + 3]) / 255.0
        let outA = alpha + da * (1.0 - alpha)
        if (outA <= 0.0) { return }
        let dr = Float64(t.pixels[idx]) / 255.0
        let dg = Float64(t.pixels[idx + 1]) / 255.0
        let db = Float64(t.pixels[idx + 2]) / 255.0
        let or = (color.red * alpha + dr * da * (1.0 - alpha)) / outA
        let og = (color.green * alpha + dg * da * (1.0 - alpha)) / outA
        let ob = (color.blue * alpha + db * da * (1.0 - alpha)) / outA
        t.pixels[idx] = quantize(or)
        t.pixels[idx + 1] = quantize(og)
        t.pixels[idx + 2] = quantize(ob)
        t.pixels[idx + 3] = quantize(outA)
        s.stats.pixelsDrawn += 1
    }

    func fillRect(cmd: DrawCommand, s: RenderSession): Unit {
        let rect = match (cmd.rect) {
            case Some(r) => r.normalized()
            case None => return
        }
        let clip = s.clipBounds()
        let cb = match (rect.intersect(clip)) {
            case Some(r) => r
            case None => return
        }
        let x0 = Int64(floor(cb.x))
        let x1 = Int64(ceil(cb.x + cb.width))
        let y0 = Int64(floor(cb.y))
        let y1 = Int64(ceil(cb.y + cb.height))
        let brush = match (cmd.brush) {
            case Some(b) => b
            case None => Brush.solid(Color.BLACK)
        }
        let isSolid = match (brush.kind) { case Solid => true; case _ => false }
        let integral = absF(rect.x - Float64(Int64(floor(rect.x)))) <= 1e-9 &&
            absF(rect.y - Float64(Int64(floor(rect.y)))) <= 1e-9 &&
            absF(rect.width - Float64(Int64(floor(rect.width)))) <= 1e-9 &&
            absF(rect.height - Float64(Int64(floor(rect.height)))) <= 1e-9
        if (isSolid && integral && cmd.opacity >= 1.0 && brush.color.alpha >= 1.0 && s.clips.size == 0 && s.layers.size == 0) {
            let r8 = quantize(brush.color.red)
            let g8 = quantize(brush.color.green)
            let b8 = quantize(brush.color.blue)
            for (y in y0..y1) {
                for (x in x0..x1) {
                    if (Float64(x) + 0.5 < cb.x || Float64(x) + 0.5 > cb.x + cb.width ||
                        Float64(y) + 0.5 < cb.y || Float64(y) + 0.5 > cb.y + cb.height) { continue }
                    let idx = (y * s.target.width + x) * 4
                    s.target.pixels[idx] = r8
                    s.target.pixels[idx + 1] = g8
                    s.target.pixels[idx + 2] = b8
                    s.target.pixels[idx + 3] = 255
                    s.stats.pixelsDrawn += 1
                }
            }
            return
        }
        for (y in y0..y1) {
            let cy = Float64(y)
            let ovY = overlap1D(cy, cy + 1.0, rect.y, rect.y + rect.height)
            if (ovY <= 0.0) { continue }
            for (x in x0..x1) {
                let cx = Float64(x)
                let ovX = overlap1D(cx, cx + 1.0, rect.x, rect.x + rect.width)
                if (ovX <= 0.0) { continue }
                let c = brush.colorAt(Point2(cx + 0.5, cy + 0.5))
                this.writePixel(s, x, y, c, ovX * ovY * cmd.opacity)
            }
        }
    }

    func fillRoundedRect(cmd: DrawCommand, s: RenderSession): Unit {
        let rect = match (cmd.rect) {
            case Some(r) => r.normalized()
            case None => return
        }
        let maxR = if (rect.width < rect.height) { rect.width / 2.0 } else { rect.height / 2.0 }
        let rad = if (cmd.radius < 0.0) { 0.0 } else if (cmd.radius > maxR) { maxR } else { cmd.radius }
        let clip = s.clipBounds()
        let cb = match (rect.intersect(clip)) {
            case Some(r) => r
            case None => return
        }
        let brush = match (cmd.brush) {
            case Some(b) => b
            case None => Brush.solid(Color.BLACK)
        }
        let x0 = maxInt(0, Int64(floor(cb.x)))
        let x1 = minInt(s.target.width, Int64(ceil(cb.x + cb.width)))
        let y0 = maxInt(0, Int64(floor(cb.y)))
        let y1 = minInt(s.target.height, Int64(ceil(cb.y + cb.height)))
        for (y in y0..y1) {
            for (x in x0..x1) {
                let cx = Float64(x) + 0.5
                let cy = Float64(y) + 0.5
                let d = roundedRectSdf(cx, cy, rect, rad)
                let cov = 0.5 - d
                if (cov > 0.0) {
                    let c = brush.colorAt(Point2(cx, cy))
                    this.writePixel(s, x, y, c, (if (cov > 1.0) { 1.0 } else { cov }) * cmd.opacity)
                }
            }
        }
    }

    func fillPath(cmd: DrawCommand, s: RenderSession): Unit {
        let p = match (cmd.path) {
            case Some(x) => x
            case None => return
        }
        this.fillPathInternal(p, cmd.brush, cmd.opacity, s, None)
    }

    func fillPathInternal(p: Path, brushOpt: Option<Brush>, opacity: Float64, s: RenderSession, targetMask: Option<Array<Float64>>): Unit {
        let subpaths = p.subpaths(tolerance: 0.35)
        if (subpaths.size == 0) { return }
        let brush = match (brushOpt) {
            case Some(b) => b
            case None => Brush.solid(Color.BLACK)
        }
        let bb = match (p.bounds()) {
            case Some(r) => r
            case None => return
        }
        let clip = s.clipBounds()
        let cb = match (bb.intersect(clip)) {
            case Some(r) => r
            case None => return
        }
        let x0 = maxInt(0, Int64(floor(cb.x)))
        let x1 = minInt(s.target.width, Int64(ceil(cb.x + cb.width)))
        let y0 = maxInt(0, Int64(floor(cb.y)))
        let y1 = minInt(s.target.height, Int64(ceil(cb.y + cb.height)))
        if (x1 <= x0 || y1 <= y0) { return }
        let width = x1 - x0
        let row = Array<Float64>(width, repeat: 0.0)
        for (y in y0..y1) {
            for (i in 0..width) { row[i] = 0.0 }
            for (sub in 0..4) {
                let sy = Float64(y) + (Float64(sub) + 0.5) / 4.0
                let events = ArrayList<(Float64, Int64)>()
                for (contour in subpaths) {
                    if (contour.size < 2) { continue }
                    for (i in 0..contour.size) {
                        let a = contour[i]
                        let b = contour[(i + 1) % contour.size]
                        if ((a.y <= sy && b.y > sy) || (b.y <= sy && a.y > sy)) {
                            let t = (sy - a.y) / (b.y - a.y)
                            let x = a.x + t * (b.x - a.x)
                            let dir: Int64 = if (b.y > a.y) { 1 } else { -1 }
                            events.add((x, dir))
                        }
                    }
                }
                if (events.size < 2) { continue }
                // 插入排序
                for (i in 1..events.size) {
                    var j = i
                    while (j > 0 && events[j - 1][0] > events[j][0]) {
                        let tmp = events[j - 1]
                        events[j - 1] = events[j]
                        events[j] = tmp
                        j -= 1
                    }
                }
                var wind = 0
                var prev = 0.0
                for (i in 0..events.size) {
                    let ev = events[i]
                    if (wind != 0 && i > 0) {
                        let sx0 = prev
                        let sx1 = ev[0]
                        if (sx1 > Float64(x0) && sx0 < Float64(x1)) {
                            let px0 = maxInt(x0, Int64(floor(sx0)))
                            let px1 = minInt(x1, Int64(ceil(sx1)))
                            for (px in px0..px1) {
                                let ov = overlap1D(Float64(px), Float64(px) + 1.0, sx0, sx1)
                                if (ov > 0.0) {
                                    row[px - x0] += ov / 4.0
                                }
                            }
                        }
                    }
                    wind += if (ev[1] > 0) { 1 } else { -1 }
                    prev = ev[0]
                }
            }
            for (i in 0..width) {
                var cov = row[i]
                if (cov <= 0.0) { continue }
                if (cov > 1.0) { cov = 1.0 }
                let px = x0 + i
                match (targetMask) {
                    case Some(mask) =>
                        mask[y * s.target.width + px] = if (cov > mask[y * s.target.width + px]) { cov } else { mask[y * s.target.width + px] }
                    case None =>
                        let c = brush.colorAt(Point2(Float64(px) + 0.5, Float64(y) + 0.5))
                        this.writePixel(s, px, y, c, cov * opacity)
                }
            }
        }
    }

    func strokePath(cmd: DrawCommand, s: RenderSession): Unit {
        let p = match (cmd.path) {
            case Some(x) => x
            case None => return
        }
        let brush = match (cmd.brush) {
            case Some(b) => b
            case None => Brush.solid(Color.BLACK)
        }
        let half = cmd.strokeWidth / 2.0
        let subpaths = p.subpaths(tolerance: 0.35)
        let clip = s.clipBounds()
        for (contour in subpaths) {
            if (contour.size < 2) { continue }
            for (i in 0..(contour.size - 1)) {
                let a = contour[i]
                let b = contour[i + 1]
                let minX = minF(a.x, b.x) - half - 1.0
                let maxX = maxF(a.x, b.x) + half + 1.0
                let minY = minF(a.y, b.y) - half - 1.0
                let maxY = maxF(a.y, b.y) + half + 1.0
                let r = Rect(minX, minY, maxX - minX, maxY - minY)
                let cb = match (r.intersect(clip)) {
                    case Some(x) => x
                    case None => continue
                }
                let x0 = maxInt(0, Int64(floor(cb.x)))
                let x1 = minInt(s.target.width, Int64(ceil(cb.x + cb.width)))
                let y0 = maxInt(0, Int64(floor(cb.y)))
                let y1 = minInt(s.target.height, Int64(ceil(cb.y + cb.height)))
                let dx = b.x - a.x
                let dy = b.y - a.y
                let len2 = dx * dx + dy * dy
                for (y in y0..y1) {
                    for (x in x0..x1) {
                        let cx = Float64(x) + 0.5
                        let cy = Float64(y) + 0.5
                        var t = if (len2 <= 1e-18) { 0.0 } else { ((cx - a.x) * dx + (cy - a.y) * dy) / len2 }
                        if (isCapButt(cmd.cap)) {
                            if (t < 0.0 || t > 1.0) { continue }
                        }
                        if (isCapSquare(cmd.cap)) {
                            let ext = if (len2 <= 1e-18) { 0.0 } else { half / sqrt(len2) }
                            if (t < -ext || t > 1.0 + ext) { continue }
                        }
                        if (t < 0.0) { t = 0.0 }
                        if (t > 1.0) { t = 1.0 }
                        let qx = a.x + dx * t
                        let qy = a.y + dy * t
                        let dist = sqrt((cx - qx) * (cx - qx) + (cy - qy) * (cy - qy))
                        let cov = half + 0.5 - dist
                        if (cov > 0.0) {
                            let c = brush.colorAt(Point2(cx, cy))
                            this.writePixel(s, x, y, c, (if (cov > 1.0) { 1.0 } else { cov }) * cmd.opacity)
                        }
                    }
                }
            }
            // 顶点圆角连接/端点
            if (isCapRound(cmd.cap) || isJoinRound(cmd.join)) {
                for (i in 0..contour.size) {
                    let v = contour[i]
                    let r = Rect(v.x - half, v.y - half, half * 2.0, half * 2.0)
                    let cb = match (r.intersect(clip)) {
                        case Some(x) => x
                        case None => continue
                    }
                    let x0 = maxInt(0, Int64(floor(cb.x)))
                    let x1 = minInt(s.target.width, Int64(ceil(cb.x + cb.width)))
                    let y0 = maxInt(0, Int64(floor(cb.y)))
                    let y1 = minInt(s.target.height, Int64(ceil(cb.y + cb.height)))
                    for (y in y0..y1) {
                        for (x in x0..x1) {
                            let cx = Float64(x) + 0.5
                            let cy = Float64(y) + 0.5
                            let dist = sqrt((cx - v.x) * (cx - v.x) + (cy - v.y) * (cy - v.y))
                            let cov = half + 0.5 - dist
                            if (cov > 0.0) {
                                this.writePixel(s, x, y, brush.colorAt(Point2(cx, cy)), (if (cov > 1.0) { 1.0 } else { cov }) * cmd.opacity)
                            }
                        }
                    }
                }
            }
        }
    }

    func drawShadow(cmd: DrawCommand, s: RenderSession): Unit {
        let shadow = match (cmd.shadow) {
            case Some(x) => x
            case None => return
        }
        let mask = Array<Float64>(s.target.width * s.target.height, repeat: 0.0)
        match (cmd.path) {
            case Some(p) =>
                let sub = RenderSession(s.target, s.stats, s.limits, s.cache, s.glassCache, Rect(0.0, 0.0, Float64(s.target.width), Float64(s.target.height)), enabled: false, glassDepth: s.glassDepth)
                this.fillPathInternal(p, None, 1.0, sub, Some(mask))
            case None =>
                match (cmd.rect) {
                    case Some(r) =>
                        let p = rect(r.x, r.y, r.width, r.height)
                        let sub = RenderSession(s.target, s.stats, s.limits, s.cache, s.glassCache, Rect(0.0, 0.0, Float64(s.target.width), Float64(s.target.height)), enabled: false, glassDepth: s.glassDepth)
                        this.fillPathInternal(p, None, 1.0, sub, Some(mask))
                    case None => return
                }
        }
        let radius = Int64(shadow.blurRadius + 0.5)
        let blurred = if (radius > 0) { blurMask(mask, s.target.width, s.target.height, radius) } else { mask }
        let offX = Int64(round(shadow.offsetX))
        let offY = Int64(round(shadow.offsetY))
        let clip = s.clipBounds()
        let x0 = maxInt(0, Int64(floor(clip.x)))
        let x1 = minInt(s.target.width, Int64(ceil(clip.x + clip.width)))
        let y0 = maxInt(0, Int64(floor(clip.y)))
        let y1 = minInt(s.target.height, Int64(ceil(clip.y + clip.height)))
        for (y in y0..y1) {
            for (x in x0..x1) {
                let sx = x - offX
                let sy = y - offY
                if (sx < 0 || sy < 0 || sx >= s.target.width || sy >= s.target.height) { continue }
                let a = blurred[sy * s.target.width + sx]
                if (a > 0.0) {
                    this.writePixel(s, x, y, shadow.color, a)
                }
            }
        }
    }

    func drawImage(cmd: DrawCommand, s: RenderSession): Unit {
        let img = match (cmd.image) {
            case Some(x) => x
            case None => return
        }
        let dst = match (cmd.dstRect) {
            case Some(r) => r.normalized()
            case None => Rect(0.0, 0.0, Float64(img.width), Float64(img.height))
        }
        let src = match (cmd.srcRect) {
            case Some(r) => r.normalized()
            case None => Rect(0.0, 0.0, Float64(img.width), Float64(img.height))
        }
        if (dst.width <= 0.0 || dst.height <= 0.0 || src.width <= 0.0 || src.height <= 0.0) { return }
        let clip = s.clipBounds()
        let cb = match (dst.intersect(clip)) {
            case Some(x) => x
            case None => return
        }
        let x0 = maxInt(0, Int64(floor(cb.x)))
        let x1 = minInt(s.target.width, Int64(ceil(cb.x + cb.width)))
        let y0 = maxInt(0, Int64(floor(cb.y)))
        let y1 = minInt(s.target.height, Int64(ceil(cb.y + cb.height)))
        match (cmd.nineSlice) {
            case Some(slice) =>
                let sl = if (slice < 0.0) { 0.0 } else { slice }
                let sx = [src.x, src.x + sl, src.x + src.width - sl, src.x + src.width]
                let sy = [src.y, src.y + sl, src.y + src.height - sl, src.y + src.height]
                let dxs = [dst.x, dst.x + sl, dst.x + dst.width - sl, dst.x + dst.width]
                let dys = [dst.y, dst.y + sl, dst.y + dst.height - sl, dst.y + dst.height]
                for (cy in 0..3) {
                    for (cx in 0..3) {
                        this.blitRegion(img, s, sx[cx], sy[cy], sx[cx + 1] - sx[cx], sy[cy + 1] - sy[cy],
                            dxs[cx], dys[cy], dxs[cx + 1] - dxs[cx], dys[cy + 1] - dys[cy], x0, x1, y0, y1)
                    }
                }
            case None =>
                this.blitRegion(img, s, src.x, src.y, src.width, src.height, dst.x, dst.y, dst.width, dst.height, x0, x1, y0, y1)
        }
    }

    func blitRegion(img: Bitmap, s: RenderSession, sx: Float64, sy: Float64, sw: Float64, sh: Float64,
        dx: Float64, dy: Float64, dw: Float64, dh: Float64, x0: Int64, x1: Int64, y0: Int64, y1: Int64): Unit {
        if (dw <= 0.0 || dh <= 0.0) { return }
        for (y in y0..y1) {
            let cy = Float64(y) + 0.5
            if (cy < dy || cy > dy + dh) { continue }
            let v = (cy - dy) / dh
            let fy = sy + v * sh - 0.5
            for (x in x0..x1) {
                let cx = Float64(x) + 0.5
                if (cx < dx || cx > dx + dw) { continue }
                let u = (cx - dx) / dw
                let fx = sx + u * sw - 0.5
                let color = sampleBilinear(img, fx, fy)
                this.writePixel(s, x, y, color, 1.0)
            }
        }
    }

    func drawText(cmd: DrawCommand, s: RenderSession): Unit {
        let run = match (cmd.textRun) {
            case Some(x) => x
            case None => return
        }
        for (g in run.glyphs) {
            match (g.bitmap) {
                case Some(b) =>
                    let ox = Int64(round(g.x))
                    let oy = Int64(round(g.y))
                    for (gy in 0..b.height) {
                        for (gx in 0..b.width) {
                            let a = Float64(b.pixels[(gy * b.width + gx) * 4 + 3]) / 255.0
                            if (a > 0.0) {
                                this.writePixel(s, ox + gx, oy + gy, run.color, a)
                            }
                        }
                    }
                case None =>
                    s.stats.skippedGlyphs += 1
            }
        }
    }

    func pushLayer(opacity: Float64, s: RenderSession): Unit {
        let parent = s.target
        let bytes = Int64(parent.width * parent.height) * 4
        s.stats.offscreenPeakBytes = maxInt(s.stats.offscreenPeakBytes, bytes * Int64(s.layers.size + 1))
        if (bytes > s.limits.maxOffscreenBytes) {
            s.stats.markDegraded("layer_offscreen_limit")
        }
        let layer = Bitmap(parent.width, parent.height)
        s.layers.add(LayerFrame(parent, layer, opacity))
        s.target = layer
    }

    func popLayer(s: RenderSession): Unit {
        if (s.layers.size == 0) { return }
        let frame = s.layers.remove(at: s.layers.size - 1)
        s.target = frame.parent
        let clip = s.clipBounds()
        let x0 = maxInt(0, Int64(floor(clip.x)))
        let x1 = minInt(s.target.width, Int64(ceil(clip.x + clip.width)))
        let y0 = maxInt(0, Int64(floor(clip.y)))
        let y1 = minInt(s.target.height, Int64(ceil(clip.y + clip.height)))
        let t0 = if (s.enabled) { s.nowNs() } else { 0 }
        for (y in y0..y1) {
            for (x in x0..x1) {
                let idx = (y * s.target.width + x) * 4
                let a = Float64(frame.bitmap.pixels[idx + 3]) / 255.0
                if (a > 0.0) {
                    let c = Color(Float64(frame.bitmap.pixels[idx]) / 255.0,
                        Float64(frame.bitmap.pixels[idx + 1]) / 255.0,
                        Float64(frame.bitmap.pixels[idx + 2]) / 255.0, alpha: a)
                    this.writePixel(s, x, y, c, frame.opacity)
                }
            }
        }
        if (s.enabled) { s.stats.compositeNs += s.nowNs() - t0 }
    }

    func effectGroup(cmd: DrawCommand, s: RenderSession): Unit {
        let spec = match (cmd.effect) {
            case Some(e) => e
            case None => return
        }
        let r = spec.rect.normalized()
        let clip = s.clipBounds()
        let cb = match (r.intersect(clip)) {
            case Some(x) => x
            case None => return
        }
        let bytes = Int64(s.target.width * s.target.height) * 4
        s.stats.offscreenPeakBytes = maxInt(s.stats.offscreenPeakBytes, bytes)
        if (bytes > s.limits.maxOffscreenBytes) {
            s.stats.markDegraded("effect_group_offscreen_limit")
        }
        if (spec.backdropBlur > 0.0) {
            let radius = Int64(round(spec.backdropBlur))
            if (radius > 0) {
                this.blurTargetRegion(s.target, cb, radius)
            }
        }
        let temp = Bitmap(s.target.width, s.target.height)
        let sub = RenderSession(temp, s.stats, s.limits, s.cache, s.glassCache, cb, enabled: s.enabled, glassDepth: s.glassDepth + 1)
        for (c in s.clips) { sub.clips.add(c) }
        for (child in spec.children) {
            this.drawCommand(child, sub)
        }
        let x0 = maxInt(0, Int64(floor(cb.x)))
        let x1 = minInt(s.target.width, Int64(ceil(cb.x + cb.width)))
        let y0 = maxInt(0, Int64(floor(cb.y)))
        let y1 = minInt(s.target.height, Int64(ceil(cb.y + cb.height)))
        for (y in y0..y1) {
            for (x in x0..x1) {
                let idx = (y * s.target.width + x) * 4
                let a = Float64(temp.pixels[idx + 3]) / 255.0
                if (a <= 0.0) { continue }
                var maskA = 1.0
                match (spec.mask) {
                    case Some(m) => maskA = m.alphaAt(Point2(Float64(x) + 0.5, Float64(y) + 0.5))
                    case None => ()
                }
                let srcC = Color(Float64(temp.pixels[idx]) / 255.0, Float64(temp.pixels[idx + 1]) / 255.0,
                    Float64(temp.pixels[idx + 2]) / 255.0, alpha: a)
                match (spec.mode) {
                    case Normal =>
                        this.writePixel(s, x, y, srcC, maskA)
                    case Multiply =>
                        let tidx = idx
                        let dr = Float64(s.target.pixels[tidx]) / 255.0
                        let dg = Float64(s.target.pixels[tidx + 1]) / 255.0
                        let db = Float64(s.target.pixels[tidx + 2]) / 255.0
                        let mul = Color(dr * srcC.red, dg * srcC.green, db * srcC.blue, alpha: srcC.alpha)
                        this.writePixel(s, x, y, mul, maskA)
                }
            }
        }
    }

    func drawGlass(cmd: DrawCommand, s: RenderSession): Unit {
        let style = match (cmd.glass) {
            case Some(g) => g
            case None => return
        }
        let rect = match (cmd.rect) {
            case Some(r) => r.normalized()
            case None => return
        }
        if (s.glassDepth >= s.limits.maxGlassNestingDepth) {
            s.stats.markGlassDegraded("glass_nesting_depth")
            this.drawOpaqueGlassFallback(rect, cmd.radius, style, s)
            return
        }
        let isOff = match (style.quality) { case Off => true; case _ => false }
        if (isOff || style.opaqueFallback) {
            this.drawOpaqueGlassFallback(rect, cmd.radius, style, s)
            return
        }
        var blur = style.blurRadius
        if (blur > Float64(s.limits.maxBlurRadius)) {
            blur = Float64(s.limits.maxBlurRadius)
            s.stats.markGlassDegraded("glass_blur_radius_limit")
        }
        let isHighQuality = match (style.quality) { case High => true; case _ => false }
        let isCpuHigh = isHighQuality || style.refraction > 0.0
        if (isCpuHigh) {
            s.stats.markGlassDegraded("glass_cpu_degrade_to_frosted")
        }
        let clip = s.clipBounds()
        let cb = match (rect.intersect(clip)) {
            case Some(x) => x
            case None => return
        }
        // backdrop 快照 + 缓存
        let bx0 = maxInt(0, Int64(floor(cb.x)))
        let bx1 = minInt(s.target.width, Int64(ceil(cb.x + cb.width)))
        let by0 = maxInt(0, Int64(floor(cb.y)))
        let by1 = minInt(s.target.height, Int64(ceil(cb.y + cb.height)))
        if (bx1 <= bx0 || by1 <= by0) { return }
        let rw = bx1 - bx0
        let rh = by1 - by0
        let key = this.glassCacheKey(s.target, bx0, by0, bx1, by1, blur, style)
        let blurredOpt = this.glassCache.get(key)
        var blurred: Bitmap
        match (blurredOpt) {
            case Some(b) =>
                s.stats.glassCacheHits += 1
                s.stats.cacheHits += 1
                blurred = b
            case None =>
                s.stats.glassCacheMisses += 1
                s.stats.cacheMisses += 1
                blurred = Bitmap(rw, rh)
                let tWidth = s.target.width
                let tp = s.target.pixels
                let bp0 = blurred.pixels
                for (y in 0..rh) {
                    let srcBase = ((by0 + y) * tWidth + bx0) * 4
                    let dstBase = y * rw * 4
                    for (k in 0..(rw * 4)) {
                        bp0[dstBase + k] = tp[srcBase + k]
                    }
                }
                let radius = Int64(round(blur))
                if (radius > 0) {
                    blurred = blurBitmap(blurred, radius)
                }
                // tint + vibrancy（直接字节索引）
                let ta = style.tint.alpha
                let vr = style.vibrancy * 0.5
                let n = rw * rh
                let pix = blurred.pixels
                for (i in 0..n) {
                    let base = i * 4
                    var r = Float64(pix[base]) / 255.0
                    var g = Float64(pix[base + 1]) / 255.0
                    var b = Float64(pix[base + 2]) / 255.0
                    r = r * (1.0 - ta) + style.tint.red * ta
                    g = g * (1.0 - ta) + style.tint.green * ta
                    b = b * (1.0 - ta) + style.tint.blue * ta
                    if (style.vibrancy > 0.0) {
                        r = r + (r - 0.5) * vr
                        g = g + (g - 0.5) * vr
                        b = b + (b - 0.5) * vr
                    }
                    pix[base] = quantize(r)
                    pix[base + 1] = quantize(g)
                    pix[base + 2] = quantize(b)
                }
                this.glassCache.put(key, blurred)
        }
        // 圆角区域合成 + 边缘高光
        let targetW = s.target.width
        let tPix = s.target.pixels
        let bPix = blurred.pixels
        let fullClip = s.clips.isEmpty()
        let safeX0 = maxInt(bx0, Int64(ceil(rect.x + cmd.radius + 2.0)))
        let safeX1 = minInt(bx1, Int64(floor(rect.x + rect.width - cmd.radius - 2.0)))
        let safeY0 = maxInt(by0, Int64(ceil(rect.y + cmd.radius + 2.0)))
        let safeY1 = minInt(by1, Int64(floor(rect.y + rect.height - cmd.radius - 2.0)))
        for (y in by0..by1) {
            let rowFast = fullClip && y >= safeY0 && y < safeY1
            let rowOff = (y - by0) * rw
            for (x in bx0..bx1) {
                let srcBase = (rowOff + (x - bx0)) * 4
                if (rowFast && x >= safeX0 && x < safeX1) {
                    // 内部像素：cov=1、无高光、无裁剪遮罩
                    let dstBase = (y * targetW + x) * 4
                    let sa = bPix[srcBase + 3]
                    if (sa == 255) {
                        tPix[dstBase] = bPix[srcBase]
                        tPix[dstBase + 1] = bPix[srcBase + 1]
                        tPix[dstBase + 2] = bPix[srcBase + 2]
                        tPix[dstBase + 3] = 255
                    } else if (sa > 0) {
                        let a = Float64(sa) / 255.0
                        let da = Float64(tPix[dstBase + 3]) / 255.0
                        let outA = a + da * (1.0 - a)
                        if (outA > 0.0) {
                            let dr = Float64(tPix[dstBase]) / 255.0
                            let dg = Float64(tPix[dstBase + 1]) / 255.0
                            let db = Float64(tPix[dstBase + 2]) / 255.0
                            let sr = Float64(bPix[srcBase]) / 255.0
                            let sg = Float64(bPix[srcBase + 1]) / 255.0
                            let sb = Float64(bPix[srcBase + 2]) / 255.0
                            tPix[dstBase] = quantize((sr * a + dr * da * (1.0 - a)) / outA)
                            tPix[dstBase + 1] = quantize((sg * a + dg * da * (1.0 - a)) / outA)
                            tPix[dstBase + 2] = quantize((sb * a + db * da * (1.0 - a)) / outA)
                            tPix[dstBase + 3] = quantize(outA)
                        }
                    }
                    continue
                }
                let cx = Float64(x) + 0.5
                let cy = Float64(y) + 0.5
                let sdf = roundedRectSdf(cx, cy, rect, cmd.radius)
                var cov = 0.5 - sdf
                if (cov <= 0.0) { continue }
                if (cov > 1.0) { cov = 1.0 }
                let src = blurred.pixel(x - bx0, y - by0)
                var c = Color(Float64(src.red) / 255.0, Float64(src.green) / 255.0, Float64(src.blue) / 255.0, alpha: Float64(src.alpha) / 255.0)
                if (style.highlight > 0.0 && sdf > -1.5) {
                    let h = style.highlight * 0.5 * (1.0 - (-sdf) / 1.5)
                    if (h > 0.0) {
                        c = c.lerp(Color.WHITE, if (h > 1.0) { 1.0 } else { h })
                    }
                }
                // 覆盖写入（玻璃取代背景）
                if (s.insideClip(x, y)) {
                    let idx = (y * targetW + x) * 4
                    let clipA = s.clipAlpha(x, y)
                    let a = c.alpha * cov * clipA
                    if (a > 0.0) {
                        let da = Float64(tPix[idx + 3]) / 255.0
                        let outA = a + da * (1.0 - a)
                        if (outA > 0.0) {
                            let dr = Float64(tPix[idx]) / 255.0
                            let dg = Float64(tPix[idx + 1]) / 255.0
                            let db = Float64(tPix[idx + 2]) / 255.0
                            tPix[idx] = quantize((c.red * a + dr * da * (1.0 - a)) / outA)
                            tPix[idx + 1] = quantize((c.green * a + dg * da * (1.0 - a)) / outA)
                            tPix[idx + 2] = quantize((c.blue * a + db * da * (1.0 - a)) / outA)
                            tPix[idx + 3] = quantize(outA)
                        }
                    }
                }
            }
        }
    }

    func drawOpaqueGlassFallback(rect: Rect, radius: Float64, style: GlassStyle, s: RenderSession): Unit {
        let opaque = style.tint.withAlpha(1.0)
        let p = roundedRect(rect.x, rect.y, rect.width, rect.height, radius)
        let fake = DrawCommand("_glass_fallback", FillPath, path: Some(p), brush: Some(Brush.solid(opaque)), opacity: 1.0)
        this.fillPath(fake, s)
    }

    func glassCacheKey(target: Bitmap, x0: Int64, y0: Int64, x1: Int64, y1: Int64, blur: Float64, style: GlassStyle): String {
        var hash: UInt64 = 1
        for (y in y0..y1) {
            let row = y * target.width
            for (x in x0..x1) {
                let idx = (row + x) * 4
                hash = (hash * 131 + UInt64(target.pixels[idx])) & 0xFFFFFFFF
                hash = (hash * 131 + UInt64(target.pixels[idx + 1])) & 0xFFFFFFFF
                hash = (hash * 131 + UInt64(target.pixels[idx + 2])) & 0xFFFFFFFF
                hash = (hash * 131 + UInt64(target.pixels[idx + 3])) & 0xFFFFFFFF
            }
        }
        "${x0},${y0},${x1},${y1},${blur},${style.tint.red},${style.tint.green},${style.tint.blue},${style.tint.alpha},${style.vibrancy},${style.highlight},${hash}"
    }

    func blurTargetRegion(target: Bitmap, rect: Rect, radius: Int64): Unit {
        let x0 = maxInt(0, Int64(floor(rect.x)))
        let x1 = minInt(target.width, Int64(ceil(rect.x + rect.width)))
        let y0 = maxInt(0, Int64(floor(rect.y)))
        let y1 = minInt(target.height, Int64(ceil(rect.y + rect.height)))
        let w = x1 - x0
        let h = y1 - y0
        if (w <= 0 || h <= 0) { return }
        let region = Bitmap(w, h)
        for (y in 0..h) {
            for (x in 0..w) {
                region.setPixel(x, y, target.pixel(x0 + x, y0 + y))
            }
        }
        let blurred = blurBitmap(region, radius)
        for (y in 0..h) {
            for (x in 0..w) {
                target.setPixel(x0 + x, y0 + y, blurred.pixel(x, y))
            }
        }
    }
}

func rasterizePathCoverage(p: Path, width: Int64, height: Int64): Array<Float64> {
    let mask = Array<Float64>(width * height, repeat: 0.0)
    let subpaths = p.subpaths(tolerance: 0.35)
    if (subpaths.size == 0) { return mask }
    let bb = match (p.bounds()) {
        case Some(r) => r
        case None => return mask
    }
    let x0 = maxInt(0, Int64(floor(bb.x)))
    let x1 = minInt(width, Int64(ceil(bb.x + bb.width)))
    let y0 = maxInt(0, Int64(floor(bb.y)))
    let y1 = minInt(height, Int64(ceil(bb.y + bb.height)))
    if (x1 <= x0 || y1 <= y0) { return mask }
    let w = x1 - x0
    let row = Array<Float64>(w, repeat: 0.0)
    for (y in y0..y1) {
        for (i in 0..w) { row[i] = 0.0 }
        for (sub in 0..4) {
            let sy = Float64(y) + (Float64(sub) + 0.5) / 4.0
            let events = ArrayList<(Float64, Int64)>()
            for (contour in subpaths) {
                if (contour.size < 2) { continue }
                for (i in 0..contour.size) {
                    let a = contour[i]
                    let b = contour[(i + 1) % contour.size]
                    if ((a.y <= sy && b.y > sy) || (b.y <= sy && a.y > sy)) {
                        let t = (sy - a.y) / (b.y - a.y)
                        let x = a.x + t * (b.x - a.x)
                        let dir: Int64 = if (b.y > a.y) { 1 } else { -1 }
                        events.add((x, dir))
                    }
                }
            }
            if (events.size < 2) { continue }
            for (i in 1..events.size) {
                var j = i
                while (j > 0 && events[j - 1][0] > events[j][0]) {
                    let tmp = events[j - 1]
                    events[j - 1] = events[j]
                    events[j] = tmp
                    j -= 1
                }
            }
            var wind = 0
            var prev = 0.0
            for (i in 0..events.size) {
                let ev = events[i]
                if (wind != 0 && i > 0) {
                    let sx0 = prev
                    let sx1 = ev[0]
                    if (sx1 > Float64(x0) && sx0 < Float64(x1)) {
                        let px0 = maxInt(x0, Int64(floor(sx0)))
                        let px1 = minInt(x1, Int64(ceil(sx1)))
                        for (px in px0..px1) {
                            let ov = overlap1D(Float64(px), Float64(px) + 1.0, sx0, sx1)
                            if (ov > 0.0) {
                                row[px - x0] += ov / 4.0
                            }
                        }
                    }
                }
                wind += if (ev[1] > 0) { 1 } else { -1 }
                prev = ev[0]
            }
        }
        for (i in 0..w) {
            var cov = row[i]
            if (cov > 1.0) { cov = 1.0 }
            if (cov > 0.0) {
                mask[y * width + x0 + i] = cov
            }
        }
    }
    mask
}

func blurMask(mask: Array<Float64>, width: Int64, height: Int64, radius: Int64): Array<Float64> {
    var src = mask
    let r = if (radius < 1) { 1 } else { radius }
    for (_ in 0..3) {
        let tmp = Array<Float64>(width * height, repeat: 0.0)
        // horizontal
        for (y in 0..height) {
            var sum = 0.0
            var count = 0.0
            for (k in -r..=r) {
                let x = k
                if (x >= 0 && x < width) {
                    sum += src[y * width + x]
                    count += 1.0
                }
            }
            for (x in 0..width) {
                tmp[y * width + x] = if (count > 0.0) { sum / count } else { 0.0 }
                let out = x - r
                if (out >= 0 && out < width) {
                    sum -= src[y * width + out]
                    count -= 1.0
                }
                let inn = x + r + 1
                if (inn >= 0 && inn < width) {
                    sum += src[y * width + inn]
                    count += 1.0
                }
            }
        }
        // vertical
        let dst = Array<Float64>(width * height, repeat: 0.0)
        for (x in 0..width) {
            var sum = 0.0
            var count = 0.0
            for (k in -r..=r) {
                let y = k
                if (y >= 0 && y < height) {
                    sum += tmp[y * width + x]
                    count += 1.0
                }
            }
            for (y in 0..height) {
                dst[y * width + x] = if (count > 0.0) { sum / count } else { 0.0 }
                let out = y - r
                if (out >= 0 && out < height) {
                    sum -= tmp[out * width + x]
                    count -= 1.0
                }
                let inn = y + r + 1
                if (inn >= 0 && inn < height) {
                    sum += tmp[inn * width + x]
                    count += 1.0
                }
            }
        }
        src = dst
    }
    src
}

func blurByte(v: Int64): Byte {
    if (v > 255) { 255 } else if (v < 0) { 0 } else { UInt8(v) }
}

/** 整数可分离盒式模糊（RGBA8 直通，窗口固定 2r+1、边界钳制，乘倒数代替除法）。 */
func blurBitmap(bitmap: Bitmap, radius: Int64): Bitmap {
    let w = bitmap.width
    let h = bitmap.height
    let r = if (radius < 1) { 1 } else { radius }
    let win = 2 * r + 1
    let mul = (65536 + win / 2) / win
    let src = bitmap.pixels
    let tmp = Array<Byte>(w * h * 4, repeat: 0)
    let out = Bitmap(w, h)
    let dst = out.pixels
    let fastH = w > 2 * r + 2
    let fastV = h > 2 * r + 2
    // 水平
    for (y in 0..h) {
        let row = y * w
        if (fastH) {
            let p0 = row * 4
            var s0 = Int64(src[p0]) * r
            var s1 = Int64(src[p0 + 1]) * r
            var s2 = Int64(src[p0 + 2]) * r
            var s3 = Int64(src[p0 + 3]) * r
            for (k in 0..=r) {
                let p = (row + k) * 4
                s0 += Int64(src[p])
                s1 += Int64(src[p + 1])
                s2 += Int64(src[p + 2])
                s3 += Int64(src[p + 3])
            }
            for (x in 0..r) {
                let d = (row + x) * 4
                tmp[d] = blurByte((s0 * mul + 32768) >> 16)
                tmp[d + 1] = blurByte((s1 * mul + 32768) >> 16)
                tmp[d + 2] = blurByte((s2 * mul + 32768) >> 16)
                tmp[d + 3] = blurByte((s3 * mul + 32768) >> 16)
                let ap = (row + x + r + 1) * 4
                s0 += Int64(src[ap]) - Int64(src[p0])
                s1 += Int64(src[ap + 1]) - Int64(src[p0 + 1])
                s2 += Int64(src[ap + 2]) - Int64(src[p0 + 2])
                s3 += Int64(src[ap + 3]) - Int64(src[p0 + 3])
            }
            for (x in r..(w - r - 1)) {
                let d = (row + x) * 4
                tmp[d] = blurByte((s0 * mul + 32768) >> 16)
                tmp[d + 1] = blurByte((s1 * mul + 32768) >> 16)
                tmp[d + 2] = blurByte((s2 * mul + 32768) >> 16)
                tmp[d + 3] = blurByte((s3 * mul + 32768) >> 16)
                let ap = (row + x + r + 1) * 4
                let rp = (row + x - r) * 4
                s0 += Int64(src[ap]) - Int64(src[rp])
                s1 += Int64(src[ap + 1]) - Int64(src[rp + 1])
                s2 += Int64(src[ap + 2]) - Int64(src[rp + 2])
                s3 += Int64(src[ap + 3]) - Int64(src[rp + 3])
            }
            for (x in (w - r - 1)..w) {
                let d = (row + x) * 4
                tmp[d] = blurByte((s0 * mul + 32768) >> 16)
                tmp[d + 1] = blurByte((s1 * mul + 32768) >> 16)
                tmp[d + 2] = blurByte((s2 * mul + 32768) >> 16)
                tmp[d + 3] = blurByte((s3 * mul + 32768) >> 16)
                let addX = if (x + r + 1 < w) { x + r + 1 } else { w - 1 }
                let ap = (row + addX) * 4
                let rp = (row + x - r) * 4
                s0 += Int64(src[ap]) - Int64(src[rp])
                s1 += Int64(src[ap + 1]) - Int64(src[rp + 1])
                s2 += Int64(src[ap + 2]) - Int64(src[rp + 2])
                s3 += Int64(src[ap + 3]) - Int64(src[rp + 3])
            }
        } else {
            for (x in 0..w) {
                var a0 = 0
                var a1 = 0
                var a2 = 0
                var a3 = 0
                for (k in -r..=r) {
                    var xx = x + k
                    if (xx < 0) { xx = 0 }
                    if (xx >= w) { xx = w - 1 }
                    let p = (row + xx) * 4
                    a0 += Int64(src[p])
                    a1 += Int64(src[p + 1])
                    a2 += Int64(src[p + 2])
                    a3 += Int64(src[p + 3])
                }
                let d = (row + x) * 4
                tmp[d] = blurByte((a0 * mul + 32768) >> 16)
                tmp[d + 1] = blurByte((a1 * mul + 32768) >> 16)
                tmp[d + 2] = blurByte((a2 * mul + 32768) >> 16)
                tmp[d + 3] = blurByte((a3 * mul + 32768) >> 16)
            }
        }
    }
    // 垂直
    if (fastV) {
        for (x in 0..w) {
            let p0 = x * 4
            var s0 = Int64(tmp[p0]) * r
            var s1 = Int64(tmp[p0 + 1]) * r
            var s2 = Int64(tmp[p0 + 2]) * r
            var s3 = Int64(tmp[p0 + 3]) * r
            for (k in 0..=r) {
                let p = (k * w + x) * 4
                s0 += Int64(tmp[p])
                s1 += Int64(tmp[p + 1])
                s2 += Int64(tmp[p + 2])
                s3 += Int64(tmp[p + 3])
            }
            for (y in 0..r) {
                let d = (y * w + x) * 4
                dst[d] = blurByte((s0 * mul + 32768) >> 16)
                dst[d + 1] = blurByte((s1 * mul + 32768) >> 16)
                dst[d + 2] = blurByte((s2 * mul + 32768) >> 16)
                dst[d + 3] = blurByte((s3 * mul + 32768) >> 16)
                let ap = ((y + r + 1) * w + x) * 4
                s0 += Int64(tmp[ap]) - Int64(tmp[p0])
                s1 += Int64(tmp[ap + 1]) - Int64(tmp[p0 + 1])
                s2 += Int64(tmp[ap + 2]) - Int64(tmp[p0 + 2])
                s3 += Int64(tmp[ap + 3]) - Int64(tmp[p0 + 3])
            }
            for (y in r..(h - r - 1)) {
                let d = (y * w + x) * 4
                dst[d] = blurByte((s0 * mul + 32768) >> 16)
                dst[d + 1] = blurByte((s1 * mul + 32768) >> 16)
                dst[d + 2] = blurByte((s2 * mul + 32768) >> 16)
                dst[d + 3] = blurByte((s3 * mul + 32768) >> 16)
                let ap = ((y + r + 1) * w + x) * 4
                let rp = ((y - r) * w + x) * 4
                s0 += Int64(tmp[ap]) - Int64(tmp[rp])
                s1 += Int64(tmp[ap + 1]) - Int64(tmp[rp + 1])
                s2 += Int64(tmp[ap + 2]) - Int64(tmp[rp + 2])
                s3 += Int64(tmp[ap + 3]) - Int64(tmp[rp + 3])
            }
            for (y in (h - r - 1)..h) {
                let d = (y * w + x) * 4
                dst[d] = blurByte((s0 * mul + 32768) >> 16)
                dst[d + 1] = blurByte((s1 * mul + 32768) >> 16)
                dst[d + 2] = blurByte((s2 * mul + 32768) >> 16)
                dst[d + 3] = blurByte((s3 * mul + 32768) >> 16)
                let addY = if (y + r + 1 < h) { y + r + 1 } else { h - 1 }
                let ap = (addY * w + x) * 4
                let rp = ((y - r) * w + x) * 4
                s0 += Int64(tmp[ap]) - Int64(tmp[rp])
                s1 += Int64(tmp[ap + 1]) - Int64(tmp[rp + 1])
                s2 += Int64(tmp[ap + 2]) - Int64(tmp[rp + 2])
                s3 += Int64(tmp[ap + 3]) - Int64(tmp[rp + 3])
            }
        }
    } else {
        for (y in 0..h) {
            for (x in 0..w) {
                var a0 = 0
                var a1 = 0
                var a2 = 0
                var a3 = 0
                for (k in -r..=r) {
                    var yy = y + k
                    if (yy < 0) { yy = 0 }
                    if (yy >= h) { yy = h - 1 }
                    let p = (yy * w + x) * 4
                    a0 += Int64(tmp[p])
                    a1 += Int64(tmp[p + 1])
                    a2 += Int64(tmp[p + 2])
                    a3 += Int64(tmp[p + 3])
                }
                let d = (y * w + x) * 4
                dst[d] = blurByte((a0 * mul + 32768) >> 16)
                dst[d + 1] = blurByte((a1 * mul + 32768) >> 16)
                dst[d + 2] = blurByte((a2 * mul + 32768) >> 16)
                dst[d + 3] = blurByte((a3 * mul + 32768) >> 16)
            }
        }
    }
    out
}

func sampleBilinear(img: Bitmap, fx: Float64, fy: Float64): Color {
    var x = fx
    var y = fy
    if (x < 0.0) { x = 0.0 }
    if (y < 0.0) { y = 0.0 }
    if (x > Float64(img.width - 1)) { x = Float64(img.width - 1) }
    if (y > Float64(img.height - 1)) { y = Float64(img.height - 1) }
    let x0 = Int64(floor(x))
    let y0 = Int64(floor(y))
    let x1 = minInt(img.width - 1, x0 + 1)
    let y1 = minInt(img.height - 1, y0 + 1)
    let tx = x - Float64(x0)
    let ty = y - Float64(y0)
    let c00 = img.pixel(x0, y0)
    let c10 = img.pixel(x1, y0)
    let c01 = img.pixel(x0, y1)
    let c11 = img.pixel(x1, y1)
    let r = lerp(lerp(Float64(c00.red), Float64(c10.red), tx), lerp(Float64(c01.red), Float64(c11.red), tx), ty) / 255.0
    let g = lerp(lerp(Float64(c00.green), Float64(c10.green), tx), lerp(Float64(c01.green), Float64(c11.green), tx), ty) / 255.0
    let b = lerp(lerp(Float64(c00.blue), Float64(c10.blue), tx), lerp(Float64(c01.blue), Float64(c11.blue), tx), ty) / 255.0
    let a = lerp(lerp(Float64(c00.alpha), Float64(c10.alpha), tx), lerp(Float64(c01.alpha), Float64(c11.alpha), tx), ty) / 255.0
    Color(r, g, b, alpha: a)
}

func roundedRectSdf(px: Float64, py: Float64, r: Rect, radius: Float64): Float64 {
    let rad = if (radius < 0.0) { 0.0 } else { radius }
    let hw = r.width / 2.0
    let hh = r.height / 2.0
    let cx = r.x + hw
    let cy = r.y + hh
    let qx = absF(px - cx) - (hw - rad)
    let qy = absF(py - cy) - (hh - rad)
    let maxQ = if (qx > qy) { qx } else { qy }
    let minQ = if (qx > 0.0) { qx } else { 0.0 }
    let minQ2 = if (qy > 0.0) { qy } else { 0.0 }
    let inside = if (maxQ < 0.0) { maxQ } else { 0.0 }
    inside + sqrt(minQ * minQ + minQ2 * minQ2) - rad
}

func overlap1D(a0: Float64, a1: Float64, b0: Float64, b1: Float64): Float64 {
    let lo = if (a0 > b0) { a0 } else { b0 }
    let hi = if (a1 < b1) { a1 } else { b1 }
    if (hi <= lo) { 0.0 } else { hi - lo }
}

func lerp(a: Float64, b: Float64, t: Float64): Float64 {
    a + (b - a) * t
}

func maxInt(a: Int64, b: Int64): Int64 { if (a > b) { a } else { b } }
func minInt(a: Int64, b: Int64): Int64 { if (a < b) { a } else { b } }
func maxF(a: Float64, b: Float64): Float64 { if (a > b) { a } else { b } }
func minF(a: Float64, b: Float64): Float64 { if (a < b) { a } else { b } }

func isCapButt(c: LineCap): Bool { match (c) { case ButtCap => true; case _ => false } }
func isCapRound(c: LineCap): Bool { match (c) { case RoundCap => true; case _ => false } }
func isCapSquare(c: LineCap): Bool { match (c) { case SquareCap => true; case _ => false } }
func isJoinRound(j: LineJoin): Bool { match (j) { case RoundJoin => true; case _ => false } }
