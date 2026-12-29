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
package fountain::f_log.output

import std.io.OutputStream

public interface LineOutputStream <: OutputStream {
    func submitLine(bytes: Array<Byte>): Unit
}

public class LineBuffer {
    public var data: Array<Byte>
    public var len: Int64 = 0
    public init(capacity!: Int64 = 256) {
        data = Array<Byte>(capacity, repeat: 0)
    }
    public func reset(): Unit {
        len = 0
    }
    public func ensure(extra: Int64): Unit {
        let needed = len + extra
        if (needed > data.size) {
            var cap = data.size * 2
            while (cap < needed) {
                cap *= 2
            }
            let nd = Array<Byte>(cap, repeat: 0)
            data.copyTo(nd, 0, 0, len)
            data = nd
        }
    }
    public func append(bytes: Array<Byte>): Unit {
        if (bytes.size == 0) {
            return
        }
        ensure(bytes.size)
        bytes.copyTo(data, 0, len, bytes.size)
        len += bytes.size
    }
    public func appendByte(b: Byte): Unit {
        ensure(1)
        data[len] = b
        len += 1
    }
    public func append2(v: Int64): Unit {
        appendByte(Byte(48 + (v / 10) % 10))
        appendByte(Byte(48 + v % 10))
    }
    public func append3(v: Int64): Unit {
        appendByte(Byte(48 + (v / 100) % 10))
        appendByte(Byte(48 + (v / 10) % 10))
        appendByte(Byte(48 + v % 10))
    }
    public func append4(v: Int64): Unit {
        appendByte(Byte(48 + (v / 1000) % 10))
        appendByte(Byte(48 + (v / 100) % 10))
        appendByte(Byte(48 + (v / 10) % 10))
        appendByte(Byte(48 + v % 10))
    }
    public func appendInt(v: Int64): Unit {
        if (v == 0) {
            appendByte(b'0')
            return
        }
        var x = v
        if (x < 0) {
            appendByte(b'-')
            x = -x
        }
        var digits = 0
        var t = x
        while (t > 0) {
            digits += 1
            t /= 10
        }
        ensure(digits)
        var pos = len + digits
        while (x > 0) {
            pos -= 1
            data[pos] = Byte(48 + x % 10)
            x /= 10
        }
        len += digits
    }
    public func take(): Array<Byte> {
        let result = Array<Byte>(len, repeat: 0)
        if (len > 0) {
            data.copyTo(result, 0, 0, len)
        }
        len = 0
        result
    }
}
