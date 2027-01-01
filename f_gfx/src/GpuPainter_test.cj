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
        @Assert(enc.stats.totalVertices == 20 && enc.stats.totalIndices == 30)
        let b = enc.bounds.getOrThrow()
        @Assert(b.x <= 0.0 && b.y <= 0.0 && b.x + b.width >= 40.0 && b.y + b.height >= 30.0)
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
