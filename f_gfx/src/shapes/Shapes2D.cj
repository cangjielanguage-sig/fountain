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
import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

public enum HyperbolaBranch {
    | Left
    | Right
    | Both
}

public func line(x0: Float64, y0: Float64, x1: Float64, y1: Float64): Path {
    Path.builder().moveTo(x0, y0).lineTo(x1, y1).build()
}

public func polyline(points: Array<Point2>): Path {
    let builder = Path.builder()
    if (points.size == 0) {
        return builder.build()
    }
    builder.moveTo(points[0].x, points[0].y)
    for (i in 1..points.size) {
        builder.lineTo(points[i].x, points[i].y)
    }
    builder.build()
}

public func rect(x: Float64, y: Float64, width: Float64, height: Float64): Path {
    if (width < 0.0 || height < 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "矩形宽高不能为负")
    }
    Path.builder().moveTo(x, y).lineTo(x + width, y).lineTo(x + width, y + height).lineTo(x, y + height).close().build()
}

public func roundedRect(x: Float64, y: Float64, width: Float64, height: Float64, radius: Float64): Path {
    if (width < 0.0 || height < 0.0 || radius < 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "圆角矩形参数不能为负")
    }
    let maxR = if (width < height) { width / 2.0 } else { height / 2.0 }
    let r = if (radius > maxR) { maxR } else { radius }
    if (r <= 1e-12) {
        return rect(x, y, width, height)
    }
    let builder = Path.builder()
    builder.moveTo(x + r, y)
    builder.lineTo(x + width - r, y)
    builder.arcTo(x + width - r, y + r, r, r, -Float64.getPI() / 2.0, 0.0)
    builder.lineTo(x + width, y + height - r)
    builder.arcTo(x + width - r, y + height - r, r, r, 0.0, Float64.getPI() / 2.0)
    builder.lineTo(x + r, y + height)
    builder.arcTo(x + r, y + height - r, r, r, Float64.getPI() / 2.0, Float64.getPI())
    builder.lineTo(x, y + r)
    builder.arcTo(x + r, y + r, r, r, Float64.getPI(), 3.0 * Float64.getPI() / 2.0)
    builder.close().build()
}

public func circle(center: Point2, radius: Float64): Path {
    if (radius < 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "圆半径不能为负")
    }
    Path.builder().arcTo(center.x, center.y, radius, radius, 0.0, 2.0 * Float64.getPI()).close().build()
}

public func ellipse(center: Point2, rx: Float64, ry: Float64): Path {
    if (rx < 0.0 || ry < 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "椭圆半径不能为负")
    }
    Path.builder().arcTo(center.x, center.y, rx, ry, 0.0, 2.0 * Float64.getPI()).close().build()
}

public func arc(center: Point2, radius: Float64, fromRad: Float64, toRad: Float64): Path {
    if (radius < 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "圆弧半径不能为负")
    }
    Path.builder().arcTo(center.x, center.y, radius, radius, fromRad, toRad).build()
}

public func arcFromEndpoints(center: Point2, radius: Float64, start: Point2, end: Point2): Path {
    if (radius < 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "圆弧半径不能为负")
    }
    let a0 = atan2(start.y - center.y, start.x - center.x)
    let a1 = atan2(end.y - center.y, end.x - center.x)
    var delta = a1 - a0
    while (delta > Float64.getPI()) { delta -= 2.0 * Float64.getPI() }
    while (delta < -Float64.getPI()) { delta += 2.0 * Float64.getPI() }
    Path.builder().arcTo(center.x, center.y, radius, radius, a0, a0 + delta).build()
}

public func arcThroughPoints(p0: Point2, p1: Point2, p2: Point2): Path {
    let d = 2.0 * (p0.x * (p1.y - p2.y) + p1.x * (p2.y - p0.y) + p2.x * (p0.y - p1.y))
    if (absF(d) < 1e-12) {
        throw GfxException(GfxErrorKind.InvalidArgument, "三点共线，无法确定圆弧")
    }
    let a0 = p0.x * p0.x + p0.y * p0.y
    let a1 = p1.x * p1.x + p1.y * p1.y
    let a2 = p2.x * p2.x + p2.y * p2.y
    let cx = (a0 * (p1.y - p2.y) + a1 * (p2.y - p0.y) + a2 * (p0.y - p1.y)) / d
    let cy = (a0 * (p2.x - p1.x) + a1 * (p0.x - p2.x) + a2 * (p1.x - p0.x)) / d
    let radius = sqrt((p0.x - cx) * (p0.x - cx) + (p0.y - cy) * (p0.y - cy))
    let s = atan2(p0.y - cy, p0.x - cx)
    let m = atan2(p1.y - cy, p1.x - cx)
    let e = atan2(p2.y - cy, p2.x - cx)
    var sweep = e - s
    while (sweep <= -2.0 * Float64.getPI()) { sweep += 2.0 * Float64.getPI() }
    while (sweep >= 2.0 * Float64.getPI()) { sweep -= 2.0 * Float64.getPI() }
    // 选择包含 p1 的方向（+sweep 与 sweep-2π 中中点更接近 p1 的）
    let midPlus = s + sweep / 2.0
    let dirPlus = angularDistance(midPlus, m)
    let midMinus = s + (sweep - 2.0 * Float64.getPI()) / 2.0
    let dirMinus = angularDistance(midMinus, m)
    let finalSweep = if (dirPlus <= dirMinus) { sweep } else { sweep - 2.0 * Float64.getPI() }
    Path.builder().arcTo(cx, cy, radius, radius, s, s + finalSweep).build()
}

public func triangle(a: Point2, b: Point2, c: Point2): Path {
    polygon([a, b, c])
}

public func polygon(points: Array<Point2>): Path {
    if (points.size < 3) {
        throw GfxException(GfxErrorKind.InvalidArgument, "多边形至少需要 3 个顶点")
    }
    let builder = Path.builder()
    builder.moveTo(points[0].x, points[0].y)
    for (i in 1..points.size) {
        builder.lineTo(points[i].x, points[i].y)
    }
    builder.close().build()
}

public func sineWave(
    amplitude: Float64,
    period: Float64,
    start!: Float64 = 0.0,
    end!: Option<Float64> = None
): Path {
    if (period <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "周期必须为正")
    }
    let e = match (end) {
        case Some(v) => v
        case None => start + period
    }
    samplePath(start, e, 64, { x => Point2(x, amplitude * sin(2.0 * Float64.getPI() * (x - start) / period)) })
}

public func squareWave(
    amplitude: Float64,
    period: Float64,
    duty!: Float64 = 0.5,
    start!: Float64 = 0.0,
    end!: Option<Float64> = None
): Path {
    if (period <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "周期必须为正")
    }
    if (duty < 0.0 || duty > 1.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "占空比必须在 0–1 之间")
    }
    let e = match (end) {
        case Some(v) => v
        case None => start + period
    }
    let builder = Path.builder()
    var x = start
    let hiEnd = x + period * duty
    builder.moveTo(x, amplitude)
    builder.lineTo(hiEnd, amplitude)
    builder.lineTo(hiEnd, -amplitude)
    builder.lineTo(e, -amplitude)
    builder.build()
}

public func parabola(
    a: Float64,
    start!: Float64 = -1.0,
    end!: Float64 = 1.0
): Path {
    samplePath(start, end, 64, { x => Point2(x, a * x * x) })
}

public func hyperbola(
    a: Float64,
    b: Float64,
    branches!: HyperbolaBranch = Both
): Path {
    if (a <= 0.0 || b <= 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "双曲线 a/b 必须为正")
    }
    let builder = Path.builder()
    let addBranch = { sign: Float64, first: Bool =>
        var t = -1.5
        var idx = 0
        while (t <= 1.5 + 1e-9) {
            let x = sign * a * (exp(t) + exp(-t)) / 2.0
            let y = b * (exp(t) - exp(-t)) / 2.0
            if (idx == 0 && first) {
                builder.moveTo(x, y)
            } else if (idx == 0) {
                builder.moveTo(x, y)
            } else {
                builder.lineTo(x, y)
            }
            t += 0.1
            idx += 1
        }
    }
    match (branches) {
        case Left => addBranch(-1.0, true)
        case Right => addBranch(1.0, true)
        case Both =>
            addBranch(-1.0, true)
            addBranch(1.0, false)
    }
    builder.build()
}

public func bezierQuad(p0: Point2, p1: Point2, p2: Point2): Path {
    Path.builder().moveTo(p0.x, p0.y).quadTo(p1.x, p1.y, p2.x, p2.y).build()
}

public func bezierCubic(p0: Point2, p1: Point2, p2: Point2, p3: Point2): Path {
    Path.builder().moveTo(p0.x, p0.y).cubicTo(p1.x, p1.y, p2.x, p2.y, p3.x, p3.y).build()
}

public func bezier(points: Array<Point2>, segments!: Int64 = 64): Path {
    if (points.size < 2) {
        throw GfxException(GfxErrorKind.InvalidArgument, "贝塞尔至少需要 2 个控制点")
    }
    if (points.size == 3) {
        return bezierQuad(points[0], points[1], points[2])
    }
    if (points.size == 4) {
        return bezierCubic(points[0], points[1], points[2], points[3])
    }
    let n = if (segments < 2) { 2 } else { segments }
    let builder = Path.builder()
    let p0 = deCasteljau(points, 0.0)
    builder.moveTo(p0.x, p0.y)
    for (i in 1..=n) {
        let p = deCasteljau(points, Float64(i) / Float64(n))
        builder.lineTo(p.x, p.y)
    }
    builder.build()
}

public func parametric(
    f: (Float64) -> Point2,
    start!: Float64 = -1.0,
    end!: Float64 = 1.0,
    segments!: Int64 = 64
): Path {
    samplePath(start, end, segments, f)
}

public func dataPolyline(points: Array<Point2>): Path {
    polyline(points)
}

public func scatter(points: Array<Point2>, radius!: Float64 = 2.0): Path {
    if (radius < 0.0) {
        throw GfxException(GfxErrorKind.InvalidArgument, "散点半径不能为负")
    }
    let builder = Path.builder()
    for (p in points) {
        let circlePath = circle(p, radius)
        for (op in circlePath.ops) {
            match (op) {
                case MoveTo(x, y) => builder.moveTo(x, y)
                case LineTo(x, y) => builder.lineTo(x, y)
                case QuadTo(cx, cy, x, y) => builder.quadTo(cx, cy, x, y)
                case CubicTo(c1x, c1y, c2x, c2y, x, y) => builder.cubicTo(c1x, c1y, c2x, c2y, x, y)
                case Close => builder.close()
            }
        }
    }
    builder.build()
}

public func stepLine(points: Array<Point2>, mid!: Bool = false): Path {
    if (points.size == 0) {
        return Path()
    }
    let builder = Path.builder()
    builder.moveTo(points[0].x, points[0].y)
    for (i in 1..points.size) {
        let prev = points[i - 1]
        let cur = points[i]
        let mx = if (mid) { (prev.x + cur.x) / 2.0 } else { cur.x }
        builder.lineTo(mx, prev.y)
        builder.lineTo(mx, cur.y)
        if (!mid) {
            // 已在当前 x 到达当前 y
        }
    }
    builder.build()
}

func samplePath(start: Float64, end: Float64, segments: Int64, f: (Float64) -> Point2): Path {
    let n = if (segments < 1) { 1 } else { segments }
    let builder = Path.builder()
    let p0 = f(start)
    builder.moveTo(p0.x, p0.y)
    for (i in 1..=n) {
        let t = start + (end - start) * Float64(i) / Float64(n)
        let p = f(t)
        builder.lineTo(p.x, p.y)
    }
    builder.build()
}

func deCasteljau(points: Array<Point2>, t: Float64): Point2 {
    var current = Array<Point2>(points.size, { i => points[i] })
    var n = current.size
    while (n > 1) {
        let next = Array<Point2>(n - 1, repeat: Point2(0.0, 0.0))
        for (i in 0..(n - 1)) {
            next[i] = Point2(
                current[i].x + (current[i + 1].x - current[i].x) * t,
                current[i].y + (current[i + 1].y - current[i].y) * t
            )
        }
        current = next
        n -= 1
    }
    current[0]
}

func angularDistance(a: Float64, b: Float64): Float64 {
    var d = a - b
    while (d > Float64.getPI()) { d -= 2.0 * Float64.getPI() }
    while (d < -Float64.getPI()) { d += 2.0 * Float64.getPI() }
    absF(d)
}
