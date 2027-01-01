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
package fountain::f_ui.binding

import fountain::f_ui.reactive.{Signal, batch, untracked}

public enum BindingMode {
    | OneWay
    | TwoWay
    | OneShot

    public func toString(): String {
        match (this) {
            case OneWay => "OneWay"
            case TwoWay => "TwoWay"
            case OneShot => "OneShot"
        }
    }
}

public enum BindingWriteBack {
    | Immediate
    | OnCommit

    public func toString(): String {
        match (this) {
            case Immediate => "Immediate"
            case OnCommit => "OnCommit"
        }
    }
}

public class BindingResult {
    public let ok: Bool
    public let status: String
    public let error: Option<String>

    public init(ok: Bool, status: String, error: Option<String>) {
        this.ok = ok
        this.status = status
        this.error = error
    }

    public static func success(): BindingResult {
        BindingResult(true, "ok", None)
    }

    public static func invalid(message: String): BindingResult {
        BindingResult(false, "invalid", Some(message))
    }

    public static func readOnly(): BindingResult {
        BindingResult(false, "readOnly", None)
    }
}

/** 绑定：读取函数 + 可选写回实现 + 方向 + 写回时机 + 校验。默认 OneWay。 */
public class Binding<T> where T <: Equatable<T> {
    let readFn: () -> T
    let writeImpl: Option<(T) -> BindingResult>
    public let mode: BindingMode
    public let writeBack: BindingWriteBack
    let validator: Option<(T) -> Bool>
    let validatorMessage: String
    var lastErrorOpt: Option<String> = None
    var pendingVal: Option<T> = None

    public init(readFn: () -> T, writeImpl: Option<(T) -> BindingResult>, mode: BindingMode,
        writeBack: BindingWriteBack, validator: Option<(T) -> Bool>, validatorMessage: String) {
        this.readFn = readFn
        this.writeImpl = writeImpl
        this.mode = mode
        this.writeBack = writeBack
        this.validator = validator
        this.validatorMessage = validatorMessage
    }

    public static func of<T>(signal: Signal<T>, mode!: BindingMode = BindingMode.OneWay,
        writeBack!: BindingWriteBack = BindingWriteBack.Immediate,
        compare!: Option<(T, T) -> Bool> = None): Binding<T> where T <: Equatable<T> {
        let readFn: () -> T = { => signal.value }
        let self = signal
        let cmp = compare
        let writeImpl: Option<(T) -> BindingResult> = if (mode.toString() == "TwoWay") {
            Some({ v: T =>
                let current = untracked({ => self.get() })
                let equal = match (cmp) {
                    case Some(c) => c(current, v)
                    case None => current == v
                }
                if (!equal) {
                    self.set(v)
                }
                BindingResult.success()
            })
        } else {
            None
        }
        Binding<T>(readFn, writeImpl, mode, writeBack, None, "")
    }

    public func get(): T {
        this.readFn()
    }

    public func lastError(): Option<String> {
        this.lastErrorOpt
    }

    public func set(value: T): BindingResult {
        if (this.mode.toString() != "TwoWay" || this.writeImpl.isNone()) {
            return BindingResult.readOnly()
        }
        if (this.writeBack.toString() == "OnCommit") {
            this.pendingVal = Some(value)
            return BindingResult.success()
        }
        this.writeImmediate(value)
    }

    func writeImmediate(value: T): BindingResult {
        match (this.validator) {
            case Some(pred) =>
                var valid = true
                try {
                    valid = pred(value)
                } catch (e: Exception) {
                    valid = false
                }
                if (!valid) {
                    this.lastErrorOpt = Some(this.validatorMessage)
                    return BindingResult.invalid(this.validatorMessage)
                }
            case None => ()
        }
        match (this.writeImpl) {
            case Some(w) =>
                let res = w(value)
                if (res.ok) {
                    this.lastErrorOpt = None
                } else {
                    this.lastErrorOpt = res.error
                }
                res
            case None => BindingResult.readOnly()
        }
    }

    public func pendingValue(): Option<T> {
        this.pendingVal
    }

    public func commit(): BindingResult {
        match (this.pendingVal) {
            case Some(v) =>
                this.pendingVal = None
                this.writeImmediate(v)
            case None => BindingResult.success()
        }
    }

    public func cancel(): Unit {
        this.pendingVal = None
    }

    public func withValidator(predicate: (T) -> Bool, message: String): Binding<T> {
        Binding<T>(this.readFn, this.writeImpl, this.mode, this.writeBack, Some(predicate), message)
    }

    public func map<U>(toView: (T) -> U, fromView: (U) -> Option<T>): Binding<U> where U <: Equatable<U> {
        let parent = this
        let readFn: () -> U = { => toView(parent.get()) }
        let writeImpl: Option<(U) -> BindingResult> = if (this.mode.toString() == "TwoWay") {
            Some({ u: U =>
                match (fromView(u)) {
                    case Some(t) =>
                        parent.set(t)
                    case None => BindingResult.invalid("转换失败")
                }
            })
        } else {
            None
        }
        Binding<U>(readFn, writeImpl, this.mode, this.writeBack, None, "")
    }
}

/** 便捷构造绑定（默认 OneWay；TwoWay 显式声明）。 */
public func bindingOf<T>(signal: Signal<T>, mode!: BindingMode = BindingMode.OneWay,
    writeBack!: BindingWriteBack = BindingWriteBack.Immediate,
    compare!: Option<(T, T) -> Bool> = None): Binding<T> where T <: Equatable<T> {
    let readFn: () -> T = { => signal.value }
    let self = signal
    let cmp = compare
    let writeImpl: Option<(T) -> BindingResult> = if (mode.toString() == "TwoWay") {
        Some({ v: T =>
            let current = untracked({ => self.get() })
            let equal = match (cmp) {
                case Some(c) => c(current, v)
                case None => current == v
            }
            if (!equal) {
                self.set(v)
            }
            BindingResult.success()
        })
    } else {
        None
    }
    Binding<T>(readFn, writeImpl, mode, writeBack, None, "")
}

/** 从较大根模型（由 `Signal` 持有）投影出字段绑定；写回按字段更新根模型保留其余字段。 */
public func projectBinding<Root, T>(signal: Signal<Root>, getField: (Root) -> T, setField: (Root, T) -> Root,
    mode!: BindingMode = BindingMode.OneWay, compare!: Option<(T, T) -> Bool> = None): Binding<T>
    where Root <: Equatable<Root>, T <: Equatable<T> {
    let readFn: () -> T = { => getField(untracked({ => signal.get() })) }
    let writeImpl: Option<(T) -> BindingResult> = if (mode.toString() == "TwoWay") {
        Some({ v: T =>
            let root = untracked({ => signal.get() })
            let nextRoot = setField(root, v)
            batch({ => signal.set(nextRoot) })
            BindingResult.success()
        })
    } else {
        None
    }
    Binding<T>(readFn, writeImpl, mode, BindingWriteBack.Immediate, None, "")
}
