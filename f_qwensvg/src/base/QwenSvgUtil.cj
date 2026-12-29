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
package fountain::f_qwensvg.base

import std.collection.*
import std.convert.*
import std.fs.Path
import std.math.*
import fountain::f_svg.*

/** 解析 SVG 文本；XML / SVG 语法错误包装为 `ParseError`。 */
protected func qwenParseSvgText(text: String): SvgDocument {
    try {
        SvgParser.parse(text)
    } catch (error: SvgException) {
        throw QwenSvgException(error.message, kind: QwenSvgErrorKind.ParseError, path: "document.parse")
    }
}

/** 解析 SVG 字节；XML / SVG 语法错误包装为 `ParseError`。 */
protected func qwenParseSvgBytes(bytes: Array<Byte>): SvgDocument {
    try {
        SvgParser.parse(bytes)
    } catch (error: SvgException) {
        throw QwenSvgException(error.message, kind: QwenSvgErrorKind.ParseError, path: "document.parse")
    }
}

/** 解析 SVG 文件；XML / SVG 语法错误包装为 `ParseError`。 */
protected func qwenParseSvgPath(path: Path): SvgDocument {
    try {
        SvgParser.parse(path)
    } catch (error: SvgException) {
        throw QwenSvgException(error.message, kind: QwenSvgErrorKind.ParseError, path: "document.parse")
    }
}

/** 音频/动画资源上限（审查修复 #1/#12/#18）。 */
protected let MAX_AUDIO_SAMPLE_RATE: Int64 = 192000
protected let MAX_AUDIO_WINDOW_N: Int64 = 2048
protected let MAX_AUDIO_SAMPLES: Int64 = 8000000
protected let MAX_CSS_STYLE_BYTES: Int64 = 1000000
protected let MAX_CSS_KEYFRAME_OFFSETS: Int64 = 1024
protected let MAX_CSS_DECLARATIONS: Int64 = 256
protected let MAX_CSS_ITERATION_COUNT: Float64 = 1000000.0
protected let MAX_CSS_TIME_SECONDS: Float64 = 1000000000.0
protected let MIN_CSS_POSITIVE_DURATION: Float64 = 1.0e-9

/** 解析有限浮点数；空白与 NaN / Inf 视为非法。 */
protected func qwenParseFloat(text: String): ?Float64 {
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

/** 解析整数（十进制，可带正负号）；溢出（含 Int64.MIN）返回 None。 */
protected func qwenParseInt(text: String): ?Int64 {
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
    let limit: UInt64 = if (negative) { 0x8000000000000000u64 } else { 0x7FFFFFFFFFFFFFFFu64 }
    var magnitude: UInt64 = 0
    while (index < trimmed.size) {
        let ch = trimmed[index]
        if (ch < b'0' || ch > b'9') {
            return None
        }
        let digit = UInt64(ch - b'0')
        if (magnitude > (limit - digit) / 10u64) {
            return None
        }
        magnitude = magnitude * 10u64 + digit
        index++
    }
    if (negative) {
        if (magnitude == 0x8000000000000000u64) {
            Int64.Min
        } else {
            -Int64(magnitude)
        }
    } else {
        Int64(magnitude)
    }
}

/** 解析无符号 64 位整数；负数/溢出/非法字符返回 None。 */
protected func qwenParseUInt64(text: String): ?UInt64 {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return None
    }
    let limit: UInt64 = 0xFFFFFFFFFFFFFFFFu64
    var magnitude: UInt64 = 0
    for (i in 0..trimmed.size) {
        let ch = trimmed[i]
        if (ch < b'0' || ch > b'9') {
            return None
        }
        let digit = UInt64(ch - b'0')
        if (magnitude > (limit - digit) / 10u64) {
            return None
        }
        magnitude = magnitude * 10u64 + digit
    }
    Some(magnitude)
}

/** 解析带 s / ms 后缀（或纯数字秒）的时间值，用于 CSS 与音频时间。 */
protected func qwenParseTimeSeconds(text: String, allowNegative!: Bool = false): ?Float64 {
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
protected func qwenParseNumberStripUnit(text: String): ?Float64 {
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

protected func qwenFirstNumber(text: String): Float64 {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return 0.0
    }
    // 取第一个逗号 / 空白分隔的数值
    var end = 0
    while (end < trimmed.size) {
        let ch = trimmed[end]
        if (ch == b',' || ch == b' ' || ch == b'\t' || ch == b'\n' || ch == b'\r' || ch == b'\f') {
            break
        }
        end++
    }
    match (qwenParseNumberStripUnit(trimmed[0..end])) {
        case Some(value) => value
        case None => 0.0
    }
}

protected func qwenClampFloat(value: Float64, low: Float64, high: Float64): Float64 {
    if (value < low) {
        low
    } else if (value > high) {
        high
    } else {
        value
    }
}

protected func qwenFormatNumber(value: Float64): String {
    if (value == 0.0) {
        return "0"
    }
    formatSvgNumber(value)
}

protected func qwenFormatTime(seconds: Float64): String {
    "${qwenFormatPreciseNumber(seconds)}s"
}

/** 音频序列化专用数值格式化：常规值走 formatSvgNumber，极小非零值保留科学计数法避免被折叠为 0。 */
protected func qwenFormatPreciseNumber(value: Float64): String {
    if (value == 0.0) {
        return "0"
    }
    let magnitude = if (value < 0.0) { -value } else { value }
    if (magnitude >= 1.0e-6) {
        return formatSvgNumber(value)
    }
    let scaled = Int64(round(value * 1.0e15))
    if (scaled == 0) {
        return "0"
    }
    let negative = scaled < 0
    let absScaled = if (negative) { -scaled } else { scaled }
    let digits = "${absScaled}"
    let padded = StringBuilder()
    for (_ in digits.size..15) {
        padded.append("0")
    }
    padded.append(digits)
    let all = padded.toString()
    var end = all.size
    while (end > 0 && all[end - 1] == b'0') {
        end--
    }
    let builder = StringBuilder()
    if (negative) {
        builder.append("-")
    }
    builder.append("0.")
    builder.append(all[0..end])
    builder.toString()
}

/** XML 属性转义：防止属性闭合/元素注入并保证输出良构。 */
protected func qwenEscapeXmlAttr(text: String): String {
    let builder = StringBuilder()
    for (i in 0..text.size) {
        let ch = text[i]
        if (ch == b'&') {
            builder.append("&amp;")
        } else if (ch == b'<') {
            builder.append("&lt;")
        } else if (ch == b'>') {
            builder.append("&gt;")
        } else if (ch == b'"') {
            builder.append("&quot;")
        } else if (ch == b'\'') {
            builder.append("&apos;")
        } else {
            builder.append(text[i..i + 1])
        }
    }
    builder.toString()
}

/** 按属性别名列表读取第一个存在的非空属性。 */
protected func qwenAttrAny(element: SvgElement, names: Array<String>): ?String {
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
protected func qwenInsideTag(element: SvgElement, tag: String): Bool {
    if (element.tag == tag) {
        return true
    }
    match (element.parent) {
        case Some(parent) => qwenInsideTag(parent, tag)
        case None => false
    }
}

/** 深度优先收集所有满足谓词的后代元素（不含根自身，除非 includeRoot）。 */
protected func qwenCollectDescendants(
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

protected func qwenClassTokens(element: SvgElement): Array<String> {
    match (element.attr("class")) {
        case Some(value) =>
            let tokens = ArrayList<String>()
            var start = -1
            var index = 0
            while (index <= value.size) {
                let atEnd = index == value.size
                let ch: Byte = if (atEnd) { 0 } else { value[index] }
                let isSep = atEnd || ch == b' ' || ch == b'\t' || ch == b'\n' || ch == b'\r' || ch == b'\f'
                if (isSep) {
                    if (start >= 0) {
                        tokens.add(value[start..index])
                        start = -1
                    }
                } else if (start < 0) {
                    start = index
                }
                index++
            }
            tokens.toArray()
        case None => Array<String>()
    }
}

protected func qwenHasClassToken(element: SvgElement, token: String): Bool {
    for (item in qwenClassTokens(element)) {
        if (item == token) {
            return true
        }
    }
    false
}
