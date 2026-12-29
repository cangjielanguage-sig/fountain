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

public enum QrStyleWarningKind <: Equatable<QrStyleWarningKind> & ToString {
    | SmallQuietZone
    | LowContrast
    | LargeLogo
    | LowEccForLogo
    | LogoOverlapsFunctionPattern
    | NonStandardModuleCoverage
    | InvalidColor
    | InvalidLogo
    | UnsupportedShape

    public operator func ==(that: QrStyleWarningKind): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case SmallQuietZone => "SmallQuietZone"
            case LowContrast => "LowContrast"
            case LargeLogo => "LargeLogo"
            case LowEccForLogo => "LowEccForLogo"
            case LogoOverlapsFunctionPattern => "LogoOverlapsFunctionPattern"
            case NonStandardModuleCoverage => "NonStandardModuleCoverage"
            case InvalidColor => "InvalidColor"
            case InvalidLogo => "InvalidLogo"
            case UnsupportedShape => "UnsupportedShape"
        }
    }
}

public struct QrStyleWarning {
    public let kind: QrStyleWarningKind
    public let message: String

    public init(kind!: QrStyleWarningKind, message!: String) {
        this.kind = kind
        this.message = message
    }
}
