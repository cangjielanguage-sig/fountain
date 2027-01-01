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
import std.collection.ArrayList
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*
import fountain::f_gfx.shapes.*
import fountain::f_gfx.raster.*
import fountain::f_gfx.raster.Canvas

public class Camera {
    public let view: Mat4
    public let projection: Mat4
    public let viewProjection: Mat4
    public let eye: Point3
    public let right: Vec3
    public let up: Vec3
    public let forward: Vec3

    public init(view: Mat4, projection: Mat4, eye: Point3, right: Vec3, up: Vec3, forward: Vec3) {
        this.view = view
        this.projection = projection
        this.viewProjection = projection * view
        this.eye = eye
        this.right = right
        this.up = up
        this.forward = forward
    }

    public static func perspective(fovYRad: Float64, aspect: Float64, near: Float64, far: Float64): Camera {
        if (near <= 0.0 || far <= near || aspect <= 0.0 || fovYRad <= 0.0 || fovYRad >= Float64.getPI()) {
            throw GfxException(GfxErrorKind.InvalidArgument, "透视相机参数非法")
        }
        let p = Mat4.perspective(fovYRad, aspect, near, far)
        Camera(Mat4.identity(), p, Point3(0.0, 0.0, 0.0), Vec3(1.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0), Vec3(0.0, 0.0, -1.0))
    }

    public static func orthographic(left: Float64, right: Float64, bottom: Float64, top: Float64, near: Float64, far: Float64): Camera {
        if (right <= left || top <= bottom || far <= near || near < 0.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "正交相机参数非法")
        }
        let p = Mat4.ortho(left, right, bottom, top, near, far)
        Camera(Mat4.identity(), p, Point3(0.0, 0.0, 0.0), Vec3(1.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0), Vec3(0.0, 0.0, -1.0))
    }

    public func lookAt(eye: Point3, target: Point3, upHint: Vec3): Camera {
        let forward = (target - eye).normalized()
        if (forward.length() <= 1e-12) {
            throw GfxException(GfxErrorKind.InvalidArgument, "相机目标不能与位置重合")
        }
        var upVec = upHint
        if (absF(forward.dot(upVec.normalized())) > 0.999) {
            upVec = Vec3(0.0, 0.0, 1.0)
        }
        let right = forward.cross(upVec).normalized()
        let up = right.cross(forward).normalized()
        let v = Mat4.lookAt(eye, target, upVec)
        Camera(v, this.projection, eye, right, up, forward)
    }

    public func orbit(target: Point3, distance: Float64, yawRad: Float64, pitchRad: Float64): Camera {
        if (distance <= 0.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "轨道距离必须为正")
        }
        let cp = cos(pitchRad)
        let eye = Point3(
            target.x + distance * cp * sin(yawRad),
            target.y + distance * sin(pitchRad),
            target.z + distance * cp * cos(yawRad)
        )
        this.lookAt(eye, target, Vec3(0.0, 1.0, 0.0))
    }
}

public class Object3D {
    public var localTransform: Mat4 = Mat4.identity()
    public var visible: Bool = true
    public var layerMask: Int64 = 1
    public var parent: Option<Object3D> = None
    public let children: ArrayList<Object3D> = ArrayList<Object3D>()
    public let clipPlanes: ArrayList<Plane> = ArrayList<Plane>()
    public var mesh: Option<Mesh> = None
    public var points: Option<Points> = None
    public var line: Option<Line> = None
    public var sprite: Option<Sprite> = None

    public init() {}

    public static func group(): Object3D {
        Object3D()
    }

    public static func fromMesh(mesh: Mesh): Object3D {
        let o = Object3D()
        o.mesh = Some(mesh)
        o
    }

    public static func fromPoints(points: Points): Object3D {
        let o = Object3D()
        o.points = Some(points)
        o
    }

    public static func fromLine(line: Line): Object3D {
        let o = Object3D()
        o.line = Some(line)
        o
    }

    public static func fromSprite(sprite: Sprite): Object3D {
        let o = Object3D()
        o.sprite = Some(sprite)
        o
    }

    public func addChild(child: Object3D): Object3D {
        child.parent = Some(this)
        this.children.add(child)
        child
    }

    public func worldTransform(): Mat4 {
        match (this.parent) {
            case Some(p) => p.worldTransform() * this.localTransform
            case None => this.localTransform
        }
    }

    public func worldPosition(): Point3 {
        this.worldTransform().transformPoint(Point3(0.0, 0.0, 0.0))
    }
}

class ClipVertex {
    let cx: Float64
    let cy: Float64
    let cz: Float64
    let cw: Float64
    let world: Point3
    let normal: Vec3

    init(cx: Float64, cy: Float64, cz: Float64, cw: Float64, world: Point3, normal: Vec3) {
        this.cx = cx; this.cy = cy; this.cz = cz; this.cw = cw
        this.world = world; this.normal = normal
    }
}

class RasterTri {
    let v0: ClipVertex
    let v1: ClipVertex
    let v2: ClipVertex
    let material: Material
    let depthKey: Float64
    let clipPlanes: Array<Plane>

    init(v0: ClipVertex, v1: ClipVertex, v2: ClipVertex, material: Material, depthKey: Float64, clipPlanes: Array<Plane>) {
        this.v0 = v0; this.v1 = v1; this.v2 = v2
        this.material = material; this.depthKey = depthKey
        this.clipPlanes = clipPlanes
    }
}

public class Scene3D {
    public var camera: Camera
    public var viewportWidth: Int64
    public var viewportHeight: Int64
    public let objects: ArrayList<Object3D> = ArrayList<Object3D>()
    public var layerMask: Int64 = -1
    public var background: Option<Color> = None
    public var lightDirection: Vec3 = Vec3(-0.3, -0.5, -0.8).normalized()
    public var clipRect: Option<Rect> = None
    public var lastDegraded: Bool = false
    public var lastTriangleCount: Int64 = 0

    public init(camera!: Camera, viewportWidth!: Int64 = 512, viewportHeight!: Int64 = 512) {
        if (viewportWidth <= 0 || viewportHeight <= 0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "视口尺寸必须为正")
        }
        this.camera = camera
        this.viewportWidth = viewportWidth
        this.viewportHeight = viewportHeight
    }

    public func add(mesh: Mesh): Scene3D {
        this.objects.add(Object3D.fromMesh(mesh))
        this
    }

    public func addPoints(points: Points): Scene3D {
        this.objects.add(Object3D.fromPoints(points))
        this
    }

    public func addLine(line: Line): Scene3D {
        this.objects.add(Object3D.fromLine(line))
        this
    }

    public func addSprite(sprite: Sprite): Scene3D {
        this.objects.add(Object3D.fromSprite(sprite))
        this
    }

    public func addNode(node: Object3D): Scene3D {
        this.objects.add(node)
        this
    }

    public func setLightDirection(dir: Vec3): Scene3D {
        let n = dir.normalized()
        if (n.length() <= 1e-12) {
            throw GfxException(GfxErrorKind.InvalidArgument, "光照方向不能为零")
        }
        this.lightDirection = n
        this
    }

    public func renderToBitmap(limits!: GfxLimits = GFX_DEFAULT_LIMITS, clipRect!: Option<Rect> = None): Bitmap {
        this.lastDegraded = false
        var w = this.viewportWidth
        var h = this.viewportHeight
        while (Int64(w * h) * 12 > limits.maxOffscreenBytes && (w > 1 || h > 1)) {
            w = if (w > 1) { w / 2 } else { 1 }
            h = if (h > 1) { h / 2 } else { 1 }
            this.lastDegraded = true
        }
        let bmp = Bitmap(w, h)
        match (this.background) {
            case Some(c) => bmp.fill(c.toRgba8())
            case None => ()
        }
        match (clipRect) {
            case Some(r) => this.clipRect = Some(r)
            case None => ()
        }
        let depth = Array<Float64>(w * h, repeat: Float64.Max)
        let opaque = ArrayList<RasterTri>()
        let transparent = ArrayList<RasterTri>()
        let scaleX = Float64(w) / Float64(this.viewportWidth)
        let scaleY = Float64(h) / Float64(this.viewportHeight)
        let clipPlanes: Array<Plane> = Array<Plane>()
        this.collectTriangles(this.objects, opaque, transparent, clipPlanes)
        this.lastTriangleCount = Int64(opaque.size + transparent.size)
        for (tri in opaque) {
            this.rasterTriangle(tri, bmp, depth, w, h, false, scaleX, scaleY, true)
        }
        // 半透明按相机深度从远到近（NDC z 越大越远）
        for (i in 1..transparent.size) {
            var j = i
            while (j > 0 && transparent[j - 1].depthKey < transparent[j].depthKey) {
                let tmp = transparent[j - 1]
                transparent[j - 1] = transparent[j]
                transparent[j] = tmp
                j -= 1
            }
        }
        for (tri in transparent) {
            this.rasterTriangle(tri, bmp, depth, w, h, true, scaleX, scaleY, false)
        }
        // 点、线、Sprite（在三角形后按各自内容绘制）
        this.drawExtras(this.objects, bmp, depth, w, h, scaleX, scaleY)
        // 屏幕裁剪矩形（若设置）
        match (this.clipRect) {
            case Some(r) =>
                let cl = r.normalized()
                for (y in 0..h) {
                    for (x in 0..w) {
                        let cx = Float64(x) + 0.5
                        let cy = Float64(y) + 0.5
                        if (cx < cl.x || cx > cl.x + cl.width || cy < cl.y || cy > cl.y + cl.height) {
                            bmp.setPixel(x, y, Rgba8(0, 0, 0, alpha: 0))
                        }
                    }
                }
            case None => ()
        }
        bmp
    }

    func collectTriangles(nodes: ArrayList<Object3D>, opaque: ArrayList<RasterTri>, transparent: ArrayList<RasterTri>, inheritedPlanes: Array<Plane>): Unit {
        for (node in nodes) {
            if (!node.visible) { continue }
            if ((node.layerMask & this.layerMask) == 0) { continue }
            var planes = inheritedPlanes
            if (node.clipPlanes.size > 0) {
                let list = ArrayList<Plane>()
                for (p in planes) { list.add(p) }
                for (p in node.clipPlanes) { list.add(p) }
                planes = list.toArray()
            }
            match (node.mesh) {
                case Some(mesh) =>
                    this.collectMesh(mesh, node.worldTransform(), planes, opaque, transparent)
                case None => ()
            }
            this.collectTriangles(node.children, opaque, transparent, planes)
        }
    }

    func collectMesh(mesh: Mesh, world: Mat4, clipPlanes: Array<Plane>, opaque: ArrayList<RasterTri>, transparent: ArrayList<RasterTri>): Unit {
        let g = mesh.geometry
        let mat = mesh.material
        if (mat.wireframe) {
            // 线框由 extras 阶段按独立路径绘制，这里不生成三角形
            return
        }
        let vp = this.camera.viewProjection
        let mvp = vp * world
        let count = g.indices.size / 3
        for (ti in 0..count) {
            let i0 = g.indices[ti * 3]
            let i1 = g.indices[ti * 3 + 1]
            let i2 = g.indices[ti * 3 + 2]
            let p0 = g.vertices[i0]
            let p1 = g.vertices[i1]
            let p2 = g.vertices[i2]
            let w0 = world.transformPoint(p0.position)
            let w1 = world.transformPoint(p1.position)
            let w2 = world.transformPoint(p2.position)
            let n0 = transformNormal(world, p0.normal)
            let n1 = transformNormal(world, p1.normal)
            let n2 = transformNormal(world, p2.normal)
            let c0 = mvp.transformVec4(w0.x, w0.y, w0.z, 1.0)
            let c1 = mvp.transformVec4(w1.x, w1.y, w1.z, 1.0)
            let c2 = mvp.transformVec4(w2.x, w2.y, w2.z, 1.0)
            var poly: Array<ClipVertex> = [
                ClipVertex(c0[0], c0[1], c0[2], c0[3], w0, n0),
                ClipVertex(c1[0], c1[1], c1[2], c1[3], w1, n1),
                ClipVertex(c2[0], c2[1], c2[2], c2[3], w2, n2)
            ]
            for (planeIdx in 0..6) {
                poly = clipPolygon(poly, planeIdx)
                if (poly.size < 3) { break }
            }
            if (poly.size < 3) { continue }
            for (fi in 1..(poly.size - 1)) {
                let a = poly[0]
                let b = poly[fi]
                let c = poly[fi + 1]
                let depthKey = (a.cz / a.cw + b.cz / b.cw + c.cz / c.cw) / 3.0
                let tri = RasterTri(a, b, c, mat, depthKey, clipPlanes)
                if (mat.color.alpha < 0.999) {
                    transparent.add(tri)
                } else {
                    opaque.add(tri)
                }
            }
        }
    }

    func rasterTriangle(tri: RasterTri, bmp: Bitmap, depth: Array<Float64>, w: Int64, h: Int64, transparent: Bool, scaleX: Float64, scaleY: Float64, writeDepth: Bool): Unit {
        let a = toScreen(tri.v0, w, h, scaleX, scaleY)
        let b = toScreen(tri.v1, w, h, scaleX, scaleY)
        let c = toScreen(tri.v2, w, h, scaleX, scaleY)
        let ax = a[0]
        let ay = a[1]
        let bx = b[0]
        let by = b[1]
        let cx = c[0]
        let cy = c[1]
        let area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if (absF(area) < 1e-9) { return }
        let minX = maxI(0, Int64(floor(minF3(ax, bx, cx))))
        let maxX = minI(w - 1, Int64(ceil(maxF3(ax, bx, cx))))
        let minY = maxI(0, Int64(floor(minF3(ay, by, cy))))
        let maxY = minI(h - 1, Int64(ceil(maxF3(ay, by, cy))))
        if (maxX < minX || maxY < minY) { return }
        let mat = tri.material
        let light = this.lightDirection
        let eye = this.camera.eye
        // 边系数：与 edge(a, b, px, py) 同式 (b.x-a.x)*(py-a.y) - (b.y-a.y)*(px-a.x)
        let bcx = cx - bx
        let bcy = cy - by
        let cax = ax - cx
        let cay = ay - cy
        let abx = bx - ax
        let aby = by - ay
        let planes = tri.clipPlanes
        let hasPlanes = planes.size > 0
        let n0 = tri.v0.normal
        let n1 = tri.v1.normal
        let n2 = tri.v2.normal
        let w0x = tri.v0.world.x
        let w0y = tri.v0.world.y
        let w0z = tri.v0.world.z
        let w1x = tri.v1.world.x
        let w1y = tri.v1.world.y
        let w1z = tri.v1.world.z
        let w2x = tri.v2.world.x
        let w2y = tri.v2.world.y
        let w2z = tri.v2.world.z
        let iwv0 = tri.v0.cw
        let iwv1 = tri.v1.cw
        let iwv2 = tri.v2.cw
        let ma = mat.color.alpha
        let mr = mat.color.red
        let mg = mat.color.green
        let mb = mat.color.blue
        for (py in minY..=maxY) {
            let pyF = Float64(py)
            let fya = pyF + 0.25 - ay
            let fyb = pyF + 0.25 - by
            let fyc = pyF + 0.25 - cy
            let fya2 = pyF + 0.75 - ay
            let fyb2 = pyF + 0.75 - by
            let fyc2 = pyF + 0.75 - cy
            let cyP = pyF + 0.5
            for (px in minX..=maxX) {
                let pxF = Float64(px)
                let fxa = pxF + 0.25 - ax
                let fxb = pxF + 0.25 - bx
                let fxc = pxF + 0.25 - cx
                let fxa2 = pxF + 0.75 - ax
                let fxb2 = pxF + 0.75 - bx
                let fxc2 = pxF + 0.75 - cx
                // 2x2 子采样覆盖率
                var insideCount = 0
                let b0a = bcx * fyb - bcy * fxb
                let b1a = cax * fyc - cay * fxc
                let b2a = abx * fya - aby * fxa
                let b0b = bcx * fyb - bcy * fxb2
                let b1b = cax * fyc - cay * fxc2
                let b2b = abx * fya - aby * fxa2
                let b0c = bcx * fyb2 - bcy * fxb
                let b1c = cax * fyc2 - cay * fxc
                let b2c = abx * fya2 - aby * fxa
                let b0d = bcx * fyb2 - bcy * fxb2
                let b1d = cax * fyc2 - cay * fxc2
                let b2d = abx * fya2 - aby * fxa2
                if (area > 0.0) {
                    if (b0a >= -1e-9 && b1a >= -1e-9 && b2a >= -1e-9) { insideCount += 1 }
                    if (b0b >= -1e-9 && b1b >= -1e-9 && b2b >= -1e-9) { insideCount += 1 }
                    if (b0c >= -1e-9 && b1c >= -1e-9 && b2c >= -1e-9) { insideCount += 1 }
                    if (b0d >= -1e-9 && b1d >= -1e-9 && b2d >= -1e-9) { insideCount += 1 }
                } else {
                    if (b0a <= 1e-9 && b1a <= 1e-9 && b2a <= 1e-9) { insideCount += 1 }
                    if (b0b <= 1e-9 && b1b <= 1e-9 && b2b <= 1e-9) { insideCount += 1 }
                    if (b0c <= 1e-9 && b1c <= 1e-9 && b2c <= 1e-9) { insideCount += 1 }
                    if (b0d <= 1e-9 && b1d <= 1e-9 && b2d <= 1e-9) { insideCount += 1 }
                }
                if (insideCount == 0) { continue }
                let cxP = pxF + 0.5
                var w0 = (bcx * (cyP - by) - bcy * (cxP - bx)) / area
                var w1 = (cax * (cyP - cy) - cay * (cxP - cx)) / area
                var w2 = (abx * (cyP - ay) - aby * (cxP - ax)) / area
                if (w0 < 0.0 && w0 > -1e-6) { w0 = 0.0 }
                if (w1 < 0.0 && w1 > -1e-6) { w1 = 0.0 }
                if (w2 < 0.0 && w2 > -1e-6) { w2 = 0.0 }
                let z = w0 * a[2] + w1 * b[2] + w2 * c[2]
                let idx = py * w + px
                if (transparent) {
                    if (z > depth[idx]) { continue }
                } else {
                    if (z >= depth[idx]) { continue }
                }
                // 透视正确插值
                let iw0 = w0 / iwv0
                let iw1 = w1 / iwv1
                let iw2 = w2 / iwv2
                let iwSum = iw0 + iw1 + iw2
                if (absF(iwSum) < 1e-12) { continue }
                let pw0 = iw0 / iwSum
                let pw1 = iw1 / iwSum
                let pw2 = iw2 / iwSum
                let wx = w0x * pw0 + w1x * pw1 + w2x * pw2
                let wy = w0y * pw0 + w1y * pw1 + w2y * pw2
                let wz = w0z * pw0 + w1z * pw1 + w2z * pw2
                if (hasPlanes) {
                    var clipped = false
                    for (pl in planes) {
                        if (pl.signedDistance(Point3(wx, wy, wz)) < 0.0) { clipped = true; break }
                    }
                    if (clipped) { continue }
                }
                var intensity = 1.0
                if (mat.lighting) {
                    let nx = n0.x * pw0 + n1.x * pw1 + n2.x * pw2
                    let ny = n0.y * pw0 + n1.y * pw1 + n2.y * pw2
                    let nz = n0.z * pw0 + n1.z * pw1 + n2.z * pw2
                    let nlen = sqrt(nx * nx + ny * ny + nz * nz)
                    if (nlen <= 1e-12) { continue }
                    var nnx = nx / nlen
                    var nny = ny / nlen
                    var nnz = nz / nlen
                    let facing = nnx * (eye.x - wx) + nny * (eye.y - wy) + nnz * (eye.z - wz)
                    if (facing < 0.0) {
                        if (!mat.doubleSided) { continue }
                        nnx = -nnx
                        nny = -nny
                        nnz = -nnz
                    }
                    let raw = nnx * light.x + nny * light.y + nnz * light.z
                    let d = if (raw < 0.0) { 0.0 } else { raw }
                    intensity = 0.25 + 0.75 * d
                } else {
                    let nx = n0.x * pw0 + n1.x * pw1 + n2.x * pw2
                    let ny = n0.y * pw0 + n1.y * pw1 + n2.y * pw2
                    let nz = n0.z * pw0 + n1.z * pw1 + n2.z * pw2
                    let nlen = sqrt(nx * nx + ny * ny + nz * nz)
                    if (nlen <= 1e-12) { continue }
                    if (!mat.doubleSided) {
                        let facing = nx * (eye.x - wx) + ny * (eye.y - wy) + nz * (eye.z - wz)
                        if (facing < 0.0) { continue }
                    }
                }
                let coverage = Float64(insideCount) / 4.0
                let alpha = ma * coverage
                if (alpha <= 0.0) { continue }
                blendRgba(bmp, px, py, Color(mr * intensity, mg * intensity, mb * intensity, alpha: 1.0), alpha)
                if (writeDepth && !transparent) {
                    depth[idx] = z
                }
            }
        }
    }

    func drawExtras(nodes: ArrayList<Object3D>, bmp: Bitmap, depth: Array<Float64>, w: Int64, h: Int64, scaleX: Float64, scaleY: Float64): Unit {
        for (node in nodes) {
            if (!node.visible) { continue }
            if ((node.layerMask & this.layerMask) == 0) { continue }
            let world = node.worldTransform()
            match (node.mesh) {
                case Some(mesh) =>
                    if (mesh.material.wireframe) {
                        this.drawMeshWireframe(mesh, world, bmp, w, h, scaleX, scaleY)
                    }
                case None => ()
            }
            match (node.points) {
                case Some(pts) =>
                    for (p in pts.positions) {
                        this.drawPoint(world.transformPoint(p), pts.material, bmp, w, h, scaleX, scaleY)
                    }
                case None => ()
            }
            match (node.line) {
                case Some(ln) =>
                    let pts = ln.points
                    for (i in 1..pts.size) {
                        this.drawLine3D(world.transformPoint(pts[i - 1]), world.transformPoint(pts[i]), ln.material, bmp, w, h, scaleX, scaleY)
                    }
                    if (ln.closed && pts.size > 1) {
                        this.drawLine3D(world.transformPoint(pts[pts.size - 1]), world.transformPoint(pts[0]), ln.material, bmp, w, h, scaleX, scaleY)
                    }
                case None => ()
            }
            match (node.sprite) {
                case Some(sp) =>
                    this.drawSprite(sp, world, bmp, depth, w, h, scaleX, scaleY)
                case None => ()
            }
            this.drawExtras(node.children, bmp, depth, w, h, scaleX, scaleY)
        }
    }

    func drawMeshWireframe(mesh: Mesh, world: Mat4, bmp: Bitmap, w: Int64, h: Int64, scaleX: Float64, scaleY: Float64): Unit {
        let g = mesh.geometry
        let mvp = this.camera.viewProjection * world
        let count = g.indices.size / 3
        for (ti in 0..count) {
            let i0 = g.indices[ti * 3]
            let i1 = g.indices[ti * 3 + 1]
            let i2 = g.indices[ti * 3 + 2]
            let p0 = g.vertices[i0].position
            let p1 = g.vertices[i1].position
            let p2 = g.vertices[i2].position
            let s0 = projectPoint(mvp.transformVec4(p0.x, p0.y, p0.z, 1.0), w, h, scaleX, scaleY)
            let s1 = projectPoint(mvp.transformVec4(p1.x, p1.y, p1.z, 1.0), w, h, scaleX, scaleY)
            let s2 = projectPoint(mvp.transformVec4(p2.x, p2.y, p2.z, 1.0), w, h, scaleX, scaleY)
            match (s0) {
                case Some(a) => match (s1) {
                    case Some(b) => this.drawScreenLine(a, b, mesh.material.color, bmp)
                    case None => ()
                }; case None => ()
            }
            match (s1) {
                case Some(a) => match (s2) {
                    case Some(b) => this.drawScreenLine(a, b, mesh.material.color, bmp)
                    case None => ()
                }; case None => ()
            }
            match (s2) {
                case Some(a) => match (s0) {
                    case Some(b) => this.drawScreenLine(a, b, mesh.material.color, bmp)
                    case None => ()
                }; case None => ()
            }
        }
    }

    func drawScreenLine(a: Array<Float64>, b: Array<Float64>, color: Color, bmp: Bitmap): Unit {
        let minX = maxI(0, Int64(floor(minF(a[0], b[0]))) - 1)
        let maxX = minI(bmp.width - 1, Int64(ceil(maxF(a[0], b[0]))) + 1)
        let minY = maxI(0, Int64(floor(minF(a[1], b[1]))) - 1)
        let maxY = minI(bmp.height - 1, Int64(ceil(maxF(a[1], b[1]))) + 1)
        for (y in minY..=maxY) {
            for (x in minX..=maxX) {
                let px = Float64(x) + 0.5
                let py = Float64(y) + 0.5
                let d = pointSegmentDistance(px, py, a[0], a[1], b[0], b[1])
                let cov = 0.75 - d
                if (cov > 0.0) {
                    blendRgba(bmp, x, y, color, if (cov > 1.0) { 1.0 } else { cov })
                }
            }
        }
    }

    func drawPoint(p: Point3, mat: Material, bmp: Bitmap, w: Int64, h: Int64, scaleX: Float64, scaleY: Float64): Unit {
        let c = this.camera.viewProjection.transformVec4(p.x, p.y, p.z, 1.0)
        match (projectRaw(c, w, h, scaleX, scaleY)) {
            case Some(s) =>
                let px = Int64(floor(s[0]))
                let py = Int64(floor(s[1]))
                for (dy in -1..=1) {
                    for (dx in -1..=1) {
                        let x = px + dx
                        let y = py + dy
                        if (x >= 0 && y >= 0 && x < bmp.width && y < bmp.height) {
                            blendRgba(bmp, x, y, mat.color, 1.0)
                        }
                    }
                }
            case None => ()
        }
    }

    func drawLine3D(p0: Point3, p1: Point3, mat: Material, bmp: Bitmap, w: Int64, h: Int64, scaleX: Float64, scaleY: Float64): Unit {
        let mvp = this.camera.viewProjection
        let c0 = mvp.transformVec4(p0.x, p0.y, p0.z, 1.0)
        let c1 = mvp.transformVec4(p1.x, p1.y, p1.z, 1.0)
        // 简单近平面裁剪
        var a0 = c0
        var a1 = c1
        let v0 = a0[2] + a0[3]
        let v1 = a1[2] + a1[3]
        if (v0 < 0.0 && v1 < 0.0) { return }
        if (v0 < 0.0) {
            let t = v0 / (v0 - v1)
            a0 = interpolateClip(a0, a1, t)
        } else if (v1 < 0.0) {
            let t = v0 / (v0 - v1)
            a1 = interpolateClip(a0, a1, t)
        }
        match (projectRaw(a0, w, h, scaleX, scaleY)) {
            case Some(sa) => match (projectRaw(a1, w, h, scaleX, scaleY)) {
                case Some(sb) => this.drawScreenLine(sa, sb, mat.color, bmp)
                case None => ()
            }; case None => ()
        }
    }

    func drawSprite(sp: Sprite, world: Mat4, bmp: Bitmap, depth: Array<Float64>, w: Int64, h: Int64, scaleX: Float64, scaleY: Float64): Unit {
        let center = world.transformPoint(sp.center)
        let r = this.camera.right * (sp.width / 2.0)
        let u = this.camera.up * (sp.height / 2.0)
        let p0 = center - r - u
        let p1 = center + r - u
        let p2 = center + r + u
        let p3 = center - r + u
        let mat = sp.material
        let vp = this.camera.viewProjection
        let c0 = vp.transformVec4(p0.x, p0.y, p0.z, 1.0)
        let c1 = vp.transformVec4(p1.x, p1.y, p1.z, 1.0)
        let c2 = vp.transformVec4(p2.x, p2.y, p2.z, 1.0)
        let c3 = vp.transformVec4(p3.x, p3.y, p3.z, 1.0)
        let n = this.camera.forward * -1.0
        let tri1 = RasterTri(ClipVertex(c0[0], c0[1], c0[2], c0[3], p0, n),
                             ClipVertex(c1[0], c1[1], c1[2], c1[3], p1, n),
                             ClipVertex(c2[0], c2[1], c2[2], c2[3], p2, n), mat, 0.0, Array<Plane>())
        let tri2 = RasterTri(ClipVertex(c0[0], c0[1], c0[2], c0[3], p0, n),
                             ClipVertex(c2[0], c2[1], c2[2], c2[3], p2, n),
                             ClipVertex(c3[0], c3[1], c3[2], c3[3], p3, n), mat, 0.0, Array<Plane>())
        this.rasterTriangle(tri1, bmp, depth, w, h, false, scaleX, scaleY, true)
        this.rasterTriangle(tri2, bmp, depth, w, h, false, scaleX, scaleY, true)
    }
}

extend Canvas {
    public func draw(scene: Scene3D): String {
        let bmp = scene.renderToBitmap()
        this.drawImage(bmp, Rect(0.0, 0.0, Float64(bmp.width), Float64(bmp.height)))
    }
}

func transformNormal(m: Mat4, n: Vec3): Vec3 {
    let v = m.transformVec4(n.x, n.y, n.z, 0.0)
    let out = Vec3(v[0], v[1], v[2])
    if (out.length() <= 1e-12) { Vec3(0.0, 1.0, 0.0) } else { out.normalized() }
}

func clipPolygon(poly: Array<ClipVertex>, planeIdx: Int64): Array<ClipVertex> {
    if (poly.size == 0) { return poly }
    let out = ArrayList<ClipVertex>()
    var prev = poly[poly.size - 1]
    var prevVal = clipPlaneValue(prev, planeIdx)
    for (cur in poly) {
        let curVal = clipPlaneValue(cur, planeIdx)
        let prevIn = prevVal >= 0.0
        let curIn = curVal >= 0.0
        if (prevIn && curIn) {
            out.add(cur)
        } else if (prevIn && !curIn) {
            out.add(interpolateClipVertex(prev, cur, prevVal / (prevVal - curVal)))
        } else if (!prevIn && curIn) {
            out.add(interpolateClipVertex(prev, cur, prevVal / (prevVal - curVal)))
            out.add(cur)
        }
        prev = cur
        prevVal = curVal
    }
    out.toArray()
}

func clipPlaneValue(v: ClipVertex, planeIdx: Int64): Float64 {
    match (planeIdx) {
        case 0 => v.cx + v.cw
        case 1 => -v.cx + v.cw
        case 2 => v.cy + v.cw
        case 3 => -v.cy + v.cw
        case 4 => v.cz + v.cw
        case _ => -v.cz + v.cw
    }
}

func interpolateClipVertex(a: ClipVertex, b: ClipVertex, t: Float64): ClipVertex {
    ClipVertex(
        a.cx + (b.cx - a.cx) * t,
        a.cy + (b.cy - a.cy) * t,
        a.cz + (b.cz - a.cz) * t,
        a.cw + (b.cw - a.cw) * t,
        Point3(a.world.x + (b.world.x - a.world.x) * t, a.world.y + (b.world.y - a.world.y) * t, a.world.z + (b.world.z - a.world.z) * t),
        Vec3(a.normal.x + (b.normal.x - a.normal.x) * t, a.normal.y + (b.normal.y - a.normal.y) * t, a.normal.z + (b.normal.z - a.normal.z) * t).normalized()
    )
}

func interpolateClip(a: Array<Float64>, b: Array<Float64>, t: Float64): Array<Float64> {
    let out = Array<Float64>(4, repeat: 0.0)
    for (i in 0..4) { out[i] = a[i] + (b[i] - a[i]) * t }
    out
}

func toScreen(v: ClipVertex, w: Int64, h: Int64, scaleX: Float64, scaleY: Float64): Array<Float64> {
    let invW = if (absF(v.cw) > 1e-12) { 1.0 / v.cw } else { 0.0 }
    let nx = v.cx * invW
    let ny = v.cy * invW
    let nz = v.cz * invW
    let sx = (nx + 1.0) * 0.5 * Float64(w) * scaleX
    let sy = (1.0 - ny) * 0.5 * Float64(h) * scaleY
    [sx, sy, nz]
}

func edge(a: Array<Float64>, b: Array<Float64>, px: Float64, py: Float64): Float64 {
    (b[0] - a[0]) * (py - a[1]) - (b[1] - a[1]) * (px - a[0])
}

func projectPoint(c: Array<Float64>, w: Int64, h: Int64, scaleX: Float64, scaleY: Float64): Option<Array<Float64>> {
    if (c[3] <= 1e-9) {
        return None
    }
    let nx = c[0] / c[3]
    let ny = c[1] / c[3]
    let nz = c[2] / c[3]
    if (nz < -1.0 || nz > 1.0 || nx < -1.5 || nx > 1.5 || ny < -1.5 || ny > 1.5) {
        return None
    }
    Some([(nx + 1.0) * 0.5 * Float64(w) * scaleX, (1.0 - ny) * 0.5 * Float64(h) * scaleY, nz])
}

func projectRaw(c: Array<Float64>, w: Int64, h: Int64, scaleX: Float64, scaleY: Float64): Option<Array<Float64>> {
    if (c[3] <= 1e-9) { return None }
    let nx = c[0] / c[3]
    let ny = c[1] / c[3]
    let nz = c[2] / c[3]
    if (nz < -1.0 || nz > 1.0) { return None }
    Some([(nx + 1.0) * 0.5 * Float64(w) * scaleX, (1.0 - ny) * 0.5 * Float64(h) * scaleY, nz])
}

func blendRgba(bmp: Bitmap, x: Int64, y: Int64, color: Color, alpha: Float64): Unit {
    if (x < 0 || y < 0 || x >= bmp.width || y >= bmp.height) { return }
    let a = color.alpha * alpha
    if (a <= 0.0) { return }
    let idx = (y * bmp.width + x) * 4
    let da = Float64(bmp.pixels[idx + 3]) / 255.0
    let outA = a + da * (1.0 - a)
    if (outA <= 0.0) { return }
    let dr = Float64(bmp.pixels[idx]) / 255.0
    let dg = Float64(bmp.pixels[idx + 1]) / 255.0
    let db = Float64(bmp.pixels[idx + 2]) / 255.0
    bmp.pixels[idx] = quantize((color.red * a + dr * da * (1.0 - a)) / outA)
    bmp.pixels[idx + 1] = quantize((color.green * a + dg * da * (1.0 - a)) / outA)
    bmp.pixels[idx + 2] = quantize((color.blue * a + db * da * (1.0 - a)) / outA)
    bmp.pixels[idx + 3] = quantize(outA)
}

func pointSegmentDistance(px: Float64, py: Float64, ax: Float64, ay: Float64, bx: Float64, by: Float64): Float64 {
    let dx = bx - ax
    let dy = by - ay
    let len2 = dx * dx + dy * dy
    var t = if (len2 <= 1e-18) { 0.0 } else { ((px - ax) * dx + (py - ay) * dy) / len2 }
    if (t < 0.0) { t = 0.0 }
    if (t > 1.0) { t = 1.0 }
    let qx = ax + dx * t
    let qy = ay + dy * t
    sqrt((px - qx) * (px - qx) + (py - qy) * (py - qy))
}

func maxI(a: Int64, b: Int64): Int64 { if (a > b) { a } else { b } }
func minI(a: Int64, b: Int64): Int64 { if (a < b) { a } else { b } }
func maxF(a: Float64, b: Float64): Float64 { if (a > b) { a } else { b } }
func minF(a: Float64, b: Float64): Float64 { if (a < b) { a } else { b } }
func minF3(a: Float64, b: Float64, c: Float64): Float64 { minF(a, minF(b, c)) }
func maxF3(a: Float64, b: Float64, c: Float64): Float64 { maxF(a, maxF(b, c)) }
