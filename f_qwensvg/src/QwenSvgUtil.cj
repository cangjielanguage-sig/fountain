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
package fountain::f_qwensvg

import std.collection.*
import std.convert.*
import fountain::f_svg.*

/** 解析有限浮点数；空白与 NaN / Inf 视为非法。 */
internal func qwenParseFloat(text: String): ?Float64 {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return None
    }
    match (Float64.tryParse(trimmed)) {
        case Some(value) =>
            if (value.isNaN() || value.isInf()) {
                None
            } else {
                Some(value)
            }
        case None => None
    }
}

/** 解析整数（十进制，可带正负号）。 */
internal func qwenParseInt(text: String): ?Int64 {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return None
    }
    var index = 0
    var negative = false
    if (trimmed[0] == b'-' || trimmed[0] == b'+') {
        negative = trimmed[0] == b'-'
        index = 1
    }
    if (index >= trimmed.size) {
        return None
    }
    var value: Int64 = 0
    while (index < trimmed.size) {
        let ch = trimmed[index]
        if (ch < b'0' || ch > b'9') {
            return None
        }
        value = value * 10 + Int64(ch - b'0')
        index++
    }
    if (negative) {
        -value
    } else {
        value
    }
}

/** 解析带 s / ms 后缀（或纯数字秒）的时间值，用于 CSS 与音频时间。 */
internal func qwenParseTimeSeconds(text: String, allowNegative!: Bool = false): ?Float64 {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return None
    }
    var number = trimmed
    var factor = 1.0
    let lower = trimmed.toAsciiLower()
    if (lower.endsWith("ms")) {
        number = trimmed[0..trimmed.size - 2]
        factor = 0.001
    } else if (lower.endsWith("s")) {
        number = trimmed[0..trimmed.size - 1]
        factor = 1.0
    }
    match (qwenParseFloat(number)) {
        case Some(value) =>
            let seconds = value * factor
            if (!allowNegative && seconds < 0.0) {
                None
            } else {
                Some(seconds)
            }
        case None => None
    }
}

/** 解析长度类数值（去除 px / deg / % 等常见后缀）。 */
internal func qwenParseNumberStripUnit(text: String): ?Float64 {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return None
    }
    var end = trimmed.size
    while (end > 0) {
        let ch = trimmed[end - 1]
        if ((ch >= b'0' && ch <= b'9') || ch == b'.') {
            break
        }
        end--
    }
    if (end == 0) {
        return None
    }
    qwenParseFloat(trimmed[0..end])
}

internal func qwenFirstNumber(text: String): Float64 {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return 0.0
    }
    // 取第一个逗号 / 空白分隔的数值
    var end = 0
    while (end < trimmed.size) {
        let ch = trimmed[end]
        if (ch == b',' || ch == b' ' || ch == b'\t' || ch == b'\n') {
            break
        }
        end++
    }
    match (qwenParseNumberStripUnit(trimmed[0..end])) {
        case Some(value) => value
        case None => 0.0
    }
}

internal func qwenClampFloat(value: Float64, low: Float64, high: Float64): Float64 {
    if (value < low) {
        low
    } else if (value > high) {
        high
    } else {
        value
    }
}

internal func qwenFormatNumber(value: Float64): String {
    if (value == 0.0) {
        return "0"
    }
    formatSvgNumber(value)
}

internal func qwenFormatTime(seconds: Float64): String {
    "${qwenFormatNumber(seconds)}s"
}

/** 按属性别名列表读取第一个存在的非空属性。 */
internal func qwenAttrAny(element: SvgElement, names: Array<String>): ?String {
    for (name in names) {
        match (element.attr(name)) {
            case Some(value) =>
                if (!value.trimAscii().isEmpty()) {
                    return Some(value)
                }
            case None => ()
        }
    }
    None
}

/** 元素自身或祖先是否命中指定标签。 */
internal func qwenInsideTag(element: SvgElement, tag: String): Bool {
    if (element.tag == tag) {
        return true
    }
    match (element.parent) {
        case Some(parent) => qwenInsideTag(parent, tag)
        case None => false
    }
}

/** 深度优先收集所有满足谓词的后代元素（不含根自身，除非 includeRoot）。 */
internal func qwenCollectDescendants(
    root: SvgElement,
    predicate: (SvgElement) -> Bool,
    includeRoot!: Bool = false
): ArrayList<SvgElement> {
    let result = ArrayList<SvgElement>()
    if (includeRoot && predicate(root)) {
        result.add(root)
    }
    collectDescendantsDfs(root, predicate, result)
    result
}

private func collectDescendantsDfs(
    element: SvgElement,
    predicate: (SvgElement) -> Bool,
    result: ArrayList<SvgElement>
): Unit {
    for (node in element.children) {
        match (node) {
            case ElementNode(child) =>
                if (predicate(child)) {
                    result.add(child)
                }
                collectDescendantsDfs(child, predicate, result)
            case _ => ()
        }
    }
}

internal func qwenClassTokens(element: SvgElement): Array<String> {
    match (element.attr("class")) {
        case Some(value) =>
            let tokens = ArrayList<String>()
            for (part in value.split(" ")) {
                let token = part.trimAscii()
                if (!token.isEmpty()) {
                    tokens.add(token)
                }
            }
            tokens.toArray()
        case None => Array<String>()
    }
}

internal func qwenHasClassToken(element: SvgElement, token: String): Bool {
    for (item in qwenClassTokens(element)) {
        if (item == token) {
            return true
        }
    }
    false
}
