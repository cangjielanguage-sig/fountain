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

import std.math.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*
import fountain::f_gfx.raster.*

@Test
public class TransformGroupTest {
    func redRectCanvas(): Canvas {
        let c = Canvas()
        c.fillRect(Rect(0.0, 0.0, 10.0, 10.0), Brush.solid(Color(1.0, 0.0, 0.0)))
        c
    }

    @TestCase
    public func translateScaleRotateGroup(): Unit {
        // 平移
        let c1 = Canvas()
        let child = redRectCanvas().commandsSnapshot()
        c1.transformGroup(Rect(0.0, 0.0, 10.0, 10.0), Transform2D.translate(20.0, 30.0), child)
        let bmp1 = Bitmap(60, 60)
        CpuRasterizer().render(c1.build(), bmp1)
        let hit = bmp1.pixel(25, 35)
        @Assert(hit.red > 200u8 && hit.alpha > 200u8)
        @Assert(bmp1.pixel(5, 5).alpha == 0u8)

        // 缩放 2 倍
        let c2 = Canvas()
        c2.transformGroup(Rect(0.0, 0.0, 10.0, 10.0), Transform2D.scale(2.0, 2.0), child)
        let bmp2 = Bitmap(40, 40)
        CpuRasterizer().render(c2.build(), bmp2)
        @Assert(bmp2.pixel(15, 15).red > 200u8 && bmp2.pixel(15, 15).alpha > 200u8)
        @Assert(bmp2.pixel(25, 25).alpha == 0u8)

        // 旋转 90 度 + 平移：20x10 矩形绕原点旋转后中心位于 (25,20)
        let wide = Canvas()
        wide.fillRect(Rect(0.0, 0.0, 20.0, 10.0), Brush.solid(Color(0.0, 0.0, 1.0)))
        let mat = Transform2D.rotate(Float64.getPI() / 2.0).then(Transform2D.translate(30.0, 10.0))
        let c3 = Canvas()
        c3.transformGroup(Rect(0.0, 0.0, 20.0, 10.0), mat, wide.commandsSnapshot())
        let bmp3 = Bitmap(60, 60)
        CpuRasterizer().render(c3.build(), bmp3)
        let rotHit = bmp3.pixel(25, 20)
        @Assert(rotHit.blue > 200u8 && rotHit.alpha > 200u8)
        @Assert(bmp3.pixel(5, 5).alpha == 0u8)
    }

    @TestCase
    public func groupOpacityAndSingularTransform(): Unit {
        let c = Canvas()
        c.transformGroup(Rect(0.0, 0.0, 10.0, 10.0), Transform2D.translate(10.0, 10.0),
            redRectCanvas().commandsSnapshot(), opacity: 0.5)
        let bmp = Bitmap(40, 40)
        CpuRasterizer().render(c.build(), bmp)
        let px = bmp.pixel(15, 15)
        @Assert(px.red > 200u8 && px.alpha > 80u8 && px.alpha < 180u8)

        // 奇异矩阵安全跳过
        let c2 = Canvas()
        c2.transformGroup(Rect(0.0, 0.0, 10.0, 10.0), Transform2D.scale(0.0, 0.0),
            redRectCanvas().commandsSnapshot())
        let bmp2 = Bitmap(20, 20)
        CpuRasterizer().render(c2.build(), bmp2)
        @Assert(bmp2.pixel(5, 5).alpha == 0u8)
        // Transform2D 基础运算（复用既有几何类型）
        let t = Transform2D.translate(5.0, 6.0).then(Transform2D.scale(2.0, 2.0))
        let p = t.apply(Point2(1.0, 2.0))
        @Assert(p.x == 12.0 && p.y == 16.0)
        @Assert(t.inverse().isSome())
    }
}
