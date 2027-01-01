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
package fountain::f_ui.style

import std.collection.ArrayList
import fountain::f_gfx.geom.{Color, Vp}
import fountain::f_gfx.base.Bitmap
import fountain::f_ui.layout.{Alignment, UiEnv}
import fountain::f_ui.layout.*
import fountain::f_ui.theme.*
import fountain::f_ui.animation.{EasingKind, TransitionSpec}

public enum TextAlign {
    | Start
    | Center
    | End
    public func toString(): String { match (this) { case Start => "Start"; case Center => "Center"; case End => "End" } }
}

/** 文本溢出策略：Clip 截断，Ellipsis 截断并以省略号结尾。 */
public enum TextOverflow {
    | Clip
    | Ellipsis
    public func toString(): String { match (this) { case Clip => "Clip"; case Ellipsis => "Ellipsis" } }
}

/** 2D 变换：平移（vp）、等比缩放（>0）与绕节点中心旋转（度）。 */
public class TransformSpec {
    public let translateX: Float64
    public let translateY: Float64
    public let scale: Float64
    public let rotateDeg: Float64

    public init(translateX!: Float64 = 0.0, translateY!: Float64 = 0.0, scale!: Float64 = 1.0,
        rotateDeg!: Float64 = 0.0) {
        if (scale <= 0.0) {
            throw UiException(InvalidArgument, "transform scale 必须为正")
        }
        this.translateX = translateX
        this.translateY = translateY
        this.scale = scale
        this.rotateDeg = rotateDeg
    }

    public operator func ==(other: TransformSpec): Bool {
        this.translateX == other.translateX && this.translateY == other.translateY &&
            this.scale == other.scale && this.rotateDeg == other.rotateDeg
    }

    public operator func !=(other: TransformSpec): Bool {
        !(this == other)
    }

    public func toString(): String {
        "Transform(${this.translateX},${this.translateY},${this.scale},${this.rotateDeg})"
    }
}

/** 四角圆角半径（vp 单位，按左上/右上/右下/左下顺序）。 */
public class CornerRadii {
    public let topLeft: Float64
    public let topRight: Float64
    public let bottomRight: Float64
    public let bottomLeft: Float64
    public let percent: Bool
    public let topLeftY: Float64
    public let topRightY: Float64
    public let bottomRightY: Float64
    public let bottomLeftY: Float64
    public let elliptical: Bool

    public init(topLeft!: Float64 = 0.0, topRight!: Float64 = 0.0, bottomRight!: Float64 = 0.0,
        bottomLeft!: Float64 = 0.0, percent!: Bool = false, topLeftY!: Float64 = -1.0,
        topRightY!: Float64 = -1.0, bottomRightY!: Float64 = -1.0, bottomLeftY!: Float64 = -1.0,
        elliptical!: Bool = false) {
        this.topLeft = topLeft
        this.topRight = topRight
        this.bottomRight = bottomRight
        this.bottomLeft = bottomLeft
        this.percent = percent
        this.topLeftY = if (topLeftY < 0.0) { topLeft } else { topLeftY }
        this.topRightY = if (topRightY < 0.0) { topRight } else { topRightY }
        this.bottomRightY = if (bottomRightY < 0.0) { bottomRight } else { bottomRightY }
        this.bottomLeftY = if (bottomLeftY < 0.0) { bottomLeft } else { bottomLeftY }
        this.elliptical = elliptical
    }

    public operator func ==(other: CornerRadii): Bool {
        this.topLeft == other.topLeft && this.topRight == other.topRight &&
            this.bottomRight == other.bottomRight && this.bottomLeft == other.bottomLeft &&
            this.percent == other.percent && this.elliptical == other.elliptical &&
            this.topLeftY == other.topLeftY && this.topRightY == other.topRightY &&
            this.bottomRightY == other.bottomRightY && this.bottomLeftY == other.bottomLeftY
    }

    public operator func !=(other: CornerRadii): Bool {
        !(this == other)
    }

    public func toString(): String {
        "CornerRadii(${this.topLeft},${this.topRight},${this.bottomRight},${this.bottomLeft}," +
            "${this.topLeftY},${this.topRightY},${this.bottomRightY},${this.bottomLeftY},${this.percent},${this.elliptical})"
    }
}

/** 盒模型边：All 表示四边统一边框，其余为单边。 */
public enum BoxSide {
    | All
    | Top
    | Right
    | Bottom
    | Left
    public func toString(): String {
        match (this) {
            case All => "All"
            case Top => "Top"
            case Right => "Right"
            case Bottom => "Bottom"
            case Left => "Left"
        }
    }
}

public enum ModifierPhase {
    | Layout
    | Paint
    | Event

    public func toString(): String {
        match (this) {
            case Layout => "Layout"
            case Paint => "Paint"
            case Event => "Event"
        }
    }
}

public enum ModifierOpKind {
    | Padding
    | Background
    | Border
    | BorderRadius
    | BorderRadiusEach
    | Width
    | Height
    | Size
    | Align
    | Opacity
    | Glass
    | Id
    | Foreground
    | Font
    | Gradient
    | BackgroundImage
    | Clip
    | TextAlign
    | PaddingEach
    | Margin
    | MarginEach
    | BorderSide
    | TextOverflow
    | Transition
    | RadialGradient
    | Transform
    | ZIndex
    | VerticalText

    public func toString(): String {
        match (this) {
            case Padding => "Padding"
            case Background => "Background"
            case Border => "Border"
            case BorderRadius => "BorderRadius"
            case BorderRadiusEach => "BorderRadiusEach"
            case Width => "Width"
            case Height => "Height"
            case Size => "Size"
            case Align => "Align"
            case Opacity => "Opacity"
            case Glass => "Glass"
            case Id => "Id"
            case Foreground => "Foreground"
            case Font => "Font"
            case Gradient => "Gradient"
            case BackgroundImage => "BackgroundImage"
            case Clip => "Clip"
            case TextAlign => "TextAlign"
            case PaddingEach => "PaddingEach"
            case Margin => "Margin"
            case MarginEach => "MarginEach"
            case BorderSide => "BorderSide"
            case TextOverflow => "TextOverflow"
            case Transition => "Transition"
            case RadialGradient => "RadialGradient"
            case Transform => "Transform"
            case ZIndex => "ZIndex"
            case VerticalText => "VerticalText"
        }
    }
}

public class ModifierOp {
    public let kind: ModifierOpKind
    public let phase: ModifierPhase
    public let vp1: Float64
    public let vp2: Float64
    public let color: Option<Color>
    public let align: Option<Alignment>
    public let text: String
    public let fontWeight: Int64
    public let fontItalic: Bool
    public let lineHeight: Float64
    public let letterSpacing: Float64
    public let gradientColors: Array<Color>
    public let image: Option<Bitmap>
    public let textAlign: Option<TextAlign>
    public let insets: Option<Insets>
    public let side: Option<BoxSide>
    public let textOverflow: Option<TextOverflow>
    public let transition: Option<TransitionSpec>
    public let transform: Option<TransformSpec>
    public let radii: Option<CornerRadii>

    public init(kind: ModifierOpKind, phase: ModifierPhase, vp1!: Float64 = 0.0, vp2!: Float64 = 0.0,
        color!: Option<Color> = None, align!: Option<Alignment> = None, text!: String = "",
        fontWeight!: Int64 = 0, fontItalic!: Bool = false, lineHeight!: Float64 = 0.0,
        letterSpacing!: Float64 = 0.0, gradientColors!: Array<Color> = [], image!: Option<Bitmap> = None,
        textAlign!: Option<TextAlign> = None, insets!: Option<Insets> = None, side!: Option<BoxSide> = None,
        textOverflow!: Option<TextOverflow> = None, transition!: Option<TransitionSpec> = None,
        transform!: Option<TransformSpec> = None, radii!: Option<CornerRadii> = None) {
        this.kind = kind
        this.phase = phase
        this.vp1 = vp1
        this.vp2 = vp2
        this.color = color
        this.align = align
        this.text = text
        this.fontWeight = fontWeight
        this.fontItalic = fontItalic
        this.lineHeight = lineHeight
        this.letterSpacing = letterSpacing
        this.gradientColors = gradientColors
        this.image = image
        this.textAlign = textAlign
        this.insets = insets
        this.side = side
        this.textOverflow = textOverflow
        this.transition = transition
        this.transform = transform
        this.radii = radii
    }
}

/** 不可变修饰器链：按添加顺序生效，后写覆盖前写；每个操作带影响阶段。 */
public class Modifier {
    let ops: ArrayList<ModifierOp>

    public init(ops: ArrayList<ModifierOp>) {
        this.ops = ops
    }

    public init() {
        this.ops = ArrayList<ModifierOp>()
    }

    public static func empty(): Modifier {
        Modifier()
    }

    func appended(op: ModifierOp): Modifier {
        let next = ArrayList<ModifierOp>()
        for (o in this.ops) {
            next.add(o)
        }
        next.add(op)
        Modifier(next)
    }

    public func padding(vp: Vp): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Padding, ModifierPhase.Layout, vp1: vp.value))
    }

    public func padding(insets: Insets): Modifier {
        this.appended(ModifierOp(ModifierOpKind.PaddingEach, ModifierPhase.Layout, insets: Some(insets)))
    }

    public func paddingEach(left!: Float64 = 0.0, right!: Float64 = 0.0, top!: Float64 = 0.0,
        bottom!: Float64 = 0.0): Modifier {
        this.padding(Insets(top: top, right: right, bottom: bottom, left: left))
    }

    public func margin(vp: Vp): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Margin, ModifierPhase.Layout, vp1: vp.value))
    }

    public func marginEach(left!: Float64 = 0.0, right!: Float64 = 0.0, top!: Float64 = 0.0,
        bottom!: Float64 = 0.0): Modifier {
        this.appended(ModifierOp(ModifierOpKind.MarginEach, ModifierPhase.Layout,
            insets: Some(Insets(top: top, right: right, bottom: bottom, left: left))))
    }

    public func borderSide(side: BoxSide, width: Vp, color: Color): Modifier {
        this.appended(ModifierOp(ModifierOpKind.BorderSide, ModifierPhase.Paint, vp1: width.value,
            color: Some(color), side: Some(side)))
    }

    public func textOverflow(overflow: TextOverflow): Modifier {
        this.appended(ModifierOp(ModifierOpKind.TextOverflow, ModifierPhase.Paint,
            textOverflow: Some(overflow)))
    }

    public func transition(spec: TransitionSpec): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Transition, ModifierPhase.Paint, transition: Some(spec)))
    }

    public func transition(durationMs!: Int64 = 200, easing!: EasingKind = EasingKind.EaseInOut): Modifier {
        this.transition(TransitionSpec(durationMs: durationMs, easing: easing))
    }

    public func background(color: Color): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Background, ModifierPhase.Paint, color: Some(color)))
    }

    public func border(width: Vp, color: Color): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Border, ModifierPhase.Paint, vp1: width.value, color: Some(color)))
    }

    public func borderRadius(vp: Vp): Modifier {
        this.appended(ModifierOp(ModifierOpKind.BorderRadius, ModifierPhase.Paint, vp1: vp.value))
    }

    /** 每边圆角半径（vp）：左上/右上/右下/左下分别指定。 */
    public func borderRadiusEach(topLeft!: Vp = Vp(0.0), topRight!: Vp = Vp(0.0),
        bottomRight!: Vp = Vp(0.0), bottomLeft!: Vp = Vp(0.0)): Modifier {
        this.appended(ModifierOp(ModifierOpKind.BorderRadiusEach, ModifierPhase.Paint,
            radii: Some(CornerRadii(topLeft: topLeft.value, topRight: topRight.value,
                bottomRight: bottomRight.value, bottomLeft: bottomLeft.value))))
    }

    public func width(vp: Vp): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Width, ModifierPhase.Layout, vp1: vp.value))
    }

    public func height(vp: Vp): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Height, ModifierPhase.Layout, vp1: vp.value))
    }

    public func size(width: Vp, height: Vp): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Size, ModifierPhase.Layout, vp1: width.value, vp2: height.value))
    }

    public func align(alignment: Alignment): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Align, ModifierPhase.Layout, align: Some(alignment)))
    }

    public func opacity(value: Float64): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Opacity, ModifierPhase.Paint, vp1: value))
    }

    public func backgroundGradient(colors: Array<Color>): Modifier {
        if (colors.size < 2) {
            throw UiException(InvalidArgument, "渐变至少需要两个颜色")
        }
        this.appended(ModifierOp(ModifierOpKind.Gradient, ModifierPhase.Paint, gradientColors: colors))
    }

    /** 百分比圆角：按节点宽高百分比解析为椭圆半径（0~100）。 */
    public func borderRadiusEachPercent(topLeft!: Float64 = 0.0, topRight!: Float64 = 0.0,
        bottomRight!: Float64 = 0.0, bottomLeft!: Float64 = 0.0): Modifier {
        this.appended(ModifierOp(ModifierOpKind.BorderRadiusEach, ModifierPhase.Paint,
            radii: Some(CornerRadii(topLeft: topLeft, topRight: topRight, bottomRight: bottomRight,
                bottomLeft: bottomLeft, percent: true))))
    }

    /** 椭圆圆角：每角分别指定水平/垂直半径（vp）。 */
    public func borderRadiusElliptical(topLeftX!: Vp = Vp(0.0), topLeftY!: Vp = Vp(0.0),
        topRightX!: Vp = Vp(0.0), topRightY!: Vp = Vp(0.0), bottomRightX!: Vp = Vp(0.0),
        bottomRightY!: Vp = Vp(0.0), bottomLeftX!: Vp = Vp(0.0), bottomLeftY!: Vp = Vp(0.0)): Modifier {
        this.appended(ModifierOp(ModifierOpKind.BorderRadiusEach, ModifierPhase.Paint,
            radii: Some(CornerRadii(topLeft: topLeftX.value, topRight: topRightX.value,
                bottomRight: bottomRightX.value, bottomLeft: bottomLeftX.value, elliptical: true,
                topLeftY: topLeftY.value, topRightY: topRightY.value, bottomRightY: bottomRightY.value,
                bottomLeftY: bottomLeftY.value))))
    }

    public func zIndex(value: Int64): Modifier {
        this.appended(ModifierOp(ModifierOpKind.ZIndex, ModifierPhase.Paint, vp1: Float64(value)))
    }

    public func verticalText(): Modifier {
        this.appended(ModifierOp(ModifierOpKind.VerticalText, ModifierPhase.Paint))
    }

    public func transform(translateX!: Float64 = 0.0, translateY!: Float64 = 0.0, scale!: Float64 = 1.0,
        rotateDeg!: Float64 = 0.0): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Transform, ModifierPhase.Paint,
            transform: Some(TransformSpec(translateX: translateX, translateY: translateY, scale: scale,
                rotateDeg: rotateDeg))))
    }

    public func radialGradient(colors: Array<Color>, radius!: Vp = Vp(0.0)): Modifier {
        if (colors.size < 2) {
            throw UiException(InvalidArgument, "径向渐变至少需要两个颜色")
        }
        this.appended(ModifierOp(ModifierOpKind.RadialGradient, ModifierPhase.Paint, vp1: radius.value,
            gradientColors: colors))
    }

    public func backgroundImage(image: Bitmap): Modifier {
        this.appended(ModifierOp(ModifierOpKind.BackgroundImage, ModifierPhase.Paint, image: Some(image)))
    }

    public func clip(): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Clip, ModifierPhase.Paint))
    }

    public func textAlign(align: TextAlign): Modifier {
        this.appended(ModifierOp(ModifierOpKind.TextAlign, ModifierPhase.Paint, textAlign: Some(align)))
    }

    public func foreground(color: Color): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Foreground, ModifierPhase.Paint, color: Some(color)))
    }

    public func font(family!: String = "", size!: Float64 = 0.0, weight!: Int64 = 0, italic!: Bool = false,
        lineHeight!: Float64 = 0.0, letterSpacing!: Float64 = 0.0): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Font, ModifierPhase.Paint, text: family, vp1: size,
            fontWeight: weight, fontItalic: italic, lineHeight: lineHeight, letterSpacing: letterSpacing))
    }

    public func glass(): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Glass, ModifierPhase.Paint))
    }

    public func id(name: String): Modifier {
        this.appended(ModifierOp(ModifierOpKind.Id, ModifierPhase.Event, text: name))
    }

    public func then(other: Modifier): Modifier {
        let next = ArrayList<ModifierOp>()
        for (o in this.ops) {
            next.add(o)
        }
        for (o in other.ops) {
            next.add(o)
        }
        Modifier(next)
    }

    public func requiresLayout(): Bool {
        for (o in this.ops) {
            if (o.phase.toString() == "Layout") {
                return true
            }
        }
        false
    }

    public func opsSnapshot(): Array<ModifierOp> {
        this.ops.toArray()
    }

    public func idName(): Option<String> {
        var found: Option<String> = None
        for (o in this.ops) {
            if (o.kind.toString() == "Id") {
                found = Some(o.text)
            }
        }
        found
    }
}

func sameColorOpt(a: Option<Color>, b: Option<Color>): Bool {
    match ((a, b)) {
        case (None, None) => true
        case (Some(x), Some(y)) => x.red == y.red && x.green == y.green && x.blue == y.blue && x.alpha == y.alpha
        case _ => false
    }
}

func sameAlignOpt(a: Option<Alignment>, b: Option<Alignment>): Bool {
    match ((a, b)) {
        case (None, None) => true
        case (Some(x), Some(y)) => x.toString() == y.toString()
        case _ => false
    }
}

func sameInsetsOpt(a: Option<Insets>, b: Option<Insets>): Bool {
    match ((a, b)) {
        case (None, None) => true
        case (Some(x), Some(y)) =>
            x.top == y.top && x.right == y.right && x.bottom == y.bottom && x.left == y.left
        case _ => false
    }
}

func sameEnumOpt(a: Option<String>, b: Option<String>): Bool {
    match ((a, b)) {
        case (None, None) => true
        case (Some(x), Some(y)) => x == y
        case _ => false
    }
}

func transitionKey(t: Option<TransitionSpec>): Option<String> {
    match (t) {
        case Some(spec) => Some("${spec.durationMs}:${spec.easing.toString()}")
        case None => None
    }
}

func sideKey(side: Option<BoxSide>): Option<String> {
    match (side) {
        case Some(s) => Some(s.toString())
        case None => None
    }
}

func overflowKey(o: Option<TextOverflow>): Option<String> {
    match (o) {
        case Some(v) => Some(v.toString())
        case None => None
    }
}

func transformKey(t: Option<TransformSpec>): Option<String> {
    match (t) {
        case Some(v) => Some(v.toString())
        case None => None
    }
}

func radiiKey(r: Option<CornerRadii>): Option<String> {
    match (r) {
        case Some(v) => Some(v.toString())
        case None => None
    }
}

func sameOp(a: ModifierOp, b: ModifierOp): Bool {
    a.kind.toString() == b.kind.toString() && a.vp1 == b.vp1 && a.vp2 == b.vp2 &&
        sameColorOpt(a.color, b.color) && sameAlignOpt(a.align, b.align) && a.text == b.text &&
        sameInsetsOpt(a.insets, b.insets) &&
        sameEnumOpt(sideKey(a.side), sideKey(b.side)) &&
        sameEnumOpt(overflowKey(a.textOverflow), overflowKey(b.textOverflow)) &&
        sameEnumOpt(transitionKey(a.transition), transitionKey(b.transition)) &&
        sameEnumOpt(transformKey(a.transform), transformKey(b.transform)) &&
        sameEnumOpt(radiiKey(a.radii), radiiKey(b.radii))
}

func layoutOpLists(mod: Modifier): Array<ModifierOp> {
    let out = ArrayList<ModifierOp>()
    for (o in mod.opsSnapshot()) {
        if (o.phase.toString() == "Layout") {
            out.add(o)
        }
    }
    out.toArray()
}

func paintOpLists(mod: Modifier): Array<ModifierOp> {
    let out = ArrayList<ModifierOp>()
    for (o in mod.opsSnapshot()) {
        if (o.phase.toString() == "Paint") {
            out.add(o)
        }
    }
    out.toArray()
}

public func sameLayoutModifier(a: Modifier, b: Modifier): Bool {
    let la = layoutOpLists(a)
    let lb = layoutOpLists(b)
    if (la.size != lb.size) { return false }
    for (i in 0..la.size) {
        if (!sameOp(la[i], lb[i])) { return false }
    }
    true
}

public func samePaintModifier(a: Modifier, b: Modifier): Bool {
    let la = paintOpLists(a)
    let lb = paintOpLists(b)
    if (la.size != lb.size) { return false }
    for (i in 0..la.size) {
        if (!sameOp(la[i], lb[i])) { return false }
    }
    true
}

public class InteractionFlags {
    public var hovered: Bool = false
    public var pressed: Bool = false
    public var focused: Bool = false
    public var disabled: Bool = false

    public init(hovered!: Bool = false, pressed!: Bool = false, focused!: Bool = false,
        disabled!: Bool = false) {
        this.hovered = hovered
        this.pressed = pressed
        this.focused = focused
        this.disabled = disabled
    }

    public func equalsFlags(other: InteractionFlags): Bool {
        this.hovered == other.hovered && this.pressed == other.pressed &&
            this.focused == other.focused && this.disabled == other.disabled
    }
}

/** 每边盒模型（vp）：padding/margin 四边；统一 padding 会同步写入四边。 */
public class ModifierLayout {
    public let paddingVp: Option<Float64>
    public let paddingLeftVp: Option<Float64>
    public let paddingRightVp: Option<Float64>
    public let paddingTopVp: Option<Float64>
    public let paddingBottomVp: Option<Float64>
    public let marginLeftVp: Float64
    public let marginRightVp: Float64
    public let marginTopVp: Float64
    public let marginBottomVp: Float64
    public let widthVp: Option<Float64>
    public let heightVp: Option<Float64>
    public let align: Option<Alignment>

    public init(paddingVp: Option<Float64>, widthVp: Option<Float64>, heightVp: Option<Float64>,
        align: Option<Alignment>, paddingLeftVp!: Option<Float64> = None,
        paddingRightVp!: Option<Float64> = None, paddingTopVp!: Option<Float64> = None,
        paddingBottomVp!: Option<Float64> = None, marginLeftVp!: Float64 = 0.0,
        marginRightVp!: Float64 = 0.0, marginTopVp!: Float64 = 0.0, marginBottomVp!: Float64 = 0.0) {
        this.paddingVp = paddingVp
        this.paddingLeftVp = paddingLeftVp
        this.paddingRightVp = paddingRightVp
        this.paddingTopVp = paddingTopVp
        this.paddingBottomVp = paddingBottomVp
        this.marginLeftVp = marginLeftVp
        this.marginRightVp = marginRightVp
        this.marginTopVp = marginTopVp
        this.marginBottomVp = marginBottomVp
        this.widthVp = widthVp
        this.heightVp = heightVp
        this.align = align
    }
}

public func modifierLayout(modifier: Modifier): ModifierLayout {
    var paddingVp: Option<Float64> = None
    var paddingLeft: Option<Float64> = None
    var paddingRight: Option<Float64> = None
    var paddingTop: Option<Float64> = None
    var paddingBottom: Option<Float64> = None
    var marginLeft: Float64 = 0.0
    var marginRight: Float64 = 0.0
    var marginTop: Float64 = 0.0
    var marginBottom: Float64 = 0.0
    var widthVp: Option<Float64> = None
    var heightVp: Option<Float64> = None
    var align: Option<Alignment> = None
    for (o in modifier.opsSnapshot()) {
        match (o.kind) {
            case Padding =>
                paddingVp = Some(o.vp1)
                paddingLeft = Some(o.vp1)
                paddingRight = Some(o.vp1)
                paddingTop = Some(o.vp1)
                paddingBottom = Some(o.vp1)
            case PaddingEach =>
                match (o.insets) {
                    case Some(ins) =>
                        paddingLeft = Some(ins.left)
                        paddingRight = Some(ins.right)
                        paddingTop = Some(ins.top)
                        paddingBottom = Some(ins.bottom)
                    case None => ()
                }
            case Margin =>
                marginLeft = o.vp1
                marginRight = o.vp1
                marginTop = o.vp1
                marginBottom = o.vp1
            case MarginEach =>
                match (o.insets) {
                    case Some(ins) =>
                        marginLeft = ins.left
                        marginRight = ins.right
                        marginTop = ins.top
                        marginBottom = ins.bottom
                    case None => ()
                }
            case Width => widthVp = Some(o.vp1)
            case Height => heightVp = Some(o.vp1)
            case Size =>
                widthVp = Some(o.vp1)
                heightVp = Some(o.vp2)
            case Align => align = o.align
            case _ => ()
        }
    }
    ModifierLayout(paddingVp, widthVp, heightVp, align, paddingLeftVp: paddingLeft,
        paddingRightVp: paddingRight, paddingTopVp: paddingTop, paddingBottomVp: paddingBottom,
        marginLeftVp: marginLeft, marginRightVp: marginRight, marginTopVp: marginTop,
        marginBottomVp: marginBottom)
}

/** 解析后的最终样式（像素值用于绘制，布局约束保留 vp 值）。 */
public class ResolvedStyle {
    public var background: Option<Color> = None
    public var foreground: Option<Color> = None
    public var borderColor: Option<Color> = None
    public var borderWidthPx: Float64 = 0.0
    public var radiusPx: Float64 = 0.0
    public var radiusTopLeftPx: Float64 = 0.0
    public var radiusTopRightPx: Float64 = 0.0
    public var radiusBottomRightPx: Float64 = 0.0
    public var radiusBottomLeftPx: Float64 = 0.0
    public var radiusTopLeftYPx: Float64 = 0.0
    public var radiusTopRightYPx: Float64 = 0.0
    public var radiusBottomRightYPx: Float64 = 0.0
    public var radiusBottomLeftYPx: Float64 = 0.0
    public var radiusPercent: Bool = false
    public var radiusTopLeftPercent: Float64 = 0.0
    public var radiusTopRightPercent: Float64 = 0.0
    public var radiusBottomRightPercent: Float64 = 0.0
    public var radiusBottomLeftPercent: Float64 = 0.0
    public var zIndex: Int64 = 0
    public var verticalText: Bool = false
    public var paddingPx: Float64 = 0.0
    public var paddingVp: Option<Float64> = None
    public var widthVp: Option<Float64> = None
    public var heightVp: Option<Float64> = None
    public var align: Option<Alignment> = None
    public var opacity: Float64 = 1.0
    public var shadow: Option<ShadowSpec> = None
    public var glass: Option<GlassTokens> = None
    public var font: Option<TextStyleToken> = None
    public var gradient: Option<Array<Color>> = None
    public var radialGradient: Option<Array<Color>> = None
    public var radialRadiusPx: Float64 = 0.0
    public var transform: Option<TransformSpec> = None
    public var backgroundImage: Option<Bitmap> = None
    public var clip: Bool = false
    public var textAlign: TextAlign = TextAlign.Start
    public var paddingLeftPx: Float64 = 0.0
    public var paddingRightPx: Float64 = 0.0
    public var paddingTopPx: Float64 = 0.0
    public var paddingBottomPx: Float64 = 0.0
    public var borderTopPx: Float64 = 0.0
    public var borderRightPx: Float64 = 0.0
    public var borderBottomPx: Float64 = 0.0
    public var borderLeftPx: Float64 = 0.0
    public var borderTopColor: Option<Color> = None
    public var borderRightColor: Option<Color> = None
    public var borderBottomColor: Option<Color> = None
    public var borderLeftColor: Option<Color> = None
    public var borderPerSide: Bool = false
    public var textOverflow: TextOverflow = TextOverflow.Clip
    public var transition: Option<TransitionSpec> = None
    public var id: Option<String> = None

    public init() {}
}

/** 样式解析：角色基础 → 局部 Modifier → 交互状态（hover → press → focus → disabled，后者优先）。 */
public func resolveStyle(role: RoleStyle, modifier: Modifier, flags: InteractionFlags, theme: Theme,
    env: UiEnv): ResolvedStyle {
    let r = ResolvedStyle()
    r.background = role.background
    r.foreground = role.foreground
    r.borderColor = role.borderColor
    var borderWidthVp = optionF(role.borderWidth, 0.0)
    r.borderWidthPx = borderWidthVp * env.dpr
    setUniformRadius(r, optionF(role.radius, 0.0) * env.dpr)
    r.paddingPx = optionF(role.padding, 0.0) * env.dpr
    r.paddingVp = role.padding
    let initialPad = optionF(role.padding, 0.0) * env.dpr
    r.paddingLeftPx = initialPad
    r.paddingRightPx = initialPad
    r.paddingTopPx = initialPad
    r.paddingBottomPx = initialPad
    r.font = role.font
    r.shadow = role.shadow
    r.glass = role.glass
    // 状态叠加（主题→角色→状态）
    if (flags.hovered) { applyState(r, role.hover, env) }
    if (flags.pressed) { applyState(r, role.press, env) }
    if (flags.focused) { applyState(r, role.focus, env) }
    if (flags.disabled) { applyState(r, role.disabled, env) }
    // 局部 Modifier 最后覆盖（后写覆盖前写）
    for (o in modifier.opsSnapshot()) {
        match (o.kind) {
            case Padding =>
                r.paddingVp = Some(o.vp1)
                r.paddingPx = o.vp1 * env.dpr
                r.paddingLeftPx = o.vp1 * env.dpr
                r.paddingRightPx = o.vp1 * env.dpr
                r.paddingTopPx = o.vp1 * env.dpr
                r.paddingBottomPx = o.vp1 * env.dpr
            case PaddingEach =>
                match (o.insets) {
                    case Some(ins) =>
                        r.paddingLeftPx = ins.left * env.dpr
                        r.paddingRightPx = ins.right * env.dpr
                        r.paddingTopPx = ins.top * env.dpr
                        r.paddingBottomPx = ins.bottom * env.dpr
                    case None => ()
                }
            case Margin | MarginEach => ()
            case Background =>
                r.background = o.color
                r.gradient = None
                r.radialGradient = None
            case Border =>
                r.borderColor = o.color
                borderWidthVp = o.vp1
                r.borderWidthPx = o.vp1 * env.dpr
                r.borderPerSide = false
            case BorderSide =>
                match (o.side) {
                    case Some(sd) =>
                        let w = o.vp1 * env.dpr
                        let sideName = sd.toString()
                        if (sideName == "All") {
                            r.borderPerSide = false
                            r.borderColor = o.color
                            r.borderWidthPx = w
                        } else {
                            r.borderPerSide = true
                            if (sideName == "Top") {
                                r.borderTopPx = w
                                r.borderTopColor = o.color
                            } else if (sideName == "Right") {
                                r.borderRightPx = w
                                r.borderRightColor = o.color
                            } else if (sideName == "Bottom") {
                                r.borderBottomPx = w
                                r.borderBottomColor = o.color
                            } else if (sideName == "Left") {
                                r.borderLeftPx = w
                                r.borderLeftColor = o.color
                            }
                        }
                    case None => ()
                }
            case TextOverflow =>
                match (o.textOverflow) {
                    case Some(v) => r.textOverflow = v
                    case None => ()
                }
            case Transition => r.transition = o.transition
            case BorderRadius => setUniformRadius(r, o.vp1 * env.dpr)
            case BorderRadiusEach =>
                match (o.radii) {
                    case Some(c) =>
                        if (c.percent) {
                            r.radiusPercent = true
                            r.radiusTopLeftPercent = c.topLeft
                            r.radiusTopRightPercent = c.topRight
                            r.radiusBottomRightPercent = c.bottomRight
                            r.radiusBottomLeftPercent = c.bottomLeft
                            r.radiusTopLeftPx = 0.0
                            r.radiusTopRightPx = 0.0
                            r.radiusBottomRightPx = 0.0
                            r.radiusBottomLeftPx = 0.0
                            r.radiusTopLeftYPx = 0.0
                            r.radiusTopRightYPx = 0.0
                            r.radiusBottomRightYPx = 0.0
                            r.radiusBottomLeftYPx = 0.0
                            r.radiusPx = 0.0
                        } else if (c.elliptical) {
                            r.radiusPercent = false
                            r.radiusTopLeftPx = c.topLeft * env.dpr
                            r.radiusTopRightPx = c.topRight * env.dpr
                            r.radiusBottomRightPx = c.bottomRight * env.dpr
                            r.radiusBottomLeftPx = c.bottomLeft * env.dpr
                            r.radiusTopLeftYPx = c.topLeftY * env.dpr
                            r.radiusTopRightYPx = c.topRightY * env.dpr
                            r.radiusBottomRightYPx = c.bottomRightY * env.dpr
                            r.radiusBottomLeftYPx = c.bottomLeftY * env.dpr
                            var mx = r.radiusTopLeftPx
                            if (r.radiusTopRightPx > mx) { mx = r.radiusTopRightPx }
                            if (r.radiusBottomRightPx > mx) { mx = r.radiusBottomRightPx }
                            if (r.radiusBottomLeftPx > mx) { mx = r.radiusBottomLeftPx }
                            r.radiusPx = mx
                        } else {
                            r.radiusPercent = false
                            r.radiusTopLeftYPx = c.topLeft * env.dpr
                            r.radiusTopRightYPx = c.topRight * env.dpr
                            r.radiusBottomRightYPx = c.bottomRight * env.dpr
                            r.radiusBottomLeftYPx = c.bottomLeft * env.dpr
                            setCornerRadii(r, c.topLeft * env.dpr, c.topRight * env.dpr,
                                c.bottomRight * env.dpr, c.bottomLeft * env.dpr)
                        }
                    case None => ()
                }
            case ZIndex => r.zIndex = Int64(o.vp1)
            case VerticalText => r.verticalText = true
            case Width => r.widthVp = Some(o.vp1)
            case Height => r.heightVp = Some(o.vp1)
            case Size =>
                r.widthVp = Some(o.vp1)
                r.heightVp = Some(o.vp2)
            case Align => r.align = o.align
            case Opacity => r.opacity = o.vp1
            case Glass => r.glass = Some(theme.glass)
            case Id => r.id = Some(o.text)
            case Foreground => r.foreground = o.color
            case Gradient =>
                r.gradient = Some(o.gradientColors)
                r.radialGradient = None
            case RadialGradient =>
                r.radialGradient = Some(o.gradientColors)
                r.gradient = None
                r.radialRadiusPx = o.vp1
            case Transform => r.transform = o.transform
            case BackgroundImage => r.backgroundImage = o.image
            case Clip => r.clip = true
            case TextAlign =>
                match (o.textAlign) { case Some(a) => r.textAlign = a; case None => () }
            case Font =>
                let base = match (r.font) { case Some(f) => f; case None => theme.typography.body }
                let fam = if (o.text != "") { o.text } else { base.family }
                let sz = if (o.vp1 > 0.0) { o.vp1 } else { base.fontSizeFp }
                let wt = if (o.fontWeight > 0) { o.fontWeight } else { base.weight }
                let lh = if (o.lineHeight > 0.0) { o.lineHeight } else { base.lineHeight }
                let ls = if (o.letterSpacing != 0.0) { o.letterSpacing } else { base.letterSpacing }
                r.font = Some(TextStyleToken(fam, sz, weight: wt, letterSpacing: ls, lineHeight: lh,
                    italic: o.fontItalic || base.italic))
        }
    }
    r
}

func applyState(r: ResolvedStyle, state: Option<StateStyle>, env: UiEnv): Unit {
    match (state) {
        case Some(s) =>
            match (s.background) { case Some(c) => r.background = Some(c); case None => () }
            match (s.foreground) { case Some(c) => r.foreground = Some(c); case None => () }
            match (s.borderColor) {
                case Some(c) =>
                    r.borderColor = Some(c)
                    r.borderPerSide = false
                case None => ()
            }
            match (s.borderWidth) { case Some(w) => r.borderWidthPx = w * env.dpr; case None => () }
            match (s.radius) { case Some(v) => setUniformRadius(r, v * env.dpr); case None => () }
            match (s.opacity) { case Some(v) => r.opacity = v; case None => () }
            match (s.shadow) { case Some(sh) => r.shadow = Some(sh); case None => () }
        case None => ()
    }
}

func setUniformRadius(r: ResolvedStyle, v: Float64): Unit {
    r.radiusPx = v
    r.radiusTopLeftPx = v
    r.radiusTopRightPx = v
    r.radiusBottomRightPx = v
    r.radiusBottomLeftPx = v
    r.radiusTopLeftYPx = v
    r.radiusTopRightYPx = v
    r.radiusBottomRightYPx = v
    r.radiusBottomLeftYPx = v
    r.radiusPercent = false
}

func setCornerRadii(r: ResolvedStyle, tl: Float64, tr: Float64, br: Float64, bl: Float64): Unit {
    r.radiusTopLeftPx = tl
    r.radiusTopRightPx = tr
    r.radiusBottomRightPx = br
    r.radiusBottomLeftPx = bl
    r.radiusTopLeftYPx = tl
    r.radiusTopRightYPx = tr
    r.radiusBottomRightYPx = br
    r.radiusBottomLeftYPx = bl
    r.radiusPercent = false
    var mx = tl
    if (tr > mx) { mx = tr }
    if (br > mx) { mx = br }
    if (bl > mx) { mx = bl }
    r.radiusPx = mx
}

func optionF(opt: Option<Float64>, fallback: Float64): Float64 {
    match (opt) {
        case Some(v) => v
        case None => fallback
    }
}

/** 十六进制/命名色解析：支持 #RGB/#RRGGBB/#RRGGBBAA 与常见命名色。 */
public class ColorCodec {
    public static func parse(text: String): Color {

        let lower = text
        match (lower) {
            case "black" => Color(0.0, 0.0, 0.0)
            case "white" => Color(1.0, 1.0, 1.0)
            case "red" => Color(1.0, 0.0, 0.0)
            case "green" => Color(0.0, 0.502, 0.0)
            case "blue" => Color(0.0, 0.0, 1.0)
            case "yellow" => Color(1.0, 1.0, 0.0)
            case "gray" | "grey" => Color(0.502, 0.502, 0.502)
            case "transparent" => Color(0.0, 0.0, 0.0, alpha: 0.0)
            case _ => parseHex(text)
        }
    }

    static func hexDigit(c: Byte): Int64 {
        let v = Int64(c)
        if (v >= 48 && v <= 57) { return v - 48 }
        if (v >= 97 && v <= 102) { return v - 97 + 10 }
        if (v >= 65 && v <= 70) { return v - 65 + 10 }
        throw UiException(InvalidArgument, "非法颜色：${c}")
    }

    static func parseHex(text: String): Color {
        if (text.size == 0 || Int64(text[0]) != 35) {
            throw UiException(InvalidArgument, "非法颜色字面量：${text}")
        }
        let hex = text[1..text.size]
        let bytes = hex.toArray()
        let n = bytes.size
        if (n == 3 || n == 4) {
            let r = hexDigit(bytes[0])
            let g = hexDigit(bytes[1])
            let b = hexDigit(bytes[2])
            let a = if (n == 4) { hexDigit(bytes[3]) } else { 15 }
            return Color(Float64(r * 17) / 255.0, Float64(g * 17) / 255.0, Float64(b * 17) / 255.0,
                alpha: Float64(a * 17) / 255.0)
        }
        if (n == 6 || n == 8) {
            let r = hexDigit(bytes[0]) * 16 + hexDigit(bytes[1])
            let g = hexDigit(bytes[2]) * 16 + hexDigit(bytes[3])
            let b = hexDigit(bytes[4]) * 16 + hexDigit(bytes[5])
            let a = if (n == 8) { hexDigit(bytes[6]) * 16 + hexDigit(bytes[7]) } else { 255 }
            return Color(Float64(r) / 255.0, Float64(g) / 255.0, Float64(b) / 255.0, alpha: Float64(a) / 255.0)
        }
        throw UiException(InvalidArgument, "非法颜色字面量：${text}")
    }
}
