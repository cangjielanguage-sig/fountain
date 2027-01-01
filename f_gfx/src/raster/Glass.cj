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

import fountain::f_gfx.base.*
import fountain::f_gfx.geom.*

public enum GlassQuality {
    | Off
    | Low
    | Medium
    | High

    public func toString(): String {
        match (this) {
            case Off => "Off"
            case Low => "Low"
            case Medium => "Medium"
            case High => "High"
        }
    }
}

public class GlassStyle {
    public let blurRadius: Float64
    public let tint: Color
    public let vibrancy: Float64
    public let refraction: Float64
    public let highlight: Float64
    public let quality: GlassQuality
    public let opaqueFallback: Bool

    public init(
        blurRadius!: Float64 = 8.0,
        tint!: Color = Color(0.85, 0.9, 1.0, alpha: 0.35),
        vibrancy!: Float64 = 0.0,
        refraction!: Float64 = 0.0,
        highlight!: Float64 = 0.0,
        quality!: GlassQuality = Low,
        opaqueFallback!: Bool = false
    ) {
        if (blurRadius < 0.0 || refraction < 0.0 || highlight < 0.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "玻璃参数不能为负")
        }
        if (refraction > 1.0 || highlight > 1.0) {
            throw GfxException(GfxErrorKind.InvalidArgument, "折射/高光强度必须在 0–1 之间")
        }
        this.blurRadius = blurRadius
        this.tint = tint
        this.vibrancy = vibrancy
        this.refraction = refraction
        this.highlight = highlight
        this.quality = quality
        this.opaqueFallback = opaqueFallback
    }
}
