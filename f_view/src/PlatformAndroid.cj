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
package fountain::f_view

@When[os == "Linux" && env == "android"]
import fountain::f_ui.runtime.SemanticsNode
import std.collection.ArrayList

@When[os == "Linux" && env == "android"]
import std.time.MonoTime
@When[os == "Linux" && env == "android"]
import std.sync.Mutex

@When[os == "Linux" && env == "android"]
import fountain::f_font.engine.TextEngine

@When[os == "Linux" && env == "android"]
import fountain::f_gfx.geom.Rect

@When[os == "Linux" && env == "android"]
import fountain::f_ui.layout.*

@When[os == "Linux" && env == "android"]
import fountain::f_view_core.events.*

@When[os == "Linux" && env == "android"]
import fountain::f_view_core.platform.*

@When[os == "Linux" && env == "android"]
@C
struct AndroidNativeWindowBuffer {
    var width: Int32 = 0
    var height: Int32 = 0
    var stride: Int32 = 0
    var format: Int32 = 0
    var bits: CPointer<Byte> = CPointer<Byte>()
    var reserved0: UInt32 = 0
    var reserved1: UInt32 = 0
    var reserved2: UInt32 = 0
    var reserved3: UInt32 = 0
    var reserved4: UInt32 = 0
    var reserved5: UInt32 = 0

    init() {}
}

@When[os == "Linux" && env == "android"]
foreign func ANativeWindow_fromSurface(env: CPointer<Byte>, surface: CPointer<Byte>): CPointer<Byte>

@When[os == "Linux" && env == "android"]
foreign func ANativeWindow_setBuffersGeometry(window: CPointer<Byte>, width: Int32, height: Int32,
    format: Int32): Int32

@When[os == "Linux" && env == "android"]
foreign func ANativeWindow_lock(window: CPointer<Byte>, buffer: CPointer<AndroidNativeWindowBuffer>,
    dirty: CPointer<Byte>): Int32

@When[os == "Linux" && env == "android"]
foreign func ANativeWindow_unlockAndPost(window: CPointer<Byte>): Int32

@When[os == "Linux" && env == "android"]
foreign func ANativeWindow_release(window: CPointer<Byte>): Unit

/** Android 触摸 action 到 f_view_core 指针类型编号：0=Move 1=Down 2=Up 3=Leave。 */
@When[os == "Linux" && env == "android"]
public func androidPointerKind(action: Int64): Int64 {
    match (action) {
        case 0 => 1 // ACTION_DOWN
        case 1 => 2 // ACTION_UP
        case 2 => 0 // ACTION_MOVE
        case 3 => 3 // ACTION_CANCEL
        case _ => -1
    }
}

@When[os == "Linux" && env == "android"]
public func androidKeyName(keyCode: Int64): String {
    match (keyCode) {
        case 66 => "Enter"
        case 61 => "Tab"
        case 67 => "Backspace"
        case 111 => "Escape"
        case 19 => "ArrowUp"
        case 20 => "ArrowDown"
        case 21 => "ArrowLeft"
        case 22 => "ArrowRight"
        case 62 => "Space"
        case _ =>
            if (keyCode >= 29 && keyCode <= 54) {
                String.fromUtf8([UInt8(keyCode - 29 + 97)])
            } else {
                ""
            }
    }
}

@When[os == "Linux" && env == "android"]
public struct AndroidModifiers {
    public let shift: Bool
    public let ctrl: Bool
    public let alt: Bool
    public let meta: Bool

    public init(shift!: Bool = false, ctrl!: Bool = false, alt!: Bool = false, meta!: Bool = false) {
        this.shift = shift
        this.ctrl = ctrl
        this.alt = alt
        this.meta = meta
    }
}

@When[os == "Linux" && env == "android"]
public func androidKeyModifiers(metaState: Int64): AndroidModifiers {
    AndroidModifiers(shift: (metaState & 1) != 0, ctrl: (metaState & 4096) != 0, alt: (metaState & 2) != 0,
        meta: (metaState & 65536) != 0)
}

/** JNI 导出入口的纯逻辑校验：触摸 down/up 转为 PlatformEvent。 */
@When[os == "Linux" && env == "android"]
public func androidTouchEvent(action: Int64, xPx: Float64, yPx: Float64): Option<PlatformEvent> {
    match (androidPointerKind(action)) {
        case 1 => Some(PlatformEvent.pointerDown(xPx, yPx, button: 0))
        case 2 => Some(PlatformEvent.pointerUp(xPx, yPx, button: 0))
        case 0 => Some(PlatformEvent.pointerMove(xPx, yPx))
        case 3 => Some(PlatformEvent.pointerLeave())
        case _ => None
    }
}

@When[os == "Linux" && env == "android"]
class AndroidEventBridge {
    let queued = ArrayList<PlatformEvent>()
    let lock = Mutex()
    var handlerCount: Int64 = 0

    init() {}

    func registerHandler(): Int64 {
        var n: Int64 = 0
        synchronized(this.lock) {
            this.handlerCount += 1
            n = this.handlerCount
        }
        n
    }

    func onPointer(action: Int64, xPx: Float64, yPx: Float64): Unit {
        match (androidTouchEvent(action, xPx, yPx)) {
            case Some(ev) =>
                synchronized(this.lock) {
                    this.queued.add(ev)
                }
            case None => ()
        }
    }

    func onKey(down: Bool, keyCode: Int64, metaState: Int64): Unit {
        let key = androidKeyName(keyCode)
        let m = androidKeyModifiers(metaState)
        synchronized(this.lock) {
            if (down) {
                this.queued.add(PlatformEvent.keyDown(key, shift: m.shift, ctrl: m.ctrl, alt: m.alt, meta: m.meta))
            } else {
                this.queued.add(PlatformEvent.keyUp(key, shift: m.shift, ctrl: m.ctrl, alt: m.alt, meta: m.meta))
            }
        }
    }

    func onMetrics(): Unit {
        synchronized(this.lock) {
            this.queued.add(PlatformEvent.metricsChanged())
        }
    }

    func onRedraw(): Unit {
        synchronized(this.lock) {
            this.queued.add(PlatformEvent.redrawRequested())
        }
    }

    func drain(): Array<PlatformEvent> {
        var out: Array<PlatformEvent> = []
        synchronized(this.lock) {
            out = this.queued.toArray()
            this.queued.clear()
        }
        out
    }
}

@When[os == "Linux" && env == "android"]
func createNativePlatformDriver(options: NativeOptions): PlatformDriver {
    NativePlatformDriver(options)
}

@When[os == "Linux" && env == "android"]
public class NativePlatformDriver <: PlatformDriver & PlatformClipboard & PlatformIme & PlatformAccessibility {
    let accessibilityMem = AccessibilityMemory()
    let options: NativeOptions
    let bridge = AndroidEventBridge()
    let origin: MonoTime = MonoTime.now()
    let surfaceLock = Mutex()
    var surfaceWindow: CPointer<Byte> = CPointer<Byte>()
    var currentMetrics: WindowMetrics
    var disposed: Bool = false
    var clipboardBytes: Option<Array<Byte>> = None
    var imeRect: Option<Rect> = None
    var imeStarts: Int64 = 0
    var imeStops: Int64 = 0

    public init(options: NativeOptions) {
        this.options = options
        this.currentMetrics = WindowMetrics(widthPx: options.widthPx, heightPx: options.heightPx)
    }

    /** 进程内剪贴板缓存（宿主可经 JNI 桥扩展为系统剪贴板）。 */
    public func readBytes(): Option<Array<Byte>> {
        match (this.clipboardBytes) {
            case Some(b) => Some(b.clone())
            case None => None
        }
    }

    public func writeBytes(bytes: Array<Byte>): Bool {
        if (this.disposed) { return false }
        this.clipboardBytes = Some(bytes.clone())
        true
    }

    public func startIme(cursorRect: Rect): Unit {
        this.imeStarts += 1
        this.imeRect = Some(cursorRect)
    }

    public func updateImeCursor(cursorRect: Rect): Unit {
        this.imeRect = Some(cursorRect)
    }

    public func stopIme(): Unit {
        this.imeStops += 1
        this.imeRect = None
    }

    public func imeStartCount(): Int64 {
        this.imeStarts
    }

    public func imeStopCount(): Int64 {
        this.imeStops
    }

    /** 绑定 / 更新 ANativeWindow（NativeActivity 的 onNativeWindowCreated 直接传入窗口指针；调用方负责持有引用）。 */
    public func attachSurface(surface: CPointer<Byte>): Unit {
        if (!surface.isNull()) {
            synchronized(this.surfaceLock) {
                this.surfaceWindow = surface
                unsafe { ANativeWindow_setBuffersGeometry(this.surfaceWindow, Int32(this.currentMetrics.widthPx),
                    Int32(this.currentMetrics.heightPx), 1) } // 1 = WINDOW_FORMAT_RGBA_8888
            }
        }
    }

    public func detachSurface(): Unit {
        synchronized(this.surfaceLock) {
            if (!this.surfaceWindow.isNull()) {
                unsafe { ANativeWindow_release(this.surfaceWindow) }
                this.surfaceWindow = CPointer<Byte>()
            }
        }
    }

    /** 请求下一帧强制重绘（窗口重建 / 尺寸变化后调用）。 */
    public func requestRedraw(): Unit {
        this.bridge.onRedraw()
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

    public func accessibilityMemory(): AccessibilityMemory {
        this.accessibilityMem
    }

    public func describe(): PlatformInfo {
        PlatformInfo(name: "android", supportsTouch: true, supportsIme: true, supportsClipboard: true)
    }

    public func initialMetrics(): WindowMetrics {
        this.currentMetrics
    }

    public func metrics(): WindowMetrics {
        this.currentMetrics
    }

    public func updateMetrics(widthPx: Int64, heightPx: Int64, dpr: Float64): Unit {
        this.currentMetrics = WindowMetrics(widthPx: widthPx, heightPx: heightPx, dpr: dpr)
        this.bridge.onMetrics()
    }

    public func prepareText(engine: TextEngine): Unit {
        for (ef in this.options.embeddedFonts) {
            try {
                engine.register(ef.bytes, ef.family)
            } catch (e: Exception) {
                ()
            }
        }
    }

    public func pollEvents(timeoutMs: Int64): Array<PlatformEvent> {
        let out = this.bridge.drain()
        if (out.size > 0 || timeoutMs <= 0) {
            return out
        }
        sleep(timeoutMs * Duration.millisecond)
        this.bridge.drain()
    }

    public func onPointer(action: Int64, xPx: Float64, yPx: Float64): Unit {
        this.bridge.onPointer(action, xPx, yPx)
    }

    public func onKey(down: Bool, keyCode: Int64, metaState: Int64): Unit {
        this.bridge.onKey(down, keyCode, metaState)
    }

    public func present(frame: PresentFrame): Unit {
        if (this.disposed) {
            return
        }
        synchronized(this.surfaceLock) {
            if (this.surfaceWindow.isNull()) {
                return
            }
            var buf = AndroidNativeWindowBuffer()
            if (unsafe { ANativeWindow_lock(this.surfaceWindow, inout buf, CPointer<Byte>()) } != 0) {
                return
            }
            let pixels = frame.bitmap.pixels
            let w = if (buf.width < 0) { 0 } else { Int64(buf.width) }
            let h = if (buf.height < 0) { 0 } else { Int64(buf.height) }
            let pitch = Int64(buf.stride) * 4
            let srcW = frame.bitmap.width
            let srcH = frame.bitmap.height
            let maxW = if (w < srcW) { w } else { srcW }
            let maxH = if (h < srcH) { h } else { srcH }
            unsafe {
                for (y in 0..maxH) {
                    let srcRow = y * srcW * 4
                    let dstRow = y * pitch
                    for (x in 0..(maxW * 4)) {
                        buf.bits.write(dstRow + x, pixels[srcRow + x])
                    }
                }
                ANativeWindow_unlockAndPost(this.surfaceWindow)
            }
        }
    }

    public func wakeup(): Unit {}

    public func nowMs(): Int64 {
        (MonoTime.now() - this.origin).toNanoseconds() / 1_000_000
    }

    public func dispose(): Unit {
        if (!this.disposed) {
            this.disposed = true
            this.detachSurface()
        }
    }
}
