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
import fountain::f_ui.layout.UiEnv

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

    init(selector: String, specificity: Int64, order: Int64, decls: Array<CssDecl>, media!: String = "",
        layer!: String = "") {
        this.selector = selector
        this.specificity = specificity
        this.order = order
        this.decls = decls
        this.media = media
        this.layer = layer
    }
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

/** CSS 引擎：@media/@supports/@layer、复杂选择器、变量、calc/min/max/clamp、颜色函数、继承与常用属性映射。 */
public class StyleSheet {
    let rules: ArrayList<CssRule>
    let variables: HashMap<String, String>
    let layerOrder: HashMap<String, Int64>

    init(rules: ArrayList<CssRule>, variables: HashMap<String, String>, layerOrder: HashMap<String, Int64>) {
        this.rules = rules
        this.variables = variables
        this.layerOrder = layerOrder
    }

    public static func parse(css: String): StyleSheet {
        let cleaned = stripCssComments(css)
        let rules = ArrayList<CssRule>()
        let vars = HashMap<String, String>()
        let layers = HashMap<String, Int64>()
        parseRules(cleaned, 0, cleaned.size, "", "", rules, vars, layers, [0], [0])
        StyleSheet(rules, vars, layers)
    }

    public func ruleCount(): Int64 { this.rules.size }

    /** 解析单个 CSS 颜色值（供样式表外复用与测试）。 */
    public static func parseColor(text: String): Color {
        cssColorValue(text)
    }

    public func variable(name: String): Option<String> { this.variables.get(name) }

    public func modifierFor(tag: String, id: String, classes: String,
        flags!: InteractionFlags = InteractionFlags(), media!: CssMedia = CssMedia(),
        parent!: Option<ResolvedStyle> = None): Modifier {
        let el = CssElement.fromClassList(tag, id, classes)
        this.modifierForElement(el, flags: flags, media: media, parent: parent)
    }

    public func modifierForElement(el: CssElement, flags!: InteractionFlags = InteractionFlags(),
        media!: CssMedia = CssMedia(), parent!: Option<ResolvedStyle> = None): Modifier {
        let applied = ArrayList<CssApplied>()
        var seq: Int64 = 0
        var anonIdx: Int64 = 0
        for (r in this.rules) {
            if (!cssMediaMatches(r.media, media)) { continue }
            if (!cssSelectorMatchesElement(r.selector, el, flags)) { continue }
            var layerRank: Int64 = 1000000
            if (r.layer != "") {
                let key = if (r.layer == "__anon__") { "__anon__${anonIdx}" } else { r.layer }
                match (this.layerOrder.get(key)) { case Some(v) => layerRank = v; case None => () }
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
        var mod = Modifier.empty()
        var ownColor = false
        var ownFont = false
        for (a in applied) {
            if (a.property == "color") { ownColor = true }
            if (a.property == "font-family" || a.property == "font-size" || a.property == "font-weight" ||
                a.property == "font-style") { ownFont = true }
            mod = applyCssDeclaration(mod, a.property, a.value)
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

func parseRules(css: String, start: Int64, end: Int64, media: String, layer: String, rules: ArrayList<CssRule>,
    vars: HashMap<String, String>, layers: HashMap<String, Int64>, orderRef: Array<Int64>,
    layerRef: Array<Int64>): Unit {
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
                    if (key != "" && layers.get(key).isNone()) {
                        layers.add(key, layerRef[0])
                        layerRef[0] += 1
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
            parseRules(css, bodyStart, bodyEnd, combined, layer, rules, vars, layers, orderRef, layerRef)
            continue
        }
        if (selectorText.startsWith("@supports")) {
            if (cssSupportsCondition(selectorText[9..selectorText.size].trimAscii())) {
                parseRules(css, bodyStart, bodyEnd, media, layer, rules, vars, layers, orderRef, layerRef)
            }
            continue
        }
        if (selectorText.startsWith("@layer")) {
            var lname = selectorText[6..selectorText.size].trimAscii()
            if (lname == "") {
                lname = "__anon__${layerRef[0]}"
                if (layers.get(lname).isNone()) {
                    layers.add(lname, layerRef[0])
                    layerRef[0] += 1
                }
            } else if (layers.get(lname).isNone()) {
                layers.add(lname, layerRef[0])
                layerRef[0] += 1
            }
            parseRules(css, bodyStart, bodyEnd, media, lname, rules, vars, layers, orderRef, layerRef)
            continue
        }
        if (selectorText == "" || selectorText.startsWith('@')) { continue }
        let body = if (bodyEnd > bodyStart) { css[bodyStart..bodyEnd] } else { "" }
        let decls = parseCssDeclarations(body)
        for (rawSel in cssSplitTopLevelCommas(selectorText)) {
            let sel = rawSel.trimAscii()
            if (sel == "") { continue }
            if (sel == ":root" || sel == "html") {
                for (d in decls) {
                    if (d.property.startsWith('--') && !d.important) {
                        vars.add(d.property[2..d.property.size], d.value)
                    } else {
                        rules.add(CssRule(sel, cssSpecificity(sel), orderRef[0], [d], media: media, layer: layer))
                    }
                }
            } else {
                rules.add(CssRule(sel, cssSpecificity(sel), orderRef[0], decls, media: media, layer: layer))
            }
        }
        orderRef[0] += 1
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
    if (name == "min-width") { return media.widthPx >= cssUnitValue(val) }
    if (name == "max-width") { return media.widthPx <= cssUnitValue(val) }
    if (name == "width") { return abs(media.widthPx - cssUnitValue(val)) < 0.5 }
    if (name == "min-height") { return media.heightPx >= cssUnitValue(val) }
    if (name == "max-height") { return media.heightPx <= cssUnitValue(val) }
    if (name == "height") { return abs(media.heightPx - cssUnitValue(val)) < 0.5 }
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
                if (pname == "not" || pname == "is") { spec += cssSpecificity(arg) }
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
                let op = if (eq > 0 && (Int64(inner[eq - 1]) == 126 || Int64(inner[eq - 1]) == 94 || Int64(inner[eq - 1]) == 36)) {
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
            } else if (pname == "not") {
                if (cssCompoundMatchesElement(arg, el, flags)) { return false }
            } else if (pname == "is" || pname == "where") {
                var ok = false
                for (sel in arg.split(',')) {
                    if (cssSelectorMatchesElement(sel.trimAscii(), el, flags)) { ok = true }
                }
                if (!ok) { return false }
            } else { return false }
        } else { i += 1 }
    }
    true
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

func cssParseSum(tokens: Array<String>, pos: Array<Int64>): Float64 {
    var v = cssParseProduct(tokens, pos)
    while (pos[0] < tokens.size && (tokens[pos[0]] == "+" || tokens[pos[0]] == "-")) {
        let op = tokens[pos[0]]
        pos[0] += 1
        let rhs = cssParseProduct(tokens, pos)
        if (op == "+") { v += rhs } else { v -= rhs }
    }
    v
}

func cssParseProduct(tokens: Array<String>, pos: Array<Int64>): Float64 {
    var v = cssParseAtom(tokens, pos)
    while (pos[0] < tokens.size && (tokens[pos[0]] == "*" || tokens[pos[0]] == "/")) {
        let op = tokens[pos[0]]
        pos[0] += 1
        let rhs = cssParseAtom(tokens, pos)
        if (op == "*") { v *= rhs } else { v = if (rhs == 0.0) { 0.0 } else { v / rhs } }
    }
    v
}

func cssParseAtom(tokens: Array<String>, pos: Array<Int64>): Float64 {
    if (pos[0] >= tokens.size) { return 0.0 }
    let t = tokens[pos[0]]
    pos[0] += 1
    if (t == "(") {
        let v = cssParseSum(tokens, pos)
        if (pos[0] < tokens.size && tokens[pos[0]] == ")") { pos[0] += 1 }
        return v
    }
    if (t == "-") { return -cssParseAtom(tokens, pos) }
    if (t == "+") { return cssParseAtom(tokens, pos) }
    if (pos[0] < tokens.size && tokens[pos[0]] == "(" && (t == "min" || t == "max" || t == "clamp" || t == "calc")) {
        pos[0] += 1
        let args = ArrayList<Float64>()
        while (pos[0] < tokens.size && tokens[pos[0]] != ")") {
            args.add(cssParseSum(tokens, pos))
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
    cssUnitPrimitive(t)
}

func cssUnitPrimitive(token: String): Float64 {
    var s = token.trimAscii()
    if (s.endsWith("px") || s.endsWith("vp")) { s = s[0..(s.size - 2)] }
    else if (s.endsWith("rem")) { s = s[0..(s.size - 3)]; try { return Float64.parse(s) * 16.0 } catch (e: Exception) { return 0.0 } }
    else if (s.endsWith("em")) { s = s[0..(s.size - 2)]; try { return Float64.parse(s) * 16.0 } catch (e: Exception) { return 0.0 } }
    else if (s.endsWith("%")) { s = s[0..(s.size - 1)] }
    try { return Float64.parse(s) } catch (e: Exception) { return 0.0 }
}

func cssUnitValue(text: String): Float64 {
    let t = text.trimAscii()
    if ((t.startsWith("calc(") || t.startsWith("min(") || t.startsWith("max(") || t.startsWith("clamp(")) &&
        t.endsWith(")")) {
        let toks = cssMathTokens(t)
        let pos = [0]
        return cssParseSum(toks, pos)
    }
    cssUnitPrimitive(t)
}

func cssColorValue(text: String): Color {
    let t = text.trimAscii()
    if (t.startsWith("rgb(") || t.startsWith("rgba(")) {
        let start = if (t.startsWith("rgba(")) { 5 } else { 4 }
        let parts = t[start..(t.size - 1)].split(',')
        if (parts.size >= 3) {
            let r = cssUnitValue(parts[0].trimAscii()) / 255.0
            let g = cssUnitValue(parts[1].trimAscii()) / 255.0
            let b = cssUnitValue(parts[2].trimAscii()) / 255.0
            var a = if (parts.size >= 4) { cssUnitValue(parts[3].trimAscii()) } else { 1.0 }
            if (t.startsWith("rgba(") && parts[3].trimAscii().indexOf('%').isNone() && a > 1.0) { a = a / 255.0 }
            return Color(clamp01(r), clamp01(g), clamp01(b), alpha: clamp01(a))
        }
    }
    if (t.startsWith("hsl(") || t.startsWith("hsla(")) {
        let start = if (t.startsWith("hsla(")) { 5 } else { 4 }
        let parts = t[start..(t.size - 1)].split(',')
        if (parts.size >= 3) {
            let h = cssUnitValue(parts[0].trimAscii()) / 360.0
            let s = cssUnitValue(parts[1].trimAscii()) / 100.0
            let l = cssUnitValue(parts[2].trimAscii()) / 100.0
            let a = if (parts.size >= 4) { cssUnitValue(parts[3].trimAscii()) } else { 1.0 }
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

func applyCssDeclaration(mod: Modifier, rawProp: String, rawValue: String): Modifier {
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
    if (propName == "opacity") { return mod.opacity(cssUnitValue(value)) }
    if (propName == "border") {
        let toks = cssSplitTokens(value)
        var width: Float64 = 1.0
        var col = Color(0.0, 0.0, 0.0)
        for (t in toks) {
            if (t.endsWith("px") || t.endsWith("vp") || t.startsWith("calc(") || t.startsWith("min(") ||
                t.startsWith("max(") || t.startsWith("clamp(")) { width = cssUnitValue(t) }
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
            if (t.endsWith("px") || t.endsWith("vp") || t.startsWith("calc(")) { width = cssUnitValue(t) }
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
                let p = cssUnitValue(toks[0][0..(toks[0].size - 1)])
                return mod.borderRadiusEachPercent(topLeft: p, topRight: p, bottomRight: p, bottomLeft: p)
            }
            return mod.borderRadius(Vp(cssUnitValue(toks[0])))
        }
        let vals = ArrayList<Float64>()
        var pct = false
        for (t in toks) {
            if (t.endsWith('%')) { pct = true; vals.add(cssUnitValue(t[0..(t.size - 1)])) }
            else { vals.add(cssUnitValue(t)) }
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
        let vals = Array<Float64>(toks.size, { i => cssUnitValue(toks[i]) })
        let top = vals[0]
        let right = if (vals.size > 1) { vals[1] } else { top }
        let bottom = if (vals.size > 2) { vals[2] } else { top }
        let left = if (vals.size > 3) { vals[3] } else { right }
        if (propName == "padding") {
            return mod.paddingEach(left: left, right: right, top: top, bottom: bottom)
        }
        return mod.marginEach(left: left, right: right, top: top, bottom: bottom)
    }
    if (propName == "width") { return mod.width(Vp(cssUnitValue(value))) }
    if (propName == "height") { return mod.height(Vp(cssUnitValue(value))) }
    if (propName == "font-size") { return mod.font(size: cssUnitValue(value)) }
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
        var tx = 0.0
        var ty = 0.0
        var sc = 1.0
        var rot = 0.0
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
            if (fn == "translateX") { tx = cssUnitValue(arg) }
            else if (fn == "translateY") { ty = cssUnitValue(arg) }
            else if (fn == "scale") { sc = cssUnitValue(arg) }
            else if (fn == "rotate") {
                if (arg.endsWith("deg")) { rot = cssUnitValue(arg[0..(arg.size - 3)]) }
            }
        }
        return mod.transform(translateX: tx, translateY: ty, scale: if (sc > 0.0) { sc } else { 1.0 }, rotateDeg: rot)
    }
    if (propName == "transition-duration" || propName == "transition") {
        let ms = if (value.endsWith("ms")) { cssUnitValue(value[0..(value.size - 2)]) } else { cssUnitValue(value) * 1000.0 }
        return mod.transition(durationMs: Int64(ms))
    }
    mod
}

func clamp01(v: Float64): Float64 { if (v < 0.0) { 0.0 } else if (v > 1.0) { 1.0 } else { v } }
