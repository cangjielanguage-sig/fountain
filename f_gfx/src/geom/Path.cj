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
import std.collection.ArrayList
import fountain::f_gfx.base.*

public enum PathOp {
    | MoveTo(Float64, Float64)
    | LineTo(Float64, Float64)
    | QuadTo(Float64, Float64, Float64, Float64)
    | CubicTo(Float64, Float64, Float64, Float64, Float64, Float64)
    | Close
}

public class PathBuilder {
    let ops = ArrayList<PathOp>()

    public init() {}

    public func moveTo(x: Float64, y: Float64): PathBuilder {
        this.ops.add(MoveTo(x, y))
        this
    }

    public func lineTo(x: Float64, y: Float64): PathBuilder {
        this.ops.add(LineTo(x, y))
        this
    }

    public func quadTo(cx: Float64, cy: Float64, x: Float64, y: Float64): PathBuilder {
        this.ops.add(QuadTo(cx, cy, x, y))
        this
    }

    public func cubicTo(c1x: Float64, c1y: Float64, c2x: Float64, c2y: Float64, x: Float64, y: Float64): PathBuilder {
        this.ops.add(CubicTo(c1x, c1y, c2x, c2y, x, y))
        this
    }

    public func close(): PathBuilder {
        this.ops.add(Close)
        this
    }

    /** 以最多 90° 一段的三次贝塞尔近似椭圆弧，并连接当前点（无当前点时 moveTo 弧起点）。 */
    public func arcTo(cx: Float64, cy: Float64, rx: Float64, ry: Float64, startRad: Float64, endRad: Float64): PathBuilder {
        if (rx < 0.0 || ry < 0.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "圆弧半径不能为负")
        }
        if (rx <= 1e-12 || ry <= 1e-12 || absF(endRad - startRad) <= 1e-12) {
            return this
        }
        let sx = cx + rx * cos(startRad)
        let sy = cy + ry * sin(startRad)
        let hasCurrent = this.ops.size > 0 && !(match (this.ops[this.ops.size - 1]) { case Close => true; case _ => false })
        if (hasCurrent) {
            this.lineTo(sx, sy)
        } else {
            this.moveTo(sx, sy)
        }
        let total = endRad - startRad
        let segments = Int64(ceil(absF(total) / (Float64.getPI() / 2.0)))
        let count = if (segments < 1) { 1 } else { segments }
        let delta = total / Float64(count)
        let k = 4.0 / 3.0 * tan(delta / 4.0)
        var a = startRad
        for (_ in 0..count) {
            let b = a + delta
            let x0 = cx + rx * cos(a)
            let y0 = cy + ry * sin(a)
            let x1 = cx + rx * cos(b)
            let y1 = cy + ry * sin(b)
            let c1x = x0 - k * rx * sin(a)
            let c1y = y0 + k * ry * cos(a)
            let c2x = x1 + k * rx * sin(b)
            let c2y = y1 - k * ry * cos(b)
            this.cubicTo(c1x, c1y, c2x, c2y, x1, y1)
            a = b
        }
        this
    }

    public func build(): Path {
        Path(ops: this.ops.toArray())
    }
}

public class Path {
    public let ops: Array<PathOp>

    public init(ops!: Array<PathOp> = Array<PathOp>()) {
        this.ops = ops
    }

    public static func builder(): PathBuilder {
        PathBuilder()
    }

    public func isEmpty(): Bool {
        this.ops.size == 0
    }

    public func flatten(tolerance!: Float64 = 0.35): Array<Point2> {
        let points = ArrayList<Point2>()
        let tol = if (tolerance <= 0.0) { 0.35 } else { tolerance }
        var cur = Point2(0.0, 0.0)
        var start = Point2(0.0, 0.0)
        for (op in this.ops) {
            match (op) {
                case MoveTo(x, y) =>
                    cur = Point2(x, y)
                    start = cur
                    points.add(cur)
                case LineTo(x, y) =>
                    let end = Point2(x, y)
                    points.add(end)
                    cur = end
                case QuadTo(cx, cy, x, y) =>
                    let end = Point2(x, y)
                    flattenQuad(cur, Point2(cx, cy), end, tol, 0, points)
                    cur = end
                case CubicTo(c1x, c1y, c2x, c2y, x, y) =>
                    let end = Point2(x, y)
                    flattenCubic(cur, Point2(c1x, c1y), Point2(c2x, c2y), end, tol, 0, points)
                    cur = end
                case Close =>
                    points.add(start)
                    cur = start
            }
        }
        points.toArray()
    }

    public func bounds(): Option<Rect> {
        let points = this.flatten()
        if (points.size == 0) {
            return None
        }
        var minX = points[0].x
        var maxX = points[0].x
        var minY = points[0].y
        var maxY = points[0].y
        for (p in points) {
            if (p.x < minX) { minX = p.x }
            if (p.x > maxX) { maxX = p.x }
            if (p.y < minY) { minY = p.y }
            if (p.y > maxY) { maxY = p.y }
        }
        Some(Rect(minX, minY, maxX - minX, maxY - minY))
    }

    /** 将路径拆成闭合/开放轮廓点列（供填充与裁剪使用）。 */
    public func subpaths(tolerance!: Float64 = 0.35): Array<Array<Point2>> {
        let result = ArrayList<Array<Point2>>()
        let tol = if (tolerance <= 0.0) { 0.35 } else { tolerance }
        var current = ArrayList<Point2>()
        var cur = Point2(0.0, 0.0)
        var start = Point2(0.0, 0.0)
        for (op in this.ops) {
            match (op) {
                case MoveTo(x, y) =>
                    if (current.size > 0) {
                        result.add(current.toArray())
                        current = ArrayList<Point2>()
                    }
                    cur = Point2(x, y)
                    start = cur
                    current.add(cur)
                case LineTo(x, y) =>
                    cur = Point2(x, y)
                    current.add(cur)
                case QuadTo(cx, cy, x, y) =>
                    let end = Point2(x, y)
                    flattenQuad(cur, Point2(cx, cy), end, tol, 0, current)
                    cur = end
                case CubicTo(c1x, c1y, c2x, c2y, x, y) =>
                    let end = Point2(x, y)
                    flattenCubic(cur, Point2(c1x, c1y), Point2(c2x, c2y), end, tol, 0, current)
                    cur = end
                case Close =>
                    current.add(start)
                    cur = start
                    if (current.size > 0) {
                        result.add(current.toArray())
                        current = ArrayList<Point2>()
                    }
            }
        }
        if (current.size > 0) {
            result.add(current.toArray())
        }
        result.toArray()
    }

    public func transform(t: Transform2D): Path {
        let out = ArrayList<PathOp>()
        for (op in this.ops) {
            match (op) {
                case MoveTo(x, y) =>
                    let p = t.apply(Point2(x, y))
                    out.add(MoveTo(p.x, p.y))
                case LineTo(x, y) =>
                    let p = t.apply(Point2(x, y))
                    out.add(LineTo(p.x, p.y))
                case QuadTo(cx, cy, x, y) =>
                    let c = t.apply(Point2(cx, cy))
                    let p = t.apply(Point2(x, y))
                    out.add(QuadTo(c.x, c.y, p.x, p.y))
                case CubicTo(c1x, c1y, c2x, c2y, x, y) =>
                    let c1 = t.apply(Point2(c1x, c1y))
                    let c2 = t.apply(Point2(c2x, c2y))
                    let p = t.apply(Point2(x, y))
                    out.add(CubicTo(c1.x, c1.y, c2.x, c2.y, p.x, p.y))
                case Close =>
                    out.add(Close)
            }
        }
        Path(ops: out.toArray())
    }
}

func flattenQuad(p0: Point2, p1: Point2, p2: Point2, tol: Float64, depth: Int64, out: ArrayList<Point2>): Unit {
    if (depth >= 16 || lineDistance(p1, p0, p2) <= tol) {
        out.add(p2)
        return
    }
    let p01 = Point2((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5)
    let p12 = Point2((p1.x + p2.x) * 0.5, (p1.y + p2.y) * 0.5)
    let mid = Point2((p01.x + p12.x) * 0.5, (p01.y + p12.y) * 0.5)
    flattenQuad(p0, p01, mid, tol, depth + 1, out)
    flattenQuad(mid, p12, p2, tol, depth + 1, out)
}

func flattenCubic(p0: Point2, p1: Point2, p2: Point2, p3: Point2, tol: Float64, depth: Int64, out: ArrayList<Point2>): Unit {
    let d1 = lineDistance(p1, p0, p3)
    let d2 = lineDistance(p2, p0, p3)
    let flat = if (d1 > d2) { d1 } else { d2 }
    if (depth >= 16 || flat <= tol) {
        out.add(p3)
        return
    }
    let p01 = midPoint(p0, p1)
    let p12 = midPoint(p1, p2)
    let p23 = midPoint(p2, p3)
    let p012 = midPoint(p01, p12)
    let p123 = midPoint(p12, p23)
    let mid = midPoint(p012, p123)
    flattenCubic(p0, p01, p012, mid, tol, depth + 1, out)
    flattenCubic(mid, p123, p23, p3, tol, depth + 1, out)
}

func midPoint(a: Point2, b: Point2): Point2 {
    Point2((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)
}

func lineDistance(p: Point2, a: Point2, b: Point2): Float64 {
    let dx = b.x - a.x
    let dy = b.y - a.y
    let len = sqrt(dx * dx + dy * dy)
    if (len <= 1e-12) {
        let px = p.x - a.x
        let py = p.y - a.y
        return sqrt(px * px + py * py)
    }
    absF((p.x - a.x) * dy - (p.y - a.y) * dx) / len
}
