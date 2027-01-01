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
package fountain::f_gfx.base

public struct Rgba8 <: Equatable<Rgba8> & ToString {
    public let red: UInt8
    public let green: UInt8
    public let blue: UInt8
    public let alpha: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8, alpha!: UInt8 = 255) {
        this.red = red
        this.green = green
        this.blue = blue
        this.alpha = alpha
    }

    public static let transparent = Rgba8(0, 0, 0, alpha: 0)

    public operator func ==(other: Rgba8): Bool {
        this.red == other.red && this.green == other.green && this.blue == other.blue && this.alpha == other.alpha
    }

    public func toString(): String {
        "rgba(${this.red},${this.green},${this.blue},${this.alpha})"
    }
}

/** RGBA8 位图：行优先、非预乘，pixels.size == width * height * 4。 */
public class Bitmap {
    public let width: Int64
    public let height: Int64
    public let pixels: Array<Byte>

    public init(width: Int64, height: Int64, limits!: GfxLimits = GFX_DEFAULT_LIMITS) {
        limits.validateBitmap(width, height)
        this.width = width
        this.height = height
        this.pixels = Array<Byte>(Int64(width * height) * 4, repeat: 0)
    }

    public static func fromPixels(width: Int64, height: Int64, pixels: Array<Byte>, limits!: GfxLimits = GFX_DEFAULT_LIMITS): Bitmap {
        let bitmap = Bitmap(width, height, limits: limits)
        if (pixels.size != bitmap.pixels.size) {
            throw GfxException(InvalidArgument, "像素数组长度不匹配：${pixels.size}")
        }
        for (i in 0..pixels.size) {
            bitmap.pixels[i] = pixels[i]
        }
        bitmap
    }

    public func clear(): Unit {
        for (i in 0..this.pixels.size) {
            this.pixels[i] = 0
        }
    }

    public func validateCoordinate(x: Int64, y: Int64): Unit {
        if (x < 0 || y < 0 || x >= this.width || y >= this.height) {
            throw GfxException(InvalidArgument, "像素坐标越界：(${x},${y})")
        }
    }

    public func pixel(x: Int64, y: Int64): Rgba8 {
        this.validateCoordinate(x, y)
        let index = (y * this.width + x) * 4
        Rgba8(this.pixels[index], this.pixels[index + 1], this.pixels[index + 2], alpha: this.pixels[index + 3])
    }

    public func setPixel(x: Int64, y: Int64, color: Rgba8): Unit {
        this.validateCoordinate(x, y)
        let index = (y * this.width + x) * 4
        this.pixels[index] = color.red
        this.pixels[index + 1] = color.green
        this.pixels[index + 2] = color.blue
        this.pixels[index + 3] = color.alpha
    }

    public func fill(color: Rgba8): Unit {
        for (y in 0..this.height) {
            for (x in 0..this.width) {
                let index = (y * this.width + x) * 4
                this.pixels[index] = color.red
                this.pixels[index + 1] = color.green
                this.pixels[index + 2] = color.blue
                this.pixels[index + 3] = color.alpha
            }
        }
    }

    /** 以预乘 RGBA 计算 source-over 并写回非预乘 RGBA8。 */
    public func blend(x: Int64, y: Int64, source: Rgba8): Unit {
        this.validateCoordinate(x, y)
        let index = (y * this.width + x) * 4
        let sa = Float64(source.alpha) / 255.0
        let da = Float64(this.pixels[index + 3]) / 255.0
        let outA = sa + da * (1.0 - sa)
        if (outA <= 0.0) {
            this.pixels[index] = 0
            this.pixels[index + 1] = 0
            this.pixels[index + 2] = 0
            this.pixels[index + 3] = 0
            return
        }
        let sr = Float64(source.red) / 255.0 * sa
        let sg = Float64(source.green) / 255.0 * sa
        let sb = Float64(source.blue) / 255.0 * sa
        let dr = Float64(this.pixels[index]) / 255.0 * da
        let dg = Float64(this.pixels[index + 1]) / 255.0 * da
        let db = Float64(this.pixels[index + 2]) / 255.0 * da
        let outR = (sr + dr * (1.0 - sa)) / outA
        let outG = (sg + dg * (1.0 - sa)) / outA
        let outB = (sb + db * (1.0 - sa)) / outA
        this.pixels[index] = quantize(outR)
        this.pixels[index + 1] = quantize(outG)
        this.pixels[index + 2] = quantize(outB)
        this.pixels[index + 3] = quantize(outA)
    }

    public func clone(): Bitmap {
        Bitmap.fromPixels(this.width, this.height, this.pixels)
    }

    public func equalsBitmap(other: Bitmap): Bool {
        if (this.width != other.width || this.height != other.height) {
            return false
        }
        for (i in 0..this.pixels.size) {
            if (this.pixels[i] != other.pixels[i]) {
                return false
            }
        }
        true
    }

    public func countNonZeroPixels(): Int64 {
        var count = 0
        for (y in 0..this.height) {
            for (x in 0..this.width) {
                if (this.pixels[(y * this.width + x) * 4 + 3] != 0) {
                    count += 1
                }
            }
        }
        count
    }
}

public func quantize(value: Float64): UInt8 {
    let clamped = if (value <= 0.0) { 0.0 } else if (value >= 1.0) { 1.0 } else { value }
    let scaled = clamped * 255.0 + 0.5
    UInt8(Int64(scaled))
}
