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
package fountain::f_font.ttf

public enum FontErrorKind {
    | InvalidFont
    | Unsupported
    | SizeLimit
    | InvalidArgument

    public func toString(): String {
        match (this) {
            case InvalidFont => "InvalidFont"
            case Unsupported => "Unsupported"
            case SizeLimit => "SizeLimit"
            case InvalidArgument => "InvalidArgument"
        }
    }
}

public class FontException <: Exception {
    public let kind: FontErrorKind

    public init(kind: FontErrorKind, message: String) {
        super(message)
        this.kind = kind
    }
}

/** 字体解析/渲染的安全上限；全部可通过命名参数覆盖。 */
public class FontLimits {
    public var maxFontBytes: Int64
    public var maxGlyphs: Int64
    public var maxPointsPerGlyph: Int64
    public var maxCompositeDepth: Int64
    public var maxCmapSegments: Int64
    public var maxKernPairs: Int64
    public var maxGlyphCacheBytes: Int64

    public init(
        maxFontBytes!: Int64 = 32 * 1024 * 1024,
        maxGlyphs!: Int64 = 65536,
        maxPointsPerGlyph!: Int64 = 10000,
        maxCompositeDepth!: Int64 = 8,
        maxCmapSegments!: Int64 = 4096,
        maxKernPairs!: Int64 = 65536,
        maxGlyphCacheBytes!: Int64 = 8 * 1024 * 1024
    ) {
        this.maxFontBytes = maxFontBytes
        this.maxGlyphs = maxGlyphs
        this.maxPointsPerGlyph = maxPointsPerGlyph
        this.maxCompositeDepth = maxCompositeDepth
        this.maxCmapSegments = maxCmapSegments
        this.maxKernPairs = maxKernPairs
        this.maxGlyphCacheBytes = maxGlyphCacheBytes
    }
}

public let FONT_DEFAULT_LIMITS = FontLimits()
