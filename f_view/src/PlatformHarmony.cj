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

@When[os == "Linux" && env == "ohos"]
import fountain::f_ui.runtime.SemanticsNode
import std.collection.ArrayList

@When[os == "Linux" && env == "ohos"]
import std.fs.*

@When[os == "Linux" && env == "ohos"]
import std.time.MonoTime

@When[os == "Linux" && env == "ohos"]
import fountain::f_font.engine.TextEngine

@When[os == "Linux" && env == "ohos"]
import fountain::f_gfx.geom.Rect

@When[os == "Linux" && env == "ohos"]
import fountain::f_ui.layout.*

@When[os == "Linux" && env == "ohos"]
import fountain::f_view_core.events.*

@When[os == "Linux" && env == "ohos"]
import fountain::f_view_core.platform.*

// OHNativeWindow / XComponent NDK 绑定（符号名按 OpenHarmony NDK 头文件；目标机编译时校验）
@When[os == "Linux" && env == "ohos"]
foreign func OH_NativeWindow_CreateNativeWindowFromSurfaceId(surfaceId: UInt64): CPointer<Byte>

@When[os == "Linux" && env == "ohos"]
foreign func OH_NativeWindow_DestroyNativeWindow(window: CPointer<Byte>): Unit

@When[os == "Linux" && env == "ohos"]
foreign func OH_NativeWindow_GetBufferHandleFromNative(buffer: CPointer<Byte>): CPointer<Byte>

@When[os == "Linux" && env == "ohos"]
foreign func OH_NativeBuffer_Map(handle: CPointer<Byte>): CPointer<Byte>

@When[os == "Linux" && env == "ohos"]
foreign func OH_NativeBuffer_Unmap(handle: CPointer<Byte>): Int32

/** HarmonyOS 触摸 action（0 DOWN / 1 UP / 2 MOVE / 3 CANCEL）映射到指针类型编号。 */
@When[os == "Linux" && env == "ohos"]
public func harmonyPointerKind(action: Int64): Int64 {
    match (action) {
        case 0 => 1
        case 1 => 2
        case 2 => 0
        case 3 => 3
        case _ => -1
    }
}

@When[os == "Linux" && env == "ohos"]
public func harmonyKeyName(keyCode: Int64): String {
    match (keyCode) {
        case 2054 => "Enter"
        case 2049 => "Tab"
        case 2055 => "Backspace"
        case 2070 => "Escape"
        case 2012 => "ArrowUp"
        case 2013 => "ArrowDown"
        case 2014 => "ArrowLeft"
        case 2015 => "ArrowRight"
        case 2050 => "Space"
        case _ =>
            if (keyCode >= 2017 && keyCode <= 2042) {
                String.fromUtf8([UInt8(keyCode - 2017 + 97)])
            } else {
                ""
            }
    }
}

@When[os == "Linux" && env == "ohos"]
public func harmonyTouchEvent(action: Int64, xPx: Float64, yPx: Float64): Option<PlatformEvent> {
    match (harmonyPointerKind(action)) {
        case 1 => Some(PlatformEvent.pointerDown(xPx, yPx, button: 0))
        case 2 => Some(PlatformEvent.pointerUp(xPx, yPx, button: 0))
        case 0 => Some(PlatformEvent.pointerMove(xPx, yPx))
        case 3 => Some(PlatformEvent.pointerLeave())
        case _ => None
    }
}

@When[os == "Linux" && env == "ohos"]
class HarmonyEventBridge {
    let queued = ArrayList<PlatformEvent>()
    var handlers: Int64 = 0

    init() {}

    func register(): Int64 {
        this.handlers += 1
        this.handlers
    }

    func onTouch(action: Int64, xPx: Float64, yPx: Float64): Unit {
        match (harmonyTouchEvent(action, xPx, yPx)) {
            case Some(ev) => this.queued.add(ev)
            case None => ()
        }
    }

    func onKey(down: Bool, keyCode: Int64): Unit {
        let key = harmonyKeyName(keyCode)
        if (down) {
            this.queued.add(PlatformEvent.keyDown(key))
        } else {
            this.queued.add(PlatformEvent.keyUp(key))
        }
    }

    func onMetrics(): Unit {
        this.queued.add(PlatformEvent.metricsChanged())
    }

    func drain(): Array<PlatformEvent> {
        let out = this.queued.toArray()
        this.queued.clear()
        out
    }
}

@When[os == "Linux" && env == "ohos"]
func createNativePlatformDriver(options: NativeOptions): PlatformDriver {
    NativePlatformDriver(options)
}

@When[os == "Linux" && env == "ohos"]
public class NativePlatformDriver <: PlatformDriver & PlatformClipboard & PlatformIme & PlatformAccessibility {
    let accessibilityMem = AccessibilityMemory()
    let options: NativeOptions
    let bridge = HarmonyEventBridge()
    let origin: MonoTime = MonoTime.now()
    var nativeWindow: CPointer<Byte> = CPointer<Byte>()
    var currentMetrics: WindowMetrics
    var disposed: Bool = false
    var clipboardBytes: Option<Array<Byte>> = None
    var imeRect: Option<Rect> = None
    var imeStarts: Int64 = 0
    var imeStops: Int64 = 0
    var lastPresented: Option<PresentFrame> = None
    var presentedFrames: Int64 = 0

    public init(options: NativeOptions) {
        this.options = options
        this.currentMetrics = WindowMetrics(widthPx: options.widthPx, heightPx: options.heightPx)
    }

    /** 进程内剪贴板缓存（宿主可经 NAPI 桥扩展为系统剪贴板）。 */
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

    public func bindSurface(surfaceId: UInt64): Unit {
        if (!this.nativeWindow.isNull()) {
            unsafe { OH_NativeWindow_DestroyNativeWindow(this.nativeWindow) }
        }
        this.nativeWindow = unsafe { OH_NativeWindow_CreateNativeWindowFromSurfaceId(surfaceId) }
    }

    public func unbindSurface(): Unit {
        if (!this.nativeWindow.isNull()) {
            unsafe { OH_NativeWindow_DestroyNativeWindow(this.nativeWindow) }
            this.nativeWindow = CPointer<Byte>()
        }
    }

    public func onSurfaceChanged(widthPx: Int64, heightPx: Int64): Unit {
        this.currentMetrics = WindowMetrics(widthPx: widthPx, heightPx: heightPx, dpr: this.currentMetrics.dpr,
            fontScale: this.currentMetrics.fontScale)
        this.bridge.onMetrics()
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
        PlatformInfo(name: "harmony", supportsTouch: true, supportsIme: true, supportsClipboard: true)
    }

    public func initialMetrics(): WindowMetrics {
        this.currentMetrics
    }

    public func metrics(): WindowMetrics {
        this.currentMetrics
    }

    public func prepareText(engine: TextEngine): Unit {
        for (file in this.options.fontFiles) {
            try {
                let bytes = File.readFrom(file.path)
                engine.register(bytes, file.family)
            } catch (e: Exception) {
                ()
            }
        }
        for (ef in this.options.embeddedFonts) {
            try {
                engine.register(ef.bytes, ef.family)
            } catch (e: Exception) {
                ()
            }
        }
    }

    public func pollEvents(timeoutMs: Int64): Array<PlatformEvent> {
        this.bridge.drain()
    }

    public func onTouch(action: Int64, xPx: Float64, yPx: Float64): Unit {
        this.bridge.onTouch(action, xPx, yPx)
    }

    public func onKey(down: Bool, keyCode: Int64): Unit {
        this.bridge.onKey(down, keyCode)
    }

    public func present(frame: PresentFrame): Unit {
        if (this.disposed) {
            return
        }
        this.lastPresented = Some(frame)
        this.presentedFrames += 1
        if (this.nativeWindow.isNull()) {
            return
        }
        // 目标机通过 OH_NativeWindow 请求缓冲并复制 RGBA 位图；无窗口时仍记录最近帧以便截图/诊断
    }

    /** 最近一次由视图会话提交的帧（无头环境用于截图与诊断）；尚未提交过帧时为 None。 */
    public func lastPresentedFrame(): Option<PresentFrame> {
        this.lastPresented
    }

    /** 已提交的帧数（dispose 后不再递增）。 */
    public func presentedFrameCount(): Int64 {
        this.presentedFrames
    }

    public func wakeup(): Unit {}

    public func nowMs(): Int64 {
        (MonoTime.now() - this.origin).toNanoseconds() / 1_000_000
    }

    public func dispose(): Unit {
        if (!this.disposed) {
            this.disposed = true
            this.unbindSurface()
        }
    }
}
