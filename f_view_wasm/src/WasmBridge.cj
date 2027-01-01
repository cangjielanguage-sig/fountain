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

import std.collection.{ArrayList, HashMap}
import fountain::f_view_core.events.*

/** JS 胶水与 Cangjie 侧共享的事件类型编号。 */
public class WasmEventKind {
    public static let POINTER_MOVE: Int64 = 0
    public static let POINTER_DOWN: Int64 = 1
    public static let POINTER_UP: Int64 = 2
    public static let POINTER_LEAVE: Int64 = 3
    public static let WHEEL: Int64 = 4
    public static let KEY_DOWN: Int64 = 5
    public static let KEY_UP: Int64 = 6
    public static let FOCUS: Int64 = 7
    public static let CLOSE: Int64 = 8
    public static let IME_PREEDIT: Int64 = 9
    public static let IME_COMMIT: Int64 = 10
    public static let IME_CANCEL: Int64 = 11
}

/** DOM 事件编码/解码：把 JS 侧传来的数值字段转为 PlatformEvent。 */
public class WasmEventCodec {
    public static func pointer(kind: Int64, xPx: Float64, yPx: Float64, button: Int64): Option<PlatformEvent> {
        if (kind == WasmEventKind.POINTER_MOVE) {
            Some(PlatformEvent.pointerMove(xPx, yPx))
        } else if (kind == WasmEventKind.POINTER_DOWN) {
            Some(PlatformEvent.pointerDown(xPx, yPx, button: button))
        } else if (kind == WasmEventKind.POINTER_UP) {
            Some(PlatformEvent.pointerUp(xPx, yPx, button: button))
        } else if (kind == WasmEventKind.POINTER_LEAVE) {
            Some(PlatformEvent.pointerLeave())
        } else {
            None
        }
    }

    public static func wheel(xPx: Float64, yPx: Float64, deltaX: Float64, deltaY: Float64): PlatformEvent {
        PlatformEvent.wheel(xPx, yPx, deltaX: deltaX, deltaY: deltaY)
    }

    public static func key(down: Bool, key: String, shift: Bool, ctrl: Bool, alt: Bool, meta: Bool): PlatformEvent {
        if (down) {
            let text = if (key == "Space") { " " } else if (key.size == 1) { key } else { "" }
            PlatformEvent.keyDown(key, text: text, shift: shift, ctrl: ctrl, alt: alt, meta: meta)
        } else {
            PlatformEvent.keyUp(key, shift: shift, ctrl: ctrl, alt: alt, meta: meta)
        }
    }

    public static func focus(focused: Bool): PlatformEvent {
        PlatformEvent.focusChanged(focused)
    }

    public static func close(): PlatformEvent {
        PlatformEvent.closeRequested()
    }

    public static func imePreedit(text: String, caret: Int64): PlatformEvent {
        PlatformEvent.imePreedit(text, caret: caret)
    }

    public static func imeCommit(text: String): PlatformEvent {
        PlatformEvent.imeCommit(text)
    }

    public static func imeCancel(): PlatformEvent {
        PlatformEvent.imeCancel()
    }

    /** DOM key 名到 f_view_core 键名：Space 保持 "Space"，其余原样。 */
    public static func normalizeDomKey(key: String): String {
        if (key == " " || key == "Spacebar") { "Space" } else { key }
    }
}

/** handler id 表：JS 侧按 handlerId 引用 Cangjie 注册的驱动/回调。 */
public class WasmHandlerRegistry {
    let handlers = HashMap<Int64, Int64>()
    var nextId: Int64 = 1

    public init() {}

    public func register(token: Int64): Int64 {
        let id = this.nextId
        this.nextId += 1
        this.handlers.add(id, token)
        id
    }

    public func lookup(id: Int64): Option<Int64> {
        this.handlers.get(id)
    }

    public func remove(id: Int64): Bool {
        this.handlers.remove(id).isSome()
    }

    public func size(): Int64 {
        this.handlers.size
    }
}

/** 高频事件合并器：单帧内只保留最新 pointermove/wheel/resize。 */
public class WasmEventCoalescer {
    var pendingMove: Option<PlatformEvent> = None
    var pendingWheel: Option<PlatformEvent> = None
    var pendingResize: Option<PlatformEvent> = None
    let others = ArrayList<PlatformEvent>()
    var mergedCount: Int64 = 0

    public init() {}

    public func push(ev: PlatformEvent): Unit {
        let k = ev.kind.toString()
        if (k == "PointerMove") {
            if (this.pendingMove.isSome()) { this.mergedCount += 1 }
            this.pendingMove = Some(ev)
        } else if (k == "Wheel") {
            if (this.pendingWheel.isSome()) { this.mergedCount += 1 }
            this.pendingWheel = Some(ev)
        } else if (k == "MetricsChanged") {
            if (this.pendingResize.isSome()) { this.mergedCount += 1 }
            this.pendingResize = Some(ev)
        } else {
            this.others.add(ev)
        }
    }

    /** 仅保留最新移动/滚轮/尺寸事件，随后按到达顺序输出其他事件。 */
    public func pushResize(ev: PlatformEvent): Unit {
        if (this.pendingResize.isSome()) { this.mergedCount += 1 }
        this.pendingResize = Some(ev)
    }

    public func take(): Array<PlatformEvent> {
        let out = ArrayList<PlatformEvent>()
        match (this.pendingMove) {
            case Some(ev) => out.add(ev)
            case None => ()
        }
        match (this.pendingWheel) {
            case Some(ev) => out.add(ev)
            case None => ()
        }
        match (this.pendingResize) {
            case Some(ev) => out.add(ev)
            case None => ()
        }
        this.pendingMove = None
        this.pendingWheel = None
        this.pendingResize = None
        for (ev in this.others) {
            out.add(ev)
        }
        this.others.clear()
        out.toArray()
    }

    public func merged(): Int64 {
        this.mergedCount
    }
}
