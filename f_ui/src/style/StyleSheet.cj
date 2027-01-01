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
import fountain::f_gfx.base.Bitmap
import fountain::f_gfx.geom.{Color, Vp}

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

    init(selector: String, specificity: Int64, order: Int64, decls: Array<CssDecl>) {
        this.selector = selector
        this.specificity = specificity
        this.order = order
        this.decls = decls
    }
}

class CssApplied {
    let property: String
    let value: String
    let important: Bool
    let specificity: Int64
    let order: Int64
    let seq: Int64

    init(property: String, value: String, important: Bool, specificity: Int64, order: Int64, seq: Int64) {
        this.property = property
        this.value = value
        this.important = important
        this.specificity = specificity
        this.order = order
        this.seq = seq
    }
}

/** 轻量 CSS 样式表：选择器（类型/类/ID/通配/后代/子组合器/伪类）、自定义属性、!important 与常用属性到 Modifier 的映射。 */
public class StyleSheet {
    let rules: ArrayList<CssRule>
    let variables: HashMap<String, String>

    init(rules: ArrayList<CssRule>, variables: HashMap<String, String>) {
        this.rules = rules
        this.variables = variables
    }

    public static func parse(css: String): StyleSheet {
        let cleaned = stripCssComments(css)
        let rules = ArrayList<CssRule>()
        let vars = HashMap<String, String>()
        let n = cleaned.size
        var i: Int64 = 0
        var order: Int64 = 0
        while (i < n) {
            while (i < n && isCssSpace(cleaned[i])) { i += 1 }
            if (i >= n) { break }
            var selStart = i
            while (i < n && Int64(cleaned[i]) != 123) { i += 1 }
            if (i >= n) { break }
            let selectorText = cleaned[selStart..i].trimAscii()
            i += 1
            let bodyStart = i
            var depth: Int64 = 1
            while (i < n && depth > 0) {
                let c = Int64(cleaned[i])
                if (c == 123) { depth += 1 }
                else if (c == 125) { depth -= 1 }
                i += 1
            }
            if (depth != 0) { break }
            let bodyEnd = i - 1
            if (selectorText == "" || selectorText.startsWith('@')) { continue }
            let body = if (bodyEnd > bodyStart) { cleaned[bodyStart..bodyEnd] } else { "" }
            let decls = parseCssDeclarations(body)
            for (rawSel in selectorText.split(',')) {
                let sel = rawSel.trimAscii()
                if (sel == "") { continue }
                if (sel == ":root") {
                    for (d in decls) {
                        if (d.property.startsWith('--') && !d.important) {
                            vars.add(d.property[2..d.property.size], d.value)
                        } else {
                            rules.add(CssRule(sel, 0, order, [d]))
                        }
                    }
                } else {
                    rules.add(CssRule(sel, cssSpecificity(sel), order, decls))
                }
            }
            order += 1
        }
        StyleSheet(rules, vars)
    }

    public func ruleCount(): Int64 {
        this.rules.size
    }

    public func variable(name: String): Option<String> {
        this.variables.get(name)
    }

    /** 按标签/ID/类列表/交互状态匹配并级联（重要性 > 特异性 > 顺序）后生成 Modifier。 */
    public func modifierFor(tag: String, id: String, classes: String,
        flags!: InteractionFlags = InteractionFlags()): Modifier {
        let applied = ArrayList<CssApplied>()
        let classList = classes.split(' ', removeEmpty: true)
        var seq: Int64 = 0
        for (r in this.rules) {
            if (!cssSelectorMatches(r.selector, tag, id, classList, flags)) { continue }
            for (d in r.decls) {
                let resolved = resolveCssVars(d.value, this.variables, 0)
                applied.add(CssApplied(d.property, resolved, d.important, r.specificity, r.order, seq))
                seq += 1
            }
        }
        // 插入排序：important, specificity, order, seq 升序，后者覆盖前者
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
        for (a in applied) {
            mod = applyCssDeclaration(mod, a.property, a.value)
        }
        mod
    }
}

func cssAppliedLess(a: CssApplied, b: CssApplied): Bool {
    if (a.important != b.important) { return !a.important }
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
                        let propName = part[0..colon].trimAscii()
                        var val = part[colon + 1..part.size].trimAscii()
                        var imp = false
                        if (val.endsWith('!important')) {
                            imp = true
                            val = val[0..(val.size - 10)].trimAscii()
                        }
                        out.add(CssDecl(propName, val, important: imp))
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
    while (changed && guard < 8) {
        changed = false
        guard += 1
        var idx: Int64 = -1
        match (cur.indexOf("var(")) {
            case Some(v) => idx = v
            case None => idx = -1
        }
        if (idx < 0) { break }
        var start = idx + 4
        var depthP: Int64 = 1
        var i = start
        while (i < cur.size && depthP > 0) {
            let v = Int64(cur[i])
            if (v == 40) { depthP += 1 }
            else if (v == 41) { depthP -= 1 }
            i += 1
        }
        if (depthP != 0) { break }
        let inner = cur[start..(i - 1)].trimAscii()
        let comma = match (inner.indexOf(',')) {
            case Some(v) => v
            case None => -1
        }
        let varName = if (comma >= 0) { inner[0..comma].trimAscii() } else { inner }
        let fallback = if (comma >= 0) { inner[comma + 1..inner.size].trimAscii() } else { "" }
        let key = if (varName.startsWith('--')) { varName[2..varName.size] } else { varName }
        var replacement = fallback
        match (vars.get(key)) {
            case Some(v) => replacement = resolveCssVars(v, vars, depth + 1)
            case None => ()
        }
        cur = cur[0..idx] + replacement + cur[i..cur.size]
        changed = true
    }
    cur
}

func cssSpecificity(selector: String): Int64 {
    var spec: Int64 = 0
    var i: Int64 = 0
    var inBracket = false
    while (i < selector.size) {
        let ch = selector[i]
        let v = Int64(ch)
        if (v == 91) { inBracket = true }
        else if (v == 93) { inBracket = false }
        if (inBracket) { i += 1; continue }
        if (Int64(ch) == 35) {
            spec += 100
            i += 1
            while (i < selector.size && isCssIdentChar(selector[i])) { i += 1 }
        } else if (Int64(ch) == 46 || Int64(ch) == 58) {
            spec += 10
            i += 1
            while (i < selector.size && isCssIdentChar(selector[i])) { i += 1 }
        } else if (Int64(ch) == 42) {
            i += 1
        } else if (isCssIdentChar(selector[i])) {
            let start = i
            while (i < selector.size && isCssIdentChar(selector[i])) { i += 1 }
            let word = selector[start..i]
            if (!(word == '>' || word == '+' || word == '~')) { spec += 1 }
        } else {
            i += 1
        }
    }
    spec
}

func cssSelectorMatches(selector: String, tag: String, id: String, classes: Array<String>,
    flags: InteractionFlags): Bool {
    // 仅对目标元素匹配：组合器（空格/`>`）拆分为多个 compound，所有 compound 都必须匹配同一元素（简化后代/子语义）
    var start: Int64 = 0
    var found = false
    let n = selector.size
    var i: Int64 = 0
    while (i <= n) {
        let atEnd = i == n
        let sep = !atEnd && (isCssSpace(selector[i]) || Int64(selector[i]) == 62)
        if (atEnd || sep) {
            if (i > start) {
                let part = selector[start..i].trimAscii()
                if (part != "" && part != ">") {
                    if (!cssCompoundMatches(part, tag, id, classes, flags)) { return false }
                    found = true
                }
            }
            start = i + 1
        }
        i += 1
    }
    found
}

func cssCompoundMatches(compound: String, tag: String, id: String, classes: Array<String>,
    flags: InteractionFlags): Bool {
    var i: Int64 = 0
    let n = compound.size
    if (n == 0) { return false }
    // 前导 tag 或 *
    if (Int64(compound[0]) == 42) {
        i = 1
    } else if (isCssIdentChar(compound[0]) && Int64(compound[0]) != 45 && (Int64(compound[0]) < 48 || Int64(compound[0]) > 57)) {
        let start = i
        while (i < n && isCssIdentChar(compound[i])) { i += 1 }
        if (compound[start..i] != tag) { return false }
    }
    while (i < n) {
        let kind = compound[i]
        if (Int64(kind) == 46 || Int64(kind) == 35 || Int64(kind) == 58) {
            i += 1
            let start = i
            while (i < n && isCssIdentChar(compound[i])) { i += 1 }
            let name = compound[start..i]
            if (name == "") { return false }
            if (Int64(kind) == 46) {
                var ok = false
                for (c in classes) { if (c == name) { ok = true } }
                if (!ok) { return false }
            } else if (Int64(kind) == 35) {
                if (id != name) { return false }
            } else {
                if (name == "hover") { if (!flags.hovered) { return false } }
                else if (name == "focus" || name == "focus-visible") { if (!flags.focused) { return false } }
                else if (name == "active") { if (!flags.pressed) { return false } }
                else if (name == "disabled") { if (!flags.disabled) { return false } }
                else { return false }
            }
        } else {
            i += 1
        }
    }
    true
}

func cssUnitValue(text: String): Float64 {
    var s = text.trimAscii()
    if (s.endsWith("px") || s.endsWith("vp")) { s = s[0..(s.size - 2)] }
    try {
        return Float64.parse(s)
    } catch (e: Exception) {
        return 0.0
    }
}

func cssColorValue(text: String): Color {
    try {
        return ColorCodec.parse(text.trimAscii())
    } catch (e: Exception) {
        return Color(0.0, 0.0, 0.0)
    }
}

func cssSplitTokens(text: String): Array<String> {
    text.split(' ', removeEmpty: true)
}

func applyCssDeclaration(mod: Modifier, rawProp: String, rawValue: String): Modifier {
    let propName = rawProp.trimAscii()
    let value = rawValue.trimAscii()
    if (value == "") { return mod }
    if (propName == "background" || propName == "background-color") {
        return mod.background(cssColorValue(value))
    }
    if (propName == "color") { return mod.foreground(cssColorValue(value)) }
    if (propName == "opacity") {
        return mod.opacity(cssUnitValue(value))
    }
    if (propName == "border") {
        let toks = cssSplitTokens(value)
        var width: Float64 = 1.0
        var col = Color(0.0, 0.0, 0.0)
        for (t in toks) {
            if (t.endsWith("px") || t.endsWith("vp")) { width = cssUnitValue(t) }
            else if (t != "solid" && t != "dashed" && t != "none") { col = cssColorValue(t) }
        }
        if (value == "none") { return mod }
        return mod.border(Vp(width), col)
    }
    if (propName == "border-color") { return mod.border(Vp(1.0), cssColorValue(value)) }
    if (propName == "border-width") { return mod }
    if (propName.startsWith("border-") && (propName.endsWith("-top") || propName.endsWith("-right") ||
        propName.endsWith("-bottom") || propName.endsWith("-left"))) {
        let toks = cssSplitTokens(value)
        var width: Float64 = 1.0
        var col = Color(0.0, 0.0, 0.0)
        for (t in toks) {
            if (t.endsWith("px") || t.endsWith("vp")) { width = cssUnitValue(t) }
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
        let ms = if (value.endsWith("ms")) { cssUnitValue(value[0..(value.size - 2)]) } else {
            cssUnitValue(value) * 1000.0
        }
        return mod.transition(durationMs: Int64(ms))
    }
    mod
}
