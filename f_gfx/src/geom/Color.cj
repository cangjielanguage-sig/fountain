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

import fountain::f_gfx.base.{Rgba8, quantize}

public struct Color <: ToString {
    public let red: Float64
    public let green: Float64
    public let blue: Float64
    public let alpha: Float64

    public init(red: Float64, green: Float64, blue: Float64, alpha!: Float64 = 1.0) {
        this.red = clampUnit(red)
        this.green = clampUnit(green)
        this.blue = clampUnit(blue)
        this.alpha = clampUnit(alpha)
    }

    public static let BLACK = Color(0.0, 0.0, 0.0)
    public static let WHITE = Color(1.0, 1.0, 1.0)
    public static let RED = Color(1.0, 0.0, 0.0)
    public static let GREEN = Color(0.0, 1.0, 0.0)
    public static let BLUE = Color(0.0, 0.0, 1.0)
    public static let TRANSPARENT = Color(0.0, 0.0, 0.0, alpha: 0.0)

    public static func fromRgba8(red: UInt8, green: UInt8, blue: UInt8, alpha!: UInt8 = 255): Color {
        Color(Float64(red) / 255.0, Float64(green) / 255.0, Float64(blue) / 255.0, alpha: Float64(alpha) / 255.0)
    }

    public func toRgba8(): Rgba8 {
        Rgba8(quantize(this.red), quantize(this.green), quantize(this.blue), alpha: quantize(this.alpha))
    }

    public func withAlpha(alpha: Float64): Color {
        Color(this.red, this.green, this.blue, alpha: alpha)
    }

    public func lerp(other: Color, t: Float64): Color {
        let k = clampUnit(t)
        Color(
            this.red + (other.red - this.red) * k,
            this.green + (other.green - this.green) * k,
            this.blue + (other.blue - this.blue) * k,
            alpha: this.alpha + (other.alpha - this.alpha) * k
        )
    }

    public func toString(): String {
        "Color(${this.red},${this.green},${this.blue},${this.alpha})"
    }
}

public func clampUnit(value: Float64): Float64 {
    if (value < 0.0) { 0.0 } else if (value > 1.0) { 1.0 } else { value }
}
