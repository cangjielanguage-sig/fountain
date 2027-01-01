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
package fountain::f_gfx.geom

import std.math.*
import std.unittest.*
import std.unittest.testmacro.*

func near(a: Float64, b: Float64, eps!: Float64 = 1e-6): Bool {
    absF(a - b) <= eps
}

func distPointToSegment(p: Point2, a: Point2, b: Point2): Float64 {
    let dx = b.x - a.x
    let dy = b.y - a.y
    let len2 = dx * dx + dy * dy
    if (len2 <= 1e-18) {
        return sqrt((p.x - a.x) * (p.x - a.x) + (p.y - a.y) * (p.y - a.y))
    }
    var t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2
    if (t < 0.0) { t = 0.0 }
    if (t > 1.0) { t = 1.0 }
    let cx = a.x + dx * t
    let cy = a.y + dy * t
    sqrt((p.x - cx) * (p.x - cx) + (p.y - cy) * (p.y - cy))
}

func distToPolyline(p: Point2, pts: Array<Point2>): Float64 {
    var best = Float64.Max
    for (i in 0..(pts.size - 1)) {
        let d = distPointToSegment(p, pts[i], pts[i + 1])
        if (d < best) { best = d }
    }
    best
}

@Test
public class GfxGeomTest {
    @TestCase
    public func unitsConversionsAndOps(): Unit {
        @Assert(near(100.vp.toPx(2.0).value, 200.0))
        @Assert(near(200.px.toVp(2.0).value, 100.0))
        @Assert(near(16.fp.toVp(1.5).value, 24.0))
        @Assert(near(180.deg.toRad().value, Float64.getPI()))
        @Assert(near(90.deg.toRad().value, Float64.getPI() / 2.0))
        @Assert(near((10.vp + 5.vp * 2).value, 20.0))
        @Assert(near((5.0.vp * 2.0).value, 10.0))
        @Assert(near(1.0.rad.toDeg().value, 180.0 / Float64.getPI()))
    }

    @TestCase
    public func rectAndTransform2D(): Unit {
        let r = Rect(10.0, 10.0, -4.0, -4.0).normalized()
        @Assert(near(r.x, 6.0) && near(r.y, 6.0) && near(r.width, 4.0) && near(r.height, 4.0))
        let u = Rect(0.0, 0.0, 10.0, 10.0).union(Rect(5.0, 5.0, 10.0, 10.0))
        @Assert(near(u.width, 15.0) && near(u.height, 15.0))
        let inter = Rect(0.0, 0.0, 10.0, 10.0).intersect(Rect(5.0, 5.0, 10.0, 10.0))
        match (inter) {
            case Some(x) => @Assert(near(x.x, 5.0) && near(x.width, 5.0))
            case None => @Assert(false)
        }
        @Assert(Rect(0.0, 0.0, 10.0, 10.0).contains(Point2(3.0, 4.0)))
        @Assert(!Rect(0.0, 0.0, 10.0, 10.0).contains(Point2(11.0, 4.0)))

        let t = Transform2D.rotate(Float64.getPI() / 2.0).then(Transform2D.translate(10.0, 0.0))
        let p = t.apply(Point2(1.0, 0.0))
        @Assert(near(p.x, 10.0, eps: 1e-6) && near(p.y, 1.0, eps: 1e-6))
        match (t.inverse()) {
            case Some(inv) =>
                let back = inv.apply(p)
                @Assert(near(back.x, 1.0) && near(back.y, 0.0))
            case None => @Assert(false)
        }
        let singular = Transform2D.scale(0.0, 0.0)
        match (singular.inverse()) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
    }

    @TestCase
    public func math3QuaternionAndMatrices(): Unit {
        let e0 = Euler(0.5, 0.3, -0.2)
        let q = Quaternion.fromEuler(e0.yaw, e0.pitch, e0.roll)
        let e1 = q.toEuler()
        @Assert(near(e1.yaw, e0.yaw, eps: 1e-6))
        @Assert(near(e1.pitch, e0.pitch, eps: 1e-6))
        @Assert(near(e1.roll, e0.roll, eps: 1e-6))

        let m = Mat4.translate(1.0, 2.0, 3.0)
        let p = m.transformPoint(Point3(4.0, 5.0, 6.0))
        @Assert(near(p.x, 5.0) && near(p.y, 7.0) && near(p.z, 9.0))
        let inv = m.inverse()
        match (inv) {
            case Some(im) =>
                let back = im.transformPoint(p)
                @Assert(near(back.x, 4.0) && near(back.y, 5.0) && near(back.z, 6.0))
            case None => @Assert(false)
        }
        let dot = Vec3(1.0, 0.0, 0.0).dot(Vec3(0.0, 1.0, 0.0))
        @Assert(near(dot, 0.0))
        let cross = Vec3(1.0, 0.0, 0.0).cross(Vec3(0.0, 1.0, 0.0))
        @Assert(near(cross.z, 1.0))
    }

    @TestCase
    public func planeRayAndFrustum(): Unit {
        let plane = Plane.fromPointNormal(Point3(0.0, 0.0, 0.0), Vec3(0.0, 0.0, 1.0))
        let ray = Ray(Point3(0.0, 0.0, 5.0), Vec3(0.0, 0.0, -1.0))
        match (ray.intersectPlane(plane)) {
            case Some(t) => @Assert(near(t, 5.0))
            case None => @Assert(false)
        }
        let parallel = Ray(Point3(0.0, 0.0, 5.0), Vec3(1.0, 0.0, 0.0))
        match (parallel.intersectPlane(plane)) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
        let view = Mat4.lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
        let proj = Mat4.perspective(60.0 * Float64.getPI() / 180.0, 1.0, 1.0, 10.0)
        let frustum = Frustum.fromViewProjection(proj * view)
        @Assert(frustum.containsPoint(Point3(0.0, 0.0, 0.0)))
        @Assert(!frustum.containsPoint(Point3(0.0, 0.0, 10.0)))
        let box = BoundingBox(Point3(-1.0, -1.0, -1.0), Point3(1.0, 1.0, 1.0))
        let merged = box.union(BoundingBox(Point3(0.0, 0.0, 0.0), Point3(2.0, 2.0, 2.0)))
        @Assert(near(merged.min.x, -1.0) && near(merged.max.x, 2.0))
    }

    @TestCase
    public func colorOperations(): Unit {
        let c = Color.fromRgba8(255, 128, 0, alpha: 255)
        let rgba = c.toRgba8()
        @Assert(rgba.red == 255 && rgba.alpha == 255)
        @Assert(rgba.green == 128)
        @Assert(rgba.blue == 0)
        @Assert(near(Color.RED.lerp(Color.BLUE, 0.0).red, 1.0))
        @Assert(near(Color.RED.lerp(Color.BLUE, 1.0).blue, 1.0))
        let clamped = Color(2.0, -1.0, 0.5)
        @Assert(near(clamped.red, 1.0) && near(clamped.green, 0.0))
        @Assert(near(c.withAlpha(0.25).alpha, 0.25))
    }

    @TestCase
    public func pathLineFlattenBoundsAndClose(): Unit {
        let p = Path.builder().moveTo(0.0, 0.0).lineTo(10.0, 0.0).build()
        let pts = p.flatten()
        @Assert(pts.size == 2)
        @Assert(near(pts[0].x, 0.0) && near(pts[1].x, 10.0))
        match (p.bounds()) {
            case Some(r) => @Assert(near(r.width, 10.0) && near(r.height, 0.0))
            case None => @Assert(false)
        }
        let empty = Path()
        @Assert(empty.isEmpty())
        match (empty.bounds()) {
            case Some(_) => @Assert(false)
            case None => @Assert(true)
        }
        let closed = Path.builder().moveTo(0.0, 0.0).lineTo(4.0, 0.0).lineTo(4.0, 3.0).close().build()
        let cp = closed.flatten()
        let last = cp[cp.size - 1]
        @Assert(near(last.x, 0.0) && near(last.y, 0.0))
        @Assert(cp.size == 4)
    }

    @TestCase
    public func pathCurveAdaptiveTolerance(): Unit {
        let path = Path.builder().moveTo(0.0, 0.0).cubicTo(2.0, 8.0, 8.0, 8.0, 10.0, 0.0).quadTo(12.0, 4.0, 14.0, 0.0).build()
        let coarse = path.flatten(tolerance: 0.5)
        let fine = path.flatten(tolerance: 0.1)
        @Assert(fine.size >= coarse.size)
        @Assert(near(coarse[0].x, 0.0) && near(coarse[0].y, 0.0))
        @Assert(near(coarse[coarse.size - 1].x, 14.0))
        @Assert(near(fine[fine.size - 1].y, 0.0))
        // 采样三次曲线验证扁平化误差不超过容差（以 0.5 容差检查，留出浮点余量）
        let cubicPts = Path.builder().moveTo(0.0, 0.0).cubicTo(2.0, 8.0, 8.0, 8.0, 10.0, 0.0).build().flatten(tolerance: 0.5)
        var maxErr = 0.0
        for (i in 0..=200) {
            let t = Float64(i) / 200.0
            let mt = 1.0 - t
            let x = 3.0 * mt * mt * t * 2.0 + 3.0 * mt * t * t * 8.0 + t * t * t * 10.0
            let y = 3.0 * mt * mt * t * 8.0 + 3.0 * mt * t * t * 8.0
            let d = distToPolyline(Point2(x, y), cubicPts)
            if (d > maxErr) { maxErr = d }
        }
        @Assert(maxErr <= 0.55)
    }

    @TestCase
    public func pathArcAndTransform(): Unit {
        let arc = Path.builder().arcTo(0.0, 0.0, 10.0, 10.0, 0.0, Float64.getPI()).build()
        let pts = arc.flatten(tolerance: 0.2)
        @Assert(pts.size >= 3)
        let first = pts[0]
        let last = pts[pts.size - 1]
        @Assert(near(first.x, 10.0, eps: 1e-4) && near(first.y, 0.0, eps: 1e-4))
        @Assert(near(last.x, -10.0, eps: 1e-4) && near(last.y, 0.0, eps: 1e-4))
        let top = arc.bounds()
        match (top) {
            case Some(r) => @Assert(r.height > 9.0 && r.width > 19.0)
            case None => @Assert(false)
        }
        let moved = Path.builder().moveTo(0.0, 0.0).lineTo(1.0, 0.0).build().transform(Transform2D.translate(5.0, 6.0))
        let mp = moved.flatten()
        @Assert(near(mp[1].x, 6.0) && near(mp[1].y, 6.0))
        var threw = false
        try {
            Path.builder().arcTo(0.0, 0.0, -1.0, 1.0, 0.0, 1.0)
        } catch (e: Exception) {
            threw = true
        }
        @Assert(threw)
    }
}
