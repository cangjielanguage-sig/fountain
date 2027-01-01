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

public class GfxLimits {
    public var maxBitmapPixels: Int64
    public var maxOffscreenBytes: Int64
    public var maxCacheBytes: Int64
    public var maxPngStreamBytes: Int64
    public var maxDecodePixelsPerImage: Int64
    public var decodePixelBudget: Int64
    public var maxGlassNestingDepth: Int64
    public var maxBlurRadius: Int64

    public init(
        maxBitmapPixels!: Int64 = 16 * 1024 * 1024,
        maxOffscreenBytes!: Int64 = 64 * 1024 * 1024,
        maxCacheBytes!: Int64 = 32 * 1024 * 1024,
        maxPngStreamBytes!: Int64 = 64 * 1024 * 1024,
        maxDecodePixelsPerImage!: Int64 = 16 * 1024 * 1024,
        decodePixelBudget!: Int64 = 64 * 1024 * 1024,
        maxGlassNestingDepth!: Int64 = 1,
        maxBlurRadius!: Int64 = 64
    ) {
        this.maxBitmapPixels = maxBitmapPixels
        this.maxOffscreenBytes = maxOffscreenBytes
        this.maxCacheBytes = maxCacheBytes
        this.maxPngStreamBytes = maxPngStreamBytes
        this.maxDecodePixelsPerImage = maxDecodePixelsPerImage
        this.decodePixelBudget = decodePixelBudget
        this.maxGlassNestingDepth = maxGlassNestingDepth
        this.maxBlurRadius = maxBlurRadius
    }

    public func validateBitmap(width: Int64, height: Int64): Unit {
        if (width <= 0 || height <= 0) {
            throw GfxException(InvalidArgument, "位图宽高必须为正：${width}x${height}")
        }
        if (width > this.maxBitmapPixels / height) {
            throw GfxException(SizeLimit, "位图像素数超过上限：${width}x${height} > ${this.maxBitmapPixels}")
        }
        if (width > Int64.Max / 4 / height) {
            throw GfxException(SizeLimit, "位图字节数溢出：${width}x${height}")
        }
    }

    public func validateBlurRadius(radius: Int64): Unit {
        if (radius < 0) {
            throw GfxException(InvalidArgument, "模糊半径不能为负：${radius}")
        }
        if (radius > this.maxBlurRadius) {
            throw GfxException(SizeLimit, "模糊半径超过上限：${radius} > ${this.maxBlurRadius}")
        }
    }
}

public let GFX_DEFAULT_LIMITS = GfxLimits()
