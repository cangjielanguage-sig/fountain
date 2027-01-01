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

/** 圆角矩形三角化：16 段圆周 + 中心扇形。 */
func encodeRoundedRect(enc: GpuCommandEncoder, rect: Rect, radiusIn: Float64, color: Color, opacity: Float64,
    batches: ArrayList<GpuDrawBatch>, stats: GpuBatchStats, boundsAcc: ArrayList<Rect>): Unit {
    let r = rect.normalized()
    let maxR = min(r.width, r.height) / 2.0
    let rad = max(0.0, min(radiusIn, maxR))
    if (rad <= 0.001) {
        enc.addQuad("roundedRect", r, color, None, opacity, batches, stats, boundsAcc)
        return
    }
    let pts = ArrayList<Point2>()
    let pi = Float64.getPI()
    let corners = [(r.x + r.width - rad, r.y + rad, -pi / 2.0), (r.x + r.width - rad, r.y + r.height - rad, 0.0),
        (r.x + rad, r.y + r.height - rad, pi / 2.0), (r.x + rad, r.y + rad, pi)]
    for (c in corners) {
        for (k in 0..4) {
            let a = c[2] + Float64(k) * (pi / 2.0) / 3.0
            pts.add(Point2(c[0] + rad * cos(a), c[1] + rad * sin(a)))
        }
    }
    let cx = r.x + r.width / 2.0
    let cy = r.y + r.height / 2.0
    let verts = ArrayList<GpuVertex>()
    verts.add(GpuVertex(cx, cy, color: color))
    for (p in pts) { verts.add(GpuVertex(p.x, p.y, color: color)) }
    let idx = ArrayList<Int32>()
    for (i in 0..pts.size) {
        let a = i + 1
        let b = ((i + 1) % pts.size) + 1
        idx.add(0)
        idx.add(Int32(a))
        idx.add(Int32(b))
    }
    enc.addBatch("roundedRect", verts.toArray(), idx.toArray(), None, r, opacity, batches, stats, boundsAcc)
}

func polygonBounds(points: Array<Point2>): Rect {
    var minX = points[0].x
    var minY = points[0].y
    var maxX = minX
    var maxY = minY
    for (p in points) {
        if (p.x < minX) { minX = p.x }
        if (p.y < minY) { minY = p.y }
        if (p.x > maxX) { maxX = p.x }
        if (p.y > maxY) { maxY = p.y }
    }
    Rect(minX, minY, maxX - minX, maxY - minY)
}

func cross2(a: Point2, b: Point2, c: Point2): Float64 {
    (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
}

func pointInTri(p: Point2, a: Point2, b: Point2, c: Point2): Bool {
    let c1 = cross2(a, b, p)
    let c2 = cross2(b, c, p)
    let c3 = cross2(c, a, p)
    (c1 >= -1e-9 && c2 >= -1e-9 && c3 >= -1e-9) || (c1 <= 1e-9 && c2 <= 1e-9 && c3 <= 1e-9)
}

func triangulatePolygon(points: Array<Point2>): Array<Int32> {
    let n = points.size
    let out = ArrayList<Int32>()
    if (n < 3) { return out.toArray() }
    // 去掉连续重复点
    let pts = ArrayList<Point2>()
    for (p in points) {
        if (pts.size == 0) { pts.add(p) }
        else {
            let last = pts[pts.size - 1]
            if (abs(last.x - p.x) > 1e-9 || abs(last.y - p.y) > 1e-9) { pts.add(p) }
        }
    }
    if (pts.size >= 2) {
        let first = pts[0]
        let last = pts[pts.size - 1]
        if (abs(first.x - last.x) < 1e-9 && abs(first.y - last.y) < 1e-9) {
            pts.remove(at: pts.size - 1)
        }
    }
    let m = pts.size
    if (m < 3) { return out.toArray() }
    var area = 0.0
    for (i in 0..m) {
        let a = pts[i]
        let b = pts[(i + 1) % m]
        area += a.x * b.y - b.x * a.y
    }
    let idx = ArrayList<Int64>()
    if (area >= 0.0) {
        for (i in 0..m) { idx.add(i) }
    } else {
        for (i in 0..m) { idx.add(m - 1 - i) }
    }
    var guard = 0
    while (idx.size > 3 && guard < 10000) {
        guard += 1
        var clipped = false
        var i = 0
        while (i < idx.size) {
            let i0 = idx[(i + idx.size - 1) % idx.size]
            let i1 = idx[i]
            let i2 = idx[(i + 1) % idx.size]
            let a = pts[i0]
            let b = pts[i1]
            let c = pts[i2]
            if (cross2(a, b, c) <= 1e-9) { i += 1; continue }
            var ear = true
            for (j in 0..idx.size) {
                let k = idx[j]
                if (k == i0 || k == i1 || k == i2) { continue }
                if (pointInTri(pts[k], a, b, c)) { ear = false; break }
            }
            if (ear) {
                out.add(Int32(i0))
                out.add(Int32(i1))
                out.add(Int32(i2))
                idx.remove(at: i)
                clipped = true
                break
            }
            i += 1
        }
        if (!clipped) { break }
    }
    if (idx.size == 3) {
        out.add(Int32(idx[0]))
        out.add(Int32(idx[1]))
        out.add(Int32(idx[2]))
    } else if (idx.size > 3) {
        // 兜底扇形
        for (i in 1..(idx.size - 1)) {
            out.add(Int32(idx[0]))
            out.add(Int32(idx[i]))
            out.add(Int32(idx[i + 1]))
        }
    }
    out.toArray()
}

func encodeFillPath(enc: GpuCommandEncoder, path: Path, color: Color, opacity: Float64,
    batches: ArrayList<GpuDrawBatch>, stats: GpuBatchStats, boundsAcc: ArrayList<Rect>): Unit {
    let contours = path.subpaths(tolerance: 0.35)
    let verts = ArrayList<GpuVertex>()
    let indices = ArrayList<Int32>()
    var bounds: Option<Rect> = None
    for (contour in contours) {
        if (contour.size < 3) { continue }
        let base = verts.size
        for (p in contour) { verts.add(GpuVertex(p.x, p.y, color: color)) }
        let tris = triangulatePolygon(contour)
        for (ti in tris) { indices.add(Int32(base + Int64(ti))) }
        let cb = polygonBounds(contour)
        match (bounds) {
            case Some(b) => bounds = Some(Rect(min(b.x, cb.x), min(b.y, cb.y),
                max(b.x + b.width, cb.x + cb.width) - min(b.x, cb.x),
                max(b.y + b.height, cb.y + cb.height) - min(b.y, cb.y)))
            case None => bounds = Some(cb)
        }
    }
    if (verts.size == 0 || indices.size == 0) { return }
    enc.addBatch("path", verts.toArray(), indices.toArray(), None, bounds.getOrThrow(), opacity, batches, stats,
        boundsAcc)
}

func encodeStrokePath(enc: GpuCommandEncoder, path: Path, width: Float64, color: Color, opacity: Float64,
    batches: ArrayList<GpuDrawBatch>, stats: GpuBatchStats, boundsAcc: ArrayList<Rect>): Unit {
    let contours = path.subpaths(tolerance: 0.35)
    let verts = ArrayList<GpuVertex>()
    let indices = ArrayList<Int32>()
    let half = max(0.5, width / 2.0)
    var bounds: Option<Rect> = None
    for (contour in contours) {
        for (i in 0..(contour.size - 1)) {
            let a = contour[i]
            let b = contour[i + 1]
            let dx = b.x - a.x
            let dy = b.y - a.y
            let len = sqrt(dx * dx + dy * dy)
            if (len <= 1e-6) { continue }
            let nx = -dy / len * half
            let ny = dx / len * half
            let base = verts.size
            verts.add(GpuVertex(a.x + nx, a.y + ny, color: color))
            verts.add(GpuVertex(a.x - nx, a.y - ny, color: color))
            verts.add(GpuVertex(b.x - nx, b.y - ny, color: color))
            verts.add(GpuVertex(b.x + nx, b.y + ny, color: color))
            for (k in [0, 1, 2, 2, 3, 0]) { indices.add(Int32(base + k)) }
            let segBounds = Rect(min(a.x, b.x) - half, min(a.y, b.y) - half, abs(dx) + 2.0 * half,
                abs(dy) + 2.0 * half)
            match (bounds) {
                case Some(r) => bounds = Some(Rect(min(r.x, segBounds.x), min(r.y, segBounds.y),
                    max(r.x + r.width, segBounds.x + segBounds.width) - min(r.x, segBounds.x),
                    max(r.y + r.height, segBounds.y + segBounds.height) - min(r.y, segBounds.y)))
                case None => bounds = Some(segBounds)
            }
        }
    }
    if (verts.size == 0 || indices.size == 0) { return }
    enc.addBatch("path", verts.toArray(), indices.toArray(), None, bounds.getOrThrow(), opacity, batches, stats,
        boundsAcc)
}
