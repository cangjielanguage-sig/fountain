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

import std.collection.ArrayList
import fountain::f_base.StringGenerator

internal func isBareKeySegment(segment: String): Bool {
    if (segment.size == 0) {
        return false
    }
    for (r in segment.runes()) {
        let cp = r.position()
        let ok = (cp >= 48 && cp <= 57) || (cp >= 65 && cp <= 90) || (cp >= 97 && cp <= 122) || cp == 95 || cp == 45
        if (!ok) {
            return false
        }
    }
    true
}

internal func appendUnicodeEscape(out: StringGenerator, cp: Int64): Unit {
    out.append<String>("\\u")
    var shift = 12
    while (shift >= 0) {
        let nibble = (cp >> shift) & 0xF
        out.append<String>(hexDigit(nibble))
        shift -= 4
    }
}

internal func hexDigit(value: Int64): String {
    if (value < 10) {
        return String.fromUtf8([UInt8(48 + value)])
    }
    String.fromUtf8([UInt8(97 + value - 10)])
}

internal func quoteBasicString(value: String): String {
    let out = StringGenerator()
    out.append<String>("\"")
    for (r in value.runes()) {
        let cp = r.position()
        if (cp == 34) {
            out.append<String>("\\\"")
        } else if (cp == 92) {
            out.append<String>("\\\\")
        } else if (cp == 8) {
            out.append<String>("\\b")
        } else if (cp == 9) {
            out.append<String>("\\t")
        } else if (cp == 10) {
            out.append<String>("\\n")
        } else if (cp == 12) {
            out.append<String>("\\f")
        } else if (cp == 13) {
            out.append<String>("\\r")
        } else if (cp < 0x20 || cp == 0x7F) {
            appendUnicodeEscape(out, cp)
        } else {
            out.append(r)
        }
    }
    out.append<String>("\"")
    out.toString()
}

internal func formatKeySegment(segment: String): String {
    if (isBareKeySegment(segment)) {
        segment
    } else {
        quoteBasicString(segment)
    }
}

public struct TomlKeyPath <: Equatable<TomlKeyPath> & ToString {
    public let segments: Array<String>

    public init(segments: Array<String>) {
        this.segments = segments
    }

    public init(segment: String) {
        this.segments = [segment]
    }

    public func isRoot(): Bool {
        this.segments.size == 0
    }

    public func child(segment: String): TomlKeyPath {
        let next = ArrayList<String>()
        next.add(all: this.segments)
        next.add(segment)
        TomlKeyPath(next.toArray())
    }

    public operator func ==(that: TomlKeyPath): Bool {
        if (this.segments.size != that.segments.size) {
            return false
        }
        for (i in 0..this.segments.size) {
            if (this.segments[i] != that.segments[i]) {
                return false
            }
        }
        true
    }

    public func toString(): String {
        let out = StringGenerator()
        for (i in 0..this.segments.size) {
            if (i > 0) {
                out.append<String>(".")
            }
            out.append<String>(formatKeySegment(this.segments[i]))
        }
        out.toString()
    }
}
