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
package fountain::f_view_core.platform

import std.collection.ArrayList
import fountain::f_gfx.base.Bitmap
import fountain::f_font.engine.TextEngine
import fountain::f_gfx.geom.Rect
import fountain::f_ui.layout.*
import fountain::f_ui.services.*
import fountain::f_ui.runtime.SemanticsNode
import fountain::f_view_core.events.PlatformEvent

public class PlatformInfo {
    public let name: String
    public let supportsIme: Bool
    public let supportsClipboard: Bool
    public let supportsMultiWindow: Bool
    public let supportsTouch: Bool
    public let supportsAccessibility: Bool

    public init(name!: String = "unknown", supportsIme!: Bool = false, supportsClipboard!: Bool = false,
        supportsMultiWindow!: Bool = false, supportsTouch!: Bool = false,
        supportsAccessibility!: Bool = true) {
        this.name = name
        this.supportsIme = supportsIme
        this.supportsClipboard = supportsClipboard
        this.supportsMultiWindow = supportsMultiWindow
        this.supportsTouch = supportsTouch
        this.supportsAccessibility = supportsAccessibility
    }
}

/** 窗口度量；物理像素尺寸与 dpr/fontScale 必须为正。 */
public class WindowMetrics {
    public let widthPx: Int64
    public let heightPx: Int64
    public let dpr: Float64
    public let fontScale: Float64
    public let safeArea: Insets
    public let reduceTransparency: Bool
    public let reduceMotion: Bool

    public init(widthPx!: Int64 = 400, heightPx!: Int64 = 300, dpr!: Float64 = 1.0,
        fontScale!: Float64 = 1.0, safeArea!: Insets = Insets(), reduceTransparency!: Bool = false,
        reduceMotion!: Bool = false) {
        if (widthPx <= 0 || heightPx <= 0) {
            throw UiException(InvalidArgument, "窗口物理尺寸必须为正：${widthPx}x${heightPx}")
        }
        if (dpr <= 0.0 || fontScale <= 0.0) {
            throw UiException(InvalidArgument, "dpr/fontScale 必须为正：${dpr}/${fontScale}")
        }
        this.widthPx = widthPx
        this.heightPx = heightPx
        this.dpr = dpr
        this.fontScale = fontScale
        this.safeArea = safeArea
        this.reduceTransparency = reduceTransparency
        this.reduceMotion = reduceMotion
    }

    public func equalsMetrics(other: WindowMetrics): Bool {
        this.widthPx == other.widthPx && this.heightPx == other.heightPx && this.dpr == other.dpr &&
            this.fontScale == other.fontScale &&
            this.safeArea.top == other.safeArea.top && this.safeArea.right == other.safeArea.right &&
            this.safeArea.bottom == other.safeArea.bottom && this.safeArea.left == other.safeArea.left &&
            this.reduceTransparency == other.reduceTransparency && this.reduceMotion == other.reduceMotion
    }

    public func withSize(widthPx: Int64, heightPx: Int64): WindowMetrics {
        WindowMetrics(widthPx: widthPx, heightPx: heightPx, dpr: this.dpr, fontScale: this.fontScale,
            safeArea: this.safeArea, reduceTransparency: this.reduceTransparency, reduceMotion: this.reduceMotion)
    }

    public func withDpr(dpr: Float64): WindowMetrics {
        WindowMetrics(widthPx: this.widthPx, heightPx: this.heightPx, dpr: dpr, fontScale: this.fontScale,
            safeArea: this.safeArea, reduceTransparency: this.reduceTransparency, reduceMotion: this.reduceMotion)
    }

    public func withSafeArea(safeArea: Insets): WindowMetrics {
        WindowMetrics(widthPx: this.widthPx, heightPx: this.heightPx, dpr: this.dpr, fontScale: this.fontScale,
            safeArea: safeArea, reduceTransparency: this.reduceTransparency, reduceMotion: this.reduceMotion)
    }

    public func withFontScale(fontScale: Float64): WindowMetrics {
        WindowMetrics(widthPx: this.widthPx, heightPx: this.heightPx, dpr: this.dpr, fontScale: fontScale,
            safeArea: this.safeArea, reduceTransparency: this.reduceTransparency, reduceMotion: this.reduceMotion)
    }

    public func withAccessibility(reduceTransparency: Bool, reduceMotion: Bool): WindowMetrics {
        WindowMetrics(widthPx: this.widthPx, heightPx: this.heightPx, dpr: this.dpr, fontScale: this.fontScale,
            safeArea: this.safeArea, reduceTransparency: reduceTransparency, reduceMotion: reduceMotion)
    }
}

public class PresentFrame {
    public let bitmap: Bitmap
    public let generation: Int64
    public let widthPx: Int64
    public let heightPx: Int64

    public init(bitmap: Bitmap, generation: Int64, widthPx: Int64, heightPx: Int64) {
        this.bitmap = bitmap
        this.generation = generation
        this.widthPx = widthPx
        this.heightPx = heightPx
    }
}

/** 可选平台服务接口：驱动按能力实现（实现即表示支持），能力位同步声明。 */
public interface PlatformClipboard <: ClipboardService {
    func readBytes(): Option<Array<Byte>>
    func writeBytes(bytes: Array<Byte>): Bool
}

public interface PlatformIme <: ImeService {
    func startIme(cursorRect: Rect): Unit
    func updateImeCursor(cursorRect: Rect): Unit
    func stopIme(): Unit
}

/** 平台无障碍服务：接收语义树快照与播报文本；无原生桥的平台以内存记录实现对齐。 */
public interface PlatformAccessibility {
    func updateSemantics(nodes: Array<SemanticsNode>): Unit
    func announce(text: String): Unit
    /** 该驱动是否已接入本机原生无障碍通知（false 时仅内存记录对齐）。 */
    func supportsNativeAnnounce(): Bool
}

/** 各平台驱动共享的无障碍内存实现（语义快照计数与播报记录）。 */
public class AccessibilityMemory {
    public var lastNodes: Array<SemanticsNode> = Array<SemanticsNode>()
    public var announcements: ArrayList<String> = ArrayList<String>()
    public var updateCount: Int64 = 0
    public var nativeAnnounceCount: Int64 = 0
    public var nativeUpdateCount: Int64 = 0

    public init() {}

    public func updateSemantics(nodes: Array<SemanticsNode>): Unit {
        this.lastNodes = nodes
        this.updateCount += 1
    }

    public func announce(text: String): Unit {
        this.announcements.add(text)
    }

    public func recordNativeUpdate(): Unit {
        this.nativeUpdateCount += 1
    }

    public func recordNativeAnnounce(): Unit {
        this.nativeAnnounceCount += 1
    }
}

/** 平台驱动切口：各平台（f_view 七端 / f_view_wasm）实现本接口。 */
public interface PlatformDriver {
    func describe(): PlatformInfo
    func initialMetrics(): WindowMetrics
    func metrics(): WindowMetrics
    func prepareText(engine: TextEngine): Unit
    func pollEvents(timeoutMs: Int64): Array<PlatformEvent>
    func present(frame: PresentFrame): Unit
    func wakeup(): Unit
    func nowMs(): Int64
    func dispose(): Unit
}

/** 测试用假平台驱动：可注入事件、编排度量、记录呈现与唤醒。 */
public class FakePlatformDriver <: PlatformDriver & PlatformClipboard & PlatformIme & PlatformAccessibility {
    let info: PlatformInfo
    let accessibilityMem = AccessibilityMemory()
    var currentMetrics: WindowMetrics
    let textHook: Option<(TextEngine) -> Unit>
    let events = ArrayList<PlatformEvent>()
    let frames = ArrayList<PresentFrame>()
    var wakes: Int64 = 0
    var clock: Int64 = 0
    var disposed: Bool = false
    var textPrepared: Bool = false
    var clipBytes: Option<Array<Byte>> = None
    var imeStarts: Int64 = 0
    var imeUpdates: Int64 = 0
    var imeStops: Int64 = 0
    var lastImeRect: Option<Rect> = None

    public init(info!: PlatformInfo = PlatformInfo(name: "fake"), metrics!: WindowMetrics = WindowMetrics(),
        textHook!: Option<(TextEngine) -> Unit> = None, nowMs!: Int64 = 0) {
        this.info = info
        this.currentMetrics = metrics
        this.textHook = textHook
        this.clock = nowMs
    }

    public func describe(): PlatformInfo {
        this.info
    }

    public func initialMetrics(): WindowMetrics {
        this.currentMetrics
    }

    public func metrics(): WindowMetrics {
        this.currentMetrics
    }

    public func prepareText(engine: TextEngine): Unit {
        this.textPrepared = true
        match (this.textHook) {
            case Some(h) => h(engine)
            case None => ()
        }
    }

    public func pollEvents(timeoutMs: Int64): Array<PlatformEvent> {
        let out = this.events.toArray()
        this.events.clear()
        out
    }

    public func present(frame: PresentFrame): Unit {
        if (!this.disposed) {
            this.frames.add(frame)
        }
    }

    public func wakeup(): Unit {
        this.wakes += 1
    }

    public func nowMs(): Int64 {
        this.clock
    }

    public func dispose(): Unit {
        this.disposed = true
    }

    public func isDisposed(): Bool {
        this.disposed
    }

    public func updateSemantics(nodes: Array<SemanticsNode>): Unit {
        this.accessibilityMem.updateSemantics(nodes)
    }

    public func announce(text: String): Unit {
        this.accessibilityMem.announce(text)
    }

    public func supportsNativeAnnounce(): Bool {
        false
    }

    public func lastSemantics(): Array<SemanticsNode> {
        this.accessibilityMem.lastNodes
    }

    public func announcements(): Array<String> {
        this.accessibilityMem.announcements.toArray()
    }

    public func accessibilityUpdates(): Int64 {
        this.accessibilityMem.updateCount
    }

    public func readBytes(): Option<Array<Byte>> {
        match (this.clipBytes) {
            case Some(b) => Some(b.clone())
            case None => None
        }
    }

    public func writeBytes(bytes: Array<Byte>): Bool {
        if (this.disposed) { return false }
        this.clipBytes = Some(bytes.clone())
        true
    }

    public func startIme(cursorRect: Rect): Unit {
        this.imeStarts += 1
        this.lastImeRect = Some(cursorRect)
    }

    public func updateImeCursor(cursorRect: Rect): Unit {
        this.imeUpdates += 1
        this.lastImeRect = Some(cursorRect)
    }

    public func stopIme(): Unit {
        this.imeStops += 1
    }

    public func clipboardBytes(): Option<Array<Byte>> {
        match (this.clipBytes) {
            case Some(b) => Some(b.clone())
            case None => None
        }
    }

    public func imeRect(): Option<Rect> {
        this.lastImeRect
    }

    public func imeStarted(): Int64 { this.imeStarts }
    public func imeUpdated(): Int64 { this.imeUpdates }
    public func imeStopped(): Int64 { this.imeStops }

    public func wasTextPrepared(): Bool {
        this.textPrepared
    }

    public func push(event: PlatformEvent): Unit {
        this.events.add(event)
    }

    public func setMetrics(metrics: WindowMetrics, notify!: Bool = true): Unit {
        this.currentMetrics = metrics
        if (notify) {
            this.events.add(PlatformEvent.metricsChanged())
        }
    }

    public func setNow(ms: Int64): Unit {
        this.clock = ms
    }

    public func advance(ms: Int64): Unit {
        this.clock += ms
    }

    public func presented(): Array<PresentFrame> {
        this.frames.toArray()
    }

    public func presentCount(): Int64 {
        this.frames.size
    }

    public func lastPresented(): Option<PresentFrame> {
        if (this.frames.size == 0) {
            None
        } else {
            Some(this.frames[this.frames.size - 1])
        }
    }

    public func wakeupCount(): Int64 {
        this.wakes
    }
}
