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
package fountain::f_font.engine

import std.time.*
import fountain::f_gfx.base.Bitmap
import fountain::f_gfx.geom.Color
import fountain::f_gfx.raster.TextRun
import fountain::f_font.ttf.*
import fountain::f_font.font.*
import fountain::f_font.shape.*
import fountain::f_font.layout.*
import fountain::f_font.glyph.*

public class FontStats {
    public var parseNs: Int64 = 0
    public var shapeNs: Int64 = 0
    public var layoutNs: Int64 = 0
    public var rasterNs: Int64 = 0
    public var rasterizedGlyphs: Int64 = 0
    public var cacheHits: Int64 = 0
    public var cacheMisses: Int64 = 0
    public var missingGlyphs: Int64 = 0
    public var cacheBytes: Int64 = 0

    public init() {}
}

/** 统一门面：持有注册表、整形器、布局器、字形缓存与诊断统计。 */
public class TextEngine {
    let origin: MonoTime = MonoTime.now()
    public let registry: FontRegistry = FontRegistry()
    public let cache: GlyphCache
    public let limits: FontLimits
    public let stats: FontStats = FontStats()
    public var diagnosticsEnabled: Bool = true
    public let shaper: TextShaper
    let layoutEngine: TextLayout
    let rasterizer: GlyphRasterizer
    let runBuilder: TextRunBuilder

    public init(limits!: FontLimits = FONT_DEFAULT_LIMITS, shaper!: TextShaper = BasicShaper()) {
        this.limits = limits
        this.cache = GlyphCache(maxBytes: limits.maxGlyphCacheBytes)
        this.shaper = shaper
        this.layoutEngine = TextLayout(shaper: shaper)
        this.rasterizer = GlyphRasterizer(limits: limits)
        this.runBuilder = TextRunBuilder(this.registry, cache: this.cache, rasterizer: this.rasterizer)
    }

    func nowNs(): Int64 {
        (MonoTime.now() - this.origin).toNanoseconds()
    }

    public func register(bytes: Array<Byte>, family: String, weight!: Int64 = 400,
        slant!: FontSlant = FontSlant.Upright): FontFace {
        let t0 = this.nowNs()
        let parsed = TrueTypeFont.parse(bytes, limits: this.limits)
        let face = this.registry.register(parsed, family, weight: weight, slant: slant)
        if (this.diagnosticsEnabled) {
            this.stats.parseNs += this.nowNs() - t0
        }
        face
    }

    public func registerFont(font: TrueTypeFont, family: String, weight!: Int64 = 400,
        slant!: FontSlant = FontSlant.Upright): FontFace {
        this.registry.register(font, family, weight: weight, slant: slant)
    }

    public func setDefaultFallback(families: Array<String>): Unit {
        this.registry.setDefaultFallback(families)
    }

    public func setFamilyFallback(family: String, families: Array<String>): Unit {
        this.registry.setFamilyFallback(family, families)
    }

    public func shape(text: String, style: TextStyle): ShapedText {
        let t0 = this.nowNs()
        let shaped = this.shaper.shape(text, style, this.registry)
        if (this.diagnosticsEnabled) {
            this.stats.shapeNs += this.nowNs() - t0
            this.stats.missingGlyphs += shaped.missingCount
        }
        shaped
    }

    public func layout(text: String, style: TextStyle, maxWidth!: Option<Float64> = None): ParagraphLayout {
        let t0 = this.nowNs()
        let result = this.layoutEngine.layout(text, style, this.registry, maxWidth: maxWidth)
        if (this.diagnosticsEnabled) {
            this.stats.layoutNs += this.nowNs() - t0
            this.stats.missingGlyphs += result.missingGlyphs
        }
        result
    }

    public func rasterize(fontId: Int64, glyphId: Int64, sizePx: Float64): Option<Bitmap> {
        let face = match (this.registry.face(fontId)) {
            case Some(f) => f
            case None => return None
        }
        let sizeQ = quantizeSizePx(sizePx)
        let key = this.cache.key(fontId, glyphId, sizeQ)
        let t0 = this.nowNs()
        var result: Option<Bitmap> = None
        match (this.cache.lookup(key)) {
            case Some(b) => result = Some(b)
            case None =>
                match (this.rasterizer.rasterize(face.font, glyphId, Float64(sizeQ) / 4.0)) {
                    case Some(b) =>
                        this.cache.store(key, b)
                        this.cache.rasterizedCount += 1
                        result = Some(b)
                    case None => result = None
                }
        }
        if (this.diagnosticsEnabled) {
            this.stats.rasterNs += this.nowNs() - t0
            this.syncCacheStats()
        }
        result
    }

    public func buildRuns(layout: ParagraphLayout, originX: Float64, originY: Float64, color: Color): Array<TextRun> {
        let t0 = this.nowNs()
        let beforeRasterized = this.cache.rasterizedCount
        let runs = this.runBuilder.build(layout, originX, originY, color)
        if (this.diagnosticsEnabled) {
            this.stats.rasterNs += this.nowNs() - t0
            this.stats.rasterizedGlyphs += this.cache.rasterizedCount - beforeRasterized
            this.syncCacheStats()
        }
        runs
    }

    public func clearCache(): Unit {
        this.cache.clear()
        if (this.diagnosticsEnabled) {
            this.stats.cacheBytes = this.cache.usedBytes()
        }
    }

    func syncCacheStats(): Unit {
        this.stats.cacheHits = this.cache.hits()
        this.stats.cacheMisses = this.cache.misses()
        this.stats.cacheBytes = this.cache.usedBytes()
    }
}
