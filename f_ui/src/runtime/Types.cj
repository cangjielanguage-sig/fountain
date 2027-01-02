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
package fountain::f_ui.runtime

import std.collection.ArrayList
import fountain::f_font.engine.TextEngine
import fountain::f_font.layout.ParagraphLayout
import fountain::f_font.glyph.TextRunBuilder
import fountain::f_gfx.base.{Bitmap, Rgba8}
import fountain::f_gfx.geom.{Color, Rect}
import fountain::f_gfx.raster.{DrawScene, TextRun}
import fountain::f_ui.layout.*
import fountain::f_ui.theme.*
import fountain::f_ui.style.*
import fountain::f_ui.widgets.*
import fountain::f_ui.services.*
import fountain::f_ui.animation.*

public enum FrameResult {
    | NoWork
    | Updated

    public func toString(): String {
        match (this) {
            case NoWork => "NoWork"
            case Updated => "Updated"
        }
    }
}

public class UiOptions {
    public var theme: Theme
    public var dpr: Float64
    public var fontScale: Float64
    public var viewportWidthVp: Float64
    public var viewportHeightVp: Float64
    public var safeArea: Insets
    public var reduceTransparency: Bool
    public var reduceMotion: Bool
    public var diagnosticsEnabled: Bool
    public var textEngine: Option<TextEngine>
    public var limits: UiLimits
    public var clipboard: Option<ClipboardService>
    public var ime: Option<ImeService>
    public var layoutDirection: LayoutDirection

    public init(theme!: Theme = Theme.light(), dpr!: Float64 = 1.0, fontScale!: Float64 = 1.0,
        viewportWidthVp!: Float64 = 1024.0, viewportHeightVp!: Float64 = 768.0,
        safeArea!: Insets = Insets(), reduceTransparency!: Bool = false, reduceMotion!: Bool = false,
        diagnosticsEnabled!: Bool = true, textEngine!: Option<TextEngine> = None,
        limits!: UiLimits = UiLimits(), clipboard!: Option<ClipboardService> = None,
        ime!: Option<ImeService> = None, layoutDirection!: LayoutDirection = LayoutDirection.Ltr) {
        this.theme = theme
        this.dpr = dpr
        this.fontScale = fontScale
        this.viewportWidthVp = viewportWidthVp
        this.viewportHeightVp = viewportHeightVp
        this.safeArea = safeArea
        this.reduceTransparency = reduceTransparency
        this.reduceMotion = reduceMotion
        this.diagnosticsEnabled = diagnosticsEnabled
        this.textEngine = textEngine
        this.limits = limits
        this.clipboard = clipboard
        this.ime = ime
        this.layoutDirection = layoutDirection
    }
}

public class SemanticsNode {
    public let id: String
    public let role: String
    public let label: String
    public let value: String
    public let enabled: Bool
    public let focused: Bool
    public let bounds: Rect

    public init(id: String, role: String, label: String, value: String, enabled: Bool, focused: Bool,
        bounds: Rect) {
        this.id = id
        this.role = role
        this.label = label
        this.value = value
        this.enabled = enabled
        this.focused = focused
        this.bounds = bounds
    }
}

public class UiStats {
    public var frameIndex: Int64 = 0
    public var rebuilds: Int64 = 0
    public var layouts: Int64 = 0
    public var paints: Int64 = 0
    public var nodesCreated: Int64 = 0
    public var nodesReused: Int64 = 0
    public var nodesDisposed: Int64 = 0
    public var activeSubscriptions: Int64 = 0
    public var textMeasureCount: Int64 = 0
    public var glassFallbacks: Int64 = 0
    public var diagnostics: ArrayList<LayoutDiagnostic> = ArrayList<LayoutDiagnostic>()
    public var frameNs: Int64 = 0
    public var buildNs: Int64 = 0
    public var layoutNs: Int64 = 0
    public var paintNs: Int64 = 0
    public var animationsStarted: Int64 = 0
    public var animationsCompleted: Int64 = 0
    public var clipboardOps: Int64 = 0
    public var clipboardUnavailable: Int64 = 0
    public var imeEvents: Int64 = 0
    public var wheelScrolls: Int64 = 0

    public init() {}
}

class Node {
    let id: Int64
    var path: String = ""
    var kind: WidgetKind
    var widget: Widget
    var key: String
    var theme: Theme
    var parent: Option<Node> = None
    var children: Array<Node> = Array<Node>()
    var box: LayoutBox = LayoutBox()
    var cachedConstraints: Option<Constraints> = None
    var layoutDirty: Bool = true
    var subtreeLayoutDirty: Bool = true
    var hovered: Bool = false
    var pressed: Bool = false
    var focused: Bool = false
    var measureValid: Bool = false
    var measureConstraints: Option<Constraints> = None
    var measureSize: Size2 = Size2(0.0, 0.0)
    var textResult: Option<TextMeasureResult> = None
    var cachedTextRuns: Option<Array<TextRun>> = None
    var cachedRunsX: Float64 = 0.0
    var cachedRunsY: Float64 = 0.0
    var cachedRunsColor: Option<Color> = None
    var alive: Bool = true
    var editCaret: Int64 = 0
    var editAnchor: Int64 = -1
    var editPreedit: String = ""
    var editInitialized: Bool = false
    var sliderDragging: Bool = false
    var scrollContentHeight: Float64 = 0.0
    var scrollOffset: Float64 = 0.0
    /** Dialog 拖动偏移（相对其布局位置的物理像素偏移）。 */
    var dialogDX: Float64 = 0.0
    var dialogDY: Float64 = 0.0
    var menuActiveIndex: Int64 = 0
    var tooltipRevealAtNs: Int64 = 0
    var tooltipHidden: Bool = false
    var tooltipRevealed: Bool = false
    var tooltipHovered: Bool = false
    var tooltipFadeActive: Bool = false
    var animCurrent: Float64 = 0.0
    var animFrom: Float64 = 0.0
    var animTo: Float64 = 0.0
    var animStartNs: Int64 = 0
    var animDurNs: Int64 = 0
    var animEasing: EasingKind = EasingKind.Linear
    var animActive: Bool = false
    var animations: ArrayList<AnimTrack> = ArrayList<AnimTrack>()
    var animOpacity: Option<Float64> = None
    var animBackground: Option<Color> = None
    var animBorderColor: Option<Color> = None
    var animRadiusPx: Option<Float64> = None
    var animRadiusTl: Option<Float64> = None
    var animRadiusTr: Option<Float64> = None
    var animRadiusBr: Option<Float64> = None
    var animRadiusBl: Option<Float64> = None
    var inputScrollX: Float64 = 0.0
    var inputScrollY: Float64 = 0.0
    var scrollOffsetX: Float64 = 0.0
    var scrollContentWidth: Float64 = 0.0
    var tooltipBubbleW: Float64 = 0.0
    var tooltipBubbleH: Float64 = 0.0
    var tooltipFadeStartNs: Int64 = 0
    var dragAutoStartNs: Int64 = 0
    var dragAutoNodeId: Option<Int64> = None
    var dragAutoVelX: Float64 = 0.0
    var dragAutoVelY: Float64 = 0.0
    var inertiaNodeId: Option<Int64> = None
    var inertiaVelX: Float64 = 0.0
    var inertiaVelY: Float64 = 0.0
    var animMode: String = "float"
    var animColorFrom: Color = Color(0.0, 0.0, 0.0)
    var animColorTo: Color = Color(0.0, 0.0, 0.0)
    var animColorCurrent: Color = Color(0.0, 0.0, 0.0)
    var animTransformFrom: TransformSpec = TransformSpec()
    var animTransformTo: TransformSpec = TransformSpec()
    var animTransformCurrent: TransformSpec = TransformSpec()
    var animSizeFromW: Float64 = 0.0
    var animSizeFromH: Float64 = 0.0
    var animSizeToW: Float64 = 0.0
    var animSizeToH: Float64 = 0.0
    var animSizeCurrentW: Float64 = 0.0
    var animSizeCurrentH: Float64 = 0.0
    var animVelocity: Float64 = 0.0
    var animSpringStiffness: Float64 = 0.0
    var animSpringDamping: Float64 = 0.0
    var animLastTickNs: Int64 = 0

    init(id: Int64, kind: WidgetKind, widget: Widget, key: String, theme: Theme) {
        this.id = id
        this.kind = kind
        this.widget = widget
        this.key = key
        this.theme = theme
    }

    func radiusPxForPaint(): Float64 {
        0.0
    }
}

class Size2 {
    let width: Float64
    let height: Float64
    init(width: Float64, height: Float64) {
        this.width = width
        this.height = height
    }
}
