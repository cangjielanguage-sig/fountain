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
import std.math.*
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

private let SUPPORTED_CSS_ANIMATED_PROPERTIES: Array<String> = [
    "transform", "opacity", "visibility", "display", "fill", "stroke", "stroke-width",
    "stroke-dasharray", "stroke-dashoffset", "stroke-opacity", "stroke-linecap", "stroke-linejoin",
    "fill-opacity", "fill-rule", "stop-opacity", "color", "font-size", "font-weight",
    "text-anchor", "x", "y", "cx", "cy", "r", "width", "height"
]

private func isSupportedCssProperty(property: String): Bool {
    for (item in SUPPORTED_CSS_ANIMATED_PROPERTIES) {
        if (item == property) {
            return true
        }
    }
    false
}

private func addWarningOnce(warnings: ArrayList<String>, message: String): Unit {
    if (!warnings.contains(message)) {
        warnings.add(message)
    }
}

internal class CssDecl {
    let name: String
    let value: String

    init(name: String, value: String) {
        this.name = name
        this.value = value
    }
}

/** 一个关键帧偏移处的声明集合。 */
public class CssKeyframeStop {
    public let offset: Float64
    public let declarations: HashMap<String, String>

    internal init(offset: Float64, declarations: HashMap<String, String>) {
        this.offset = offset
        this.declarations = declarations
    }

    /** 读取属性值（属性名小写）。 */
    public func valueOf(property: String): ?String {
        this.declarations.get(property.toAsciiLower())
    }
}

/** CSS `@keyframes` 规则。 */
public class CssKeyframesRule {
    public let name: String
    public let stops: ArrayList<CssKeyframeStop>

    internal init(name: String, stops: ArrayList<CssKeyframeStop>) {
        this.name = name
        this.stops = stops
    }
}

/** 一条 CSS 动画声明。 */
public class CssAnimation {
    public let selector: String
    public let name: String
    public let duration: Float64
    public let delay: Float64
    public let iterationCount: Float64
    public let timingFunction: String
    public let fillMode: String
    public let direction: String

    internal init(
        selector: String,
        name: String,
        duration: Float64,
        delay: Float64,
        iterationCount: Float64,
        timingFunction: String,
        fillMode: String,
        direction: String
    ) {
        this.selector = selector
        this.name = name
        this.duration = duration
        this.delay = delay
        this.iterationCount = iterationCount
        this.timingFunction = timingFunction
        this.fillMode = fillMode
        this.direction = direction
    }
}

internal class CssParsedShorthand {
    var name: String = ""
    var duration: Float64 = 0.0
    var delay: Float64 = 0.0
    var timingFunction: String = "linear"
    var iterationCount: Float64 = 1.0
    var fillMode: String = "none"
    var direction: String = "normal"
}

/** 解析并求值一份 CSS 文本中的 `@keyframes` 与 `animation*`。 */
internal class CssAnimationSet {
    let keyframeRules: ArrayList<CssKeyframesRule>
    let animations: ArrayList<CssAnimation>
    let warnings: ArrayList<String>

    init(
        keyframeRules: ArrayList<CssKeyframesRule>,
        animations: ArrayList<CssAnimation>,
        warnings: ArrayList<String>
    ) {
        this.keyframeRules = keyframeRules
        this.animations = animations
        this.warnings = warnings
    }

    static func parse(cssText: String): CssAnimationSet {
        if (cssText.size > MAX_CSS_STYLE_BYTES) {
            throw qwenInvalidAnimation("CSS 文本超出大小上限", path: "css.style")
        }
        let cleaned = stripCssComments(cssText)
        let rules = ArrayList<CssKeyframesRule>()
        let animations = ArrayList<CssAnimation>()
        let warnings = ArrayList<String>()
        let lower = cleaned.toAsciiLower()
        var index = 0
        while (index < cleaned.size) {
            index = skipCssSpaces(cleaned, index)
            if (index >= cleaned.size) {
                break
            }
            if (index + 10 <= cleaned.size && lower[index..index + 10] == "@keyframes" &&
                (index + 10 == cleaned.size || !isCssIdentByte(cleaned[index + 10]))) {
                var cursor = skipCssSpaces(cleaned, index + 10)
                let nameStart = cursor
                while (cursor < cleaned.size && cleaned[cursor] != b'{' && cleaned[cursor] != b' ' &&
                    cleaned[cursor] != b'\t' && cleaned[cursor] != b'\n' && cleaned[cursor] != b'\r') {
                    cursor++
                }
                if (cursor == nameStart) {
                    throw qwenInvalidAnimation("@keyframes 缺少名称", path: "css.keyframes")
                }
                let rawName = cleaned[nameStart..cursor].trimAscii()
                let name = stripCssQuotes(rawName)
                cursor = skipCssSpaces(cleaned, cursor)
                if (cursor >= cleaned.size || cleaned[cursor] != b'{') {
                    throw qwenInvalidAnimation("@keyframes ${name} 缺少规则块", path: "css.keyframes.${name}")
                }
                let close = findCssMatchingBrace(cleaned, cursor)
                if (close < 0) {
                    throw qwenInvalidAnimation("@keyframes ${name} 花括号不匹配", path: "css.keyframes.${name}")
                }
                let body = cleaned[cursor + 1..close]
                let stops = parseKeyframesBody(name, body, warnings)
                rules.add(CssKeyframesRule(name, stops))
                index = close + 1
                continue
            }
            if (cleaned[index] == b'@') {
                var cursor = index
                while (cursor < cleaned.size && cleaned[cursor] != b'{' && cleaned[cursor] != b';') {
                    cursor++
                }
                if (cursor >= cleaned.size) {
                    break
                }
                if (cleaned[cursor] == b';') {
                    index = cursor + 1
                } else {
                    let close = findCssMatchingBrace(cleaned, cursor)
                    if (close < 0) {
                        break
                    }
                    index = close + 1
                }
                continue
            }
            let brace = findCssNextBrace(cleaned, index)
            if (brace < 0) {
                break
            }
            let selector = cleaned[index..brace].trimAscii()
            let close = findCssMatchingBrace(cleaned, brace)
            if (close < 0) {
                throw qwenInvalidAnimation("CSS 规则花括号不匹配", path: "css.${selector}")
            }
            let body = cleaned[brace + 1..close]
            let decls = parseCssDeclarations(body)
            parseAnimationRules(selector, decls, animations, warnings)
            index = close + 1
        }
        CssAnimationSet(rules, animations, warnings)
    }

    /** 所有动画总时长的最大值；无限迭代返回正无穷。 */
    func totalDuration(): Float64 {
        var result = 0.0
        for (animation in this.animations) {
            if (animation.iterationCount.isInf()) {
                return Float64.Inf
            }
            let total = animation.delay + animation.duration * animation.iterationCount
            if (total > result) {
                result = total
            }
        }
        result
    }

    func findRule(name: String): ?CssKeyframesRule {
        for (rule in this.keyframeRules) {
            if (rule.name == name) {
                return Some(rule)
            }
        }
        None
    }

    /** 基于文档收集未匹配选择器与缺失规则的告警（构造期调用一次）。 */
    func collectDocumentWarnings(document: SvgDocument): Unit {
        for (animation in this.animations) {
            let targets = ArrayList<SvgElement>()
            collectMatchingElements(document.root, animation.selector, targets, true)
            if (targets.isEmpty()) {
                addWarningOnce(this.warnings, "选择器未匹配任何元素: ${animation.selector}")
            }
            if (this.findRule(animation.name).isNone()) {
                addWarningOnce(this.warnings, "动画缺少关键帧规则: ${animation.name}")
            }
        }
    }

    /** 在给定时间把全部 CSS 动画写入快照文档。 */
    func apply(document: SvgDocument, time: Float64): Unit {
        for (animation in this.animations) {
            let fraction = match (computeEasedFraction(animation, time)) {
                case Some(value) => value
                case None => continue
            }
            let rule = match (this.findRule(animation.name)) {
                case Some(value) => value
                case None => continue
            }
            let targets = ArrayList<SvgElement>()
            collectMatchingElements(document.root, animation.selector, targets, true)
            if (targets.isEmpty()) {
                continue
            }
            let values = evaluateKeyframes(rule, fraction)
            for (target in targets) {
                for ((property, value) in values) {
                    applyCssProperty(target, property, value)
                }
            }
        }
    }
}

private func stripCssComments(text: String): String {
    let out = StringBuilder()
    var index = 0
    while (index < text.size) {
        if (index + 1 < text.size && text[index] == b'/' && text[index + 1] == b'*') {
            index += 2
            while (index + 1 < text.size && !(text[index] == b'*' && text[index + 1] == b'/')) {
                index++
            }
            index += 2
            continue
        }
        let start = index
        while (index < text.size) {
            if (index + 1 < text.size && text[index] == b'/' && text[index + 1] == b'*') {
                break
            }
            index++
        }
        out.append(text[start..index])
    }
    out.toString()
}

private func skipCssSpaces(text: String, from: Int64): Int64 {
    var index = from
    while (index < text.size) {
        let ch = text[index]
        if (ch == b' ' || ch == b'\t' || ch == b'\n' || ch == b'\r') {
            index++
        } else {
            break
        }
    }
    index
}

private func findCssMatchingBrace(text: String, openIndex: Int64): Int64 {
    var depth = 0
    var index = openIndex
    var quoteByte: Byte = 0
    while (index < text.size) {
        let ch = text[index]
        if (quoteByte != 0) {
            if (ch == quoteByte) {
                quoteByte = 0
            }
        } else if (ch == b'"' || ch == b'\'') {
            quoteByte = ch
        } else if (ch == b'{') {
            depth++
        } else if (ch == b'}') {
            depth--
            if (depth == 0) {
                return index
            }
        }
        index++
    }
    -1
}

private func findCssNextBrace(text: String, from: Int64): Int64 {
    var index = from
    var quoteByte: Byte = 0
    while (index < text.size) {
        let ch = text[index]
        if (quoteByte != 0) {
            if (ch == quoteByte) {
                quoteByte = 0
            }
        } else if (ch == b'"' || ch == b'\'') {
            quoteByte = ch
        } else if (ch == b'{') {
            return index
        }
        index++
    }
    -1
}

private func stripCssQuotes(text: String): String {
    let trimmed = text.trimAscii()
    if (trimmed.size >= 2 &&
        ((trimmed[0] == b'"' && trimmed[trimmed.size - 1] == b'"') ||
         (trimmed[0] == b'\'' && trimmed[trimmed.size - 1] == b'\''))) {
        return trimmed[1..trimmed.size - 1]
    }
    trimmed
}

private func splitTopLevel(text: String, delimiter: Byte): Array<String> {
    let parts = ArrayList<String>()
    var depth = 0
    var quoteByte: Byte = 0
    var start = 0
    var index = 0
    while (index < text.size) {
        let ch = text[index]
        if (quoteByte != 0) {
            if (ch == quoteByte) {
                quoteByte = 0
            }
        } else if (ch == b'"' || ch == b'\'') {
            quoteByte = ch
        } else if (ch == b'(') {
            depth++
        } else if (ch == b')') {
            if (depth > 0) {
                depth--
            }
        } else if (ch == delimiter && depth == 0) {
            parts.add(text[start..index].trimAscii())
            start = index + 1
        }
        index++
    }
    parts.add(text[start..text.size].trimAscii())
    parts.toArray()
}

private func splitCssTokens(text: String): Array<String> {
    let tokens = ArrayList<String>()
    var depth = 0
    var index = 0
    var start = -1
    while (index <= text.size) {
        let atEnd = index == text.size
        let ch: Byte = if (atEnd) { 0 } else { text[index] }
        if (atEnd || (depth == 0 && (ch == b' ' || ch == b'\t' || ch == b'\n' || ch == b'\r'))) {
            if (start >= 0) {
                tokens.add(text[start..index])
                start = -1
            }
        } else {
            if (start < 0) {
                start = index
            }
            if (ch == b'(') {
                depth++
            } else if (ch == b')' && depth > 0) {
                depth--
            }
        }
        index++
    }
    tokens.toArray()
}

private func parseCssDeclarations(block: String): ArrayList<CssDecl> {
    let decls = ArrayList<CssDecl>()
    for (part in splitTopLevel(block, b';')) {
        let trimmed = part.trimAscii()
        if (trimmed.isEmpty()) {
            continue
        }
        var colon = -1
        var depth = 0
        var index = 0
        while (index < trimmed.size) {
            let ch = trimmed[index]
            if (ch == b'(') {
                depth++
            } else if (ch == b')' && depth > 0) {
                depth--
            } else if (ch == b':' && depth == 0) {
                colon = index
                break
            }
            index++
        }
        if (colon <= 0) {
            continue
        }
        let name = trimmed[0..colon].trimAscii().toAsciiLower()
        let value = trimmed[colon + 1..].trimAscii()
        if (!name.isEmpty() && !value.isEmpty()) {
            decls.add(CssDecl(name, value))
        }
    }
    decls
}

private func parseKeyframesBody(
    ruleName: String,
    body: String,
    warnings: ArrayList<String>
): ArrayList<CssKeyframeStop> {
    let stops = ArrayList<CssKeyframeStop>()
    var offsetCount: Int64 = 0
    var index = 0
    while (index < body.size) {
        index = skipCssSpaces(body, index)
        if (index >= body.size) {
            break
        }
        let brace = findCssNextBrace(body, index)
        if (brace < 0) {
            break
        }
        let selectorText = body[index..brace].trimAscii()
        let close = findCssMatchingBrace(body, brace)
        if (close < 0) {
            throw qwenInvalidAnimation("@keyframes ${ruleName} 花括号不匹配", path: "css.keyframes.${ruleName}")
        }
        let decls = parseCssDeclarations(body[brace + 1..close])
        if (decls.size > MAX_CSS_DECLARATIONS) {
            throw qwenInvalidAnimation("关键帧块声明数量超出上限", path: "css.keyframes.${ruleName}")
        }
        let map = HashMap<String, String>()
        for (decl in decls) {
            map.add(decl.name, decl.value)
            if (!isSupportedCssProperty(decl.name)) {
                addWarningOnce(warnings, "不支持的动画属性: ${decl.name}")
            }
        }
        for (item in splitTopLevel(selectorText, b',')) {
            offsetCount++
            if (offsetCount > MAX_CSS_KEYFRAME_OFFSETS) {
                throw qwenInvalidAnimation("关键帧偏移数量超出上限", path: "css.keyframes.${ruleName}")
            }
            let offset = parseKeyframeOffset(item, ruleName)
            stops.add(CssKeyframeStop(offset, map))
        }
        index = close + 1
    }
    stableSortCssStops(stops)
    stops
}

/** 稳定归并排序，按偏移升序，O(k log k)。 */
private func stableSortCssStops(stops: ArrayList<CssKeyframeStop>): Unit {
    let n = stops.size
    if (n <= 1) {
        return
    }
    let src = stops.toArray()
    let dst = Array<CssKeyframeStop>(n, {i => src[i]})
    var width: Int64 = 1
    while (width < n) {
        var start: Int64 = 0
        while (start < n) {
            let mid = if (start + width < n) { start + width } else { n }
            let end = if (start + 2 * width < n) { start + 2 * width } else { n }
            var i = start
            var j = mid
            var k = start
            while (i < mid && j < end) {
                if (src[i].offset <= src[j].offset) {
                    dst[k] = src[i]
                    i++
                } else {
                    dst[k] = src[j]
                    j++
                }
                k++
            }
            while (i < mid) {
                dst[k] = src[i]
                i++
                k++
            }
            while (j < end) {
                dst[k] = src[j]
                j++
                k++
            }
            start = end
        }
        for (t in 0..n) {
            src[t] = dst[t]
        }
        width *= 2
    }
    for (t in 0..n) {
        stops[t] = src[t]
    }
}

private func parseKeyframeOffset(text: String, ruleName: String): Float64 {
    let lower = text.trimAscii().toAsciiLower()
    if (lower == "from") {
        return 0.0
    }
    if (lower == "to") {
        return 1.0
    }
    if (lower.endsWith("%")) {
        match (qwenParseFloat(lower[0..lower.size - 1])) {
            case Some(percent) =>
                if (percent < 0.0 || percent > 100.0) {
                    throw qwenInvalidAnimation("关键帧偏移超出 [0%, 100%]：${text}",
                        path: "css.keyframes.${ruleName}")
                }
                return percent / 100.0
            case None => ()
        }
    }
    throw qwenInvalidAnimation("无法解析关键帧偏移：${text}", path: "css.keyframes.${ruleName}")
}

private func isTimingKeyword(token: String): Bool {
    if (token == "linear" || token == "ease" || token == "ease-in" || token == "ease-out" ||
        token == "ease-in-out") {
        return true
    }
    token.startsWith("steps(") || token.startsWith("cubic-bezier(")
}

internal func normalizeTimingFunction(text: String, path!: String = "css.animation"): String {
    let lower = text.trimAscii().toAsciiLower()
    if (lower == "linear" || lower == "ease" || lower == "ease-in" || lower == "ease-out" ||
        lower == "ease-in-out") {
        return lower
    }
    if (lower.startsWith("steps(") && lower.endsWith(")")) {
        let inner = lower[6..lower.size - 1].trimAscii()
        let parts = splitTopLevel(inner, b',')
        if (parts.isEmpty()) {
            throw qwenInvalidAnimation("steps() 缺少参数", path: path)
        }
        let count = match (qwenParseInt(parts[0].trimAscii())) {
            case Some(value) =>
                if (value <= 0) {
                    throw qwenInvalidAnimation("steps() 的步数必须为正", path: path)
                }
                value
            case None => throw qwenInvalidAnimation("steps() 的步数不是整数", path: path)
        }
        var position = "end"
        if (parts.size > 1) {
            let raw = parts[1].trimAscii()
            if (raw == "end" || raw == "jump-end") {
                position = "end"
            } else if (raw == "start" || raw == "jump-start") {
                position = "start"
            } else {
                throw qwenInvalidAnimation("不支持的 steps() 位置：${raw}", path: path)
            }
        }
        return "steps(${count},${position})"
    }
    if (lower.startsWith("cubic-bezier(") && lower.endsWith(")")) {
        let inner = lower[12..lower.size - 1].trimAscii()
        let parts = splitTopLevel(inner, b',')
        if (parts.size != 4) {
            throw qwenInvalidAnimation("cubic-bezier() 需要 4 个参数", path: path)
        }
        let nums = ArrayList<Float64>()
        for (part in parts) {
            match (qwenParseFloat(part)) {
                case Some(value) => nums.add(value)
                case None => throw qwenInvalidAnimation("cubic-bezier() 参数非法", path: path)
            }
        }
        "cubic-bezier(${qwenFormatNumber(nums[0])},${qwenFormatNumber(nums[1])},${qwenFormatNumber(nums[2])},${qwenFormatNumber(nums[3])})"
    } else {
        "linear"
    }
}

private func validateCssDuration(seconds: Float64, token: String, path: String): Float64 {
    if (seconds.isNaN() || seconds.isInf() || seconds > MAX_CSS_TIME_SECONDS) {
        throw qwenInvalidAnimation("动画时长超出允许范围：${token}", path: path)
    }
    if (seconds < 0.0) {
        throw qwenInvalidAnimation("动画时长不能为负：${token}", path: path)
    }
    if (seconds > 0.0 && seconds < MIN_CSS_POSITIVE_DURATION) {
        throw qwenInvalidAnimation("动画时长低于最小正时长：${token}", path: path)
    }
    seconds
}

private func validateCssDelay(seconds: Float64, token: String, path: String): Float64 {
    let magnitude = if (seconds < 0.0) { -seconds } else { seconds }
    if (seconds.isNaN() || seconds.isInf() || magnitude > MAX_CSS_TIME_SECONDS) {
        throw qwenInvalidAnimation("动画延迟超出允许范围：${token}", path: path)
    }
    seconds
}

private func parseTimeValue(text: String, path: String, allowNegative: Bool): Float64 {
    let value = match (qwenParseTimeSeconds(text, allowNegative: allowNegative)) {
        case Some(seconds) => seconds
        case None => throw qwenInvalidAnimation("非法时间值：${text}", path: path)
    }
    if (allowNegative) {
        validateCssDelay(value, text, path)
    } else {
        validateCssDuration(value, text, path)
    }
}

private func parseIterationValue(text: String, path: String): Float64 {
    let lower = text.trimAscii().toAsciiLower()
    if (lower == "infinite") {
        return Float64.Inf
    }
    match (qwenParseFloat(lower)) {
        case Some(value) =>
            if (value.isNaN() || value.isInf()) {
                throw qwenInvalidAnimation("非法迭代次数：${text}", path: path)
            }
            if (value < 0.0) {
                throw qwenInvalidAnimation("迭代次数不能为负：${text}", path: path)
            }
            if (value > MAX_CSS_ITERATION_COUNT) {
                throw qwenInvalidAnimation("迭代次数超出允许范围：${text}", path: path)
            }
            value
        case None => throw qwenInvalidAnimation("非法迭代次数：${text}", path: path)
    }
}

private func parseAnimationRules(
    selector: String,
    decls: ArrayList<CssDecl>,
    animations: ArrayList<CssAnimation>,
    warnings: ArrayList<String>
): Unit {
    let map = HashMap<String, String>()
    for (decl in decls) {
        map.add(decl.name, decl.value)
    }
    let path = "css.${selector}"
    let shorts = ArrayList<CssAnimation>()
    match (map.get("animation")) {
        case Some(value) =>
            for (part in splitTopLevel(value, b',')) {
                if (part.isEmpty()) {
                    continue
                }
                let parsed = parseAnimationShorthand(part, path)
                let name = parsed.name.trimAscii()
                if (name.isEmpty() || name.toAsciiLower() == "none") {
                    continue
                }
                shorts.add(
                    CssAnimation(
                        selector,
                        name,
                        parsed.duration,
                        parsed.delay,
                        parsed.iterationCount,
                        parsed.timingFunction,
                        parsed.fillMode,
                        parsed.direction
                    )
                )
            }
        case None => ()
    }
    let longKeys = [
        "animation-name", "animation-duration", "animation-delay", "animation-timing-function",
        "animation-iteration-count", "animation-fill-mode", "animation-direction"
    ]
    var hasLonghand = false
    for (key in longKeys) {
        if (map.contains(key)) {
            hasLonghand = true
        }
    }
    if (!hasLonghand) {
        for (item in shorts) {
            animations.add(item)
        }
        return
    }
    // 先校验长写列表
    let names = match (map.get("animation-name")) {
        case Some(value) => splitTopLevel(value, b',')
        case None =>
            let fallback = ArrayList<String>()
            for (item in shorts) {
                fallback.add(item.name)
            }
            fallback.toArray()
    }
    let durations = parseLonghandTimes(map, "animation-duration", path, false)
    let delays = parseLonghandTimes(map, "animation-delay", path, true)
    let iterations = parseLonghandIterations(map, "animation-iteration-count", path)
    let timings = parseLonghandTimings(map, "animation-timing-function", path)
    let fills = parseLonghandKeywords(map, "animation-fill-mode", "none", path, warnings)
    let directions = parseLonghandKeywords(map, "animation-direction", "normal", path, warnings)
    for (i in 0..names.size) {
        let rawName = names[i].trimAscii()
        if (rawName.isEmpty() || rawName.toAsciiLower() == "none") {
            continue
        }
        let duration = pickTime(durations, i, if (i < shorts.size) { shorts[i].duration } else { 0.0 })
        let delay = pickTime(delays, i, if (i < shorts.size) { shorts[i].delay } else { 0.0 })
        let iteration = if (iterations.isEmpty()) {
            if (i < shorts.size) { shorts[i].iterationCount } else { 1.0 }
        } else {
            iterations[minOf(i, iterations.size - 1)]
        }
        let timing = if (timings.isEmpty()) {
            if (i < shorts.size) { shorts[i].timingFunction } else { "linear" }
        } else {
            timings[minOf(i, timings.size - 1)]
        }
        let fill = if (fills.isEmpty()) {
            if (i < shorts.size) { shorts[i].fillMode } else { "none" }
        } else {
            fills[minOf(i, fills.size - 1)]
        }
        let direction = if (directions.isEmpty()) {
            if (i < shorts.size) { shorts[i].direction } else { "normal" }
        } else {
            directions[minOf(i, directions.size - 1)]
        }
        animations.add(CssAnimation(selector, rawName, duration, delay, iteration, timing, fill, direction))
    }
}

private func parseAnimationShorthand(part: String, path: String): CssParsedShorthand {
    let parsed = CssParsedShorthand()
    var durationSet = false
    var delaySet = false
    for (token in splitCssTokens(part)) {
        let lower = token.toAsciiLower()
        if (lower == "infinite") {
            parsed.iterationCount = Float64.Inf
            continue
        }
        if (isTimingKeyword(lower)) {
            parsed.timingFunction = normalizeTimingFunction(lower, path: path)
            continue
        }
        if (lower == "forwards" || lower == "backwards" || lower == "both") {
            parsed.fillMode = lower
            continue
        }
        if (lower == "alternate" || lower == "alternate-reverse") {
            parsed.direction = lower
            continue
        }
        if ((lower == "normal" || lower == "reverse") && !parsed.name.isEmpty()) {
            parsed.direction = lower
            continue
        }
        if (lower == "running" || lower == "paused") {
            continue
        }
        if (isNumberLike(lower)) {
            parsed.iterationCount = parseIterationValue(token, path)
            continue
        }
        if (startsWithCssNumberLike(lower)) {
            let value = match (qwenParseTimeSeconds(token, allowNegative: true)) {
                case Some(seconds) => seconds
                case None => throw qwenInvalidAnimation("非法动画时间：${token}", path: path)
            }
            if (!durationSet) {
                parsed.duration = validateCssDuration(value, token, path)
                durationSet = true
            } else if (!delaySet) {
                parsed.delay = validateCssDelay(value, token, path)
                delaySet = true
            }
            continue
        }
        if (parsed.name.isEmpty()) {
            parsed.name = token
        }
    }
    parsed
}

private func startsWithCssNumberLike(text: String): Bool {
    if (text.isEmpty()) {
        return false
    }
    let first = text[0]
    (first >= b'0' && first <= b'9') || first == b'+' || first == b'-' || first == b'.'
}

private func isNumberLike(text: String): Bool {
    if (text.isEmpty()) {
        return false
    }
    match (qwenParseFloat(text)) {
        case Some(_) => true
        case None => false
    }
}

private func parseLonghandTimes(
    map: HashMap<String, String>,
    key: String,
    path: String,
    allowNegative: Bool
): Array<Float64> {
    let result = ArrayList<Float64>()
    match (map.get(key)) {
        case Some(value) =>
            for (part in splitTopLevel(value, b',')) {
                let seconds = parseTimeValue(part, path, allowNegative)
                if (!allowNegative && seconds < 0.0) {
                    throw qwenInvalidAnimation("时间不能为负：${part}", path: path)
                }
                result.add(seconds)
            }
        case None => ()
    }
    result.toArray()
}

private func parseLonghandIterations(map: HashMap<String, String>, key: String, path: String): Array<Float64> {
    let result = ArrayList<Float64>()
    match (map.get(key)) {
        case Some(value) =>
            for (part in splitTopLevel(value, b',')) {
                result.add(parseIterationValue(part, path))
            }
        case None => ()
    }
    result.toArray()
}

private func parseLonghandTimings(map: HashMap<String, String>, key: String, path: String): Array<String> {
    let result = ArrayList<String>()
    match (map.get(key)) {
        case Some(value) =>
            for (part in splitTopLevel(value, b',')) {
                result.add(normalizeTimingFunction(part, path: path))
            }
        case None => ()
    }
    result.toArray()
}

private func parseLonghandKeywords(
    map: HashMap<String, String>,
    key: String,
    fallback: String,
    path: String,
    warnings: ArrayList<String>
): Array<String> {
    let result = ArrayList<String>()
    match (map.get(key)) {
        case Some(value) =>
            for (part in splitTopLevel(value, b',')) {
                let lower = part.toAsciiLower()
                if (lower == "forwards" || lower == "backwards" || lower == "both" || lower == "none" ||
                    lower == "normal" || lower == "reverse" || lower == "alternate" ||
                    lower == "alternate-reverse") {
                    result.add(lower)
                } else {
                    addWarningOnce(warnings, "${path}: 未知关键字 ${part}")
                    result.add(fallback)
                }
            }
        case None => ()
    }
    result.toArray()
}

private func pickTime(values: Array<Float64>, index: Int64, fallback: Float64): Float64 {
    if (values.isEmpty()) {
        fallback
    } else {
        values[minOf(index, values.size - 1)]
    }
}

private func minOf(a: Int64, b: Int64): Int64 {
    if (a < b) { a } else { b }
}

/** 匹配逗号分隔的选择器列表。 */
internal func cssElementMatches(element: SvgElement, selectorList: String): Bool {
    for (item in splitTopLevel(selectorList, b',')) {
        if (cssElementMatchesSingle(element, item)) {
            return true
        }
    }
    false
}

private func cssElementMatchesSingle(element: SvgElement, rawSelector: String): Bool {
    let selector = rawSelector.trimAscii()
    if (selector.isEmpty()) {
        return false
    }
    // 取最后一个简单选择器（忽略组合符）
    var start = 0
    var i = 0
    while (i < selector.size) {
        let ch = selector[i]
        if (ch == b' ' || ch == b'\t' || ch == b'\n' || ch == b'\r' || ch == b'>' || ch == b'+' ||
            ch == b'~') {
            start = i + 1
        }
        i++
    }
    var simple = selector[start..selector.size].trimAscii()
    // 去掉伪类 / 伪元素
    match (simple.indexOf(":")) {
        case Some(pseudo) => simple = simple[0..pseudo]
        case None => ()
    }
    if (simple.isEmpty() || simple == "*") {
        return simple == "*"
    }
    var pos = 0
    // 标签部分
    if (simple[0] != b'.' && simple[0] != b'#') {
        while (pos < simple.size && simple[pos] != b'.' && simple[pos] != b'#') {
            pos++
        }
        let tag = simple[0..pos]
        if (tag != element.tag) {
            return false
        }
    }
    while (pos < simple.size) {
        let marker = simple[pos]
        pos++
        let tokenStart = pos
        while (pos < simple.size && simple[pos] != b'.' && simple[pos] != b'#') {
            pos++
        }
        let token = simple[tokenStart..pos]
        if (marker == b'.') {
            if (!qwenHasClassToken(element, token)) {
                return false
            }
        } else if (marker == b'#') {
            match (element.attr("id")) {
                case Some(id) =>
                    if (id != token) {
                        return false
                    }
                case None => return false
            }
        } else {
            return false
        }
    }
    true
}

private func collectMatchingElements(
    element: SvgElement,
    selector: String,
    result: ArrayList<SvgElement>,
    includeSelf: Bool
): Unit {
    if (includeSelf && cssElementMatches(element, selector)) {
        result.add(element)
    }
    for (node in element.children) {
        match (node) {
            case ElementNode(child) =>
                collectMatchingElements(child, selector, result, true)
            case _ => ()
        }
    }
}

private func evaluateKeyframes(rule: CssKeyframesRule, progress: Float64): HashMap<String, String> {
    let result = HashMap<String, String>()
    let properties = ArrayList<String>()
    let seen = HashMap<String, Bool>()
    for (stop in rule.stops) {
        for ((key, _) in stop.declarations) {
            if (!seen.contains(key)) {
                seen.add(key, true)
                properties.add(key)
            }
        }
    }
    for (property in properties) {
        let offsets = ArrayList<Float64>()
        let values = ArrayList<String>()
        for (stop in rule.stops) {
            match (stop.declarations.get(property)) {
                case Some(value) =>
                    offsets.add(stop.offset)
                    values.add(value)
                case None => ()
            }
        }
        if (offsets.isEmpty()) {
            continue
        }
        let value = if (progress <= offsets[0]) {
            values[0]
        } else if (progress >= offsets[offsets.size - 1]) {
            values[values.size - 1]
        } else {
            var resultValue = values[0]
            for (i in 0..offsets.size - 1) {
                if (progress >= offsets[i] && progress <= offsets[i + 1]) {
                    let span = offsets[i + 1] - offsets[i]
                    let local = if (span <= 0.0) { 1.0 } else { (progress - offsets[i]) / span }
                    resultValue = interpolateCssValue(property, values[i], values[i + 1], local)
                    break
                }
            }
            resultValue
        }
        result.add(property, value)
    }
    result
}

private class CssNumericToken {
    let value: Float64
    let unit: String

    init(value: Float64, unit: String) {
        this.value = value
        this.unit = unit
    }
}

private func parseCssNumericValue(text: String): ?CssNumericToken {
    let trimmed = text.trimAscii()
    if (trimmed.isEmpty()) {
        return None
    }
    var i = 0
    if (trimmed[i] == b'+' || trimmed[i] == b'-') {
        i++
    }
    var digits = 0
    while (i < trimmed.size && trimmed[i] >= b'0' && trimmed[i] <= b'9') {
        i++
        digits++
    }
    if (i < trimmed.size && trimmed[i] == b'.') {
        i++
        while (i < trimmed.size && trimmed[i] >= b'0' && trimmed[i] <= b'9') {
            i++
            digits++
        }
    }
    if (digits == 0) {
        return None
    }
    if (i < trimmed.size && (trimmed[i] == b'e' || trimmed[i] == b'E')) {
        i++
        if (i < trimmed.size && (trimmed[i] == b'+' || trimmed[i] == b'-')) {
            i++
        }
        var expDigits = 0
        while (i < trimmed.size && trimmed[i] >= b'0' && trimmed[i] <= b'9') {
            i++
            expDigits++
        }
        if (expDigits == 0) {
            return None
        }
    }
    let numericText = trimmed[0..i]
    let unit = trimmed[i..]
    for (j in 0..unit.size) {
        let ch = unit[j]
        let isLetter = (ch >= b'a' && ch <= b'z') || (ch >= b'A' && ch <= b'Z') || ch == b'%'
        if (!isLetter) {
            return None
        }
    }
    match (qwenParseFloat(numericText)) {
        case Some(value) =>
            if (value.isNaN() || value.isInf()) {
                None
            } else {
                Some(CssNumericToken(value, unit))
            }
        case None => None
    }
}

private func interpolateCssValue(property: String, from: String, to: String, progress: Float64): String {
    if (property == "transform") {
        return interpolateCssTransform(from, to, progress)
    }
    match ((parseCssNumericValue(from), parseCssNumericValue(to))) {
        case (Some(left), Some(right)) =>
            if (left.unit == right.unit) {
                let value = left.value + (right.value - left.value) * progress
                return qwenFormatNumber(value) + left.unit
            }
        case _ => ()
    }
    if (progress >= 1.0) { to } else { from }
}

private func applyCssProperty(element: SvgElement, property: String, value: String): Unit {
    if (isSupportedCssProperty(property)) {
        element.setAttr(property, value)
    }
}

private func computeEasedFraction(animation: CssAnimation, time: Float64): ?Float64 {
    let fill = animation.fillMode
    let allowsBackwards = fill == "backwards" || fill == "both"
    let allowsForwards = fill == "forwards" || fill == "both"
    if (animation.duration <= 0.0) {
        if (time < animation.delay) {
            return if (allowsBackwards) { applyDirection(animation.direction, 0, 0.0) } else { None }
        }
        return applyDirection(animation.direction, 0, 1.0)
    }
    let elapsed = time - animation.delay
    if (elapsed < 0.0) {
        return if (allowsBackwards) { applyDirection(animation.direction, 0, 0.0) } else { None }
    }
    let total = animation.duration * animation.iterationCount
    if (!animation.iterationCount.isInf() && elapsed >= total) {
        if (!allowsForwards) {
            return None
        }
        let lastIndex = if (animation.iterationCount <= 0.0) {
            0
        } else {
            Int64(ceil(animation.iterationCount)) - 1
        }
        let raw = applyDirection(animation.direction, lastIndex, 1.0)
        return applyTimingFunction(animation.timingFunction, raw)
    }
    let iterationIndex = Int64(floor(elapsed / animation.duration))
    let local = (elapsed - Float64(iterationIndex) * animation.duration) / animation.duration
    let raw = applyDirection(animation.direction, iterationIndex, local)
    applyTimingFunction(animation.timingFunction, raw)
}

private func applyDirection(direction: String, iterationIndex: Int64, local: Float64): Float64 {
    let odd = iterationIndex % 2 != 0
    match (direction) {
        case "reverse" => 1.0 - local
        case "alternate" => if (odd) { 1.0 - local } else { local }
        case "alternate-reverse" => if (odd) { local } else { 1.0 - local }
        case _ => local
    }
}

internal func applyTimingFunction(timing: String, progress: Float64): Float64 {
    let p = qwenClampFloat(progress, 0.0, 1.0)
    let lower = timing.toAsciiLower()
    if (lower == "linear") {
        return p
    }
    if (lower.startsWith("steps(") && lower.endsWith(")")) {
        let inner = lower[6..lower.size - 1].trimAscii()
        let parts = splitTopLevel(inner, b',')
        if (parts.isEmpty()) {
            return p
        }
        let count = qwenParseInt(parts[0].trimAscii()) ?? 1
        if (count <= 0) {
            return p
        }
        let position = if (parts.size > 1) { parts[1].trimAscii() } else { "end" }
        if (position == "start" || position == "jump-start") {
            if (p >= 1.0) {
                return 1.0
            }
            let step = (floor(p * Float64(count)) + 1.0) / Float64(count)
            return qwenClampFloat(step, 0.0, 1.0)
        }
        if (p >= 1.0) {
            return 1.0
        }
        return floor(p * Float64(count)) / Float64(count)
    }
    if (lower.startsWith("cubic-bezier(") && lower.endsWith(")")) {
        let inner = lower[12..lower.size - 1].trimAscii()
        let parts = splitTopLevel(inner, b',')
        if (parts.size == 4) {
            let x1 = qwenParseFloat(parts[0]) ?? 0.25
            let y1 = qwenParseFloat(parts[1]) ?? 0.1
            let x2 = qwenParseFloat(parts[2]) ?? 0.25
            let y2 = qwenParseFloat(parts[3]) ?? 1.0
            return solveCubicBezier(p, x1, y1, x2, y2)
        }
        return p
    }
    match (lower) {
        case "ease" => solveCubicBezier(p, 0.25, 0.1, 0.25, 1.0)
        case "ease-in" => solveCubicBezier(p, 0.42, 0.0, 1.0, 1.0)
        case "ease-out" => solveCubicBezier(p, 0.0, 0.0, 0.58, 1.0)
        case "ease-in-out" => solveCubicBezier(p, 0.42, 0.0, 0.58, 1.0)
        case _ => p
    }
}

private func cubicBezierAxis(u: Float64, p1: Float64, p2: Float64): Float64 {
    let oneMinus = 1.0 - u
    3.0 * oneMinus * oneMinus * u * p1 + 3.0 * oneMinus * u * u * p2 + u * u * u
}

private func solveCubicBezier(x: Float64, x1: Float64, y1: Float64, x2: Float64, y2: Float64): Float64 {
    if (x <= 0.0) {
        return 0.0
    }
    if (x >= 1.0) {
        return 1.0
    }
    var low = 0.0
    var high = 1.0
    var u = x
    for (_ in 0..40) {
        u = (low + high) * 0.5
        let guess = cubicBezierAxis(u, x1, x2)
        if (guess < x) {
            low = u
        } else {
            high = u
        }
    }
    cubicBezierAxis(u, y1, y2)
}
