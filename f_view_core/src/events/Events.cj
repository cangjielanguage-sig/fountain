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
package fountain::f_view_core.events

import std.collection.ArrayList
import fountain::f_ui.layout.*
import fountain::f_ui.events.{PointerEvent, PointerKind, KeyEvent, KeyKind, ImeEvent, ImeKind}

public enum PlatformEventKind {
    | PointerMove
    | PointerDown
    | PointerUp
    | PointerLeave
    | Wheel
    | KeyDown
    | KeyUp
    | MetricsChanged
    | FocusChanged
    | RedrawRequested
    | CloseRequested
    | ImePreedit
    | ImeCommit
    | ImeCancel

    public func toString(): String {
        match (this) {
            case PointerMove => "PointerMove"
            case PointerDown => "PointerDown"
            case PointerUp => "PointerUp"
            case PointerLeave => "PointerLeave"
            case Wheel => "Wheel"
            case KeyDown => "KeyDown"
            case KeyUp => "KeyUp"
            case MetricsChanged => "MetricsChanged"
            case FocusChanged => "FocusChanged"
            case RedrawRequested => "RedrawRequested"
            case CloseRequested => "CloseRequested"
            case ImePreedit => "ImePreedit"
            case ImeCommit => "ImeCommit"
            case ImeCancel => "ImeCancel"
        }
    }
}

/** 平台原始事件（指针坐标为物理像素）。 */
public class PlatformEvent {
    public let kind: PlatformEventKind
    public let xPx: Float64
    public let yPx: Float64
    public let button: Int64
    public let deltaX: Float64
    public let deltaY: Float64
    public let key: String
    public let text: String
    public let shift: Bool
    public let ctrl: Bool
    public let alt: Bool
    public let meta: Bool
    public let focused: Bool
    public let caret: Int64

    public init(kind: PlatformEventKind, xPx!: Float64 = 0.0, yPx!: Float64 = 0.0, button!: Int64 = 0,
        deltaX!: Float64 = 0.0, deltaY!: Float64 = 0.0, key!: String = "", text!: String = "",
        shift!: Bool = false, ctrl!: Bool = false, alt!: Bool = false, meta!: Bool = false,
        focused!: Bool = false, caret!: Int64 = 0) {
        this.kind = kind
        this.xPx = xPx
        this.yPx = yPx
        this.button = button
        this.deltaX = deltaX
        this.deltaY = deltaY
        this.key = key
        this.text = text
        this.shift = shift
        this.ctrl = ctrl
        this.alt = alt
        this.meta = meta
        this.focused = focused
        this.caret = caret
    }

    public static func pointerMove(xPx: Float64, yPx: Float64): PlatformEvent {
        PlatformEvent(PlatformEventKind.PointerMove, xPx: xPx, yPx: yPx)
    }

    public static func pointerDown(xPx: Float64, yPx: Float64, button!: Int64 = 0): PlatformEvent {
        PlatformEvent(PlatformEventKind.PointerDown, xPx: xPx, yPx: yPx, button: button)
    }

    public static func pointerUp(xPx: Float64, yPx: Float64, button!: Int64 = 0): PlatformEvent {
        PlatformEvent(PlatformEventKind.PointerUp, xPx: xPx, yPx: yPx, button: button)
    }

    public static func pointerLeave(): PlatformEvent {
        PlatformEvent(PlatformEventKind.PointerLeave)
    }

    public static func wheel(xPx: Float64, yPx: Float64, deltaX!: Float64 = 0.0, deltaY!: Float64 = 0.0): PlatformEvent {
        PlatformEvent(PlatformEventKind.Wheel, xPx: xPx, yPx: yPx, deltaX: deltaX, deltaY: deltaY)
    }

    public static func keyDown(key: String, text!: String = "", shift!: Bool = false, ctrl!: Bool = false,
        alt!: Bool = false, meta!: Bool = false): PlatformEvent {
        PlatformEvent(PlatformEventKind.KeyDown, key: key, text: text, shift: shift, ctrl: ctrl, alt: alt, meta: meta)
    }

    public static func keyUp(key: String, shift!: Bool = false, ctrl!: Bool = false, alt!: Bool = false,
        meta!: Bool = false): PlatformEvent {
        PlatformEvent(PlatformEventKind.KeyUp, key: key, shift: shift, ctrl: ctrl, alt: alt, meta: meta)
    }

    public static func metricsChanged(): PlatformEvent {
        PlatformEvent(PlatformEventKind.MetricsChanged)
    }

    public static func focusChanged(focused: Bool): PlatformEvent {
        PlatformEvent(PlatformEventKind.FocusChanged, focused: focused)
    }

    public static func redrawRequested(): PlatformEvent {
        PlatformEvent(PlatformEventKind.RedrawRequested)
    }

    public static func closeRequested(): PlatformEvent {
        PlatformEvent(PlatformEventKind.CloseRequested)
    }

    public static func imePreedit(text: String, caret!: Int64 = 0): PlatformEvent {
        PlatformEvent(PlatformEventKind.ImePreedit, text: text, caret: caret)
    }

    public static func imeCommit(text: String): PlatformEvent {
        PlatformEvent(PlatformEventKind.ImeCommit, text: text)
    }

    public static func imeCancel(): PlatformEvent {
        PlatformEvent(PlatformEventKind.ImeCancel)
    }
}

/** 归一化后的输入（指针或键盘二选一）。 */
public class UiInput {
    public let pointer: Option<PointerEvent>
    public let key: Option<KeyEvent>
    public let ime: Option<ImeEvent>

    public init(pointer!: Option<PointerEvent> = None, key!: Option<KeyEvent> = None,
        ime!: Option<ImeEvent> = None) {
        this.pointer = pointer
        this.key = key
        this.ime = ime
    }

    public static func ofPointer(ev: PointerEvent): UiInput {
        UiInput(pointer: Some(ev))
    }

    public static func ofKey(ev: KeyEvent): UiInput {
        UiInput(key: Some(ev))
    }

    public static func ofIme(ev: ImeEvent): UiInput {
        UiInput(ime: Some(ev))
    }

    public func isMove(): Bool {
        match (this.pointer) {
            case Some(p) => p.kind.toString() == "Move"
            case None => false
        }
    }
}

/** 把平台指针事件按 dpr 换算到逻辑 vp 并映射为 f_ui PointerEvent；非指针事件返回 None。 */
public func normalizePointer(event: PlatformEvent, dpr: Float64): Option<PointerEvent> {
    if (dpr <= 0.0) {
        throw UiException(InvalidArgument, "dpr 必须为正：${dpr}")
    }
    match (event.kind) {
        case PointerMove => Some(PointerEvent(PointerKind.Move, event.xPx / dpr, event.yPx / dpr, button: event.button))
        case PointerDown => Some(PointerEvent(PointerKind.Down, event.xPx / dpr, event.yPx / dpr, button: event.button))
        case PointerUp => Some(PointerEvent(PointerKind.Up, event.xPx / dpr, event.yPx / dpr, button: event.button))
        case PointerLeave => Some(PointerEvent(PointerKind.Leave, 0.0, 0.0, button: event.button))
        case _ => None
    }
}

/** 把平台键事件映射为 f_ui KeyEvent；Space 规范化为空格；非键事件返回 None。 */
public func normalizeKey(event: PlatformEvent): Option<KeyEvent> {
    match (event.kind) {
        case KeyDown =>
            Some(KeyEvent(KeyKind.Down, normalizeKeyName(event.key), text: event.text, shift: event.shift, ctrl: event.ctrl,
                alt: event.alt, meta: event.meta))
        case KeyUp =>
            Some(KeyEvent(KeyKind.Up, normalizeKeyName(event.key), text: event.text, shift: event.shift, ctrl: event.ctrl,
                alt: event.alt, meta: event.meta))
        case _ => None
    }
}

func normalizeKeyName(name: String): String {
    if (name == "Space") {
        " "
    } else {
        name
    }
}

/** 输入队列：保序、连续指针 Move 合并为最新位置、容量上限保护。 */
public class InputQueue {
    let items = ArrayList<UiInput>()
    let capacity: Int64
    var coalesced: Int64 = 0
    var dropped: Int64 = 0

    public init(capacity!: Int64 = 1024) {
        this.capacity = if (capacity < 1) { 1 } else { capacity }
    }

    public func pushPointer(ev: PointerEvent): Unit {
        let input = UiInput.ofPointer(ev)
        if (input.isMove() && this.items.size > 0 && this.items[this.items.size - 1].isMove()) {
            this.items[this.items.size - 1] = input
            this.coalesced += 1
            return
        }
        this.pushInput(input)
    }

    public func pushKey(ev: KeyEvent): Unit {
        this.pushInput(UiInput.ofKey(ev))
    }

    public func pushIme(ev: ImeEvent): Unit {
        this.pushInput(UiInput.ofIme(ev))
    }

    public func pushInput(input: UiInput): Unit {
        if (this.items.size >= this.capacity) {
            // 优先丢弃最旧的 Move，避免按下/抬起/按键事件被高频移动挤出
            var dropIdx = -1
            for (i in 0..this.items.size) {
                if (this.items[i].isMove()) {
                    dropIdx = i
                    break
                }
            }
            if (dropIdx < 0) {
                dropIdx = 0
            }
            this.items.remove(at: dropIdx)
            this.dropped += 1
        }
        this.items.add(input)
    }

    public func drain(): Array<UiInput> {
        let out = this.items.toArray()
        this.items.clear()
        out
    }

    public func clear(): Unit {
        this.items.clear()
    }

    public func size(): Int64 {
        this.items.size
    }

    public func coalescedCount(): Int64 {
        this.coalesced
    }

    public func droppedCount(): Int64 {
        this.dropped
    }
}
