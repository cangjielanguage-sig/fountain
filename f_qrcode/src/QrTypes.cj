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

public enum QrFamily <: Equatable<QrFamily> & ToString {
    | QrModel2
    | MicroQr
    | Rmqr

    public operator func ==(that: QrFamily): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case QrModel2 => "QrModel2"
            case MicroQr => "MicroQr"
            case Rmqr => "Rmqr"
        }
    }
}

public enum QrVersion <: Equatable<QrVersion> & ToString {
    | Model2(Int64)
    | Micro(Int64)
    | Rmqr(Int64, Int64)

    public static func v(version: Int64): QrVersion {
        Model2(version)
    }

    public static func m(microVersion: Int64): QrVersion {
        Micro(microVersion)
    }

    public static func rmqr(height: Int64, width: Int64): QrVersion {
        Rmqr(height, width)
    }

    public operator func ==(that: QrVersion): Bool {
        match ((this, that)) {
            case (Model2(a), Model2(b)) => a == b
            case (Micro(a), Micro(b)) => a == b
            case (Rmqr(h1, w1), Rmqr(h2, w2)) => h1 == h2 && w1 == w2
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Model2(v) => v.toString()
            case Micro(v) => "M${v}"
            case Rmqr(h, w) => "R${h}x${w}"
        }
    }
}

public enum QrEccLevel <: Equatable<QrEccLevel> & ToString {
    | L
    | M
    | Q
    | H

    public operator func ==(that: QrEccLevel): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case L => "L"
            case M => "M"
            case Q => "Q"
            case H => "H"
        }
    }
}

public enum QrMode <: Equatable<QrMode> & ToString {
    | Numeric
    | Alphanumeric
    | Byte
    | Kanji
    | Hanzi
    | Eci
    | Fnc1First
    | Fnc1Second
    | StructuredAppend

    public operator func ==(that: QrMode): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case Numeric => "Numeric"
            case Alphanumeric => "Alphanumeric"
            case Byte => "Byte"
            case Kanji => "Kanji"
            case Hanzi => "Hanzi"
            case Eci => "Eci"
            case Fnc1First => "Fnc1First"
            case Fnc1Second => "Fnc1Second"
            case StructuredAppend => "StructuredAppend"
        }
    }
}

public enum QrTextEncoding <: Equatable<QrTextEncoding> & ToString {
    | Utf8
    | Iso8859_1
    | ShiftJis
    | Gb2312

    public operator func ==(that: QrTextEncoding): Bool {
        this.toString() == that.toString()
    }

    public func toString(): String {
        match (this) {
            case Utf8 => "Utf8"
            case Iso8859_1 => "Iso8859_1"
            case ShiftJis => "ShiftJis"
            case Gb2312 => "Gb2312"
        }
    }
}

public class QrStructuredAppendInfo {
    public var index: Int64
    public var total: Int64
    public var parity: Int64

    public init(index!: Int64 = 0, total!: Int64 = 1, parity!: Int64 = 0) {
        this.index = index
        this.total = total
        this.parity = parity
    }
}
