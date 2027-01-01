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
package fountain::f_gfx.base

public enum GfxErrorKind {
    | InvalidArgument
    | Unsupported
    | SizeLimit
    | DecodeFailed
    | ResourceExhausted

    public func toString(): String {
        match (this) {
            case InvalidArgument => "InvalidArgument"
            case Unsupported => "Unsupported"
            case SizeLimit => "SizeLimit"
            case DecodeFailed => "DecodeFailed"
            case ResourceExhausted => "ResourceExhausted"
        }
    }
}

public class GfxException <: Exception {
    public let kind: GfxErrorKind

    public init(kind: GfxErrorKind, message: String) {
        super(message)
        this.kind = kind
    }
}
