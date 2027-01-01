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

@When[fview_watchos == "1"]
import fountain::f_ui.runtime.SemanticsNode
import std.collection.ArrayList

@When[fview_watchos == "1"]
import std.time.MonoTime

@When[fview_watchos == "1"]
import fountain::f_font.engine.TextEngine

@When[fview_watchos == "1"]
import fountain::f_ui.layout.*

@When[fview_watchos == "1"]
import fountain::f_view_core.events.*

@When[fview_watchos == "1"]
import fountain::f_view_core.platform.*

@When[fview_watchos == "1"]
@C
struct WatchShimEvent {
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

@When[fview_watchos == "1"]
foreign func fv_watch_create(title: CPointer<Byte>, width: Int32, height: Int32): CPointer<Byte>

@When[fview_watchos == "1"]
foreign func fv_watch_destroy(handle: CPointer<Byte>): Unit

@When[fview_watchos == "1"]
foreign func fv_watch_present(handle: CPointer<Byte>, rgba: CPointer<Byte>, width: Int32, height: Int32): Unit

@When[fview_watchos == "1"]
foreign func fv_watch_metrics(handle: CPointer<Byte>, out: CPointer<Float64>): Unit

@When[fview_watchos == "1"]
foreign func fv_watch_wakeup(handle: CPointer<Byte>): Unit

@When[fview_watchos == "1"]
foreign func fv_watch_poll_event(handle: CPointer<Byte>, out: CPointer<WatchShimEvent>): Int32

@When[fview_watchos == "1"]
foreign func fv_watch_push_crown(handle: CPointer<Byte>, delta: Float64): Unit

@When[fview_watchos == "1"]
foreign func fv_watch_push_tap(handle: CPointer<Byte>, x: Float64, y: Float64): Unit

@When[fview_watchos == "1"]
foreign func fv_watch_is_available(): Int32

/** Digital Crown 旋转增量（每格约 0.1 圈）映射为滚轮增量；限制单次幅度。 */
@When[fview_watchos == "1"]
public func watchCrownDeltaToScroll(delta: Float64): Float64 {
    if (delta > 10.0) { 10.0 } else if (delta < -10.0) { -10.0 } else { delta }
}

@When[fview_watchos == "1"]
public func watchPressedKeyName(code: Int64): String {
    match (code) {
        case 0 => "Enter"
        case 1 => "Escape"
        case _ => ""
    }
}

@When[fview_watchos == "1"]
public func watchMetricsFromArray(values: Array<Float64>): WindowMetrics {
    let w = if (values[0] > 0.0) { Int64(values[0]) } else { 176 }
    let h = if (values[1] > 0.0) { Int64(values[1]) } else { 220 }
    let dpr = if (values[2] > 0.0) { values[2] } else { 2.0 }
    let fs = if (values[7] > 0.0) { values[7] } else { 1.0 }
    WindowMetrics(widthPx: w, heightPx: h, dpr: dpr, fontScale: fs,
        safeArea: Insets(top: values[3], right: values[4], bottom: values[5], left: values[6]))
}

@When[fview_watchos == "1"]
func createNativePlatformDriver(options: NativeOptions): PlatformDriver {
    NativePlatformDriver(options)
}

@When[fview_watchos == "1"]
public class NativePlatformDriver <: PlatformDriver & PlatformAccessibility {
    let accessibilityMem = AccessibilityMemory()
    let options: NativeOptions
    let handle: CPointer<Byte>
    let origin: MonoTime = MonoTime.now()
    let queued = ArrayList<PlatformEvent>()
    var currentMetrics: WindowMetrics
    var disposed: Bool = false

    public init(options: NativeOptions) {
        this.options = options
        let titleBytes = Array<Byte>(options.title.size + 1, repeat: 0)
        let src = options.title.toArray()
        for (i in 0..src.size) {
            titleBytes[i] = src[i]
        }
        let h = unsafe {
            let th = acquireArrayRawData<Byte>(titleBytes)
            let p = fv_watch_create(th.pointer, Int32(options.widthPx), Int32(options.heightPx))
            releaseArrayRawData(th)
            p
        }
        if (h.isNull()) {
            throw UiException(InvalidArgument, "fv_watch_create 失败")
        }
        this.handle = h
        let out = Array<Float64>(8, repeat: 0.0)
        unsafe {
            let oh = acquireArrayRawData<Float64>(out)
            fv_watch_metrics(h, oh.pointer)
            releaseArrayRawData(oh)
        }
        this.currentMetrics = watchMetricsFromArray(out)
    }

    public static func isAvailable(): Bool {
        unsafe { fv_watch_is_available() != 0 }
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
        PlatformInfo(name: "watchos", supportsTouch: true, supportsClipboard: false, supportsIme: false)
    }

    public func initialMetrics(): WindowMetrics {
        this.currentMetrics
    }

    public func metrics(): WindowMetrics {
        this.currentMetrics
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
        if (!this.disposed) {
            var ev = WatchShimEvent()
            unsafe {
                while (fv_watch_poll_event(this.handle, inout ev) != 0) {
                    this.enqueue(ev)
                }
            }
        }
        let out = this.queued.toArray()
        this.queued.clear()
        out
    }

    func enqueue(ev: WatchShimEvent): Unit {
        let kind = ev.kind
        if (kind == 1) {
            this.queued.add(PlatformEvent.pointerMove(ev.x, ev.y))
        } else if (kind == 2) {
            this.queued.add(PlatformEvent.pointerDown(ev.x, ev.y, button: 0))
        } else if (kind == 3) {
            this.queued.add(PlatformEvent.pointerUp(ev.x, ev.y, button: 0))
        } else if (kind == 4) {
            this.queued.add(PlatformEvent.pointerLeave())
        } else if (kind == 5) {
            this.queued.add(PlatformEvent.wheel(ev.x, ev.y, deltaX: 0.0,
                deltaY: watchCrownDeltaToScroll(ev.dy)))
        } else if (kind == 6) {
            this.queued.add(PlatformEvent.keyDown(watchPressedKeyName(ev.code)))
        } else if (kind == 7) {
            this.queued.add(PlatformEvent.keyUp(watchPressedKeyName(ev.code)))
        } else if (kind == 8) {
            if (ev.w > 0.0 && ev.h > 0.0) {
                this.currentMetrics = this.currentMetrics.withSize(Int64(ev.w), Int64(ev.h))
                this.queued.add(PlatformEvent.metricsChanged())
            }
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
            fv_watch_present(this.handle, h.pointer, Int32(frame.widthPx), Int32(frame.heightPx))
            releaseArrayRawData(h)
        }
    }

    public func pushCrown(delta: Float64): Unit {
        if (!this.disposed) {
            unsafe { fv_watch_push_crown(this.handle, delta) }
        }
    }

    public func pushTap(x: Float64, y: Float64): Unit {
        if (!this.disposed) {
            unsafe { fv_watch_push_tap(this.handle, x, y) }
        }
    }

    public func wakeup(): Unit {
        if (!this.disposed) {
            unsafe { fv_watch_wakeup(this.handle) }
        }
    }

    public func nowMs(): Int64 {
        (MonoTime.now() - this.origin).toNanoseconds() / 1_000_000
    }

    public func dispose(): Unit {
        if (!this.disposed) {
            this.disposed = true
            unsafe { fv_watch_destroy(this.handle) }
        }
    }
}
