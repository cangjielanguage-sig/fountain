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

public struct Point2 <: ToString {
    public let x: Float64
    public let y: Float64
    public init(x: Float64, y: Float64) { this.x = x; this.y = y }
    public operator func +(v: Vec2): Point2 { Point2(this.x + v.x, this.y + v.y) }
    public operator func -(v: Vec2): Point2 { Point2(this.x - v.x, this.y - v.y) }
    public operator func -(other: Point2): Vec2 { Vec2(this.x - other.x, this.y - other.y) }
    public func toString(): String { "(${this.x},${this.y})" }
}

public struct Vec2 <: ToString {
    public let x: Float64
    public let y: Float64
    public init(x: Float64, y: Float64) { this.x = x; this.y = y }
    public func length(): Float64 { sqrt(this.x * this.x + this.y * this.y) }
    public func dot(other: Vec2): Float64 { this.x * other.x + this.y * other.y }
    public func cross(other: Vec2): Float64 { this.x * other.y - this.y * other.x }
    public operator func +(rhs: Vec2): Vec2 { Vec2(this.x + rhs.x, this.y + rhs.y) }
    public operator func -(rhs: Vec2): Vec2 { Vec2(this.x - rhs.x, this.y - rhs.y) }
    public operator func *(scalar: Float64): Vec2 { Vec2(this.x * scalar, this.y * scalar) }
    public func toString(): String { "[${this.x},${this.y}]" }
}

public struct Rect <: ToString {
    public let x: Float64
    public let y: Float64
    public let width: Float64
    public let height: Float64

    public init(x: Float64, y: Float64, width: Float64, height: Float64) {
        this.x = x
        this.y = y
        this.width = width
        this.height = height
    }

    public func normalized(): Rect {
        let nx = if (this.width < 0.0) { this.x + this.width } else { this.x }
        let ny = if (this.height < 0.0) { this.y + this.height } else { this.y }
        Rect(nx, ny, absF(this.width), absF(this.height))
    }

    public func right(): Float64 { this.x + this.width }
    public func bottom(): Float64 { this.y + this.height }
    public func isEmpty(): Bool { this.width <= 0.0 || this.height <= 0.0 }
    public func center(): Point2 { Point2(this.x + this.width * 0.5, this.y + this.height * 0.5) }

    public func contains(p: Point2): Bool {
        let r = this.normalized()
        p.x >= r.x && p.x <= r.x + r.width && p.y >= r.y && p.y <= r.y + r.height
    }

    public func union(other: Rect): Rect {
        let a = this.normalized()
        let b = other.normalized()
        let minX = if (a.x < b.x) { a.x } else { b.x }
        let minY = if (a.y < b.y) { a.y } else { b.y }
        let maxX = if (a.right() > b.right()) { a.right() } else { b.right() }
        let maxY = if (a.bottom() > b.bottom()) { a.bottom() } else { b.bottom() }
        Rect(minX, minY, maxX - minX, maxY - minY)
    }

    public func intersect(other: Rect): Option<Rect> {
        let a = this.normalized()
        let b = other.normalized()
        let minX = if (a.x > b.x) { a.x } else { b.x }
        let minY = if (a.y > b.y) { a.y } else { b.y }
        let maxX = if (a.right() < b.right()) { a.right() } else { b.right() }
        let maxY = if (a.bottom() < b.bottom()) { a.bottom() } else { b.bottom() }
        if (maxX <= minX || maxY <= minY) {
            None
        } else {
            Some(Rect(minX, minY, maxX - minX, maxY - minY))
        }
    }

    public func toString(): String { "Rect(${this.x},${this.y},${this.width},${this.height})" }
}

public struct Transform2D <: ToString {
    public let a: Float64
    public let b: Float64
    public let c: Float64
    public let d: Float64
    public let tx: Float64
    public let ty: Float64

    public init(a: Float64, b: Float64, c: Float64, d: Float64, tx: Float64, ty: Float64) {
        this.a = a; this.b = b; this.c = c; this.d = d; this.tx = tx; this.ty = ty
    }

    public static func identity(): Transform2D {
        Transform2D(1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
    }

    public static func translate(dx: Float64, dy: Float64): Transform2D {
        Transform2D(1.0, 0.0, 0.0, 1.0, dx, dy)
    }

    public static func scale(sx: Float64, sy: Float64): Transform2D {
        Transform2D(sx, 0.0, 0.0, sy, 0.0, 0.0)
    }

    public static func rotate(radians: Float64): Transform2D {
        let cs = cos(radians)
        let sn = sin(radians)
        Transform2D(cs, sn, -sn, cs, 0.0, 0.0)
    }

    /** 先应用 this，再应用 next。 */
    public func then(next: Transform2D): Transform2D {
        Transform2D(
            next.a * this.a + next.c * this.b,
            next.b * this.a + next.d * this.b,
            next.a * this.c + next.c * this.d,
            next.b * this.c + next.d * this.d,
            next.a * this.tx + next.c * this.ty + next.tx,
            next.b * this.tx + next.d * this.ty + next.ty
        )
    }

    public func apply(p: Point2): Point2 {
        Point2(this.a * p.x + this.c * p.y + this.tx, this.b * p.x + this.d * p.y + this.ty)
    }

    public func apply(v: Vec2): Vec2 {
        Vec2(this.a * v.x + this.c * v.y, this.b * v.x + this.d * v.y)
    }

    public func apply(r: Rect): Rect {
        let c0 = this.apply(Point2(r.x, r.y))
        let c1 = this.apply(Point2(r.x + r.width, r.y))
        let c2 = this.apply(Point2(r.x, r.y + r.height))
        let c3 = this.apply(Point2(r.x + r.width, r.y + r.height))
        let minX = min4(c0.x, c1.x, c2.x, c3.x)
        let maxX = max4(c0.x, c1.x, c2.x, c3.x)
        let minY = min4(c0.y, c1.y, c2.y, c3.y)
        let maxY = max4(c0.y, c1.y, c2.y, c3.y)
        Rect(minX, minY, maxX - minX, maxY - minY)
    }

    public func inverse(): Option<Transform2D> {
        let det = this.a * this.d - this.b * this.c
        if (absF(det) < 1e-12) {
            return None
        }
        let ia = this.d / det
        let ib = -this.b / det
        let ic = -this.c / det
        let id = this.a / det
        Some(Transform2D(ia, ib, ic, id, -(ia * this.tx + ic * this.ty), -(ib * this.tx + id * this.ty)))
    }

    public func toString(): String {
        "Transform2D(${this.a},${this.b},${this.c},${this.d},${this.tx},${this.ty})"
    }
}

public func absF(value: Float64): Float64 {
    if (value < 0.0) { -value } else { value }
}

func min4(a: Float64, b: Float64, c: Float64, d: Float64): Float64 {
    var m = a
    if (b < m) { m = b }
    if (c < m) { m = c }
    if (d < m) { m = d }
    m
}

func max4(a: Float64, b: Float64, c: Float64, d: Float64): Float64 {
    var m = a
    if (b > m) { m = b }
    if (c > m) { m = c }
    if (d > m) { m = d }
    m
}
