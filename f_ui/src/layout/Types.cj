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
package fountain::f_ui.layout

import std.collection.{ArrayList, HashMap}
import std.math.*
import fountain::f_font.engine.TextEngine
import fountain::f_font.shape.{TextStyle, WritingMode}
import fountain::f_font.layout.ParagraphLayout
import fountain::f_font.ttf.FontException
import fountain::f_ui.theme.TextStyleToken

public enum UiErrorKind {
    | InvalidArgument
    | InvalidTree
    | LimitExceeded
    | NotFound

    public func toString(): String {
        match (this) {
            case InvalidArgument => "InvalidArgument"
            case InvalidTree => "InvalidTree"
            case LimitExceeded => "LimitExceeded"
            case NotFound => "NotFound"
        }
    }
}

public class UiException <: Exception {
    public let kind: UiErrorKind

    public init(kind: UiErrorKind, message: String) {
        super(message)
        this.kind = kind
    }
}

public class UiLimits {
    public var maxNodes: Int64
    public var maxTreeDepth: Int64
    public var maxEffectReentry: Int64
    public var maxTextCacheEntries: Int64

    public init(maxNodes!: Int64 = 10000, maxTreeDepth!: Int64 = 64, maxEffectReentry!: Int64 = 100,
        maxTextCacheEntries!: Int64 = 4096) {
        this.maxNodes = maxNodes
        this.maxTreeDepth = maxTreeDepth
        this.maxEffectReentry = maxEffectReentry
        this.maxTextCacheEntries = maxTextCacheEntries
    }
}

public enum Alignment {
    | TopStart
    | TopCenter
    | TopEnd
    | CenterStart
    | Center
    | CenterEnd
    | BottomStart
    | BottomCenter
    | BottomEnd

    public func toString(): String {
        match (this) {
            case TopStart => "TopStart"
            case TopCenter => "TopCenter"
            case TopEnd => "TopEnd"
            case CenterStart => "CenterStart"
            case Center => "Center"
            case CenterEnd => "CenterEnd"
            case BottomStart => "BottomStart"
            case BottomCenter => "BottomCenter"
            case BottomEnd => "BottomEnd"
        }
    }
}

public enum Breakpoint {
    | Compact
    | Medium
    | Expanded

    public static func fromWidth(widthVp: Float64): Breakpoint {
        if (widthVp < 600.0) {
            Breakpoint.Compact
        } else if (widthVp < 840.0) {
            Breakpoint.Medium
        } else {
            Breakpoint.Expanded
        }
    }

    public func toString(): String {
        match (this) {
            case Compact => "compact"
            case Medium => "medium"
            case Expanded => "expanded"
        }
    }
}

/** 逻辑像素（vp）单位的安全区。 */
public class Insets {
    public let top: Float64
    public let right: Float64
    public let bottom: Float64
    public let left: Float64

    public init(top!: Float64 = 0.0, right!: Float64 = 0.0, bottom!: Float64 = 0.0, left!: Float64 = 0.0) {
        if (top < 0.0 || right < 0.0 || bottom < 0.0 || left < 0.0) {
            throw UiException(InvalidArgument, "安全区 inset 不能为负")
        }
        this.top = top
        this.right = right
        this.bottom = bottom
        this.left = left
    }

    public static func zero(): Insets {
        Insets()
    }
}

/** 布局方向：LTR 或 RTL 镜像。 */
public enum LayoutDirection {
    | Ltr
    | Rtl

    public func toString(): String {
        match (this) {
            case Ltr => "Ltr"
            case Rtl => "Rtl"
        }
    }
}

/** 布局环境：DPI、字体缩放、视口、安全区与可访问性开关。 */
var nextUiEnvId: Int64 = 1

public class UiEnv {
    public let id: Int64
    public let dpr: Float64
    public let fontScale: Float64
    public let viewportWidthVp: Float64
    public let viewportHeightVp: Float64
    public let safeArea: Insets
    public let reduceTransparency: Bool
    public let reduceMotion: Bool
    public let direction: LayoutDirection

    public init(dpr!: Float64 = 1.0, fontScale!: Float64 = 1.0, viewportWidthVp!: Float64 = 1024.0,
        viewportHeightVp!: Float64 = 768.0, safeArea!: Insets = Insets(),
        reduceTransparency!: Bool = false, reduceMotion!: Bool = false,
        direction!: LayoutDirection = LayoutDirection.Ltr) {
        if (dpr <= 0.0 || fontScale <= 0.0 || viewportWidthVp <= 0.0 || viewportHeightVp <= 0.0) {
            throw UiException(InvalidArgument, "dpr/fontScale/视口尺寸必须为正")
        }
        this.id = nextUiEnvId
        nextUiEnvId += 1
        this.dpr = dpr
        this.fontScale = fontScale
        this.viewportWidthVp = viewportWidthVp
        this.viewportHeightVp = viewportHeightVp
        this.safeArea = safeArea
        this.reduceTransparency = reduceTransparency
        this.reduceMotion = reduceMotion
        this.direction = direction
    }

    public func vpToPx(vp: Float64): Float64 {
        vp * this.dpr
    }

    public func fpToPx(fp: Float64): Float64 {
        fp * this.fontScale * this.dpr
    }

    public func contentWidthPx(): Float64 {
        (this.viewportWidthVp - this.safeArea.left - this.safeArea.right) * this.dpr
    }

    public func contentHeightPx(): Float64 {
        (this.viewportHeightVp - this.safeArea.top - this.safeArea.bottom) * this.dpr
    }

    public func contentOriginPx(): (Float64, Float64) {
        (this.safeArea.left * this.dpr, this.safeArea.top * this.dpr)
    }

    public func breakpointVp(): Breakpoint {
        Breakpoint.fromWidth(this.viewportWidthVp - this.safeArea.left - this.safeArea.right)
    }

    public func withViewport(widthVp: Float64, heightVp: Float64): UiEnv {
        UiEnv(dpr: this.dpr, fontScale: this.fontScale, viewportWidthVp: widthVp, viewportHeightVp: heightVp,
            safeArea: this.safeArea, reduceTransparency: this.reduceTransparency, reduceMotion: this.reduceMotion,
            direction: this.direction)
    }
}

/** 像素约束；最小不得大于最大。 */
public class Constraints {
    public let minWidth: Float64
    public let maxWidth: Float64
    public let minHeight: Float64
    public let maxHeight: Float64

    public init(minWidth: Float64, maxWidth: Float64, minHeight: Float64, maxHeight: Float64) {
        if (minWidth < 0.0 || minHeight < 0.0 || maxWidth < 0.0 || maxHeight < 0.0) {
            throw UiException(InvalidArgument, "约束尺寸不能为负")
        }
        if (minWidth > maxWidth || minHeight > maxHeight) {
            throw UiException(InvalidArgument, "约束 min 不能大于 max：${minWidth}>${maxWidth} 或 ${minHeight}>${maxHeight}")
        }
        this.minWidth = minWidth
        this.maxWidth = maxWidth
        this.minHeight = minHeight
        this.maxHeight = maxHeight
    }

    public static func loose(maxWidth: Float64, maxHeight: Float64): Constraints {
        Constraints(0.0, maxWidth, 0.0, maxHeight)
    }

    public static func tight(width: Float64, height: Float64): Constraints {
        Constraints(width, width, height, height)
    }

    public static func unbounded(): Constraints {
        Constraints(0.0, 1e9, 0.0, 1e9)
    }

    public func constrainWidth(w: Float64): Float64 {
        clampF(w, this.minWidth, this.maxWidth)
    }

    public func constrainHeight(h: Float64): Float64 {
        clampF(h, this.minHeight, this.maxHeight)
    }

    public func tighten(width: Float64, height: Float64): Constraints {
        Constraints(width, width, height, height)
    }

    public func withMaxWidth(maxW: Float64): Constraints {
        let capped = if (maxW < this.maxWidth) { maxW } else { this.maxWidth }
        let minW = if (this.minWidth > capped) { capped } else { this.minWidth }
        Constraints(minW, capped, this.minHeight, this.maxHeight)
    }

    public func withWidth(width: Float64): Constraints {
        let w = this.constrainWidth(width)
        Constraints(w, w, this.minHeight, this.maxHeight)
    }

    public func withHeight(height: Float64): Constraints {
        let h = this.constrainHeight(height)
        Constraints(this.minWidth, this.maxWidth, h, h)
    }

    public func equals(other: Constraints): Bool {
        this.minWidth == other.minWidth && this.maxWidth == other.maxWidth &&
            this.minHeight == other.minHeight && this.maxHeight == other.maxHeight
    }
}

public class LayoutBox {
    public var x: Float64
    public var y: Float64
    public var width: Float64
    public var height: Float64

    public init(x!: Float64 = 0.0, y!: Float64 = 0.0, width!: Float64 = 0.0, height!: Float64 = 0.0) {
        this.x = x
        this.y = y
        this.width = width
        this.height = height
    }

    public func right(): Float64 { this.x + this.width }
    public func bottom(): Float64 { this.y + this.height }
}

public class TextMeasureResult {
    public let width: Float64
    public let height: Float64
    public let lineCount: Int64
    public let layout: Option<ParagraphLayout>
    public let missingFont: Bool
    public let truncated: Bool

    public init(width: Float64, height: Float64, lineCount: Int64, layout: Option<ParagraphLayout>,
        missingFont: Bool, truncated: Bool) {
        this.width = width
        this.height = height
        this.lineCount = lineCount
        this.layout = layout
        this.missingFont = missingFont
        this.truncated = truncated
    }
}

/** 文本测量：接入 `f_font` 布局并缓存结果；缺字体时回退占位高度并标记。 */
public class TextMeasurer {
    let engine: TextEngine
    let cache = HashMap<String, TextMeasureResult>()
    let maxEntries: Int64
    var misses: Int64 = 0
    var hits: Int64 = 0

    public init(engine: TextEngine, maxEntries!: Int64 = 4096) {
        this.engine = engine
        this.maxEntries = if (maxEntries < 1) { 1 } else { maxEntries }
    }

    /** 字体注册/重注册后清空度量缓存，迫使下一帧按新字体重新测量。 */
    public func clearCache(): Unit {
        this.cache.clear()
    }

    public func measure(text: String, style: TextStyleToken, env: UiEnv, maxWidthPx: Option<Float64>,
        wrap: Bool): TextMeasureResult {
        let maxKey = match (maxWidthPx) {
            case Some(v) => v.toString()
            case None => "none"
        }
        let key = "${text}|${style.id}|${env.id}|${wrap}|${maxKey}"
        match (this.cache.get(key)) {
            case Some(r) =>
                this.hits += 1
                return r
            case None => ()
        }
        this.misses += 1
        let result = this.measureUncached(text, style, env, maxWidthPx, wrap)
        if (this.cache.size >= this.maxEntries) {
            this.cache.clear()
        }
        this.cache.add(key, result)
        result
    }

    func measureUncached(text: String, style: TextStyleToken, env: UiEnv, maxWidthPx: Option<Float64>,
        wrap: Bool): TextMeasureResult {
        let fontPx = env.fpToPx(style.fontSizeFp)
        let spacingPx = env.fpToPx(style.letterSpacing)
        let wm = if (style.vertical) { WritingMode.Vertical } else { WritingMode.Horizontal }
        let fontStyle = TextStyle(style.family, fontPx, weight: style.weight, letterSpacing: spacingPx,
            lineHeight: style.lineHeight, writingMode: wm)
        let fallbackHeight = fontPx * style.lineHeight
        try {
            let layout = if (wrap) {
                this.engine.layout(text, fontStyle, maxWidth: maxWidthPx)
            } else {
                this.engine.layout(text, fontStyle)
            }
            let lineCount = layout.lines.size
            var width = layout.width
            var height = layout.height
            var truncated = false
            if (lineCount == 0) {
                height = 0.0
            }
            match (maxWidthPx) {
                case Some(maxW) =>
                    if (!wrap && width > maxW) {
                        width = maxW
                        truncated = true
                    }
                    if (wrap && width > maxW) {
                        width = maxW
                    }
                case None => ()
            }
            TextMeasureResult(width, height, lineCount, Some(layout), false, truncated)
        } catch (e: FontException) {
            TextMeasureResult(0.0, fallbackHeight, 1, None, true, false)
        }
    }

    public func cacheHits(): Int64 { this.hits }
    public func cacheMisses(): Int64 { this.misses }
    public func cacheSize(): Int64 { this.cache.size }
    public func clear(): Unit { this.cache.clear() }
}

func clampF(v: Float64, lo: Float64, hi: Float64): Float64 {
    if (v < lo) { lo } else if (v > hi) { hi } else { v }
}
