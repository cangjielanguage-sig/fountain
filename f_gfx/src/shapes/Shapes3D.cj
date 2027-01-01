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
package fountain::f_gfx.shapes

import std.math.*
import std.collection.ArrayList
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

public enum RegularPolyhedronKind {
    | Tetrahedron
    | Cube
    | Octahedron
    | Icosahedron
    | Dodecahedron
}

public enum HyperboloidSheet {
    | Single
    | Double
}

public func plane(origin: Point3, u: Vec3, v: Vec3): Mesh {
    let p0 = origin
    let p1 = origin + u
    let p2 = origin + u + v
    let p3 = origin + v
    let positions: Array<Point3> = [p0, p1, p2, p3]
    let indices: Array<Int64> = [0, 1, 2, 0, 2, 3]
    Mesh(makeGeometry(positions, indices))
}

public func planeAt(center: Point3, normal: Vec3, width: Float64, height: Float64): Mesh {
    if (width <= 0.0 || height <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "平面尺寸必须为正")
    }
    let n = normal.normalized()
    if (n.length() <= 1e-12) {
        throw GfxException(GfxErrorKind.InvalidArgument, "平面法线不能为零")
    }
    var up = Vec3(0.0, 1.0, 0.0)
    if (absF(n.y) > 0.9) {
        up = Vec3(1.0, 0.0, 0.0)
    }
    let ux = up.cross(n).normalized() * width
    let uy = n.cross(ux.normalized()).normalized() * height
    let origin = center - ux * 0.5 - uy * 0.5
    plane(origin, ux, uy)
}

public func polygon3(points: Array<Point3>): Mesh {
    if (points.size < 3) {
        throw GfxException(GfxErrorKind.InvalidArgument, "3D 多边形至少需要 3 个顶点")
    }
    let n = (points[1] - points[0]).cross(points[2] - points[0])
    if (n.length() <= 1e-12) {
        throw GfxException(GfxErrorKind.InvalidArgument, "3D 多边形前三点共线")
    }
    let scale = if (n.length() > 1.0) { n.length() } else { 1.0 }
    for (i in 3..points.size) {
        let dist = absF(n.normalized().dot(points[i] - points[0]))
        if (dist > 1e-6 * scale) {
            throw GfxException(GfxErrorKind.InvalidArgument, "3D 多边形顶点不共面")
        }
    }
    let indices = ArrayList<Int64>()
    for (i in 1..(points.size - 1)) {
        indices.add(0); indices.add(i); indices.add(i + 1)
    }
    Mesh(makeGeometry(points, indices.toArray()))
}

public func polyhedron(vertices: Array<Point3>, faces: Array<Array<Int64>>): Mesh {
    if (vertices.size < 4 || faces.size < 4) {
        throw GfxException(GfxErrorKind.InvalidArgument, "多面体顶点或面不足")
    }
    let indices = ArrayList<Int64>()
    for (face in faces) {
        if (face.size < 3) {
            throw GfxException(GfxErrorKind.InvalidArgument, "多面体面至少需要 3 个顶点")
        }
        for (idx in face) {
            if (idx < 0 || idx >= vertices.size) {
                throw GfxException(GfxErrorKind.InvalidArgument, "多面体面索引越界：${idx}")
            }
        }
        // 校验退化面（三点共线）
        let tri = (vertices[face[1]] - vertices[face[0]]).cross(vertices[face[2]] - vertices[face[0]])
        if (tri.length() <= 1e-12) {
            throw GfxException(GfxErrorKind.InvalidArgument, "多面体存在退化面")
        }
        for (i in 1..(face.size - 1)) {
            indices.add(face[0]); indices.add(face[i]); indices.add(face[i + 1])
        }
    }
    Mesh(makeGeometry(vertices, indices.toArray()))
}

public func box(width: Float64, height: Float64, depth: Float64): Mesh {
    if (width <= 0.0 || height <= 0.0 || depth <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "长方体尺寸必须为正")
    }
    let x = width / 2.0
    let y = height / 2.0
    let z = depth / 2.0
    let v: Array<Point3> = [
        Point3(-x, -y, -z), Point3(x, -y, -z), Point3(x, y, -z), Point3(-x, y, -z),
        Point3(-x, -y, z), Point3(x, -y, z), Point3(x, y, z), Point3(-x, y, z)
    ]
    let faces: Array<Array<Int64>> = [
        [0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4],
        [2, 3, 7, 6], [0, 4, 7, 3], [1, 2, 6, 5]
    ]
    polyhedron(v, faces)
}

public func prism(sides: Int64, radius: Float64, height: Float64): Mesh {
    if (sides < 3 || radius <= 0.0 || height <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "棱柱参数非法")
    }
    let verts = ArrayList<Point3>()
    let hy = height / 2.0
    for (i in 0..sides) {
        let a = 2.0 * Float64.getPI() * Float64(i) / Float64(sides)
        verts.add(Point3(radius * cos(a), -hy, radius * sin(a)))
    }
    for (i in 0..sides) {
        let a = 2.0 * Float64.getPI() * Float64(i) / Float64(sides)
        verts.add(Point3(radius * cos(a), hy, radius * sin(a)))
    }
    let faces = ArrayList<Array<Int64>>()
    let bottom = ArrayList<Int64>()
    let top = ArrayList<Int64>()
    for (i in 0..sides) {
        bottom.add(sides - 1 - i)
        top.add(sides + i)
    }
    faces.add(bottom.toArray())
    faces.add(top.toArray())
    for (i in 0..sides) {
        let j = (i + 1) % sides
        faces.add([i, j, sides + j, sides + i])
    }
    polyhedron(verts.toArray(), faces.toArray())
}

public func pyramid(sides: Int64, radius: Float64, height: Float64): Mesh {
    if (sides < 3 || radius <= 0.0 || height <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "棱锥参数非法")
    }
    let verts = ArrayList<Point3>()
    let hy = height / 2.0
    for (i in 0..sides) {
        let a = 2.0 * Float64.getPI() * Float64(i) / Float64(sides)
        verts.add(Point3(radius * cos(a), -hy, radius * sin(a)))
    }
    verts.add(Point3(0.0, hy, 0.0))
    let faces = ArrayList<Array<Int64>>()
    let base = ArrayList<Int64>()
    for (i in 0..sides) { base.add(sides - 1 - i) }
    faces.add(base.toArray())
    for (i in 0..sides) {
        let j = (i + 1) % sides
        faces.add([i, j, sides])
    }
    polyhedron(verts.toArray(), faces.toArray())
}

public func regularPolyhedron(kind: RegularPolyhedronKind): Mesh {
    match (kind) {
        case Tetrahedron => polyhedron(
            [Point3(1.0, 1.0, 1.0), Point3(1.0, -1.0, -1.0), Point3(-1.0, 1.0, -1.0), Point3(-1.0, -1.0, 1.0)],
            [[0, 1, 2], [0, 3, 1], [0, 2, 3], [1, 3, 2]]
        )
        case Cube => box(2.0, 2.0, 2.0)
        case Octahedron => polyhedron(
            [Point3(1.0, 0.0, 0.0), Point3(-1.0, 0.0, 0.0), Point3(0.0, 1.0, 0.0), Point3(0.0, -1.0, 0.0), Point3(0.0, 0.0, 1.0), Point3(0.0, 0.0, -1.0)],
            [[0, 2, 4], [2, 1, 4], [1, 3, 4], [3, 0, 4], [2, 0, 5], [1, 2, 5], [3, 1, 5], [0, 3, 5]]
        )
        case Icosahedron => icosahedronMesh()
        case Dodecahedron => dodecahedronMesh()
    }
}

public func sphere(center: Point3, radius: Float64, segmentsU!: Int64 = 64, segmentsV!: Int64 = 33): Mesh {
    if (radius <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "球半径必须为正")
    }
    let u = if (segmentsU < 3) { 3 } else { segmentsU }
    let v = if (segmentsV < 2) { 2 } else { segmentsV }
    let positions = ArrayList<Point3>()
    for (row in 0..v) {
        let lat = -Float64.getPI() / 2.0 + Float64.getPI() * Float64(row) / Float64(v - 1)
        for (col in 0..u) {
            let lon = 2.0 * Float64.getPI() * Float64(col) / Float64(u)
            let x = cos(lat) * cos(lon)
            let y = sin(lat)
            let z = cos(lat) * sin(lon)
            positions.add(Point3(center.x + radius * x, center.y + radius * y, center.z + radius * z))
        }
    }
    let indices = gridIndices(v, u, true, false)
    Mesh(makeGeometry(positions.toArray(), indices))
}

public func ellipsoid(center: Point3, rx: Float64, ry: Float64, rz: Float64, segmentsU!: Int64 = 32, segmentsV!: Int64 = 17): Mesh {
    if (rx <= 0.0 || ry <= 0.0 || rz <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "椭球半径必须为正")
    }
    let u = if (segmentsU < 3) { 3 } else { segmentsU }
    let v = if (segmentsV < 2) { 2 } else { segmentsV }
    let positions = ArrayList<Point3>()
    for (row in 0..v) {
        let lat = -Float64.getPI() / 2.0 + Float64.getPI() * Float64(row) / Float64(v - 1)
        for (col in 0..u) {
            let lon = 2.0 * Float64.getPI() * Float64(col) / Float64(u)
            let x = cos(lat) * cos(lon)
            let y = sin(lat)
            let z = cos(lat) * sin(lon)
            positions.add(Point3(center.x + rx * x, center.y + ry * y, center.z + rz * z))
        }
    }
    Mesh(makeGeometry(positions.toArray(), gridIndices(v, u, true, false)))
}

public func cylinder(center: Point3, radius: Float64, height: Float64, segments!: Int64 = 32): Mesh {
    if (radius <= 0.0 || height <= 0.0 || segments < 3) {
        throw GfxException(GfxErrorKind.InvalidArgument, "圆柱参数非法")
    }
    let n = segments
    let hy = height / 2.0
    let positions = ArrayList<Point3>()
    for (i in 0..n) {
        let a = 2.0 * Float64.getPI() * Float64(i) / Float64(n)
        positions.add(Point3(center.x + radius * cos(a), center.y - hy, center.z + radius * sin(a)))
    }
    for (i in 0..n) {
        let a = 2.0 * Float64.getPI() * Float64(i) / Float64(n)
        positions.add(Point3(center.x + radius * cos(a), center.y + hy, center.z + radius * sin(a)))
    }
    let bottomCenter = positions.size
    positions.add(Point3(center.x, center.y - hy, center.z))
    let topCenter = positions.size
    positions.add(Point3(center.x, center.y + hy, center.z))
    let indices = ArrayList<Int64>()
    for (i in 0..n) {
        let j = (i + 1) % n
        indices.add(i); indices.add(j); indices.add(n + j)
        indices.add(i); indices.add(n + j); indices.add(n + i)
        indices.add(bottomCenter); indices.add(j); indices.add(i)
        indices.add(topCenter); indices.add(n + i); indices.add(n + j)
    }
    Mesh(makeGeometry(positions.toArray(), indices.toArray()))
}

public func cone(center: Point3, radius: Float64, height: Float64, segments!: Int64 = 32): Mesh {
    if (radius <= 0.0 || height <= 0.0 || segments < 3) {
        throw GfxException(GfxErrorKind.InvalidArgument, "圆锥参数非法")
    }
    let n = segments
    let hy = height / 2.0
    let positions = ArrayList<Point3>()
    for (i in 0..n) {
        let a = 2.0 * Float64.getPI() * Float64(i) / Float64(n)
        positions.add(Point3(center.x + radius * cos(a), center.y - hy, center.z + radius * sin(a)))
    }
    let apex = positions.size
    positions.add(Point3(center.x, center.y + hy, center.z))
    let baseCenter = positions.size
    positions.add(Point3(center.x, center.y - hy, center.z))
    let indices = ArrayList<Int64>()
    for (i in 0..n) {
        let j = (i + 1) % n
        indices.add(i); indices.add(j); indices.add(apex)
        indices.add(baseCenter); indices.add(j); indices.add(i)
    }
    Mesh(makeGeometry(positions.toArray(), indices.toArray()))
}

public func paraboloid(z: (Float64, Float64) -> Float64, start!: Float64 = -2.0, end!: Float64 = 2.0, segments!: Int64 = 16): Mesh {
    heightField(z, start, end, start, end, segmentsX: segments, segmentsY: segments)
}

public func hyperboloid(a: Float64, b: Float64, c: Float64, sheets!: HyperboloidSheet = Single, segmentsU!: Int64 = 32, segmentsV!: Int64 = 16): Mesh {
    if (a <= 0.0 || b <= 0.0 || c <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "双曲面参数必须为正")
    }
    let positions = ArrayList<Point3>()
    let u = if (segmentsU < 3) { 3 } else { segmentsU }
    let v = if (segmentsV < 2) { 2 } else { segmentsV }
    match (sheets) {
        case Single =>
            for (row in 0..v) {
                let t = -1.0 + 2.0 * Float64(row) / Float64(v - 1)
                let ch = (exp(t) + exp(-t)) / 2.0
                let sh = (exp(t) - exp(-t)) / 2.0
                for (col in 0..u) {
                    let ang = 2.0 * Float64.getPI() * Float64(col) / Float64(u)
                    positions.add(Point3(a * ch * cos(ang), b * ch * sin(ang), c * sh))
                }
            }
            Mesh(makeGeometry(positions.toArray(), gridIndices(v, u, true, false)))
        case Double =>
            let half = (v - 1) / 2 + 1
            for (row in 0..half) {
                let t = Float64(row) / Float64(half - 1) * 1.2
                let ch = (exp(t) + exp(-t)) / 2.0
                let sh = (exp(t) - exp(-t)) / 2.0
                for (col in 0..u) {
                    let ang = 2.0 * Float64.getPI() * Float64(col) / Float64(u)
                    positions.add(Point3(a * sh * cos(ang), b * sh * sin(ang), c * ch))
                }
            }
            Mesh(makeGeometry(positions.toArray(), gridIndices(half, u, true, false)))
    }
}

public func torus(center: Point3, majorRadius: Float64, minorRadius: Float64, segmentsU!: Int64 = 32, segmentsV!: Int64 = 16): Mesh {
    if (majorRadius <= 0.0 || minorRadius <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "圆环半径必须为正")
    }
    let u = if (segmentsU < 3) { 3 } else { segmentsU }
    let v = if (segmentsV < 3) { 3 } else { segmentsV }
    let positions = ArrayList<Point3>()
    for (row in 0..v) {
        let beta = 2.0 * Float64.getPI() * Float64(row) / Float64(v)
        for (col in 0..u) {
            let alpha = 2.0 * Float64.getPI() * Float64(col) / Float64(u)
            let r = majorRadius + minorRadius * cos(beta)
            positions.add(Point3(center.x + r * cos(alpha), center.y + minorRadius * sin(beta), center.z + r * sin(alpha)))
        }
    }
    Mesh(makeGeometry(positions.toArray(), gridIndices(v, u, true, true)))
}

public func surface(
    f: (Float64, Float64) -> Point3,
    uMin: Float64, uMax: Float64, vMin: Float64, vMax: Float64,
    segmentsU!: Int64 = 16, segmentsV!: Int64 = 16, tolerance!: Option<Float64> = None
): Mesh {
    var su = segmentsU
    var sv = segmentsV
    match (tolerance) {
        case Some(tol) =>
            let t = if (tol < 0.001) { 0.001 } else { tol }
            let n = Int64(1.0 / t)
            let clamped = if (n < 4) { 4 } else if (n > 256) { 256 } else { n }
            su = clamped
            sv = clamped
        case None => ()
    }
    let u = if (su < 2) { 2 } else { su }
    let v = if (sv < 2) { 2 } else { sv }
    let positions = ArrayList<Point3>()
    for (row in 0..=v) {
        let tv = Float64(row) / Float64(v)
        let vv = vMin + (vMax - vMin) * tv
        for (col in 0..=u) {
            let tu = Float64(col) / Float64(u)
            let uu = uMin + (uMax - uMin) * tu
            positions.add(f(uu, vv))
        }
    }
    Mesh(makeGeometry(positions.toArray(), gridIndices(v + 1, u + 1, false, false)))
}

public func heightField(f: (Float64, Float64) -> Float64, xMin: Float64, xMax: Float64, yMin: Float64, yMax: Float64, segmentsX!: Int64 = 16, segmentsY!: Int64 = 16): Mesh {
    let u = if (segmentsX < 2) { 2 } else { segmentsX }
    let v = if (segmentsY < 2) { 2 } else { segmentsY }
    let positions = ArrayList<Point3>()
    for (row in 0..=v) {
        let y = yMin + (yMax - yMin) * Float64(row) / Float64(v)
        for (col in 0..=u) {
            let x = xMin + (xMax - xMin) * Float64(col) / Float64(u)
            positions.add(Point3(x, f(x, y), y))
        }
    }
    Mesh(makeGeometry(positions.toArray(), gridIndices(v + 1, u + 1, false, false)))
}

func gridIndices(rows: Int64, cols: Int64, wrapU: Bool, wrapV: Bool): Array<Int64> {
    let out = ArrayList<Int64>()
    let rowLimit = if (wrapV) { rows } else { rows - 1 }
    let colLimit = if (wrapU) { cols } else { cols - 1 }
    for (row in 0..rowLimit) {
        let r0 = row
        let r1 = if (row + 1 < rows) { row + 1 } else { 0 }
        for (col in 0..colLimit) {
            let c0 = col
            let c1 = if (col + 1 < cols) { col + 1 } else { 0 }
            let a = r0 * cols + c0
            let b = r0 * cols + c1
            let c = r1 * cols + c0
            let d = r1 * cols + c1
            out.add(a); out.add(c); out.add(b)
            out.add(b); out.add(c); out.add(d)
        }
    }
    out.toArray()
}

func makeGeometry(positions: Array<Point3>, indices: Array<Int64>): Geometry {
    let normals = Array<Vec3>(positions.size, repeat: Vec3(0.0, 0.0, 0.0))
    for (i in 0..(indices.size / 3)) {
        let ia = indices[i * 3]
        let ib = indices[i * 3 + 1]
        let ic = indices[i * 3 + 2]
        let n = (positions[ib] - positions[ia]).cross(positions[ic] - positions[ia])
        normals[ia] = normals[ia] + n
        normals[ib] = normals[ib] + n
        normals[ic] = normals[ic] + n
    }
    let vertices = Array<Vertex>(positions.size, { i =>
        let n = normals[i].normalized()
        Vertex(positions[i], if (n.length() <= 1e-12) { Vec3(0.0, 1.0, 0.0) } else { n })
    })
    Geometry(vertices, indices)
}

let PHI = (1.0 + sqrt(5.0)) / 2.0

func icosaData(): (Array<Point3>, Array<Array<Int64>>) {
    let v: Array<Point3> = [
        Point3(-1.0, PHI, 0.0), Point3(1.0, PHI, 0.0), Point3(-1.0, -PHI, 0.0), Point3(1.0, -PHI, 0.0),
        Point3(0.0, -1.0, PHI), Point3(0.0, 1.0, PHI), Point3(0.0, -1.0, -PHI), Point3(0.0, 1.0, -PHI),
        Point3(PHI, 0.0, -1.0), Point3(PHI, 0.0, 1.0), Point3(-PHI, 0.0, -1.0), Point3(-PHI, 0.0, 1.0)
    ]
    let f: Array<Array<Int64>> = [
        [0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
        [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
        [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
        [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]
    ]
    (v, f)
}

func icosahedronMesh(): Mesh {
    let (verts, faces) = icosaData()
    polyhedron(verts, faces)
}

func dodecahedronMesh(): Mesh {
    let (iverts, ifaces) = icosaData()
    let centers = ArrayList<Point3>()
    for (face in ifaces) {
        let a = iverts[face[0]]
        let b = iverts[face[1]]
        let c = iverts[face[2]]
        let m = Point3((a.x + b.x + c.x) / 3.0, (a.y + b.y + c.y) / 3.0, (a.z + b.z + c.z) / 3.0)
        centers.add(Point3(m.x * 1.2, m.y * 1.2, m.z * 1.2))
    }
    let faces = ArrayList<Array<Int64>>()
    for (vi in 0..iverts.size) {
        let incident = ArrayList<Int64>()
        for (fi in 0..ifaces.size) {
            for (idx in ifaces[fi]) {
                if (idx == vi) { incident.add(fi); break }
            }
        }
        // 按绕顶点的角度排序
        let axis = (iverts[vi] - Point3(0.0, 0.0, 0.0)).normalized()
        var uAxis = Vec3(1.0, 0.0, 0.0)
        if (absF(axis.x) > 0.9) { uAxis = Vec3(0.0, 1.0, 0.0) }
        let tangent = axis.cross(uAxis).normalized()
        let bitangent = axis.cross(tangent).normalized()
        let sorted = ArrayList<(Float64, Int64)>()
        for (fi in incident) {
            let c = centers[fi]
            let dx = c.x - iverts[vi].x
            let dy = c.y - iverts[vi].y
            let dz = c.z - iverts[vi].z
            let ang = atan2(dx * bitangent.x + dy * bitangent.y + dz * bitangent.z,
                            dx * tangent.x + dy * tangent.y + dz * tangent.z)
            sorted.add((ang, fi))
        }
        // 插入排序
        for (i in 1..sorted.size) {
            var j = i
            while (j > 0 && sorted[j - 1][0] > sorted[j][0]) {
                let tmp = sorted[j - 1]
                sorted[j - 1] = sorted[j]
                sorted[j] = tmp
                j -= 1
            }
        }
        let face = ArrayList<Int64>()
        for (pair in sorted) { face.add(pair[1]) }
        faces.add(face.toArray())
    }
    polyhedron(centers.toArray(), faces.toArray())
}
