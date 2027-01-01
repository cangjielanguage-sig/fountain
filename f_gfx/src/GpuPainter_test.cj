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
package fountain::f_gfx

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*
import fountain::f_gfx.raster.*
import fountain::f_gfx.shapes.*

@Test
public class GpuPainterTest {
    @TestCase
    public func encodeSceneBatchesAndStats(): Unit {
        let canvas = Canvas()
        canvas.fillRect(Rect(0.0, 0.0, 20.0, 10.0), Brush.solid(Color(1.0, 0.0, 0.0)))
        canvas.fillRoundedRect(Rect(10.0, 5.0, 30.0, 20.0), 4.0, Brush.solid(Color(0.0, 1.0, 0.0)))
        canvas.strokePath(roundedRect(0.0, 0.0, 12.0, 12.0, 2.0), Brush.solid(Color(0.0, 0.0, 1.0)), width: 2.0)
        let bmp = Bitmap(2, 2)
        canvas.drawImage(bmp, Rect(5.0, 5.0, 2.0, 2.0))
        let glyphBmp = Bitmap(2, 2)
        let run = TextRun([TextGlyph(bitmap: Some(glyphBmp), x: 30.0, y: 30.0, advance: 4.0)], color: Color.BLACK)
        canvas.drawText(run)
        let scene = canvas.build()
        let enc = GpuCommandEncoder().encode(scene)
        @Assert(enc.batches.size == 5)
        @Assert(enc.stats.rects == 1 && enc.stats.roundedRects == 1 && enc.stats.paths == 1)
        @Assert(enc.stats.images == 1 && enc.stats.texts == 1)
        var roundedVerts = 0
        var pathVerts = 0
        for (b in enc.batches) {
            if (b.kind == "roundedRect") { roundedVerts = b.vertices.size }
            if (b.kind == "path") { pathVerts = b.vertices.size }
            @Assert(b.indices.size % 3 == 0 && b.indices.size > 0)
        }
        @Assert(roundedVerts >= 17)
        @Assert(pathVerts >= 3)
        @Assert(enc.stats.totalVertices > 20 && enc.stats.totalIndices > 30)
        let eb = enc.bounds.getOrThrow()
        @Assert(eb.x <= 0.0 && eb.y <= 0.0 && eb.x + eb.width >= 40.0 && eb.y + eb.height >= 30.0)
        // 第二后端（批次光栅器）与 CPU 光栅器在纯色/图片区域一致
        let sc2 = Canvas()
        sc2.fillRect(Rect(0.0, 0.0, 20.0, 10.0), Brush.solid(Color(1.0, 0.0, 0.0)))
        let blue = Bitmap(2, 2)
        blue.fill(Rgba8(0, 0, 255, alpha: 255))
        sc2.drawImage(blue, Rect(5.0, 5.0, 10.0, 10.0))
        let scene2 = sc2.build()
        let outCpu = Bitmap(40, 20)
        let outGpu = Bitmap(40, 20)
        let _ = CpuRasterizer().render(scene2, outCpu)
        let gpuStats = GpuBatchRasterizer().render(scene2, outGpu)
        @Assert(gpuStats.pixelsDrawn > 0)
        let pCpu = outCpu.pixel(10, 4)
        let pGpu = outGpu.pixel(10, 4)
        @Assert(pCpu.red == pGpu.red && pCpu.green == pGpu.green && pCpu.blue == pGpu.blue &&
            pCpu.alpha == pGpu.alpha)
        let qCpu = outCpu.pixel(10, 10)
        let qGpu = outGpu.pixel(10, 10)
        @Assert(qGpu.blue > 200u8 && qGpu.red < 50u8)
        @Assert(qCpu.blue == qGpu.blue && qCpu.red == qGpu.red)
        // 裁剪批次
        let scClip = Canvas()
        scClip.pushClipRect(Rect(0.0, 0.0, 10.0, 10.0))
        scClip.fillRect(Rect(0.0, 0.0, 40.0, 40.0), Brush.solid(Color(0.0, 1.0, 0.0)))
        scClip.popClip()
        let encClip = GpuCommandEncoder().encode(scClip.build())
        @Assert(encClip.batches.size == 1 && encClip.batches[0].clip.isSome())
        let outClip = Bitmap(40, 40)
        let _ = GpuBatchRasterizer().render(scClip.build(), outClip)
        @Assert(outClip.pixel(5, 5).green > 200u8 && outClip.pixel(20, 20).alpha == 0u8)
        // 空场景
        let empty = GpuCommandEncoder().encode(DrawScene(Array<DrawCommand>()))
        @Assert(empty.batches.size == 0 && empty.bounds.isNone())
        // 组合子递归编码
        let c2 = Canvas()
        let inner = Canvas()
        inner.fillRect(Rect(0.0, 0.0, 4.0, 4.0), Brush.solid(Color.BLACK))
        let group = TransformGroupSpec(Rect(0.0, 0.0, 4.0, 4.0), Transform2D.translate(10.0, 10.0),
            children: inner.commandsSnapshot())
        c2.addCommand(TransformGroup, rect: Some(Rect(0.0, 0.0, 4.0, 4.0)), groupTransform: Some(group))
        let enc2 = GpuCommandEncoder().encode(c2.build())
        @Assert(enc2.stats.layers == 1 && enc2.stats.rects == 1 && enc2.batches.size == 1)
    }
}
