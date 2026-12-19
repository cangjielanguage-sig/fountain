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
package fountain::f_qwensvg.video

import std.collection.*
import fountain::f_qwensvg.base.*

internal class CssTransformFunction {
    let name: String
    let args: Array<Float64>

    init(name: String, args: Array<Float64>) {
        this.name = name
        this.args = args
    }
}

internal func isCssIdentByte(ch: Byte): Bool {
    (ch >= b'a' && ch <= b'z') || (ch >= b'A' && ch <= b'Z') || (ch >= b'0' && ch <= b'9') ||
        ch == b'-' || ch == b'_'
}

/** 解析 CSS / SVG transform 函数列表；任一函数参数不可解析时返回 None（按离散处理）。 */
internal func parseCssTransform(text: String): ?Array<CssTransformFunction> {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty() || trimmed.toAsciiLower() == "none") {
        return None
    }
    let functions = ArrayList<CssTransformFunction>()
    var index = 0
    while (index < trimmed.size) {
        while (index < trimmed.size && (trimmed[index] == b' ' || trimmed[index] == b'\t' ||
            trimmed[index] == b'\n' || trimmed[index] == b'\r')) {
            index++
        }
        if (index >= trimmed.size) {
            break
        }
        let nameStart = index
        while (index < trimmed.size && isCssIdentByte(trimmed[index])) {
            index++
        }
        if (index == nameStart) {
            return None
        }
        let name = trimmed[nameStart..index]
        while (index < trimmed.size && trimmed[index] == b' ') {
            index++
        }
        if (index >= trimmed.size || trimmed[index] != b'(') {
            return None
        }
        index++
        let argsStart = index
        while (index < trimmed.size && trimmed[index] != b')') {
            index++
        }
        if (index >= trimmed.size) {
            return None
        }
        let argsText = trimmed[argsStart..index]
        index++
        let args = ArrayList<Float64>()
        for (part in splitCssTransformArgs(argsText)) {
            match (qwenParseNumberStripUnit(part)) {
                case Some(value) => args.add(value)
                case None => return None
            }
        }
        functions.add(CssTransformFunction(name, args.toArray()))
    }
    if (functions.isEmpty()) {
        return None
    }
    Some(functions.toArray())
}

private func splitCssTransformArgs(text: String): Array<String> {
    let parts = ArrayList<String>()
    var start = 0
    var index = 0
    while (index <= text.size) {
        let atEnd = index == text.size
        let isSeparator = !atEnd && (text[index] == b',' || text[index] == b' ' ||
            text[index] == b'\t' || text[index] == b'\n' || text[index] == b'\r')
        if (atEnd || isSeparator) {
            if (index > start) {
                let token = text[start..index].trimAscii()
                if (!token.isEmpty()) {
                    parts.add(token)
                }
            }
            start = index + 1
        }
        index++
    }
    parts.toArray()
}

/** 两端 transform 同构时逐参数线性插值，否则离散取值。 */
internal func interpolateCssTransform(from: String, to: String, progress: Float64): String {
    let left = parseCssTransform(from)
    let right = parseCssTransform(to)
    match ((left, right)) {
        case (Some(a), Some(b)) =>
            if (a.size == b.size) {
                var compatible = true
                for (i in 0..a.size) {
                    if (a[i].name != b[i].name || a[i].args.size != b[i].args.size) {
                        compatible = false
                        break
                    }
                }
                if (compatible) {
                    let builder = StringBuilder()
                    for (i in 0..a.size) {
                        if (i > 0) {
                            builder.append(" ")
                        }
                        builder.append(a[i].name)
                        builder.append("(")
                        for (j in 0..a[i].args.size) {
                            if (j > 0) {
                                builder.append(",")
                            }
                            let value = a[i].args[j] + (b[i].args[j] - a[i].args[j]) * progress
                            builder.append(qwenFormatNumber(value))
                        }
                        builder.append(")")
                    }
                    return builder.toString()
                }
            }
        case _ => ()
    }
    if (progress >= 1.0) {
        to
    } else {
        from
    }
}
