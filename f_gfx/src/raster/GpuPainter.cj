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

import std.collection.ArrayList
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

/** GPU 顶点（屏幕坐标 + 纹理坐标 + RGBA 颜色）。 */
public struct GpuVertex {
    public let x: Float64
    public let y: Float64
    public let u: Float64
    public let v: Float64
    public let r: Float64
    public let g: Float64
    public let b: Float64
    public let a: Float64

    public init(x: Float64, y: Float64, u!: Float64 = 0.0, v!: Float64 = 0.0,
        color!: Color = Color(1.0, 1.0, 1.0)) {
        this.x = x
        this.y = y
        this.u = u
        this.v = v
        this.r = color.red
        this.g = color.green
        this.b = color.blue
        this.a = color.alpha
    }
}

/** 一条 GPU 绘制批次：四边形/路径近似顶点 + 三角索引 + 可选纹理。 */
public class GpuDrawBatch {
    public let kind: String
    public let vertices: Array<GpuVertex>
    public let indices: Array<Int32>
    public let texture: Option<Bitmap>
    public let bounds: Rect
    public let opacity: Float64
    public let clip: Option<Rect>

    public init(kind: String, vertices: Array<GpuVertex>, indices: Array<Int32>,
        texture!: Option<Bitmap> = None, bounds!: Rect = Rect(0.0, 0.0, 0.0, 0.0), opacity!: Float64 = 1.0,
        clip!: Option<Rect> = None) {
        this.kind = kind
        this.vertices = vertices
        this.indices = indices
        this.texture = texture
        this.bounds = bounds
        this.opacity = opacity
        this.clip = clip
    }
}

public class GpuBatchStats {
    public var rects: Int64 = 0
    public var roundedRects: Int64 = 0
    public var paths: Int64 = 0
    public var images: Int64 = 0
    public var texts: Int64 = 0
    public var shadows: Int64 = 0
    public var layers: Int64 = 0
    public var totalVertices: Int64 = 0
    public var totalIndices: Int64 = 0

    public init() {}
}

public class GpuEncodedScene {
    public let batches: Array<GpuDrawBatch>
    public let stats: GpuBatchStats
    public let bounds: Option<Rect>

    public init(batches: Array<GpuDrawBatch>, stats: GpuBatchStats, bounds: Option<Rect>) {
        this.batches = batches
        this.stats = stats
        this.bounds = bounds
    }
}

/** 批次编码器：把 DrawScene 转成 GPU 可直接上传的顶点/索引批次（CPU 光栅器仍为当前渲染后端）。 */
public class GpuCommandEncoder {
    var currentClip: Option<Rect> = None
    let clipStack = ArrayList<Option<Rect>>()

    public init() {}

    public func encode(scene: DrawScene): GpuEncodedScene {
        let batches = ArrayList<GpuDrawBatch>()
        let stats = GpuBatchStats()
        let boundsAcc = ArrayList<Rect>()
        this.currentClip = None
        this.clipStack.clear()
        for (cmd in scene.commands) {
            match (cmd.kind) {
                case PushClipRect =>
                    this.clipStack.add(this.currentClip)
                    let r = match (cmd.clipRect) { case Some(x) => Some(x); case None => cmd.rect }
                    if (r.isSome()) { this.currentClip = r }
                case PushClipPath =>
                    this.clipStack.add(this.currentClip)
                    match (cmd.clipPath) {
                        case Some(p) => match (p.bounds()) { case Some(b) => this.currentClip = Some(b); case None => () }
                        case None => ()
                    }
                case PopClip =>
                    if (this.clipStack.size > 0) {
                        this.currentClip = this.clipStack.remove(at: this.clipStack.size - 1)
                    }
                case _ => this.encodeCommand(cmd, batches, stats, boundsAcc, 1.0)
            }
        }
        var totalBounds: Option<Rect> = None
        for (r in boundsAcc) {
            match (totalBounds) {
                case Some(cur) => totalBounds = Some(unionRect(cur, r))
                case None => totalBounds = Some(r)
            }
        }
        GpuEncodedScene(batches.toArray(), stats, totalBounds)
    }

    func encodeCommand(cmd: DrawCommand, batches: ArrayList<GpuDrawBatch>, stats: GpuBatchStats,
        boundsAcc: ArrayList<Rect>, parentOpacity: Float64): Unit {
        let op = parentOpacity * cmd.opacity
        match (cmd.kind) {
            case FillRect =>
                match (cmd.rect) {
                    case Some(r) => this.addQuad("rect", r, brushColor(cmd.brush), None, op, batches, stats, boundsAcc)
                    case None => ()
                }
            case FillRoundedRect =>
                match (cmd.rect) {
                    case Some(r) =>
                        if (cmd.radius > 0.0) {
                            encodeRoundedRect(this, r, cmd.radius, brushColor(cmd.brush), op, batches, stats, boundsAcc)
                        } else {
                            this.addQuad("roundedRect", r, brushColor(cmd.brush), None, op, batches, stats, boundsAcc)
                        }
                    case None => ()
                }
            case FillPath =>
                match (cmd.path) {
                    case Some(p) =>
                        encodeFillPath(this, p, brushColor(cmd.brush), op, batches, stats, boundsAcc)
                    case None => ()
                }
            case StrokePath =>
                match (cmd.path) {
                    case Some(p) =>
                        encodeStrokePath(this, p, cmd.strokeWidth, brushColor(cmd.brush), op, batches, stats, boundsAcc)
                    case None => ()
                }
            case DrawImage =>
                let dst: Option<Rect> = match (cmd.dstRect) {
                    case Some(r) => Some(r)
                    case None => match (cmd.image) {
                        case Some(img) => Some(Rect(0.0, 0.0, Float64(img.width), Float64(img.height)))
                        case None => None
                    }
                }
                match (dst) {
                    case Some(r) => this.addQuad("image", r, Color(1.0, 1.0, 1.0), cmd.image, op, batches, stats, boundsAcc)
                    case None => ()
                }
            case DrawTextRun =>
                match (cmd.textRun) {
                    case Some(run) =>
                        var emitted = 0
                        for (g in run.glyphs) {
                            match (g.bitmap) {
                                case Some(b) =>
                                    let r = Rect(g.x, g.y, Float64(b.width), Float64(b.height))
                                    this.addQuad("text", r, run.color, Some(b), op, batches, stats, boundsAcc)
                                    emitted += 1
                                case None => ()
                            }
                        }
                        if (emitted == 0) {
                            match (cmd.bounds()) {
                                case Some(b) => this.addQuad("text", b, run.color, None, op, batches, stats, boundsAcc)
                                case None => ()
                            }
                        }
                    case None => ()
                }
            case DrawShadow =>
                match (cmd.bounds()) {
                    case Some(b) =>
                        this.addQuad("shadow", b, Color(0.0, 0.0, 0.0, alpha: 0.4), None, op, batches, stats, boundsAcc)
                        stats.shadows += 1
                    case None => ()
                }
            case DrawGlass =>
                match (cmd.rect) {
                    case Some(r) =>
                        let col = match (cmd.glass) { case Some(g) => g.tint; case None => Color(1.0, 1.0, 1.0, alpha: 0.5) }
                        this.addQuad("glass", r, col, None, op, batches, stats, boundsAcc)
                    case None => ()
                }
            case DrawEffectGroup =>
                stats.layers += 1
                match (cmd.effect) {
                    case Some(eff) =>
                        boundsAcc.add(eff.rect)
                        for (child in eff.children) { this.encodeCommand(child, batches, stats, boundsAcc, op) }
                    case None => ()
                }
            case TransformGroup =>
                stats.layers += 1
                match (cmd.groupTransform) {
                    case Some(g) =>
                        let b = g.transform.apply(g.rect)
                        boundsAcc.add(b)
                        for (child in g.children) { this.encodeCommand(child, batches, stats, boundsAcc, op * g.opacity) }
                    case None => ()
                }
            case PushClipRect | PushClipPath | PopClip | PushLayer | PopLayer => ()
        }
    }

    func addQuad(kind: String, rIn: Rect, color: Color, texture: Option<Bitmap>, opacity: Float64,
        batches: ArrayList<GpuDrawBatch>, stats: GpuBatchStats, boundsAcc: ArrayList<Rect>): Unit {
        let r = rIn.normalized()
        let v = [
            GpuVertex(r.x, r.y, u: 0.0, v: 0.0, color: color),
            GpuVertex(r.x + r.width, r.y, u: 1.0, v: 0.0, color: color),
            GpuVertex(r.x + r.width, r.y + r.height, u: 1.0, v: 1.0, color: color),
            GpuVertex(r.x, r.y + r.height, u: 0.0, v: 1.0, color: color)
        ]
        let idx: Array<Int32> = [0, 1, 2, 2, 3, 0]
        this.addBatch(kind, v, idx, texture, r, opacity, batches, stats, boundsAcc)
    }

    public func addBatch(kind: String, vertices: Array<GpuVertex>, indices: Array<Int32>, texture: Option<Bitmap>,
        bounds: Rect, opacity: Float64, batches: ArrayList<GpuDrawBatch>, stats: GpuBatchStats,
        boundsAcc: ArrayList<Rect>): Unit {
        if (vertices.size == 0 || indices.size == 0) { return }
        batches.add(GpuDrawBatch(kind, vertices, indices, texture: texture, bounds: bounds, opacity: opacity,
            clip: this.currentClip))
        boundsAcc.add(bounds)
        stats.totalVertices += vertices.size
        stats.totalIndices += indices.size
        match (kind) {
            case "rect" => stats.rects += 1
            case "roundedRect" => stats.roundedRects += 1
            case "path" => stats.paths += 1
            case "image" => stats.images += 1
            case "text" => stats.texts += 1
            case _ => ()
        }
    }
}

func brushColor(brushOpt: Option<Brush>): Color {
    match (brushOpt) {
        case Some(b) => b.colorAt(Point2(0.0, 0.0))
        case None => Color.BLACK
    }
}

func unionRect(a: Rect, b: Rect): Rect {
    let x0 = gpuMin(a.x, b.x)
    let y0 = gpuMin(a.y, b.y)
    let x1 = gpuMax(a.x + a.width, b.x + b.width)
    let y1 = gpuMax(a.y + a.height, b.y + b.height)
    Rect(x0, y0, x1 - x0, y1 - y0)
}

func gpuMin(a: Float64, b: Float64): Float64 { if (a < b) { a } else { b } }
func gpuMax(a: Float64, b: Float64): Float64 { if (a > b) { a } else { b } }
