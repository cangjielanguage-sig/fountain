/*
Copyright (c) 2026 WuJingrun（吴京润）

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
package fountain::f_qrcode

import std.collection.ArrayList
import std.math.*
import fountain::f_svg.SvgColor

public enum QrLayout <: Equatable<QrLayout> & ToString {
    | Square
    | Circular

    public operator func ==(that: QrLayout): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case Square => "Square"
            case Circular => "Circular"
        }
    }
}

public enum QrModuleShape <: Equatable<QrModuleShape> & ToString {
    | Square
    | RoundedSquare(Float64)
    | Circle
    | Diamond
    | Triangle
    | Hexagon
    | Star
    | Leaf
    | Connected
    | CustomPath(String)

    public operator func ==(that: QrModuleShape): Bool {
        match ((this, that)) {
            case (Square, Square) => true
            case (RoundedSquare(a), RoundedSquare(b)) => a == b
            case (Circle, Circle) => true
            case (Diamond, Diamond) => true
            case (Triangle, Triangle) => true
            case (Hexagon, Hexagon) => true
            case (Star, Star) => true
            case (Leaf, Leaf) => true
            case (Connected, Connected) => true
            case (CustomPath(a), CustomPath(b)) => a == b
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Square => "Square"
            case RoundedSquare(radius) => "RoundedSquare(${radius})"
            case Circle => "Circle"
            case Diamond => "Diamond"
            case Triangle => "Triangle"
            case Hexagon => "Hexagon"
            case Star => "Star"
            case Leaf => "Leaf"
            case Connected => "Connected"
            case CustomPath(path) => "CustomPath(${path})"
        }
    }
}

public enum QrFinderShape <: Equatable<QrFinderShape> & ToString {
    | Square
    | Rounded(Float64)
    | Circle
    | Leaf
    | CustomPath(String)

    public operator func ==(that: QrFinderShape): Bool {
        match ((this, that)) {
            case (Square, Square) => true
            case (Rounded(a), Rounded(b)) => a == b
            case (Circle, Circle) => true
            case (Leaf, Leaf) => true
            case (CustomPath(a), CustomPath(b)) => a == b
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Square => "Square"
            case Rounded(radius) => "Rounded(${radius})"
            case Circle => "Circle"
            case Leaf => "Leaf"
            case CustomPath(path) => "CustomPath(${path})"
        }
    }
}

public enum QrBackgroundShape <: Equatable<QrBackgroundShape> & ToString {
    | Rect
    | Rounded(Float64)
    | Circle
    | Capsule
    | Hexagon
    | CustomPath(String)
    | NoBackground

    public operator func ==(that: QrBackgroundShape): Bool {
        match ((this, that)) {
            case (Rect, Rect) => true
            case (Rounded(a), Rounded(b)) => a == b
            case (Circle, Circle) => true
            case (Capsule, Capsule) => true
            case (Hexagon, Hexagon) => true
            case (CustomPath(a), CustomPath(b)) => a == b
            case (NoBackground, NoBackground) => true
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Rect => "Rect"
            case Rounded(radius) => "Rounded(${radius})"
            case Circle => "Circle"
            case Capsule => "Capsule"
            case Hexagon => "Hexagon"
            case CustomPath(path) => "CustomPath(${path})"
            case NoBackground => "NoBackground"
        }
    }
}

public enum QrGradientKind <: Equatable<QrGradientKind> & ToString {
    | Linear
    | Radial

    public operator func ==(that: QrGradientKind): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case Linear => "Linear"
            case Radial => "Radial"
        }
    }
}

public enum QrFrameTextPosition <: Equatable<QrFrameTextPosition> & ToString {
    | Top
    | Bottom

    public operator func ==(that: QrFrameTextPosition): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case Top => "Top"
            case Bottom => "Bottom"
        }
    }
}

public class QrGradientStop {
    public var offset: Float64
    public var color: String
    public var opacity: Float64

    public init(offset!: Float64 = 0.0, color!: String = "#000000", opacity!: Float64 = 1.0) {
        this.offset = offset
        this.color = color
        this.opacity = opacity
    }
}

public class QrGradient {
    public var kind: QrGradientKind
    public var stops: Array<QrGradientStop>
    public var x1: Float64 = 0.0
    public var y1: Float64 = 0.0
    public var x2: Float64 = 1.0
    public var y2: Float64 = 0.0
    public var cx: Float64 = 0.5
    public var cy: Float64 = 0.5
    public var radius: Float64 = 0.5

    public init(kind!: QrGradientKind = QrGradientKind.Linear, stops!: Array<QrGradientStop> = Array<QrGradientStop>()) {
        this.kind = kind
        this.stops = stops
    }

    public static func linear(start!: String, end!: String): QrGradient {
        QrGradient(
            kind: QrGradientKind.Linear,
            stops: [QrGradientStop(offset: 0.0, color: start), QrGradientStop(offset: 1.0, color: end)]
        )
    }

    public static func radial(center!: String, edge!: String): QrGradient {
        QrGradient(
            kind: QrGradientKind.Radial,
            stops: [QrGradientStop(offset: 0.0, color: center), QrGradientStop(offset: 1.0, color: edge)]
        )
    }
}

public class QrLogo {
    public var href: String
    public var ratio: Float64
    public var clearModules: Bool
    public var padding: Float64
    public var background: ?String
    public var rounding: Float64

    public init(
        href!: String,
        ratio!: Float64 = 0.20,
        clearModules!: Bool = true,
        padding!: Float64 = 0.5,
        background!: ?String = Some("#ffffff"),
        rounding!: Float64 = 0.0
    ) {
        this.href = href
        this.ratio = ratio
        this.clearModules = clearModules
        this.padding = padding
        this.background = background
        this.rounding = rounding
    }

    public static func fromPng(png: Array<Byte>, ratio!: Float64 = 0.20): QrLogo {
        QrLogo(href: "data:image/png;base64," + qrBase64Encode(png), ratio: ratio)
    }
}

public class QrFrame {
    public var shape: QrBackgroundShape
    public var text: ?String
    public var textPosition: QrFrameTextPosition
    public var padding: Float64
    public var borderWidth: Float64
    public var borderColor: ?String
    public var background: ?String
    public var foreground: String

    public init() {
        this.shape = QrBackgroundShape.Rounded(0.08)
        this.text = None
        this.textPosition = QrFrameTextPosition.Bottom
        this.padding = 2.0
        this.borderWidth = 0.0
        this.borderColor = None
        this.background = Some("#ffffff")
        this.foreground = "#000000"
    }
}

public class QrStyle {
    public var dataShape: QrModuleShape
    public var alignmentShape: ?QrModuleShape
    public var timingShape: ?QrModuleShape
    public var finderShape: QrFinderShape
    public var foreground: ?String
    public var foregroundGradient: ?QrGradient
    public var background: ?String
    public var backgroundGradient: ?QrGradient
    public var finderOuterColor: ?String
    public var finderInnerColor: ?String
    public var alignmentColor: ?String
    public var timingColor: ?String
    public var moduleInset: Float64
    public var backgroundShape: QrBackgroundShape
    public var logo: ?QrLogo
    public var frameStyle: ?QrFrame
    public var shadow: Bool
    public var glow: Bool
    /** 是否启用辐射状太阳码布局（`sunCode()` 预设）；等同于 `QrLayout.Circular`。 */
    public var circular: Bool

    public init() {
        this.dataShape = QrModuleShape.Square
        this.alignmentShape = None
        this.timingShape = None
        this.finderShape = QrFinderShape.Square
        this.foreground = None
        this.foregroundGradient = None
        this.background = None
        this.backgroundGradient = None
        this.finderOuterColor = None
        this.finderInnerColor = None
        this.alignmentColor = None
        this.timingColor = None
        this.moduleInset = 0.0
        this.backgroundShape = QrBackgroundShape.Rect
        this.logo = None
        this.frameStyle = None
        this.shadow = false
        this.glow = false
        this.circular = false
    }

    public static func classic(): QrStyle {
        QrStyle()
    }

    public static func rounded(radius!: Float64 = 0.25): QrStyle {
        let style = QrStyle()
        style.dataShape = QrModuleShape.RoundedSquare(radius)
        style.finderShape = QrFinderShape.Rounded(radius)
        style
    }

    public static func dots(): QrStyle {
        let style = QrStyle()
        style.dataShape = QrModuleShape.Circle
        style.finderShape = QrFinderShape.Circle
        style.moduleInset = 0.05
        style
    }

    public static func liquid(): QrStyle {
        let style = QrStyle()
        style.dataShape = QrModuleShape.Connected
        style.finderShape = QrFinderShape.Circle
        style
    }

    public static func gradient(start!: String, end!: String): QrStyle {
        let style = QrStyle()
        style.foregroundGradient = QrGradient.linear(start: start, end: end)
        style
    }

    public static func neon(color!: String = "#00e5ff"): QrStyle {
        let style = QrStyle()
        style.foreground = Some(color)
        style.background = Some("#0b1220")
        style.finderOuterColor = Some(color)
        style.finderInnerColor = Some("#ffffff")
        style.glow = true
        style
    }

    public static func image(logo!: QrLogo): QrStyle {
        let style = QrStyle()
        style.logo = Some(logo)
        style
    }

    public static func frame(frame!: QrFrame): QrStyle {
        let style = QrStyle()
        style.frameStyle = Some(frame)
        style
    }

    public static func sunCode(logo!: ?QrLogo = None): QrStyle {
        let style = QrStyle()
        style.circular = true
        style.dataShape = QrModuleShape.Circle
        style.moduleInset = 0.06
        style.finderShape = QrFinderShape.Circle
        style.backgroundShape = QrBackgroundShape.Circle
        style.background = Some("#ffffff")
        match (logo) {
            case Some(value) => style.logo = Some(value)
            case None => ()
        }
        style
    }
}

public class QrRenderOptions {
    public var moduleSize: Float64
    public var outputSize: ?Float64
    public var margin: ?Int64
    public var foreground: String
    public var background: ?String
    public var style: QrStyle
    public var layout: QrLayout
    public var title: ?String
    public var strict: Bool
    public var pngWidth: ?Int64
    public var pngHeight: ?Int64

    public init() {
        this.moduleSize = 8.0
        this.outputSize = None
        this.margin = None
        this.foreground = "#000000"
        this.background = Some("#ffffff")
        this.style = QrStyle.classic()
        this.layout = QrLayout.Square
        this.title = None
        this.strict = false
        this.pngWidth = None
        this.pngHeight = None
    }
}

func qrBase64Char(alphabet: Array<Byte>, index: Int64): String {
    String([Rune(UInt32(alphabet[index]))])
}

func qrBase64Encode(data: Array<Byte>): String {
    let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".toArray()
    let sb = StringBuilder()
    var i = 0
    while (i + 2 < data.size) {
        let n = (Int64(data[i]) << 16) | (Int64(data[i + 1]) << 8) | Int64(data[i + 2])
        sb.append(qrBase64Char(alphabet, (n >> 18) & 63))
        sb.append(qrBase64Char(alphabet, (n >> 12) & 63))
        sb.append(qrBase64Char(alphabet, (n >> 6) & 63))
        sb.append(qrBase64Char(alphabet, n & 63))
        i += 3
    }
    let remaining = data.size - i
    if (remaining == 1) {
        let n = Int64(data[i]) << 16
        sb.append(qrBase64Char(alphabet, (n >> 18) & 63))
        sb.append(qrBase64Char(alphabet, (n >> 12) & 63))
        sb.append("==")
    } else if (remaining == 2) {
        let n = (Int64(data[i]) << 16) | (Int64(data[i + 1]) << 8)
        sb.append(qrBase64Char(alphabet, (n >> 18) & 63))
        sb.append(qrBase64Char(alphabet, (n >> 12) & 63))
        sb.append(qrBase64Char(alphabet, (n >> 6) & 63))
        sb.append("=")
    }
    sb.toString()
}

func qrPathTemplateValid(template: String): Bool {
    var hasMove = false
    var hasClose = false
    for (b in template.toArray()) {
        if (b == UInt8(77) || b == UInt8(109)) {
            hasMove = true
        }
        if (b == UInt8(90) || b == UInt8(122)) {
            hasClose = true
        }
    }
    hasMove && hasClose
}

class QrLogoFit {
    let enabled: Bool
    let overlaps: Bool
    let logoHalf: Float64
    let clearHalf: Float64

    init(enabled!: Bool, overlaps!: Bool, logoHalf!: Float64, clearHalf!: Float64) {
        this.enabled = enabled
        this.overlaps = overlaps
        this.logoHalf = logoHalf
        this.clearHalf = clearHalf
    }
}

/** 在模块坐标下计算居中 Logo 的可用尺寸；与功能图案重叠时确定性收缩，无法容纳时禁用。 */
func qrLogoFit(code: QrCode, logo: QrLogo): QrLogoFit {
    if (logo.ratio <= 0.0) {
        return QrLogoFit(enabled: false, overlaps: false, logoHalf: 0.0, clearHalf: 0.0)
    }
    let w = Float64(code.width())
    let h = Float64(code.height())
    let side = if (w < h) {
        w
    } else {
        h
    }
    let ratio = if (logo.ratio > 1.5) {
        1.5
    } else {
        logo.ratio
    }
    let padding = if (logo.padding < 0.0) {
        0.0
    } else {
        logo.padding
    }
    let logoSize = ratio * side
    let requestedClearHalf = (logoSize + 2.0 * padding) / 2.0
    let cx = w / 2.0
    let cy = h / 2.0
    var maxClearHalf = 1000000.0
    for (y in 0..code.height()) {
        for (x in 0..code.width()) {
            if (!code.isFunctionModule(x, y)) {
                continue
            }
            let fx = Float64(x)
            let fy = Float64(y)
            let dx = if (cx < fx) {
                fx - cx
            } else if (cx > fx + 1.0) {
                cx - (fx + 1.0)
            } else {
                0.0
            }
            let dy = if (cy < fy) {
                fy - cy
            } else if (cy > fy + 1.0) {
                cy - (fy + 1.0)
            } else {
                0.0
            }
            let allowed = if (dx > dy) {
                dx
            } else {
                dy
            }
            if (allowed < maxClearHalf) {
                maxClearHalf = allowed
            }
        }
    }
    let overlaps = requestedClearHalf > maxClearHalf
    var clearHalf = requestedClearHalf
    if (overlaps) {
        clearHalf = maxClearHalf - 0.000001
        if (clearHalf < 0.0) {
            clearHalf = 0.0
        }
    }
    var logoHalf = clearHalf - padding
    if (logoHalf < 0.0) {
        logoHalf = 0.0
    }
    QrLogoFit(enabled: logoHalf > 0.000001, overlaps: overlaps, logoHalf: logoHalf, clearHalf: clearHalf)
}

public class QrStyleValidator {
    public static func contrastRatio(foreground: String, background: String): Float64 {
        let fg = match (SvgColor.tryParse(foreground)) {
            case Some(color) => color
            case None => throw QrException("非法前景色：${foreground}", kind: QrErrorKind.InvalidArgument)
        }
        let bg = match (SvgColor.tryParse(background)) {
            case Some(color) => color
            case None => throw QrException("非法背景色：${background}", kind: QrErrorKind.InvalidArgument)
        }
        let l1 = qrRelativeLuminance(fg)
        let l2 = qrRelativeLuminance(bg)
        let lighter = if (l1 > l2) {
            l1
        } else {
            l2
        }
        let darker = if (l1 > l2) {
            l2
        } else {
            l1
        }
        (lighter + 0.05) / (darker + 0.05)
    }

    public static func validate(code: QrCode, options: QrRenderOptions): Array<QrStyleWarning> {
        let warnings = ArrayList<QrStyleWarning>()
        let style = options.style
        let standardQuiet = code.quietZone()
        let margin = match (options.margin) {
            case Some(value) => value
            case None => standardQuiet
        }
        if (margin < standardQuiet) {
            warnings.add(QrStyleWarning(kind: QrStyleWarningKind.SmallQuietZone, message: "静区 ${margin} 小于标准 ${standardQuiet}"))
        }
        // 颜色校验
        var invalidColor = false
        let fgText = match (style.foreground) {
            case Some(value) => value
            case None => options.foreground
        }
        if (SvgColor.tryParse(fgText).isNone()) {
            invalidColor = true
        }
        let bgText = match (style.background) {
            case Some(value) => Some(value)
            case None => options.background
        }
        match (bgText) {
            case Some(value) =>
                if (SvgColor.tryParse(value).isNone()) {
                    invalidColor = true
                }
            case None => ()
        }
        match (style.foregroundGradient) {
            case Some(gradient) =>
                if (gradient.stops.size == 0) {
                    invalidColor = true
                }
                for (stop in gradient.stops) {
                    if (SvgColor.tryParse(stop.color).isNone()) {
                        invalidColor = true
                    }
                }
            case None => ()
        }
        match (style.backgroundGradient) {
            case Some(gradient) =>
                if (gradient.stops.size == 0) {
                    invalidColor = true
                }
                for (stop in gradient.stops) {
                    if (SvgColor.tryParse(stop.color).isNone()) {
                        invalidColor = true
                    }
                }
            case None => ()
        }
        let extraColors: Array<?String> = [
            style.finderOuterColor, style.finderInnerColor, style.alignmentColor, style.timingColor
        ]
        for (maybeColor in extraColors) {
            match (maybeColor) {
                case Some(value) =>
                    if (SvgColor.tryParse(value).isNone()) {
                        invalidColor = true
                    }
                case None => ()
            }
        }
        match (style.logo) {
            case Some(logo) =>
                if (logo.ratio > 0.0) {
                    match (logo.background) {
                        case Some(value) =>
                            if (SvgColor.tryParse(value).isNone()) {
                                invalidColor = true
                            }
                        case None => ()
                    }
                }
            case None => ()
        }
        match (style.frameStyle) {
            case Some(frame) =>
                if (SvgColor.tryParse(frame.foreground).isNone()) {
                    invalidColor = true
                }
                match (frame.background) {
                    case Some(value) =>
                        if (SvgColor.tryParse(value).isNone()) {
                            invalidColor = true
                        }
                    case None => ()
                }
                match (frame.borderColor) {
                    case Some(value) =>
                        if (SvgColor.tryParse(value).isNone()) {
                            invalidColor = true
                        }
                    case None => ()
                }
            case None => ()
        }
        if (invalidColor) {
            warnings.add(QrStyleWarning(kind: QrStyleWarningKind.InvalidColor, message: "存在无法解析的颜色值"))
        } else {
            match (bgText) {
                case Some(bg) =>
                    var minRatio = QrStyleValidator.contrastRatio(fgText, bg)
                    match (style.foregroundGradient) {
                        case Some(gradient) =>
                            for (stop in gradient.stops) {
                                let ratio = QrStyleValidator.contrastRatio(stop.color, bg)
                                if (ratio < minRatio) {
                                    minRatio = ratio
                                }
                            }
                        case None => ()
                    }
                    if (minRatio < 3.0) {
                        warnings.add(QrStyleWarning(kind: QrStyleWarningKind.LowContrast, message: "前景/背景对比度不足 3:1"))
                    }
                case None => ()
            }
        }
        // Logo 校验
        match (style.logo) {
            case Some(logo) =>
                if (logo.ratio > 0.0) {
                    if (!logo.href.startsWith("data:image/png;base64,")) {
                        warnings.add(QrStyleWarning(kind: QrStyleWarningKind.InvalidLogo, message: "Logo 仅支持 data:image/png;base64,"))
                    }
                    if (logo.ratio > 0.25) {
                        warnings.add(QrStyleWarning(kind: QrStyleWarningKind.LargeLogo, message: "Logo 比例 ${logo.ratio} 超过 0.25"))
                    }
                    let lowEcc = match (code.ecc()) {
                        case Some(QrEccLevel.Q) => false
                        case Some(QrEccLevel.H) => false
                        case _ => true
                    }
                    if (logo.clearModules && lowEcc) {
                        warnings.add(QrStyleWarning(kind: QrStyleWarningKind.LowEccForLogo, message: "清模块 Logo 建议使用 Q/H 纠错等级"))
                    }
                    let circular = options.layout == QrLayout.Circular || style.circular
                    if (!circular) {
                        let fit = qrLogoFit(code, logo)
                        if (fit.overlaps) {
                            warnings.add(QrStyleWarning(
                                kind: QrStyleWarningKind.LogoOverlapsFunctionPattern,
                                message: "Logo 与功能图案重叠，渲染时将收缩或跳过"
                            ))
                        }
                    }
                }
            case None => ()
        }
        // 模块覆盖率与形状参数
        var coverage = false
        if (style.moduleInset < 0.0 || style.moduleInset >= 0.45) {
            coverage = true
        }
        if (style.dataShape == QrModuleShape.Connected && style.moduleInset > 0.25) {
            coverage = true
        }
        if (coverage) {
            warnings.add(QrStyleWarning(kind: QrStyleWarningKind.NonStandardModuleCoverage, message: "模块内缩过大或连通样式覆盖率不足"))
        }
        var unsupported = false
        qrValidateModuleShape(style.dataShape, warnings)
        match (style.alignmentShape) {
            case Some(shape) => qrValidateModuleShape(shape, warnings)
            case None => ()
        }
        match (style.timingShape) {
            case Some(shape) => qrValidateModuleShape(shape, warnings)
            case None => ()
        }
        match (style.finderShape) {
            case QrFinderShape.Rounded(radius) =>
                if (radius < 0.0 || radius > 0.5) {
                    unsupported = true
                }
            case QrFinderShape.CustomPath(template) =>
                if (!qrPathTemplateValid(template)) {
                    unsupported = true
                }
            case _ => ()
        }
        qrValidateBackgroundShape(style.backgroundShape, warnings)
        match (style.frameStyle) {
            case Some(frame) => qrValidateBackgroundShape(frame.shape, warnings)
            case None => ()
        }
        if (unsupported) {
            warnings.add(QrStyleWarning(kind: QrStyleWarningKind.UnsupportedShape, message: "存在不受支持的形状参数或路径模板"))
        }
        warnings.toArray()
    }
}

func qrValidateModuleShape(shape: QrModuleShape, warnings: ArrayList<QrStyleWarning>): Unit {
    match (shape) {
        case QrModuleShape.CustomPath(template) =>
            if (!qrPathTemplateValid(template)) {
                warnings.add(QrStyleWarning(kind: QrStyleWarningKind.UnsupportedShape, message: "自定义模块路径模板缺少 M/Z"))
            }
        case QrModuleShape.RoundedSquare(radius) =>
            if (radius < 0.0 || radius > 0.5) {
                warnings.add(QrStyleWarning(kind: QrStyleWarningKind.UnsupportedShape, message: "圆角模块半径必须在 0..0.5"))
            }
        case _ => ()
    }
}

func qrValidateBackgroundShape(shape: QrBackgroundShape, warnings: ArrayList<QrStyleWarning>): Unit {
    match (shape) {
        case QrBackgroundShape.CustomPath(template) =>
            if (!qrPathTemplateValid(template)) {
                warnings.add(QrStyleWarning(kind: QrStyleWarningKind.UnsupportedShape, message: "自定义背景路径模板缺少 M/Z"))
            }
        case QrBackgroundShape.Rounded(radius) =>
            if (radius < 0.0 || radius > 0.5) {
                warnings.add(QrStyleWarning(kind: QrStyleWarningKind.UnsupportedShape, message: "圆角背景半径必须在 0..0.5"))
            }
        case _ => ()
    }
}

func qrLinearChannel(value: Float64): Float64 {
    if (value <= 0.03928) {
        value / 12.92
    } else {
        pow((value + 0.055) / 1.055, 2.4)
    }
}

func qrRelativeLuminance(color: SvgColor): Float64 {
    0.2126 * qrLinearChannel(Float64(color.red) / 255.0) +
    0.7152 * qrLinearChannel(Float64(color.green) / 255.0) +
    0.0722 * qrLinearChannel(Float64(color.blue) / 255.0)
}
