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
package fountain::f_ui.widgets

import std.collection.ArrayList
import fountain::f_gfx.geom.{Color, Vp}
import fountain::f_gfx.raster.Canvas
import fountain::f_ui.layout.*
import fountain::f_ui.style.{Modifier, TransformSpec}
import fountain::f_ui.theme.{Theme, TextStyleToken}
import fountain::f_ui.animation.*
import fountain::f_ui.events.{PointerEvent, KeyEvent}

public enum WidgetKind {
    | Text
    | Button
    | Row
    | Column
    | Stack
    | Grid
    | Spacer
    | AspectRatio
    | ThemeScope
    | Canvas
    | Listener
    | Fragment
    | TextField
    | TextArea
    | Checkbox
    | Switch
    | Slider
    | ProgressBar
    | Radio
    | Image
    | Tabs
    | Accordion
    | BladeView
    | Tree
    | ScrollView
    | List
    | TableView
    | Dialog
    | Menu
    | Tooltip
    | Draggable
    | DropTarget
    | Animated

    public func toString(): String {
        match (this) {
            case Text => "Text"
            case Button => "Button"
            case Row => "Row"
            case Column => "Column"
            case Stack => "Stack"
            case Grid => "Grid"
            case Spacer => "Spacer"
            case AspectRatio => "AspectRatio"
            case ThemeScope => "ThemeScope"
            case Canvas => "Canvas"
            case Listener => "Listener"
            case Fragment => "Fragment"
            case TextField => "TextField"
            case TextArea => "TextArea"
            case Checkbox => "Checkbox"
            case Switch => "Switch"
            case Slider => "Slider"
            case ProgressBar => "ProgressBar"
            case Radio => "Radio"
            case Image => "Image"
            case Tabs => "Tabs"
            case Accordion => "Accordion"
            case BladeView => "BladeView"
            case Tree => "Tree"
            case ScrollView => "ScrollView"
            case List => "List"
            case TableView => "TableView"
            case Dialog => "Dialog"
            case Menu => "Menu"
            case Tooltip => "Tooltip"
            case Draggable => "Draggable"
            case DropTarget => "DropTarget"
            case Animated => "Animated"
        }
    }
}

public enum Justify {
    | Start
    | Center
    | End
    | SpaceBetween
    | SpaceAround

    public func toString(): String {
        match (this) {
            case Start => "Start"
            case Center => "Center"
            case End => "End"
            case SpaceBetween => "SpaceBetween"
            case SpaceAround => "SpaceAround"
        }
    }
}

public enum CrossAlign {
    | Start
    | Center
    | End
    | Stretch

    public func toString(): String {
        match (this) {
            case Start => "Start"
            case Center => "Center"
            case End => "End"
            case Stretch => "Stretch"
        }
    }
}

/** Canvas 自定义绘制的只读上下文。 */
public class DrawContext {
    public let canvas: Canvas
    public let x: Float64
    public let y: Float64
    public let width: Float64
    public let height: Float64
    public let theme: Theme
    public let env: UiEnv

    public init(canvas: Canvas, x: Float64, y: Float64, width: Float64, height: Float64, theme: Theme, env: UiEnv) {
        this.canvas = canvas
        this.x = x
        this.y = y
        this.width = width
        this.height = height
        this.theme = theme
        this.env = env
    }
}

/** 不可变控件描述。 */
public class Widget {
    public let kind: WidgetKind
    public let key: String
    public let modifier: Modifier
    public let text: String
    public let wrap: Bool
    public let textToken: Option<TextStyleToken>
    public let onClick: Option<() -> Unit>
    public let onFocus: Option<() -> Unit>
    public let onBlur: Option<() -> Unit>
    public let enabled: Bool
    public let flex: Int64
    public let gapVp: Float64
    public let paddingVp: Float64
    public let justify: Justify
    public let alignItems: CrossAlign
    public let alignment: Alignment
    public let columns: Int64
    public let ratio: Float64
    public let child: Option<Widget>
    public let children: Array<Widget>
    public let theme: Option<Theme>
    public let onDraw: Option<(DrawContext) -> Unit>
    public let onPointer: Option<(PointerEvent) -> Bool>
    public let onKey: Option<(KeyEvent) -> Bool>
    public let control: Option<Control>
    public let animatedTarget: Float64
    public let animatedSpec: Option<TransitionSpec>
    public let animatedBuilder: Option<(Float64) -> Widget>
    public let animatedMode: String
    public let animatedColorTarget: Option<Color>
    public let animatedColorBuilder: Option<(Color) -> Widget>
    public let animatedTransformTarget: Option<TransformSpec>
    public let animatedTransformBuilder: Option<(TransformSpec) -> Widget>
    public let animatedSizeTargetW: Float64
    public let animatedSizeTargetH: Float64
    public let animatedSizeBuilder: Option<(Float64, Float64) -> Widget>
    public let animatedSpring: Option<SpringSpec>

    public init(kind: WidgetKind, key!: String = "", modifier!: Modifier = Modifier.empty(),
        text!: String = "", wrap!: Bool = true, textToken!: Option<TextStyleToken> = None,
        onClick!: Option<() -> Unit> = None, onFocus!: Option<() -> Unit> = None,
        onBlur!: Option<() -> Unit> = None, enabled!: Bool = true, flex!: Int64 = 0, gapVp!: Float64 = 0.0,
        paddingVp!: Float64 = 0.0, justify!: Justify = Justify.Start,
        alignItems!: CrossAlign = CrossAlign.Start, alignment!: Alignment = Alignment.TopStart,
        columns!: Int64 = 1, ratio!: Float64 = 1.0, child!: Option<Widget> = None,
        children!: Array<Widget> = Array<Widget>(), theme!: Option<Theme> = None,
        onDraw!: Option<(DrawContext) -> Unit> = None, onPointer!: Option<(PointerEvent) -> Bool> = None,
        onKey!: Option<(KeyEvent) -> Bool> = None, control!: Option<Control> = None,
        animatedTarget!: Float64 = 0.0, animatedSpec!: Option<TransitionSpec> = None,
        animatedBuilder!: Option<(Float64) -> Widget> = None, animatedMode!: String = "float",
        animatedColorTarget!: Option<Color> = None, animatedColorBuilder!: Option<(Color) -> Widget> = None,
        animatedTransformTarget!: Option<TransformSpec> = None,
        animatedTransformBuilder!: Option<(TransformSpec) -> Widget> = None,
        animatedSizeTargetW!: Float64 = 0.0, animatedSizeTargetH!: Float64 = 0.0,
        animatedSizeBuilder!: Option<(Float64, Float64) -> Widget> = None,
        animatedSpring!: Option<SpringSpec> = None) {
        this.kind = kind
        this.key = key
        this.modifier = modifier
        this.text = text
        this.wrap = wrap
        this.textToken = textToken
        this.onClick = onClick
        this.onFocus = onFocus
        this.onBlur = onBlur
        this.enabled = enabled
        this.flex = flex
        this.gapVp = gapVp
        this.paddingVp = paddingVp
        this.justify = justify
        this.alignItems = alignItems
        this.alignment = alignment
        this.columns = columns
        this.ratio = ratio
        this.child = child
        this.children = children
        this.theme = theme
        this.onDraw = onDraw
        this.onPointer = onPointer
        this.onKey = onKey
        this.control = control
        this.animatedTarget = animatedTarget
        this.animatedSpec = animatedSpec
        this.animatedBuilder = animatedBuilder
        this.animatedMode = animatedMode
        this.animatedColorTarget = animatedColorTarget
        this.animatedColorBuilder = animatedColorBuilder
        this.animatedTransformTarget = animatedTransformTarget
        this.animatedTransformBuilder = animatedTransformBuilder
        this.animatedSizeTargetW = animatedSizeTargetW
        this.animatedSizeTargetH = animatedSizeTargetH
        this.animatedSizeBuilder = animatedSizeBuilder
        this.animatedSpring = animatedSpring
    }

    public func copyWithKey(newKey: String): Widget {
        Widget(this.kind, key: newKey, modifier: this.modifier, text: this.text, wrap: this.wrap,
            textToken: this.textToken, onClick: this.onClick, onFocus: this.onFocus, onBlur: this.onBlur,
            enabled: this.enabled, flex: this.flex, gapVp: this.gapVp, paddingVp: this.paddingVp, justify: this.justify,
            alignItems: this.alignItems, alignment: this.alignment, columns: this.columns, ratio: this.ratio,
            child: this.child, children: this.children, theme: this.theme, onDraw: this.onDraw,
            onPointer: this.onPointer, onKey: this.onKey, control: this.control,
            animatedTarget: this.animatedTarget, animatedSpec: this.animatedSpec,
            animatedBuilder: this.animatedBuilder, animatedMode: this.animatedMode,
            animatedColorTarget: this.animatedColorTarget, animatedColorBuilder: this.animatedColorBuilder,
            animatedTransformTarget: this.animatedTransformTarget,
            animatedTransformBuilder: this.animatedTransformBuilder,
            animatedSizeTargetW: this.animatedSizeTargetW, animatedSizeTargetH: this.animatedSizeTargetH,
            animatedSizeBuilder: this.animatedSizeBuilder, animatedSpring: this.animatedSpring)
    }
}

public func Text(content: String, modifier!: Modifier = Modifier.empty(), wrap!: Bool = true,
    style!: Option<TextStyleToken> = None, key!: String = ""): Widget {
    Widget(WidgetKind.Text, key: key, modifier: modifier, text: content, wrap: wrap, textToken: style)
}

public func Button(label: String, onClick!: Option<() -> Unit> = None, enabled!: Bool = true,
    onFocus!: Option<() -> Unit> = None, onBlur!: Option<() -> Unit> = None,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Button, key: key, modifier: modifier, text: label, onClick: onClick, enabled: enabled,
        onFocus: onFocus, onBlur: onBlur)
}

public func Row(children: Array<Widget>, gap!: Vp = Vp(0.0), padding!: Vp = Vp(0.0),
    justify!: Justify = Justify.Start, align!: CrossAlign = CrossAlign.Start,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Row, key: key, modifier: modifier, gapVp: gap.value, paddingVp: padding.value,
        justify: justify, alignItems: align, children: children)
}

public func Column(children: Array<Widget>, gap!: Vp = Vp(0.0), padding!: Vp = Vp(0.0),
    justify!: Justify = Justify.Start, align!: CrossAlign = CrossAlign.Start,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Column, key: key, modifier: modifier, gapVp: gap.value, paddingVp: padding.value,
        justify: justify, alignItems: align, children: children)
}

public func Stack(children: Array<Widget>, alignment!: Alignment = Alignment.TopStart,
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Stack, key: key, modifier: modifier, alignment: alignment, children: children)
}

public func Grid(children: Array<Widget>, columns: Int64, gap!: Vp = Vp(0.0),
    modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    if (columns <= 0) {
        throw UiException(InvalidArgument, "Grid columns 必须为正：${columns}")
    }
    Widget(WidgetKind.Grid, key: key, modifier: modifier, gapVp: gap.value, columns: columns, children: children)
}

public func Spacer(modifier!: Modifier = Modifier.empty(), key!: String = ""): Widget {
    Widget(WidgetKind.Spacer, key: key, modifier: modifier, flex: 1)
}

public func AspectRatio(ratio: Float64, child: Widget, modifier!: Modifier = Modifier.empty(),
    key!: String = ""): Widget {
    if (ratio <= 0.0) {
        throw UiException(InvalidArgument, "AspectRatio 比例必须为正：${ratio}")
    }
    Widget(WidgetKind.AspectRatio, key: key, modifier: modifier, ratio: ratio, child: Some(child))
}

public func ThemeScope(theme: Theme, child: Widget, key!: String = ""): Widget {
    Widget(WidgetKind.ThemeScope, key: key, theme: Some(theme), child: Some(child))
}

public func Canvas(onDraw: (DrawContext) -> Unit, modifier!: Modifier = Modifier.empty(),
    key!: String = ""): Widget {
    Widget(WidgetKind.Canvas, key: key, modifier: modifier, onDraw: Some(onDraw))
}

public func Listener(child: Widget, onPointer!: Option<(PointerEvent) -> Bool> = None,
    onKey!: Option<(KeyEvent) -> Bool> = None, modifier!: Modifier = Modifier.empty(),
    key!: String = ""): Widget {
    Widget(WidgetKind.Listener, key: key, modifier: modifier, child: Some(child), onPointer: onPointer,
        onKey: onKey)
}

/** 给控件指定稳定对账键。 */
public func Keyed(key: String, child: Widget): Widget {
    child.copyWithKey(key)
}

/** 按键控列表：返回 Fragment，子项带稳定 key。 */
public func ForEach<T>(items: Array<T>, key: (T) -> String, builder: (T) -> Widget): Widget {
    let out = ArrayList<Widget>()
    for (item in items) {
        out.add(Keyed(key(item), builder(item)))
    }
    Widget(WidgetKind.Fragment, children: out.toArray())
}

/** 展开 Fragment 子项。 */
public func flattenChildren(children: Array<Widget>): Array<Widget> {
    let out = ArrayList<Widget>()
    for (w in children) {
        if (w.kind.toString() == "Fragment") {
            for (c in w.children) {
                out.add(c)
            }
        } else {
            out.add(w)
        }
    }
    out.toArray()
}

/** 为子项设置 Flex 权重（在 Row/Column 中分配剩余主轴空间）。 */
public func Flex(weight: Int64, child: Widget): Widget {
    let w = Widget(child.kind, key: child.key, modifier: child.modifier, text: child.text, wrap: child.wrap,
        textToken: child.textToken, onClick: child.onClick, onFocus: child.onFocus, onBlur: child.onBlur,
        enabled: child.enabled, flex: weight, gapVp: child.gapVp, paddingVp: child.paddingVp,
        justify: child.justify, alignItems: child.alignItems, alignment: child.alignment, columns: child.columns,
        ratio: child.ratio, child: child.child, children: child.children, theme: child.theme,
        onDraw: child.onDraw, onPointer: child.onPointer, onKey: child.onKey, control: child.control,
        animatedTarget: child.animatedTarget, animatedSpec: child.animatedSpec,
        animatedBuilder: child.animatedBuilder, animatedMode: child.animatedMode,
        animatedColorTarget: child.animatedColorTarget, animatedColorBuilder: child.animatedColorBuilder,
        animatedTransformTarget: child.animatedTransformTarget,
        animatedTransformBuilder: child.animatedTransformBuilder,
        animatedSizeTargetW: child.animatedSizeTargetW, animatedSizeTargetH: child.animatedSizeTargetH,
        animatedSizeBuilder: child.animatedSizeBuilder, animatedSpring: child.animatedSpring)
    w
}
