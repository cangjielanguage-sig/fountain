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
package fountain::f_ui.events

public enum PointerKind {
    | Move
    | Enter
    | Leave
    | Down
    | Up

    public func toString(): String {
        match (this) {
            case Move => "Move"
            case Enter => "Enter"
            case Leave => "Leave"
            case Down => "Down"
            case Up => "Up"
        }
    }
}

public class PointerEvent {
    public let kind: PointerKind
    public let x: Float64
    public let y: Float64
    public let button: Int64

    public init(kind: PointerKind, x: Float64, y: Float64, button!: Int64 = 0) {
        this.kind = kind
        this.x = x
        this.y = y
        this.button = button
    }
}

public enum KeyKind {
    | Down
    | Up

    public func toString(): String {
        match (this) {
            case Down => "Down"
            case Up => "Up"
        }
    }
}

public class KeyEvent {
    public let kind: KeyKind
    public let key: String
    public let text: String
    public let shift: Bool
    public let ctrl: Bool
    public let alt: Bool
    public let meta: Bool

    public init(kind: KeyKind, key: String, text!: String = "", shift!: Bool = false, ctrl!: Bool = false,
        alt!: Bool = false, meta!: Bool = false) {
        this.kind = kind
        this.key = key
        this.text = text
        this.shift = shift
        this.ctrl = ctrl
        this.alt = alt
        this.meta = meta
    }
}

public enum ImeKind {
    | Preedit
    | Commit
    | Cancel

    public func toString(): String {
        match (this) {
            case Preedit => "Preedit"
            case Commit => "Commit"
            case Cancel => "Cancel"
        }
    }
}

/** 输入法事件：预编辑文本不写入模型，提交写入，取消丢弃。 */
public class ImeEvent {
    public let kind: ImeKind
    public let text: String
    public let caret: Int64

    public init(kind: ImeKind, text: String, caret!: Int64 = 0) {
        this.kind = kind
        this.text = text
        this.caret = caret
    }
}

/** 滚轮事件：坐标为逻辑 vp，delta 以行/格为单位（正值向下/向右）。 */
public class WheelEvent {
    public let x: Float64
    public let y: Float64
    public let deltaX: Float64
    public let deltaY: Float64

    public init(x: Float64, y: Float64, deltaX!: Float64 = 0.0, deltaY!: Float64 = 0.0) {
        this.x = x
        this.y = y
        this.deltaX = deltaX
        this.deltaY = deltaY
    }
}
