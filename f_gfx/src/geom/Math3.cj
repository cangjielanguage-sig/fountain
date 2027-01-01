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

public struct Point3 <: ToString {
    public let x: Float64
    public let y: Float64
    public let z: Float64
    public init(x: Float64, y: Float64, z: Float64) { this.x = x; this.y = y; this.z = z }
    public operator func +(v: Vec3): Point3 { Point3(this.x + v.x, this.y + v.y, this.z + v.z) }
    public operator func -(v: Vec3): Point3 { Point3(this.x - v.x, this.y - v.y, this.z - v.z) }
    public operator func -(other: Point3): Vec3 { Vec3(this.x - other.x, this.y - other.y, this.z - other.z) }
    public func toString(): String { "(${this.x},${this.y},${this.z})" }
}

public struct Vec3 <: ToString {
    public let x: Float64
    public let y: Float64
    public let z: Float64
    public init(x: Float64, y: Float64, z: Float64) { this.x = x; this.y = y; this.z = z }
    public func length(): Float64 { sqrt(this.x * this.x + this.y * this.y + this.z * this.z) }
    public func dot(other: Vec3): Float64 { this.x * other.x + this.y * other.y + this.z * other.z }
    public func cross(other: Vec3): Vec3 {
        Vec3(this.y * other.z - this.z * other.y, this.z * other.x - this.x * other.z, this.x * other.y - this.y * other.x)
    }
    public func normalized(): Vec3 {
        let len = this.length()
        if (len <= 1e-12) { Vec3(0.0, 0.0, 0.0) } else { Vec3(this.x / len, this.y / len, this.z / len) }
    }
    public operator func +(rhs: Vec3): Vec3 { Vec3(this.x + rhs.x, this.y + rhs.y, this.z + rhs.z) }
    public operator func -(rhs: Vec3): Vec3 { Vec3(this.x - rhs.x, this.y - rhs.y, this.z - rhs.z) }
    public operator func *(s: Float64): Vec3 { Vec3(this.x * s, this.y * s, this.z * s) }
    public operator func -(): Vec3 { Vec3(-this.x, -this.y, -this.z) }
    public func toString(): String { "[${this.x},${this.y},${this.z}]" }
}

public struct Mat4 <: ToString {
    public let m: Array<Float64>

    public init(m: Array<Float64>) {
        if (m.size != 16) {
            throw Exception("Mat4 需要 16 个元素")
        }
        let copy = Array<Float64>(16, repeat: 0.0)
        for (i in 0..16) { copy[i] = m[i] }
        this.m = copy
    }

    public func at(row: Int64, col: Int64): Float64 { this.m[col * 4 + row] }

    public static func identity(): Mat4 {
        Mat4([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0])
    }

    public static func translate(x: Float64, y: Float64, z: Float64): Mat4 {
        Mat4([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, x, y, z, 1.0])
    }

    public static func scale(x: Float64, y: Float64, z: Float64): Mat4 {
        Mat4([x, 0.0, 0.0, 0.0, 0.0, y, 0.0, 0.0, 0.0, 0.0, z, 0.0, 0.0, 0.0, 0.0, 1.0])
    }

    public static func perspective(fovYRad: Float64, aspect: Float64, near: Float64, far: Float64): Mat4 {
        if (near <= 0.0 || far <= near || aspect <= 0.0 || fovYRad <= 0.0 || fovYRad >= Float64.getPI()) {
            throw Exception("透视相机参数非法")
        }
        let t = 1.0 / tan(fovYRad / 2.0)
        let arr = Array<Float64>(16, repeat: 0.0)
        arr[0] = t / aspect
        arr[5] = t
        arr[10] = (far + near) / (near - far)
        arr[11] = -1.0
        arr[14] = 2.0 * far * near / (near - far)
        Mat4(arr)
    }

    public static func ortho(left: Float64, right: Float64, bottom: Float64, top: Float64, near: Float64, far: Float64): Mat4 {
        if (right <= left || top <= bottom || far <= near) {
            throw Exception("正交相机参数非法")
        }
        let arr = Array<Float64>(16, repeat: 0.0)
        arr[0] = 2.0 / (right - left)
        arr[5] = 2.0 / (top - bottom)
        arr[10] = -2.0 / (far - near)
        arr[12] = -(right + left) / (right - left)
        arr[13] = -(top + bottom) / (top - bottom)
        arr[14] = -(far + near) / (far - near)
        arr[15] = 1.0
        Mat4(arr)
    }

    public static func lookAt(eye: Point3, target: Point3, up: Vec3): Mat4 {
        let f = (target - eye).normalized()
        let s = f.cross(up).normalized()
        let u = s.cross(f)
        let arr = Array<Float64>(16, repeat: 0.0)
        arr[0] = s.x; arr[4] = s.y; arr[8] = s.z; arr[12] = -s.dot(Vec3(eye.x, eye.y, eye.z))
        arr[1] = u.x; arr[5] = u.y; arr[9] = u.z; arr[13] = -u.dot(Vec3(eye.x, eye.y, eye.z))
        arr[2] = -f.x; arr[6] = -f.y; arr[10] = -f.z; arr[14] = f.dot(Vec3(eye.x, eye.y, eye.z))
        arr[15] = 1.0
        Mat4(arr)
    }

    public operator func *(rhs: Mat4): Mat4 {
        let arr = Array<Float64>(16, repeat: 0.0)
        for (col in 0..4) {
            for (row in 0..4) {
                var sum = 0.0
                for (k in 0..4) {
                    sum += this.m[k * 4 + row] * rhs.m[col * 4 + k]
                }
                arr[col * 4 + row] = sum
            }
        }
        Mat4(arr)
    }

    public func transformVec4(x: Float64, y: Float64, z: Float64, w: Float64): Array<Float64> {
        let arr = Array<Float64>(4, repeat: 0.0)
        for (row in 0..4) {
            arr[row] = this.at(row, 0) * x + this.at(row, 1) * y + this.at(row, 2) * z + this.at(row, 3) * w
        }
        arr
    }

    public func transformPoint(p: Point3): Point3 {
        let v = this.transformVec4(p.x, p.y, p.z, 1.0)
        let w = v[3]
        if (absF(w) > 1e-12) {
            Point3(v[0] / w, v[1] / w, v[2] / w)
        } else {
            Point3(v[0], v[1], v[2])
        }
    }

    public func inverse(): Option<Mat4> {
        let aug = Array<Float64>(32, repeat: 0.0)
        for (row in 0..4) {
            for (col in 0..4) {
                aug[row * 8 + col] = this.at(row, col)
                aug[row * 8 + 4 + col] = if (row == col) { 1.0 } else { 0.0 }
            }
        }
        for (col in 0..4) {
            var pivot = col
            var best = absF(aug[col * 8 + col])
            for (r in (col + 1)..4) {
                let v = absF(aug[r * 8 + col])
                if (v > best) { best = v; pivot = r }
            }
            if (best < 1e-12) {
                return None
            }
            if (pivot != col) {
                for (k in 0..8) {
                    let tmp = aug[col * 8 + k]
                    aug[col * 8 + k] = aug[pivot * 8 + k]
                    aug[pivot * 8 + k] = tmp
                }
            }
            let div = aug[col * 8 + col]
            for (k in 0..8) { aug[col * 8 + k] /= div }
            for (r in 0..4) {
                if (r == col) { continue }
                let factor = aug[r * 8 + col]
                if (absF(factor) < 1e-18) { continue }
                for (k in 0..8) {
                    aug[r * 8 + k] -= factor * aug[col * 8 + k]
                }
            }
        }
        let inv = Array<Float64>(16, repeat: 0.0)
        for (row in 0..4) {
            for (col in 0..4) {
                inv[col * 4 + row] = aug[row * 8 + 4 + col]
            }
        }
        Some(Mat4(inv))
    }

    public func toString(): String { "Mat4" }
}

public struct Euler {
    public let yaw: Float64
    public let pitch: Float64
    public let roll: Float64
    public init(yaw: Float64, pitch: Float64, roll: Float64) {
        this.yaw = yaw; this.pitch = pitch; this.roll = roll
    }
}

public struct Quaternion <: ToString {
    public let w: Float64
    public let x: Float64
    public let y: Float64
    public let z: Float64

    public init(w: Float64, x: Float64, y: Float64, z: Float64) {
        this.w = w; this.x = x; this.y = y; this.z = z
    }

    public static func identity(): Quaternion { Quaternion(1.0, 0.0, 0.0, 0.0) }

    public func normalized(): Quaternion {
        let len = sqrt(this.w * this.w + this.x * this.x + this.y * this.y + this.z * this.z)
        if (len <= 1e-12) { Quaternion(1.0, 0.0, 0.0, 0.0) } else {
            Quaternion(this.w / len, this.x / len, this.y / len, this.z / len)
        }
    }

    public operator func *(rhs: Quaternion): Quaternion {
        Quaternion(
            this.w * rhs.w - this.x * rhs.x - this.y * rhs.y - this.z * rhs.z,
            this.w * rhs.x + this.x * rhs.w + this.y * rhs.z - this.z * rhs.y,
            this.w * rhs.y - this.x * rhs.z + this.y * rhs.w + this.z * rhs.x,
            this.w * rhs.z + this.x * rhs.y - this.y * rhs.x + this.z * rhs.w
        )
    }

    public static func fromEuler(yaw: Float64, pitch: Float64, roll: Float64): Quaternion {
        let qy = Quaternion(cos(yaw / 2.0), 0.0, sin(yaw / 2.0), 0.0)
        let qx = Quaternion(cos(pitch / 2.0), sin(pitch / 2.0), 0.0, 0.0)
        let qz = Quaternion(cos(roll / 2.0), 0.0, 0.0, sin(roll / 2.0))
        (qy * qx * qz).normalized()
    }

    public func toEuler(): Euler {
        let n = this.normalized()
        let xx = n.x * n.x; let yy = n.y * n.y; let zz = n.z * n.z
        let xy = n.x * n.y; let xz = n.x * n.z; let yz = n.y * n.z
        let wx = n.w * n.x; let wy = n.w * n.y; let wz = n.w * n.z
        let r02 = 2.0 * (xz + wy)
        let r10 = 2.0 * (xy + wz)
        let r11 = 1.0 - 2.0 * (xx + zz)
        let r12 = 2.0 * (yz - wx)
        let r22 = 1.0 - 2.0 * (xx + yy)
        var sp = -r12
        if (sp > 1.0) { sp = 1.0 }
        if (sp < -1.0) { sp = -1.0 }
        let pitch = asin(sp)
        let yaw = atan2(r02, r22)
        let roll = atan2(r10, r11)
        Euler(yaw, pitch, roll)
    }

    public func toString(): String { "Quaternion(${this.w},${this.x},${this.y},${this.z})" }
}

public struct Plane <: ToString {
    public let normal: Vec3
    public let d: Float64

    public init(normal: Vec3, d: Float64) {
        this.normal = normal
        this.d = d
    }

    public static func fromPointNormal(point: Point3, normal: Vec3): Plane {
        let n = normal.normalized()
        Plane(n, -n.dot(Vec3(point.x, point.y, point.z)))
    }

    public func signedDistance(p: Point3): Float64 {
        this.normal.x * p.x + this.normal.y * p.y + this.normal.z * p.z + this.d
    }

    public func toString(): String { "Plane(${this.normal},${this.d})" }
}

public struct Ray <: ToString {
    public let origin: Point3
    public let direction: Vec3

    public init(origin: Point3, direction: Vec3) {
        this.origin = origin
        this.direction = direction
    }

    public func intersectPlane(plane: Plane): Option<Float64> {
        let denom = plane.normal.dot(this.direction)
        if (absF(denom) < 1e-12) {
            return None
        }
        let t = -(plane.normal.x * this.origin.x + plane.normal.y * this.origin.y + plane.normal.z * this.origin.z + plane.d) / denom
        if (t < 0.0) { None } else { Some(t) }
    }

    public func toString(): String { "Ray(${this.origin},${this.direction})" }
}

public struct BoundingBox <: ToString {
    public let min: Point3
    public let max: Point3

    public init(min: Point3, max: Point3) {
        this.min = Point3(if (min.x < max.x) { min.x } else { max.x },
                          if (min.y < max.y) { min.y } else { max.y },
                          if (min.z < max.z) { min.z } else { max.z })
        this.max = Point3(if (min.x > max.x) { min.x } else { max.x },
                          if (min.y > max.y) { min.y } else { max.y },
                          if (min.z > max.z) { min.z } else { max.z })
    }

    public func union(other: BoundingBox): BoundingBox {
        BoundingBox(
            Point3(minF(this.min.x, other.min.x), minF(this.min.y, other.min.y), minF(this.min.z, other.min.z)),
            Point3(maxF(this.max.x, other.max.x), maxF(this.max.y, other.max.y), maxF(this.max.z, other.max.z))
        )
    }

    public func contains(p: Point3): Bool {
        p.x >= this.min.x && p.x <= this.max.x && p.y >= this.min.y && p.y <= this.max.y && p.z >= this.min.z && p.z <= this.max.z
    }

    public func corners(): Array<Point3> {
        [
            Point3(this.min.x, this.min.y, this.min.z), Point3(this.max.x, this.min.y, this.min.z),
            Point3(this.min.x, this.max.y, this.min.z), Point3(this.max.x, this.max.y, this.min.z),
            Point3(this.min.x, this.min.y, this.max.z), Point3(this.max.x, this.min.y, this.max.z),
            Point3(this.min.x, this.max.y, this.max.z), Point3(this.max.x, this.max.y, this.max.z)
        ]
    }

    public func toString(): String { "BoundingBox(${this.min},${this.max})" }
}

public struct Sphere <: ToString {
    public let center: Point3
    public let radius: Float64

    public init(center: Point3, radius: Float64) {
        this.center = center; this.radius = radius
    }

    public func toString(): String { "Sphere(${this.center},${this.radius})" }
}

public struct Frustum {
    public let planes: Array<Plane>

    public init(planes: Array<Plane>) {
        this.planes = planes
    }

    public static func fromViewProjection(vp: Mat4): Frustum {
        let rows = Array<Array<Float64>>(4, { r => Array<Float64>(4, { c => vp.at(r, c) }) })
        let planes = Array<Plane>(6, { _ => Plane(Vec3(0.0, 0.0, 0.0), 0.0) })
        for (i in 0..4) {
            let w = Vec3(rows[3][0], rows[3][1], rows[3][2])
            let wd = rows[3][3]
            let r = Vec3(rows[i][0], rows[i][1], rows[i][2])
            let rd = rows[i][3]
            let p1 = Plane(Vec3(w.x + r.x, w.y + r.y, w.z + r.z), wd + rd)
            let p2 = Plane(Vec3(w.x - r.x, w.y - r.y, w.z - r.z), wd - rd)
            if (i == 0) {
                planes[0] = p1
                planes[1] = p2
            } else if (i == 1) {
                planes[2] = p1
                planes[3] = p2
            } else if (i == 2) {
                planes[4] = p1
                planes[5] = p2
            }
        }
        Frustum(planes)
    }

    public func containsPoint(p: Point3): Bool {
        for (pl in this.planes) {
            if (pl.signedDistance(p) < 0.0) {
                return false
            }
        }
        true
    }

    public func intersectsBox(box: BoundingBox): Bool {
        let corners = box.corners()
        for (pl in this.planes) {
            var allOutside = true
            for (c in corners) {
                if (pl.signedDistance(c) >= 0.0) {
                    allOutside = false
                    break
                }
            }
            if (allOutside) {
                return false
            }
        }
        true
    }
}

func minF(a: Float64, b: Float64): Float64 { if (a < b) { a } else { b } }
func maxF(a: Float64, b: Float64): Float64 { if (a > b) { a } else { b } }
