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

import std.collection.{ArrayList, HashMap}
import std.math.*
import std.time.*
import fountain::f_gfx.base.Bitmap
import fountain::f_gfx.geom.{Color, Path, Point2, Rect, Transform2D}
import fountain::f_gfx.shapes.roundedRect
import fountain::f_gfx.raster.Canvas as GfxCanvas
import fountain::f_gfx.raster.{Brush, GradientStop, CpuRasterizer, DrawCommand, DrawScene, GlassQuality, GlassStyle, RenderStats, Shadow, TextRun}
import fountain::f_font.engine.TextEngine
import fountain::f_font.glyph.{TextRunBuilder, GlyphRasterizer}
import fountain::f_ui.reactive.*
import fountain::f_ui.layout.*
import fountain::f_ui.theme.*
import fountain::f_ui.style.*
import fountain::f_ui.widgets.*
import fountain::f_ui.events.*
import fountain::f_ui.text.*
import fountain::f_ui.animation.*
import fountain::f_ui.services.*

class VisibleTreeRow {
    let key: String
    let title: String
    let depth: Int64
    VisibleTreeRow(key: String, title: String, depth: Int64) {
        this.key = key
        this.title = title
        this.depth = depth
    }
}

class RuntimeFlag {
    var needsFrame: Bool = true
}

class FrameWatcher <: Observer {
    let id: Int64
    let flag: RuntimeFlag

    init(flag: RuntimeFlag) {
        this.id = allocateObserverId()
        this.flag = flag
    }

    public func observerId(): Int64 {
        this.id
    }

    public func markDirty(): Unit {
        this.flag.needsFrame = true
    }
}

class FlexInfo {
    let size: Size2
    let childConstraints: Array<Constraints>
    let childX: Array<Float64>
    let childY: Array<Float64>

    init(size: Size2, childConstraints: Array<Constraints>, childX: Array<Float64>, childY: Array<Float64>) {
        this.size = size
        this.childConstraints = childConstraints
        this.childX = childX
        this.childY = childY
    }
}

/** 节点属性过渡轨道：一次从 from 到 to 的缓动推进。 */
class AnimTrack {
    let kind: String
    let fromF: Float64
    let toF: Float64
    let fromColor: Color
    let toColor: Color
    let startNs: Int64
    let durationNs: Int64
    let easing: EasingKind

    init(kind: String, fromF!: Float64 = 0.0, toF!: Float64 = 0.0,
        fromColor!: Color = Color(0.0, 0.0, 0.0), toColor!: Color = Color(0.0, 0.0, 0.0),
        startNs!: Int64, durationNs!: Int64, easing!: EasingKind) {
        this.kind = kind
        this.fromF = fromF
        this.toF = toF
        this.fromColor = fromColor
        this.toColor = toColor
        this.startNs = startNs
        this.durationNs = durationNs
        this.easing = easing
    }
}

func sameAnimColor(a: Color, b: Color): Bool {
    a.red == b.red && a.green == b.green && a.blue == b.blue && a.alpha == b.alpha
}

func lerpColor(a: Color, b: Color, t: Float64): Color {
    let k = clamp01(t)
    Color(a.red + (b.red - a.red) * k, a.green + (b.green - a.green) * k,
        a.blue + (b.blue - a.blue) * k, alpha: a.alpha + (b.alpha - a.alpha) * k)
}

public class UiApp {
    public let view: () -> Widget
    public let options: UiOptions
    public let engine: TextEngine
    let measurer: TextMeasurer
    let runBuilder: TextRunBuilder
    public var env: UiEnv
    let limits: UiLimits
    let statsObj: UiStats
    let flag: RuntimeFlag
    let watcher: FrameWatcher
    let origin: MonoTime
    var dependencies: Array<Dependency> = Array<Dependency>()
    var rootOpt: Option<Node> = None
    let aliveNodes = HashMap<Int64, Node>()
    var nextNodeId: Int64 = 1
    var needsPaint: Bool = true
    var sceneOpt: Option<DrawScene> = None
    let pendingPointers = ArrayList<PointerEvent>()
    let pendingKeys = ArrayList<KeyEvent>()
    let pendingWheels = ArrayList<WheelEvent>()
    var textDragNodeId: Option<Int64> = None
    var modalPrevFocus: Option<Int64> = None
    var focusedNodeId: Option<Int64> = None
    var pressedNodeId: Option<Int64> = None
    var dragCandidateId: Option<Int64> = None
    var draggingId: Option<Int64> = None
    var dragStartX: Float64 = 0.0
    var dragStartY: Float64 = 0.0
    var dragHoverId: Option<Int64> = None
    var dragConsumedClick: Bool = false
    var dragX: Float64 = 0.0
    var dragY: Float64 = 0.0
    var dragAutoStartNs: Int64 = 0
    var dragAutoNodeId: Option<Int64> = None
    var dragAutoVelX: Float64 = 0.0
    var dragAutoVelY: Float64 = 0.0
    var inertiaNodeId: Option<Int64> = None
    var inertiaVelX: Float64 = 0.0
    var inertiaVelY: Float64 = 0.0
    // 触摸拖动滚动（ScrollView/List/TableView 内容区手势滚动 + 惯性）
    var touchScrollNodeId: Option<Int64> = None
    var touchScrollActive: Bool = false
    var touchScrollHorizontal: Bool = false
    var touchScrollLastX: Float64 = 0.0
    var touchScrollLastY: Float64 = 0.0
    var touchScrollVelX: Float64 = 0.0
    var touchScrollVelY: Float64 = 0.0
    var touchScrollAccumX: Float64 = 0.0
    var touchScrollAccumY: Float64 = 0.0
    // 对话框拖动
    var dialogDragId: Option<Int64> = None
    var dialogDragActive: Bool = false
    var dialogDragStartPx: Float64 = 0.0
    var dialogDragStartPy: Float64 = 0.0
    var dialogDragOrigDX: Float64 = 0.0
    var dialogDragOrigDY: Float64 = 0.0
    /** 本帧仅因覆盖层（对话框）移动产生的脏区（视口物理像素），其它绘制原因会使其失效。 */
    var overlayDirty: Option<Rect> = None
    /** 上一帧完成后可用的局部重绘脏区；需整帧重绘时为 None。 */
    var lastPaintDirty: Option<Rect> = None
    let hoveredIds = ArrayList<Int64>()
    var disposed: Bool = false
    var diagnosticsEnabled: Bool
    var clockNsOverride: Option<Int64> = None
    let clipboard: Option<ClipboardService>
    let ime: Option<ImeService>
    let pendingIme = ArrayList<ImeEvent>()

    public init(view: () -> Widget, options!: UiOptions = UiOptions()) {
        this.view = view
        this.options = options
        this.engine = match (options.textEngine) {
            case Some(e) => e
            case None => TextEngine()
        }
        this.env = UiEnv(dpr: options.dpr, fontScale: options.fontScale,
            viewportWidthVp: options.viewportWidthVp, viewportHeightVp: options.viewportHeightVp,
            safeArea: options.safeArea, reduceTransparency: options.reduceTransparency,
            reduceMotion: options.reduceMotion, direction: options.layoutDirection)
        this.limits = options.limits
        this.statsObj = UiStats()
        this.flag = RuntimeFlag()
        this.watcher = FrameWatcher(this.flag)
        this.origin = MonoTime.now()
        this.measurer = TextMeasurer(this.engine, maxEntries: options.limits.maxTextCacheEntries)
        this.runBuilder = TextRunBuilder(this.engine.registry, cache: this.engine.cache,
            rasterizer: GlyphRasterizer(limits: this.engine.limits))
        this.diagnosticsEnabled = options.diagnosticsEnabled
        this.clipboard = options.clipboard
        this.ime = options.ime
    }

    public func textEngine(): TextEngine {
        this.engine
    }

    public func stats(): UiStats {
        this.statsObj
    }

    public func breakpoint(): Breakpoint {
        this.env.breakpointVp()
    }

    public func requestFrame(): Unit {
        this.flag.needsFrame = true
    }

    public func setViewport(widthVp: Float64, heightVp: Float64): Unit {
        this.env = this.env.withViewport(widthVp, heightVp)
        // 视口变化会让按窗口尺寸构建的视图（如控件总览的自适应布局）重新求值
        this.flag.needsFrame = true
        match (this.rootOpt) {
            case Some(r) => this.markLayoutDirty(r)
            case None => ()
        }
        this.needsPaint = true
    }

    public func environment(): UiEnv {
        this.env
    }

    func invalidateEnvRec(node: Node): Unit {
        node.measureValid = false
        node.layoutDirty = true
        node.subtreeLayoutDirty = true
        node.cachedTextRuns = None
        node.cachedRunsColor = None
        for (c in node.children) {
            this.invalidateEnvRec(c)
        }
    }

    /** 字体注册/重注册后刷新文本测量与绘制缓存（布局与绘制在下一帧重算）。 */
    public func refreshTextLayout(): Unit {
        this.measurer.clearCache()
        match (this.rootOpt) {
            case Some(r) =>
                this.invalidateEnvRec(r)
                this.markLayoutDirty(r)
            case None => ()
        }
        this.needsPaint = true
        this.requestFrame()
    }

    public func setEnvironment(dpr!: Float64, fontScale!: Float64, safeArea!: Insets,
        reduceTransparency!: Bool, reduceMotion!: Bool): Unit {
        if (dpr <= 0.0 || fontScale <= 0.0) {
            throw UiException(InvalidArgument, "dpr/fontScale 必须为正")
        }
        if (safeArea.top < 0.0 || safeArea.right < 0.0 || safeArea.bottom < 0.0 || safeArea.left < 0.0) {
            throw UiException(InvalidArgument, "安全区 inset 不能为负")
        }
        let old = this.env
        let same = old.dpr == dpr && old.fontScale == fontScale &&
            old.safeArea.top == safeArea.top && old.safeArea.right == safeArea.right &&
            old.safeArea.bottom == safeArea.bottom && old.safeArea.left == safeArea.left &&
            old.reduceTransparency == reduceTransparency && old.reduceMotion == reduceMotion
        if (same) {
            return
        }
        this.env = UiEnv(dpr: dpr, fontScale: fontScale, viewportWidthVp: old.viewportWidthVp,
            viewportHeightVp: old.viewportHeightVp, safeArea: safeArea,
            reduceTransparency: reduceTransparency, reduceMotion: reduceMotion, direction: old.direction)
        match (this.rootOpt) {
            case Some(r) =>
                this.invalidateEnvRec(r)
                this.markLayoutDirty(r)
            case None => ()
        }
        if (reduceMotion) {
            for ((_, n) in this.aliveNodes) {
                this.clearNodeAnimations(n)
            }
            this.finishAllAnimated()
        }
        this.needsPaint = true
    }

    public func setTheme(theme: Theme): Unit {
        this.options.theme = theme
        this.flag.needsFrame = true
    }

    public func dispatchPointer(event: PointerEvent): Unit {
        this.pendingPointers.add(event)
    }

    public func dispatchKey(event: KeyEvent): Unit {
        this.pendingKeys.add(event)
    }

    public func dispatchIme(event: ImeEvent): Unit {
        this.pendingIme.add(event)
    }

    public func dispatchWheel(event: WheelEvent): Unit {
        this.pendingWheels.add(event)
    }

    func nowNs(): Int64 {
        match (this.clockNsOverride) {
            case Some(v) => v
            case None => (MonoTime.now() - this.origin).toNanoseconds()
        }
    }

    /** 测试用：注入确定性动画时钟（毫秒）。 */
    public func setClockMs(ms: Int64): Unit {
        this.clockNsOverride = Some(ms * 1_000_000)
    }

    public func advanceClockMs(ms: Int64): Unit {
        let cur = match (this.clockNsOverride) {
            case Some(v) => v
            case None => this.nowNs()
        }
        this.clockNsOverride = Some(cur + ms * 1_000_000)
    }

    public func clearClockOverride(): Unit {
        this.clockNsOverride = None
    }

    /** 当前是否存在活动过渡动画。 */
    public func isAnimating(): Bool {
        for ((_, n) in this.aliveNodes) {
            if (n.animations.size > 0) { return true }
            let isAnimated = match (n.kind) {
                case Animated => true
                case _ => false
            }
            if (isAnimated && n.animActive) { return true }
        }
        false
    }

    func clearNodeAnimations(node: Node): Unit {
        if (node.kind.toString() == "Animated" && node.animActive) {
            node.animCurrent = node.animTo
            node.animActive = false
            this.needsPaint = true
        }
        if (node.animations.size > 0 || node.animOpacity.isSome() || node.animBackground.isSome() ||
            node.animBorderColor.isSome() || node.animRadiusPx.isSome() || node.animRadiusTl.isSome() ||
            node.animRadiusTr.isSome() || node.animRadiusBr.isSome() || node.animRadiusBl.isSome()) {
            node.animations.clear()
            node.animOpacity = None
            node.animBackground = None
            node.animBorderColor = None
            node.animRadiusPx = None
            node.animRadiusTl = None
            node.animRadiusTr = None
            node.animRadiusBr = None
            node.animRadiusBl = None
            this.needsPaint = true
        }
    }

    /** reduceMotion：所有 Animated 节点立即跳到目标值并同步子控件。 */
    func finishAllAnimated(): Unit {
        let list = ArrayList<Node>()
        for ((_, n) in this.aliveNodes) {
            if (n.kind.toString() == "Animated") {
                let m = n.widget.animatedMode
                if (m == "color") {
                    match (n.widget.animatedColorTarget) {
                        case Some(c) => n.animColorCurrent = c; n.animColorFrom = c; n.animColorTo = c
                        case None => ()
                    }
                } else if (m == "transform") {
                    match (n.widget.animatedTransformTarget) {
                        case Some(t) =>
                            n.animTransformCurrent = t
                            n.animTransformFrom = t
                            n.animTransformTo = t
                        case None => ()
                    }
                } else if (m == "size") {
                    n.animSizeCurrentW = n.widget.animatedSizeTargetW
                    n.animSizeCurrentH = n.widget.animatedSizeTargetH
                    n.animSizeFromW = n.animSizeCurrentW
                    n.animSizeFromH = n.animSizeCurrentH
                    n.animSizeToW = n.animSizeCurrentW
                    n.animSizeToH = n.animSizeCurrentH
                } else {
                    n.animCurrent = n.widget.animatedTarget
                    n.animTo = n.animCurrent
                    n.animFrom = n.animTo
                }
                n.animActive = false
                n.animVelocity = 0.0
                list.add(n)
            }
        }
        for (n in list) {
            if (n.alive) { this.syncAnimatedChildren(n) }
        }
    }

    func replaceTrack(node: Node, track: AnimTrack): Unit {
        let keep = ArrayList<AnimTrack>()
        for (t in node.animations) {
            if (t.kind != track.kind) {
                keep.add(t)
            }
        }
        keep.add(track)
        node.animations = keep
    }

    func restoreModalFocus(): Unit {
        match (this.modalPrevFocus) {
            case Some(pid) =>
                this.modalPrevFocus = None
                match (this.rootOpt) {
                    case Some(r) =>
                        if (this.findOpenModal(r).isNone()) {
                            match (this.aliveNodes.get(pid)) {
                                case Some(n) => this.setFocusNode(Some(n.id))
                                case None => ()
                            }
                        }
                    case None => ()
                }
            case None => ()
        }
    }

    func controlStateChanged(a: Control, b: Control): Bool {
        if (a.selectedKey != b.selectedKey || a.checked != b.checked || a.isOpen != b.isOpen ||
            a.valueFloat != b.valueFloat) {
            return true
        }
        if (a.expandedKeys.size != b.expandedKeys.size) { return true }
        for (i in 0..a.expandedKeys.size) {
            if (a.expandedKeys[i] != b.expandedKeys[i]) { return true }
        }
        false
    }

    /** 控件状态（选中/展开/值）变化时的默认微过渡：opacity 从 0.86 回到 1（theme.motion.fast）。 */
    func startControlFlash(node: Node): Unit {
        if (this.env.reduceMotion) { return }
        let spec = node.theme.motion.fast
        if (spec.durationMs <= 0) { return }
        node.animOpacity = Some(0.86)
        this.replaceTrack(node, AnimTrack("opacity", fromF: 0.86, toF: 1.0, startNs: this.nowNs(),
            durationNs: spec.durationMs * 1_000_000, easing: spec.easing))
        if (this.diagnosticsEnabled) { this.statsObj.animationsStarted += 1 }
        this.needsPaint = true
    }

    func startControlFade(node: Node): Unit {
        if (this.env.reduceMotion) { return }
        let dur = node.theme.motion.fast.durationMs * 1_000_000
        node.animOpacity = Some(0.0)
        this.replaceTrack(node, AnimTrack("opacity", fromF: 0.0, toF: 1.0, startNs: this.nowNs(),
            durationNs: dur, easing: node.theme.motion.fast.easing))
        if (this.diagnosticsEnabled) { this.statsObj.animationsStarted += 1 }
        this.needsPaint = true
    }

    func startTransition(node: Node, oldRes: ResolvedStyle, newRes: ResolvedStyle, spec: TransitionSpec): Unit {
        if (spec.durationMs <= 0 || this.env.reduceMotion) {
            return
        }
        let durNs = spec.durationMs * 1_000_000
        let now = this.nowNs()
        var started = false
        if (oldRes.opacity != newRes.opacity) {
            node.animOpacity = Some(oldRes.opacity)
            this.replaceTrack(node, AnimTrack("opacity", fromF: oldRes.opacity, toF: newRes.opacity,
                startNs: now, durationNs: durNs, easing: spec.easing))
            started = true
        }
        match ((oldRes.background, newRes.background)) {
            case (Some(a), Some(b)) =>
                if (!sameAnimColor(a, b)) {
                    node.animBackground = Some(a)
                    this.replaceTrack(node, AnimTrack("background", fromColor: a, toColor: b,
                        startNs: now, durationNs: durNs, easing: spec.easing))
                    started = true
                }
            case _ => ()
        }
        match ((oldRes.borderColor, newRes.borderColor)) {
            case (Some(a), Some(b)) =>
                if (!sameAnimColor(a, b)) {
                    node.animBorderColor = Some(a)
                    this.replaceTrack(node, AnimTrack("borderColor", fromColor: a, toColor: b,
                        startNs: now, durationNs: durNs, easing: spec.easing))
                    started = true
                }
            case _ => ()
        }
        let oldUniform = oldRes.radiusTopLeftPx == oldRes.radiusTopRightPx &&
            oldRes.radiusTopLeftPx == oldRes.radiusBottomRightPx && oldRes.radiusTopLeftPx == oldRes.radiusBottomLeftPx
        let newUniform = newRes.radiusTopLeftPx == newRes.radiusTopRightPx &&
            newRes.radiusTopLeftPx == newRes.radiusBottomRightPx && newRes.radiusTopLeftPx == newRes.radiusBottomLeftPx
        if (!oldRes.radiusPercent && !newRes.radiusPercent && oldUniform && newUniform) {
            if (oldRes.radiusPx != newRes.radiusPx) {
                node.animRadiusPx = Some(oldRes.radiusPx)
                this.replaceTrack(node, AnimTrack("radius", fromF: oldRes.radiusPx, toF: newRes.radiusPx,
                    startNs: now, durationNs: durNs, easing: spec.easing))
                started = true
            }
        } else if (!oldRes.radiusPercent && !newRes.radiusPercent) {
            let pairs = [(oldRes.radiusTopLeftPx, newRes.radiusTopLeftPx, "radiusTL"),
                (oldRes.radiusTopRightPx, newRes.radiusTopRightPx, "radiusTR"),
                (oldRes.radiusBottomRightPx, newRes.radiusBottomRightPx, "radiusBR"),
                (oldRes.radiusBottomLeftPx, newRes.radiusBottomLeftPx, "radiusBL")]
            for (p in pairs) {
                if (p[0] != p[1]) {
                    match (p[2]) {
                        case "radiusTL" => node.animRadiusTl = Some(p[0])
                        case "radiusTR" => node.animRadiusTr = Some(p[0])
                        case "radiusBR" => node.animRadiusBr = Some(p[0])
                        case _ => node.animRadiusBl = Some(p[0])
                    }
                    this.replaceTrack(node, AnimTrack(p[2], fromF: p[0], toF: p[1], startNs: now,
                        durationNs: durNs, easing: spec.easing))
                    started = true
                }
            }
        }
        if (started) {
            if (this.diagnosticsEnabled) { this.statsObj.animationsStarted += 1 }
            this.needsPaint = true
        }
    }

    func tickAnimations(): Bool {
        let now = this.nowNs()
        var anyActive = false
        var changed = false
        let animNodes = ArrayList<Node>()
        for ((_, n) in this.aliveNodes) {
            let isAnimated = match (n.kind) {
                case Animated => true
                case _ => false
            }
            if (isAnimated && n.animActive) {
                changed = true
                animNodes.add(n)
                let mode = n.widget.animatedMode
                var done = false
                if (this.env.reduceMotion) {
                    this.snapAnimatedNode(n)
                    done = true
                } else if (mode == "float" && n.animSpringStiffness > 0.0) {
                    let dtNs = max(0, now - n.animLastTickNs)
                    n.animLastTickNs = now
                    let dt = min(0.05, Float64(dtNs) / 1_000_000_000.0)
                    let steps = max(1, Int64(ceil(dt / 0.004)))
                    let h = dt / Float64(steps)
                    let k = n.animSpringStiffness
                    let c = n.animSpringDamping
                    for (_ in 0..steps) {
                        let acc = -k * (n.animCurrent - n.animTo) - c * n.animVelocity
                        n.animVelocity += acc * h
                        n.animCurrent += n.animVelocity * h
                    }
                    if (abs(n.animCurrent - n.animTo) < 0.05 && abs(n.animVelocity) < 0.5) {
                        n.animCurrent = n.animTo
                        n.animVelocity = 0.0
                        done = true
                    }
                } else if (n.animDurNs <= 0) {
                    this.snapAnimatedNode(n)
                    done = true
                } else {
                    let elapsed = now - n.animStartNs
                    let raw = clamp01(Float64(elapsed) / Float64(n.animDurNs))
                    let eased = applyEasing(n.animEasing, raw)
                    if (raw >= 1.0) {
                        this.snapAnimatedNode(n)
                        done = true
                    } else {
                        if (mode == "color") {
                            n.animColorCurrent = lerpColor(n.animColorFrom, n.animColorTo, eased)
                        } else if (mode == "transform") {
                            n.animTransformCurrent = lerpTransform(n.animTransformFrom, n.animTransformTo, eased)
                        } else if (mode == "size") {
                            n.animSizeCurrentW = lerpFloat(n.animSizeFromW, n.animSizeToW, eased)
                            n.animSizeCurrentH = lerpFloat(n.animSizeFromH, n.animSizeToH, eased)
                        } else {
                            n.animCurrent = lerpFloat(n.animFrom, n.animTo, eased)
                        }
                    }
                }
                if (done) {
                    n.animActive = false
                    if (this.diagnosticsEnabled) { this.statsObj.animationsCompleted += 1 }
                } else {
                    anyActive = true
                }
            }
            if (n.animations.size == 0) { continue }
            if (this.env.reduceMotion) {
                this.clearNodeAnimations(n)
                continue
            }
            let keep = ArrayList<AnimTrack>()
            for (t in n.animations) {
                let elapsed = now - t.startNs
                let raw = if (t.durationNs <= 0) { 1.0 } else { clamp01(Float64(elapsed) / Float64(t.durationNs)) }
                let eased = applyEasing(t.easing, raw)
                changed = true
                if (raw >= 1.0) {
                    match (t.kind) {
                        case "opacity" => n.animOpacity = None
                        case "radius" => n.animRadiusPx = None
                        case "radiusTL" => n.animRadiusTl = None
                        case "radiusTR" => n.animRadiusTr = None
                        case "radiusBR" => n.animRadiusBr = None
                        case "radiusBL" => n.animRadiusBl = None
                        case "background" => n.animBackground = None
                        case "borderColor" => n.animBorderColor = None
                        case _ => ()
                    }
                    if (this.diagnosticsEnabled) { this.statsObj.animationsCompleted += 1 }
                } else {
                    match (t.kind) {
                        case "opacity" => n.animOpacity = Some(lerpFloat(t.fromF, t.toF, eased))
                        case "radius" => n.animRadiusPx = Some(lerpFloat(t.fromF, t.toF, eased))
                        case "radiusTL" => n.animRadiusTl = Some(lerpFloat(t.fromF, t.toF, eased))
                        case "radiusTR" => n.animRadiusTr = Some(lerpFloat(t.fromF, t.toF, eased))
                        case "radiusBR" => n.animRadiusBr = Some(lerpFloat(t.fromF, t.toF, eased))
                        case "radiusBL" => n.animRadiusBl = Some(lerpFloat(t.fromF, t.toF, eased))
                        case "background" => n.animBackground = Some(lerpColor(t.fromColor, t.toColor, eased))
                        case "borderColor" => n.animBorderColor = Some(lerpColor(t.fromColor, t.toColor, eased))
                        case _ => ()
                    }
                    keep.add(t)
                    anyActive = true
                }
            }
            n.animations = keep
        }
        for (n in animNodes) {
            if (n.alive) { this.syncAnimatedChildren(n) }
        }
        if (changed) {
            this.needsPaint = true
        }
        anyActive
    }

    func snapAnimatedNode(node: Node): Unit {
        let mode = node.widget.animatedMode
        if (mode == "color") {
            node.animColorCurrent = node.animColorTo
        } else if (mode == "transform") {
            node.animTransformCurrent = node.animTransformTo
        } else if (mode == "size") {
            node.animSizeCurrentW = node.animSizeToW
            node.animSizeCurrentH = node.animSizeToH
        } else {
            node.animCurrent = node.animTo
        }
    }

    /** 目标变化：按动画模式从当前显示值启动线性/弹簧插值（reduceMotion/零时长直接到终值）。 */
    func applyAnimatedTarget(node: Node, oldWidget: Widget, widget: Widget): Unit {
        let oldIsAnimated = oldWidget.kind.toString() == "Animated"
        let mode = widget.animatedMode
        if (mode != node.animMode) {
            node.animMode = mode
            node.animActive = false
        }
        let spec = match (widget.animatedSpec) {
            case Some(sp) => sp
            case None => TransitionSpec()
        }
        var changed = false
        if (mode == "color") {
            let newC = match (widget.animatedColorTarget) { case Some(c) => c; case None => node.animColorCurrent }
            let oldC = match (oldWidget.animatedColorTarget) { case Some(c) => c; case None => newC }
            changed = !oldIsAnimated || !sameAnimColor(oldC, newC)
            node.animColorTo = newC
            if (!changed) { return }
            if (this.env.reduceMotion || spec.durationMs <= 0) {
                node.animColorCurrent = newC
                node.animColorFrom = newC
                node.animActive = false
                return
            }
            node.animColorFrom = node.animColorCurrent
        } else if (mode == "transform") {
            let newT = match (widget.animatedTransformTarget) { case Some(t) => t; case None => node.animTransformCurrent }
            let oldT = match (oldWidget.animatedTransformTarget) { case Some(t) => t; case None => newT }
            changed = !oldIsAnimated || !sameTransform(oldT, newT)
            node.animTransformTo = newT
            if (!changed) { return }
            if (this.env.reduceMotion || spec.durationMs <= 0) {
                node.animTransformCurrent = newT
                node.animTransformFrom = newT
                node.animActive = false
                return
            }
            node.animTransformFrom = node.animTransformCurrent
        } else if (mode == "size") {
            let nw = widget.animatedSizeTargetW
            let nh = widget.animatedSizeTargetH
            let ow = oldWidget.animatedSizeTargetW
            let oh = oldWidget.animatedSizeTargetH
            changed = !oldIsAnimated || ow != nw || oh != nh
            node.animSizeToW = nw
            node.animSizeToH = nh
            if (!changed) { return }
            if (this.env.reduceMotion || spec.durationMs <= 0) {
                node.animSizeCurrentW = nw
                node.animSizeCurrentH = nh
                node.animSizeFromW = nw
                node.animSizeFromH = nh
                node.animActive = false
                return
            }
            node.animSizeFromW = node.animSizeCurrentW
            node.animSizeFromH = node.animSizeCurrentH
        } else {
            let newTarget = widget.animatedTarget
            let oldTarget = oldWidget.animatedTarget
            changed = !oldIsAnimated || oldTarget != newTarget
            node.animTo = newTarget
            if (!changed) { return }
            match (widget.animatedSpring) {
                case Some(sp) =>
                    node.animSpringStiffness = sp.stiffness
                    node.animSpringDamping = sp.damping
                case None =>
                    node.animSpringStiffness = 0.0
                    node.animSpringDamping = 0.0
            }
            if (this.env.reduceMotion || (node.animSpringStiffness <= 0.0 && spec.durationMs <= 0)) {
                node.animCurrent = newTarget
                node.animActive = false
                node.animFrom = newTarget
                node.animVelocity = 0.0
                return
            }
            node.animFrom = node.animCurrent
            node.animVelocity = 0.0
        }
        node.animStartNs = this.nowNs()
        node.animLastTickNs = node.animStartNs
        node.animDurNs = spec.durationMs * 1_000_000
        node.animEasing = spec.easing
        node.animActive = true
        if (this.diagnosticsEnabled) { this.statsObj.animationsStarted += 1 }
    }

    func syncAnimatedChildren(node: Node): Unit {
        if (!node.alive) { return }
        this.updateExisting(node, node.widget, node.theme, 0)
        this.assignPaths(node, node.path)
    }

    func incLayout(): Unit {
        if (this.diagnosticsEnabled) { this.statsObj.layouts += 1 }
    }

    func incRebuild(): Unit {
        if (this.diagnosticsEnabled) { this.statsObj.rebuilds += 1 }
    }

    func addDiagnostic(path: String, kind: DiagnosticKind, axis: String, desired: Float64, available: Float64,
        message: String): Unit {
        if (this.diagnosticsEnabled) {
            this.statsObj.diagnostics.add(LayoutDiagnostic(path, kind, axis, desired, available, message))
        }
    }

    // ---------------- Frame ----------------

    public func frame(): FrameResult {
        let t0 = this.nowNs()
        let result = this.runFrame()
        if (this.diagnosticsEnabled) {
            this.statsObj.frameNs += this.nowNs() - t0
        }
        result
    }

    func runFrame(): FrameResult {
        var didWork = false
        // 仅当本帧输入只有指针 Move 时才可能走覆盖层局部重绘（例如拖动对话框）
        var onlyDragMoves = this.pendingPointers.size > 0 && this.pendingKeys.size == 0 &&
            this.pendingIme.size == 0 && this.pendingWheels.size == 0
        if (onlyDragMoves) {
            for (pe in this.pendingPointers) {
                if (pe.kind.toString() != "Move") { onlyDragMoves = false }
            }
        }
        this.overlayDirty = None
        if (this.pendingPointers.size > 0 || this.pendingKeys.size > 0 || this.pendingIme.size > 0 ||
            this.pendingWheels.size > 0) {
            this.processEvents()
            didWork = true
        }
        flushEffects()
        let animActive = this.tickAnimations()
        let tooltipPending = this.tickTooltips()
        let dragScrolled = this.tickDragAutoScroll()
        let inertiaMoved = this.tickDragInertia()
        let initial = this.rootOpt.isNone()
        var rebuilt = false
        var laidOut = false
        var painted = false
        if (this.diagnosticsEnabled) {
            this.statsObj.frameIndex += 1
        }
        if (!initial && !this.flag.needsFrame && !this.rootNeedsLayout() && !this.needsPaint && !animActive &&
            !tooltipPending && !dragScrolled && !inertiaMoved) {
            this.lastPaintDirty = None
            return if (didWork) { FrameResult.Updated } else { FrameResult.NoWork }
        }
        let buildStart = this.nowNs()
        if (initial || this.flag.needsFrame) {
            rebuilt = true
            let deps = this.dependencies
            for (d in deps) {
                d.removeObserver(this.watcher)
            }
            let (newDeps, newWidget) = collectDependencies(this.view)
            this.dependencies = newDeps
            for (d in newDeps) {
                d.addObserver(this.watcher)
            }
            if (this.diagnosticsEnabled) {
                this.statsObj.activeSubscriptions = newDeps.size
                this.statsObj.diagnostics.clear()
            }
            this.flag.needsFrame = false
            if (this.diagnosticsEnabled) {
                // clear handled in updateTree? keep diagnostics per frame
            }
            let oldFocusIdx = this.currentFocusIndex()
            this.updateTree(newWidget)
            this.ensureFocusValid(oldFocusIdx)
            didWork = true
        }
        if (this.diagnosticsEnabled) {
            this.statsObj.buildNs += this.nowNs() - buildStart
        }
        // layout
        if (this.rootNeedsLayout()) {
            laidOut = true
            let layoutStart = this.nowNs()
            let missBefore = this.measurer.cacheMisses()
            let root = match (this.rootOpt) {
                case Some(r) => r
                case None => throw UiException(InvalidTree, "根节点缺失")
            }
            let c = Constraints.loose(this.env.contentWidthPx(), this.env.contentHeightPx())
            this.layoutNode(root, c)
            let (ox, oy) = this.env.contentOriginPx()
            root.box.x = ox
            root.box.y = oy
            if (this.diagnosticsEnabled) {
                this.statsObj.layoutNs += this.nowNs() - layoutStart
                this.statsObj.textMeasureCount += this.measurer.cacheMisses() - missBefore
            }
            didWork = true
        }
        if (this.draggingId.isSome()) {
            match (this.rootOpt) {
                case Some(r) => this.refreshDragHover(r)
                case None => ()
            }
        }
        // paint
        if (this.needsPaint) {
            let paintStart = this.nowNs()
            let root = match (this.rootOpt) {
                case Some(r) => r
                case None => return FrameResult.NoWork
            }
            let canvas = GfxCanvas()
            this.paintNode(canvas, root, 0.0, 0.0)
            this.paintOverlays(canvas, root)
            this.paintDragPreview(canvas, root)
            this.sceneOpt = Some(canvas.build())
            this.needsPaint = false
            painted = true
            if (this.diagnosticsEnabled) {
                this.statsObj.paints += 1
                this.statsObj.paintNs += this.nowNs() - paintStart
            }
            didWork = true
        }
        var partialDirty: Option<Rect> = None
        if (onlyDragMoves && painted && !rebuilt && !laidOut && !initial && !animActive && !tooltipPending &&
            !dragScrolled && !inertiaMoved) {
            partialDirty = this.overlayDirty
        }
        this.lastPaintDirty = partialDirty
        if (didWork) { FrameResult.Updated } else { FrameResult.NoWork }
    }

    /** 上一帧完成绘制后可用于局部重绘（dirty rect）的脏区（视口物理像素）；需要整帧重绘时为 None。 */
    public func lastPaintDirtyRect(): Option<Rect> {
        this.lastPaintDirty
    }

    /** 累积覆盖层（对话框）移动前后的脏区并集（含 2px 边距，钳制在视口内）。 */
    func accumulateOverlayDirty(oldR: Rect, newR: Rect): Unit {
        let pad = 2.0
        let vw = this.env.viewportWidthVp * this.env.dpr
        let vh = this.env.viewportHeightVp * this.env.dpr
        var l = min(oldR.x, newR.x) - pad
        var t = min(oldR.y, newR.y) - pad
        var r = max(oldR.x + oldR.width, newR.x + newR.width) + pad
        var b = max(oldR.y + oldR.height, newR.y + newR.height) + pad
        if (l < 0.0) { l = 0.0 }
        if (t < 0.0) { t = 0.0 }
        if (r > vw) { r = vw }
        if (b > vh) { b = vh }
        if (r <= l || b <= t) { return }
        let nr = Rect(l, t, r - l, b - t)
        this.overlayDirty = match (this.overlayDirty) {
            case None => Some(nr)
            case Some(prev) =>
                let ul = min(prev.x, nr.x)
                let ut = min(prev.y, nr.y)
                let ur = max(prev.x + prev.width, nr.x + nr.width)
                let ub = max(prev.y + prev.height, nr.y + nr.height)
                Some(Rect(ul, ut, ur - ul, ub - ut))
        }
    }

    func ensureLayoutFresh(): Unit {
        if (!this.rootNeedsLayout()) { return }
        match (this.rootOpt) {
            case Some(root) =>
                let c = Constraints.loose(this.env.contentWidthPx(), this.env.contentHeightPx())
                this.layoutNode(root, c)
                let (ox, oy) = this.env.contentOriginPx()
                root.box.x = ox
                root.box.y = oy
                this.needsPaint = true
            case None => ()
        }
    }

    func rootNeedsLayout(): Bool {
        match (this.rootOpt) {
            case Some(r) => r.layoutDirty || r.subtreeLayoutDirty
            case None => false
        }
    }

    // ---------------- Tree / reconcile ----------------

    func effectiveTheme(widget: Widget, inherited: Theme): Theme {
        if (widget.kind.toString() == "ThemeScope") {
            match (widget.theme) {
                case Some(t) => t
                case None => inherited
            }
        } else {
            inherited
        }
    }

    func childWidgets(widget: Widget): Array<Widget> {
        match (widget.child) {
            case Some(c) => [c]
            case None => flattenChildren(widget.children)
        }
    }

    func childWidgetsFor(node: Node, widget: Widget): Array<Widget> {
        if (widget.kind.toString() == "Animated") {
            let mode = widget.animatedMode
            if (mode == "color") {
                match (widget.animatedColorBuilder) {
                    case Some(builder) => return [builder(node.animColorCurrent)]
                    case None => return Array<Widget>()
                }
            } else if (mode == "transform") {
                match (widget.animatedTransformBuilder) {
                    case Some(builder) => return [builder(node.animTransformCurrent)]
                    case None => return Array<Widget>()
                }
            } else if (mode == "size") {
                match (widget.animatedSizeBuilder) {
                    case Some(builder) => return [builder(node.animSizeCurrentW, node.animSizeCurrentH)]
                    case None => return Array<Widget>()
                }
            }
            match (widget.animatedBuilder) {
                case Some(builder) => return [builder(node.animCurrent)]
                case None => return Array<Widget>()
            }
        }
        this.childWidgets(widget)
    }

    func assignPaths(node: Node, path: String): Unit {
        node.path = path
        let n = node.children.size
        for (i in 0..n) {
            let c = node.children[i]
            let seg = if (c.key != "") { c.key } else { "${c.kind.toString()}[${i}]" }
            this.assignPaths(c, path + "/" + seg)
        }
    }

    func updateTree(newWidget: Widget): Unit {
        let inheritedTheme = this.options.theme
        match (this.rootOpt) {
            case Some(oldRoot) =>
                if (oldRoot.kind.toString() == newWidget.kind.toString()) {
                    this.updateExisting(oldRoot, newWidget, inheritedTheme, 0)
                } else {
                    this.disposeNode(oldRoot)
                    let nr = this.createNode(newWidget, None, inheritedTheme, 0)
                    this.rootOpt = Some(nr)
                }
            case None =>
                let nr = this.createNode(newWidget, None, inheritedTheme, 0)
                this.rootOpt = Some(nr)
        }
        match (this.rootOpt) {
            case Some(r) => this.assignPaths(r, "root")
            case None => ()
        }
    }

    func createNode(widget: Widget, parent: Option<Node>, inheritedTheme: Theme, depth: Int64): Node {
        if (depth > this.limits.maxTreeDepth) {
            throw UiException(LimitExceeded, "控件树深度超过上限：${this.limits.maxTreeDepth}")
        }
        if (this.aliveNodes.size >= this.limits.maxNodes) {
            throw UiException(LimitExceeded, "控件树节点数超过上限：${this.limits.maxNodes}")
        }
        let theme = this.effectiveTheme(widget, inheritedTheme)
        let id = this.nextNodeId
        this.nextNodeId += 1
        let node = Node(id, widget.kind, widget, widget.key, theme)
        node.parent = parent
        this.aliveNodes.add(id, node)
        if (this.diagnosticsEnabled) {
            this.statsObj.nodesCreated += 1
        }
        if (widget.kind.toString() == "Animated") {
            node.animMode = widget.animatedMode
            let mode = widget.animatedMode
            if (mode == "color") {
                let c = match (widget.animatedColorTarget) { case Some(v) => v; case None => Color(0.0, 0.0, 0.0) }
                node.animColorCurrent = c
                node.animColorFrom = c
                node.animColorTo = c
            } else if (mode == "transform") {
                let t = match (widget.animatedTransformTarget) { case Some(v) => v; case None => TransformSpec() }
                node.animTransformCurrent = t
                node.animTransformFrom = t
                node.animTransformTo = t
            } else if (mode == "size") {
                node.animSizeCurrentW = widget.animatedSizeTargetW
                node.animSizeCurrentH = widget.animatedSizeTargetH
                node.animSizeFromW = node.animSizeCurrentW
                node.animSizeFromH = node.animSizeCurrentH
                node.animSizeToW = node.animSizeCurrentW
                node.animSizeToH = node.animSizeCurrentH
            } else {
                node.animCurrent = widget.animatedTarget
                node.animFrom = widget.animatedTarget
                node.animTo = widget.animatedTarget
            }
            node.animActive = false
        }
        let cws = this.childWidgetsFor(node, widget)
        let kids = ArrayList<Node>()
        for (cw in cws) {
            kids.add(this.createNode(cw, Some(node), theme, depth + 1))
        }
        node.children = kids.toArray()
        node.layoutDirty = true
        node.subtreeLayoutDirty = true
        this.needsPaint = true
        node
    }

    func sameTextToken(a: Option<TextStyleToken>, b: Option<TextStyleToken>): Bool {
        match ((a, b)) {
            case (None, None) => true
            case (Some(x), Some(y)) =>
                x.family == y.family && x.fontSizeFp == y.fontSizeFp && x.weight == y.weight &&
                    x.letterSpacing == y.letterSpacing && x.lineHeight == y.lineHeight && x.italic == y.italic
            case _ => false
        }
    }

    func layoutFieldsSame(a: Widget, b: Widget): Bool {
        if (a.kind.toString() != b.kind.toString()) { return false }
        if (a.key != b.key || a.text != b.text || a.wrap != b.wrap) { return false }
        if (a.gapVp != b.gapVp || a.paddingVp != b.paddingVp || a.columns != b.columns || a.ratio != b.ratio) {
            return false
        }
        if (a.justify.toString() != b.justify.toString() ||
            a.alignItems.toString() != b.alignItems.toString() ||
            a.alignment.toString() != b.alignment.toString()) {
            return false
        }
        if (!this.sameTextToken(a.textToken, b.textToken)) { return false }
        sameLayoutModifier(a.modifier, b.modifier)
    }

    func sameStrArrays(a: Array<String>, b: Array<String>): Bool {
        if (a.size != b.size) { return false }
        for (i in 0..a.size) {
            if (a[i] != b[i]) { return false }
        }
        true
    }

    func paintFieldsSame(a: Widget, b: Widget): Bool {
        if (a.enabled != b.enabled) { return false }
        match ((a.control, b.control)) {
            case (Some(x), Some(y)) =>
                if (x.isOpen != y.isOpen || x.checked != y.checked || x.value != y.value ||
                    x.valueFloat != y.valueFloat || x.selectedKey != y.selectedKey) {
                    return false
                }
            case _ => ()
        }
        samePaintModifier(a.modifier, b.modifier)
    }

    func layoutSignature(widget: Widget, themeId: Int64): String {
        let spec = modifierLayout(widget.modifier)
        let sb = StringBuilder()
        sb.append(widget.kind.toString())
        sb.append("|")
        sb.append(widget.key)
        sb.append("|")
        sb.append(widget.text)
        sb.append("|")
        sb.append(widget.wrap)
        sb.append("|")
        match (widget.textToken) {
            case Some(t) => sb.append("${t.family},${t.fontSizeFp},${t.weight},${t.letterSpacing},${t.lineHeight},${t.italic}")
            case None => ()
        }
        sb.append("|${widget.gapVp}|${widget.paddingVp}|${widget.columns}|${widget.ratio}|${themeId}|")
        match (spec.paddingVp) { case Some(v) => sb.append("p:${v};"); case None => () }
        match (spec.paddingLeftVp) { case Some(v) => sb.append("pl:${v};"); case None => () }
        match (spec.paddingRightVp) { case Some(v) => sb.append("pr:${v};"); case None => () }
        match (spec.paddingTopVp) { case Some(v) => sb.append("pt:${v};"); case None => () }
        match (spec.paddingBottomVp) { case Some(v) => sb.append("pb:${v};"); case None => () }
        if (spec.marginLeftVp != 0.0 || spec.marginRightVp != 0.0 || spec.marginTopVp != 0.0 ||
            spec.marginBottomVp != 0.0) {
            sb.append("m:${spec.marginLeftVp},${spec.marginRightVp},${spec.marginTopVp},${spec.marginBottomVp};")
        }
        match (spec.widthVp) { case Some(v) => sb.append("w:${v};"); case None => () }
        match (spec.heightVp) { case Some(v) => sb.append("h:${v};"); case None => () }
        match (spec.align) { case Some(a) => sb.append("a:" + a.toString() + ";"); case None => () }
        sb.append("|" + widget.justify.toString() + "|" + widget.alignItems.toString() + "|" + widget.alignment.toString())
        sb.toString()
    }

    func paintSignature(widget: Widget): String {
        let sb = StringBuilder()
        sb.append("${widget.enabled}|")
        for (o in widget.modifier.opsSnapshot()) {
            match (o.kind) {
                case Background => sb.append("b:${o.color};")
                case Border => sb.append("br:${o.vp1}:${o.color};")
                case BorderRadius => sb.append("r:${o.vp1};")
                case Opacity => sb.append("o:${o.vp1};")
                case Glass => sb.append("g;")
                case Id => sb.append("i:${o.text};")
                case _ => ()
            }
        }
        sb.toString()
    }

    func updateExisting(node: Node, widget: Widget, inheritedTheme: Theme, depth: Int64): Unit {
        if (depth > this.limits.maxTreeDepth) {
            throw UiException(LimitExceeded, "控件树深度超过上限：${this.limits.maxTreeDepth}")
        }
        let oldWidget = node.widget
        let oldRes = this.resolvedStyleFor(node)
        let theme = this.effectiveTheme(widget, inheritedTheme)
        let themeChanged = node.theme.id != theme.id
        var layoutChanged = themeChanged
        var paintChanged = themeChanged
        if (!layoutChanged) {
            if (node.kind.toString() != widget.kind.toString()) {
                layoutChanged = true
                paintChanged = true
            } else if (!this.layoutFieldsSame(oldWidget, widget)) {
                layoutChanged = true
                paintChanged = true
            }
        }
        if (!paintChanged) {
            if (!this.paintFieldsSame(oldWidget, widget)) {
                paintChanged = true
            }
        }
        if (!layoutChanged) {
            match ((oldWidget.control, widget.control)) {
                case (Some(a), Some(b)) =>
                    if (a.isOpen != b.isOpen || !this.sameStrArrays(a.expandedKeys, b.expandedKeys) ||
                        !this.sameStrArrays(a.itemKeys, b.itemKeys) ||
                        a.checked != b.checked || a.valueFloat != b.valueFloat) {
                        layoutChanged = true
                        paintChanged = true
                    }
                case _ => ()
            }
        }
        // 回调变化不改变几何/绘制
        node.theme = theme
        node.widget = widget
        node.key = widget.key
        if (widget.kind.toString() == "Animated") {
            this.applyAnimatedTarget(node, oldWidget, widget)
        }
        if (paintChanged) {
            let newRes = this.resolvedStyleRaw(node)
            match (newRes.transition) {
                case Some(spec) => this.startTransition(node, oldRes, newRes, spec)
                case None => ()
            }
            match ((oldWidget.control, widget.control)) {
                case (Some(oc), Some(nc)) =>
                    let kname = widget.kind.toString()
                    if (kname == "Dialog" || kname == "Menu" || kname == "Tooltip") {
                        if (!oc.isOpen && nc.isOpen) {
                            if (kname == "Dialog" && this.modalPrevFocus.isNone()) {
                                this.modalPrevFocus = this.focusedNodeId
                            }
                            if (kname == "Tooltip") {
                                node.tooltipHidden = false
                                node.tooltipRevealAtNs = this.nowNs() + nc.delayMs * 1_000_000
                                node.tooltipRevealed = nc.delayMs <= 0
                            }
                            this.startControlFade(node)
                        } else if (oc.isOpen && !nc.isOpen) {
                            this.clearNodeAnimations(node)
                            if (kname == "Tooltip") {
                                node.tooltipHidden = false
                                node.tooltipRevealed = false
                                node.tooltipRevealAtNs = 0
                            }
                            if (kname == "Dialog") {
                                this.restoreModalFocus()
                            }
                        }
                    } else if (this.controlStateChanged(oc, nc)) {
                        this.startControlFlash(node)
                    }
                case _ => ()
            }
        }
        let oldChildren = node.children
        let cws = this.childWidgetsFor(node, widget)
        let used = Array<Bool>(oldChildren.size, repeat: false)
        let newKids = ArrayList<Node>()
        var structural = false
        for (i in 0..cws.size) {
            let w = cws[i]
            var cand: Option<Node> = None
            var candIdx: Int64 = -1
            if (w.key != "") {
                var j = 0
                while (j < oldChildren.size) {
                    if (!used[j] && oldChildren[j].key == w.key && oldChildren[j].kind.toString() == w.kind.toString()) {
                        cand = Some(oldChildren[j])
                        candIdx = j
                        break
                    }
                    j += 1
                }
            } else if (i < oldChildren.size) {
                if (!used[i] && oldChildren[i].key == "" && oldChildren[i].kind.toString() == w.kind.toString()) {
                    cand = Some(oldChildren[i])
                    candIdx = i
                }
            }
            match (cand) {
                case Some(c) =>
                    used[candIdx] = true
                    this.updateExisting(c, w, theme, depth + 1)
                    newKids.add(c)
                case None =>
                    let nc = this.createNode(w, Some(node), theme, depth + 1)
                    newKids.add(nc)
                    structural = true
            }
        }
        for (j in 0..oldChildren.size) {
            if (!used[j]) {
                this.disposeNode(oldChildren[j])
                structural = true
            }
        }
        node.children = newKids.toArray()
        if (structural) {
            layoutChanged = true
            paintChanged = true
        }
        if (layoutChanged) {
            this.markLayoutDirty(node)
            node.cachedTextRuns = None
        }
        if (layoutChanged || paintChanged) {
            this.incRebuild()
            this.needsPaint = true
            if (paintChanged) {
                node.cachedTextRuns = None
            }
        }
    }

    func disposeNode(node: Node): Unit {
        if (!node.alive) {
            return
        }
        node.alive = false
        if (node.focused) {
            match (node.widget.onBlur) {
                case Some(cb) => cb()
                case None => ()
            }
        }
        if (this.pressedNodeId == Some(node.id)) {
            this.pressedNodeId = None
        }
        for (c in node.children) {
            this.disposeNode(c)
        }
        node.animations.clear()
        node.animOpacity = None
        node.animBackground = None
        node.animBorderColor = None
        node.animRadiusPx = None
        node.animRadiusTl = None
        node.animRadiusTr = None
        node.animRadiusBr = None
        node.animRadiusBl = None
        this.aliveNodes.remove(node.id)
        if (this.diagnosticsEnabled) {
            this.statsObj.nodesDisposed += 1
        }
    }

    func markLayoutDirty(node: Node): Unit {
        node.layoutDirty = true
        node.subtreeLayoutDirty = true
        var p = node.parent
        var looping = true
        while (looping) {
            match (p) {
                case Some(pn) =>
                    pn.subtreeLayoutDirty = true
                    p = pn.parent
                case None => looping = false
            }
        }
        this.needsPaint = true
    }

    // ---------------- style helpers ----------------

    func resolvedStyleRaw(node: Node): ResolvedStyle {
        let flags = InteractionFlags(hovered: node.hovered, pressed: node.pressed, focused: node.focused,
            disabled: !node.widget.enabled)
        let role = match (node.kind) {
            case Text => node.theme.roles.text
            case Button => node.theme.roles.button
            case _ => RoleStyle()
        }
        resolveStyle(role, node.widget.modifier, flags, node.theme, this.env)
    }

    func resolvedStyleFor(node: Node): ResolvedStyle {
        let res = this.resolvedStyleRaw(node)
        // 动画瞬时值最后覆盖（主题→角色→状态→局部→动画）
        match (node.animOpacity) { case Some(v) => res.opacity = v; case None => () }
        match (node.animBackground) {
            case Some(c) =>
                res.background = Some(c)
                res.gradient = None
                res.radialGradient = None
            case None => ()
        }
        match (node.animBorderColor) { case Some(c) => res.borderColor = Some(c); case None => () }
        match (node.animRadiusPx) {
            case Some(v) =>
                res.radiusPx = v
                res.radiusTopLeftPx = v
                res.radiusTopRightPx = v
                res.radiusBottomRightPx = v
                res.radiusBottomLeftPx = v
                res.radiusTopLeftYPx = v
                res.radiusTopRightYPx = v
                res.radiusBottomRightYPx = v
                res.radiusBottomLeftYPx = v
            case None => ()
        }
        match (node.animRadiusTl) {
            case Some(v) => res.radiusTopLeftPx = v; res.radiusTopLeftYPx = v
            case None => ()
        }
        match (node.animRadiusTr) {
            case Some(v) => res.radiusTopRightPx = v; res.radiusTopRightYPx = v
            case None => ()
        }
        match (node.animRadiusBr) {
            case Some(v) => res.radiusBottomRightPx = v; res.radiusBottomRightYPx = v
            case None => ()
        }
        match (node.animRadiusBl) {
            case Some(v) => res.radiusBottomLeftPx = v; res.radiusBottomLeftYPx = v
            case None => ()
        }
        res
    }

    /** 节点绘制矩阵：以节点中心为支点 T(-c) → S → R → T(c+d)。 */
    func nodePaintTransform(ax: Float64, ay: Float64, w: Float64, h: Float64, t: TransformSpec): Transform2D {
        let dpr = this.env.dpr
        let cx = w / 2.0
        let cy = h / 2.0
        let dx = t.translateX * dpr
        let dy = t.translateY * dpr
        let rad = t.rotateDeg * Float64.getPI() / 180.0
        Transform2D.translate(-cx, -cy).then(Transform2D.scale(t.scale, t.scale))
            .then(Transform2D.rotate(rad))
            .then(Transform2D.translate(ax + cx + dx, ay + cy + dy))
    }

    /** 解析四角半径为像素椭圆半径（百分比按 rect 宽高解析）。 */
    func cornerRadiiOf(res: ResolvedStyle, w: Float64, h: Float64): Radii8 {
        if (res.radiusPercent) {
            let tl = res.radiusTopLeftPercent * w / 100.0
            let tr = res.radiusTopRightPercent * w / 100.0
            let br = res.radiusBottomRightPercent * w / 100.0
            let bl = res.radiusBottomLeftPercent * w / 100.0
            return Radii8(tl, res.radiusTopLeftPercent * h / 100.0, tr, res.radiusTopRightPercent * h / 100.0,
                br, res.radiusBottomRightPercent * h / 100.0, bl, res.radiusBottomLeftPercent * h / 100.0)
        }
        Radii8(res.radiusTopLeftPx, res.radiusTopLeftYPx, res.radiusTopRightPx, res.radiusTopRightYPx,
            res.radiusBottomRightPx, res.radiusBottomRightYPx, res.radiusBottomLeftPx, res.radiusBottomLeftYPx)
    }

    func radiiAreZero(r: Radii8): Bool {
        r.isZero()
    }

    func radiiAreUniform(r: Radii8): Bool {
        r.isUniform()
    }

    func pathForRadii(rect: Rect, r: Radii8): Path {
        if (r.isUniform()) {
            roundedRect(rect.x, rect.y, rect.width, rect.height, r.tlX)
        } else {
            roundedRectPathEachEllipse(rect, r.tlX, r.tlY, r.trX, r.trY, r.brX, r.brY, r.blX, r.blY)
        }
    }

    /** 按四角/椭圆半径填充：零圆角 fillRect，统一圆角 fillRoundedRect，否则路径。 */
    func fillShapeWithRadii(canvas: GfxCanvas, rect: Rect, r: Radii8, brush: Brush): Unit {
        if (r.isZero()) {
            canvas.fillRect(rect, brush)
        } else if (r.isUniform()) {
            canvas.fillRoundedRect(rect, r.tlX, brush)
        } else {
            canvas.fillPath(roundedRectPathEachEllipse(rect, r.tlX, r.tlY, r.trX, r.trY, r.brX, r.brY,
                r.blX, r.blY), brush)
        }
    }

    func strokeShapeWithRadii(canvas: GfxCanvas, rect: Rect, r: Radii8, color: Color, width: Float64): Unit {
        let path = if (r.isZero() || r.isUniform()) {
            roundedRect(rect.x, rect.y, rect.width, rect.height, if (r.isZero()) { 0.0 } else { r.tlX })
        } else {
            roundedRectPathEachEllipse(rect, r.tlX, r.tlY, r.trX, r.trY, r.brX, r.brY, r.blX, r.blY)
        }
        canvas.strokePath(path, Brush.solid(color), width: width)
    }

    /** 返回指定路径节点的当前解析样式（测试/调试用，含动画瞬时值）。 */
    public func resolvedStyleOf(path: String): Option<ResolvedStyle> {
        match (this.findByPath(path)) {
            case Some(n) => Some(this.resolvedStyleFor(n))
            case None => None
        }
    }

    /** 每边内边距（px）：左、右、上、下；包含容器自身的 paddingVp。 */
    func padPx(node: Node): (Float64, Float64, Float64, Float64) {
        let spec = modifierLayout(node.widget.modifier)
        let wp = node.widget.paddingVp
        let dpr = this.env.dpr
        let l = (match (spec.paddingLeftVp) { case Some(v) => v; case None => 0.0 } + wp) * dpr
        let r = (match (spec.paddingRightVp) { case Some(v) => v; case None => 0.0 } + wp) * dpr
        let t = (match (spec.paddingTopVp) { case Some(v) => v; case None => 0.0 } + wp) * dpr
        let b = (match (spec.paddingBottomVp) { case Some(v) => v; case None => 0.0 } + wp) * dpr
        (l, r, t, b)
    }

    /** 子控件外边距（px）：左、右、上、下。 */
    func childMarginPx(node: Node): (Float64, Float64, Float64, Float64) {
        let spec = modifierLayout(node.widget.modifier)
        let dpr = this.env.dpr
        (spec.marginLeftVp * dpr, spec.marginRightVp * dpr, spec.marginTopVp * dpr, spec.marginBottomVp * dpr)
    }

    func containerPaddingPx(node: Node): Float64 {
        let (l, r, t, b) = this.padPx(node)
        (l + r + t + b) / 2.0
    }

    func specFixedWidth(spec: ModifierLayout, c: Constraints): Option<Float64> {
        if (c.minWidth == c.maxWidth && c.minWidth > 0.0) {
            return Some(c.minWidth)
        }
        match (spec.widthVp) {
            case Some(v) => Some(c.constrainWidth(v * this.env.dpr))
            case None => None
        }
    }

    func specFixedHeight(spec: ModifierLayout, c: Constraints): Option<Float64> {
        if (c.minHeight == c.maxHeight && c.minHeight > 0.0) {
            return Some(c.minHeight)
        }
        match (spec.heightVp) {
            case Some(v) => Some(c.constrainHeight(v * this.env.dpr))
            case None => None
        }
    }

    // ---------------- Layout ----------------

    func textStyleFor(node: Node, res: ResolvedStyle): TextStyleToken {
        let base = match (node.widget.textToken) {
            case Some(t) => t
            case None =>
                match (res.font) {
                    case Some(f) => f
                    case None => node.theme.typography.body
                }
        }
        if (res.verticalText && !base.vertical) {
            return TextStyleToken(base.family, base.fontSizeFp, weight: base.weight,
                letterSpacing: base.letterSpacing, lineHeight: base.lineHeight, italic: base.italic, vertical: true)
        }
        base
    }

    func measureTextNode(node: Node, c: Constraints, padL: Float64, padR: Float64, padT: Float64,
        padB: Float64, style: TextStyleToken, overflow: TextOverflow): Size2 {
        let spec = modifierLayout(node.widget.modifier)
        let fixedW = this.specFixedWidth(spec, c)
        let maxW = match (fixedW) {
            case Some(fw) => fw
            case None => if (c.maxWidth >= 1e8) { 1e9 } else { c.maxWidth }
        }
        let availW = max(0.0, maxW - padL - padR)
        let maxWOpt: Option<Float64> = if (maxW >= 1e8) { None } else { Some(availW) }
        let raw = node.widget.text
        var m = this.measurer.measure(raw, style, this.env, maxWOpt, node.widget.wrap)
        let ellipsisProbe = if (overflow.toString() == "Ellipsis" && raw != "" && maxW < 1e8) {
            this.measurer.measure(raw, style, this.env, Some(availW), false)
        } else {
            m
        }
        if (overflow.toString() == "Ellipsis" && raw != "" && maxW < 1e8 && ellipsisProbe.truncated) {
            // 单行省略：二分/逐 rune 回退到能容纳前缀 + … 的最长前缀
            var cut = raw.size
            var best = "…"
            while (cut > 0) {
                let cand = raw[0..cut] + "…"
                let cm = this.measurer.measure(cand, style, this.env, Some(availW), false)
                if (!cm.truncated && cm.width <= availW) {
                    best = cand
                    break
                }
                cut = TextEditOps.prevRuneBoundary(raw, cut)
            }
            m = this.measurer.measure(best, style, this.env, Some(availW), false)
        }
        node.textResult = Some(m)
        node.cachedTextRuns = None
        if (m.missingFont) {
            this.addDiagnostic(node.path, DiagnosticKind.MissingFont, "horizontal", 0.0, 0.0, "字体族未登记，文本使用占位高度")
        }
        if (m.truncated) {
            this.addDiagnostic(node.path, DiagnosticKind.TextTruncated, "horizontal", m.width, availW, "文本超出可用宽并已截断")
        }
        var w = m.width + padL + padR
        var h = m.height + padT + padB
        match (spec.widthVp) {
            case Some(v) => w = v * this.env.dpr
            case None => ()
        }
        match (spec.heightVp) {
            case Some(v) => h = v * this.env.dpr
            case None => ()
        }
        w = c.constrainWidth(w)
        h = c.constrainHeight(h)
        Size2(w, h)
    }

    func measureNode(node: Node, c: Constraints): Size2 {
        if (!node.layoutDirty && !node.subtreeLayoutDirty && node.measureValid) {
            match (node.measureConstraints) {
                case Some(mc) =>
                    if (mc.equals(c)) {
                        return node.measureSize
                    }
                case None => ()
            }
        }
        let size = this.computeMeasureNode(node, c)
        node.measureValid = true
        node.measureConstraints = Some(c)
        node.measureSize = size
        size
    }

    func computeMeasureNode(node: Node, c: Constraints): Size2 {
        let spec = modifierLayout(node.widget.modifier)
        match (node.kind) {
            case Text =>
                let res = this.resolvedStyleFor(node)
                let st = this.textStyleFor(node, res)
                this.measureTextNode(node, c, res.paddingLeftPx, res.paddingRightPx, res.paddingTopPx,
                    res.paddingBottomPx, st, res.textOverflow)
            case Button =>
                let res = this.resolvedStyleFor(node)
                let st = this.textStyleFor(node, res)
                this.measureTextNode(node, c, res.paddingLeftPx, res.paddingRightPx, res.paddingTopPx,
                    res.paddingBottomPx, st, res.textOverflow)
            case Row => this.flexInfo(node, c, true).size
            case Column => this.flexInfo(node, c, false).size
            case Stack => this.stackMeasure(node, c)
            case Grid => this.gridMeasure(node, c)
            case Spacer =>
                let w = c.constrainWidth(0.0)
                let h = c.constrainHeight(0.0)
                Size2(w, h)
            case AspectRatio => this.aspectMeasure(node, c)
            case ThemeScope => this.singleChildMeasure(node, c)
            case Listener => this.listenerMeasure(node, c)
            case Canvas => this.canvasMeasure(node, c, spec)
            case Fragment => this.stackMeasure(node, c)
            case Draggable | DropTarget | Animated => this.singleChildMeasure(node, c)
            case TextField | TextArea | Checkbox | Switch | Slider | ProgressBar | Radio | Image | Tabs | Accordion | BladeView | Tree | ScrollView | List | TableView | Dialog | Menu | Tooltip =>
                this.controlMeasure(node, c, node.kind.toString())
        }
    }

    func singleChildMeasure(node: Node, c: Constraints): Size2 {
        let spec = modifierLayout(node.widget.modifier)
        let (pl, pr, pt, pb) = this.padPx(node)
        if (node.children.size > 0) {
            let cc = Constraints(0.0, max(0.0, c.maxWidth - pl - pr), 0.0, max(0.0, c.maxHeight - pt - pb))
            let cs = this.measureNode(node.children[0], cc)
            let spec2 = modifierLayout(node.widget.modifier)
            var w = cs.width + pl + pr
            var h = cs.height + pt + pb
            match (spec2.widthVp) { case Some(v) => w = v * this.env.dpr; case None => () }
            match (spec2.heightVp) { case Some(v) => h = v * this.env.dpr; case None => () }
            return Size2(c.constrainWidth(w), c.constrainHeight(h))
        }
        Size2(c.constrainWidth(0.0), c.constrainHeight(0.0))
    }

    func listenerMeasure(node: Node, c: Constraints): Size2 {
        if (node.children.size == 0) {
            return Size2(c.constrainWidth(0.0), c.constrainHeight(0.0))
        }
        let spec = modifierLayout(node.widget.modifier)
        let (pl, pr, pt, pb) = this.padPx(node)
        let cc = Constraints(0.0, max(0.0, c.maxWidth - pl - pr), 0.0, max(0.0, c.maxHeight - pt - pb))
        let cs = this.measureNode(node.children[0], cc)
        var w = cs.width + pl + pr
        var h = cs.height + pt + pb
        match (spec.widthVp) { case Some(v) => w = v * this.env.dpr; case None => () }
        match (spec.heightVp) { case Some(v) => h = v * this.env.dpr; case None => () }
        Size2(c.constrainWidth(w), c.constrainHeight(h))
    }

    func stackMeasure(node: Node, c: Constraints): Size2 {
        let spec = modifierLayout(node.widget.modifier)
        let (pl, pr, pt, pb) = this.padPx(node)
        let maxW = max(0.0, c.maxWidth - pl - pr)
        let maxH = max(0.0, c.maxHeight - pt - pb)
        var mxW = 0.0
        var mxH = 0.0
        for (child in node.children) {
            let cs = this.measureNode(child, Constraints.loose(maxW, maxH))
            if (cs.width > mxW) { mxW = cs.width }
            if (cs.height > mxH) { mxH = cs.height }
        }
        var w = mxW + pl + pr
        var h = mxH + pt + pb
        match (spec.widthVp) { case Some(v) => w = v * this.env.dpr; case None => () }
        match (spec.heightVp) { case Some(v) => h = v * this.env.dpr; case None => () }
        Size2(c.constrainWidth(w), c.constrainHeight(h))
    }

    func aspectMeasure(node: Node, c: Constraints): Size2 {
        let spec = modifierLayout(node.widget.modifier)
        let (pl, pr, pt, pb) = this.padPx(node)
        let padH = pl + pr
        let padV = pt + pb
        let ratio = node.widget.ratio
        let maxW = max(0.0, c.maxWidth - padH)
        let maxH = max(0.0, c.maxHeight - padV)
        var contentW = 0.0
        var contentH = 0.0
        match (spec.widthVp) {
            case Some(v) =>
                contentW = max(0.0, v * this.env.dpr - padH)
                contentH = contentW / ratio
            case None =>
                if (isFiniteLimit(c.maxWidth)) {
                    contentW = maxW
                    contentH = contentW / ratio
                    if (contentH > maxH) {
                        contentH = maxH
                        contentW = contentH * ratio
                    }
                } else {
                    let cs = this.measureChildIfAny(node, Constraints.loose(maxW, maxH))
                    contentH = max(cs.height, 1.0)
                    contentW = contentH * ratio
                }
        }
        match (spec.heightVp) {
            case Some(v) =>
                let fixedH = max(0.0, v * this.env.dpr - padV)
                contentH = fixedH
                contentW = fixedH * ratio
            case None => ()
        }
        Size2(c.constrainWidth(contentW + padH), c.constrainHeight(contentH + padV))
    }

    func measureChildIfAny(node: Node, cc: Constraints): Size2 {
        if (node.children.size > 0) {
            return this.measureNode(node.children[0], cc)
        }
        Size2(0.0, 0.0)
    }

    func gridMeasure(node: Node, c: Constraints): Size2 {
        let spec = modifierLayout(node.widget.modifier)
        let (pl, pr, pt, pb) = this.padPx(node)
        let padH = pl + pr
        let padV = pt + pb
        let gap = node.widget.gapVp * this.env.dpr
        let cols = node.widget.columns
        let fixedW = this.specFixedWidth(spec, c)
        var outerW = match (fixedW) {
            case Some(fw) => fw
            case None => if (c.maxWidth < 1e8) { c.maxWidth } else { 0.0 }
        }
        if (outerW <= 0.0 && node.children.size > 0) {
            let pref = this.measureNode(node.children[0], Constraints.loose(1e9, c.maxHeight))
            outerW = c.constrainWidth(pref.width * Float64(cols) + gap * Float64(cols - 1) + padH)
        }
        outerW = c.constrainWidth(outerW)
        let contentW = max(0.0, outerW - padH)
        let colW = max(0.0, (contentW - gap * Float64(cols - 1)) / Float64(cols))
        let n = node.children.size
        let rows = if (n == 0) { 0 } else { (n + cols - 1) / cols }
        let rowH = Array<Float64>(rows, repeat: 0.0)
        for (i in 0..n) {
            let r = i / cols
            let cs = this.measureNode(node.children[i], Constraints.loose(colW, 1e9))
            if (cs.height > rowH[r]) { rowH[r] = cs.height }
        }
        var totalH = padV
        for (r in 0..rows) {
            totalH += rowH[r]
            if (r > 0) { totalH += gap }
        }
        let fixedH = this.specFixedHeight(spec, c)
        var outerH = match (fixedH) {
            case Some(fh) => fh
            case None => totalH
        }
        Size2(outerW, c.constrainHeight(outerH))
    }

    func canvasMeasure(node: Node, c: Constraints, spec: ModifierLayout): Size2 {
        var w = match (this.specFixedWidth(spec, c)) {
            case Some(fw) => fw
            case None => if (c.maxWidth < 1e8) { c.maxWidth } else { 0.0 }
        }
        var h = match (this.specFixedHeight(spec, c)) {
            case Some(fh) => fh
            case None => if (c.maxHeight < 1e8) { c.maxHeight } else { 0.0 }
        }
        Size2(c.constrainWidth(w), c.constrainHeight(h))
    }

    func flexInfo(node: Node, c: Constraints, horizontal: Bool): FlexInfo {
        let spec = modifierLayout(node.widget.modifier)
        let (padL, padR, padT, padB) = this.padPx(node)
        let padH = padL + padR
        let padV = padT + padB
        let mainPad = if (horizontal) { padH } else { padV }
        let crossPad = if (horizontal) { padV } else { padH }
        let gap = node.widget.gapVp * this.env.dpr
        let n = node.children.size
        let fixedW = this.specFixedWidth(spec, c)
        let fixedH = this.specFixedHeight(spec, c)
        let pre = Array<Size2>(n, repeat: Size2(0.0, 0.0))
        let mL = Array<Float64>(n, repeat: 0.0)
        let mR = Array<Float64>(n, repeat: 0.0)
        let mT = Array<Float64>(n, repeat: 0.0)
        let mB = Array<Float64>(n, repeat: 0.0)
        let maxAvailW = match (fixedW) { case Some(fw) => max(0.0, fw - padH); case None => max(0.0, c.maxWidth - padH) }
        let maxAvailH = match (fixedH) { case Some(fh) => max(0.0, fh - padV); case None => max(0.0, c.maxHeight - padV) }
        let capW = if (maxAvailW > 1e8) { 1e9 } else { maxAvailW }
        let capH = if (maxAvailH > 1e8) { 1e9 } else { maxAvailH }
        for (i in 0..n) {
            let (cl, cr, ct, cb) = this.childMarginPx(node.children[i])
            mL[i] = cl
            mR[i] = cr
            mT[i] = ct
            mB[i] = cb
            pre[i] = this.measureNode(node.children[i], Constraints.loose(max(0.0, capW - cl - cr),
                max(0.0, capH - ct - cb)))
        }
        var fixedMain = 0.0
        var flexSum = 0
        var maxCross = 0.0
        for (i in 0..n) {
            let f = node.children[i].widget.flex
            let mainMargin = if (horizontal) { mL[i] + mR[i] } else { mT[i] + mB[i] }
            let crossMargin = if (horizontal) { mT[i] + mB[i] } else { mL[i] + mR[i] }
            if (f > 0) {
                flexSum += f
                fixedMain += mainMargin
            } else if (horizontal) {
                fixedMain += pre[i].width + mainMargin
            } else {
                fixedMain += pre[i].height + mainMargin
            }
            let crossSize = if (horizontal) { pre[i].height + crossMargin } else { pre[i].width + crossMargin }
            if (crossSize > maxCross) { maxCross = crossSize }
        }
        let gapsTotal = if (n > 1) { gap * Float64(n - 1) } else { 0.0 }
        var targetMain = 0.0
        let mainMax = if (horizontal) { c.maxWidth } else { c.maxHeight }
        let fixedMainAxis = if (horizontal) { fixedW } else { fixedH }
        match (fixedMainAxis) {
            case Some(fm) => targetMain = fm
            case None =>
                if (flexSum > 0 && mainMax < 1e8) {
                    targetMain = mainMax
                } else {
                    let natural = fixedMain + gapsTotal + mainPad
                    targetMain = if (horizontal) { c.constrainWidth(natural) } else { c.constrainHeight(natural) }
                }
        }
        let contentMain = max(0.0, targetMain - mainPad)
        let remaining = max(0.0, contentMain - fixedMain - gapsTotal)
        if (fixedMain + gapsTotal > contentMain + 1e-6) {
            this.addDiagnostic(node.path, DiagnosticKind.Overflow, if (horizontal) { "horizontal" } else { "vertical" },
                fixedMain + gapsTotal, contentMain, "Flex 子项总尺寸超过可用空间")
        }
        // cross target
        var targetCross = 0.0
        let fixedCrossAxis = if (horizontal) { fixedH } else { fixedW }
        let crossMax = if (horizontal) { c.maxHeight } else { c.maxWidth }
        match (fixedCrossAxis) {
            case Some(fc) => targetCross = fc
            case None =>
                let natural = maxCross + crossPad
                targetCross = if (horizontal) { c.constrainHeight(natural) } else { c.constrainWidth(natural) }
        }
        let contentCross = max(0.0, targetCross - crossPad)
        let childConstraints = Array<Constraints>(n, repeat: Constraints.loose(0.0, 0.0))
        let childX = Array<Float64>(n, repeat: 0.0)
        let childY = Array<Float64>(n, repeat: 0.0)
        let finalMain = Array<Float64>(n, repeat: 0.0)
        for (i in 0..n) {
            let f = node.children[i].widget.flex
            let share = if (f > 0 && flexSum > 0) { remaining * Float64(f) / Float64(flexSum) } else { 0.0 }
            var mainSize = if (horizontal) { pre[i].width } else { pre[i].height }
            if (f > 0) {
                mainSize = share
            }
            if (horizontal) {
                let cwMin = if (f > 0) { share } else { 0.0 }
                let cwMax = if (f > 0) { share } else { capW }
                let ch = contentCross
                if (node.widget.alignItems.toString() == "Stretch") {
                    childConstraints[i] = Constraints(cwMin, cwMax, ch, ch)
                } else {
                    childConstraints[i] = Constraints(cwMin, cwMax, 0.0, capH)
                }
            } else {
                let chMin = if (f > 0) { share } else { 0.0 }
                let chMax = if (f > 0) { share } else { capH }
                let cw = contentCross
                if (node.widget.alignItems.toString() == "Stretch") {
                    childConstraints[i] = Constraints(cw, cw, chMin, chMax)
                } else {
                    childConstraints[i] = Constraints(0.0, capW, chMin, chMax)
                }
            }
            let fs = this.measureNode(node.children[i], childConstraints[i])
            finalMain[i] = if (horizontal) { fs.width } else { fs.height }
        }
        let usedMain = sumArr(finalMain) + gapsTotal
        let leftover = max(0.0, contentMain - usedMain)
        let justify = node.widget.justify.toString()
        var startOffset = 0.0
        var extraGap = 0.0
        if (justify == "Center") {
            startOffset = leftover / 2.0
        } else if (justify == "End") {
            startOffset = leftover
        } else if (justify == "SpaceBetween" && n > 1) {
            extraGap = leftover / Float64(n - 1)
        } else if (justify == "SpaceAround" && n > 0) {
            extraGap = leftover / Float64(n)
            startOffset = extraGap / 2.0
        }
        var cursor = (if (horizontal) { padL } else { padT }) + startOffset
        for (i in 0..n) {
            let fs = this.measureNode(node.children[i], childConstraints[i])
            let align = node.widget.alignItems.toString()
            let rtl = this.env.direction.toString() == "Rtl"
            if (horizontal) {
                childX[i] = cursor + mL[i]
                let fh = fs.height
                if (align == "Center") {
                    childY[i] = padT + mT[i] + (contentCross - fh - mT[i] - mB[i]) / 2.0
                } else if (align == "End") {
                    childY[i] = padT + contentCross - fh - mB[i]
                } else {
                    childY[i] = padT + mT[i]
                }
                if (rtl) {
                    childX[i] = padL + contentMain - (childX[i] - padL) - fs.width
                }
                cursor += finalMain[i] + mL[i] + mR[i] + gap + extraGap
            } else {
                childY[i] = cursor + mT[i]
                let fw = fs.width
                if (align == "Center") {
                    childX[i] = padL + mL[i] + (contentCross - fw - mL[i] - mR[i]) / 2.0
                } else if (align == "End") {
                    childX[i] = padL + contentCross - fw - mR[i]
                } else {
                    childX[i] = padL + mL[i]
                }
                if (rtl) {
                    childX[i] = padL + contentCross - (childX[i] - padL) - fw
                }
                cursor += finalMain[i] + mT[i] + mB[i] + gap + extraGap
            }
        }
        let outW = if (horizontal) { targetMain } else { targetCross }
        let outH = if (horizontal) { targetCross } else { targetMain }
        FlexInfo(Size2(c.constrainWidth(outW), c.constrainHeight(outH)), childConstraints, childX, childY)
    }

    func layoutNode(node: Node, c: Constraints): Size2 {
        if (!node.layoutDirty && !node.subtreeLayoutDirty) {
            match (node.cachedConstraints) {
                case Some(cc) =>
                    if (cc.equals(c)) {
                        return Size2(node.box.width, node.box.height)
                    }
                case None => ()
            }
        }
        this.incLayout()
        let size = this.computeAndArrange(node, c)
        node.box.width = size.width
        node.box.height = size.height
        node.cachedConstraints = Some(c)
        node.layoutDirty = false
        node.subtreeLayoutDirty = false
        node.measureValid = true
        node.measureConstraints = Some(c)
        node.measureSize = size
        size
    }

    func computeAndArrange(node: Node, c: Constraints): Size2 {
        let spec = modifierLayout(node.widget.modifier)
        match (node.kind) {
            case Row =>
                let info = this.flexInfo(node, c, true)
                for (i in 0..node.children.size) {
                    let child = node.children[i]
                    let cs = this.layoutNode(child, info.childConstraints[i])
                    child.box.x = info.childX[i]
                    child.box.y = info.childY[i]
                }
                info.size
            case Column =>
                let info = this.flexInfo(node, c, false)
                for (i in 0..node.children.size) {
                    let child = node.children[i]
                    let cs = this.layoutNode(child, info.childConstraints[i])
                    child.box.x = info.childX[i]
                    child.box.y = info.childY[i]
                }
                info.size
            case Stack => this.arrangeStack(node, c)
            case Grid => this.arrangeGrid(node, c)
            case AspectRatio => this.arrangeAspect(node, c)
            case ThemeScope => this.arrangeSingle(node, c)
            case Listener => this.arrangeListener(node, c)
            case Canvas => this.measureNode(node, c)
            case Spacer => this.measureNode(node, c)
            case Text => this.measureNode(node, c)
            case Button => this.measureNode(node, c)
            case Fragment => this.arrangeStack(node, c)
            case Draggable | DropTarget => this.arrangeListener(node, c)
            case Animated => this.arrangeSingle(node, c)
            case ScrollView => this.arrangeScrollView(node, c)
            case Dialog => this.arrangeDialog(node, c)
            case Tooltip =>
                if (node.widget.child.isSome()) { this.arrangeSingle(node, c) } else { this.measureNode(node, c) }
            case TextField | TextArea | Checkbox | Switch | Slider | ProgressBar | Radio | Image | Tabs | Accordion | BladeView | Tree | List | TableView | Menu =>
                this.measureNode(node, c)
        }
    }

    func arrangeStack(node: Node, c: Constraints): Size2 {
        let size = this.stackMeasure(node, c)
        let (pl, pr, pt, pb) = this.padPx(node)
        let contentW = max(0.0, size.width - pl - pr)
        let contentH = max(0.0, size.height - pt - pb)
        for (child in node.children) {
            let cs = this.layoutNode(child, Constraints.loose(contentW, contentH))
            let align = node.widget.alignment.toString()
            child.box.x = pl + alignOffset(align, true, contentW, cs.width)
            if (this.env.direction.toString() == "Rtl") {
                child.box.x = pl + contentW - (child.box.x - pl) - cs.width
            }
            child.box.y = pt + alignOffset(align, false, contentH, cs.height)
        }
        size
    }

    func arrangeGrid(node: Node, c: Constraints): Size2 {
        let size = this.gridMeasure(node, c)
        let (pl, pr, pt, pb) = this.padPx(node)
        let gap = node.widget.gapVp * this.env.dpr
        let cols = node.widget.columns
        let contentW = max(0.0, size.width - pl - pr)
        let colW = max(0.0, (contentW - gap * Float64(cols - 1)) / Float64(cols))
        let n = node.children.size
        let rows = if (n == 0) { 0 } else { (n + cols - 1) / cols }
        let rowH = Array<Float64>(rows, repeat: 0.0)
        for (i in 0..n) {
            let r = i / cols
            let hs = this.measureNode(node.children[i], Constraints.loose(colW, 1e9))
            if (hs.height > rowH[r]) { rowH[r] = hs.height }
        }
        let availH = max(0.0, size.height - pt - pb)
        var totalRowsH = 0.0
        for (r in 0..rows) { totalRowsH += rowH[r] }
        if (rows > 1) { totalRowsH += gap * Float64(rows - 1) }
        var yCursor = pt
        for (i in 0..n) {
            let r = i / cols
            let col = i % cols
            if (col == 0 && r > 0) { yCursor += gap }
            let child = node.children[i]
            let cc = Constraints(colW, colW, rowH[r], rowH[r])
            this.layoutNode(child, cc)
            child.box.x = pl + Float64(col) * (colW + gap)
            child.box.y = yCursor
            if (col == cols - 1 || i == n - 1) {
                yCursor += rowH[r]
            }
        }
        size
    }

    func arrangeAspect(node: Node, c: Constraints): Size2 {
        let size = this.aspectMeasure(node, c)
        let (pl, pr, pt, pb) = this.padPx(node)
        let contentW = max(0.0, size.width - pl - pr)
        let contentH = max(0.0, size.height - pt - pb)
        if (node.children.size > 0) {
            let child = node.children[0]
            this.layoutNode(child, Constraints(contentW, contentW, contentH, contentH))
            child.box.x = pl
            child.box.y = pt
        }
        size
    }

    func arrangeSingle(node: Node, c: Constraints): Size2 {
        let size = this.singleChildMeasure(node, c)
        let (pl, pr, pt, pb) = this.padPx(node)
        let contentW = max(0.0, size.width - pl - pr)
        let contentH = max(0.0, size.height - pt - pb)
        if (node.children.size > 0) {
            let child = node.children[0]
            this.layoutNode(child, Constraints(0.0, contentW, 0.0, contentH))
            child.box.x = pl
            child.box.y = pt
        }
        size
    }

    func arrangeListener(node: Node, c: Constraints): Size2 {
        let size = this.listenerMeasure(node, c)
        let (pl, pr, pt, pb) = this.padPx(node)
        let contentW = max(0.0, size.width - pl - pr)
        let contentH = max(0.0, size.height - pt - pb)
        if (node.children.size > 0) {
            let child = node.children[0]
            this.layoutNode(child, Constraints(0.0, contentW, 0.0, contentH))
            child.box.x = pl
            child.box.y = pt
        }
        size
    }


    // ---------------- Input controls ----------------

    func controlOf(node: Node): Control {
        match (node.widget.control) {
            case Some(c) => c
            case None => Control()
        }
    }

    func controlMeasure(node: Node, c: Constraints, kind: String): Size2 {
        let spec = modifierLayout(node.widget.modifier)
        let dpr = this.env.dpr
        var w = match (this.specFixedWidth(spec, c)) {
            case Some(fw) => fw
            case None => if (c.maxWidth < 1e8) { c.maxWidth } else { 200.0 * dpr }
        }
        var h = match (this.specFixedHeight(spec, c)) {
            case Some(fh) => fh
            case None => if (kind == "TextArea") {
                Float64(if (node.widget.flex < 1) { 3 } else { node.widget.flex }) * 22.0 * dpr
            } else if (kind == "Checkbox" || kind == "Switch" || kind == "Radio") { 28.0 * dpr
            } else if (kind == "ProgressBar") {
                if (this.controlOf(node).label == "") { 14.0 * dpr } else { 30.0 * dpr }
            } else { 36.0 * dpr }
        }
        if (kind == "Checkbox" || kind == "Switch" || kind == "Radio" || kind == "Slider" || kind == "Tabs" ||
            kind == "ProgressBar") {
            if (spec.widthVp.isNone()) { w = 240.0 * dpr }
        }
        if (kind == "Accordion" || kind == "BladeView") {
            let ctl = this.controlOf(node)
            if (spec.heightVp.isNone()) {
                if (kind == "Accordion") {
                    var ch = 0.0
                    for (i in 0..ctl.itemKeys.size) {
                        ch += 28.0 * dpr
                        if (this.hasKey(ctl.expandedKeys, ctl.itemKeys[i])) { ch += 24.0 * dpr }
                    }
                    h = ch
                } else {
                    h = 180.0 * dpr
                }
            }
        }
        if (kind == "Tree") {
            if (spec.widthVp.isNone()) { w = 260.0 * dpr }
            if (spec.heightVp.isNone()) {
                let ctl = this.controlOf(node)
                let rows = this.treeRows(ctl)
                let cnt = if (rows.size < 1) { 1 } else { rows.size }
                h = Float64(cnt) * 26.0 * dpr
            }
        }
        if (kind == "ScrollView") {
            if (spec.widthVp.isNone()) { w = if (c.maxWidth < 1e8) { c.maxWidth } else { 240.0 * dpr } }
            if (spec.heightVp.isNone()) { h = if (c.maxHeight < 1e8) { c.maxHeight } else { 160.0 * dpr } }
        }
        if (kind == "Dialog" || kind == "Menu") {
            let ctl = this.controlOf(node)
            if (!ctl.isOpen) { return Size2(0.0, 0.0) }
            if (kind == "Dialog") {
                if (spec.widthVp.isNone()) { w = min(320.0 * dpr, if (c.maxWidth < 1e8) { c.maxWidth } else { 320.0 * dpr }) }
                if (spec.heightVp.isNone()) { h = 140.0 * dpr }
            } else {
                if (spec.widthVp.isNone()) { w = 180.0 * dpr }
                if (spec.heightVp.isNone()) { h = Float64(max(1, ctl.itemKeys.size)) * 28.0 * dpr }
            }
            return Size2(c.constrainWidth(w), c.constrainHeight(h))
        }
        if (kind == "Tooltip") {
            let ctl = this.controlOf(node)
            if (node.widget.child.isSome()) {
                let st = node.theme.typography.body
                let maxBubble = min(220.0 * dpr, if (c.maxWidth < 1e8) { max(1.0, c.maxWidth) } else { 220.0 * dpr })
                let m = this.measurer.measure(node.widget.text, st, this.env, Some(maxBubble), true)
                node.tooltipBubbleW = max(40.0 * dpr, min(maxBubble, m.width) + 16.0 * dpr)
                node.tooltipBubbleH = max(24.0 * dpr, m.height + 10.0 * dpr)
                if (node.children.size > 0) {
                    let (pl, pr, pt, pb) = this.padPx(node)
                    let cc = Constraints(0.0, max(0.0, c.maxWidth - pl - pr), 0.0, max(0.0, c.maxHeight - pt - pb))
                    let cs = this.measureNode(node.children[0], cc)
                    return Size2(c.constrainWidth(cs.width + pl + pr), c.constrainHeight(cs.height + pt + pb))
                }
                return Size2(0.0, 0.0)
            }
            if (!ctl.isOpen && !ctl.hoverTrigger) { return Size2(0.0, 0.0) }
            if (spec.widthVp.isNone()) { w = min(220.0 * dpr, if (c.maxWidth < 1e8) { c.maxWidth } else { 220.0 * dpr }) }
            if (spec.heightVp.isNone()) { h = 28.0 * dpr }
            return Size2(c.constrainWidth(w), c.constrainHeight(h))
        }
        if (kind == "List" || kind == "TableView") {
            if (spec.widthVp.isNone()) { w = if (c.maxWidth < 1e8) { c.maxWidth } else { 260.0 * dpr } }
            if (spec.heightVp.isNone()) { h = if (c.maxHeight < 1e8) { c.maxHeight } else { 160.0 * dpr } }
        }
        if (kind == "Image" && spec.widthVp.isNone() && c.maxWidth < 1e8) { w = c.maxWidth }
        if (kind == "Image" && spec.heightVp.isNone()) { h = min(c.maxHeight, w * 0.6) }
        Size2(c.constrainWidth(w), c.constrainHeight(h))
    }

    /** 滚动条：仅当内容超出视口时绘制轨道与滑块。 */
    func paintScrollbar(canvas: GfxCanvas, node: Node, ax: Float64, ay: Float64, rect: Rect): Unit {
        let k = node.kind.toString()
        if (k != "ScrollView" && k != "List" && k != "TableView") { return }
        let dpr = this.env.dpr
        let maxOff = this.maxScrollOffset(node)
        if (maxOff <= 0.5) { return }
        let off = this.scrollOffsetOf(node)
        let colors = node.theme.colors
        let barW = 4.0 * dpr
        let trackX = ax + rect.width - barW - 2.0 * dpr
        let trackY = ay + 2.0 * dpr
        let trackH = max(0.0, rect.height - 4.0 * dpr)
        if (trackH <= 0.0) { return }
        canvas.fillRoundedRect(Rect(trackX, trackY, barW, trackH), barW / 2.0, Brush.solid(colors.border.withAlpha(0.35)))
        let contentH = maxOff + trackH
        let thumbH = max(12.0 * dpr, trackH * (trackH / contentH))
        let span = max(1.0, trackH - thumbH)
        let thumbY = trackY + clamp01(off / maxOff) * span
        canvas.fillRoundedRect(Rect(trackX, thumbY, barW, thumbH), barW / 2.0, Brush.solid(colors.textMuted))
    }

    func paintLabel(canvas: GfxCanvas, node: Node, text: String, tx: Float64, ty: Float64, color: Color,
        maxW!: Option<Float64> = None, wrap!: Bool = false): Unit {
        if (text == "") { return }
        let st = node.theme.typography.body
        let m = this.measurer.measure(text, st, this.env, maxW, wrap)
        match (m.layout) {
            case Some(pl) =>
                let runs = this.runBuilder.build(pl, tx, ty, color)
                for (r in runs) { canvas.drawText(r) }
            case None => ()
        }
    }

    func paintInputControl(canvas: GfxCanvas, node: Node, ax: Float64, ay: Float64, rect: Rect, res: ResolvedStyle): Unit {
        let ctl = this.controlOf(node)
        let dpr = this.env.dpr
        let colors = node.theme.colors
        let fg = match (res.foreground) { case Some(c) => c; case None => colors.text }
        let kind = node.kind.toString()
        if (kind == "TextField" || kind == "TextArea") {
            let bg = match (res.background) { case Some(c) => c; case None => colors.surface }
            let bc = if (node.focused) { colors.primary } else { colors.border }
            let resRadii = this.cornerRadiiOf(res, rect.width, rect.height)
            let useRadii = if (this.radiiAreZero(resRadii)) {
                let d = 6.0 * dpr
                Radii8(d, d, d, d, d, d, d, d)
            } else {
                resRadii
            }
            this.fillShapeWithRadii(canvas, rect, useRadii, Brush.solid(bg))
            this.strokeShapeWithRadii(canvas, rect, useRadii, bc, dpr)
            let raw = ctl.value
            let rawCaret = TextEditOps.clampOffset(raw, node.editCaret)
            let activePreedit = if (node.focused && !ctl.password) { node.editPreedit } else { "" }
            this.ensureInputCaretVisible(node, raw, rawCaret, activePreedit)
            var display = raw
            if (activePreedit != "") {
                let c = rawCaret
                display = raw[0..c] + activePreedit + raw[c..raw.size]
            }
            let shown = if (ctl.password) { this.starsOf(display) } else { display }
            let text = if (shown == "") { ctl.placeholder } else { shown }
            let col = if (shown == "") { colors.textMuted } else { fg }
            let pad = max(8.0 * dpr, res.paddingPx)
            let pw = max(0.0, rect.width - 2.0 * pad)
            let lines = this.buildInputLines(node, text, pw, pad)
            canvas.pushClipRect(rect)
            for (line in lines) {
                this.paintLabel(canvas, node, line.text, ax + line.x, ay + line.y, col, maxW: Some(pw))
            }
            let c = rawCaret
            let preSize = Int64(activePreedit.size)
            if (node.focused && !ctl.readOnly && node.editAnchor >= 0 &&
                node.editAnchor != node.editCaret) {
                let (slo, shi) = TextEditOps.selectionRange(node.editAnchor, node.editCaret)
                let dlo = if (ctl.password) { this.runeIndexAtByte(raw, slo) } else if (preSize > 0 && slo > c) {
                    slo + preSize
                } else { slo }
                let dhi = if (ctl.password) { this.runeIndexAtByte(raw, shi) } else if (preSize > 0 && shi > c) {
                    shi + preSize
                } else { shi }
                for (line in lines) {
                    let lo = if (dlo > line.byteStart) { dlo } else { line.byteStart }
                    let hi = if (dhi < line.byteEnd) { dhi } else { line.byteEnd }
                    if (hi > lo) {
                        let x0 = line.x + line.xAtRelByte(lo - line.byteStart)
                        let x1 = line.x + line.xAtRelByte(hi - line.byteStart)
                        canvas.fillRect(Rect(ax + x0, ay + line.y, max(0.0, x1 - x0), line.height),
                            Brush.solid(colors.primary.withAlpha(0.25)))
                    }
                }
            }
            if (node.focused && !ctl.readOnly) {
                let dispCaret = if (ctl.password) {
                    this.runeIndexAtByte(raw, rawCaret)
                } else {
                    rawCaret + preSize
                }
                var li: Int64 = 0
                for (i in 0..lines.size) {
                    if (dispCaret >= lines[i].byteStart) { li = i }
                }
                let safeLi = if (li < 0) { 0 } else if (li >= lines.size) { lines.size - 1 } else { li }
                let line = lines[safeLi]
                let rel = dispCaret - line.byteStart
                let caretX = line.x + min(pw, line.xAtRelByte(rel))
                canvas.fillRect(Rect(ax + caretX, ay + line.y, dpr, line.height), Brush.solid(fg))
            }
            canvas.popClip()
        } else if (kind == "Checkbox") {
            let box = 18.0 * dpr
            let br = Rect(ax + 4.0 * dpr, ay + (rect.height - box) / 2.0, box, box)
            canvas.fillRoundedRect(br, 3.0 * dpr, Brush.solid(if (ctl.checked) { colors.primary } else { colors.surface }))
            canvas.strokePath(roundedRect(br.x, br.y, br.width, br.height, 3.0 * dpr), Brush.solid(colors.border), width: dpr)
            if (ctl.checked) {
                canvas.strokePath(roundedRect(br.x + 4.0 * dpr, br.y + 5.0 * dpr, 10.0 * dpr, 5.0 * dpr, 2.0 * dpr),
                    Brush.solid(colors.onPrimary), width: 2.0 * dpr)
            }
            this.paintLabel(canvas, node, ctl.label, ax + box + 10.0 * dpr, ay + (rect.height - 18.0 * dpr) / 2.0,
                fg, maxW: Some(max(0.0, rect.width - box - 12.0 * dpr)))
        } else if (kind == "Switch") {
            let trackW = 36.0 * dpr
            let trackH = 20.0 * dpr
            let tr = Rect(ax + 4.0 * dpr, ay + (rect.height - trackH) / 2.0, trackW, trackH)
            canvas.fillRoundedRect(tr, trackH / 2.0, Brush.solid(if (ctl.checked) { colors.primary } else { colors.surfaceAlt }))
            let thumbD = 16.0 * dpr
            let thumbX = if (ctl.checked) { tr.x + trackW - thumbD - 2.0 * dpr } else { tr.x + 2.0 * dpr }
            canvas.fillRoundedRect(Rect(thumbX, tr.y + 2.0 * dpr, thumbD, thumbD), thumbD / 2.0,
                Brush.solid(if (ctl.checked) { colors.onPrimary } else { colors.textMuted }))
            this.paintLabel(canvas, node, ctl.label, ax + trackW + 12.0 * dpr, ay + (rect.height - 18.0 * dpr) / 2.0,
                fg, maxW: Some(max(0.0, rect.width - trackW - 14.0 * dpr)))
        } else if (kind == "Slider") {
            let trackX = ax + 10.0 * dpr
            let trackW = max(1.0, rect.width - 20.0 * dpr)
            let cy = ay + rect.height / 2.0
            canvas.fillRoundedRect(Rect(trackX, cy - 2.0 * dpr, trackW, 4.0 * dpr), 2.0 * dpr,
                Brush.solid(colors.border))
            let span = ctl.maxValue - ctl.minValue
            let t = if (span <= 0.0) { 0.0 } else { clamp01((ctl.valueFloat - ctl.minValue) / span) }
            let activeW = trackW * t
            canvas.fillRoundedRect(Rect(trackX, cy - 2.0 * dpr, activeW, 4.0 * dpr), 2.0 * dpr,
                Brush.solid(colors.primary))
            let thumbD = 14.0 * dpr
            canvas.fillRoundedRect(Rect(trackX + activeW - thumbD / 2.0, cy - thumbD / 2.0, thumbD, thumbD),
                thumbD / 2.0, Brush.solid(colors.primary))
        } else if (kind == "Radio") {
            let box = 18.0 * dpr
            let cx = ax + 4.0 * dpr + box / 2.0
            let cy = ay + rect.height / 2.0
            let outer = Rect(cx - box / 2.0, cy - box / 2.0, box, box)
            canvas.fillRoundedRect(outer, box / 2.0, Brush.solid(colors.surface))
            let ring = if (ctl.checked) { colors.primary } else { colors.border }
            canvas.strokePath(roundedRect(outer.x, outer.y, outer.width, outer.height, box / 2.0),
                Brush.solid(ring), width: (if (ctl.checked) { 2.0 * dpr } else { dpr }))
            if (ctl.checked) {
                let dot = 8.0 * dpr
                canvas.fillRoundedRect(Rect(cx - dot / 2.0, cy - dot / 2.0, dot, dot), dot / 2.0,
                    Brush.solid(colors.primary))
            }
            this.paintLabel(canvas, node, ctl.label, ax + box + 10.0 * dpr, ay + (rect.height - 18.0 * dpr) / 2.0,
                fg, maxW: Some(max(0.0, rect.width - box - 12.0 * dpr)))
        } else if (kind == "ProgressBar") {
            let barH = 8.0 * dpr
            let barX = ax + 1.0 * dpr
            let barY = ay + max(0.0, rect.height - barH)
            let barW = max(0.0, rect.width - 2.0 * dpr)
            if (barW > 0.0) {
                canvas.fillRoundedRect(Rect(barX, barY, barW, barH), barH / 2.0,
                    Brush.solid(colors.surfaceAlt))
                let pct = clamp01(ctl.valueFloat)
                let startT = if (ctl.indeterminate) { 0.32 } else { 0.0 }
                let widthT = if (ctl.indeterminate) { 0.36 } else { pct }
                if (widthT > 0.0) {
                    let fx = barX + barW * startT
                    let fw = min(max(barH, barW * widthT), max(0.0, barX + barW - fx))
                    if (fw > 0.0) {
                        canvas.fillRoundedRect(Rect(fx, barY, fw, barH), barH / 2.0,
                            Brush.solid(colors.primary))
                    }
                }
            }
            if (ctl.label != "") {
                let pctTxt = if (ctl.indeterminate) { "" } else {
                    "  ${Int64(round(clamp01(ctl.valueFloat) * 100.0))}%"
                }
                this.paintLabel(canvas, node, ctl.label + pctTxt, ax + 2.0 * dpr, ay + 1.0 * dpr, fg,
                    maxW: Some(max(0.0, rect.width - 4.0 * dpr)))
            }
        } else if (kind == "List" || kind == "TableView") {
            let rowH = 28.0 * dpr
            let off = this.scrollOffsetOf(node)
            let start = if (rowH <= 0.0) { 0 } else { Int64(floor(off / rowH)) }
            let rowsN = ctl.itemKeys.size
            let visible = Int64(ceil(rect.height / rowH)) + 2
            let cols = if (kind == "TableView") { if (ctl.itemTitles.size > 0) { ctl.itemTitles.size } else { 1 } } else { 1 }
            // header for table
            var bodyTop = ay
            if (kind == "TableView") {
                canvas.fillRect(Rect(ax, ay, rect.width, rowH), Brush.solid(colors.surfaceAlt))
                let cw = rect.width / Float64(cols)
                for (c in 0..ctl.itemTitles.size) {
                    this.paintLabel(canvas, node, ctl.itemTitles[c], ax + Float64(c) * cw + 6.0 * dpr,
                        ay + 4.0 * dpr, fg, maxW: Some(max(0.0, cw - 12.0 * dpr)))
                }
                bodyTop = ay + rowH
            }
            var shown = start
            while (shown < rowsN && shown < start + visible) {
                let y = bodyTop + Float64(shown) * rowH - off + (if (kind == "TableView") { rowH } else { 0.0 })
                if (y + rowH > ay && y < ay + rect.height) {
                    if (ctl.selectedKey == ctl.itemKeys[shown]) {
                        canvas.fillRect(Rect(ax, y, rect.width, rowH), Brush.solid(colors.surfaceAlt))
                    }
                    if (kind == "TableView") {
                        let cw = rect.width / Float64(cols)
                        let row = if (shown < ctl.cells.size) { ctl.cells[shown] } else { Array<String>() }
                        for (c in 0..row.size) {
                            if (c < cols) {
                                this.paintLabel(canvas, node, row[c], ax + Float64(c) * cw + 6.0 * dpr, y + 4.0 * dpr,
                                    fg, maxW: Some(max(0.0, cw - 12.0 * dpr)))
                            }
                        }
                    } else {
                        this.paintLabel(canvas, node, ctl.itemTitles[shown], ax + 8.0 * dpr, y + 4.0 * dpr,
                            fg, maxW: Some(max(0.0, rect.width - 16.0 * dpr)))
                    }
                }
                shown += 1
            }
        } else if (kind == "Dialog") {
            if (ctl.isOpen) {
                let dbg = match (res.background) { case Some(c) => c; case None => colors.surface }
                canvas.fillRoundedRect(rect, 8.0 * dpr, Brush.solid(dbg))
                canvas.strokePath(roundedRect(ax, ay, rect.width, rect.height, 8.0 * dpr), Brush.solid(colors.border), width: dpr)
                this.paintLabel(canvas, node, node.widget.text, ax + 12.0 * dpr, ay + 10.0 * dpr, fg,
                    maxW: Some(max(0.0, rect.width - 24.0 * dpr)))
                // 消息文本按对话框内宽换行，避免长文本溢出对话框
                this.paintLabel(canvas, node, ctl.placeholder, ax + 12.0 * dpr, ay + 38.0 * dpr, colors.textMuted,
                    maxW: Some(max(0.0, rect.width - 24.0 * dpr)), wrap: true)
            }
        } else if (kind == "Menu") {
            if (ctl.isOpen) {
                let rh = 28.0 * dpr
                let mbg = match (res.background) { case Some(c) => c; case None => colors.surface }
                canvas.fillRoundedRect(rect, 6.0 * dpr, Brush.solid(mbg))
                for (i in 0..ctl.itemKeys.size) {
                    if (node.focused && i == node.menuActiveIndex) {
                        canvas.fillRect(Rect(ax + 2.0 * dpr, ay + Float64(i) * rh, rect.width - 4.0 * dpr, rh),
                            Brush.solid(colors.surfaceAlt))
                    }
                    this.paintLabel(canvas, node, ctl.itemTitles[i], ax + 10.0 * dpr, ay + Float64(i) * rh + 5.0 * dpr,
                        fg, maxW: Some(max(0.0, rect.width - 20.0 * dpr)))
                }
            }
        } else if (kind == "Tooltip") {
            ()
        } else if (kind == "Image") {
            match (ctl.image) {
                case Some(bmp) =>
                    let fit = ctl.imageFit
                    if (fit == "fill" || fit == "cover") {
                        canvas.drawImage(bmp, rect, srcRect: Some(Rect(0.0, 0.0, Float64(bmp.width), Float64(bmp.height))))
                    } else {
                        let bw = Float64(bmp.width)
                        let bh = Float64(bmp.height)
                        let scale = if (bw <= 0.0 || bh <= 0.0) { 1.0 } else { min(rect.width / bw, rect.height / bh) }
                        let dw = bw * scale
                        let dh = bh * scale
                        let dx = ax + (rect.width - dw) / 2.0
                        let dy = ay + (rect.height - dh) / 2.0
                        canvas.drawImage(bmp, Rect(dx, dy, dw, dh), srcRect: Some(Rect(0.0, 0.0, bw, bh)))
                    }
                case None =>
                    canvas.fillRect(rect, Brush.solid(colors.surfaceAlt))
                    this.paintLabel(canvas, node, if (ctl.label != "") { ctl.label } else { "image" }, ax + 8.0 * dpr,
                        ay + 8.0 * dpr, colors.textMuted)
            }
        } else if (kind == "Tabs") {
            let n = ctl.itemKeys.size
            let tabH = 30.0 * dpr
            if (n > 0) {
                let tw = rect.width / Float64(n)
                for (i in 0..n) {
                    let tx = ax + Float64(i) * tw
                    let selected = ctl.selectedKey == ctl.itemKeys[i]
                    if (selected) {
                        canvas.fillRect(Rect(tx, ay + tabH - 2.0 * dpr, tw, 2.0 * dpr), Brush.solid(colors.primary))
                    }
                    this.paintLabel(canvas, node, ctl.itemTitles[i], tx + 6.0 * dpr, ay + 6.0 * dpr,
                        if (selected) { fg } else { colors.textMuted }, maxW: Some(max(0.0, tw - 12.0 * dpr)))
                }
                let content = this.itemContent(ctl, ctl.selectedKey)
                this.paintLabel(canvas, node, content, ax + 8.0 * dpr, ay + tabH + 6.0 * dpr, fg,
                    maxW: Some(max(0.0, rect.width - 16.0 * dpr)))
            }
        } else if (kind == "Accordion") {
            var y = ay
            let hh = 28.0 * dpr
            for (i in 0..ctl.itemKeys.size) {
                let k = ctl.itemKeys[i]
                let open = this.hasKey(ctl.expandedKeys, k)
                canvas.fillRect(Rect(ax, y, rect.width, hh), Brush.solid(colors.surfaceAlt))
                this.paintLabel(canvas, node, (if (open) { "- " } else { "+ " }) + ctl.itemTitles[i], ax + 8.0 * dpr,
                    y + 4.0 * dpr, fg, maxW: Some(max(0.0, rect.width - 16.0 * dpr)))
                y += hh
                if (open) {
                    this.paintLabel(canvas, node, ctl.itemContents[i], ax + 16.0 * dpr, y + 2.0 * dpr, colors.textMuted,
                        maxW: Some(max(0.0, rect.width - 24.0 * dpr)))
                    y += 24.0 * dpr
                }
            }
        } else if (kind == "BladeView") {
            let bladeW = 180.0 * dpr
            let gap = 8.0 * dpr
            let n = ctl.itemKeys.size
            var bx = ax
            for (i in 0..n) {
                let k = ctl.itemKeys[i]
                let open = this.hasKey(ctl.expandedKeys, k)
                let br = Rect(bx, ay, bladeW, rect.height)
                canvas.fillRoundedRect(br, 6.0 * dpr, Brush.solid(colors.surface))
                canvas.fillRect(Rect(bx, ay, bladeW, 28.0 * dpr), Brush.solid(if (open) { colors.primary } else { colors.surfaceAlt }))
                this.paintLabel(canvas, node, ctl.itemTitles[i], bx + 8.0 * dpr, ay + 4.0 * dpr,
                    if (open) { colors.onPrimary } else { fg }, maxW: Some(max(0.0, bladeW - 16.0 * dpr)))
                if (open) {
                    this.paintLabel(canvas, node, ctl.itemContents[i], bx + 8.0 * dpr, ay + 36.0 * dpr, fg,
                        maxW: Some(max(0.0, bladeW - 16.0 * dpr)))
                }
                bx += bladeW + gap
            }
        } else if (kind == "Tree") {
            let rows = this.treeRows(ctl)
            let rh = 26.0 * dpr
            var y = ay
            for (row in rows) {
                let selected = ctl.selectedKey == row.key
                if (selected) {
                    canvas.fillRect(Rect(ax, y, rect.width, rh), Brush.solid(colors.surfaceAlt))
                }
                let indent = Float64(row.depth) * 16.0 * dpr
                let hasKids = this.treeHasChildren(ctl, row.key)
                // 有子节点：展开显示「-」、折叠显示「+」；叶子节点留空对齐
                let mark = if (hasKids) { if (this.hasKey(ctl.expandedKeys, row.key)) { "- " } else { "+ " } } else { "  " }
                this.paintLabel(canvas, node, mark + row.title, ax + 6.0 * dpr + indent, y + 4.0 * dpr, fg,
                    maxW: Some(max(0.0, rect.width - 12.0 * dpr - indent)))
                y += rh
            }
        }
    }

    func treeHasChildren(ctl: Control, key: String): Bool {
        for (p in ctl.itemParents) { if (p == key) { return true } }
        false
    }

    func collectTreeRows(ctl: Control, parent: String, depth: Int64, out: ArrayList<VisibleTreeRow>): Unit {
        for (i in 0..ctl.itemKeys.size) {
            let pk = if (i < ctl.itemParents.size) { ctl.itemParents[i] } else { "" }
            if (pk == parent) {
                out.add(VisibleTreeRow(ctl.itemKeys[i], ctl.itemTitles[i], depth))
                if (this.hasKey(ctl.expandedKeys, ctl.itemKeys[i])) {
                    this.collectTreeRows(ctl, ctl.itemKeys[i], depth + 1, out)
                }
            }
        }
    }

    func treeRows(ctl: Control): Array<VisibleTreeRow> {
        let out = ArrayList<VisibleTreeRow>()
        this.collectTreeRows(ctl, "", 0, out)
        out.toArray()
    }

    func hasKey(keys: Array<String>, key: String): Bool {
        for (k in keys) { if (k == key) { return true } }
        false
    }

    func itemContent(ctl: Control, key: String): String {
        for (i in 0..ctl.itemKeys.size) {
            if (ctl.itemKeys[i] == key && i < ctl.itemContents.size) { return ctl.itemContents[i] }
        }
        ""
    }

    func buildOpenKeys(existing: Array<String>, clicked: String, threshold: Int64): Array<String> {
        let out = ArrayList<String>()
        var opened = false
        for (k in existing) {
            if (k == clicked) { opened = true }
            else { out.add(k) }
        }
        if (!opened) { out.add(clicked) }
        if (threshold > 0 && out.size > threshold) {
            let drop = out.size - threshold
            let kept = ArrayList<String>()
            for (i in drop..out.size) { kept.add(out[i]) }
            return kept.toArray()
        }
        return out.toArray()
    }

    func controlSetFloat(node: Node, ctl: Control, raw: Float64): Unit {
        var v = raw
        if (v < ctl.minValue) { v = ctl.minValue }
        if (v > ctl.maxValue) { v = ctl.maxValue }
        if (ctl.step > 0.0) {
            let steps = round((v - ctl.minValue) / ctl.step)
            v = ctl.minValue + steps * ctl.step
            if (v > ctl.maxValue) { v = ctl.maxValue }
        }
        match (ctl.onChangeFloat) {
            case Some(cb) => cb(v)
            case None => ()
        }
    }

    func dispatchControlPointer(ev: PointerEvent, root: Node, px: Float64, py: Float64): Unit {
        let hitOpt = this.hitTestNode(root, 0.0, 0.0, px, py)
        match (ev.kind) {
            case Move =>
                match (this.textDragNodeId) {
                    case Some(tid) =>
                        match (this.aliveNodes.get(tid)) {
                            case Some(tn) =>
                                let k = tn.kind.toString()
                                if (k == "TextField" || k == "TextArea") {
                                    let ctl = this.controlOf(tn)
                                    let idx = this.textIndexAt(tn, ctl.value, px, py)
                                    tn.editCaret = idx
                                    this.needsPaint = true
                                    this.notifyImeCursor(tn)
                                }
                                return
                            case None => ()
                        }
                    case None => ()
                }
                match (hitOpt) {
                    case Some(hit) =>
                        if (hit.kind.toString() == "Slider" && hit.sliderDragging) {
                            let ctl = this.controlOf(hit)
                            let bx = this.absBoxFull(hit)
                            let t = clamp01((px - (bx.x + 10.0 * this.env.dpr)) / max(1.0, bx.width - 20.0 * this.env.dpr))
                            this.controlSetFloat(hit, ctl, ctl.minValue + t * (ctl.maxValue - ctl.minValue))
                            this.needsPaint = true
                        }
                    case None => ()
                }
            case Down =>
                match (hitOpt) {
                    case Some(hit) =>
                        let k = hit.kind.toString()
                        if (k == "TextField" || k == "TextArea" || k == "Checkbox" || k == "Switch" ||
                            k == "Radio" || k == "Slider" || k == "Tabs" || k == "Accordion" || k == "BladeView") {
                            if (hit.widget.enabled) { this.setFocusNode(Some(hit.id)) }
                        }
                        if ((k == "TextField" || k == "TextArea") && hit.widget.enabled) {
                            let ctl = this.controlOf(hit)
                            let idx = this.textIndexAt(hit, ctl.value, px, py)
                            hit.editInitialized = true
                            hit.editCaret = idx
                            hit.editAnchor = idx
                            hit.editPreedit = ""
                            this.textDragNodeId = Some(hit.id)
                            this.needsPaint = true
                            this.notifyImeCursor(hit)
                        }
                        if (k == "Slider" && hit.widget.enabled) {
                            hit.sliderDragging = true
                            this.controlSetFloat(hit, this.controlOf(hit), this.controlOf(hit).minValue +
                                clamp01((px - (this.absBoxFull(hit).x + 10.0 * this.env.dpr)) /
                                max(1.0, this.absBoxFull(hit).width - 20.0 * this.env.dpr)) *
                                (this.controlOf(hit).maxValue - this.controlOf(hit).minValue))
                        }
                    case None => ()
                }
            case Up =>
                match (hitOpt) {
                    case Some(hit) =>
                        let k = hit.kind.toString()
                        let ctl = this.controlOf(hit)
                        if (hit.widget.enabled) {
                            if (k == "Checkbox" || k == "Switch") {
                                match (ctl.onChangeBool) {
                                    case Some(cb) => cb(!ctl.checked)
                                    case None => ()
                                }
                            } else if (k == "Radio") {
                                if (!ctl.checked) {
                                    match (ctl.onChangeBool) {
                                        case Some(cb) => cb(true)
                                        case None => ()
                                    }
                                }
                            } else if (k == "Tabs" && ctl.itemKeys.size > 0) {
                                let b = this.absBoxFull(hit)
                                let idx = Int64((px - b.x) / max(1.0, b.width / Float64(ctl.itemKeys.size)))
                                let safe = if (idx < 0) { 0 } else if (idx >= ctl.itemKeys.size) { ctl.itemKeys.size - 1 } else { idx }
                                match (ctl.onSelectString) {
                                    case Some(cb) => cb(ctl.itemKeys[safe])
                                    case None => ()
                                }
                            } else if (k == "Accordion") {
                                let b = this.absBoxFull(hit)
                                var y = b.y
                                let hh = 28.0 * this.env.dpr
                                for (i in 0..ctl.itemKeys.size) {
                                    if (py >= y && py < y + hh) {
                                        match (ctl.onToggleString) {
                                            case Some(cb) => cb(ctl.itemKeys[i])
                                            case None => ()
                                        }
                                        break
                                    }
                                    y += hh
                                    if (this.hasKey(ctl.expandedKeys, ctl.itemKeys[i])) { y += 24.0 * this.env.dpr }
                                }
                            } else if (k == "Tree") {
                                let b = this.absBoxFull(hit)
                                let rows = this.treeRows(ctl)
                                let rh = 26.0 * this.env.dpr
                                let idx = Int64((py - b.y) / max(1.0, rh))
                                if (idx >= 0 && idx < rows.size) {
                                    let row = rows[idx]
                                    let indent = Float64(row.depth) * 16.0 * this.env.dpr
                                    if (px - b.x <= 6.0 * this.env.dpr + indent + 14.0 * this.env.dpr &&
                                        this.treeHasChildren(ctl, row.key)) {
                                        match (ctl.onToggleString) { case Some(cb) => cb(row.key); case None => () }
                                    } else {
                                        match (ctl.onSelectString) { case Some(cb) => cb(row.key); case None => () }
                                    }
                                }
                            } else if (k == "Dialog") {
                                match (ctl.onDismiss) { case Some(cb) => cb(); case None => () }
                            } else if (k == "Menu") {
                                let b = this.overlayRectOf(hit)
                                let idx = Int64((py - b.y) / max(1.0, 28.0 * this.env.dpr))
                                if (idx >= 0 && idx < ctl.itemKeys.size) {
                                    match (ctl.onSelectString) { case Some(cb) => cb(ctl.itemKeys[idx]); case None => () }
                                }
                                match (ctl.onDismiss) { case Some(cb) => cb(); case None => () }
                            } else if (k == "List" || k == "TableView") {
                                let b = this.absBoxFull(hit)
                                let rowH = 28.0 * this.env.dpr
                                let off = this.scrollOffsetOf(hit)
                                let top = if (k == "TableView") { rowH } else { 0.0 }
                                let idx = Int64(floor((py - b.y - top + off) / max(1.0, rowH)))
                                if (idx >= 0 && idx < ctl.itemKeys.size) {
                                    match (ctl.onSelectString) { case Some(cb) => cb(ctl.itemKeys[idx]); case None => () }
                                }
                            } else if (k == "BladeView") {
                                let b = this.absBoxFull(hit)
                                let bladeW = 180.0 * this.env.dpr + 8.0 * this.env.dpr
                                let idx = Int64((px - b.x) / max(1.0, bladeW))
                                if (idx >= 0 && idx < ctl.itemKeys.size && py >= b.y && py < b.y + 28.0 * this.env.dpr) {
                                    let next = this.buildOpenKeys(ctl.expandedKeys, ctl.itemKeys[idx],
                                        ctl.autoCollapseCountThreshold)
                                    match (ctl.onChangeKeys) {
                                        case Some(cb) => cb(next)
                                        case None => ()
                                    }
                                }
                            }
                        }
                        if (k == "Slider") { hit.sliderDragging = false }
                    case None => ()
                }
                this.textDragNodeId = None
            case _ => ()
        }
    }

    func handleControlKey(node: Node, ev: KeyEvent): Bool {
        if (!node.widget.enabled) { return false }
        let ctl = this.controlOf(node)
        let kind = node.kind.toString()
        let down = ev.kind.toString() == "Down"
        if (!down) { return false }
        if (kind == "Checkbox" || kind == "Switch") {
            if (ev.key == " " || ev.key == "Enter") {
                match (ctl.onChangeBool) {
                    case Some(cb) => cb(!ctl.checked)
                    case None => ()
                }
                return true
            }
            return false
        }
        if (kind == "Radio") {
            if (ev.key == " " || ev.key == "Enter") {
                if (!ctl.checked) {
                    match (ctl.onChangeBool) {
                        case Some(cb) => cb(true)
                        case None => ()
                    }
                }
                return true
            }
            return false
        }
        if (kind == "Slider") {
            let span = ctl.maxValue - ctl.minValue
            let inc = if (ctl.step > 0.0) { ctl.step } else { span / 10.0 }
            if (ev.key == "ArrowLeft" || ev.key == "ArrowDown") { this.controlSetFloat(node, ctl, ctl.valueFloat - inc); return true }
            if (ev.key == "ArrowRight" || ev.key == "ArrowUp") { this.controlSetFloat(node, ctl, ctl.valueFloat + inc); return true }
            if (ev.key == "Home") { this.controlSetFloat(node, ctl, ctl.minValue); return true }
            if (ev.key == "End") { this.controlSetFloat(node, ctl, ctl.maxValue); return true }
            return false
        }
        if (kind == "Tabs" && ctl.itemKeys.size > 0) {
            var idx = 0
            for (i in 0..ctl.itemKeys.size) { if (ctl.itemKeys[i] == ctl.selectedKey) { idx = i } }
            if (ev.key == "ArrowLeft" && idx > 0) {
                match (ctl.onSelectString) { case Some(cb) => cb(ctl.itemKeys[idx - 1]); case None => () }
                return true
            }
            if (ev.key == "ArrowRight" && idx + 1 < ctl.itemKeys.size) {
                match (ctl.onSelectString) { case Some(cb) => cb(ctl.itemKeys[idx + 1]); case None => () }
                return true
            }
            return false
        }
        if (kind == "Tree") {
            let rows = this.treeRows(ctl)
            var idx = -1
            for (i in 0..rows.size) { if (rows[i].key == ctl.selectedKey) { idx = i } }
            if (ev.key == "ArrowDown" && idx + 1 < rows.size) {
                match (ctl.onSelectString) { case Some(cb) => cb(rows[idx + 1].key); case None => () }
                return true
            }
            if (ev.key == "ArrowUp" && idx > 0) {
                match (ctl.onSelectString) { case Some(cb) => cb(rows[idx - 1].key); case None => () }
                return true
            }
            if (idx >= 0 && (ev.key == "ArrowRight" || ev.key == "ArrowLeft")) {
                if (this.treeHasChildren(ctl, rows[idx].key)) {
                    let open = this.hasKey(ctl.expandedKeys, rows[idx].key)
                    if ((ev.key == "ArrowRight" && !open) || (ev.key == "ArrowLeft" && open)) {
                        match (ctl.onToggleString) { case Some(cb) => cb(rows[idx].key); case None => () }
                    }
                }
                return true
            }
            return false
        }
        if (kind == "Menu") {
            let n = ctl.itemKeys.size
            if (ev.key == "ArrowDown" || ev.key == "ArrowUp") {
                if (n > 0) {
                    let cur = node.menuActiveIndex
                    let next = if (ev.key == "ArrowDown") { (cur + 1) % n } else { (cur - 1 + n) % n }
                    node.menuActiveIndex = next
                    this.needsPaint = true
                }
                return true
            }
            if (ev.key == "Enter") {
                if (n > 0 && node.menuActiveIndex >= 0 && node.menuActiveIndex < n) {
                    match (ctl.onSelectString) { case Some(cb) => cb(ctl.itemKeys[node.menuActiveIndex]); case None => () }
                }
                match (ctl.onDismiss) { case Some(cb) => cb(); case None => () }
                return true
            }
            if (ev.key == "Escape") {
                match (ctl.onDismiss) { case Some(cb) => cb(); case None => () }
                return true
            }
            return false
        }
        if (kind == "Dialog") {
            if (ev.key == "Escape") {
                match (ctl.onDismiss) { case Some(cb) => cb(); case None => () }
                return true
            }
            return false
        }
        if (kind == "List" || kind == "TableView") {
            let keys = ctl.itemKeys
            if (keys.size == 0) { return false }
            var idx = 0
            for (i in 0..keys.size) { if (keys[i] == ctl.selectedKey) { idx = i } }
            let rowH = 28.0 * this.env.dpr
            if (ev.key == "ArrowDown" || ev.key == "PageDown") {
                idx = if (ev.key == "PageDown") { min(keys.size - 1, idx + Int64(5)) } else { min(keys.size - 1, idx + 1) }
                match (ctl.onSelectString) { case Some(cb) => cb(keys[idx]); case None => () }
                match (ctl.scrollController) {
                    case Some(sc) => sc.scrollTo(min(max(0.0, Float64(keys.size) * rowH - node.box.height), sc.offset() + (if (ev.key == "PageDown") { 5.0 } else { 1.0 }) * rowH))
                    case None => ()
                }
                node.layoutDirty = true
                return true
            }
            if (ev.key == "ArrowUp" || ev.key == "PageUp") {
                idx = if (ev.key == "PageUp") { max(0, idx - Int64(5)) } else { max(0, idx - 1) }
                match (ctl.onSelectString) { case Some(cb) => cb(keys[idx]); case None => () }
                return true
            }
            return false
        }
        if (kind == "ScrollView") {
            let step = 80.0 * this.env.dpr
            if (ev.key == "PageDown" || ev.key == "ArrowDown") {
                this.scrollBy(node, step)
                return true
            }
            if (ev.key == "PageUp" || ev.key == "ArrowUp") {
                this.scrollBy(node, -step)
                return true
            }
            if (ev.key == "Home") { this.scrollBy(node, -1e9); return true }
            if (ev.key == "End") { this.scrollBy(node, 1e9); return true }
            return false
        }
        // TextField / TextArea
        if (!node.editInitialized) {
            node.editInitialized = true
            node.editCaret = ctl.value.size
            node.editAnchor = -1
        }
        let text = ctl.value
        var caret = TextEditOps.clampOffset(text, node.editCaret)
        var anchor = if (node.editAnchor < 0) { caret } else { TextEditOps.clampOffset(text, node.editAnchor) }
        let cmd = ev.ctrl || ev.meta
        if (cmd) {
            if (ev.key == "a" || ev.key == "A") {
                node.editAnchor = 0
                node.editCaret = text.size
                this.notifyImeCursor(node)
                return true
            }
            if (ev.key == "c" || ev.key == "C") {
                this.copySelection(node, ctl, text, anchor, caret, false)
                return true
            }
            if (!ctl.readOnly && (ev.key == "x" || ev.key == "X")) {
                this.copySelection(node, ctl, text, anchor, caret, true)
                return true
            }
            if (!ctl.readOnly && (ev.key == "v" || ev.key == "V")) {
                this.pasteClipboard(node, ctl, text, anchor, caret)
                return true
            }
            return false
        }
        if (ev.shift && (ev.key == "ArrowLeft" || ev.key == "ArrowRight" || ev.key == "Home" ||
            ev.key == "End" || (kind == "TextArea" && (ev.key == "ArrowUp" || ev.key == "ArrowDown")))) {
            var next = caret
            if (ev.key == "ArrowLeft") {
                next = TextEditOps.prevRuneBoundary(text, caret)
            } else if (ev.key == "ArrowRight") {
                next = TextEditOps.nextRuneBoundary(text, caret)
            } else if (ev.key == "Home") {
                next = this.textLineAt(text, caret)[1]
            } else if (ev.key == "End") {
                next = this.textLineAt(text, caret)[2]
            } else if (ev.key == "ArrowUp") {
                next = this.moveCaretVertical(node, text, caret, -1)
            } else if (ev.key == "ArrowDown") {
                next = this.moveCaretVertical(node, text, caret, 1)
            } else {
                next = text.size
            }
            node.editAnchor = anchor
            node.editCaret = next
            this.notifyImeCursor(node)
            return true
        }
        if (ctl.readOnly) {
            if (ev.key == "ArrowLeft") {
                node.editCaret = TextEditOps.prevRuneBoundary(text, caret)
                node.editAnchor = -1
                this.notifyImeCursor(node)
                return true
            }
            if (ev.key == "ArrowRight") {
                node.editCaret = TextEditOps.nextRuneBoundary(text, caret)
                node.editAnchor = -1
                this.notifyImeCursor(node)
                return true
            }
            if (ev.key == "Home") { node.editCaret = 0; node.editAnchor = -1; this.notifyImeCursor(node); return true }
            if (ev.key == "End") { node.editCaret = text.size; node.editAnchor = -1; this.notifyImeCursor(node); return true }
            return false
        }
        let (lo, hi) = TextEditOps.selectionRange(anchor, caret)
        var nextText = text
        var changed = false
        var nextCaret = caret
        if (ev.key == "Backspace") {
            if (lo < hi) {
                let r = TextEditOps.replaceRange(text, lo, hi, "")
                nextText = r[0]; nextCaret = r[1]; changed = true
            } else {
                let r = TextEditOps.deleteBackward(text, caret)
                nextText = r[0]; nextCaret = r[1]; changed = true
            }
        } else if (ev.key == "Delete") {
            if (lo < hi) {
                let r = TextEditOps.replaceRange(text, lo, hi, "")
                nextText = r[0]; nextCaret = r[1]; changed = true
            } else {
                let r = TextEditOps.deleteForward(text, caret)
                nextText = r[0]; nextCaret = r[1]; changed = true
            }
        } else if (kind == "TextArea" && (ev.key == "ArrowUp" || ev.key == "ArrowDown")) {
            nextCaret = this.moveCaretVertical(node, text, caret, if (ev.key == "ArrowUp") { -1 } else { 1 })
            node.editAnchor = -1
        } else if (ev.key == "ArrowLeft") {
            nextCaret = this.prevLineBoundary(text, caret, kind)
            node.editAnchor = -1
        } else if (ev.key == "ArrowRight") {
            nextCaret = TextEditOps.nextRuneBoundary(text, caret)
            node.editAnchor = -1
        } else if (ev.key == "Home") {
            nextCaret = if (kind == "TextArea") { this.textLineAt(text, caret)[1] } else { 0 }
            node.editAnchor = -1
        } else if (ev.key == "End") {
            nextCaret = if (kind == "TextArea") { this.textLineAt(text, caret)[2] } else { text.size }
            node.editAnchor = -1
        } else if (ev.key == "Enter") {
            if (kind == "TextArea") {
                let ins = "\n"
                if (ctl.maxLength < 0 || text.size - (hi - lo) + ins.size <= ctl.maxLength) {
                    let r = TextEditOps.replaceRange(text, lo, hi, ins)
                    nextText = r[0]; nextCaret = r[1]; changed = true
                }
            } else {
                match (ctl.onSubmit) {
                    case Some(cb) => cb(text)
                    case None => ()
                }
                node.editCaret = caret
                return true
            }
        } else if (ev.key == "Tab") {
            return false
        } else {
            var ins = ev.text
            if (ins == "") {
                if (ev.key == "Space" || ev.key == " ") { ins = " " } else if (ev.key.size == 1) { ins = ev.key } else { ins = "" }
            }
            if (ins != "") {
                if (ctl.maxLength >= 0 && text.size - (hi - lo) + ins.size > ctl.maxLength) {
                    return true
                }
                let r = TextEditOps.replaceRange(text, lo, hi, ins)
                nextText = r[0]; nextCaret = r[1]; changed = true
            }
        }
        if (changed) {
            this.applyTextEdit(node, ctl, nextText, nextCaret)
        } else {
            node.editCaret = nextCaret
            if (lo != hi) { node.editAnchor = -1 }
        }
        this.notifyImeCursor(node)
        true
    }

    func prevLineBoundary(text: String, caret: Int64, kind: String): Int64 {
        TextEditOps.prevRuneBoundary(text, caret)
    }

    func editableKind(node: Node): Bool {
        let k = node.kind.toString()
        k == "TextField" || k == "TextArea"
    }

    func applyTextEdit(node: Node, ctl: Control, nextText: String, newCaret: Int64): Unit {
        node.editCaret = newCaret
        node.editAnchor = -1
        node.editPreedit = ""
        match (ctl.onChangeText) {
            case Some(cb) => cb(nextText)
            case None => ()
        }
        this.needsPaint = true
    }

    func imeCursorRect(node: Node): Rect {
        let ctl = this.controlOf(node)
        this.inputCaretRectForNode(node, ctl, true)
    }

    func notifyImeCursor(node: Node): Unit {
        match (this.ime) {
            case Some(svc) =>
                if (node.focused && this.editableKind(node)) {
                    svc.updateImeCursor(this.imeCursorRect(node))
                }
            case None => ()
        }
    }

    func copySelection(node: Node, ctl: Control, text: String, anchor: Int64, caret: Int64, cut: Bool): Unit {
        let (lo, hi) = TextEditOps.selectionRange(anchor, caret)
        if (lo >= hi) { return }
        let selected = text[lo..hi]
        let bytes = TextCodec.encodeText(selected, charset: ctl.charset)
        match (this.clipboard) {
            case Some(cb) =>
                if (this.diagnosticsEnabled) { this.statsObj.clipboardOps += 1 }
                if (!cb.writeBytes(bytes)) {
                    if (this.diagnosticsEnabled) { this.statsObj.clipboardUnavailable += 1 }
                    this.addDiagnostic(node.path, DiagnosticKind.MissingToken, "clipboard", 0.0, 0.0,
                        "剪贴板写入失败")
                }
            case None =>
                if (this.diagnosticsEnabled) { this.statsObj.clipboardUnavailable += 1 }
                this.addDiagnostic(node.path, DiagnosticKind.MissingToken, "clipboard", 0.0, 0.0,
                    "平台未提供剪贴板服务")
        }
        if (cut) {
            let r = TextEditOps.replaceRange(text, lo, hi, "")
            this.applyTextEdit(node, ctl, r[0], r[1])
        }
    }

    func pasteClipboard(node: Node, ctl: Control, text: String, anchor: Int64, caret: Int64): Unit {
        let (lo, hi) = TextEditOps.selectionRange(anchor, caret)
        match (this.clipboard) {
            case Some(cb) =>
                if (this.diagnosticsEnabled) { this.statsObj.clipboardOps += 1 }
                match (cb.readBytes()) {
                    case Some(bytes) =>
                        var decoded = ""
                        var ok = true
                        try {
                            decoded = TextCodec.decodeText(bytes, charset: ctl.charset)
                        } catch (e: Exception) {
                            ok = false
                        }
                        if (!ok) {
                            this.addDiagnostic(node.path, DiagnosticKind.MissingToken, "clipboard", 0.0, 0.0,
                                "剪贴板内容无法按控件字符集解码")
                            return
                        }
                        if (decoded == "") { return }
                        if (ctl.maxLength >= 0 && text.size - (hi - lo) + decoded.size > ctl.maxLength) {
                            return
                        }
                        let r = TextEditOps.replaceRange(text, lo, hi, decoded)
                        this.applyTextEdit(node, ctl, r[0], r[1])
                    case None => ()
                }
            case None =>
                if (this.diagnosticsEnabled) { this.statsObj.clipboardUnavailable += 1 }
                this.addDiagnostic(node.path, DiagnosticKind.MissingToken, "clipboard", 0.0, 0.0,
                    "平台未提供剪贴板服务")
        }
    }

    func handleIme(ev: ImeEvent): Unit {
        if (this.diagnosticsEnabled) { this.statsObj.imeEvents += 1 }
        match (this.focusedNodeId) {
            case Some(fid) =>
                match (this.aliveNodes.get(fid)) {
                    case Some(node) =>
                        if (!this.editableKind(node)) { return }
                        let ctl = this.controlOf(node)
                        if (ctl.readOnly) { return }
                        let kindName = ev.kind.toString()
                        if (kindName == "Preedit") {
                            node.editPreedit = ev.text
                            this.needsPaint = true
                        } else if (kindName == "Commit") {
                            let text = ctl.value
                            let caret = TextEditOps.clampOffset(text, node.editCaret)
                            let anchor = if (node.editAnchor < 0) { caret } else { TextEditOps.clampOffset(text, node.editAnchor) }
                            let (lo, hi) = TextEditOps.selectionRange(anchor, caret)
                            if (ctl.maxLength >= 0 && text.size - (hi - lo) + ev.text.size > ctl.maxLength) {
                                node.editPreedit = ""
                                this.needsPaint = true
                                return
                            }
                            let r = TextEditOps.replaceRange(text, lo, hi, ev.text)
                            node.editPreedit = ""
                            this.applyTextEdit(node, ctl, r[0], r[1])
                        } else {
                            node.editPreedit = ""
                            this.needsPaint = true
                        }
                    case None => ()
                }
            case None => ()
        }
    }

    func dragNodeInPath(node: Node, kind: String): Option<Node> {
        var cur: Option<Node> = Some(node)
        while (true) {
            match (cur) {
                case Some(n) =>
                    if (n.kind.toString() == kind && n.widget.enabled) { return Some(n) }
                    cur = n.parent
                case None => return None
            }
        }
        return None
    }

    func hasOpenModal(node: Node): Bool {
        if (node.kind.toString() == "Dialog" && this.controlOf(node).isOpen) { return true }
        for (c in node.children) { if (this.hasOpenModal(c)) { return true } }
        false
    }

    func paintDragPreview(canvas: GfxCanvas, root: Node): Unit {
        match (this.draggingId) {
            case Some(cid) =>
                match (this.aliveNodes.get(cid)) {
                    case Some(d) =>
                        let ctl = this.controlOf(d)
                        let pw = max(60.0 * this.env.dpr, min(180.0 * this.env.dpr,
                            Float64(ctl.payload.size * 9) * this.env.dpr + 16.0 * this.env.dpr))
                        let ph = 26.0 * this.env.dpr
                        let r = Rect(this.dragX + 8.0 * this.env.dpr, this.dragY + 8.0 * this.env.dpr, pw, ph)
                        canvas.pushLayer(opacity: 0.85)
                        canvas.fillRoundedRect(r, 6.0 * this.env.dpr, Brush.solid(root.theme.colors.primary))
                        this.paintLabel(canvas, root, ctl.payload, r.x + 8.0 * this.env.dpr, r.y + 4.0 * this.env.dpr,
                            root.theme.colors.onPrimary, maxW: Some(max(0.0, pw - 16.0 * this.env.dpr)))
                        canvas.popLayer()
                    case None => ()
                }
            case None => ()
        }
    }

    func beginDragCandidate(root: Node, px: Float64, py: Float64): Unit {
        this.dragCandidateId = None
        if (this.hasOpenModal(root)) { return }
        match (this.hitTestNode(root, 0.0, 0.0, px, py)) {
            case Some(hit) =>
                match (this.dragNodeInPath(hit, "Draggable")) {
                    case Some(d) =>
                        if (d.widget.control.isSome()) {
                            let ctl = this.controlOf(d)
                            if (ctl.payload != "" || true) {
                                this.dragCandidateId = Some(d.id)
                                this.dragStartX = px
                                this.dragStartY = py
                            }
                        }
                    case None => ()
                }
            case None => ()
        }
    }

    func dropTargetAt(root: Node, px: Float64, py: Float64, payload: String): Option<Node> {
        if (this.hasOpenModal(root)) { return None }
        match (this.hitTestNode(root, 0.0, 0.0, px, py)) {
            case Some(hit) =>
                match (this.dragNodeInPath(hit, "DropTarget")) {
                    case Some(t) =>
                        let ctl = this.controlOf(t)
                        let ok = match (ctl.dropAccepts) {
                            case Some(f) => f(payload)
                            case None => true
                        }
                        if (ok) { Some(t) } else { None }
                    case None => None
                }
            case None => None
        }
    }

    func updateDrag(root: Node, px: Float64, py: Float64): Bool {
        if (this.draggingId.isNone()) {
            match (this.dragCandidateId) {
                case Some(cid) =>
                    match (this.aliveNodes.get(cid)) {
                        case Some(d) =>
                            this.dragX = px
                            this.dragY = py
                            let ctl = this.controlOf(d)
                            let dx = px - this.dragStartX
                            let dy = py - this.dragStartY
                            let dist = sqrt(dx * dx + dy * dy)
                            if (dist >= max(0.0, ctl.dragThresholdVp) * this.env.dpr) {
                                this.draggingId = Some(cid)
                                this.pressedNodeId = None
                                d.pressed = false
                                match (ctl.onDragStart) { case Some(cb) => cb(); case None => () }
                            }
                        case None => ()
                    }
                case None => ()
            }
        }
        if (this.draggingId.isSome()) {
            this.dragX = px
            this.dragY = py
            match (this.draggingId) {
                case Some(cid) =>
                    match (this.aliveNodes.get(cid)) {
                        case Some(d) =>
                            let payload = this.controlOf(d).payload
                            match (this.dropTargetAt(root, px, py, payload)) {
                                case Some(t) => this.dragHoverId = Some(t.id)
                                case None => this.dragHoverId = None
                            }
                        case None => ()
                    }
                case None => ()
            }
            this.autoScrollAt(px, py)
            return true
        }
        false
    }

    func endDrag(root: Node, px: Float64, py: Float64): Bool {
        // Esc-less cancel not distinguishable here; treat as placed only if drop target accepts
        if (this.draggingId.isNone()) {
            this.dragCandidateId = None
            this.dragHoverId = None
            return false
        }
        let cid = this.draggingId.getOrThrow()
        this.handoffDragAutoToInertia()
        this.draggingId = None
        this.dragCandidateId = None
        this.dragHoverId = None
        this.dragConsumedClick = true
        match (this.aliveNodes.get(cid)) {
            case Some(d) =>
                let ctl = this.controlOf(d)
                let payload = ctl.payload
                var placed = false
                match (this.dropTargetAt(root, px, py, payload)) {
                    case Some(t) =>
                        let tctl = this.controlOf(t)
                        match (tctl.onDrop) {
                            case Some(cb) => cb(DragEvent(payload, px / this.env.dpr, py / this.env.dpr, targetKey: t.widget.key))
                            case None => ()
                        }
                        placed = true
                    case None => ()
                }
                match (ctl.onDragEnd) { case Some(cb) => cb(placed); case None => () }
            case None => ()
        }
        true
    }

    func scrollOffsetOf(node: Node): Float64 {
        match (node.widget.control) {
            case Some(ctl) =>
                match (ctl.scrollController) {
                    case Some(c) => c.offset()
                    case None => node.scrollOffset
                }
            case None => node.scrollOffset
        }
    }

    func scrollOffsetXOf(node: Node): Float64 {
        match (node.widget.control) {
            case Some(ctl) =>
                match (ctl.scrollController) {
                    case Some(c) => c.offsetX()
                    case None => node.scrollOffsetX
                }
            case None => node.scrollOffsetX
        }
    }

    /** 某可滚动节点的最大纵向偏移（px）。 */
    func maxScrollOffset(node: Node): Float64 {
        let dpr = this.env.dpr
        let kind = node.kind.toString()
        let (pl, pr, pt, pb) = this.padPx(node)
        if (kind == "ScrollView") {
            let vh = max(0.0, node.box.height - pt - pb)
            return if (node.scrollContentHeight > vh) { node.scrollContentHeight - vh } else { 0.0 }
        }
        let ctl = this.controlOf(node)
        let rowH = 28.0 * dpr
        let rowsH = Float64(ctl.itemKeys.size) * rowH
        if (kind == "TableView") {
            let vh = max(0.0, node.box.height - rowH)
            return if (rowsH > vh) { rowsH - vh } else { 0.0 }
        }
        if (rowsH > node.box.height) { rowsH - node.box.height } else { 0.0 }
    }

    /** ScrollView 最大横向偏移（px）；其它可滚动节点为 0。 */
    func maxScrollOffsetX(node: Node): Float64 {
        if (node.kind.toString() != "ScrollView") { return 0.0 }
        let (pl, pr, pt, pb) = this.padPx(node)
        let vw = max(0.0, node.box.width - pl - pr)
        if (node.scrollContentWidth > vw) { node.scrollContentWidth - vw } else { 0.0 }
    }

    func setScrollOffset(node: Node, offset: Float64): Unit {
        let ctl = this.controlOf(node)
        let maxOff = this.maxScrollOffset(node)
        var next = offset
        if (next < 0.0) { next = 0.0 }
        if (next > maxOff) { next = maxOff }
        next = round(next)
        if (next > maxOff) { next = maxOff }
        match (ctl.scrollController) {
            case Some(ctrl) => ctrl.scrollTo(next)
            case None => node.scrollOffset = next
        }
        node.layoutDirty = true
        node.subtreeLayoutDirty = true
        this.markLayoutDirty(node)
        this.needsPaint = true
    }

    func scrollBy(node: Node, delta: Float64): Unit {
        let cur = this.scrollOffsetOf(node)
        let next = cur + delta
        let maxOff = this.maxScrollOffset(node)
        let clamped = if (next < 0.0) { 0.0 } else if (next > maxOff) { maxOff } else { next }
        if (clamped == cur) { return }
        this.setScrollOffset(node, clamped)
        if (this.diagnosticsEnabled) { this.statsObj.wheelScrolls += 1 }
    }

    func setScrollOffsetX(node: Node, offset: Float64): Unit {
        let ctl = this.controlOf(node)
        let maxOff = this.maxScrollOffsetX(node)
        var next = offset
        if (next < 0.0) { next = 0.0 }
        if (next > maxOff) { next = maxOff }
        next = round(next)
        if (next > maxOff) { next = maxOff }
        match (ctl.scrollController) {
            case Some(ctrl) => ctrl.scrollToX(next)
            case None => node.scrollOffsetX = next
        }
        node.layoutDirty = true
        node.subtreeLayoutDirty = true
        this.markLayoutDirty(node)
        this.needsPaint = true
    }

    func scrollByX(node: Node, delta: Float64): Unit {
        let cur = this.scrollOffsetXOf(node)
        let next = cur + delta
        let maxOff = this.maxScrollOffsetX(node)
        let clamped = if (next < 0.0) { 0.0 } else if (next > maxOff) { maxOff } else { next }
        if (clamped == cur) { return }
        this.setScrollOffsetX(node, clamped)
        if (this.diagnosticsEnabled) { this.statsObj.wheelScrolls += 1 }
    }

    /** 命中点向上寻找最近的可滚动节点（ScrollView/List/TableView 且尚有可滚动余量）。 */
    func scrollAncestorForTouch(hit: Node): Option<Node> {
        var cur: Option<Node> = Some(hit)
        while (cur.isSome()) {
            let n = cur.getOrThrow()
            let k = n.kind.toString()
            if ((k == "ScrollView" || k == "List" || k == "TableView") &&
                (this.maxScrollOffset(n) > 0.5 || this.maxScrollOffsetX(n) > 0.5)) {
                return Some(n)
            }
            cur = n.parent
        }
        return None
    }

    /** 命中点到滚动容器之间的路径上存在自身处理拖动的控件时，不把手势用于滚动内容。 */
    func blocksTouchScroll(hit: Node, scroll: Node): Bool {
        var cur: Option<Node> = Some(hit)
        while (cur.isSome()) {
            let n = cur.getOrThrow()
            if (n.id == scroll.id) { return false }
            let k = n.kind.toString()
            if (k == "Slider" || k == "Draggable" || k == "TextField" || k == "TextArea") { return true }
            cur = n.parent
        }
        return false
    }

    /** 命中到对话框之间的路径上是否有自身处理拖动的交互控件（有则不启动对话框拖动）。 */
    func interactiveInPathBefore(hit: Node, stopId: Int64): Bool {
        var cur: Option<Node> = Some(hit)
        while (cur.isSome()) {
            let n = cur.getOrThrow()
            if (n.id == stopId) { return false }
            let k = n.kind.toString()
            if (k == "Button" || k == "TextField" || k == "TextArea" || k == "Checkbox" || k == "Switch" ||
                k == "Radio" || k == "Slider" || k == "Tabs" || k == "Accordion" || k == "BladeView" ||
                k == "Tree" || k == "List" || k == "TableView" || k == "ScrollView" || k == "Draggable") {
                return true
            }
            cur = n.parent
        }
        return false
    }

    /** Down：若命中打开的对话框（且不在其交互子控件上），记录拖动候选。 */
    func beginDialogDrag(root: Node, px: Float64, py: Float64): Unit {
        this.dialogDragId = None
        this.dialogDragActive = false
        let dialog = match (this.findOpenModal(root)) {
            case Some(d) => d
            case None => return
        }
        let rect = this.overlayRectOf(dialog)
        if (px < rect.x || py < rect.y || px > rect.x + rect.width || py > rect.y + rect.height) { return }
        match (this.hitTestNode(root, 0.0, 0.0, px, py)) {
            case Some(hit) =>
                if (this.interactiveInPathBefore(hit, dialog.id)) { return }
            case None => ()
        }
        // 对话框拖动优先于内容滚动
        this.touchScrollNodeId = None
        this.touchScrollActive = false
        this.dialogDragId = Some(dialog.id)
        this.dialogDragStartPx = px
        this.dialogDragStartPy = py
        this.dialogDragOrigDX = dialog.dialogDX
        this.dialogDragOrigDY = dialog.dialogDY
    }

    /** Move：拖动对话框（超过 3vp 阈值激活），位置钳制在视口内。返回 true 表示事件被拖动消费。 */
    func handleDialogDragMove(px: Float64, py: Float64): Bool {
        let nid = match (this.dialogDragId) {
            case Some(v) => v
            case None => return false
        }
        let node = match (this.aliveNodes.get(nid)) {
            case Some(n) => n
            case None =>
                this.dialogDragId = None
                this.dialogDragActive = false
                return false
        }
        let dx = px - this.dialogDragStartPx
        let dy = py - this.dialogDragStartPy
        if (!this.dialogDragActive) {
            let th = 3.0 * this.env.dpr
            if (abs(dx) < th && abs(dy) < th) { return false }
            this.dialogDragActive = true
            this.cancelPressedForTouchScroll()
        }
        let oldRect = this.overlayRectOf(node)
        let base = this.absBoxFull(node)
        let vw = this.env.viewportWidthVp * this.env.dpr
        let vh = this.env.viewportHeightVp * this.env.dpr
        var nx = base.x + this.dialogDragOrigDX + dx
        var ny = base.y + this.dialogDragOrigDY + dy
        let maxX = max(0.0, vw - base.width)
        let maxY = max(0.0, vh - base.height)
        if (nx < 0.0) { nx = 0.0 }
        if (nx > maxX) { nx = maxX }
        if (ny < 0.0) { ny = 0.0 }
        if (ny > maxY) { ny = maxY }
        node.dialogDX = nx - base.x
        node.dialogDY = ny - base.y
        let newRect = this.overlayRectOf(node)
        this.accumulateOverlayDirty(oldRect, newRect)
        this.needsPaint = true
        true
    }

    /** Up：结束对话框拖动；返回 true 表示本次抬起已被拖动消费（不触发关闭/点击）。 */
    func endDialogDrag(): Bool {
        let id = match (this.dialogDragId) {
            case Some(v) => v
            case None => return false
        }
        let active = this.dialogDragActive
        this.dialogDragId = None
        this.dialogDragActive = false
        active
    }

    /** Down：记录命中点所属可滚动容器作为候选，待 Move 超过阈值后激活拖动滚动。 */
    func beginTouchScroll(root: Node, px: Float64, py: Float64): Unit {
        this.touchScrollNodeId = None
        this.touchScrollActive = false
        this.touchScrollHorizontal = false
        this.touchScrollVelX = 0.0
        this.touchScrollVelY = 0.0
        this.touchScrollAccumX = 0.0
        this.touchScrollAccumY = 0.0
        this.touchScrollLastX = px
        this.touchScrollLastY = py
        let hit = match (this.hitTestNode(root, 0.0, 0.0, px, py)) {
            case Some(h) => h
            case None => return
        }
        let node = match (this.scrollAncestorForTouch(hit)) {
            case Some(n) => n
            case None => return
        }
        if (this.blocksTouchScroll(hit, node)) { return }
        this.touchScrollNodeId = Some(node.id)
    }

    /** 滚动激活时取消被按下按钮的按压态与点击候选。 */
    func cancelPressedForTouchScroll(): Unit {
        match (this.pressedNodeId) {
            case Some(pid) =>
                match (this.aliveNodes.get(pid)) {
                    case Some(pn) =>
                        if (pn.pressed) {
                            pn.pressed = false
                            this.needsPaint = true
                        }
                    case None => ()
                }
            case None => ()
        }
        this.pressedNodeId = None
    }

    /** Move：超过拖拽阈值后把位移转为滚动偏移（内容跟随手指），并记录速度用于松手惯性。 */
    func handleTouchScrollMove(px: Float64, py: Float64): Bool {
        let nid = match (this.touchScrollNodeId) {
            case Some(v) => v
            case None => return false
        }
        let node = match (this.aliveNodes.get(nid)) {
            case Some(n) => n
            case None =>
                this.touchScrollNodeId = None
                this.touchScrollActive = false
                return false
        }
        let dx = px - this.touchScrollLastX
        let dy = py - this.touchScrollLastY
        if (!this.touchScrollActive) {
            let slop = 6.0 * this.env.dpr
            if (abs(dx) < slop && abs(dy) < slop) { return false }
            let maxY = this.maxScrollOffset(node)
            let maxX = this.maxScrollOffsetX(node)
            let dxAbs = abs(dx)
            let dyAbs = abs(dy)
            if (dxAbs > dyAbs) {
                if (maxX <= 0.5) {
                    this.touchScrollNodeId = None
                    return false
                }
                this.touchScrollHorizontal = true
            } else {
                if (maxY > 0.5) {
                    this.touchScrollHorizontal = false
                } else if (maxX > 0.5) {
                    this.touchScrollHorizontal = true
                } else {
                    this.touchScrollNodeId = None
                    return false
                }
            }
            this.touchScrollActive = true
            this.cancelPressedForTouchScroll()
            this.touchScrollVelX = 0.0
            this.touchScrollVelY = 0.0
        }
        let beforeY = this.scrollOffsetOf(node)
        let beforeX = this.scrollOffsetXOf(node)
        // 滚动步进量化到整数像素（小数余量累积到后续事件）：文字与形状整像素平移，避免亚像素抖动
        if (this.touchScrollHorizontal) {
            let raw = -dx + this.touchScrollAccumX
            let step = round(raw)
            this.touchScrollAccumX = raw - step
            if (step != 0.0) { this.scrollByX(node, step) }
            let appliedX = this.scrollOffsetXOf(node) - beforeX
            this.touchScrollVelX = this.touchScrollVelX * 0.6 + appliedX * 0.4
        } else {
            let raw = -dy + this.touchScrollAccumY
            let step = round(raw)
            this.touchScrollAccumY = raw - step
            if (step != 0.0) { this.scrollBy(node, step) }
            let appliedY = this.scrollOffsetOf(node) - beforeY
            this.touchScrollVelY = this.touchScrollVelY * 0.6 + appliedY * 0.4
        }
        this.touchScrollLastX = px
        this.touchScrollLastY = py
        true
    }

    /** Up：结束拖动滚动；若仍在活动则把最后速度交给惯性滚动。返回 true 表示本次抬起已被滚动消费。 */
    func endTouchScroll(): Bool {
        let active = this.touchScrollActive
        this.touchScrollActive = false
        if (active) {
            match (this.touchScrollNodeId) {
                case Some(nid) =>
                    if (this.aliveNodes.get(nid).isSome()) {
                        let vx = this.touchScrollVelX
                        let vy = this.touchScrollVelY
                        if (abs(vx) > 0.5 || abs(vy) > 0.5) {
                            this.inertiaNodeId = Some(nid)
                            this.inertiaVelX = vx
                            this.inertiaVelY = vy
                        }
                    }
                case None => ()
            }
        }
        this.touchScrollNodeId = None
        this.touchScrollVelX = 0.0
        this.touchScrollVelY = 0.0
        this.touchScrollAccumX = 0.0
        this.touchScrollAccumY = 0.0
        active
    }

    func handoffDragAutoToInertia(): Bool {
        match (this.dragAutoNodeId) {
            case Some(nid) =>
                if (this.aliveNodes.get(nid).isSome() &&
                    (abs(this.dragAutoVelX) > 0.2 || abs(this.dragAutoVelY) > 0.2)) {
                    this.inertiaNodeId = Some(nid)
                    this.inertiaVelX = this.dragAutoVelX
                    this.inertiaVelY = this.dragAutoVelY
                }
                this.dragAutoNodeId = None
                this.dragAutoVelX = 0.0
                this.dragAutoVelY = 0.0
                true
            case None => false
        }
    }

    /** 拖拽自动滚动：上下/左右边缘区（28vp）按进入深度 4~8vp 起步，并随按住时间线性加速至 4 倍。 */
    func autoScrollAt(px: Float64, py: Float64): Bool {
        let root = match (this.rootOpt) {
            case Some(r) => r
            case None => return false
        }
        let hit = match (this.hitTestNode(root, 0.0, 0.0, px, py)) {
            case Some(h) => h
            case None => return false
        }
        var cur: Option<Node> = Some(hit)
        while (cur.isSome()) {
            match (cur) {
                case Some(n) =>
                    let k = n.kind.toString()
                    let maxY = this.maxScrollOffset(n)
                    let maxX = this.maxScrollOffsetX(n)
                    if ((k == "ScrollView" || k == "List" || k == "TableView") && (maxY > 0.5 || maxX > 0.5)) {
                        let b = this.absBoxFull(n)
                        if (px >= b.x && px <= b.x + b.width && py >= b.y && py <= b.y + b.height) {
                            let dpr = this.env.dpr
                            let vEdge = min(28.0 * dpr, max(1.0, b.height / 2.0))
                            let hEdge = min(28.0 * dpr, max(1.0, b.width / 2.0))
                            let inTop = py < b.y + vEdge
                            let inBottom = py > b.y + b.height - vEdge
                            let inLeft = maxX > 0.5 && px < b.x + hEdge
                            let inRight = maxX > 0.5 && px > b.x + b.width - hEdge
                            let anyEdge = (maxY > 0.5 && (inTop || inBottom)) || inLeft || inRight
                            if (!anyEdge) {
                                this.handoffDragAutoToInertia()
                                return false
                            }
                            let now = this.nowNs()
                            if (this.dragAutoNodeId != Some(n.id)) {
                                this.dragAutoNodeId = Some(n.id)
                                this.dragAutoStartNs = now
                                this.dragAutoVelX = 0.0
                                this.dragAutoVelY = 0.0
                                this.inertiaNodeId = None
                                this.inertiaVelX = 0.0
                                this.inertiaVelY = 0.0
                            }
                            let elapsedMs = Float64(now - this.dragAutoStartNs) / 1_000_000.0
                            let factor = min(4.0, 1.0 + max(0.0, elapsedMs) / 150.0)
                            var dx = 0.0
                            var dy = 0.0
                            if (maxY > 0.5) {
                                if (inTop) {
                                    let ratio = clamp01((b.y + vEdge - py) / vEdge)
                                    dy = -(4.0 + 4.0 * ratio) * dpr * factor
                                } else if (inBottom) {
                                    let ratio = clamp01((py - (b.y + b.height - vEdge)) / vEdge)
                                    dy = (4.0 + 4.0 * ratio) * dpr * factor
                                }
                            }
                            if (maxX > 0.5) {
                                if (inLeft) {
                                    let ratio = clamp01((b.x + hEdge - px) / hEdge)
                                    dx = -(4.0 + 4.0 * ratio) * dpr * factor
                                } else if (inRight) {
                                    let ratio = clamp01((px - (b.x + b.width - hEdge)) / hEdge)
                                    dx = (4.0 + 4.0 * ratio) * dpr * factor
                                }
                            }
                            let beforeY = this.scrollOffsetOf(n)
                            let beforeX = this.scrollOffsetXOf(n)
                            if (dy != 0.0) { this.scrollBy(n, dy) }
                            if (dx != 0.0) { this.scrollByX(n, dx) }
                            let appliedY = this.scrollOffsetOf(n) - beforeY
                            let appliedX = this.scrollOffsetXOf(n) - beforeX
                            this.dragAutoVelX = appliedX
                            this.dragAutoVelY = appliedY
                            return appliedY != 0.0 || appliedX != 0.0
                        }
                        this.handoffDragAutoToInertia()
                        return false
                    }
                    cur = n.parent
                case None => ()
            }
        }
        this.handoffDragAutoToInertia()
        false
    }

    func tickDragAutoScroll(): Bool {
        if (this.draggingId.isNone()) { return false }
        this.autoScrollAt(this.dragX, this.dragY)
    }

    func tickDragInertia(): Bool {
        if (this.inertiaNodeId.isNone()) { return false }
        let nid = this.inertiaNodeId.getOrThrow()
        let node = match (this.aliveNodes.get(nid)) {
            case Some(n) => n
            case None =>
                this.inertiaNodeId = None
                this.inertiaVelX = 0.0
                this.inertiaVelY = 0.0
                return false
        }
        let decay = 0.82
        this.inertiaVelX *= decay
        this.inertiaVelY *= decay
        var moved = false
        if (abs(this.inertiaVelX) >= 0.15) {
            let before = this.scrollOffsetXOf(node)
            this.scrollByX(node, this.inertiaVelX)
            if (this.scrollOffsetXOf(node) != before) { moved = true }
        } else {
            this.inertiaVelX = 0.0
        }
        if (abs(this.inertiaVelY) >= 0.15) {
            let before = this.scrollOffsetOf(node)
            this.scrollBy(node, this.inertiaVelY)
            if (this.scrollOffsetOf(node) != before) { moved = true }
        } else {
            this.inertiaVelY = 0.0
        }
        if (this.inertiaVelX == 0.0 && this.inertiaVelY == 0.0) {
            this.inertiaNodeId = None
        }
        moved
    }

    func refreshDragHover(root: Node): Unit {
        match (this.draggingId) {
            case Some(cid) =>
                match (this.aliveNodes.get(cid)) {
                    case Some(d) =>
                        let payload = this.controlOf(d).payload
                        match (this.dropTargetAt(root, this.dragX, this.dragY, payload)) {
                            case Some(t) => this.dragHoverId = Some(t.id)
                            case None => this.dragHoverId = None
                        }
                    case None => ()
                }
            case None => ()
        }
    }

    /** 滚轮：命中点向上寻找可滚动祖先（ScrollView/List/TableView）并滚动。 */
    /** 每行起始字节偏移（按 '\n' 划分，至少一行）。 */
    func textLineStarts(text: String): Array<Int64> {
        let out = ArrayList<Int64>()
        out.add(0)
        let bytes = text.toArray()
        for (i in 0..bytes.size) {
            if (Int64(bytes[i]) == 10) {
                out.add(i + 1)
            }
        }
        out.toArray()
    }

    /** 光标所在行信息：(行号, 行起始偏移, 行结束偏移不含换行)。 */
    func textLineAt(text: String, offset: Int64): (Int64, Int64, Int64) {
        let starts = this.textLineStarts(text)
        let off = TextEditOps.clampOffset(text, offset)
        var li: Int64 = 0
        for (i in 0..starts.size) {
            if (starts[i] <= off) { li = i }
        }
        let lineStart = starts[li]
        let lineEnd = if (li + 1 < starts.size) { starts[li + 1] - 1 } else { text.size }
        (li, lineStart, lineEnd)
    }

    // ---------------- 字形精确文本度量 ----------------

    func starsOf(raw: String): String {
        let sb = StringBuilder()
        for (r in raw.toRuneArray()) {
            let cp = UInt32(r)
            if (cp == 10 || cp == 13) { sb.append(r) } else { sb.append("*") }
        }
        sb.toString()
    }

    func runeIndexAtByte(text: String, byteOffset: Int64): Int64 {
        let target = TextEditOps.clampOffset(text, byteOffset)
        var idx: Int64 = 0
        var count: Int64 = 0
        while (idx < target) {
            idx = TextEditOps.nextRuneBoundary(text, idx)
            count += 1
        }
        count
    }

    func byteAtRuneIndex(text: String, runeIndex: Int64): Int64 {
        var idx: Int64 = 0
        var i: Int64 = 0
        while (i < runeIndex && idx < text.size) {
            idx = TextEditOps.nextRuneBoundary(text, idx)
            i += 1
        }
        idx
    }

    /** 输入控件行盒（使用当前滚动偏移）：按 `\n` 分行，每行使用 TextMeasurer 真实字形 advance 与行高；缺字体回退 8vp/20vp。 */
    func buildInputLines(node: Node, text: String, availW: Float64, pad: Float64): Array<InputLineBox> {
        this.buildInputLinesAt(node, text, availW, pad, node.inputScrollX, node.inputScrollY)
    }

    func buildInputLinesAt(node: Node, text: String, availW: Float64, pad: Float64, scrollX: Float64,
        scrollY: Float64): Array<InputLineBox> {
        let dpr = this.env.dpr
        let st = node.theme.typography.body
        let out = ArrayList<InputLineBox>()
        let maxOpt: Option<Float64> = if (availW > 0.0) { Some(availW) } else { None }
        var start: Int64 = 0
        var offset: Float64 = 0.0
        var guard: Int64 = 0
        while (true) {
            guard += 1
            if (guard > 100000) { break }
            var end = start
            while (end < text.size && Int64(text[end]) != 10) { end += 1 }
            let lineStr = if (end > start) { text[start..end] } else { "" }
            let starts = runeBoundaryStarts(lineStr)
            let m = if (starts.size > 0) { starts.size - 1 } else { 0 }
            let widths = Array<Float64>(m, repeat: 0.0)
            var lineH = 20.0 * dpr
            if (lineStr != "") {
                let mr = this.measurer.measure(lineStr, st, this.env, maxOpt, false)
                match (mr.layout) {
                    case Some(pl) =>
                        lineH = if (pl.lineHeightPx > 0.0) { pl.lineHeightPx } else { 20.0 * dpr }
                        if (pl.lines.size > 0) {
                            for (g in pl.lines[0].glyphs) {
                                if (g.cluster >= 0 && g.cluster < m) {
                                    widths[g.cluster] += g.xAdvance
                                }
                            }
                        }
                    case None =>
                        lineH = 20.0 * dpr
                        for (i in 0..m) {
                            widths[i] = 8.0 * dpr
                        }
                }
            } else {
                // 空行：用样式字号的行高（字体缺失时仍 20vp）
                let probe = this.measurer.measure(" ", st, this.env, maxOpt, false)
                match (probe.layout) {
                    case Some(pl) => if (pl.lineHeightPx > 0.0) { lineH = pl.lineHeightPx }
                    case None => lineH = 20.0 * dpr
                }
            }
            let adv = Array<Float64>(m + 1, repeat: 0.0)
            for (i in 0..m) {
                adv[i + 1] = adv[i] + widths[i]
            }
            out.add(InputLineBox(lineStr, start, end, pad - scrollX, pad + offset - scrollY, adv[m], lineH, adv,
                starts))
            offset += lineH
            if (end >= text.size) { break }
            start = end + 1
        }
        out.toArray()
    }

    func inputPadFor(node: Node): Float64 {
        let res = this.resolvedStyleFor(node)
        max(8.0 * this.env.dpr, res.paddingPx)
    }

    /** 计算输入控件在给定显示文本与显示文本内光标偏移下的光标矩形（绝对像素，含当前滚动偏移）。 */
    func inputCaretRectFor(node: Node, ctl: Control, displayText: String, displayCaret: Int64): Rect {
        this.inputCaretRectForAt(node, ctl, displayText, displayCaret, node.inputScrollX, node.inputScrollY)
    }

    func inputCaretRectForAt(node: Node, ctl: Control, displayText: String, displayCaret: Int64,
        scrollX: Float64, scrollY: Float64): Rect {
        let dpr = this.env.dpr
        let pad = this.inputPadFor(node)
        let b = this.absBoxFull(node)
        let pw = max(0.0, b.width - 2.0 * pad)
        let lines = this.buildInputLinesAt(node, displayText, pw, pad, scrollX, scrollY)
        var li: Int64 = 0
        for (i in 0..lines.size) {
            if (displayCaret >= lines[i].byteStart) { li = i }
        }
        let safeLi = if (li < 0) { 0 } else if (li >= lines.size) { lines.size - 1 } else { li }
        if (lines.size == 0) { return Rect(b.x + pad, b.y + pad, dpr, 18.0 * dpr) }
        let line = lines[safeLi]
        var rel = displayCaret - line.byteStart
        let lineLen = line.byteEnd - line.byteStart
        if (rel < 0) { rel = 0 }
        if (rel > lineLen) { rel = lineLen }
        let x = line.x + min(pw, line.xAtRelByte(rel))
        Rect(b.x + x, b.y + line.y, dpr, line.height)
    }

    func inputCaretRectForNode(node: Node, ctl: Control, includePreedit: Bool): Rect {
        let raw = ctl.value
        let rawCaret = TextEditOps.clampOffset(raw, node.editCaret)
        if (ctl.password) {
            let stars = this.starsOf(raw)
            return this.inputCaretRectFor(node, ctl, stars, this.runeIndexAtByte(raw, rawCaret))
        }
        let pre = if (includePreedit && node.focused && node.editPreedit != "") { node.editPreedit } else { "" }
        if (pre == "") {
            return this.inputCaretRectFor(node, ctl, raw, rawCaret)
        }
        let disp = raw[0..rawCaret] + pre + raw[rawCaret..raw.size]
        this.inputCaretRectFor(node, ctl, disp, rawCaret + pre.size)
    }

    /** 让当前输入光标保持在视口内：调整 node.inputScrollX/Y（拖选/输入/点击后由绘制前调用）。 */
    func ensureInputCaretVisible(node: Node, raw: String, rawCaretIn: Int64, preedit: String): Unit {
        let ctl = this.controlOf(node)
        let dpr = this.env.dpr
        let res = this.resolvedStyleFor(node)
        let pad = max(8.0 * dpr, res.paddingPx)
        let b = this.absBoxFull(node)
        let pw = max(0.0, b.width - 2.0 * pad)
        let ph = max(0.0, b.height - 2.0 * pad)
        let rawCaret = TextEditOps.clampOffset(raw, rawCaretIn)
        var display = raw
        if (!ctl.password && preedit != "") {
            let c = TextEditOps.clampOffset(raw, node.editCaret)
            display = raw[0..c] + preedit + raw[c..raw.size]
        }
        let shown = if (ctl.password) { this.starsOf(display) } else { display }
        let dispCaret = if (ctl.password) {
            this.runeIndexAtByte(raw, rawCaret)
        } else {
            rawCaret + (if (preedit != "") { Int64(preedit.size) } else { 0 })
        }
        let lines = this.buildInputLinesAt(node, shown, pw, pad, 0.0, 0.0)
        if (lines.size == 0) { return }
        var maxW = 0.0
        var totalH = 0.0
        for (l in lines) {
            if (l.width > maxW) { maxW = l.width }
            totalH = l.y - pad + l.height
        }
        let caret = this.inputCaretRectForAt(node, ctl, shown, dispCaret, 0.0, 0.0)
        let xRel = caret.x - (b.x + pad)
        let yRel = caret.y - (b.y + pad)
        var sx = node.inputScrollX
        var sy = node.inputScrollY
        if (xRel < sx) { sx = xRel }
        if (xRel - sx > pw - dpr) { sx = xRel - pw + dpr }
        let maxX = max(0.0, maxW - pw)
        if (sx > maxX) { sx = maxX }
        if (sx < 0.0) { sx = 0.0 }
        if (yRel < sy) { sy = yRel }
        if (yRel + caret.height - sy > ph) { sy = yRel + caret.height - ph }
        let maxY = max(0.0, totalH - ph)
        if (sy > maxY) { sy = maxY }
        if (sy < 0.0) { sy = 0.0 }
        if (sx != node.inputScrollX || sy != node.inputScrollY) {
            node.inputScrollX = sx
            node.inputScrollY = sy
            this.needsPaint = true
        }
    }

    public func inputScrollOf(path: String): Option<(Float64, Float64)> {
        match (this.findByPath(path)) {
            case Some(n) => Some((n.inputScrollX, n.inputScrollY))
            case None => None
        }
    }

    /** 指定路径输入控件的当前光标矩形（绝对 px；测试/调试用）。 */
    public func caretRectOf(path: String): Option<Rect> {
        match (this.findByPath(path)) {
            case Some(n) =>
                if (!this.editableKind(n)) { return None }
                let ctl = this.controlOf(n)
                Some(this.inputCaretRectForNode(n, ctl, true))
            case None => None
        }
    }

    /** TextArea 上/下移动光标：按目标行最近的字形 x 落点（夹在首尾行）。 */
    func moveCaretVertical(node: Node, text: String, caret: Int64, delta: Int64): Int64 {
        let ctl = this.controlOf(node)
        let rawCaret = TextEditOps.clampOffset(text, caret)
        let disp = if (ctl.password) { this.starsOf(text) } else { text }
        let pad = this.inputPadFor(node)
        let b = this.absBoxFull(node)
        let pw = max(0.0, b.width - 2.0 * pad)
        let lines = this.buildInputLines(node, disp, pw, pad)
        if (lines.size == 0) { return rawCaret }
        let (li, _, _) = this.textLineAt(text, rawCaret)
        let safeLi = if (li < 0) { 0 } else if (li >= lines.size) { lines.size - 1 } else { li }
        let curLine = lines[safeLi]
        let dispCaret = if (ctl.password) { this.runeIndexAtByte(text, rawCaret) } else { rawCaret }
        var curRel = dispCaret - curLine.byteStart
        let curLen = curLine.byteEnd - curLine.byteStart
        if (curRel < 0) { curRel = 0 }
        if (curRel > curLen) { curRel = curLen }
        let curX = curLine.x + curLine.xAtRelByte(curRel)
        var target = safeLi + delta
        if (target < 0) { target = 0 }
        if (target >= lines.size) { target = lines.size - 1 }
        if (target == safeLi) { return rawCaret }
        let tl = lines[target]
        let runeIdx = tl.runeAtLocalX(curX - tl.x)
        let dispOff = tl.byteStart + tl.runeStarts[runeIdx]
        if (ctl.password) {
            return this.byteAtRuneIndex(text, dispOff)
        }
        TextEditOps.clampOffset(text, dispOff)
    }

    /** 指针（vp）按真实字形度量映射为 UTF-8 字节索引并落到 rune 边界（缺字体时回退 8vp/20vp）。 */
    func textIndexAt(node: Node, text: String, px: Float64, py: Float64): Int64 {
        if (text == "") { return 0 }
        let ctl = this.controlOf(node)
        let dpr = this.env.dpr
        let pad = this.inputPadFor(node)
        let b = this.absBoxFull(node)
        let pw = max(0.0, b.width - 2.0 * pad)
        let disp = if (ctl.password) { this.starsOf(text) } else { text }
        let lines = this.buildInputLines(node, disp, pw, pad)
        if (lines.size == 0) { return 0 }
        let localX = px - b.x
        let localY = py - b.y
        var li: Int64 = 0
        if (node.kind.toString() == "TextArea") {
            for (i in 0..lines.size) {
                if (localY >= lines[i].y) { li = i }
            }
        }
        let safeLi = if (li < 0) { 0 } else if (li >= lines.size) { lines.size - 1 } else { li }
        let line = lines[safeLi]
        let runeIdx = line.runeAtLocalX(localX - line.x)
        let dispOff = line.byteStart + line.runeStarts[runeIdx]
        if (ctl.password) {
            return TextEditOps.clampOffset(text, this.byteAtRuneIndex(text, dispOff))
        }
        TextEditOps.clampOffset(text, dispOff)
    }

    func absBoxFull(node: Node): Rect {
        var x = 0.0
        var y = 0.0
        var cur: Option<Node> = Some(node)
        while (cur.isSome()) {
            match (cur) {
                case Some(n) =>
                    x += n.box.x
                    y += n.box.y
                    cur = n.parent
                case None => ()
            }
        }
        Rect(x, y, node.box.width, node.box.height)
    }

    func handleWheel(ev: WheelEvent): Unit {
        if (ev.deltaY == 0.0) { return }
        this.ensureLayoutFresh()
        match (this.rootOpt) {
            case Some(root) =>
                match (this.hitTestNode(root, 0.0, 0.0, ev.x, ev.y)) {
                    case Some(hit) =>
                        var cur: Option<Node> = Some(hit)
                        while (cur.isSome()) {
                            match (cur) {
                                case Some(n) =>
                                    let k = n.kind.toString()
                                    if (k == "ScrollView" || k == "List" || k == "TableView") {
                                        this.scrollBy(n, ev.deltaY * 40.0 * this.env.dpr)
                                        return
                                    }
                                    cur = n.parent
                                case None => ()
                            }
                        }
                    case None => ()
                }
            case None => ()
        }
    }

    func arrangeDialog(node: Node, c: Constraints): Size2 {
        let size = this.controlMeasure(node, c, "Dialog")
        if (node.children.size > 0) {
            let dpr = this.env.dpr
            let padX = 12.0 * dpr
            let top = 34.0 * dpr
            let bottom = 12.0 * dpr
            let cw = max(0.0, size.width - 2.0 * padX)
            let ch = max(0.0, size.height - top - bottom)
            let cs = this.layoutNode(node.children[0], Constraints(0.0, cw, 0.0, ch))
            node.children[0].box.x = padX
            node.children[0].box.y = top
        }
        size
    }

    func arrangeScrollView(node: Node, c: Constraints): Size2 {
        let size = this.controlMeasure(node, c, "ScrollView")
        let (pl, pr, pt, pb) = this.padPx(node)
        let vw = max(0.0, size.width - pl - pr)
        let vh = max(0.0, size.height - pt - pb)
        if (node.children.size > 0) {
            let child = node.children[0]
            let cs = this.layoutNode(child, Constraints(0.0, 1e9, 0.0, 1e9))
            node.scrollContentHeight = cs.height
            node.scrollContentWidth = cs.width
            let maxOff = if (cs.height > vh) { cs.height - vh } else { 0.0 }
            var off = this.scrollOffsetOf(node)
            if (off > maxOff) { off = maxOff }
            let maxOffX = if (cs.width > vw) { cs.width - vw } else { 0.0 }
            var offX = this.scrollOffsetXOf(node)
            if (offX > maxOffX) { offX = maxOffX }
            child.box.x = pl - offX
            child.box.y = pt - off
        }
        size
    }

    // ---------------- Paint ----------------

    func absPos(node: Node, parentAbsX: Float64, parentAbsY: Float64): (Float64, Float64) {
        (parentAbsX + node.box.x, parentAbsY + node.box.y)
    }

    func paintBackgroundLinear(canvas: GfxCanvas, rect: Rect, res: ResolvedStyle, ax: Float64, ay: Float64,
        w: Float64, h: Float64): Unit {
        match (res.gradient) {
            case Some(colors) =>
                let stops = ArrayList<GradientStop>()
                for (i in 0..colors.size) {
                    let off = if (colors.size <= 1) { 0.0 } else { Float64(i) / Float64(colors.size - 1) }
                    stops.add(GradientStop(off, colors[i]))
                }
                let brush = Brush.linear(Point2(ax, ay), Point2(ax + w, ay), stops.toArray())
                let radii = this.cornerRadiiOf(res, w, h)
                this.fillShapeWithRadii(canvas, rect, radii, brush)
            case None =>
                match (res.background) {
                    case Some(bg) =>
                        let radii = this.cornerRadiiOf(res, w, h)
                        this.fillShapeWithRadii(canvas, rect, radii, Brush.solid(bg))
                    case None => ()
                }
        }
    }

    func paintNode(canvas: GfxCanvas, node: Node, parentAbsX: Float64, parentAbsY: Float64,
        ignoreTransform!: Bool = false): Unit {
        let (ax, ay) = this.absPos(node, parentAbsX, parentAbsY)
        let w = node.box.width
        let h = node.box.height
        let rect = Rect(ax, ay, w, h)
        let res = this.resolvedStyleFor(node)
        let radii = this.cornerRadiiOf(res, w, h)
        let dpr = this.env.dpr
        if (!ignoreTransform && w > 0.0 && h > 0.0) {
            match (res.transform) {
                case Some(t) =>
                    let child = GfxCanvas()
                    this.paintNode(child, node, -node.box.x, -node.box.y, ignoreTransform: true)
                    let m = this.nodePaintTransform(ax, ay, w, h, t)
                    let _ = canvas.transformGroup(Rect(0.0, 0.0, w, h), m, child.commandsSnapshot())
                    return
                case None => ()
            }
        }
        let wantLayer = res.opacity < 0.999
        if (wantLayer) {
            canvas.pushLayer(opacity: res.opacity)
        }
        // shadow
        match (res.shadow) {
            case Some(sh) =>
                let fill = match (res.background) {
                    case Some(c) => c
                    case None => Color(0.0, 0.0, 0.0)
                }
                if (this.radiiAreZero(radii) || this.radiiAreUniform(radii)) {
                    canvas.drawShadow(Shadow(sh.offsetX * dpr, sh.offsetY * dpr, sh.blurRadius * dpr, sh.color),
                        rect: Some(rect), brush: Some(Brush.solid(fill)))
                } else {
                    canvas.drawShadow(Shadow(sh.offsetX * dpr, sh.offsetY * dpr, sh.blurRadius * dpr, sh.color),
                        path: Some(roundedRectPathEachEllipse(rect, radii.tlX, radii.tlY, radii.trX, radii.trY,
                            radii.brX, radii.brY, radii.blX, radii.blY)), brush: Some(Brush.solid(fill)))
                }
            case None => ()
        }
        // background or glass
        var drewBackground = false
        match (res.glass) {
            case Some(g) =>
                let off = g.quality.toString() == "Off"
                if (this.env.reduceTransparency || g.opaqueFallback || off) {
                    let opaque = g.tint.withAlpha(1.0)
                    this.fillShapeWithRadii(canvas, rect, radii, Brush.solid(opaque))
                    if (this.diagnosticsEnabled) { this.statsObj.glassFallbacks += 1 }
                    this.addDiagnostic(node.path, DiagnosticKind.GlassFallback, "", 0.0, 0.0, "玻璃退化为不透明回退")
                } else {
                    if (!this.radiiAreUniform(radii)) {
                        let opaque = g.tint.withAlpha(1.0)
                        this.fillShapeWithRadii(canvas, rect, radii, Brush.solid(opaque))
                    } else {
                        let gs = GlassStyle(blurRadius: g.blurRadius * dpr, tint: g.tint, vibrancy: g.vibrancy,
                            refraction: g.refraction, highlight: g.highlight, quality: g.quality, opaqueFallback: false)
                        canvas.drawGlass(rect, res.radiusPx, gs)
                    }
                }
                drewBackground = true
            case None => ()
        }
        if (!drewBackground) {
            match (res.radialGradient) {
                case Some(colors) =>
                    let stops = ArrayList<GradientStop>()
                    for (i in 0..colors.size) {
                        let off = if (colors.size <= 1) { 0.0 } else { Float64(i) / Float64(colors.size - 1) }
                        stops.add(GradientStop(off, colors[i]))
                    }
                    let radius = if (res.radialRadiusPx > 0.0) { res.radialRadiusPx } else { max(w, h) / 2.0 }
                    let brush = Brush.radial(Point2(ax + w / 2.0, ay + h / 2.0), radius, stops.toArray())
                    this.fillShapeWithRadii(canvas, rect, radii, brush)
                case None =>
                    this.paintBackgroundLinear(canvas, rect, res, ax, ay, w, h)
            }
        }
        match (res.backgroundImage) {
            case Some(img) =>
                if (!this.radiiAreZero(radii)) {
                    canvas.pushClipPath(this.pathForRadii(rect, radii))
                    canvas.drawImage(img, rect, srcRect: Some(Rect(0.0, 0.0, Float64(img.width), Float64(img.height))))
                    canvas.popClip()
                } else {
                    canvas.drawImage(img, rect, srcRect: Some(Rect(0.0, 0.0, Float64(img.width), Float64(img.height))))
                }
            case None => ()
        }
        // border
        if (res.borderPerSide) {
            match (res.borderTopColor) {
                case Some(bc) =>
                    if (res.borderTopPx > 0.0) {
                        canvas.fillRect(Rect(ax, ay, w, res.borderTopPx), Brush.solid(bc))
                    }
                case None => ()
            }
            match (res.borderBottomColor) {
                case Some(bc) =>
                    if (res.borderBottomPx > 0.0) {
                        canvas.fillRect(Rect(ax, ay + h - res.borderBottomPx, w, res.borderBottomPx), Brush.solid(bc))
                    }
                case None => ()
            }
            match (res.borderLeftColor) {
                case Some(bc) =>
                    if (res.borderLeftPx > 0.0) {
                        canvas.fillRect(Rect(ax, ay, res.borderLeftPx, h), Brush.solid(bc))
                    }
                case None => ()
            }
            match (res.borderRightColor) {
                case Some(bc) =>
                    if (res.borderRightPx > 0.0) {
                        canvas.fillRect(Rect(ax + w - res.borderRightPx, ay, res.borderRightPx, h), Brush.solid(bc))
                    }
                case None => ()
            }
        } else {
            match (res.borderColor) {
                case Some(bc) =>
                    if (res.borderWidthPx > 0.0) {
                        this.strokeShapeWithRadii(canvas, rect, radii, bc, res.borderWidthPx)
                    }
                case None => ()
            }
        }
        // input controls
        let kname = node.kind.toString()
        if (kname == "TextField" || kname == "TextArea" || kname == "Checkbox" || kname == "Switch" ||
            kname == "Slider" || kname == "ProgressBar" || kname == "Radio" || kname == "Image" ||
            kname == "Tabs" || kname == "Accordion" ||
            kname == "BladeView" || kname == "Tree" || kname == "ScrollView" || kname == "List" ||
            kname == "TableView" || kname == "Dialog" || kname == "Menu" || kname == "Tooltip") {
            this.paintInputControl(canvas, node, ax, ay, rect, res)
            this.paintScrollbar(canvas, node, ax, ay, rect)
        }
        // custom canvas draw
        if (kname == "Canvas") {
            match (node.widget.onDraw) {
                case Some(cb) =>
                    cb(DrawContext(canvas, ax, ay, w, h, node.theme, this.env))
                case None => ()
            }
        }
        if (kname == "DropTarget" && this.dragHoverId == Some(node.id)) {
            canvas.strokePath(roundedRect(ax, ay, w, h, 4.0 * dpr), Brush.solid(node.theme.colors.primary), width: 2.0 * dpr)
        }
        // children
        let needClip = kname == "ScrollView" || res.clip
        let roundedClip = res.clip && !this.radiiAreZero(radii)
        if (needClip) {
            if (roundedClip) {
                canvas.pushClipPath(this.pathForRadii(rect, radii))
            } else {
                canvas.pushClipRect(rect)
            }
        }
        for (child in node.children) {
            let ck = child.kind.toString()
            if (ck == "Dialog" || ck == "Menu" || (ck == "Tooltip" && child.widget.child.isNone())) {
                continue
            }
            this.paintNode(canvas, child, ax, ay)
        }
        if (needClip) {
            canvas.popClip()
        }
        // text content
        if (node.kind.toString() == "Text" || node.kind.toString() == "Button") {
            match (node.textResult) {
                case Some(tr) =>
                    match (tr.layout) {
                        case Some(pl) =>
                            let color = match (res.foreground) {
                                case Some(c) => c
                                case None => node.theme.colors.text
                            }
                            let isButton = node.kind.toString() == "Button"
                            var alignMode = res.textAlign.toString()
                            if (this.env.direction.toString() == "Rtl") {
                                if (alignMode == "Start") { alignMode = "End" }
                                else if (alignMode == "End") { alignMode = "Start" }
                            }
                            // 按钮标签默认在控件内水平、垂直居中（textAlign 仅覆盖水平方向）
                            // 文本原点对齐到整数像素：滚动时字形与相邻元素整像素平移，避免亚像素舍入相位变化造成抖动
                            let tx = round(if (isButton) {
                                if (alignMode == "End") {
                                    ax + w - res.paddingRightPx - tr.width
                                } else {
                                    ax + max(0.0, (w - tr.width) / 2.0)
                                }
                            } else {
                                var bx = ax + res.paddingLeftPx
                                let contentW = max(0.0, w - res.paddingLeftPx - res.paddingRightPx)
                                if (alignMode == "Center") {
                                    bx += max(0.0, (contentW - tr.width) / 2.0)
                                } else if (alignMode == "End") {
                                    bx += max(0.0, contentW - tr.width)
                                }
                                bx
                            })
                            let ty = round(if (isButton) {
                                ay + max(0.0, (h - tr.height) / 2.0)
                            } else {
                                ay + res.paddingTopPx
                            })
                            let needRebuild = match (node.cachedTextRuns) {
                                case None => true
                                case Some(_) =>
                                    node.cachedRunsX != tx || node.cachedRunsY != ty ||
                                        match (node.cachedRunsColor) {
                                            case Some(c) => !sameColor(c, color)
                                            case None => true
                                        }
                            }
                            if (needRebuild) {
                                node.cachedTextRuns = Some(this.runBuilder.build(pl, tx, ty, color))
                                node.cachedRunsX = tx
                                node.cachedRunsY = ty
                                node.cachedRunsColor = Some(color)
                            }
                            match (node.cachedTextRuns) {
                                case Some(runs) =>
                                    for (r in runs) {
                                        canvas.drawText(r)
                                    }
                                case None => ()
                            }
                        case None => ()
                    }
                case None => ()
            }
        }
        if (wantLayer) {
            canvas.popLayer()
        }
    }

    /** 浮层节点在目标坐标系的矩形：Menu/Tooltip 支持锚点与视口边缘翻转/钳制，Dialog 使用布局矩形。 */
    func overlayRectOf(node: Node): Rect {
        let base = this.absBoxFull(node)
        let k = node.kind.toString()
        let vw = this.env.viewportWidthVp * this.env.dpr
        let vh = this.env.viewportHeightVp * this.env.dpr
        let dpr = this.env.dpr
        if (k == "Dialog") {
            // 对话框可拖动：叠加相对布局位置的拖动偏移，并始终钳制在视口内
            var x = base.x + node.dialogDX
            var y = base.y + node.dialogDY
            let maxX = max(0.0, vw - base.width)
            let maxY = max(0.0, vh - base.height)
            if (x < 0.0) { x = 0.0 }
            if (x > maxX) { x = maxX }
            if (y < 0.0) { y = 0.0 }
            if (y > maxY) { y = maxY }
            return Rect(x, y, base.width, base.height)
        }
        if (k == "Tooltip" && node.widget.child.isSome()) {
            let bw = node.tooltipBubbleW
            let bh = node.tooltipBubbleH
            let gap = 4.0 * dpr
            var x = base.x
            var y = base.y + base.height + gap
            if (x + bw > vw) { x = max(0.0, vw - bw) }
            if (y + bh > vh) { y = max(0.0, base.y - bh - gap) }
            if (y < 0.0) { y = 0.0 }
            return Rect(x, y, bw, bh)
        }
        let ctl = this.controlOf(node)
        if (k == "Menu" && ctl.anchorKey != "") {
            match (this.rootOpt) {
                case Some(root) =>
                    match (this.findByWidgetKey(root, ctl.anchorKey)) {
                        case Some(target) =>
                            // 锚定节点（如触发按钮）：菜单紧贴其上方；上方空间不足时改为紧贴下方
                            let tb = this.absBoxFull(target)
                            var my = tb.y - base.height
                            if (my < 0.0) { my = tb.y + tb.height }
                            if (my + base.height > vh) { my = vh - base.height }
                            if (my < 0.0) { my = 0.0 }
                            // 水平方向与锚点居中对齐，并钳制在视口内
                            var mx = tb.x + (tb.width - base.width) / 2.0
                            if (mx < 0.0) { mx = 0.0 }
                            if (mx + base.width > vw) { mx = vw - base.width }
                            if (mx < 0.0) { mx = 0.0 }
                            return Rect(mx, my, base.width, base.height)
                        case None => ()
                    }
                case None => ()
            }
        }
        var ax = base.x
        var ay = base.y
        if (k == "Menu" && ctl.anchorX >= 0.0 && ctl.anchorY >= 0.0) {
            ax = ctl.anchorX * this.env.dpr
            ay = ctl.anchorY * this.env.dpr
        }
        var x = ax
        var y = ay
        if (x + base.width > vw) {
            x = max(0.0, ax - base.width)
        }
        if (y + base.height > vh) {
            y = max(0.0, ay - base.height)
        }
        Rect(x, y, base.width, base.height)
    }

    func tooltipSourceActive(node: Node, ctl: Control): Bool {
        ctl.isOpen || (ctl.hoverTrigger && node.tooltipHovered)
    }

    func tooltipVisible(node: Node): Bool {
        if (node.kind.toString() != "Tooltip") { return false }
        let ctl = this.controlOf(node)
        if (!this.tooltipSourceActive(node, ctl) || node.tooltipHidden) { return false }
        this.nowNs() >= node.tooltipRevealAtNs && node.tooltipRevealed
    }

    /** Tooltip 淡入透明度：揭示后按主题快速动效在 durationMs 内由 0→1；reduceMotion 立即 1。 */
    func tooltipOpacity(node: Node): Float64 {
        if (!this.tooltipVisible(node)) { return 0.0 }
        let durMs = if (this.env.reduceMotion) { 0 } else { node.theme.motion.fast.durationMs }
        if (durMs <= 0) { return 1.0 }
        let elapsed = this.nowNs() - node.tooltipRevealAtNs
        clamp01(Float64(elapsed) / Float64(durMs * 1_000_000))
    }

    func tickTooltips(): Bool {
        let now = this.nowNs()
        var pending = false
        for ((_, n) in this.aliveNodes) {
            let isTooltip = match (n.kind) {
                case Tooltip => true
                case _ => false
            }
            if (!isTooltip) { continue }
            let ctl = this.controlOf(n)
            if (!this.tooltipSourceActive(n, ctl) || n.tooltipHidden) {
                if (n.tooltipRevealed) {
                    n.tooltipRevealed = false
                    this.needsPaint = true
                }
                n.tooltipFadeActive = false
                continue
            }
            if (now < n.tooltipRevealAtNs) {
                pending = true
            } else {
                if (!n.tooltipRevealed) {
                    n.tooltipRevealed = true
                    this.needsPaint = true
                }
                let durMs = if (this.env.reduceMotion) { 0 } else { n.theme.motion.fast.durationMs }
                if (durMs > 0 && now < n.tooltipRevealAtNs + durMs * 1_000_000) {
                    n.tooltipFadeActive = true
                    pending = true
                    this.needsPaint = true
                } else if (n.tooltipFadeActive) {
                    n.tooltipFadeActive = false
                    this.needsPaint = true
                }
            }
        }
        pending
    }

    func dismissTooltipsOnPress(): Unit {
        var changed = false
        for ((_, n) in this.aliveNodes) {
            if (n.kind.toString() != "Tooltip") { continue }
            let ctl = this.controlOf(n)
            if (this.tooltipSourceActive(n, ctl) && !n.tooltipHidden) {
                n.tooltipHidden = true
                n.tooltipRevealed = false
                n.tooltipFadeActive = false
                changed = true
            }
        }
        if (changed) { this.needsPaint = true }
    }

    /** 根据当前命中路径同步 hoverTrigger Tooltip 的悬停/离开状态（离开时重置按下隐藏与计时）。 */
    func syncTooltipHover(path: ArrayList<Node>): Bool {
        var changed = false
        let now = this.nowNs()
        for ((_, n) in this.aliveNodes) {
            if (n.kind.toString() != "Tooltip") { continue }
            let ctl = this.controlOf(n)
            if (!ctl.hoverTrigger) { continue }
            var present = false
            for (p in path) {
                if (p.id == n.id) { present = true; break }
            }
            if (present && !n.tooltipHovered) {
                n.tooltipHovered = true
                if (!n.tooltipHidden) {
                    n.tooltipRevealAtNs = now + ctl.delayMs * 1_000_000
                    n.tooltipRevealed = ctl.delayMs <= 0
                    if (n.tooltipRevealed) { this.needsPaint = true }
                }
                changed = true
            } else if (!present && n.tooltipHovered) {
                n.tooltipHovered = false
                n.tooltipHidden = false
                n.tooltipRevealed = false
                n.tooltipFadeActive = false
                n.tooltipRevealAtNs = 0
                changed = true
                this.needsPaint = true
            }
        }
        changed
    }

    /** 指定路径 Tooltip 当前是否可见（测试/调试用）。 */
    public func tooltipShown(path: String): Option<Bool> {
        match (this.findByPath(path)) {
            case Some(n) => Some(this.tooltipVisible(n))
            case None => None
        }
    }

    public func tooltipOpacityOf(path: String): Option<Float64> {
        match (this.findByPath(path)) {
            case Some(n) => Some(this.tooltipOpacity(n))
            case None => None
        }
    }

    /** 收集打开的浮层节点（树序）：Dialog/Menu/Tooltip。 */
    func collectOpenOverlays(node: Node, out: ArrayList<Node>): Unit {
        let k = node.kind.toString()
        if (k == "Dialog" || k == "Menu" || k == "Tooltip") {
            let ctl = this.controlOf(node)
            if (ctl.isOpen || (k == "Tooltip" && ctl.hoverTrigger && node.tooltipHovered)) {
                out.add(node)
            }
        }
        for (c in node.children) {
            this.collectOpenOverlays(c, out)
        }
    }

    func sortOverlays(list: ArrayList<Node>): Unit {
        var i = 1
        while (i < list.size) {
            let cur = list[i]
            let zc = this.resolvedStyleFor(cur).zIndex
            var j = i - 1
            while (j >= 0 && this.resolvedStyleFor(list[j]).zIndex > zc) {
                list[j + 1] = list[j]
                j -= 1
            }
            list[j + 1] = cur
            i += 1
        }
    }

    /** 最上层打开的模态 Dialog（按 zIndex 稳定排序后取最后一个，无则 None）。 */
    func findOpenModal(root: Node): Option<Node> {
        let list = ArrayList<Node>()
        this.collectOpenOverlays(root, list)
        this.sortOverlays(list)
        var modal: Option<Node> = None
        for (n in list) {
            if (n.kind.toString() == "Dialog") { modal = Some(n) }
        }
        modal
    }

    func paintTooltipBubble(canvas: GfxCanvas, node: Node, ab: Rect): Unit {
        let dpr = this.env.dpr
        let colors = node.theme.colors
        let alpha = this.tooltipOpacity(node)
        if (alpha <= 0.001) { return }
        canvas.pushLayer(opacity: alpha)
        canvas.fillRoundedRect(ab, 4.0 * dpr, Brush.solid(colors.text))
        this.paintLabel(canvas, node, node.widget.text, ab.x + 8.0 * dpr, ab.y + 5.0 * dpr, colors.background,
            maxW: Some(max(0.0, ab.width - 16.0 * dpr)))
        canvas.popLayer()
    }

    /** 浮层绘制：先画模态遮罩，再按 zIndex 稳定排序绘制打开的非根浮层节点。 */
    func paintOverlays(canvas: GfxCanvas, root: Node): Unit {
        let list = ArrayList<Node>()
        this.collectOpenOverlays(root, list)
        if (list.size == 0) { return }
        this.sortOverlays(list)
        var hasModal = false
        for (n in list) {
            if (n.kind.toString() == "Dialog") { hasModal = true }
        }
        if (hasModal) {
            let w = this.env.viewportWidthVp * this.env.dpr
            let h = this.env.viewportHeightVp * this.env.dpr
            canvas.fillRect(Rect(0.0, 0.0, w, h), Brush.solid(Color(0.0, 0.0, 0.0, alpha: 0.35)))
        }
        for (n in list) {
            if (n.path == "root") { continue }
            if (n.kind.toString() == "Tooltip") {
                if (!this.tooltipVisible(n)) { continue }
                let ab = this.overlayRectOf(n)
                this.paintTooltipBubble(canvas, n, ab)
                continue
            }
            let ab = this.overlayRectOf(n)
            this.paintNode(canvas, n, ab.x - n.box.x, ab.y - n.box.y)
        }
    }

    public func paintScene(): DrawScene {
        match (this.sceneOpt) {
            case Some(s) => if (!this.needsPaint) { return s } else { () }
            case None => ()
        }
        match (this.rootOpt) {
            case Some(root) =>
                let canvas = GfxCanvas()
                this.paintNode(canvas, root, 0.0, 0.0)
                this.paintOverlays(canvas, root)
                this.paintDragPreview(canvas, root)
                let s = canvas.build()
                this.sceneOpt = Some(s)
                this.needsPaint = false
                s
            case None => DrawScene(Array<DrawCommand>())
        }
    }

    public func renderToBitmap(): Bitmap {
        this.frame()
        let wPx = Int64(round(this.env.viewportWidthVp * this.env.dpr))
        let hPx = Int64(round(this.env.viewportHeightVp * this.env.dpr))
        let w = if (wPx < 1) { 1 } else { wPx }
        let h = if (hPx < 1) { 1 } else { hPx }
        let bitmap = Bitmap(w, h)
        let scene = this.paintScene()
        let rs = CpuRasterizer().render(scene, bitmap)
        bitmap
    }

    public func render(bitmap: Bitmap): RenderStats {
        this.frame()
        CpuRasterizer().render(this.paintScene(), bitmap)
    }

    // ---------------- Events ----------------

    func processEvents(): Unit {
        let ptrs = this.pendingPointers.toArray()
        this.pendingPointers.clear()
        for (ev in ptrs) {
            this.handlePointer(ev)
        }
        let wheels = this.pendingWheels.toArray()
        this.pendingWheels.clear()
        for (ev in wheels) {
            this.handleWheel(ev)
        }
        let imes = this.pendingIme.toArray()
        this.pendingIme.clear()
        for (ev in imes) {
            this.handleIme(ev)
        }
        let keys = this.pendingKeys.toArray()
        this.pendingKeys.clear()
        for (ev in keys) {
            this.handleKey(ev)
        }
    }

    func handlePointer(ev: PointerEvent): Unit {
        let px = ev.x * this.env.dpr
        let py = ev.y * this.env.dpr
        let root = match (this.rootOpt) {
            case Some(r) => r
            case None => return
        }
        this.ensureLayoutFresh()
        // 对话框拖动捕获：拖动中指针移出对话框/视口仍持续跟踪，松开由拖动消费（不触发对话框关闭）
        if (ev.kind.toString() == "Move" && this.dialogDragId.isSome()) {
            if (this.handleDialogDragMove(px, py)) {
                this.needsPaint = true
                return
            }
        }
        if (ev.kind.toString() == "Up" && this.endDialogDrag()) {
            this.needsPaint = true
            return
        }
        if (ev.kind.toString() == "Down") {
            this.dismissTooltipsOnPress()
        }
        match (this.findOpenModal(root)) {
            case Some(dialog) =>
                let db = this.overlayRectOf(dialog)
                let inside = px >= db.x && px <= db.x + db.width && py >= db.y && py <= db.y + db.height
                if (!inside) {
                    // 模态遮罩拦截背景指针；Esc/Tab 仍走键盘路径
                    return
                }
            case None => ()
        }
        if (ev.kind.toString() == "Down") {
            let overlays = ArrayList<Node>()
            this.collectOpenOverlays(root, overlays)
            this.sortOverlays(overlays)
            for (o in overlays) {
                if (o.kind.toString() == "Menu") {
                    let ob = this.overlayRectOf(o)
                    let inside = px >= ob.x && px <= ob.x + ob.width && py >= ob.y && py <= ob.y + ob.height
                    if (!inside) {
                        match (this.controlOf(o).onDismiss) { case Some(cb) => cb(); case None => () }
                    }
                }
            }
        }
        match (ev.kind) {
            case Move | Enter =>
                this.updateHover(root, px, py)
                if (ev.kind.toString() == "Move" && this.handleTouchScrollMove(px, py)) {
                    this.needsPaint = true
                    return
                }
                if (this.updateDrag(root, px, py)) {
                    this.needsPaint = true
                    return
                }
                this.dispatchControlPointer(ev, root, px, py)
                this.dispatchPointerHandlers(ev, root, px, py, allowClick: false, pressedId: None)
            case Leave =>
                this.clearHover()
                this.dispatchPointerHandlers(ev, root, px, py, allowClick: false, pressedId: None)
            case Down =>
                this.updateHover(root, px, py)
                this.beginTouchScroll(root, px, py)
                this.beginDialogDrag(root, px, py)
                this.beginDragCandidate(root, px, py)
                this.dispatchControlPointer(ev, root, px, py)
                let hit = this.hitTestNode(root, 0.0, 0.0, px, py)
                match (hit) {
                    case Some(target) =>
                        let btn = this.enabledButtonInPath(target)
                        match (btn) {
                            case Some(b) =>
                                this.pressedNodeId = Some(b.id)
                                b.pressed = true
                                this.needsPaint = true
                            case None => ()
                        }
                    case None => ()
                }
                this.dispatchPointerHandlers(ev, root, px, py, allowClick: false, pressedId: None)
            case Up =>
                if (this.endTouchScroll()) {
                    this.needsPaint = true
                    return
                }
                if (this.endDrag(root, px, py)) {
                    this.needsPaint = true
                    return
                }
                this.dispatchControlPointer(ev, root, px, py)
                let hit = this.hitTestNode(root, 0.0, 0.0, px, py)
                let pressedId = this.pressedNodeId
                // clear press visual
                match (pressedId) {
                    case Some(pid) =>
                        match (this.aliveNodes.get(pid)) {
                            case Some(pn) =>
                                if (pn.pressed) {
                                    pn.pressed = false
                                    this.needsPaint = true
                                }
                            case None => ()
                        }
                    case None => ()
                }
                this.pressedNodeId = None
                if (hit.isSome()) {
                    this.dispatchPointerHandlers(ev, root, px, py, allowClick: true, pressedId: pressedId)
                }
                this.pointerConsumed = false
        }
    }

    var pointerConsumed: Bool = false

    func updateHover(root: Node, px: Float64, py: Float64): Unit {
        let path = ArrayList<Node>()
        if (this.hitTestNode(root, 0.0, 0.0, px, py).isSome()) {
            let hit = this.hitTestNode(root, 0.0, 0.0, px, py).getOrThrow()
            this.pathOf(hit, path)
        }
        var changed = false
        // clear nodes not in new path
        for (old in this.hoveredIds.toArray()) {
            var keep = false
            for (n in path) {
                if (n.id == old) { keep = true }
            }
            if (!keep) {
                match (this.aliveNodes.get(old)) {
                    case Some(on) =>
                        if (on.hovered) {
                            on.hovered = false
                            changed = true
                        }
                    case None => ()
                }
            }
        }
        this.hoveredIds.clear()
        for (n in path) {
            this.hoveredIds.add(n.id)
            if (!n.hovered) {
                n.hovered = true
                changed = true
            }
        }
        if (this.syncTooltipHover(path)) {
            changed = true
        }
        if (changed) {
            this.needsPaint = true
        }
    }

    func clearHover(): Unit {
        var changed = false
        for (old in this.hoveredIds.toArray()) {
            match (this.aliveNodes.get(old)) {
                case Some(on) =>
                    if (on.hovered) {
                        on.hovered = false
                        changed = true
                    }
                case None => ()
            }
        }
        this.hoveredIds.clear()
        if (this.syncTooltipHover(ArrayList<Node>())) {
            changed = true
        }
        if (changed) { this.needsPaint = true }
    }

    func pathOf(node: Node, out: ArrayList<Node>): Unit {
        let chain = ArrayList<Node>()
        var cur: Option<Node> = Some(node)
        while (true) {
            match (cur) {
                case Some(n) =>
                    chain.add(n)
                    cur = n.parent
                case None => break
            }
        }
        var i = chain.size - 1
        while (i >= 0) {
            out.add(chain[i])
            i -= 1
        }
    }

    func hitTestNode(node: Node, pax: Float64, pay: Float64, px: Float64, py: Float64): Option<Node> {
        var ax = pax + node.box.x
        var ay = pay + node.box.y
        let nk = node.kind.toString()
        if ((nk == "Dialog" || nk == "Menu") && !this.controlOf(node).isOpen) {
            // 关闭的对话框/菜单不参与命中，避免遮挡下层控件
            return None
        }
        if ((nk == "Menu" || nk == "Tooltip" || nk == "Dialog") && this.controlOf(node).isOpen) {
            let or = this.overlayRectOf(node)
            ax = or.x
            ay = or.y
        }
        let w = node.box.width
        let h = node.box.height
        var localX = px
        var localY = py
        var childPax = ax
        var childPay = ay
        var transformed = false
        if (w > 0.0 && h > 0.0) {
            match (this.resolvedStyleFor(node).transform) {
                case Some(t) =>
                    let m = this.nodePaintTransform(ax, ay, w, h, t)
                    match (m.inverse()) {
                        case Some(inv) =>
                            let lp = inv.apply(Point2(px, py))
                            if (lp.x < 0.0 || lp.y < 0.0 || lp.x > w || lp.y > h) {
                                return None
                            }
                            localX = lp.x
                            localY = lp.y
                            childPax = 0.0
                            childPay = 0.0
                            transformed = true
                        case None => return None
                    }
                case None => ()
            }
        }
        if (!transformed) {
            if (px < ax || py < ay || px > ax + w || py > ay + h) {
                return None
            }
            localX = px
            localY = py
            childPax = ax
            childPay = ay
        }
        var i = node.children.size - 1
        while (i >= 0) {
            match (this.hitTestNode(node.children[i], childPax, childPay, localX, localY)) {
                case Some(hit) => return Some(hit)
                case None => ()
            }
            i -= 1
        }
        Some(node)
    }

    func enabledButtonInPath(node: Node): Option<Node> {
        if (node.kind.toString() == "Button" && node.widget.enabled) {
            return Some(node)
        }
        var cur = node.parent
        while (true) {
            match (cur) {
                case Some(n) =>
                    if (n.kind.toString() == "Button" && n.widget.enabled) {
                        return Some(n)
                    }
                    cur = n.parent
                case None => break
            }
        }
        None
    }

    func dispatchPointerHandlers(ev: PointerEvent, root: Node, px: Float64, py: Float64,
        allowClick!: Bool = false, pressedId!: Option<Int64> = None): Unit {
        let hitOpt = this.hitTestNode(root, 0.0, 0.0, px, py)
        if (hitOpt.isNone()) { return }
        let target = hitOpt.getOrThrow()
        let path = ArrayList<Node>()
        this.pathOf(target, path)
        this.pointerConsumed = false
        var i = 0
        while (i < path.size - 1) {
            if (this.invokePointer(path[i], ev, false, allowClick, pressedId, target)) {
                this.pointerConsumed = true
                return
            }
            i += 1
        }
        if (this.invokePointer(target, ev, true, allowClick, pressedId, target)) {
            this.pointerConsumed = true
            return
        }
        var j = path.size - 2
        while (j >= 0) {
            if (this.invokePointer(path[j], ev, false, allowClick, pressedId, target)) {
                this.pointerConsumed = true
                return
            }
            j -= 1
        }
    }

    func invokePointer(node: Node, ev: PointerEvent, isTarget: Bool, allowClick: Bool,
        pressedId: Option<Int64>, target: Node): Bool {
        match (node.widget.onPointer) {
            case Some(handler) =>
                if (handler(ev)) { return true }
            case None => ()
        }
        if (allowClick && isTarget && node.kind.toString() == "Button" && node.widget.enabled) {
            match (pressedId) {
                case Some(pid) =>
                    if (pid == node.id && target.id == node.id) {
                        match (node.widget.onClick) {
                            case Some(cb) => cb()
                            case None => ()
                        }
                        return true
                    }
                case None => ()
            }
        }
        false
    }

    func handleKey(ev: KeyEvent): Unit {
        if (ev.kind.toString() == "Down" && ev.key == "Escape") {
            var closed = false
            match (this.rootOpt) {
                case Some(r) =>
                    match (this.findOpenModal(r)) {
                        case Some(dialog) =>
                            match (this.controlOf(dialog).onDismiss) { case Some(cb) => cb(); case None => () }
                            closed = true
                        case None => ()
                    }
                case None => ()
            }
            if (closed) { return }
        }
        if (ev.kind.toString() == "Down" && ev.key == "Escape" && this.draggingId.isSome()) {
            match (this.draggingId) {
                case Some(cid) =>
                    match (this.aliveNodes.get(cid)) {
                        case Some(d) =>
                            match (this.controlOf(d).onDragEnd) { case Some(cb) => cb(false); case None => () }
                        case None => ()
                    }
                case None => ()
            }
            this.draggingId = None
            this.dragCandidateId = None
            this.dragHoverId = None
            this.needsPaint = true
            return
        }
        if (ev.kind.toString() == "Down" && ev.key == "Tab") {
            this.cycleFocus(ev.shift)
            return
        }
        let focusId = this.focusedNodeId
        match (focusId) {
            case Some(fid) =>
                match (this.aliveNodes.get(fid)) {
                    case Some(target) =>
                        let tk = target.kind.toString()
                        if (tk == "TextField" || tk == "TextArea" || tk == "Checkbox" || tk == "Switch" ||
                            tk == "Radio" || tk == "Slider" || tk == "Tabs" || tk == "Accordion" ||
                            tk == "BladeView" || tk == "Tree" ||
                            tk == "ScrollView" || tk == "List" || tk == "TableView" || tk == "Dialog" ||
                            tk == "Menu") {
                            if (this.handleControlKey(target, ev)) {
                                this.needsPaint = true
                                return
                            }
                        }
                        if (ev.kind.toString() == "Down" && (ev.key == "Enter" || ev.key == " ")) {
                            if (target.kind.toString() == "Button" && target.widget.enabled) {
                                match (target.widget.onClick) {
                                    case Some(cb) => cb()
                                    case None => ()
                                }
                                return
                            }
                        }
                        // target then bubble
                        var cur: Option<Node> = Some(target)
                        var consumed = false
                        while (consumed == false) {
                            match (cur) {
                                case Some(n) =>
                                    match (n.widget.onKey) {
                                        case Some(handler) =>
                                            if (handler(ev)) {
                                                consumed = true
                                            }
                                        case None => ()
                                    }
                                    if (!consumed) { cur = n.parent }
                                case None => break
                            }
                        }
                    case None => ()
                }
            case None => ()
        }
    }

    // ---------------- Focus ----------------

    func collectFocusables(node: Node, out: ArrayList<Node>): Unit {
        let fk = node.kind.toString()
        if ((fk == "Button" || fk == "TextField" || fk == "TextArea" || fk == "Checkbox" || fk == "Switch" ||
            fk == "Radio" || fk == "Slider" || fk == "Tabs" || fk == "Accordion" || fk == "BladeView" ||
            fk == "Tree" ||
            fk == "ScrollView" || fk == "List" || fk == "TableView" || fk == "Menu") &&
            node.widget.enabled) {
            out.add(node)
        }
        for (c in node.children) {
            this.collectFocusables(c, out)
        }
    }

    func focusables(): Array<Node> {
        let out = ArrayList<Node>()
        match (this.rootOpt) {
            case Some(r) =>
                match (this.findOpenModal(r)) {
                    case Some(dialog) => this.collectFocusables(dialog, out)
                    case None => this.collectFocusables(r, out)
                }
            case None => ()
        }
        out.toArray()
    }

    func currentFocusIndex(): Int64 {
        let list = this.focusables()
        match (this.focusedNodeId) {
            case Some(fid) =>
                for (i in 0..list.size) {
                    if (list[i].id == fid) { return i }
                }
                -1
            case None => -1
        }
    }

    func cycleFocus(backward: Bool): Unit {
        let list = this.focusables()
        if (list.size == 0) {
            this.setFocusNode(None)
            return
        }
        let idx = this.currentFocusIndex()
        var next: Int64 = 0
        if (idx < 0) {
            next = if (backward) { list.size - 1 } else { 0 }
        } else if (backward) {
            next = if (idx == 0) { list.size - 1 } else { idx - 1 }
        } else {
            next = if (idx + 1 >= list.size) { 0 } else { idx + 1 }
        }
        this.setFocusNode(Some(list[next].id))
    }

    func setFocusNode(newId: Option<Int64>): Unit {
        let old = this.focusedNodeId
        if (sameOpt(old, newId)) {
            return
        }
        match (old) {
            case Some(oid) =>
                match (this.aliveNodes.get(oid)) {
                    case Some(on) =>
                        if (on.focused) {
                            on.focused = false
                            this.needsPaint = true
                        }
                        if (this.editableKind(on)) {
                            on.editPreedit = ""
                            match (this.ime) {
                                case Some(svc) => svc.stopIme()
                                case None => ()
                            }
                        }
                        if (on.alive) {
                            match (on.widget.onBlur) {
                                case Some(cb) => cb()
                                case None => ()
                            }
                        }
                    case None => ()
                }
            case None => ()
        }
        this.focusedNodeId = newId
        match (newId) {
            case Some(nid) =>
                match (this.aliveNodes.get(nid)) {
                    case Some(nn) =>
                        nn.focused = true
                        this.needsPaint = true
                        if (this.editableKind(nn)) {
                            match (this.ime) {
                                case Some(svc) => svc.startIme(this.imeCursorRect(nn))
                                case None => ()
                            }
                        }
                        match (nn.widget.onFocus) {
                            case Some(cb) => cb()
                            case None => ()
                        }
                    case None => ()
                }
            case None => ()
        }
    }

    func ensureFocusValid(oldIndex: Int64): Unit {
        match (this.focusedNodeId) {
            case Some(fid) =>
                if (this.aliveNodes.get(fid).isNone()) {
                    let list = this.focusables()
                    if (list.size == 0) {
                        this.focusedNodeId = None
                    } else {
                        let idx = if (oldIndex < 0) { 0 } else if (oldIndex >= list.size) { list.size - 1 } else { oldIndex }
                        this.setFocusNode(Some(list[idx].id))
                    }
                }
            case None => ()
        }
    }

    public func focusId(): Option<String> {
        match (this.focusedNodeId) {
            case Some(fid) =>
                match (this.aliveNodes.get(fid)) {
                    case Some(n) => Some(n.path)
                    case None => None
                }
            case None => None
        }
    }

    public func requestFocus(path: String): Bool {
        let target = this.findByPath(path)
        match (target) {
            case Some(n) =>
                if (n.kind.toString() == "Button" && n.widget.enabled) {
                    this.setFocusNode(Some(n.id))
                    true
                } else {
                    false
                }
            case None => false
        }
    }

    // ---------------- Queries ----------------

    func findNodeByPathRec(node: Node, path: String): Option<Node> {
        if (node.path == path) { return Some(node) }
        for (c in node.children) {
            match (this.findNodeByPathRec(c, path)) {
                case Some(found) => return Some(found)
                case None => ()
            }
        }
        None
    }

    /** 按 Widget key 在子树中查找首个匹配节点（浮层锚定目标用）。 */
    func findByWidgetKey(node: Node, key: String): Option<Node> {
        if (node.widget.key == key) { return Some(node) }
        for (c in node.children) {
            match (this.findByWidgetKey(c, key)) {
                case Some(found) => return Some(found)
                case None => ()
            }
        }
        None
    }

    func findByPath(path: String): Option<Node> {
        match (this.rootOpt) {
            case Some(r) => this.findNodeByPathRec(r, path)
            case None => None
        }
    }

    func absBoxRec(node: Node, pax: Float64, pay: Float64): Rect {
        let ax = pax + node.box.x
        let ay = pay + node.box.y
        Rect(ax, ay, node.box.width, node.box.height)
    }

    func nodeBoundsRec(node: Node, path: String, pax: Float64, pay: Float64): Option<Rect> {
        let ax = pax + node.box.x
        let ay = pay + node.box.y
        if (node.path == path) {
            return Some(Rect(ax, ay, node.box.width, node.box.height))
        }
        for (c in node.children) {
            match (this.nodeBoundsRec(c, path, ax, ay)) {
                case Some(r) => return Some(r)
                case None => ()
            }
        }
        None
    }

    public func nodeBounds(path: String): Option<Rect> {
        match (this.rootOpt) {
            case Some(r) => this.nodeBoundsRec(r, path, 0.0, 0.0)
            case None => None
        }
    }

    /** 返回指定路径节点的文本测量结果（测试/调试用）。 */
    public func textResultOf(path: String): Option<TextMeasureResult> {
        match (this.findByPath(path)) {
            case Some(n) => n.textResult
            case None => None
        }
    }

    /** 指定路径可滚动节点的当前纵向偏移（px，测试/调试用）。 */
    public func scrollOffset(path: String): Option<Float64> {
        match (this.findByPath(path)) {
            case Some(n) => Some(this.scrollOffsetOf(n))
            case None => None
        }
    }

    /** 指定路径 ScrollView 的当前横向偏移（px，测试/调试用）。 */
    public func scrollOffsetX(path: String): Option<Float64> {
        match (this.findByPath(path)) {
            case Some(n) => Some(this.scrollOffsetXOf(n))
            case None => None
        }
    }

    public func hitTest(px: Float64, py: Float64): Option<String> {
        match (this.rootOpt) {
            case Some(r) =>
                match (this.hitTestNode(r, 0.0, 0.0, px, py)) {
                    case Some(n) => Some(n.path)
                    case None => None
                }
            case None => None
        }
    }

    func collectSemantics(node: Node, pax: Float64, pay: Float64, out: ArrayList<SemanticsNode>): Unit {
        let ax = pax + node.box.x
        let ay = pay + node.box.y
        let role = match (node.kind) {
            case Text => "text"
            case Button => "button"
            case Canvas => "canvas"
            case TextField => "textfield"
            case TextArea => "textarea"
            case Checkbox => "checkbox"
            case Switch => "switch"
            case Slider => "slider"
            case ProgressBar => "progressbar"
            case Radio => "radio"
            case Tree => "tree"
            case List => "list"
            case TableView => "table"
            case Dialog => "dialog"
            case Menu => "menu"
            case Tooltip => "tooltip"
            case _ => "group"
        }
        var label = if (node.kind.toString() == "Text" || node.kind.toString() == "Button") { node.widget.text } else { "" }
        var value = label
        var enabled = node.widget.enabled
        match (node.widget.control) {
            case Some(ctl) =>
                if (ctl.label != "") { label = ctl.label }
                if (role == "checkbox" || role == "switch" || role == "radio") { value = "${ctl.checked}" }
                else if (role == "slider") { value = "${ctl.valueFloat}" }
                else if (role == "progressbar") {
                    value = if (ctl.indeterminate) { "indeterminate" } else {
                        "${Int64(round(clamp01(ctl.valueFloat) * 100.0))}%"
                    }
                }
                else if (role == "textfield" || role == "textarea") { value = ctl.value }
            case None => ()
        }
        out.add(SemanticsNode(node.path, role, label, value, enabled, node.focused,
            Rect(ax, ay, node.box.width, node.box.height)))
        for (c in node.children) {
            this.collectSemantics(c, ax, ay, out)
        }
    }

    public func semantics(): Array<SemanticsNode> {
        let out = ArrayList<SemanticsNode>()
        match (this.rootOpt) {
            case Some(r) => this.collectSemantics(r, 0.0, 0.0, out)
            case None => ()
        }
        out.toArray()
    }

    public func dispose(): Unit {
        if (this.disposed) { return }
        this.disposed = true
        match (this.focusedNodeId) {
            case Some(fid) =>
                match (this.aliveNodes.get(fid)) {
                    case Some(n) =>
                        if (this.editableKind(n)) {
                            match (this.ime) {
                                case Some(svc) => svc.stopIme()
                                case None => ()
                            }
                        }
                    case None => ()
                }
            case None => ()
        }
        for (d in this.dependencies) {
            d.removeObserver(this.watcher)
        }
        this.dependencies = Array<Dependency>()
        match (this.rootOpt) {
            case Some(r) => this.disposeNode(r)
            case None => ()
        }
        this.rootOpt = None
        this.sceneOpt = None
    }
}

func sumArr(arr: Array<Float64>): Float64 {
    var s = 0.0
    for (v in arr) { s += v }
    s
}

func isFiniteLimit(v: Float64): Bool {
    v < 1e8
}

func alignOffset(align: String, horizontal: Bool, container: Float64, child: Float64): Float64 {
    let diff = max(0.0, container - child)
    if (horizontal) {
        if (align == "TopCenter" || align == "Center" || align == "BottomCenter") {
            diff / 2.0
        } else if (align == "TopEnd" || align == "CenterEnd" || align == "BottomEnd") {
            diff
        } else {
            0.0
        }
    } else {
        if (align == "CenterStart" || align == "Center" || align == "CenterEnd") {
            diff / 2.0
        } else if (align == "BottomStart" || align == "BottomCenter" || align == "BottomEnd") {
            diff
        } else {
            0.0
        }
    }
}

func sameColor(a: Color, b: Color): Bool {
    a.red == b.red && a.green == b.green && a.blue == b.blue && a.alpha == b.alpha
}

func sameOpt(a: Option<Int64>, b: Option<Int64>): Bool {
    match ((a, b)) {
        case (None, None) => true
        case (Some(x), Some(y)) => x == y
        case _ => false
    }
}

func sameTransform(a: TransformSpec, b: TransformSpec): Bool {
    a.translateX == b.translateX && a.translateY == b.translateY && a.scale == b.scale &&
        a.rotateDeg == b.rotateDeg
}

func lerpTransform(a: TransformSpec, b: TransformSpec, t: Float64): TransformSpec {
    let k = clamp01(t)
    TransformSpec(translateX: a.translateX + (b.translateX - a.translateX) * k,
        translateY: a.translateY + (b.translateY - a.translateY) * k,
        scale: a.scale + (b.scale - a.scale) * k,
        rotateDeg: a.rotateDeg + (b.rotateDeg - a.rotateDeg) * k)
}
