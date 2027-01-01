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

@When[os == "macOS"]
import fountain::f_ui.runtime.SemanticsNode
import std.collection.ArrayList

@When[os == "macOS"]
import std.fs.*

@When[os == "macOS"]
import std.time.MonoTime

@When[os == "macOS"]
import fountain::f_font.engine.TextEngine

@When[os == "macOS"]
import fountain::f_gfx.geom.Rect

@When[os == "macOS"]
import fountain::f_ui.layout.*

@When[os == "macOS"]
import fountain::f_view_core.events.*

@When[os == "macOS"]
import fountain::f_view_core.platform.*

@When[os == "macOS"]
@C
struct MacShimEvent {
    var kind: Int64 = 0
    var x: Float64 = 0.0
    var y: Float64 = 0.0
    var dx: Float64 = 0.0
    var dy: Float64 = 0.0
    var w: Float64 = 0.0
    var h: Float64 = 0.0
    var dpr: Float64 = 1.0
    var code: Int64 = 0
    var button: Int32 = 0
    var shift: Int32 = 0
    var ctrl: Int32 = 0
    var alt: Int32 = 0
    var meta: Int32 = 0
    var focused: Int32 = 0

    init() {}
}

@When[os == "macOS"]
foreign func fv_macos_create(title: CPointer<Byte>, width: Int32, height: Int32): CPointer<Byte>

@When[os == "macOS"]
foreign func fv_macos_destroy(handle: CPointer<Byte>): Unit

@When[os == "macOS"]
foreign func fv_macos_present(handle: CPointer<Byte>, rgba: CPointer<Byte>, width: Int32, height: Int32): Unit

@When[os == "macOS"]
foreign func fv_macos_metrics(handle: CPointer<Byte>, out: CPointer<Float64>): Unit

@When[os == "macOS"]
foreign func fv_macos_wakeup(handle: CPointer<Byte>): Unit

@When[os == "macOS"]
foreign func fv_macos_poll_event(handle: CPointer<Byte>, out: CPointer<MacShimEvent>): Int32

@When[os == "macOS"]
foreign func fv_macos_is_available(): Int32

@When[os == "macOS"]
foreign func fv_macos_clipboard_write(bytes: CPointer<Byte>, len: Int32): Int32

@When[os == "macOS"]
foreign func fv_macos_clipboard_read(outLen: CPointer<Int32>): CPointer<Byte>

@When[os == "macOS"]
foreign func fv_macos_clipboard_free(ptr: CPointer<Byte>): Unit

@When[os == "macOS"]
foreign func fv_macos_a11y_update(handle: CPointer<Byte>, tree: CPointer<Byte>): Unit

@When[os == "macOS"]
foreign func fv_macos_a11y_announce(handle: CPointer<Byte>, text: CPointer<Byte>): Unit


@When[os == "macOS"]
public func macKeyName(keyCode: Int64): String {
    match (keyCode) {
        case 36 => "Enter"
        case 48 => "Tab"
        case 51 => "Backspace"
        case 53 => "Escape"
        case 49 => "Space"
        case 123 => "ArrowLeft"
        case 124 => "ArrowRight"
        case 125 => "ArrowDown"
        case 126 => "ArrowUp"
        case 0 => "a"
        case 11 => "b"
        case 8 => "c"
        case 2 => "d"
        case 14 => "e"
        case 3 => "f"
        case 5 => "g"
        case 4 => "h"
        case 34 => "i"
        case 38 => "j"
        case 40 => "k"
        case 37 => "l"
        case 46 => "m"
        case 45 => "n"
        case 31 => "o"
        case 35 => "p"
        case 12 => "q"
        case 15 => "r"
        case 1 => "s"
        case 17 => "t"
        case 32 => "u"
        case 9 => "v"
        case 13 => "w"
        case 7 => "x"
        case 16 => "y"
        case 6 => "z"
        case _ => ""
    }
}

@When[os == "macOS"]
func createNativePlatformDriver(options: NativeOptions): PlatformDriver {
    NativePlatformDriver(options)
}

@When[os == "macOS"]
public class NativePlatformDriver <: PlatformDriver & PlatformClipboard & PlatformIme & PlatformAccessibility {
    let accessibilityMem = AccessibilityMemory()
    let options: NativeOptions
    let handle: CPointer<Byte>
    let origin: MonoTime = MonoTime.now()
    let queued = ArrayList<PlatformEvent>()
    var currentMetrics: WindowMetrics
    var disposed: Bool = false
    var imeRect: Option<Rect> = None
    var imeStarts: Int64 = 0
    var imeStops: Int64 = 0
    var nativeNotifyCount: Int64 = 0

    public init(options: NativeOptions) {
        this.options = options
        let titleBytes = Array<Byte>(options.title.size + 1, repeat: 0)
        let src = options.title.toArray()
        for (i in 0..src.size) {
            titleBytes[i] = src[i]
        }
        let h = unsafe {
            let th = acquireArrayRawData<Byte>(titleBytes)
            let p = fv_macos_create(th.pointer, Int32(options.widthPx), Int32(options.heightPx))
            releaseArrayRawData(th)
            p
        }
        if (h.isNull()) {
            throw UiException(InvalidArgument, "fv_macos_create 失败")
        }
        this.handle = h
        let out = Array<Float64>(3, repeat: 0.0)
        unsafe {
            let oh = acquireArrayRawData<Float64>(out)
            fv_macos_metrics(h, oh.pointer)
            releaseArrayRawData(oh)
        }
        let dpr = if (out[2] > 0.0) { out[2] } else { 1.0 }
        this.currentMetrics = WindowMetrics(widthPx: if (out[0] > 0.0) { Int64(out[0]) } else { options.widthPx },
            heightPx: if (out[1] > 0.0) { Int64(out[1]) } else { options.heightPx }, dpr: dpr)
    }

    public static func isAvailable(): Bool {
        unsafe { fv_macos_is_available() != 0 }
    }

    public func updateSemantics(nodes: Array<SemanticsNode>): Unit {
        this.accessibilityMem.updateSemantics(nodes)
        this.accessibilityMem.recordNativeUpdate()
        let sb = StringBuilder()
        for (n in nodes) {
            sb.append(n.id)
            sb.append("|")
            sb.append(n.role)
            sb.append("|")
            sb.append(n.label)
            sb.append("|")
            sb.append(n.value)
            sb.append("\n")
        }
        let bytes = Array<Byte>(sb.toString().size + 1, repeat: 0)
        let src = sb.toString().toArray()
        for (i in 0..src.size) { bytes[i] = src[i] }
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            fv_macos_a11y_update(this.handle, h.pointer)
            releaseArrayRawData(h)
        }
        this.nativeNotifyCount += 1
    }

    public func announce(text: String): Unit {
        this.accessibilityMem.announce(text)
        this.accessibilityMem.recordNativeAnnounce()
        let bytes = Array<Byte>(text.size + 1, repeat: 0)
        let src = text.toArray()
        for (i in 0..src.size) { bytes[i] = src[i] }
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            fv_macos_a11y_announce(this.handle, h.pointer)
            releaseArrayRawData(h)
        }
        this.nativeNotifyCount += 1
    }

    public func supportsNativeAnnounce(): Bool {
        true
    }

    public func nativeNotifyCountValue(): Int64 {
        this.nativeNotifyCount
    }

    public func accessibilityMemory(): AccessibilityMemory {
        this.accessibilityMem
    }

    public func describe(): PlatformInfo {
        PlatformInfo(name: "macos", supportsIme: true, supportsClipboard: true)
    }

    // ---- 剪贴板：经薄垫片调用 NSPasteboard（目标机编译验证） ----
    public func readBytes(): Option<Array<Byte>> {
        if (this.disposed) { return None }
        var len: Int32 = 0
        let ptr = unsafe { fv_macos_clipboard_read(inout len) }
        if (ptr.isNull() || len <= 0) {
            if (!ptr.isNull()) { unsafe { fv_macos_clipboard_free(ptr) } }
            return None
        }
        let out = Array<Byte>(Int64(len), repeat: 0u8)
        for (i in 0..Int64(len)) {
            out[i] = unsafe { ptr.read(i) }
        }
        unsafe { fv_macos_clipboard_free(ptr) }
        Some(out)
    }

    public func writeBytes(bytes: Array<Byte>): Bool {
        if (this.disposed) { return false }
        unsafe {
            let h = acquireArrayRawData<Byte>(bytes)
            let ok = fv_macos_clipboard_write(h.pointer, Int32(bytes.size))
            releaseArrayRawData(h)
            ok != 0
        }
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

    public func initialMetrics(): WindowMetrics {
        this.currentMetrics
    }

    public func metrics(): WindowMetrics {
        this.currentMetrics
    }

    public func prepareText(engine: TextEngine): Unit {
        for (file in this.options.fontFiles) {
            try {
                engine.register(File.readFrom(file.path), file.family)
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
        if (!this.disposed) {
            var ev = MacShimEvent()
            unsafe {
                while (fv_macos_poll_event(this.handle, inout ev) != 0) {
                    this.enqueue(ev)
                }
            }
        }
        let out = this.queued.toArray()
        this.queued.clear()
        out
    }

    func enqueue(ev: MacShimEvent): Unit {
        let kind = ev.kind
        if (kind == 1) {
            this.queued.add(PlatformEvent.pointerMove(ev.x, ev.y))
        } else if (kind == 2 || kind == 3) {
            let b = Int64(ev.button)
            if (kind == 2) { this.queued.add(PlatformEvent.pointerDown(ev.x, ev.y, button: b))
            } else { this.queued.add(PlatformEvent.pointerUp(ev.x, ev.y, button: b)) }
        } else if (kind == 4) {
            this.queued.add(PlatformEvent.pointerLeave())
        } else if (kind == 5) {
            this.queued.add(PlatformEvent.wheel(ev.x, ev.y, deltaX: ev.dx, deltaY: ev.dy))
        } else if (kind == 6 || kind == 7) {
            let key = macKeyName(ev.code)
            let text = if (key == "Space") { " " } else if (key.size == 1) { key } else { "" }
            if (kind == 6) {
                this.queued.add(PlatformEvent.keyDown(key, text: text, shift: ev.shift != 0, ctrl: ev.ctrl != 0,
                    alt: ev.alt != 0, meta: ev.meta != 0))
            } else {
                this.queued.add(PlatformEvent.keyUp(key, shift: ev.shift != 0, ctrl: ev.ctrl != 0,
                    alt: ev.alt != 0, meta: ev.meta != 0))
            }
        } else if (kind == 8) {
            if (ev.w > 0.0 && ev.h > 0.0) {
                this.currentMetrics = this.currentMetrics.withSize(Int64(ev.w), Int64(ev.h))
                this.queued.add(PlatformEvent.metricsChanged())
            }
        } else if (kind == 9) {
            this.queued.add(PlatformEvent.focusChanged(ev.focused != 0))
        } else if (kind == 10) {
            this.queued.add(PlatformEvent.closeRequested())
        }
    }

    public func present(frame: PresentFrame): Unit {
        if (this.disposed) {
            return
        }
        let pixels = frame.bitmap.pixels
        unsafe {
            let h = acquireArrayRawData<Byte>(pixels)
            fv_macos_present(this.handle, h.pointer, Int32(frame.widthPx), Int32(frame.heightPx))
            releaseArrayRawData(h)
        }
    }

    public func wakeup(): Unit {
        if (!this.disposed) {
            unsafe { fv_macos_wakeup(this.handle) }
        }
    }

    public func nowMs(): Int64 {
        (MonoTime.now() - this.origin).toNanoseconds() / 1_000_000
    }

    public func dispose(): Unit {
        if (!this.disposed) {
            this.disposed = true
            unsafe { fv_macos_destroy(this.handle) }
        }
    }
}
