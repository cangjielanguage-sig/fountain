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
import std.math.*
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

/** 批量渲染后端：消费 GpuCommandEncoder 的三角批次，在 CPU 离屏位图上执行三角形/纹理/颜色/裁剪光栅化（与硬件 GPU 后端共享同一批次输入）。 */
public class GpuBatchRasterizer <: Painter {
    public init() {}

    public func render(scene: DrawScene, target: Bitmap): RenderStats {
        let stats = RenderStats()
        let encoded = GpuCommandEncoder().encode(scene)
        stats.commands = encoded.batches.size
        for (batch in encoded.batches) {
            this.rasterBatch(batch, target, stats)
        }
        stats
    }

    public func renderDirty(scene: DrawScene, target: Bitmap, dirty: Rect): RenderStats {
        let stats = this.render(scene, target)
        stats.dirtyArea = Int64(max(0.0, dirty.width) * max(0.0, dirty.height))
        stats
    }

    func rasterBatch(batch: GpuDrawBatch, target: Bitmap, stats: RenderStats): Unit {
        let v = batch.vertices
        if (v.size < 3 || batch.indices.size < 3) { return }
        var clipX0: Int64 = 0
        var clipY0: Int64 = 0
        var clipX1 = target.width
        var clipY1 = target.height
        match (batch.clip) {
            case Some(c) =>
                clipX0 = gpuMaxI(clipX0, Int64(floor(c.x)))
                clipY0 = gpuMaxI(clipY0, Int64(floor(c.y)))
                clipX1 = gpuMinI(clipX1, Int64(ceil(c.x + c.width)))
                clipY1 = gpuMinI(clipY1, Int64(ceil(c.y + c.height)))
            case None => ()
        }
        var ti = 0
        while (ti + 2 < batch.indices.size) {
            let i0 = Int64(batch.indices[ti])
            let i1 = Int64(batch.indices[ti + 1])
            let i2 = Int64(batch.indices[ti + 2])
            ti += 3
            if (i0 < 0 || i1 < 0 || i2 < 0 || i0 >= v.size || i1 >= v.size || i2 >= v.size) { continue }
            let a = v[i0]
            let b = v[i1]
            let c = v[i2]
            let denom = (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
            if (abs(denom) < 1e-9) { continue }
            let minXF = gpuMinF(a.x, gpuMinF(b.x, c.x))
            let maxXF = gpuMaxF(a.x, gpuMaxF(b.x, c.x))
            let minYF = gpuMinF(a.y, gpuMinF(b.y, c.y))
            let maxYF = gpuMaxF(a.y, gpuMaxF(b.y, c.y))
            let minX = gpuMaxI(clipX0, Int64(floor(minXF)))
            let maxX = gpuMinI(clipX1, Int64(ceil(maxXF)))
            let minY = gpuMaxI(clipY0, Int64(floor(minYF)))
            let maxY = gpuMinI(clipY1, Int64(ceil(maxYF)))
            for (y in minY..maxY) {
                let py = Float64(y) + 0.5
                for (x in minX..maxX) {
                    let px = Float64(x) + 0.5
                    let w0 = ((b.y - c.y) * (px - c.x) + (c.x - b.x) * (py - c.y)) / denom
                    let w1 = ((c.y - a.y) * (px - c.x) + (a.x - c.x) * (py - c.y)) / denom
                    let w2 = 1.0 - w0 - w1
                    if (w0 < -1e-6 || w1 < -1e-6 || w2 < -1e-6) { continue }
                    var r = w0 * a.r + w1 * b.r + w2 * c.r
                    var g = w0 * a.g + w1 * b.g + w2 * c.g
                    var bl = w0 * a.b + w1 * b.b + w2 * c.b
                    var al = w0 * a.a + w1 * b.a + w2 * c.a
                    match (batch.texture) {
                        case Some(tex) =>
                            let u = w0 * a.u + w1 * b.u + w2 * c.u
                            let vv = w0 * a.v + w1 * b.v + w2 * c.v
                            let tx = gpuMaxI(0, gpuMinI(tex.width - 1, Int64(floor(gpuClamp01(u) * Float64(tex.width)))))
                            let ty = gpuMaxI(0, gpuMinI(tex.height - 1, Int64(floor(gpuClamp01(vv) * Float64(tex.height)))))
                            let tp = tex.pixel(tx, ty)
                            r *= Float64(tp.red) / 255.0
                            g *= Float64(tp.green) / 255.0
                            bl *= Float64(tp.blue) / 255.0
                            al *= Float64(tp.alpha) / 255.0
                        case None => ()
                    }
                    al *= batch.opacity
                    if (al <= 0.0005) { continue }
                    this.blendPixel(target, x, y, r, g, bl, al)
                    stats.pixelsDrawn += 1
                }
            }
        }
    }

    func blendPixel(target: Bitmap, x: Int64, y: Int64, sr: Float64, sg: Float64, sb: Float64, sa: Float64): Unit {
        let dst = target.pixel(x, y)
        let da = Float64(dst.alpha) / 255.0
        if (sa >= 0.999 && da <= 0.0001) {
            target.setPixel(x, y, Rgba8(UInt8(round(gpuClamp01(sr) * 255.0)), UInt8(round(gpuClamp01(sg) * 255.0)),
                UInt8(round(gpuClamp01(sb) * 255.0)), alpha: 255))
            return
        }
        let outA = sa + da * (1.0 - sa)
        if (outA <= 1e-6) { return }
        let dr = Float64(dst.red) / 255.0
        let dg = Float64(dst.green) / 255.0
        let db = Float64(dst.blue) / 255.0
        let or = (sr * sa + dr * da * (1.0 - sa)) / outA
        let og = (sg * sa + dg * da * (1.0 - sa)) / outA
        let ob = (sb * sa + db * da * (1.0 - sa)) / outA
        target.setPixel(x, y, Rgba8(UInt8(round(gpuClamp01(or) * 255.0)), UInt8(round(gpuClamp01(og) * 255.0)),
            UInt8(round(gpuClamp01(ob) * 255.0)), alpha: UInt8(round(gpuClamp01(outA) * 255.0))))
    }
}

func gpuClamp01(v: Float64): Float64 { if (v < 0.0) { 0.0 } else if (v > 1.0) { 1.0 } else { v } }
func gpuMinI(a: Int64, b: Int64): Int64 { if (a < b) { a } else { b } }
func gpuMaxI(a: Int64, b: Int64): Int64 { if (a > b) { a } else { b } }
func gpuMinF(a: Float64, b: Float64): Float64 { if (a < b) { a } else { b } }
func gpuMaxF(a: Float64, b: Float64): Float64 { if (a > b) { a } else { b } }
