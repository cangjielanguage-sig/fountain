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
package fountain::f_gfx.scene3d

import std.math.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*
import fountain::f_gfx.shapes.*
import fountain::f_gfx.raster.*

func nearS3(a: Float64, b: Float64, eps!: Float64 = 1e-5): Bool {
    absF(a - b) <= eps
}

func throwsInvalid3<T>(fn: () -> T): Bool {
    try {
        fn()
        false
    } catch (e: GfxException) {
        e.kind.toString() == "InvalidArgument"
    }
}

@Test
public class GfxScene3DTest {
    @TestCase
    public func cameraAndProjection(): Unit {
        @Assert(throwsInvalid3({ => Camera.perspective(60.0, 1.0, 0.0, 10.0) }))
        @Assert(throwsInvalid3({ => Camera.perspective(60.0, 1.0, 2.0, 2.0) }))
        let cam = Camera.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 1.0, 10.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let pIn = cam.viewProjection.transformVec4(0.0, 0.0, 0.0, 1.0)
        @Assert(pIn[2] / pIn[3] > -1.0 && pIn[2] / pIn[3] < 1.0)
        let ortho = Camera.orthographic(-2.0, 2.0, -2.0, 2.0, 1.0, 10.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let a = ortho.viewProjection.transformVec4(1.0, 0.0, 0.0, 1.0)
        let b = ortho.viewProjection.transformVec4(1.0, 0.0, -3.0, 1.0)
        @Assert(nearS3(a[0] / a[3], b[0] / b[3]))
        let orbitCam = cam.orbit(Point3(0.0, 0.0, 0.0), 5.0, 0.5, 0.3)
        @Assert(Vec3(orbitCam.eye.x, orbitCam.eye.y, orbitCam.eye.z).length() > 3.0)
    }

    @TestCase
    public func depthOcclusionAndOrtho(): Unit {
        let cam = Camera.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 0.5, 20.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let scene = Scene3D(camera: cam, viewportWidth: 64, viewportHeight: 64)
        let near = plane(Point3(-1.0, -1.0, 0.0), Vec3(2.0, 0.0, 0.0), Vec3(0.0, 2.0, 0.0))
            .withMaterial(Material(color: Color.RED, lighting: false))
        let far = plane(Point3(-1.0, -1.0, -1.0), Vec3(2.0, 0.0, 0.0), Vec3(0.0, 2.0, 0.0))
            .withMaterial(Material(color: Color.BLUE, lighting: false))
        scene.add(far)
        scene.add(near)
        let b = scene.renderToBitmap()
        let c = b.pixel(32, 32)
        @Assert(c.red > 230 && c.blue < 30 && c.alpha == 255)
    }

    @TestCase
    public func shadingAndWireframe(): Unit {
        let cam = Camera.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 0.5, 20.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let litScene = Scene3D(camera: cam, viewportWidth: 64, viewportHeight: 64)
            .setLightDirection(Vec3(0.5, 0.5, 1.0))
        litScene.add(sphere(Point3(0.0, 0.0, 0.0), 1.0, segmentsU: 24, segmentsV: 13).withMaterial(Material(color: Color(0.8, 0.8, 0.8), lighting: true)))
        let litBmp = litScene.renderToBitmap()
        var minR = 255
        var maxR = 0
        for (y in 0..64) {
            for (x in 0..64) {
                let p = litBmp.pixel(x, y)
                if (p.alpha == 255) {
                    if (Int64(p.red) < minR) { minR = Int64(p.red) }
                    if (Int64(p.red) > maxR) { maxR = Int64(p.red) }
                }
            }
        }
        @Assert(maxR > minR + 20)
        let unlitScene = Scene3D(camera: cam, viewportWidth: 64, viewportHeight: 64)
        unlitScene.add(sphere(Point3(0.0, 0.0, 0.0), 1.0, segmentsU: 12, segmentsV: 7).withMaterial(Material(color: Color(0.4, 0.6, 0.8), lighting: false)))
        let unlitBmp = unlitScene.renderToBitmap()
        var found = false
        for (y in 0..64) {
            for (x in 0..64) {
                let p = unlitBmp.pixel(x, y)
                if (p.alpha == 255 && p.red == quantize(0.4) && p.green == quantize(0.6) && p.blue == quantize(0.8)) {
                    found = true
                }
            }
        }
        @Assert(found)

        // 线框：面内部透明，边线有色
        let wireScene = Scene3D(camera: cam, viewportWidth: 64, viewportHeight: 64)
        wireScene.add(plane(Point3(-0.5, -0.5, 0.0), Vec3(1.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0)).withMaterial(Material(color: Color.RED, wireframe: true, lighting: false)))
        let wb = wireScene.renderToBitmap()
        @Assert(wb.countNonZeroPixels() > 0)
        // 取非对角线的内部点（世界 (0.2,-0.35)）投影后应为透明
        let clipP = cam.viewProjection.transformVec4(0.2, -0.35, 0.0, 1.0)
        let sx = Int64((clipP[0] / clipP[3] + 1.0) * 0.5 * 64.0)
        let sy = Int64((1.0 - clipP[1] / clipP[3]) * 0.5 * 64.0)
        @Assert(wb.pixel(sx, sy).alpha == 0)
    }

    @TestCase
    public func nodesLayersAndClipping(): Unit {
        let parent = Object3D.group()
        parent.localTransform = Mat4.translate(1.0, 0.0, 0.0)
        let child = Object3D.group()
        child.localTransform = Mat4.translate(0.0, 2.0, 0.0)
        parent.addChild(child)
        let pos = child.worldPosition()
        @Assert(nearS3(pos.x, 1.0) && nearS3(pos.y, 2.0) && nearS3(pos.z, 0.0))

        let cam = Camera.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 0.5, 20.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let scene = Scene3D(camera: cam, viewportWidth: 32, viewportHeight: 32)
        scene.layerMask = 1
        let obj = Object3D.fromMesh(plane(Point3(-1.0, -1.0, 0.0), Vec3(2.0, 0.0, 0.0), Vec3(0.0, 2.0, 0.0)).withMaterial(Material(color: Color.RED, lighting: false)))
        obj.layerMask = 2
        scene.addNode(obj)
        @Assert(scene.renderToBitmap().countNonZeroPixels() == 0)
        obj.layerMask = 1
        @Assert(scene.renderToBitmap().countNonZeroPixels() > 0)
        obj.visible = false
        @Assert(scene.renderToBitmap().countNonZeroPixels() == 0)
        obj.visible = true

        // 屏幕裁剪矩形
        let clipped = scene.renderToBitmap(clipRect: Some(Rect(0.0, 0.0, 16.0, 16.0)))
        @Assert(clipped.pixel(13, 13).alpha > 0)
        @Assert(clipped.pixel(18, 18).alpha == 0)

        // 组裁剪平面：对象平移到 z=1，裁剪 z<=0.5 应被裁掉
        let cam2 = Camera.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 0.5, 20.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let sc2 = Scene3D(camera: cam2, viewportWidth: 32, viewportHeight: 32)
        let obj2 = Object3D.fromMesh(plane(Point3(-1.0, -1.0, 0.0), Vec3(2.0, 0.0, 0.0), Vec3(0.0, 2.0, 0.0)).withMaterial(Material(color: Color.RED, lighting: false)))
        obj2.localTransform = Mat4.translate(0.0, 0.0, 1.0)
        obj2.clipPlanes.add(Plane.fromPointNormal(Point3(0.0, 0.0, 0.5), Vec3(0.0, 0.0, -1.0)))
        sc2.addNode(obj2)
        @Assert(sc2.renderToBitmap().countNonZeroPixels() == 0)
    }

    @TestCase
    public func pointsLinesSpritesAndTransparency(): Unit {
        let cam = Camera.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 0.5, 20.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let scene = Scene3D(camera: cam, viewportWidth: 64, viewportHeight: 64)
        scene.addPoints(Points([Point3(0.0, 0.0, 0.0)], material: Material(color: Color.RED, lighting: false)))
        @Assert(scene.renderToBitmap().countNonZeroPixels() > 0)

        let lineScene = Scene3D(camera: cam, viewportWidth: 64, viewportHeight: 64)
        lineScene.addLine(Line([Point3(-1.0, 0.0, 0.0), Point3(1.0, 0.0, 0.0)], material: Material(color: Color.GREEN, lighting: false)))
        @Assert(lineScene.renderToBitmap().countNonZeroPixels() > 0)

        let spriteScene = Scene3D(camera: cam, viewportWidth: 64, viewportHeight: 64)
        spriteScene.addSprite(Sprite(Point3(0.0, 0.0, 0.0), 1.0, 1.0, material: Material(color: Color.BLUE, lighting: false)))
        let sb = spriteScene.renderToBitmap()
        let count1 = sb.countNonZeroPixels()
        @Assert(count1 > 0)
        let camRot = Camera.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 0.5, 20.0)
            .orbit(Point3(0.0, 0.0, 0.0), 5.0, 0.7, 0.2)
        let spriteScene2 = Scene3D(camera: camRot, viewportWidth: 64, viewportHeight: 64)
        spriteScene2.addSprite(Sprite(Point3(0.0, 0.0, 0.0), 1.0, 1.0, material: Material(color: Color.BLUE, lighting: false)))
        let count2 = spriteScene2.renderToBitmap().countNonZeroPixels()
        @Assert(count2 > 0 && count2 > count1 / 2 && count2 < count1 * 2)

        // 半透明排序：远处红、近处蓝，蓝应叠在红之上
        let tr = Scene3D(camera: cam, viewportWidth: 64, viewportHeight: 64)
        let far = plane(Point3(-1.0, -1.0, -1.0), Vec3(2.0, 0.0, 0.0), Vec3(0.0, 2.0, 0.0)).withMaterial(Material(color: Color(1.0, 0.0, 0.0, alpha: 0.5), lighting: false))
        let near = plane(Point3(-1.0, -1.0, 0.0), Vec3(2.0, 0.0, 0.0), Vec3(0.0, 2.0, 0.0)).withMaterial(Material(color: Color(0.0, 0.0, 1.0, alpha: 0.5), lighting: false))
        tr.add(far)
        tr.add(near)
        let tb = tr.renderToBitmap()
        let c = tb.pixel(32, 32)
        @Assert(c.blue > c.red)
        @Assert(c.alpha > 170 && c.alpha < 215)
    }

    @TestCase
    public func canvasIntegrationDirtyAndLimits(): Unit {
        let cam = Camera.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 0.5, 20.0)
            .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let scene = Scene3D(camera: cam, viewportWidth: 32, viewportHeight: 32)
        scene.add(plane(Point3(-1.0, -1.0, 0.0), Vec3(2.0, 0.0, 0.0), Vec3(0.0, 2.0, 0.0)).withMaterial(Material(color: Color.RED, lighting: false)))
        let c = Canvas()
        let _ = c.fillRect(Rect(0.0, 0.0, 4.0, 8.0), Brush.solid(Color.GREEN))
        let _ = c.draw(scene)
        let sc = c.build()
        let full = Bitmap(32, 32)
        CpuRasterizer().render(sc, full)
        @Assert(full.pixel(1, 1).green > 200)
        @Assert(full.countNonZeroPixels() > 20)

        // 2D 裁剪栈对 3D 图像生效
        let c2 = Canvas()
        let _ = c2.pushClipRect(Rect(10.0, 0.0, 8.0, 32.0))
        let _ = c2.draw(scene)
        let _ = c2.popClip()
        let clipped = Bitmap(32, 32)
        CpuRasterizer().render(c2.build(), clipped)
        @Assert(clipped.countNonZeroPixels() > 0)
        @Assert(clipped.pixel(12, 12).alpha > 0)
        @Assert(clipped.pixel(20, 16).alpha == 0)

        // 3D 脏区隔离：只重绘左侧 2D 区域，3D 像素不变
        let inc = full.clone()
        let c3 = Canvas()
        let _ = c3.fillRect(Rect(0.0, 0.0, 4.0, 8.0), Brush.solid(Color.BLUE))
        let _ = c3.draw(scene)
        CpuRasterizer().renderDirty(c3.build(), inc, Rect(0.0, 0.0, 4.0, 8.0))
        @Assert(inc.pixel(1, 1).blue > 200)
        @Assert(inc.pixel(20, 16).equalsPixel(full.pixel(20, 16)))

        // 离屏上限降级
        let lim = GfxLimits(maxOffscreenBytes: 100)
        let small = scene.renderToBitmap(limits: lim)
        @Assert(scene.lastDegraded)
        @Assert(small.width < 32 || small.height < 32)
    }
}

extend Rgba8 {
    public func equalsPixel(other: Rgba8): Bool {
        this.red == other.red && this.green == other.green && this.blue == other.blue && this.alpha == other.alpha
    }
}
