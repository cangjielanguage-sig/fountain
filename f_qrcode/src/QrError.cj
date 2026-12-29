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
package fountain::f_qrcode

import fountain::f_base.BaseException

public enum QrErrorKind <: Equatable<QrErrorKind> & ToString {
    | InvalidArgument
    | DataTooLong
    | InvalidCharacter
    | Unsupported
    | InvalidVersion
    | InvalidMask
    | EncodingError
    | RenderError
    | StyleUnsafe

    public operator func ==(that: QrErrorKind): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case InvalidArgument => "InvalidArgument"
            case DataTooLong => "DataTooLong"
            case InvalidCharacter => "InvalidCharacter"
            case Unsupported => "Unsupported"
            case InvalidVersion => "InvalidVersion"
            case InvalidMask => "InvalidMask"
            case EncodingError => "EncodingError"
            case RenderError => "RenderError"
            case StyleUnsafe => "StyleUnsafe"
        }
    }
}

public class QrException <: BaseException {
    public let kind: QrErrorKind

    public init(message: String, kind!: QrErrorKind = QrErrorKind.InvalidArgument) {
        super(message)
        this.kind = kind
    }
}
