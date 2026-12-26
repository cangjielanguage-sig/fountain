/*
Copyright (c) 2026 WuJingrun（吴京润）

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
package fountain::f_toml

import fountain::f_base.BaseException

public enum TomlErrorKind <: Equatable<TomlErrorKind> & ToString {
    | Syntax
    | DuplicateKey
    | TableConflict
    | InvalidValue
    | InvalidUtf8
    | LimitExceeded
    | WriterState

    public operator func ==(that: TomlErrorKind): Bool {
        match ((this, that)) {
            case (Syntax, Syntax) => true
            case (DuplicateKey, DuplicateKey) => true
            case (TableConflict, TableConflict) => true
            case (InvalidValue, InvalidValue) => true
            case (InvalidUtf8, InvalidUtf8) => true
            case (LimitExceeded, LimitExceeded) => true
            case (WriterState, WriterState) => true
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Syntax => "Syntax"
            case DuplicateKey => "DuplicateKey"
            case TableConflict => "TableConflict"
            case InvalidValue => "InvalidValue"
            case InvalidUtf8 => "InvalidUtf8"
            case LimitExceeded => "LimitExceeded"
            case WriterState => "WriterState"
        }
    }
}

public class TomlException <: BaseException {
    public let line: Int64
    public let column: Int64
    public let kind: TomlErrorKind

    public init(message: String) {
        super(message)
        this.line = 0
        this.column = 0
        this.kind = TomlErrorKind.Syntax
    }

    public init(message: String, line: Int64, column: Int64, kind!: TomlErrorKind = TomlErrorKind.Syntax) {
        super(withPosition(message, line, column))
        this.line = line
        this.column = column
        this.kind = kind
    }

    private static func withPosition(message: String, line: Int64, column: Int64): String {
        if (line == 0 && column == 0) {
            message
        } else {
            "${message}（第 ${line} 行第 ${column} 列）"
        }
    }
}
