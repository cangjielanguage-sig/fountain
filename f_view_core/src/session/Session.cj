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
package fountain::f_view_core.session

import std.collection.ArrayList
import fountain::f_gfx.base.Bitmap
import fountain::f_gfx.geom.Rect
import fountain::f_gfx.raster.{CpuRasterizer, EglGlesRenderer, Painter}
import fountain::f_font.engine.TextEngine
import fountain::f_ui.layout.{Insets, UiLimits}
import fountain::f_ui.theme.Theme
import fountain::f_ui.events.{PointerEvent, PointerKind, ImeEvent, ImeKind, WheelEvent}
import fountain::f_ui.services.{ClipboardService, ImeService}
import fountain::f_ui.widgets.Widget
import fountain::f_ui.runtime.{UiApp, UiOptions, FrameResult, SemanticsNode}
import fountain::f_view_core.events.*
import fountain::f_view_core.platform.*

public enum SessionFrameResult {
    | Closed
    | Presented
    | Idle

    public func toString(): String {
        match (this) {
            case Closed => "Closed"
            case Presented => "Presented"
            case Idle => "Idle"
        }
    }
}

public enum RunStop {
    | Closed
    | IterationLimit

    public func toString(): String {
        match (this) {
            case Closed => "Closed"
            case IterationLimit => "IterationLimit"
        }
    }
}

public class RunResult <: ToString {
    public let frames: Int64
    public let closed: Bool
    public let stopReason: RunStop

    public init(frames: Int64, closed: Bool, stopReason: RunStop) {
        this.frames = frames
        this.closed = closed
        this.stopReason = stopReason
    }

    public func toString(): String {
        "RunResult(frames=${this.frames}, closed=${this.closed}, stop=${this.stopReason.toString()})"
    }
}

public class SessionOptions {
    public var theme: Theme
    public var diagnosticsEnabled: Bool
    public var limits: UiLimits
    public var eventQueueCapacity: Int64
    public var fontFamily: Option<String>
    public var maxEventsPerFrame: Int64
    /** 为 true 时优先使用 EGL/OpenGL ES 硬件后端（OpenGL ES 3），不可用或无上下文时自动回退 CPU 并标记降级。 */
    public var preferGpu: Bool

    public init(theme!: Theme = Theme.light(), diagnosticsEnabled!: Bool = true,
        limits!: UiLimits = UiLimits(), eventQueueCapacity!: Int64 = 1024,
        fontFamily!: Option<String> = None, maxEventsPerFrame!: Int64 = 256, preferGpu!: Bool = false) {
        this.theme = theme
        this.diagnosticsEnabled = diagnosticsEnabled
        this.limits = limits
        this.eventQueueCapacity = eventQueueCapacity
        this.fontFamily = fontFamily
        this.maxEventsPerFrame = maxEventsPerFrame
        this.preferGpu = preferGpu
    }
}

public class SessionStats {
    public var frames: Int64 = 0
    public var presentedFrames: Int64 = 0
    public var skippedFrames: Int64 = 0
    public var eventsPolled: Int64 = 0
    public var inputsDispatched: Int64 = 0
    public var coalescedInputs: Int64 = 0
    public var droppedInputs: Int64 = 0
    public var wheelEventsIgnored: Int64 = 0
    public var wheelEventsDispatched: Int64 = 0
    public var generation: Int64 = 0
    public var lastWidthPx: Int64 = 0
    public var lastHeightPx: Int64 = 0
    public var lastFrameNs: Int64 = 0
    public var closed: Bool = false

    public init() {}
}

/** 视图会话：把平台驱动事件送入 UiApp，并按需渲染/呈现位图。 */
public class ViewSession {
    let driver: PlatformDriver
    let uiApp: UiApp
    let engine: TextEngine
    let options: SessionOptions
    let painter: Painter
    let clipboard: Option<PlatformClipboard>
    let ime: Option<PlatformIme>
    let accessibility: Option<PlatformAccessibility>
    var lastSemanticsSig: String = ""
    let queue: InputQueue
    var metrics: WindowMetrics
    var bitmapOpt: Option<Bitmap> = None
    var generation: Int64 = 0
    var closed: Bool = false
    var disposed: Bool = false
    let statsObj: SessionStats = SessionStats()

    public init(view: () -> Widget, driver: PlatformDriver, options!: SessionOptions = SessionOptions()) {
        this.driver = driver
        this.options = options
        this.engine = TextEngine()
        this.driver.prepareText(this.engine)
        this.metrics = this.driver.initialMetrics()
        let theme = match (options.fontFamily) {
            case Some(family) => options.theme.withFontFamily(family)
            case None => options.theme
        }
        let wVp = Float64(this.metrics.widthPx) / this.metrics.dpr
        let hVp = Float64(this.metrics.heightPx) / this.metrics.dpr
        let clipProbe: Option<PlatformClipboard> = this.driver as PlatformClipboard
        let imeProbe: Option<PlatformIme> = this.driver as PlatformIme
        let a11yProbe: Option<PlatformAccessibility> = this.driver as PlatformAccessibility
        this.clipboard = clipProbe
        this.ime = imeProbe
        this.accessibility = a11yProbe
        let clipSvc: Option<ClipboardService> = match (clipProbe) {
            case Some(c) => Some(c)
            case None => None
        }
        let imeSvc: Option<ImeService> = match (imeProbe) {
            case Some(i) => Some(i)
            case None => None
        }
        let uiOptions = UiOptions(theme: theme, dpr: this.metrics.dpr, fontScale: this.metrics.fontScale,
            viewportWidthVp: wVp, viewportHeightVp: hVp, safeArea: this.metrics.safeArea,
            reduceTransparency: this.metrics.reduceTransparency, reduceMotion: this.metrics.reduceMotion,
            diagnosticsEnabled: options.diagnosticsEnabled, textEngine: Some(this.engine), limits: options.limits,
            clipboard: clipSvc, ime: imeSvc)
        this.uiApp = UiApp(view, options: uiOptions)
        let p: Painter = if (options.preferGpu) { EglGlesRenderer() } else { CpuRasterizer() }
        this.painter = p
        this.queue = InputQueue(capacity: options.eventQueueCapacity)
    }

    public func app(): UiApp {
        this.uiApp
    }

    public func textEngine(): TextEngine {
        this.engine
    }

    /** 运行中注册/重注册字体并刷新文本布局（成功返回 true；无效字体返回 false）。 */
    public func registerFont(bytes: Array<Byte>, family: String): Bool {
        try {
            let _ = this.engine.register(bytes, family)
            this.uiApp.refreshTextLayout()
            true
        } catch (e: Exception) {
            false
        }
    }

    /** 驱动能力探测：实现了平台剪贴板/输入法服务时返回服务对象。 */
    public func clipboardService(): Option<PlatformClipboard> {
        this.clipboard
    }

    public func imeService(): Option<PlatformIme> {
        this.ime
    }

    public func accessibilityService(): Option<PlatformAccessibility> {
        this.accessibility
    }

    /** 无障碍播报入口（无服务时安全忽略）。 */
    public func announce(text: String): Unit {
        match (this.accessibility) {
            case Some(a) => a.announce(text)
            case None => ()
        }
    }

    public func syncAccessibility(): Unit {
        match (this.accessibility) {
            case Some(a) =>
                let nodes = this.uiApp.semantics()
                let sb = StringBuilder()
                for (n in nodes) {
                    sb.append(n.id)
                    sb.append("|")
                    sb.append(n.role)
                    sb.append("|")
                    sb.append(n.label)
                    sb.append("|")
                    sb.append(n.value)
                    sb.append("|")
                    sb.append("${n.enabled}")
                    sb.append("|")
                    sb.append("${n.focused}")
                    sb.append("|")
                    sb.append("${n.bounds.x},${n.bounds.y},${n.bounds.width},${n.bounds.height}")
                    sb.append(";")
                }
                let sig = sb.toString()
                if (sig != this.lastSemanticsSig) {
                    this.lastSemanticsSig = sig
                    a.updateSemantics(nodes)
                }
            case None => ()
        }
    }

    public func stats(): SessionStats {
        this.statsObj
    }

    public func metricsSnapshot(): WindowMetrics {
        this.metrics
    }

    public func isClosed(): Bool {
        this.closed
    }

    public func generationValue(): Int64 {
        this.generation
    }

    func applyMetrics(newMetrics: WindowMetrics): Bool {
        if (newMetrics.equalsMetrics(this.metrics)) {
            return false
        }
        let old = this.metrics
        this.metrics = newMetrics
        let envChanged = old.dpr != newMetrics.dpr || old.fontScale != newMetrics.fontScale ||
            old.safeArea.top != newMetrics.safeArea.top || old.safeArea.right != newMetrics.safeArea.right ||
            old.safeArea.bottom != newMetrics.safeArea.bottom || old.safeArea.left != newMetrics.safeArea.left ||
            old.reduceTransparency != newMetrics.reduceTransparency ||
            old.reduceMotion != newMetrics.reduceMotion
        if (envChanged) {
            this.uiApp.setEnvironment(dpr: newMetrics.dpr, fontScale: newMetrics.fontScale,
                safeArea: newMetrics.safeArea, reduceTransparency: newMetrics.reduceTransparency,
                reduceMotion: newMetrics.reduceMotion)
        }
        let oldWVp = Float64(old.widthPx) / old.dpr
        let oldHVp = Float64(old.heightPx) / old.dpr
        let newWVp = Float64(newMetrics.widthPx) / newMetrics.dpr
        let newHVp = Float64(newMetrics.heightPx) / newMetrics.dpr
        if (oldWVp != newWVp || oldHVp != newHVp) {
            this.uiApp.setViewport(newWVp, newHVp)
        }
        if (old.widthPx != newMetrics.widthPx || old.heightPx != newMetrics.heightPx) {
            this.bitmapOpt = None
        }
        true
    }

    func ensureBitmap(): Bitmap {
        match (this.bitmapOpt) {
            case Some(b) =>
                if (b.width == this.metrics.widthPx && b.height == this.metrics.heightPx) {
                    return b
                }
            case None => ()
        }
        let bmp = Bitmap(this.metrics.widthPx, this.metrics.heightPx)
        this.bitmapOpt = Some(bmp)
        bmp
    }

    /** 执行一帧：轮询事件 → 归一化入队 → 控制事件 → 派发 → app.frame() → 按需渲染并呈现。 */
    public func frame(timeoutMs!: Int64 = 0): SessionFrameResult {
        if (this.disposed || this.closed) {
            return SessionFrameResult.Closed
        }
        let t0 = this.driver.nowMs()
        this.statsObj.frames += 1
        let raw = this.driver.pollEvents(timeoutMs)
        this.statsObj.eventsPolled += raw.size
        var pendingMetrics = false
        var forceRedraw = false
        var stopNow = false
        var processed = 0
        for (ev in raw) {
            if (processed >= this.options.maxEventsPerFrame) {
                break
            }
            processed += 1
            match (ev.kind) {
                case MetricsChanged => pendingMetrics = true
                case CloseRequested =>
                    stopNow = true
                    break
                case RedrawRequested => forceRedraw = true
                case FocusChanged =>
                    if (ev.focused) {
                        this.uiApp.requestFrame()
                    } else {
                        this.queue.pushPointer(PointerEvent(PointerKind.Leave, 0.0, 0.0))
                    }
                case Wheel =>
                    this.uiApp.dispatchWheel(WheelEvent(ev.xPx / this.metrics.dpr, ev.yPx / this.metrics.dpr,
                        deltaX: ev.deltaX, deltaY: ev.deltaY))
                    this.statsObj.wheelEventsDispatched += 1
                case ImePreedit => this.queue.pushIme(ImeEvent(ImeKind.Preedit, ev.text, caret: ev.caret))
                case ImeCommit => this.queue.pushIme(ImeEvent(ImeKind.Commit, ev.text))
                case ImeCancel => this.queue.pushIme(ImeEvent(ImeKind.Cancel, ""))
                case PointerMove | PointerDown | PointerUp | PointerLeave =>
                    match (normalizePointer(ev, this.metrics.dpr)) {
                        case Some(p) => this.queue.pushPointer(p)
                        case None => ()
                    }
                case KeyDown | KeyUp =>
                    match (normalizeKey(ev)) {
                        case Some(k) => this.queue.pushKey(k)
                        case None => ()
                    }
            }
        }
        if (stopNow) {
            this.closed = true
            this.statsObj.closed = true
            this.statsObj.skippedFrames += 1
            this.finishFrameTiming(t0)
            return SessionFrameResult.Closed
        }
        var metricsChanged = false
        if (pendingMetrics) {
            let latest = this.driver.metrics()
            metricsChanged = this.applyMetrics(latest)
        }
        let inputs = this.queue.drain()
        this.statsObj.coalescedInputs = this.queue.coalescedCount()
        this.statsObj.droppedInputs = this.queue.droppedCount()
        for (input in inputs) {
            match (input.pointer) {
                case Some(p) =>
                    this.uiApp.dispatchPointer(p)
                    this.statsObj.inputsDispatched += 1
                case None => ()
            }
            match (input.key) {
                case Some(k) =>
                    this.uiApp.dispatchKey(k)
                    this.statsObj.inputsDispatched += 1
                case None => ()
            }
            match (input.ime) {
                case Some(i) =>
                    this.uiApp.dispatchIme(i)
                    this.statsObj.inputsDispatched += 1
                case None => ()
            }
        }
        let paintsBefore = this.uiApp.stats().paints
        let frameRes = this.uiApp.frame()
        if (frameRes.toString() != "NoWork") {
            this.syncAccessibility()
        }
        let paintChanged = this.uiApp.stats().paints > paintsBefore
        let first = this.generation == 0 || this.bitmapOpt.isNone()
        let needPresent = first || paintChanged || metricsChanged || forceRedraw
        var result = SessionFrameResult.Idle
        if (needPresent) {
            let bmp = this.ensureBitmap()
            let scene = this.uiApp.paintScene()
            let dirtyOpt = this.uiApp.lastPaintDirtyRect()
            var partial = false
            var dirtyRect = Rect(0.0, 0.0, 0.0, 0.0)
            if (!first && !metricsChanged && !forceRedraw) {
                match (dirtyOpt) {
                    case Some(d) =>
                        var x0 = d.x
                        var y0 = d.y
                        var x1 = d.x + d.width
                        var y1 = d.y + d.height
                        if (x0 < 0.0) { x0 = 0.0 }
                        if (y0 < 0.0) { y0 = 0.0 }
                        if (x1 > Float64(bmp.width)) { x1 = Float64(bmp.width) }
                        if (y1 > Float64(bmp.height)) { y1 = Float64(bmp.height) }
                        if (x1 > x0 && y1 > y0) {
                            dirtyRect = Rect(x0, y0, x1 - x0, y1 - y0)
                            partial = true
                        }
                    case None => ()
                }
            }
            if (partial) {
                // 局部重绘：位图保留上一帧内容，只重绘覆盖层移动涉及的脏区
                let _ = this.painter.renderDirty(scene, bmp, dirtyRect)
            } else {
                bmp.clear()
                let _ = this.painter.render(scene, bmp)
            }
            this.generation += 1
            this.statsObj.generation = this.generation
            this.statsObj.lastWidthPx = this.metrics.widthPx
            this.statsObj.lastHeightPx = this.metrics.heightPx
            this.driver.present(PresentFrame(bmp, this.generation, this.metrics.widthPx, this.metrics.heightPx))
            this.statsObj.presentedFrames += 1
            result = SessionFrameResult.Presented
        } else {
            this.statsObj.skippedFrames += 1
        }
        this.finishFrameTiming(t0)
        result
    }

    func finishFrameTiming(t0: Int64): Unit {
        let elapsed = this.driver.nowMs() - t0
        this.statsObj.lastFrameNs = if (elapsed < 0) { 0 } else { elapsed }
        this.statsObj.closed = this.closed
    }

    public func run(maxIterations!: Int64 = 1000000, timeoutMs!: Int64 = 16): RunResult {
        if (this.disposed || this.closed) {
            return RunResult(0, true, RunStop.Closed)
        }
        var count: Int64 = 0
        var reason = RunStop.IterationLimit
        while (count < maxIterations) {
            let r = this.frame(timeoutMs: timeoutMs)
            count += 1
            if (r.toString() == "Closed") {
                reason = RunStop.Closed
                break
            }
        }
        if (this.closed) {
            reason = RunStop.Closed
        }
        RunResult(count, this.closed, reason)
    }

    public func requestFrame(): Unit {
        if (this.disposed || this.closed) {
            return
        }
        this.uiApp.requestFrame()
    }

    public func wake(): Unit {
        if (this.disposed || this.closed) {
            return
        }
        this.driver.wakeup()
    }

    public func stop(): Unit {
        if (this.closed) {
            return
        }
        this.closed = true
        this.statsObj.closed = true
        if (!this.disposed) {
            this.driver.wakeup()
        }
    }

    public func dispose(): Unit {
        if (this.disposed) {
            return
        }
        this.disposed = true
        this.closed = true
        this.statsObj.closed = true
        this.uiApp.dispose()
        match (this.painter as EglGlesRenderer) {
            case Some(g) => g.close()
            case None => ()
        }
        this.bitmapOpt = None
        this.driver.dispose()
    }
}
