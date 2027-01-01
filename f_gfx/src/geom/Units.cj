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

public struct Vp <: ToString {
    public let value: Float64
    public init(value: Float64) { this.value = value }
    public func toPx(dpr: Float64): Px { Px(this.value * dpr) }
    public func toFp(fontScale: Float64): Fp { Fp(this.value / fontScale) }
    public operator func +(rhs: Vp): Vp { Vp(this.value + rhs.value) }
    public operator func -(rhs: Vp): Vp { Vp(this.value - rhs.value) }
    public operator func *(rhs: Float64): Vp { Vp(this.value * rhs) }
    public operator func *(rhs: Int64): Vp { Vp(this.value * Float64(rhs)) }
    public operator func /(rhs: Float64): Vp { Vp(this.value / rhs) }
    public operator func -(): Vp { Vp(-this.value) }
    public func toString(): String { "${this.value}vp" }
}

public struct Px <: ToString {
    public let value: Float64
    public init(value: Float64) { this.value = value }
    public func toVp(dpr: Float64): Vp { Vp(this.value / dpr) }
    public operator func +(rhs: Px): Px { Px(this.value + rhs.value) }
    public operator func -(rhs: Px): Px { Px(this.value - rhs.value) }
    public operator func *(rhs: Float64): Px { Px(this.value * rhs) }
    public operator func *(rhs: Int64): Px { Px(this.value * Float64(rhs)) }
    public func toString(): String { "${this.value}px" }
}

public struct Fp <: ToString {
    public let value: Float64
    public init(value: Float64) { this.value = value }
    public func toVp(fontScale: Float64): Vp { Vp(this.value * fontScale) }
    public operator func +(rhs: Fp): Fp { Fp(this.value + rhs.value) }
    public operator func -(rhs: Fp): Fp { Fp(this.value - rhs.value) }
    public operator func *(rhs: Float64): Fp { Fp(this.value * rhs) }
    public operator func *(rhs: Int64): Fp { Fp(this.value * Float64(rhs)) }
    public func toString(): String { "${this.value}fp" }
}

public struct Deg <: ToString {
    public let value: Float64
    public init(value: Float64) { this.value = value }
    public func toRad(): Rad { Rad(this.value * Float64.getPI() / 180.0) }
    public func toString(): String { "${this.value}deg" }
}

public struct Rad <: ToString {
    public let value: Float64
    public init(value: Float64) { this.value = value }
    public func toDeg(): Deg { Deg(this.value * 180.0 / Float64.getPI()) }
    public func toString(): String { "${this.value}rad" }
}

extend Int64 {
    public prop vp: Vp { get() { Vp(Float64(this)) } }
    public prop px: Px { get() { Px(Float64(this)) } }
    public prop fp: Fp { get() { Fp(Float64(this)) } }
    public prop deg: Deg { get() { Deg(Float64(this)) } }
    public prop rad: Rad { get() { Rad(Float64(this)) } }
}

extend Float64 {
    public prop vp: Vp { get() { Vp(this) } }
    public prop px: Px { get() { Px(this) } }
    public prop fp: Fp { get() { Fp(this) } }
    public prop deg: Deg { get() { Deg(this) } }
    public prop rad: Rad { get() { Rad(this) } }
}
