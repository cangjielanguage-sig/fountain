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
package fountain::f_ui.style

import std.collection.{ArrayList, HashMap}
import std.math.*
import std.convert.*
import fountain::f_gfx.geom.{Color, Vp}
import fountain::f_ui.animation.{EasingKind, applyEasing}
import fountain::f_ui.layout.UiEnv

/** CSS @keyframes 关键帧：percent 为 0..100。 */
public class CssKeyframe {
    public let percent: Float64
    let decls: Array<CssDecl>

    init(percent: Float64, decls: Array<CssDecl>) {
        this.percent = percent
        this.decls = decls
    }
}

/** CSS @keyframes 定义（按百分比升序的帧列表）。 */
public class CssKeyframes {
    public let name: String
    public let frames: Array<CssKeyframe>

    init(name: String, frames: Array<CssKeyframe>) {
        this.name = name
        this.frames = frames
    }
}

/** animation-direction 取值。 */
public enum CssAnimationDirection {
    | Normal
    | Reverse
    | Alternate
    | AlternateReverse

    public func toString(): String {
        match (this) {
            case Normal => "Normal"
            case Reverse => "Reverse"
            case Alternate => "Alternate"
            case AlternateReverse => "AlternateReverse"
        }
    }
}

/** 元素解析出的 CSS animation 声明（shorthand 与 longhand 合并后）。 */
public class CssAnimation {
    public var name: String = ""
    public var durationMs: Int64 = 0
    public var delayMs: Int64 = 0
    public var iterationCount: Int64 = 1
    public var direction: CssAnimationDirection = CssAnimationDirection.Normal
    public var easing: EasingKind = EasingKind.EaseInOut

    public init(name!: String = "", durationMs!: Int64 = 0, delayMs!: Int64 = 0, iterationCount!: Int64 = 1,
        direction!: CssAnimationDirection = CssAnimationDirection.Normal, easing!: EasingKind = EasingKind.EaseInOut) {
        this.name = name
        this.durationMs = durationMs
        this.delayMs = delayMs
        this.iterationCount = iterationCount
        this.direction = direction
        this.easing = easing
    }

    public func isInfinite(): Bool {
        this.iterationCount < 0
    }
}

/** @font-face 声明。 */
public class CssFontFace {
    public let family: String
    public let src: String
    public let format: String
    public let weight: Int64
    public let italic: Bool

    init(family: String, src: String, format: String, weight: Int64, italic: Bool) {
        this.family = family
        this.src = src
        this.format = format
        this.weight = weight
        this.italic = italic
    }
}

/** ::before/::after 伪元素评估结果：content 文本与其余声明映射的 Modifier。 */
public class CssPseudoElement {
    public let content: String
    public let modifier: Modifier

    init(content: String, modifier: Modifier) {
        this.content = content
        this.modifier = modifier
    }
}

/** 单位换算上下文：视口宽高、根字号、当前元素字号与百分比基准。 */
class CssUnitContext {
    let widthPx: Float64
    let heightPx: Float64
    let rootFontPx: Float64
    let fontPx: Float64
    let percentBasePx: Float64

    init(widthPx!: Float64 = 1024.0, heightPx!: Float64 = 768.0, rootFontPx!: Float64 = 16.0,
        fontPx!: Float64 = 16.0, percentBasePx!: Float64 = 0.0) {
        this.widthPx = widthPx
        this.heightPx = heightPx
        this.rootFontPx = rootFontPx
        this.fontPx = fontPx
        this.percentBasePx = percentBasePx
    }

    func withPercent(base: Float64): CssUnitContext {
        CssUnitContext(widthPx: this.widthPx, heightPx: this.heightPx, rootFontPx: this.rootFontPx,
            fontPx: this.fontPx, percentBasePx: base)
    }

    func withFont(px: Float64): CssUnitContext {
        CssUnitContext(widthPx: this.widthPx, heightPx: this.heightPx, rootFontPx: this.rootFontPx, fontPx: px,
            percentBasePx: this.percentBasePx)
    }
}

public class CssMedia {
    public let widthPx: Float64
    public let heightPx: Float64
    public let prefersDark: Bool
    public let reduceMotion: Bool

    public init(widthPx!: Float64 = 1024.0, heightPx!: Float64 = 768.0, prefersDark!: Bool = false,
        reduceMotion!: Bool = false) {
        this.widthPx = widthPx
        this.heightPx = heightPx
        this.prefersDark = prefersDark
        this.reduceMotion = reduceMotion
    }

    public static func fromEnv(env: UiEnv): CssMedia {
        CssMedia(widthPx: env.viewportWidthVp, heightPx: env.viewportHeightVp, reduceMotion: env.reduceMotion)
    }
}

/** CSS 元素树节点：用于组合器/伪类/属性匹配与继承。 */
public class CssElement {
    public let tag: String
    public let id: String
    public let classes: Array<String>
    public let attrs: HashMap<String, String>
    public var parent: Option<CssElement> = None
    public var siblings: Array<CssElement> = Array<CssElement>()
    public var index: Int64 = 0

    public init(tag: String, id!: String = "", classes!: Array<String> = Array<String>(),
        attrs!: HashMap<String, String> = HashMap<String, String>()) {
        this.tag = tag
        this.id = id
        this.classes = classes
        this.attrs = attrs
    }

    public static func fromClassList(tag: String, id: String, classes: String): CssElement {
        CssElement(tag, id: id, classes: classes.split(' ', removeEmpty: true))
    }

    public func addChild(child: CssElement): CssElement {
        child.parent = Some(this)
        let list = ArrayList<CssElement>()
        for (c in this.siblings) { list.add(c) }
        list.add(child)
        this.siblings = list.toArray()
        for (i in 0..this.siblings.size) { this.siblings[i].index = i }
        child
    }

    public func child(tag: String, id!: String = "", classes!: Array<String> = Array<String>(),
        attrs!: HashMap<String, String> = HashMap<String, String>()): CssElement {
        this.addChild(CssElement(tag, id: id, classes: classes, attrs: attrs))
    }
}

class CssDecl {
    let property: String
    let value: String
    let important: Bool

    init(property: String, value: String, important!: Bool = false) {
        this.property = property
        this.value = value
        this.important = important
    }
}

class CssRule {
    let selector: String
    let specificity: Int64
    let order: Int64
    let decls: Array<CssDecl>
    let media: String
    let layer: String
    let pseudo: String

    init(selector: String, specificity: Int64, order: Int64, decls: Array<CssDecl>, media!: String = "",
        layer!: String = "", pseudo!: String = "") {
        this.selector = selector
        this.specificity = specificity
        this.order = order
        this.decls = decls
        this.media = media
        this.layer = layer
        this.pseudo = pseudo
    }
}

class CssParseState {
    let rules = ArrayList<CssRule>()
    let vars = HashMap<String, String>()
    let layers = HashMap<String, Int64>()
    let keyframes = HashMap<String, CssKeyframes>()
    let fontFaces = ArrayList<CssFontFace>()
    var order: Int64 = 0
    var layerSeq: Int64 = 0
}

class CssApplied {
    let property: String
    let value: String
    let important: Bool
    let layerRank: Int64
    let specificity: Int64
    let order: Int64
    let seq: Int64

    init(property: String, value: String, important: Bool, layerRank: Int64, specificity: Int64, order: Int64,
        seq: Int64) {
        this.property = property
        this.value = value
        this.important = important
        this.layerRank = layerRank
        this.specificity = specificity
        this.order = order
        this.seq = seq
    }
}

/** CSS 引擎：@media/@supports/@layer/@keyframes/@font-face、复杂选择器、变量、calc/min/max/clamp、颜色函数、继承与常用属性映射。 */
public class StyleSheet {
    let rules: ArrayList<CssRule>
    let variables: HashMap<String, String>
    let layerOrder: HashMap<String, Int64>
    let keyframesMap: HashMap<String, CssKeyframes>
    let fontFaceList: ArrayList<CssFontFace>
    let rootFontPx: Float64

    init(rules: ArrayList<CssRule>, variables: HashMap<String, String>, layerOrder: HashMap<String, Int64>,
        keyframesMap!: HashMap<String, CssKeyframes> = HashMap<String, CssKeyframes>(),
        fontFaceList!: ArrayList<CssFontFace> = ArrayList<CssFontFace>(), rootFontPx!: Float64 = 16.0) {
        this.rules = rules
        this.variables = variables
        this.layerOrder = layerOrder
        this.keyframesMap = keyframesMap
        this.fontFaceList = fontFaceList
        this.rootFontPx = rootFontPx
    }

    public static func parse(css: String): StyleSheet {
        let cleaned = stripCssComments(css)
        let st = CssParseState()
        parseRules(cleaned, 0, cleaned.size, "", "", st)
        let rootFont = deriveRootFontPx(st.rules)
        StyleSheet(st.rules, st.vars, st.layers, keyframesMap: st.keyframes, fontFaceList: st.fontFaces,
            rootFontPx: rootFont)
    }

    public func ruleCount(): Int64 { this.rules.size }

    /** 解析单个 CSS 颜色值（供样式表外复用与测试）。 */
    public static func parseColor(text: String): Color {
        cssColorValue(text)
    }

    public func variable(name: String): Option<String> { this.variables.get(name) }

    /** 查询 @keyframes 定义。 */
    public func keyframes(name: String): Option<CssKeyframes> { this.keyframesMap.get(name) }

    /** 所有 @font-face 声明。 */
    public func fontFaces(): Array<CssFontFace> { this.fontFaceList.toArray() }

    /** 按字体族返回首个 @font-face 声明。 */
    public func fontFaceFor(family: String): Option<CssFontFace> {
        for (ff in this.fontFaceList) {
            if (ff.family == family) { return Some(ff) }
        }
        None
    }

    func collectApplied(el: CssElement, flags: InteractionFlags, media: CssMedia, pseudo: String): ArrayList<CssApplied> {
        let applied = ArrayList<CssApplied>()
        var seq: Int64 = 0
        for (r in this.rules) {
            if (r.pseudo != pseudo) { continue }
            if (!cssMediaMatches(r.media, media)) { continue }
            if (!cssSelectorMatchesElement(r.selector, el, flags)) { continue }
            var layerRank: Int64 = 1000000
            if (r.layer != "") {
                match (this.layerOrder.get(r.layer)) { case Some(v) => layerRank = v; case None => () }
            }
            for (d in r.decls) {
                applied.add(CssApplied(d.property, resolveCssVars(d.value, this.variables, 0), d.important,
                    layerRank, r.specificity, r.order, seq))
                seq += 1
            }
        }
        var i = 1
        while (i < applied.size) {
            let cur = applied[i]
            var j = i - 1
            while (j >= 0 && cssAppliedLess(cur, applied[j])) {
                applied[j + 1] = applied[j]
                j -= 1
            }
            applied[j + 1] = cur
            i += 1
        }
        applied
    }

    func buildModifier(applied: ArrayList<CssApplied>, parent: Option<ResolvedStyle>, media: CssMedia): Modifier {
        let baseCtx = CssUnitContext(widthPx: media.widthPx, heightPx: media.heightPx, rootFontPx: this.rootFontPx,
            fontPx: 16.0, percentBasePx: media.widthPx)
        var parentFontPx = 16.0
        var parentColor: Option<Color> = None
        match (parent) {
            case Some(p) =>
                match (p.font) { case Some(f) => parentFontPx = f.fontSizeFp; case None => () }
                parentColor = p.foreground
            case None => ()
        }
        let fontBaseCtx = baseCtx.withFont(parentFontPx).withPercent(parentFontPx)
        var ownFontPx = parentFontPx
        for (a in applied) {
            if (a.property == "font-size" && a.value != "inherit" && a.value != "initial") {
                ownFontPx = cssUnitValue(a.value, fontBaseCtx)
            }
        }
        let elemCtx = baseCtx.withFont(ownFontPx)
        var mod = Modifier.empty()
        var ownColor = false
        var ownFont = false
        for (a in applied) {
            if (a.property == "color") { ownColor = true }
            if (a.property == "font-family" || a.property == "font-size" || a.property == "font-weight" ||
                a.property == "font-style") { ownFont = true }
            if (a.property == "content") { continue }
            let ctx = cssPropertyContext(a.property, elemCtx, media, ownFontPx, parentFontPx)
            mod = applyCssDeclaration(mod, a.property, a.value, ctx)
        }
        match (parent) {
            case Some(p) =>
                if (!ownColor) {
                    match (p.foreground) { case Some(c) => mod = mod.foreground(c); case None => () }
                }
                if (!ownFont) {
                    match (p.font) {
                        case Some(f) =>
                            mod = mod.font(family: f.family, size: f.fontSizeFp, weight: f.weight, italic: f.italic,
                                lineHeight: f.lineHeight, letterSpacing: f.letterSpacing)
                        case None => ()
                    }
                }
            case None => ()
        }
        mod
    }

    public func modifierFor(tag: String, id: String, classes: String,
        flags!: InteractionFlags = InteractionFlags(), media!: CssMedia = CssMedia(),
        parent!: Option<ResolvedStyle> = None): Modifier {
        let el = CssElement.fromClassList(tag, id, classes)
        this.modifierForElement(el, flags: flags, media: media, parent: parent)
    }

    public func modifierForElement(el: CssElement, flags!: InteractionFlags = InteractionFlags(),
        media!: CssMedia = CssMedia(), parent!: Option<ResolvedStyle> = None): Modifier {
        let applied = this.collectApplied(el, flags, media, "")
        this.buildModifier(applied, parent, media)
    }

    /** 解析元素的 animation 长/简写声明；无 animation-name（或为 none）返回 None。 */
    public func animationFor(tag: String, id: String, classes: String, flags!: InteractionFlags = InteractionFlags(),
        media!: CssMedia = CssMedia()): Option<CssAnimation> {
        let el = CssElement.fromClassList(tag, id, classes)
        this.animationForElement(el, flags: flags, media: media)
    }

    public func animationForElement(el: CssElement, flags!: InteractionFlags = InteractionFlags(),
        media!: CssMedia = CssMedia()): Option<CssAnimation> {
        let applied = this.collectApplied(el, flags, media, "")
        let anim = CssAnimation()
        for (a in applied) {
            if (a.property == "animation") {
                applyAnimationShorthand(anim, a.value)
            } else if (a.property == "animation-name") {
                let nm = stripCssQuotes(a.value)
                anim.name = if (nm == "none") { "" } else { nm }
            } else if (a.property == "animation-duration") {
                match (parseCssTimeMs(a.value)) { case Some(ms) => anim.durationMs = ms; case None => () }
            } else if (a.property == "animation-delay") {
                match (parseCssTimeMs(a.value)) { case Some(ms) => anim.delayMs = ms; case None => () }
            } else if (a.property == "animation-iteration-count") {
                if (a.value == "infinite") { anim.iterationCount = -1 } else {
                    try { anim.iterationCount = Int64.parse(a.value) } catch (e: Exception) { () }
                }
            } else if (a.property == "animation-direction") {
                anim.direction = parseAnimationDirection(a.value)
            } else if (a.property == "animation-timing-function") {
                anim.easing = parseCssEasing(a.value)
            }
        }
        if (anim.name == "") { return None }
        Some(anim)
    }

    /** 评估 ::before/::after 伪元素规则：content 文本 + 其余声明映射的 Modifier。 */
    public func pseudoElement(tag: String, id: String, classes: String, which: String,
        flags!: InteractionFlags = InteractionFlags(), media!: CssMedia = CssMedia()): Option<CssPseudoElement> {
        let el = CssElement.fromClassList(tag, id, classes)
        this.pseudoElementForElement(el, which, flags: flags, media: media)
    }

    public func pseudoElementForElement(el: CssElement, which: String, flags!: InteractionFlags = InteractionFlags(),
        media!: CssMedia = CssMedia()): Option<CssPseudoElement> {
        let w = if (which.startsWith("::")) { which[2..which.size] } else if (which.startsWith(":")) {
            which[1..which.size]
        } else { which }
        let applied = this.collectApplied(el, flags, media, w)
        if (applied.size == 0) { return None }
        var content = ""
        for (a in applied) {
            if (a.property == "content") { content = stripCssQuotes(a.value) }
        }
        let mod = this.buildModifier(applied, None, media)
        Some(CssPseudoElement(content, mod))
    }

    /** 按 0..1 进度采样 @keyframes；不存在返回 None。 */
    public func sampleKeyframes(name: String, t: Float64,
        media!: CssMedia = CssMedia()): Option<Modifier> {
        let kf = match (this.keyframesMap.get(name)) {
            case Some(k) => k
            case None => return None
        }
        let frames = kf.frames
        if (frames.size == 0) { return None }
        let clamped = if (t < 0.0) { 0.0 } else if (t > 1.0) { 1.0 } else { t }
        let p = clamped * 100.0
        let ctx = CssUnitContext(widthPx: media.widthPx, heightPx: media.heightPx, rootFontPx: this.rootFontPx,
            fontPx: 16.0, percentBasePx: media.widthPx)
        let states = Array<KeyframeState>(frames.size, { i => parseKeyframeState(frames[i].decls, ctx) })
        if (p <= frames[0].percent) { return Some(stateToModifier(states[0])) }
        if (p >= frames[frames.size - 1].percent) { return Some(stateToModifier(states[frames.size - 1])) }
        for (i in 0..(frames.size - 1)) {
            let a = frames[i]
            let b = frames[i + 1]
            if (p >= a.percent && p <= b.percent) {
                let span = b.percent - a.percent
                let f = if (span <= 0.0) { 0.0 } else { (p - a.percent) / span }
                return Some(stateToModifier(interpolateKeyframeStates(states[i], states[i + 1], f)))
            }
        }
        Some(stateToModifier(states[states.size - 1]))
    }

    /** 采样 CSS animation（处理延迟、迭代、方向与缓动）。 */
    public func sampleAnimation(anim: CssAnimation, timeMs: Float64,
        media!: CssMedia = CssMedia()): Option<Modifier> {
        let dur = Float64(anim.durationMs)
        var t = 0.0
        if (dur > 0.0) {
            let local = timeMs - Float64(anim.delayMs)
            if (local > 0.0) {
                var iter = floor(local / dur)
                var frac = (local / dur) - iter
                if (anim.iterationCount > 0 && local >= dur * Float64(anim.iterationCount)) {
                    iter = Float64(anim.iterationCount - 1)
                    frac = 1.0
                }
                var p = frac
                match (anim.direction) {
                    case Normal => p = frac
                    case Reverse => p = 1.0 - frac
                    case Alternate => p = if (Int64(iter) % 2 == 1) { 1.0 - frac } else { frac }
                    case AlternateReverse => p = if (Int64(iter) % 2 == 0) { 1.0 - frac } else { frac }
                }
                t = applyEasing(anim.easing, p)
            }
        }
        this.sampleKeyframes(anim.name, t, media: media)
    }
}

func cssAppliedLess(a: CssApplied, b: CssApplied): Bool {
    if (a.important != b.important) { return !a.important }
    let la = if (a.important) { -a.layerRank } else { a.layerRank }
    let lb = if (b.important) { -b.layerRank } else { b.layerRank }
    if (la != lb) { return la < lb }
    if (a.specificity != b.specificity) { return a.specificity < b.specificity }
    if (a.order != b.order) { return a.order < b.order }
    a.seq < b.seq
}

func isCssSpace(c: Byte): Bool {
    let v = Int64(c)
    v == 32 || v == 9 || v == 10 || v == 13 || v == 12
}

func isCssIdentChar(c: Byte): Bool {
    let v = Int64(c)
    (v >= 48 && v <= 57) || (v >= 65 && v <= 90) || (v >= 97 && v <= 122) || v == 45 || v == 95 || v >= 128
}

func stripCssComments(css: String): String {
    let outBuf = ArrayList<Byte>()
    let n = css.size
    var i: Int64 = 0
    while (i < n) {
        if (i + 1 < n && Int64(css[i]) == 47 && Int64(css[i + 1]) == 42) {
            i += 2
            while (i + 1 < n && !(Int64(css[i]) == 42 && Int64(css[i + 1]) == 47)) { i += 1 }
            i += 2
        } else {
            outBuf.add(css[i])
            i += 1
        }
    }
    String.fromUtf8(outBuf.toArray())
}

func parseRules(css: String, start: Int64, end: Int64, media: String, layer: String, st: CssParseState): Unit {
    var i = start
    while (i < end) {
        while (i < end && isCssSpace(css[i])) { i += 1 }
        if (i >= end) { break }
        let selStart = i
        while (i < end && Int64(css[i]) != 123 && Int64(css[i]) != 59) { i += 1 }
        if (i >= end) { break }
        let selectorText = css[selStart..i].trimAscii()
        if (Int64(css[i]) == 59) {
            if (selectorText.startsWith("@layer")) {
                let names = selectorText[6..selectorText.size].trimAscii()
                for (nm in names.split(',')) {
                    let key = nm.trimAscii()
                    if (key != "" && st.layers.get(key).isNone()) {
                        st.layers.add(key, st.layerSeq)
                        st.layerSeq += 1
                    }
                }
            }
            i += 1
            continue
        }
        i += 1
        let bodyStart = i
        var depth: Int64 = 1
        while (i < end && depth > 0) {
            let c = Int64(css[i])
            if (c == 123) { depth += 1 }
            else if (c == 125) { depth -= 1 }
            i += 1
        }
        if (depth != 0) { break }
        let bodyEnd = i - 1
        if (selectorText.startsWith("@media")) {
            let cond = selectorText[6..selectorText.size].trimAscii()
            let combined = if (media == "") { cond } else { "(${media}) and (${cond})" }
            parseRules(css, bodyStart, bodyEnd, combined, layer, st)
            continue
        }
        if (selectorText.startsWith("@supports")) {
            if (cssSupportsCondition(selectorText[9..selectorText.size].trimAscii())) {
                parseRules(css, bodyStart, bodyEnd, media, layer, st)
            }
            continue
        }
        if (selectorText.startsWith("@layer")) {
            var lname = selectorText[6..selectorText.size].trimAscii()
            if (lname == "") {
                lname = "__anon__${st.layerSeq}"
                if (st.layers.get(lname).isNone()) {
                    st.layers.add(lname, st.layerSeq)
                    st.layerSeq += 1
                }
            } else if (st.layers.get(lname).isNone()) {
                st.layers.add(lname, st.layerSeq)
                st.layerSeq += 1
            }
            parseRules(css, bodyStart, bodyEnd, media, lname, st)
            continue
        }
        if (selectorText.startsWith("@keyframes") || selectorText.startsWith("@-webkit-keyframes")) {
            let prefixLen = if (selectorText.startsWith("@keyframes")) { 10 } else { 18 }
            let kname = selectorText[prefixLen..selectorText.size].trimAscii()
            let body = if (bodyEnd > bodyStart) { css[bodyStart..bodyEnd] } else { "" }
            if (kname != "") { st.keyframes.add(kname, parseKeyframes(kname, body)) }
            continue
        }
        if (selectorText.startsWith("@font-face")) {
            let body = if (bodyEnd > bodyStart) { css[bodyStart..bodyEnd] } else { "" }
            let ff = buildFontFace(parseCssDeclarations(body))
            if (ff.family != "") { st.fontFaces.add(ff) }
            continue
        }
        if (selectorText == "" || selectorText.startsWith('@')) { continue }
        let body = if (bodyEnd > bodyStart) { css[bodyStart..bodyEnd] } else { "" }
        let decls = parseCssDeclarations(body)
        for (rawSel in cssSplitTopLevelCommas(selectorText)) {
            let selTrim = rawSel.trimAscii()
            if (selTrim == "") { continue }
            var baseSel = selTrim
            var pseudo = ""
            let slen = selTrim.size
            if (selTrim.endsWith("::before")) {
                pseudo = "before"
                baseSel = selTrim[0..(slen - 8)].trimAscii()
            } else if (selTrim.endsWith("::after")) {
                pseudo = "after"
                baseSel = selTrim[0..(slen - 7)].trimAscii()
            } else if (selTrim.endsWith(":before")) {
                pseudo = "before"
                baseSel = selTrim[0..(slen - 7)].trimAscii()
            } else if (selTrim.endsWith(":after")) {
                pseudo = "after"
                baseSel = selTrim[0..(slen - 6)].trimAscii()
            }
            if (baseSel == "") { baseSel = "*" }
            let spec = cssSpecificity(baseSel) + if (pseudo != "") { 1 } else { 0 }
            if (pseudo == "" && (baseSel == ":root" || baseSel == "html")) {
                for (d in decls) {
                    if (d.property.startsWith('--') && !d.important) {
                        st.vars.add(d.property[2..d.property.size], d.value)
                    } else {
                        st.rules.add(CssRule(baseSel, spec, st.order, [d], media: media, layer: layer))
                    }
                }
            } else {
                st.rules.add(CssRule(baseSel, spec, st.order, decls, media: media, layer: layer, pseudo: pseudo))
            }
        }
        st.order += 1
    }
}

func stripCssQuotes(text: String): String {
    var t = text.trimAscii()
    if (t.size >= 2 && ((t.startsWith('"') && t.endsWith('"')) || (t.startsWith('\'') && t.endsWith('\'')))) {
        t = t[1..(t.size - 1)]
    }
    t
}

func parseKeyframes(name: String, body: String): CssKeyframes {
    let frames = ArrayList<CssKeyframe>()
    var i = 0
    let n = body.size
    while (i < n) {
        while (i < n && (isCssSpace(body[i]) || Int64(body[i]) == 59)) { i += 1 }
        if (i >= n) { break }
        let selStart = i
        while (i < n && Int64(body[i]) != 123) { i += 1 }
        if (i >= n) { break }
        let selText = body[selStart..i].trimAscii()
        i += 1
        let dStart = i
        while (i < n && Int64(body[i]) != 125) { i += 1 }
        let dEnd = i
        if (i < n) { i += 1 }
        let decls = parseCssDeclarations(body[dStart..dEnd])
        for (part in selText.split(',')) {
            let t = part.trimAscii()
            var pct = -1.0
            if (t == "from") { pct = 0.0 }
            else if (t == "to") { pct = 100.0 }
            else if (t.endsWith('%')) { pct = cssParseNumber(t[0..(t.size - 1)]) }
            if (pct >= 0.0) { frames.add(CssKeyframe(pct, decls)) }
        }
    }
    var k = 1
    while (k < frames.size) {
        let cur = frames[k]
        var j = k - 1
        while (j >= 0 && frames[j].percent > cur.percent) {
            frames[j + 1] = frames[j]
            j -= 1
        }
        frames[j + 1] = cur
        k += 1
    }
    CssKeyframes(name, frames.toArray())
}

func parseCssUrl(value: String): String {
    let u = match (value.indexOf("url(")) { case Some(v) => v; case None => -1 }
    if (u < 0) { return "" }
    let st = u + 4
    let rest = value[st..value.size]
    let close = match (rest.indexOf(')')) { case Some(v) => v; case None => -1 }
    if (close < 0) { return "" }
    stripCssQuotes(rest[0..close].trimAscii())
}

func parseCssFormat(value: String): String {
    let f = match (value.indexOf("format(")) { case Some(v) => v; case None => -1 }
    if (f < 0) { return "" }
    let st = f + 7
    let rest = value[st..value.size]
    let close = match (rest.indexOf(')')) { case Some(v) => v; case None => -1 }
    if (close < 0) { return "" }
    stripCssQuotes(rest[0..close].trimAscii())
}

func buildFontFace(decls: Array<CssDecl>): CssFontFace {
    var family = ""
    var src = ""
    var format = ""
    var weight: Int64 = 400
    var italic = false
    for (d in decls) {
        let p = d.property.trimAscii()
        let v = d.value.trimAscii()
        if (p == "font-family") {
            family = stripCssQuotes(v)
        } else if (p == "src") {
            src = parseCssUrl(v)
            format = parseCssFormat(v)
        } else if (p == "font-weight") {
            if (v == "bold") { weight = 700 } else if (v == "normal") { weight = 400 } else {
                try { weight = Int64.parse(v) } catch (e: Exception) { weight = 400 }
            }
        } else if (p == "font-style") {
            italic = v == "italic" || v == "oblique"
        }
    }
    CssFontFace(family, src, format, weight, italic)
}

func deriveRootFontPx(rules: ArrayList<CssRule>): Float64 {
    var root: Float64 = 16.0
    for (r in rules) {
        if (r.pseudo != "") { continue }
        if (r.selector != ":root" && r.selector != "html") { continue }
        for (d in r.decls) {
            if (d.property == "font-size") {
                let v = cssUnitValue(d.value, CssUnitContext())
                if (v > 0.0) { root = v }
            }
        }
    }
    root
}

func parseCssTimeMs(text: String): Option<Int64> {
    let t = text.trimAscii()
    if (t.endsWith("ms")) {
        return Some(Int64(cssParseNumber(t[0..(t.size - 2)])))
    }
    if (t.endsWith("s")) {
        return Some(Int64(cssParseNumber(t[0..(t.size - 1)]) * 1000.0))
    }
    None
}

func parseCssEasing(text: String): EasingKind {
    let t = text.trimAscii()
    if (t == "linear") { return EasingKind.Linear }
    if (t == "ease-in") { return EasingKind.EaseIn }
    if (t == "ease-out") { return EasingKind.EaseOut }
    if (t == "ease-in-out") { return EasingKind.EaseInOut }
    if (t == "ease") { return EasingKind.EaseInOut }
    if (t.startsWith("cubic-bezier(") && t.endsWith(")")) {
        let parts = t[13..(t.size - 1)].split(',')
        if (parts.size == 4) {
            let a = cssParseNumber(parts[0])
            let b = cssParseNumber(parts[1])
            let c = cssParseNumber(parts[2])
            let dd = cssParseNumber(parts[3])
            if (a >= 0.0 && a <= 1.0 && c >= 0.0 && c <= 1.0) {
                return EasingKind.CubicBezier(a, b, c, dd)
            }
        }
    }
    EasingKind.EaseInOut
}

func parseAnimationDirection(text: String): CssAnimationDirection {
    let t = text.trimAscii()
    if (t == "reverse") { return CssAnimationDirection.Reverse }
    if (t == "alternate") { return CssAnimationDirection.Alternate }
    if (t == "alternate-reverse") { return CssAnimationDirection.AlternateReverse }
    CssAnimationDirection.Normal
}

func applyAnimationShorthand(anim: CssAnimation, value: String): Unit {
    var timeSeen = false
    for (tok in cssSplitTokens(value)) {
        let t = tok.trimAscii()
        if (t == "") { continue }
        if (t.endsWith("ms") || t.endsWith("s")) {
            match (parseCssTimeMs(t)) {
                case Some(ms) =>
                    if (!timeSeen) {
                        anim.durationMs = ms
                        timeSeen = true
                    } else {
                        anim.delayMs = ms
                    }
                case None => ()
            }
            continue
        }
        if (t == "infinite") { anim.iterationCount = -1; continue }
        if (t == "linear" || t == "ease" || t == "ease-in" || t == "ease-out" || t == "ease-in-out" ||
            t.startsWith("cubic-bezier(")) {
            anim.easing = parseCssEasing(t)
            continue
        }
        if (t == "normal" || t == "reverse" || t == "alternate" || t == "alternate-reverse") {
            anim.direction = parseAnimationDirection(t)
            continue
        }
        if (t == "none" || t == "forwards" || t == "backwards" || t == "both" || t == "running" || t == "paused") {
            if (t == "none") { anim.name = "" }
            continue
        }
        let num = cssParseNumber(t)
        if (num > 0.0 && !t.startsWith('-') && !t.startsWith('.')) {
            var allDigits = true
            for (ch in t.toArray()) {
                let v = Int64(ch)
                if (v < 48 || v > 57) { allDigits = false }
            }
            if (allDigits) {
                anim.iterationCount = Int64(num)
                continue
            }
        }
        // 其余视为 animation-name
        if (anim.name == "") { anim.name = stripCssQuotes(t) }
    }
}


func cssSplitTopLevelCommas(text: String): Array<String> {
    let out = ArrayList<String>()
    var paren: Int64 = 0
    var bracket: Int64 = 0
    var start: Int64 = 0
    for (i in 0..text.size) {
        let v = Int64(text[i])
        if (v == 40) { paren += 1 }
        else if (v == 41 && paren > 0) { paren -= 1 }
        else if (v == 91) { bracket += 1 }
        else if (v == 93 && bracket > 0) { bracket -= 1 }
        else if (v == 44 && paren == 0 && bracket == 0) {
            out.add(text[start..i])
            start = i + 1
        }
    }
    out.add(text[start..text.size])
    out.toArray()
}

func parseCssDeclarations(body: String): Array<CssDecl> {
    let out = ArrayList<CssDecl>()
    var depth: Int64 = 0
    var start: Int64 = 0
    let n = body.size
    for (i in 0..(n + 1)) {
        let end = i == n
        if (!end) {
            let v = Int64(body[i])
            if (v == 40) { depth += 1 }
            else if (v == 41 && depth > 0) { depth -= 1 }
        }
        if (end || (Int64(body[i]) == 59 && depth == 0)) {
            if (i > start) {
                let part = body[start..i].trimAscii()
                if (part != "") {
                    let colon = findCssColon(part)
                    if (colon > 0) {
                        let pn = part[0..colon].trimAscii()
                        var val = part[colon + 1..part.size].trimAscii()
                        var imp = false
                        if (val.endsWith('!important')) {
                            imp = true
                            val = val[0..(val.size - 10)].trimAscii()
                        }
                        out.add(CssDecl(pn, val, important: imp))
                    }
                }
            }
            start = i + 1
        }
    }
    out.toArray()
}

func findCssColon(s: String): Int64 {
    var depth: Int64 = 0
    for (i in 0..s.size) {
        let v = Int64(s[i])
        if (v == 40) { depth += 1 }
        else if (v == 41 && depth > 0) { depth -= 1 }
        else if (v == 58 && depth == 0) { return i }
    }
    -1
}

func resolveCssVars(value: String, vars: HashMap<String, String>, depth: Int64): String {
    if (depth > 8) { return value }
    var cur = value
    var changed = true
    var guard = 0
    while (changed && guard < 12) {
        changed = false
        guard += 1
        var idx: Int64 = -1
        match (cur.indexOf("var(")) { case Some(v) => idx = v; case None => idx = -1 }
        if (idx < 0) { break }
        let start = idx + 4
        var d: Int64 = 1
        var i = start
        while (i < cur.size && d > 0) {
            let v = Int64(cur[i])
            if (v == 40) { d += 1 } else if (v == 41) { d -= 1 }
            i += 1
        }
        if (d != 0) { break }
        let inner = cur[start..(i - 1)].trimAscii()
        let comma = match (inner.indexOf(',')) { case Some(v) => v; case None => -1 }
        let vn = if (comma >= 0) { inner[0..comma].trimAscii() } else { inner }
        let fb = if (comma >= 0) { inner[comma + 1..inner.size].trimAscii() } else { "" }
        let key = if (vn.startsWith('--')) { vn[2..vn.size] } else { vn }
        var rep = fb
        match (vars.get(key)) { case Some(v) => rep = resolveCssVars(v, vars, depth + 1); case None => () }
        cur = cur[0..idx] + rep + cur[i..cur.size]
        changed = true
    }
    cur
}

func cssMediaMatches(cond: String, media: CssMedia): Bool {
    if (cond == "") { return true }
    for (orPart in cond.split(',')) {
        if (cssMediaAnd(orPart.trimAscii(), media)) { return true }
    }
    false
}

func cssMediaAnd(cond: String, media: CssMedia): Bool {
    var c = cond.trimAscii()
    var negate = false
    if (c.startsWith("not ")) {
        negate = true
        c = c[4..c.size].trimAscii()
    }
    var ok = true
    var i: Int64 = 0
    while (i < c.size) {
        if (Int64(c[i]) == 40) {
            let st = i + 1
            var d: Int64 = 1
            i += 1
            while (i < c.size && d > 0) {
                if (Int64(c[i]) == 40) { d += 1 } else if (Int64(c[i]) == 41) { d -= 1 }
                i += 1
            }
            if (!cssMediaFeature(c[st..(i - 1)].trimAscii(), media)) { ok = false }
        } else { i += 1 }
    }
    if (negate) { !ok } else { ok }
}

func cssMediaFeature(feature: String, media: CssMedia): Bool {
    let colon = match (feature.indexOf(':')) { case Some(v) => v; case None => -1 }
    if (colon < 0) { return true }
    let name = feature[0..colon].trimAscii()
    let val = feature[colon + 1..feature.size].trimAscii()
    let mctx = CssUnitContext(widthPx: media.widthPx, heightPx: media.heightPx, rootFontPx: 16.0, fontPx: 16.0)
    if (name == "min-width") { return media.widthPx >= cssUnitValue(val, mctx) }
    if (name == "max-width") { return media.widthPx <= cssUnitValue(val, mctx) }
    if (name == "width") { return abs(media.widthPx - cssUnitValue(val, mctx)) < 0.5 }
    if (name == "min-height") { return media.heightPx >= cssUnitValue(val, mctx) }
    if (name == "max-height") { return media.heightPx <= cssUnitValue(val, mctx) }
    if (name == "height") { return abs(media.heightPx - cssUnitValue(val, mctx)) < 0.5 }
    if (name == "orientation") {
        return if (val == "landscape") { media.widthPx >= media.heightPx } else { media.widthPx < media.heightPx }
    }
    if (name == "prefers-color-scheme") { return if (val == "dark") { media.prefersDark } else { !media.prefersDark } }
    if (name == "prefers-reduced-motion") {
        return if (val == "reduce") { media.reduceMotion } else { !media.reduceMotion }
    }
    true
}

func cssSupportsCondition(cond: String): Bool {
    var c = cond.trimAscii()
    var negate = false
    if (c.startsWith("not ")) {
        negate = true
        c = c[4..c.size].trimAscii()
    }
    var ok = true
    if (c.startsWith('(') && c.endsWith(')')) {
        let inner = c[1..(c.size - 1)].trimAscii()
        let colon = match (inner.indexOf(':')) { case Some(v) => v; case None => -1 }
        if (colon > 0) { ok = cssKnownProperty(inner[0..colon].trimAscii()) }
    }
    if (negate) { !ok } else { ok }
}

func cssKnownProperty(p: String): Bool {
    p == "background" || p == "background-color" || p == "color" || p == "opacity" || p == "border" ||
        p == "border-radius" || p == "padding" || p == "margin" || p == "width" || p == "height" ||
        p == "font-size" || p == "font-weight" || p == "font-style" || p == "font-family" ||
        p == "text-align" || p == "z-index" || p == "transform" || p == "transition" ||
        p == "text-overflow"
}

func cssSplitSelector(selector: String): Array<String> {
    let out = ArrayList<String>()
    let n = selector.size
    var i: Int64 = 0
    var tokenStart: Int64 = -1
    var paren: Int64 = 0
    var bracket: Int64 = 0
    while (i < n) {
        let c = selector[i]
        let v = Int64(c)
        if (v == 40) { paren += 1 }
        else if (v == 41 && paren > 0) { paren -= 1 }
        else if (v == 91) { bracket += 1 }
        else if (v == 93 && bracket > 0) { bracket -= 1 }
        if (paren == 0 && bracket == 0 && (isCssSpace(c) || v == 62 || v == 43 || v == 126)) {
            if (tokenStart >= 0) {
                if (i > tokenStart) { out.add(selector[tokenStart..i]) }
                tokenStart = -1
            }
            if (v == 62 || v == 43 || v == 126) { out.add(selector[i..(i + 1)]) }
        } else if (tokenStart < 0) {
            tokenStart = i
        }
        i += 1
    }
    if (tokenStart >= 0) {
        let tail = selector[tokenStart..n].trimAscii()
        if (tail != "") { out.add(tail) }
    }
    out.toArray()
}

func cssSpecificity(selector: String): Int64 {
    var spec: Int64 = 0
    for (part in cssSplitSelector(selector)) {
        if (part == ">" || part == "+" || part == "~") { continue }
        spec += cssCompoundSpecificity(part)
    }
    spec
}

func cssCompoundSpecificity(compound: String): Int64 {
    var spec: Int64 = 0
    var i: Int64 = 0
    let n = compound.size
    if (n == 0) { return 0 }
    if (Int64(compound[0]) == 42) { i = 1 }
    else if (isCssIdentChar(compound[0]) && Int64(compound[0]) != 45) {
        while (i < n && isCssIdentChar(compound[i])) { i += 1 }
        spec += 1
    }
    while (i < n) {
        let v = Int64(compound[i])
        if (v == 46 || v == 35) {
            spec += if (v == 35) { 100 } else { 10 }
            i += 1
            while (i < n && isCssIdentChar(compound[i])) { i += 1 }
        } else if (v == 91) {
            spec += 10
            while (i < n && Int64(compound[i]) != 93) { i += 1 }
            i += 1
        } else if (v == 58) {
            spec += 10
            i += 1
            let st = i
            while (i < n && isCssIdentChar(compound[i])) { i += 1 }
            let pname = compound[st..i]
            if (pname == "where") { spec -= 10 }
            if (i < n && Int64(compound[i]) == 40) {
                let ast = i + 1
                var d: Int64 = 1
                i += 1
                while (i < n && d > 0) {
                    if (Int64(compound[i]) == 40) { d += 1 } else if (Int64(compound[i]) == 41) { d -= 1 }
                    i += 1
                }
                let arg = compound[ast..(i - 1)].trimAscii()
                if (pname == "not" || pname == "is" || pname == "has") { spec += cssSpecificity(arg) }
            }
        } else { i += 1 }
    }
    spec
}

func cssNthMatch(expr: String, index1: Int64): Bool {
    let e = expr.trimAscii()
    if (e == "odd") { return index1 % 2 == 1 }
    if (e == "even") { return index1 % 2 == 0 }
    let idx = match (e.indexOf('n')) { case Some(v) => v; case None => -1 }
    if (idx < 0) {
        var t: Int64 = -999
        try { t = Int64.parse(e) } catch (ex: Exception) { t = -999 }
        return index1 == t
    }
    var a: Int64 = 1
    let ap = e[0..idx].trimAscii()
    if (ap == "-") { a = -1 } else if (ap != "" && ap != "+") {
        try { a = Int64.parse(ap) } catch (ex: Exception) { a = 1 }
    }
    var b: Int64 = 0
    let bp = e[(idx + 1)..e.size].trimAscii()
    if (bp != "") { try { b = Int64.parse(bp) } catch (ex: Exception) { b = 0 } }
    if (a == 0) { return index1 == b }
    let delta = index1 - b
    delta % a == 0 && delta / a >= 0
}

func cssCompoundMatchesElement(compound: String, el: CssElement, flags: InteractionFlags): Bool {
    var i: Int64 = 0
    let n = compound.size
    if (n == 0) { return false }
    if (Int64(compound[0]) == 42) { i = 1 }
    else if (isCssIdentChar(compound[0]) && Int64(compound[0]) != 45 && (Int64(compound[0]) < 48 || Int64(compound[0]) > 57)) {
        let st = i
        while (i < n && isCssIdentChar(compound[i])) { i += 1 }
        if (compound[st..i] != el.tag) { return false }
    }
    while (i < n) {
        let kv = Int64(compound[i])
        if (kv == 46 || kv == 35) {
            i += 1
            let st = i
            while (i < n && isCssIdentChar(compound[i])) { i += 1 }
            let name = compound[st..i]
            if (name == "") { return false }
            if (kv == 46) {
                var ok = false
                for (c in el.classes) { if (c == name) { ok = true } }
                if (!ok) { return false }
            } else if (el.id != name) { return false }
        } else if (kv == 91) {
            let st = i + 1
            var d: Int64 = 1
            i += 1
            while (i < n && d > 0) {
                if (Int64(compound[i]) == 91) { d += 1 } else if (Int64(compound[i]) == 93) { d -= 1 }
                i += 1
            }
            let inner = compound[st..(i - 1)].trimAscii()
            let eq = match (inner.indexOf('=')) { case Some(v) => v; case None => -1 }
            if (eq < 0) {
                if (el.attrs.get(inner).isNone()) { return false }
            } else {
                let op = if (eq > 0 && (Int64(inner[eq - 1]) == 126 || Int64(inner[eq - 1]) == 94 ||
                    Int64(inner[eq - 1]) == 36 || Int64(inner[eq - 1]) == 42 || Int64(inner[eq - 1]) == 124)) {
                    inner[eq - 1..eq]
                } else { "" }
                let key = inner[0..(eq - op.size)].trimAscii()
                var val = inner[(eq + 1)..inner.size].trimAscii()
                if (val.startsWith('"') && val.endsWith('"') && val.size >= 2) { val = val[1..(val.size - 1)] }
                let got = match (el.attrs.get(key)) { case Some(v) => v; case None => return false }
                if (op == "~") {
                    var found = false
                    for (w in got.split(' ', removeEmpty: true)) { if (w == val) { found = true } }
                    if (!found) { return false }
                } else if (op == "^") {
                    if (!got.startsWith(val)) { return false }
                } else if (op == "$") {
                    if (!got.endsWith(val)) { return false }
                } else if (op == "*") {
                    if (val == "" || got.indexOf(val).isNone()) { return false }
                } else if (op == "|") {
                    if (!(got == val || got.startsWith(val + "-"))) { return false }
                } else if (got != val) { return false }
            }
        } else if (kv == 58) {
            i += 1
            let st = i
            while (i < n && isCssIdentChar(compound[i])) { i += 1 }
            let pname = compound[st..i]
            var arg = ""
            if (i < n && Int64(compound[i]) == 40) {
                let ast = i + 1
                var d: Int64 = 1
                i += 1
                while (i < n && d > 0) {
                    if (Int64(compound[i]) == 40) { d += 1 } else if (Int64(compound[i]) == 41) { d -= 1 }
                    i += 1
                }
                arg = compound[ast..(i - 1)].trimAscii()
            }
            if (pname == "hover") { if (!flags.hovered) { return false } }
            else if (pname == "focus" || pname == "focus-visible") { if (!flags.focused) { return false } }
            else if (pname == "active") { if (!flags.pressed) { return false } }
            else if (pname == "disabled") { if (!flags.disabled) { return false } }
            else if (pname == "root") { if (el.parent.isSome()) { return false } }
            else if (pname == "first-child") { if (el.index != 0) { return false } }
            else if (pname == "last-child") {
                match (el.parent) {
                    case Some(p) => if (el.index != p.siblings.size - 1) { return false }
                    case None => ()
                }
            } else if (pname == "nth-child") {
                if (!cssNthMatch(arg, el.index + 1)) { return false }
            } else if (pname == "nth-last-child") {
                var fromEnd: Int64 = 1
                match (el.parent) {
                    case Some(p) => fromEnd = p.siblings.size - el.index
                    case None => ()
                }
                if (!cssNthMatch(arg, fromEnd)) { return false }
            } else if (pname == "empty") {
                if (el.siblings.size != 0) { return false }
            } else if (pname == "only-child") {
                match (el.parent) {
                    case Some(p) => if (p.siblings.size != 1) { return false }
                    case None => return false
                }
            } else if (pname == "not") {
                if (cssCompoundMatchesElement(arg, el, flags)) { return false }
            } else if (pname == "has") {
                var directOnly = false
                var inner = arg
                if (inner.startsWith(">")) {
                    directOnly = true
                    inner = inner[1..inner.size].trimAscii()
                }
                var matched = false
                for (child in el.siblings) {
                    if (cssSelectorMatchesElement(inner, child, flags)) { matched = true; break }
                    if (!directOnly && cssDescendantMatches(inner, child, flags)) { matched = true; break }
                }
                if (!matched) { return false }
            } else if (pname == "is" || pname == "where") {
                var ok = false
                for (sel in cssSplitTopLevelCommas(arg)) {
                    if (cssSelectorMatchesElement(sel.trimAscii(), el, flags)) { ok = true }
                }
                if (!ok) { return false }
            } else { return false }
        } else { i += 1 }
    }
    true
}

func cssDescendantMatches(selector: String, el: CssElement, flags: InteractionFlags): Bool {
    for (child in el.siblings) {
        if (cssSelectorMatchesElement(selector, child, flags)) { return true }
        if (cssDescendantMatches(selector, child, flags)) { return true }
    }
    false
}

func cssSelectorMatchesElement(selector: String, el: CssElement, flags: InteractionFlags): Bool {
    let parts = cssSplitSelector(selector)
    if (parts.size == 0) { return false }
    let comps = ArrayList<String>()
    let combs = ArrayList<String>()
    var pending = " "
    for (p in parts) {
        if (p == ">" || p == "+" || p == "~") {
            pending = p
        } else {
            comps.add(p)
            combs.add(pending)
            pending = " "
        }
    }
    if (comps.size == 0) { return false }
    if (!cssCompoundMatchesElement(comps[comps.size - 1], el, flags)) { return false }
    var cur = el
    var idx = comps.size - 2
    while (idx >= 0) {
        let comb = combs[idx + 1]
        var next: Option<CssElement> = None
        if (comb == ">") {
            next = cur.parent
        } else if (comb == "+") {
            match (cur.parent) {
                case Some(p) => if (cur.index > 0) { next = Some(p.siblings[cur.index - 1]) }
                case None => ()
            }
        } else if (comb == "~") {
            match (cur.parent) {
                case Some(p) =>
                    var k = cur.index - 1
                    while (k >= 0) {
                        if (cssCompoundMatchesElement(comps[idx], p.siblings[k], flags)) {
                            next = Some(p.siblings[k])
                            break
                        }
                        k -= 1
                    }
                case None => ()
            }
        } else {
            var anc = cur.parent
            while (anc.isSome()) {
                match (anc) {
                    case Some(a) =>
                        if (cssCompoundMatchesElement(comps[idx], a, flags)) { next = Some(a); break }
                        anc = a.parent
                    case None => ()
                }
            }
        }
        match (next) {
            case Some(n) => cur = n
            case None => return false
        }
        idx -= 1
    }
    true
}

func cssSelectorMatches(selector: String, tag: String, id: String, classes: Array<String>,
    flags: InteractionFlags): Bool {
    cssSelectorMatchesElement(selector, CssElement(tag, id: id, classes: classes), flags)
}

func cssMathTokens(s: String): Array<String> {
    let out = ArrayList<String>()
    let n = s.size
    var i: Int64 = 0
    while (i < n) {
        let c = s[i]
        let v = Int64(c)
        if (isCssSpace(c)) { i += 1; continue }
        if (v == 43 || v == 45 || v == 42 || v == 47 || v == 40 || v == 41 || v == 44) {
            out.add(String.fromUtf8([UInt8(v)]))
            i += 1
            continue
        }
        let st = i
        while (i < n) {
            let cv = Int64(s[i])
            if (isCssSpace(s[i]) || cv == 43 || cv == 45 || cv == 42 || cv == 47 || cv == 40 || cv == 41 || cv == 44) { break }
            i += 1
        }
        out.add(s[st..i])
    }
    out.toArray()
}

func cssParseSum(tokens: Array<String>, pos: Array<Int64>, ctx: CssUnitContext): Float64 {
    var v = cssParseProduct(tokens, pos, ctx)
    while (pos[0] < tokens.size && (tokens[pos[0]] == "+" || tokens[pos[0]] == "-")) {
        let op = tokens[pos[0]]
        pos[0] += 1
        let rhs = cssParseProduct(tokens, pos, ctx)
        if (op == "+") { v += rhs } else { v -= rhs }
    }
    v
}

func cssParseProduct(tokens: Array<String>, pos: Array<Int64>, ctx: CssUnitContext): Float64 {
    var v = cssParseAtom(tokens, pos, ctx)
    while (pos[0] < tokens.size && (tokens[pos[0]] == "*" || tokens[pos[0]] == "/")) {
        let op = tokens[pos[0]]
        pos[0] += 1
        let rhs = cssParseAtom(tokens, pos, ctx)
        if (op == "*") { v *= rhs } else { v = if (rhs == 0.0) { 0.0 } else { v / rhs } }
    }
    v
}

func cssParseAtom(tokens: Array<String>, pos: Array<Int64>, ctx: CssUnitContext): Float64 {
    if (pos[0] >= tokens.size) { return 0.0 }
    let t = tokens[pos[0]]
    pos[0] += 1
    if (t == "(") {
        let v = cssParseSum(tokens, pos, ctx)
        if (pos[0] < tokens.size && tokens[pos[0]] == ")") { pos[0] += 1 }
        return v
    }
    if (t == "-") { return -cssParseAtom(tokens, pos, ctx) }
    if (t == "+") { return cssParseAtom(tokens, pos, ctx) }
    if (pos[0] < tokens.size && tokens[pos[0]] == "(" && (t == "min" || t == "max" || t == "clamp" || t == "calc")) {
        pos[0] += 1
        let args = ArrayList<Float64>()
        while (pos[0] < tokens.size && tokens[pos[0]] != ")") {
            args.add(cssParseSum(tokens, pos, ctx))
            if (pos[0] < tokens.size && tokens[pos[0]] == ",") { pos[0] += 1 }
        }
        if (pos[0] < tokens.size) { pos[0] += 1 }
        if (args.size == 0) { return 0.0 }
        if (t == "min") {
            var m = args[0]
            for (a in args) { if (a < m) { m = a } }
            return m
        }
        if (t == "max") {
            var m = args[0]
            for (a in args) { if (a > m) { m = a } }
            return m
        }
        if (t == "clamp" && args.size >= 3) {
            var v = args[1]
            if (v < args[0]) { v = args[0] }
            if (v > args[2]) { v = args[2] }
            return v
        }
        return args[0]
    }
    cssUnitPrimitive(t, ctx)
}

func cssParseNumber(text: String): Float64 {
    let t = text.trimAscii()
    if (t == "") { return 0.0 }
    try { return Float64.parse(t) } catch (e: Exception) { return 0.0 }
}

func cssUnitPrimitive(token: String, ctx: CssUnitContext): Float64 {
    let s = token.trimAscii()
    let n = s.size
    if (n == 0) { return 0.0 }
    if (s.endsWith("px") || s.endsWith("vp")) { return cssParseNumber(s[0..(n - 2)]) }
    if (s.endsWith("vmin")) {
        let m = if (ctx.widthPx < ctx.heightPx) { ctx.widthPx } else { ctx.heightPx }
        return cssParseNumber(s[0..(n - 4)]) * m / 100.0
    }
    if (s.endsWith("vmax")) {
        let m = if (ctx.widthPx > ctx.heightPx) { ctx.widthPx } else { ctx.heightPx }
        return cssParseNumber(s[0..(n - 4)]) * m / 100.0
    }
    if (s.endsWith("rem")) { return cssParseNumber(s[0..(n - 3)]) * ctx.rootFontPx }
    if (s.endsWith("em")) { return cssParseNumber(s[0..(n - 2)]) * ctx.fontPx }
    if (s.endsWith("vw")) { return cssParseNumber(s[0..(n - 2)]) * ctx.widthPx / 100.0 }
    if (s.endsWith("vh")) { return cssParseNumber(s[0..(n - 2)]) * ctx.heightPx / 100.0 }
    if (s.endsWith("%")) { return cssParseNumber(s[0..(n - 1)]) * ctx.percentBasePx / 100.0 }
    cssParseNumber(s)
}

func cssUnitValue(text: String, ctx: CssUnitContext): Float64 {
    let t = text.trimAscii()
    if ((t.startsWith("calc(") || t.startsWith("min(") || t.startsWith("max(") || t.startsWith("clamp(")) &&
        t.endsWith(")")) {
        let toks = cssMathTokens(t)
        let pos = [0]
        return cssParseSum(toks, pos, ctx)
    }
    cssUnitPrimitive(t, ctx)
}

func colorCtx(): CssUnitContext {
    CssUnitContext(widthPx: 100.0, heightPx: 100.0, rootFontPx: 16.0, fontPx: 16.0, percentBasePx: 100.0)
}

func cssColorValue(text: String): Color {
    let t = text.trimAscii()
    if (t.startsWith("rgb(") || t.startsWith("rgba(")) {
        let start = if (t.startsWith("rgba(")) { 5 } else { 4 }
        let parts = t[start..(t.size - 1)].split(',')
        if (parts.size >= 3) {
            let r = cssUnitValue(parts[0].trimAscii(), colorCtx()) / 255.0
            let g = cssUnitValue(parts[1].trimAscii(), colorCtx()) / 255.0
            let b = cssUnitValue(parts[2].trimAscii(), colorCtx()) / 255.0
            var a = if (parts.size >= 4) { cssUnitValue(parts[3].trimAscii(), colorCtx()) } else { 1.0 }
            if (t.startsWith("rgba(") && parts[3].trimAscii().indexOf('%').isNone() && a > 1.0) { a = a / 255.0 }
            return Color(clamp01(r), clamp01(g), clamp01(b), alpha: clamp01(a))
        }
    }
    if (t.startsWith("hsl(") || t.startsWith("hsla(")) {
        let start = if (t.startsWith("hsla(")) { 5 } else { 4 }
        let parts = t[start..(t.size - 1)].split(',')
        if (parts.size >= 3) {
            let h = cssUnitValue(parts[0].trimAscii(), colorCtx()) / 360.0
            let s = cssUnitValue(parts[1].trimAscii(), colorCtx()) / 100.0
            let l = cssUnitValue(parts[2].trimAscii(), colorCtx()) / 100.0
            let a = if (parts.size >= 4) { cssUnitValue(parts[3].trimAscii(), colorCtx()) } else { 1.0 }
            let hue = h - floor(h)
            let rr = hue * 6.0
            let c = (1.0 - abs(2.0 * l - 1.0)) * s
            let mod2 = rr - floor(rr / 2.0) * 2.0
            let x = c * (1.0 - abs(mod2 - 1.0))
            var r = 0.0
            var g = 0.0
            var b = 0.0
            if (rr < 1.0) { r = c; g = x }
            else if (rr < 2.0) { r = x; g = c }
            else if (rr < 3.0) { g = c; b = x }
            else if (rr < 4.0) { g = x; b = c }
            else if (rr < 5.0) { r = x; b = c }
            else { r = c; b = x }
            let m = l - c / 2.0
            return Color(clamp01(r + m), clamp01(g + m), clamp01(b + m), alpha: clamp01(a))
        }
    }
    try { return ColorCodec.parse(t) } catch (e: Exception) { return Color(0.0, 0.0, 0.0) }
}

func cssSplitTokens(text: String): Array<String> {
    let out = ArrayList<String>()
    let n = text.size
    var i: Int64 = 0
    var tokenStart: Int64 = -1
    var depth: Int64 = 0
    while (i < n) {
        let c = text[i]
        let v = Int64(c)
        if (v == 40) { depth += 1 } else if (v == 41 && depth > 0) { depth -= 1 }
        if (depth == 0 && isCssSpace(c)) {
            if (tokenStart >= 0) {
                let t = text[tokenStart..i].trimAscii()
                if (t != "") { out.add(t) }
                tokenStart = -1
            }
        } else if (tokenStart < 0) {
            tokenStart = i
        }
        i += 1
    }
    if (tokenStart >= 0) {
        let t = text[tokenStart..n].trimAscii()
        if (t != "") { out.add(t) }
    }
    out.toArray()
}

func cssIsLengthToken(t: String): Bool {
    t.endsWith("px") || t.endsWith("vp") || t.endsWith("rem") || t.endsWith("em") || t.endsWith("vw") ||
        t.endsWith("vh") || t.endsWith("vmin") || t.endsWith("vmax") || t.endsWith("%") ||
        t.startsWith("calc(") || t.startsWith("min(") || t.startsWith("max(") || t.startsWith("clamp(")
}

class CssTransformParts {
    var tx: Float64 = 0.0
    var ty: Float64 = 0.0
    var scale: Float64 = 1.0
    var rot: Float64 = 0.0
}

func parseCssTransformParts(value: String, ctx: CssUnitContext): CssTransformParts {
    let p = CssTransformParts()
    let n = value.size
    var i: Int64 = 0
    while (i < n) {
        while (i < n && (isCssSpace(value[i]) || Int64(value[i]) == 41)) { i += 1 }
        if (i >= n) { break }
        let start = i
        while (i < n && Int64(value[i]) != 40) { i += 1 }
        let fn = value[start..i].trimAscii()
        if (i >= n) { break }
        let argStart = i + 1
        while (i < n && Int64(value[i]) != 41) { i += 1 }
        let arg = value[argStart..i].trimAscii()
        if (fn == "translateX") {
            p.tx = cssUnitValue(arg, ctx)
        } else if (fn == "translateY") {
            p.ty = cssUnitValue(arg, ctx)
        } else if (fn == "translate") {
            let parts = arg.split(',')
            if (parts.size >= 1) { p.tx = cssUnitValue(parts[0].trimAscii(), ctx) }
            if (parts.size >= 2) { p.ty = cssUnitValue(parts[1].trimAscii(), ctx) }
        } else if (fn == "scale") {
            let s = cssUnitValue(arg, ctx)
            if (s > 0.0) { p.scale = s }
        } else if (fn == "rotate") {
            if (arg.endsWith("deg")) { p.rot = cssParseNumber(arg[0..(arg.size - 3)]) }
            else if (arg.endsWith("rad")) {
                p.rot = cssParseNumber(arg[0..(arg.size - 3)]) * 180.0 / 3.141592653589793
            }
        }
    }
    p
}

class KeyframeState {
    var hasOpacity = false
    var opacity = 1.0
    var hasBg = false
    var bg = Color(0.0, 0.0, 0.0)
    var hasFg = false
    var fg = Color(0.0, 0.0, 0.0)
    var hasBorderColor = false
    var borderColor = Color(0.0, 0.0, 0.0)
    var hasBorderWidth = false
    var borderWidth = 1.0
    var hasRadius = false
    var radius: Array<Float64> = [0.0, 0.0, 0.0, 0.0]
    var radiusPercent = false
    var hasTransform = false
    var tx = 0.0
    var ty = 0.0
    var scale = 1.0
    var rot = 0.0
    var hasWidth = false
    var width = 0.0
    var hasHeight = false
    var height = 0.0
}

func parseKeyframeState(decls: Array<CssDecl>, ctx: CssUnitContext): KeyframeState {
    let s = KeyframeState()
    for (d in decls) {
        let pn = d.property.trimAscii()
        let v = d.value.trimAscii()
        if (pn == "opacity") {
            s.hasOpacity = true
            s.opacity = cssUnitValue(v, ctx)
        } else if (pn == "background" || pn == "background-color") {
            s.hasBg = true
            s.bg = cssColorValue(v)
        } else if (pn == "color") {
            s.hasFg = true
            s.fg = cssColorValue(v)
        } else if (pn == "border-color") {
            s.hasBorderColor = true
            s.borderColor = cssColorValue(v)
        } else if (pn == "border") {
            for (t in cssSplitTokens(v)) {
                if (cssIsLengthToken(t)) {
                    s.hasBorderWidth = true
                    s.borderWidth = cssUnitValue(t, ctx)
                } else if (t != "solid" && t != "dashed" && t != "none") {
                    s.hasBorderColor = true
                    s.borderColor = cssColorValue(t)
                }
            }
        } else if (pn == "border-width") {
            s.hasBorderWidth = true
            s.borderWidth = cssUnitValue(v, ctx)
        } else if (pn == "border-radius") {
            let toks = cssSplitTokens(v)
            let vals = ArrayList<Float64>()
            var pct = false
            for (t in toks) {
                if (t.endsWith('%')) {
                    pct = true
                    vals.add(cssParseNumber(t[0..(t.size - 1)]))
                } else {
                    vals.add(cssUnitValue(t, ctx))
                }
            }
            if (vals.size > 0) {
                let tl = vals[0]
                let tr = if (vals.size > 1) { vals[1] } else { tl }
                let br = if (vals.size > 2) { vals[2] } else { tl }
                let bl = if (vals.size > 3) { vals[3] } else { tr }
                s.hasRadius = true
                s.radius = [tl, tr, br, bl]
                s.radiusPercent = pct
            }
        } else if (pn == "transform") {
            let tp = parseCssTransformParts(v, ctx)
            s.hasTransform = true
            s.tx = tp.tx
            s.ty = tp.ty
            s.scale = tp.scale
            s.rot = tp.rot
        } else if (pn == "width") {
            s.hasWidth = true
            s.width = cssUnitValue(v, ctx)
        } else if (pn == "height") {
            s.hasHeight = true
            s.height = cssUnitValue(v, ctx)
        }
    }
    s
}

func lerpCssF(a: Float64, b: Float64, t: Float64): Float64 {
    a + (b - a) * t
}

func lerpCssColor(a: Color, b: Color, t: Float64): Color {
    Color(lerpCssF(a.red, b.red, t), lerpCssF(a.green, b.green, t), lerpCssF(a.blue, b.blue, t),
        alpha: lerpCssF(a.alpha, b.alpha, t))
}

func interpolateKeyframeStates(a: KeyframeState, b: KeyframeState, t: Float64): KeyframeState {
    let r = KeyframeState()
    r.hasOpacity = a.hasOpacity || b.hasOpacity
    if (a.hasOpacity && b.hasOpacity) { r.opacity = lerpCssF(a.opacity, b.opacity, t) }
    else if (a.hasOpacity) { r.opacity = a.opacity } else if (b.hasOpacity) { r.opacity = b.opacity }
    r.hasBg = a.hasBg || b.hasBg
    if (a.hasBg && b.hasBg) { r.bg = lerpCssColor(a.bg, b.bg, t) }
    else if (a.hasBg) { r.bg = a.bg } else if (b.hasBg) { r.bg = b.bg }
    r.hasFg = a.hasFg || b.hasFg
    if (a.hasFg && b.hasFg) { r.fg = lerpCssColor(a.fg, b.fg, t) }
    else if (a.hasFg) { r.fg = a.fg } else if (b.hasFg) { r.fg = b.fg }
    r.hasBorderColor = a.hasBorderColor || b.hasBorderColor
    if (a.hasBorderColor && b.hasBorderColor) { r.borderColor = lerpCssColor(a.borderColor, b.borderColor, t) }
    else if (a.hasBorderColor) { r.borderColor = a.borderColor } else if (b.hasBorderColor) {
        r.borderColor = b.borderColor
    }
    r.hasBorderWidth = a.hasBorderWidth || b.hasBorderWidth
    if (a.hasBorderWidth && b.hasBorderWidth) { r.borderWidth = lerpCssF(a.borderWidth, b.borderWidth, t) }
    else if (a.hasBorderWidth) { r.borderWidth = a.borderWidth } else if (b.hasBorderWidth) {
        r.borderWidth = b.borderWidth
    }
    r.hasRadius = a.hasRadius || b.hasRadius
    if (a.hasRadius && b.hasRadius && a.radiusPercent == b.radiusPercent) {
        r.radiusPercent = a.radiusPercent
        r.radius = [lerpCssF(a.radius[0], b.radius[0], t), lerpCssF(a.radius[1], b.radius[1], t),
            lerpCssF(a.radius[2], b.radius[2], t), lerpCssF(a.radius[3], b.radius[3], t)]
    } else if (a.hasRadius && (!b.hasRadius || (a.radiusPercent && !b.radiusPercent))) {
        r.radiusPercent = a.radiusPercent
        r.radius = [a.radius[0], a.radius[1], a.radius[2], a.radius[3]]
    } else if (b.hasRadius) {
        r.radiusPercent = b.radiusPercent
        r.radius = [b.radius[0], b.radius[1], b.radius[2], b.radius[3]]
    }
    r.hasTransform = a.hasTransform || b.hasTransform
    if (a.hasTransform && b.hasTransform) {
        r.tx = lerpCssF(a.tx, b.tx, t)
        r.ty = lerpCssF(a.ty, b.ty, t)
        r.scale = lerpCssF(a.scale, b.scale, t)
        r.rot = lerpCssF(a.rot, b.rot, t)
    } else if (a.hasTransform) {
        r.tx = a.tx
        r.ty = a.ty
        r.scale = a.scale
        r.rot = a.rot
    } else if (b.hasTransform) {
        r.tx = b.tx
        r.ty = b.ty
        r.scale = b.scale
        r.rot = b.rot
    }
    r.hasWidth = a.hasWidth || b.hasWidth
    if (a.hasWidth && b.hasWidth) { r.width = lerpCssF(a.width, b.width, t) } else if (a.hasWidth) {
        r.width = a.width
    } else if (b.hasWidth) { r.width = b.width }
    r.hasHeight = a.hasHeight || b.hasHeight
    if (a.hasHeight && b.hasHeight) { r.height = lerpCssF(a.height, b.height, t) } else if (a.hasHeight) {
        r.height = a.height
    } else if (b.hasHeight) { r.height = b.height }
    r
}

func stateToModifier(s: KeyframeState): Modifier {
    var mod = Modifier.empty()
    if (s.hasOpacity) { mod = mod.opacity(s.opacity) }
    if (s.hasBg) { mod = mod.background(s.bg) }
    if (s.hasFg) { mod = mod.foreground(s.fg) }
    if (s.hasBorderColor) { mod = mod.border(Vp(s.borderWidth), s.borderColor) }
    if (s.hasRadius) {
        if (s.radiusPercent) {
            mod = mod.borderRadiusEachPercent(topLeft: s.radius[0], topRight: s.radius[1],
                bottomRight: s.radius[2], bottomLeft: s.radius[3])
        } else {
            mod = mod.borderRadiusEach(topLeft: Vp(s.radius[0]), topRight: Vp(s.radius[1]),
                bottomRight: Vp(s.radius[2]), bottomLeft: Vp(s.radius[3]))
        }
    }
    if (s.hasTransform) {
        mod = mod.transform(translateX: s.tx, translateY: s.ty, scale: s.scale, rotateDeg: s.rot)
    }
    if (s.hasWidth) { mod = mod.width(Vp(s.width)) }
    if (s.hasHeight) { mod = mod.height(Vp(s.height)) }
    mod
}

func applyCssDeclaration(mod: Modifier, rawProp: String, rawValue: String, ctx: CssUnitContext): Modifier {
    let propName = rawProp.trimAscii()
    let value = rawValue.trimAscii()
    if (value == "") { return mod }
    if (propName == "background" || propName == "background-color") {
        if (value.startsWith("linear-gradient(") || value.startsWith("linear-gradient (")) {
            let lp = match (value.indexOf('(')) { case Some(v) => v; case None => -1 }
            let inner = value[(lp + 1)..(value.size - 1)]
            let cols = ArrayList<Color>()
            for (part in inner.split(',')) { cols.add(cssColorValue(part.trimAscii())) }
            if (cols.size >= 2) { return mod.backgroundGradient(cols.toArray()) }
        }
        return mod.background(cssColorValue(value))
    }
    if (propName == "color") { return mod.foreground(cssColorValue(value)) }
    if (propName == "opacity") { return mod.opacity(cssUnitValue(value, ctx)) }
    if (propName == "border") {
        let toks = cssSplitTokens(value)
        var width: Float64 = 1.0
        var col = Color(0.0, 0.0, 0.0)
        for (t in toks) {
            if (cssIsLengthToken(t)) { width = cssUnitValue(t, ctx) }
            else if (t != "solid" && t != "dashed" && t != "none") { col = cssColorValue(t) }
        }
        if (value == "none") { return mod }
        return mod.border(Vp(width), col)
    }
    if (propName == "border-color") { return mod.border(Vp(1.0), cssColorValue(value)) }
    if (propName.startsWith("border-") && (propName.endsWith("-top") || propName.endsWith("-right") ||
        propName.endsWith("-bottom") || propName.endsWith("-left"))) {
        let toks = cssSplitTokens(value)
        var width: Float64 = 1.0
        var col = Color(0.0, 0.0, 0.0)
        for (t in toks) {
            if (cssIsLengthToken(t)) { width = cssUnitValue(t, ctx) }
            else if (t != "solid" && t != "none") { col = cssColorValue(t) }
        }
        let side = if (propName.endsWith("-top")) { BoxSide.Top } else if (propName.endsWith("-right")) {
            BoxSide.Right
        } else if (propName.endsWith("-bottom")) { BoxSide.Bottom } else { BoxSide.Left }
        return mod.borderSide(side, Vp(width), col)
    }
    if (propName == "border-radius") {
        let toks = cssSplitTokens(value)
        if (toks.size == 1) {
            if (toks[0].endsWith('%')) {
                let p = cssParseNumber(toks[0][0..(toks[0].size - 1)])
                return mod.borderRadiusEachPercent(topLeft: p, topRight: p, bottomRight: p, bottomLeft: p)
            }
            return mod.borderRadius(Vp(cssUnitValue(toks[0], ctx)))
        }
        let vals = ArrayList<Float64>()
        var pct = false
        for (t in toks) {
            if (t.endsWith('%')) {
                pct = true
                vals.add(cssParseNumber(t[0..(t.size - 1)]))
            } else {
                vals.add(cssUnitValue(t, ctx))
            }
        }
        let tl = vals[0]
        let tr = if (vals.size > 1) { vals[1] } else { tl }
        let br = if (vals.size > 2) { vals[2] } else { tl }
        let bl = if (vals.size > 3) { vals[3] } else { tr }
        if (pct) { return mod.borderRadiusEachPercent(topLeft: tl, topRight: tr, bottomRight: br, bottomLeft: bl) }
        return mod.borderRadiusEach(topLeft: Vp(tl), topRight: Vp(tr), bottomRight: Vp(br), bottomLeft: Vp(bl))
    }
    if (propName == "padding" || propName == "margin") {
        let toks = cssSplitTokens(value)
        let vals = Array<Float64>(toks.size, { i => cssUnitValue(toks[i], ctx) })
        let top = vals[0]
        let right = if (vals.size > 1) { vals[1] } else { top }
        let bottom = if (vals.size > 2) { vals[2] } else { top }
        let left = if (vals.size > 3) { vals[3] } else { right }
        if (propName == "padding") {
            return mod.paddingEach(left: left, right: right, top: top, bottom: bottom)
        }
        return mod.marginEach(left: left, right: right, top: top, bottom: bottom)
    }
    if (propName == "width") { return mod.width(Vp(cssUnitValue(value, ctx))) }
    if (propName == "height") { return mod.height(Vp(cssUnitValue(value, ctx))) }
    if (propName == "font-size") { return mod.font(size: cssUnitValue(value, ctx)) }
    if (propName == "font-weight") {
        let w = if (value == "bold") { 700 } else if (value == "normal") { 400 } else {
            try { Int64.parse(value) } catch (e: Exception) { 400 }
        }
        return mod.font(weight: w)
    }
    if (propName == "font-style") { return mod.font(italic: value == "italic") }
    if (propName == "font-family") {
        var fam = value
        if (fam.startsWith('"') && fam.endsWith('"') && fam.size >= 2) { fam = fam[1..(fam.size - 1)] }
        else if (fam.startsWith("'") && fam.endsWith("'") && fam.size >= 2) { fam = fam[1..(fam.size - 1)] }
        return mod.font(family: fam)
    }
    if (propName == "text-align") {
        let a = if (value == "center") { TextAlign.Center } else if (value == "right" || value == "end") {
            TextAlign.End
        } else { TextAlign.Start }
        return mod.textAlign(a)
    }
    if (propName == "text-overflow") {
        return mod.textOverflow(if (value == "ellipsis") { TextOverflow.Ellipsis } else { TextOverflow.Clip })
    }
    if (propName == "z-index") {
        var z: Int64 = 0
        try { z = Int64.parse(value) } catch (e: Exception) { z = 0 }
        return mod.zIndex(z)
    }
    if (propName == "transform") {
        let tp = parseCssTransformParts(value, ctx)
        return mod.transform(translateX: tp.tx, translateY: tp.ty, scale: tp.scale, rotateDeg: tp.rot)
    }
    if (propName == "transition-duration") {
        match (parseCssTimeMs(value)) {
            case Some(ms) => return mod.transition(durationMs: ms)
            case None => return mod
        }
    }
    if (propName == "transition") {
        for (tok in cssSplitTokens(value)) {
            match (parseCssTimeMs(tok)) {
                case Some(ms) => return mod.transition(durationMs: ms)
                case None => ()
            }
        }
        return mod
    }
    mod
}

func cssPropertyContext(propName: String, ctx: CssUnitContext, media: CssMedia, ownFontPx: Float64,
    parentFontPx: Float64): CssUnitContext {
    if (propName == "height") { return ctx.withPercent(media.heightPx) }
    if (propName == "font-size") { return ctx.withFont(parentFontPx).withPercent(parentFontPx) }
    if (propName == "width" || propName == "padding" || propName == "margin" || propName == "border-radius" ||
        propName == "transform" || propName == "opacity" || propName == "border" ||
        propName.startsWith("border-")) {
        return ctx.withPercent(media.widthPx)
    }
    ctx
}

func clamp01(v: Float64): Float64 { if (v < 0.0) { 0.0 } else if (v > 1.0) { 1.0 } else { v } }
