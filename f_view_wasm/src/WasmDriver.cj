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
package fountain::f_view_wasm

import fountain::f_ui.runtime.SemanticsNode
import std.collection.ArrayList
import fountain::f_font.engine.TextEngine
import fountain::f_gfx.geom.Rect
import fountain::f_ui.layout.*
import fountain::f_view_core.events.*
import fountain::f_view_core.platform.*

public class WasmFont {
    public let family: String
    public let bytes: Array<Byte>

    public init(family!: String, bytes!: Array<Byte>) {
        this.family = family
        this.bytes = bytes
    }
}

public class WasmDriverOptions {
    public let widthPx: Int64
    public let heightPx: Int64
    public let dpr: Float64
    public let fontScale: Float64
    public let fonts: Array<WasmFont>
    public let fontFamilies: Array<String>

    public init(widthPx!: Int64 = 800, heightPx!: Int64 = 600, dpr!: Float64 = 1.0,
        fontScale!: Float64 = 1.0, fonts!: Array<WasmFont> = [], fontFamilies!: Array<String> = []) {
        this.widthPx = widthPx
        this.heightPx = heightPx
        this.dpr = dpr
        this.fontScale = fontScale
        this.fonts = fonts
        this.fontFamilies = fontFamilies
    }
}

/** wasm 平台驱动：Canvas/宿主操作全部经 WasmHost，事件经 DOM 桥入队。 */
public class WasmPlatformDriver <: PlatformDriver & PlatformClipboard & PlatformIme & PlatformAccessibility {
    let accessibilityMem = AccessibilityMemory()
    let host: WasmHost
    let options: WasmDriverOptions
    let queue = ArrayList<PlatformEvent>()
    var currentMetrics: WindowMetrics
    var disposed: Bool = false
    var imeRect: Option<Rect> = None
    var imeStarts: Int64 = 0
    var imeStops: Int64 = 0

    public init(host: WasmHost, options!: WasmDriverOptions = WasmDriverOptions()) {
        if (options.widthPx <= 0 || options.heightPx <= 0 || options.dpr <= 0.0 || options.fontScale <= 0.0) {
            throw UiException(InvalidArgument, "wasm 度量参数必须为正")
        }
        this.host = host
        this.options = options
        this.currentMetrics = WindowMetrics(widthPx: options.widthPx, heightPx: options.heightPx,
            dpr: options.dpr, fontScale: options.fontScale)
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
            sb.append("|")
            sb.append(if (n.enabled) { "1" } else { "0" })
            sb.append("|")
            sb.append(if (n.focused) { "1" } else { "0" })
            sb.append("|")
            sb.append("${n.bounds.x},${n.bounds.y},${n.bounds.width},${n.bounds.height}")
            sb.append("\n")
        }
        this.host.updateAccessibility(sb.toString())
    }

    public func announce(text: String): Unit {
        this.accessibilityMem.announce(text)
        this.accessibilityMem.recordNativeAnnounce()
        this.host.announceAccessibility(text)
    }

    public func supportsNativeAnnounce(): Bool {
        true
    }

    public func accessibilityMemory(): AccessibilityMemory {
        this.accessibilityMem
    }

    public func describe(): PlatformInfo {
        PlatformInfo(name: "wasm", supportsIme: true, supportsClipboard: true, supportsTouch: true)
    }

    /** 剪贴板经宿主（JS navigator.clipboard 或内存替身）。 */
    public func readBytes(): Option<Array<Byte>> {
        if (this.disposed) { return None }
        this.host.readClipboardBytes()
    }

    public func writeBytes(bytes: Array<Byte>): Bool {
        if (this.disposed) { return false }
        this.host.writeClipboardBytes(bytes)
    }

    /** 浏览器 IME：由 JS 隐藏输入框 composition 事件驱动，Cangjie 侧记录光标矩形。 */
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

    public func initialMetrics(): WindowMetrics {
        this.currentMetrics
    }

    public func metrics(): WindowMetrics {
        this.currentMetrics
    }

    /** 宿主 resize/DPR 变化：更新度量并可选入队 MetricsChanged。 */
    public func configureMetrics(metrics: WindowMetrics, notify!: Bool = true): Unit {
        this.currentMetrics = metrics
        if (notify) {
            this.queue.add(PlatformEvent.metricsChanged())
        }
    }

    public func prepareText(engine: TextEngine): Unit {
        for (f in this.options.fonts) {
            try {
                engine.register(f.bytes, f.family)
            } catch (e: Exception) {
                ()
            }
        }
        for (family in this.options.fontFamilies) {
            match (this.host.loadFont(family)) {
                case Some(bytes) =>
                    try {
                        engine.register(bytes, family)
                    } catch (e: Exception) {
                        ()
                    }
                case None => ()
            }
        }
    }

    public func pollEvents(timeoutMs: Int64): Array<PlatformEvent> {
        let out = this.queue.toArray()
        this.queue.clear()
        out
    }

    public func present(frame: PresentFrame): Unit {
        if (this.disposed) {
            return
        }
        let rgba = Array<Byte>(Int64(frame.bitmap.pixels.size), repeat: 0)
        for (i in 0..rgba.size) {
            rgba[i] = frame.bitmap.pixels[i]
        }
        this.host.present(frame.widthPx, frame.heightPx, rgba, frame.generation)
    }

    public func wakeup(): Unit {
        if (!this.disposed) {
            this.host.wakeup()
        }
    }

    public func nowMs(): Int64 {
        this.host.nowMs()
    }

    public func dispose(): Unit {
        if (!this.disposed) {
            this.disposed = true
            this.queue.clear()
        }
    }

    public func pushEvent(ev: PlatformEvent): Unit {
        if (!this.disposed) {
            this.queue.add(ev)
        }
    }

    public func onPointer(kind: Int64, xPx: Float64, yPx: Float64, button!: Int64 = 0): Unit {
        match (WasmEventCodec.pointer(kind, xPx, yPx, button)) {
            case Some(ev) => this.pushEvent(ev)
            case None => ()
        }
    }

    public func onWheel(xPx: Float64, yPx: Float64, deltaX: Float64, deltaY: Float64): Unit {
        this.pushEvent(WasmEventCodec.wheel(xPx, yPx, deltaX, deltaY))
    }

    public func onKey(down: Bool, key: String, shift!: Bool = false, ctrl!: Bool = false, alt!: Bool = false,
        meta!: Bool = false): Unit {
        this.pushEvent(WasmEventCodec.key(down, WasmEventCodec.normalizeDomKey(key), shift, ctrl, alt, meta))
    }

    public func onFocus(focused: Bool): Unit {
        this.pushEvent(WasmEventCodec.focus(focused))
    }

    public func onClose(): Unit {
        this.pushEvent(WasmEventCodec.close())
    }

    public func onImePreedit(text: String, caret!: Int64 = 0): Unit {
        this.pushEvent(WasmEventCodec.imePreedit(text, caret))
    }

    public func onImeCommit(text: String): Unit {
        this.pushEvent(WasmEventCodec.imeCommit(text))
    }

    public func onImeCancel(): Unit {
        this.pushEvent(WasmEventCodec.imeCancel())
    }
}
