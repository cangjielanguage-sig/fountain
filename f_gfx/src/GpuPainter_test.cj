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

@When[os == "Windows"]
func expectedGpuBackendName(): String {
    "opengl-wgl"
}

@When[os != "Windows"]
func expectedGpuBackendName(): String {
    "opengl-es-3"
}

@Test
public class EglGlesBackendTest {
    @TestCase
    public func eglHardwareRenderMatchesCpu(): Unit {
        if (!EglGlesRenderer.isAvailable()) {
            println("SKIP eglHardwareRenderMatchesCpu: libEGL/libGLESv2 不可用")
            return
        }
        let renderer = EglGlesRenderer()
        let canvas = Canvas()
        canvas.fillRect(Rect(0.0, 0.0, 20.0, 10.0), Brush.solid(Color(1.0, 0.0, 0.0)))
        let blue = Bitmap(2, 2)
        blue.fill(Rgba8(0, 0, 255, alpha: 255))
        canvas.drawImage(blue, Rect(5.0, 5.0, 10.0, 10.0))
        let scene = canvas.build()
        let cpu = Bitmap(40, 30)
        let gpu = Bitmap(40, 30)
        let _ = CpuRasterizer().render(scene, cpu)
        let stats = renderer.render(scene, gpu)
        if (stats.degraded) {
            throw GfxException(Unsupported, "EGL 降级：" + renderer.failureText())
        }
        @Assert(!stats.degraded && stats.pixelsDrawn > 0)
        @Assert(renderer.backendName() == expectedGpuBackendName())
        @Assert(renderer.versionString().size > 0)
        // 纯色与图片区域像素与 CPU 光栅器一致
        let c1 = cpu.pixel(10, 4)
        let g1 = gpu.pixel(10, 4)
        @Assert(g1.red > 250u8 && g1.green < 5u8 && g1.blue < 5u8 && g1.alpha == 255u8)
        @Assert(c1.red == g1.red && c1.green == g1.green && c1.blue == g1.blue && c1.alpha == g1.alpha)
        let c2 = cpu.pixel(10, 10)
        let g2 = gpu.pixel(10, 10)
        @Assert(g2.blue > 250u8 && g2.red < 5u8)
        @Assert(c2.red == g2.red && c2.green == g2.green && c2.blue == g2.blue && c2.alpha == g2.alpha)
        // 透明区域保持透明
        @Assert(gpu.pixel(35, 25).alpha == 0u8)
        // 裁剪批次在 FBO 上生效
        let clipCanvas = Canvas()
        clipCanvas.pushClipRect(Rect(0.0, 0.0, 10.0, 10.0))
        clipCanvas.fillRect(Rect(0.0, 0.0, 40.0, 40.0), Brush.solid(Color(0.0, 1.0, 0.0)))
        clipCanvas.popClip()
        let clipScene = clipCanvas.build()
        let clipOut = Bitmap(40, 40)
        let clipStats = renderer.render(clipScene, clipOut)
        @Assert(!clipStats.degraded)
        @Assert(clipOut.pixel(5, 5).green > 250u8 && clipOut.pixel(20, 20).alpha == 0u8)
        // 连续两次渲染（资源可重复创建/释放）
        let repeatOut = Bitmap(40, 30)
        let stats2 = renderer.render(scene, repeatOut)
        @Assert(!stats2.degraded && repeatOut.pixel(10, 4).red > 250u8)
        renderer.close()
    }

    @TestCase
    public func webGpuEncoderProducesWgslAndBuffers(): Unit {
        let canvas = Canvas()
        canvas.fillRect(Rect(2.0, 3.0, 10.0, 5.0), Brush.solid(Color(1.0, 0.5, 0.0, alpha: 0.5)))
        let small = Bitmap(1, 1)
        small.fill(Rgba8(10, 20, 30, alpha: 255))
        canvas.drawImage(small, Rect(0.0, 0.0, 4.0, 4.0))
        let frame = WebGpuEncoder().encode(canvas.build())
        @Assert(frame.shaderSource.contains("@vertex") && frame.shaderSource.contains("@fragment"))
        @Assert(frame.shaderSource.contains("@group(0) @binding(0) var<uniform> u: Uniforms"))
        @Assert(frame.draws.size == 2)
        let d0 = frame.draws[0]
        @Assert(d0.vertexCount() == 4 && d0.indices.size == 6)
        @Assert(d0.vertices.size == 32 && d0.indices[0] == 0u32)
        @Assert(d0.vertices[0] == Float32(2.0) && d0.vertices[1] == Float32(3.0))
        @Assert(d0.vertices[4] == Float32(1.0) && d0.vertices[7] == Float32(0.5))
        @Assert(d0.texture.isNone())
        let d1 = frame.draws[1]
        @Assert(d1.texture.isSome() && d1.vertexCount() == 4)
        @Assert(frame.stats.totalVertices >= 8)
        let empty = WebGpuEncoder().encode(DrawScene(Array<DrawCommand>()))
        @Assert(empty.draws.size == 0 && empty.bounds.isNone())
    }
}
