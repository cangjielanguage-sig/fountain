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
package fountain::f_font.ttf

import std.collection.{ArrayList, HashMap}

/** GPOS 成对定位调整（字体设计单位；x 向右、y 向上为正）。 */
public class GposAdjustment {
    public let xPlacement: Float64
    public let yPlacement: Float64
    public let xAdvance: Float64
    public let yAdvance: Float64
    public let xPlacement2: Float64
    public let yPlacement2: Float64
    public let xAdvance2: Float64
    public let yAdvance2: Float64

    public init(xPlacement!: Float64 = 0.0, yPlacement!: Float64 = 0.0, xAdvance!: Float64 = 0.0,
        yAdvance!: Float64 = 0.0, xPlacement2!: Float64 = 0.0, yPlacement2!: Float64 = 0.0,
        xAdvance2!: Float64 = 0.0, yAdvance2!: Float64 = 0.0) {
        this.xPlacement = xPlacement
        this.yPlacement = yPlacement
        this.xAdvance = xAdvance
        this.yAdvance = yAdvance
        this.xPlacement2 = xPlacement2
        this.yPlacement2 = yPlacement2
        this.xAdvance2 = xAdvance2
        this.yAdvance2 = yAdvance2
    }

    func isNonZero(): Bool {
        this.xPlacement != 0.0 || this.yPlacement != 0.0 || this.xAdvance != 0.0 || this.yAdvance != 0.0 ||
            this.xPlacement2 != 0.0 || this.yPlacement2 != 0.0 || this.xAdvance2 != 0.0 || this.yAdvance2 != 0.0
    }
}

func gposNonZero(adj: GposAdjustment): Bool {
    adj.isNonZero()
}

class GsubSingleSub {
    let from: Int64
    let to: Int64

    init(from: Int64, to: Int64) {
        this.from = from
        this.to = to
    }
}

class GsubLigRule {
    let first: Int64
    let comps: Array<Int64>
    let lig: Int64

    init(first: Int64, comps: Array<Int64>, lig: Int64) {
        this.first = first
        this.comps = comps
        this.lig = lig
    }
}

class GsubLookupData {
    let singles: Array<GsubSingleSub>
    let ligs: Array<GsubLigRule>
    let maxComponents: Int64

    init(singles: Array<GsubSingleSub>, ligs: Array<GsubLigRule>, maxComponents: Int64) {
        this.singles = singles
        this.ligs = ligs
        this.maxComponents = maxComponents
    }
}

/** 已按脚本/语言系统/书写模式筛选并展开的 GSUB 替换表。 */
public class ResolvedGsub {
    let singles: HashMap<Int64, Int64>
    let ligatures: HashMap<String, Int64>
    public let maxComponents: Int64

    init(singles: HashMap<Int64, Int64>, ligatures: HashMap<String, Int64>, maxComponents: Int64) {
        this.singles = singles
        this.ligatures = ligatures
        this.maxComponents = maxComponents
    }

    public func singleSub(glyphId: Int64): Int64 {
        match (this.singles.get(glyphId)) {
            case Some(v) => v
            case None => glyphId
        }
    }

    public func ligature(first: Int64, comps: Array<Int64>): Option<Int64> {
        if (comps.size == 0 || comps.size > this.maxComponents) { return None }
        this.ligatures.get(gsubLigKey(first, comps))
    }
}

class LayoutFeatureData {
    let tag: String
    let lookups: Array<Int64>

    init(tag: String, lookups: Array<Int64>) {
        this.tag = tag
        this.lookups = lookups
    }
}

class LayoutScriptData {
    let defaultFeatures: Array<Int64>
    let langs: HashMap<String, Array<Int64>>
    let langOrder: Array<String>

    init(defaultFeatures: Array<Int64>, langs: HashMap<String, Array<Int64>>, langOrder: Array<String>) {
        this.defaultFeatures = defaultFeatures
        this.langs = langs
        this.langOrder = langOrder
    }
}

class LayoutTables {
    let hasFeatureList: Bool
    let features: Array<LayoutFeatureData>
    let scripts: HashMap<String, LayoutScriptData>
    let scriptOrder: Array<String>

    init(hasFeatureList: Bool, features: Array<LayoutFeatureData>, scripts: HashMap<String, LayoutScriptData>,
        scriptOrder: Array<String>) {
        this.hasFeatureList = hasFeatureList
        this.features = features
        this.scripts = scripts
        this.scriptOrder = scriptOrder
    }

    static func empty(): LayoutTables {
        LayoutTables(false, Array<LayoutFeatureData>(), HashMap<String, LayoutScriptData>(), Array<String>())
    }
}

class FeatureSelection {
    let useAllLookups: Bool
    let featureIndices: Array<Int64>

    init(useAllLookups: Bool, featureIndices: Array<Int64>) {
        this.useAllLookups = useAllLookups
        this.featureIndices = featureIndices
    }
}

class GsubProgram {
    let layout: LayoutTables
    let lookups: Array<GsubLookupData>

    init(layout: LayoutTables, lookups: Array<GsubLookupData>) {
        this.layout = layout
        this.lookups = lookups
    }

    static func empty(): GsubProgram {
        GsubProgram(LayoutTables.empty(), Array<GsubLookupData>())
    }
}

class GposSubtableData {
    let format: Int64
    let coverage: HashMap<Int64, Bool>
    let directPairs: HashMap<Int64, GposAdjustment>
    let classDef1: HashMap<Int64, Int64>
    let classDef2: HashMap<Int64, Int64>
    let class1Count: Int64
    let class2Count: Int64
    let matrix: Array<GposAdjustment>

    init(format: Int64, coverage: HashMap<Int64, Bool>, directPairs: HashMap<Int64, GposAdjustment>,
        classDef1: HashMap<Int64, Int64>, classDef2: HashMap<Int64, Int64>, class1Count: Int64, class2Count: Int64,
        matrix: Array<GposAdjustment>) {
        this.format = format
        this.coverage = coverage
        this.directPairs = directPairs
        this.classDef1 = classDef1
        this.classDef2 = classDef2
        this.class1Count = class1Count
        this.class2Count = class2Count
        this.matrix = matrix
    }
}

class GposLookupData {
    let subtables: Array<GposSubtableData>

    init(subtables: Array<GposSubtableData>) {
        this.subtables = subtables
    }
}

class GposProgram {
    let layout: LayoutTables
    let lookups: Array<GposLookupData>

    init(layout: LayoutTables, lookups: Array<GposLookupData>) {
        this.layout = layout
        this.lookups = lookups
    }

    static func empty(): GposProgram {
        GposProgram(LayoutTables.empty(), Array<GposLookupData>())
    }

    func selectLookups(script: String, langSys: String): Array<Int64> {
        let sel = selectLayoutFeatures(this.layout, script, langSys)
        if (sel.useAllLookups) {
            return Array<Int64>(this.lookups.size, { i => i })
        }
        let enabled = ArrayList<Int64>()
        for (fi in sel.featureIndices) {
            if (fi < 0 || fi >= this.layout.features.size) { continue }
            let f = this.layout.features[fi]
            if (f.tag != "kern" && f.tag != "vkrn") { continue }
            for (li in f.lookups) {
                if (li >= 0 && li < this.lookups.size && !containsLayoutLookup(enabled, li)) { enabled.add(li) }
            }
        }
        enabled.toArray()
    }
}

func containsLayoutLookup(list: ArrayList<Int64>, v: Int64): Bool {
    for (x in list) {
        if (x == v) { return true }
    }
    false
}

func containsLayoutTag(tags: Array<String>, tag: String): Bool {
    for (t in tags) {
        if (t == tag) { return true }
    }
    false
}

func gsubLigKey(first: Int64, comps: Array<Int64>): String {
    let sb = StringBuilder()
    sb.append("${first}")
    for (c in comps) {
        sb.append(":")
        sb.append("${c}")
    }
    sb.toString()
}

func selectLayoutFeatures(t: LayoutTables, script: String, langSys: String): FeatureSelection {
    if (!t.hasFeatureList) {
        return FeatureSelection(true, Array<Int64>())
    }
    if (t.scripts.size == 0) {
        return FeatureSelection(false, Array<Int64>(t.features.size, { i => i }))
    }
    var sname = ""
    if (script != "" && t.scripts.get(script).isSome()) {
        sname = script
    } else if (t.scripts.get("DFLT").isSome()) {
        sname = "DFLT"
    } else if (t.scripts.get("latn").isSome()) {
        sname = "latn"
    } else if (t.scriptOrder.size > 0) {
        sname = t.scriptOrder[0]
    }
    if (sname == "") {
        return FeatureSelection(false, Array<Int64>(t.features.size, { i => i }))
    }
    let sd = t.scripts.get(sname).getOrThrow()
    if (langSys != "") {
        match (sd.langs.get(langSys)) {
            case Some(f) => return FeatureSelection(false, f)
            case None => ()
        }
    }
    if (sd.defaultFeatures.size > 0) {
        return FeatureSelection(false, sd.defaultFeatures)
    }
    if (sd.langs.size > 0) {
        return FeatureSelection(false, Array<Int64>(t.features.size, { i => i }))
    }
    FeatureSelection(false, Array<Int64>())
}

func parseLayoutTables(r: FontReader): LayoutTables {
    if (r.length < 10) { return LayoutTables.empty() }
    let scriptListOff = r.u16(4)
    let featureListOff = r.u16(6)
    let features = ArrayList<LayoutFeatureData>()
    var hasFeatureList = false
    if (featureListOff > 0 && featureListOff + 2 <= r.length) {
        let fc = r.u16(featureListOff)
        if (fc > 0 && fc < 1024) {
            hasFeatureList = true
            for (fi in 0..fc) {
                let rec = featureListOff + 2 + fi * 6
                if (rec + 6 > r.length) { break }
                let tag = String.fromUtf8(r.copyBytes(rec, 4))
                let featOff = featureListOff + r.u16(rec + 4)
                let lookups = ArrayList<Int64>()
                if (featOff >= 0 && featOff + 4 <= r.length) {
                    let lc = r.u16(featOff + 2)
                    for (k in 0..lc) {
                        let pos = featOff + 4 + k * 2
                        if (pos + 2 > r.length) { break }
                        lookups.add(r.u16(pos))
                    }
                }
                features.add(LayoutFeatureData(tag, lookups.toArray()))
            }
        }
    }
    let scripts = HashMap<String, LayoutScriptData>()
    let order = ArrayList<String>()
    if (scriptListOff > 0 && scriptListOff + 2 <= r.length) {
        let sc = r.u16(scriptListOff)
        if (sc > 0 && sc < 4096) {
            for (si in 0..sc) {
                let rec = scriptListOff + 2 + si * 6
                if (rec + 6 > r.length) { break }
                let tag = String.fromUtf8(r.copyBytes(rec, 4))
                let sBase = scriptListOff + r.u16(rec + 4)
                if (sBase < 0 || sBase + 4 > r.length) { continue }
                let defOff = r.u16(sBase)
                let langCount = r.u16(sBase + 2)
                var defaultFeatures = Array<Int64>()
                if (defOff > 0) { defaultFeatures = parseLangSysFeatures(r, sBase + defOff) }
                let langs = HashMap<String, Array<Int64>>()
                let langOrder = ArrayList<String>()
                if (langCount >= 0 && langCount < 1024) {
                    for (li in 0..langCount) {
                        let lrec = sBase + 4 + li * 6
                        if (lrec + 6 > r.length) { break }
                        let ltag = String.fromUtf8(r.copyBytes(lrec, 4))
                        let lBase = sBase + r.u16(lrec + 4)
                        langs.add(ltag, parseLangSysFeatures(r, lBase))
                        langOrder.add(ltag)
                    }
                }
                if (scripts.get(tag).isNone()) {
                    scripts.add(tag, LayoutScriptData(defaultFeatures, langs, langOrder.toArray()))
                    order.add(tag)
                }
            }
        }
    }
    LayoutTables(hasFeatureList, features.toArray(), scripts, order.toArray())
}

func parseLangSysFeatures(r: FontReader, base: Int64): Array<Int64> {
    let out = ArrayList<Int64>()
    if (base < 0 || base + 6 > r.length) { return out.toArray() }
    let n = r.u16(base + 4)
    if (n >= 0 && n < 4096) {
        for (k in 0..n) {
            let pos = base + 6 + k * 2
            if (pos + 2 > r.length) { break }
            out.add(r.u16(pos))
        }
    }
    out.toArray()
}

func coverageGlyphList(r: FontReader, covOff: Int64): Array<Int64> {
    let out = ArrayList<Int64>()
    if (covOff < 0 || covOff + 4 > r.length) { return out.toArray() }
    let fmt = r.u16(covOff)
    if (fmt == 1) {
        let count = r.u16(covOff + 2)
        if (count >= 0 && count < 65536 && covOff + 4 + count * 2 <= r.length) {
            for (i in 0..count) { out.add(r.u16(covOff + 4 + i * 2)) }
        }
    } else if (fmt == 2) {
        let count = r.u16(covOff + 2)
        if (count >= 0 && count < 65536 && covOff + 4 + count * 6 <= r.length) {
            for (i in 0..count) {
                let b = covOff + 4 + i * 6
                let st = r.u16(b)
                let en = r.u16(b + 2)
                if (en >= st && en - st < 65536) {
                    for (g in st..(en + 1)) { out.add(g) }
                }
            }
        }
    }
    out.toArray()
}

func parseGsubProgram(gsub: FontReader, limits: FontLimits): GsubProgram {
    if (gsub.length < 10) { return GsubProgram.empty() }
    let layout = parseLayoutTables(gsub)
    let lookupListOff = gsub.u16(8)
    let out = ArrayList<GsubLookupData>()
    if (lookupListOff <= 0 || lookupListOff + 2 > gsub.length) {
        return GsubProgram(layout, out.toArray())
    }
    let lookupCount = gsub.u16(lookupListOff)
    if (lookupCount < 0 || lookupCount > 4096) {
        return GsubProgram(layout, out.toArray())
    }
    for (li in 0..lookupCount) {
        let lo = lookupListOff + 2 + li * 2
        let singles = ArrayList<GsubSingleSub>()
        let ligs = ArrayList<GsubLigRule>()
        var maxComp: Int64 = 0
        if (lo + 2 <= gsub.length) {
            let lookupOff = lookupListOff + gsub.u16(lo)
            if (lookupOff >= 0 && lookupOff + 6 <= gsub.length) {
                let lookupType = gsub.u16(lookupOff)
                let subCount = gsub.u16(lookupOff + 4)
                if ((lookupType == 1 || lookupType == 4) && subCount >= 0 && subCount < 1024) {
                    for (si in 0..subCount) {
                        let so = lookupOff + 6 + si * 2
                        if (so + 2 > gsub.length) { break }
                        let subOff = lookupOff + gsub.u16(so)
                        if (subOff < 0 || subOff + 6 > gsub.length) { continue }
                        let fmt = gsub.u16(subOff)
                        if (lookupType == 1 && fmt == 1) {
                            let covOff = subOff + gsub.u16(subOff + 2)
                            let deltaGlyph = gsub.i16(subOff + 4)
                            for (g in coverageGlyphList(gsub, covOff)) {
                                singles.add(GsubSingleSub(g, (g + deltaGlyph) & 0xFFFF))
                            }
                        } else if (lookupType == 1 && fmt == 2) {
                            let covOff = subOff + gsub.u16(subOff + 2)
                            let cov = coverageGlyphList(gsub, covOff)
                            let n = gsub.u16(subOff + 4)
                            var lim = cov.size
                            if (n < lim) { lim = n }
                            if (lim < 0) { lim = 0 }
                            for (i in 0..lim) {
                                let pos = subOff + 6 + i * 2
                                if (pos + 2 > gsub.length) { break }
                                singles.add(GsubSingleSub(cov[i], gsub.u16(pos)))
                            }
                        } else if (lookupType == 4 && fmt == 1) {
                            let covOff = subOff + gsub.u16(subOff + 2)
                            let cov = coverageGlyphList(gsub, covOff)
                            let ligSetCount = gsub.u16(subOff + 4)
                            if (ligSetCount < 0 || ligSetCount > 65535 || subOff + 6 + ligSetCount * 2 > gsub.length) {
                                continue
                            }
                            for (ci in 0..ligSetCount) {
                                if (ci >= cov.size) { break }
                                let firstGlyph = cov[ci]
                                let setOff = subOff + gsub.u16(subOff + 6 + ci * 2)
                                if (setOff < 0 || setOff + 2 > gsub.length) { continue }
                                let ligCount = gsub.u16(setOff)
                                if (ligCount < 0 || ligCount > 65535 || setOff + 2 + ligCount * 2 > gsub.length) {
                                    continue
                                }
                                for (lj in 0..ligCount) {
                                    let ligOff = setOff + gsub.u16(setOff + 2 + lj * 2)
                                    if (ligOff < 0 || ligOff + 4 > gsub.length) { continue }
                                    let ligGlyph = gsub.u16(ligOff)
                                    let compCount = gsub.u16(ligOff + 2)
                                    if (compCount < 2 || compCount > 16 ||
                                        ligOff + 4 + (compCount - 1) * 2 > gsub.length) {
                                        continue
                                    }
                                    let comps = Array<Int64>(compCount - 1, { k => gsub.u16(ligOff + 4 + k * 2) })
                                    ligs.add(GsubLigRule(firstGlyph, comps, ligGlyph))
                                    if (compCount - 1 > maxComp) { maxComp = compCount - 1 }
                                }
                            }
                        }
                    }
                }
            }
        }
        out.add(GsubLookupData(singles.toArray(), ligs.toArray(), maxComp))
    }
    GsubProgram(layout, out.toArray())
}

func gsubCacheKey(script: String, langSys: String, vertical: Bool): String {
    "${script}|${langSys}|${if (vertical) { 1 } else { 0 }}"
}

func gsubEnabledTags(vertical: Bool): Array<String> {
    if (vertical) {
        ["liga", "rlig", "calt", "dlig", "ccmp", "clig", "vert", "vrt2"]
    } else {
        ["liga", "rlig", "calt", "dlig", "ccmp", "clig"]
    }
}

func resolveGsub(program: GsubProgram, script: String, langSys: String, vertical: Bool): ResolvedGsub {
    let sel = selectLayoutFeatures(program.layout, script, langSys)
    let lookupIds = ArrayList<Int64>()
    if (sel.useAllLookups) {
        for (i in 0..program.lookups.size) { lookupIds.add(i) }
    } else {
        let tags = gsubEnabledTags(vertical)
        for (fi in sel.featureIndices) {
            if (fi < 0 || fi >= program.layout.features.size) { continue }
            let f = program.layout.features[fi]
            if (!containsLayoutTag(tags, f.tag)) { continue }
            for (li in f.lookups) {
                if (li >= 0 && li < program.lookups.size && !containsLayoutLookup(lookupIds, li)) {
                    lookupIds.add(li)
                }
            }
        }
    }
    let singles = HashMap<Int64, Int64>()
    let ligatures = HashMap<String, Int64>()
    var maxComp: Int64 = 0
    for (li in lookupIds) {
        let lk = program.lookups[li]
        for (s in lk.singles) {
            if (singles.get(s.from).isNone()) { singles.add(s.from, s.to) }
        }
        for (l in lk.ligs) {
            let key = gsubLigKey(l.first, l.comps)
            if (ligatures.get(key).isNone()) { ligatures.add(key, l.lig) }
            if (l.comps.size > maxComp) { maxComp = l.comps.size }
        }
    }
    ResolvedGsub(singles, ligatures, maxComp)
}

func precomputeGsubCache(program: GsubProgram): HashMap<String, ResolvedGsub> {
    let cache = HashMap<String, ResolvedGsub>()
    let scriptList = ArrayList<String>()
    let langList = ArrayList<String>()
    scriptList.add("")
    langList.add("")
    for (s in program.layout.scriptOrder) {
        scriptList.add(s)
        langList.add("")
        match (program.layout.scripts.get(s)) {
            case Some(sd) =>
                for (l in sd.langOrder) {
                    scriptList.add(s)
                    langList.add(l)
                    scriptList.add("")
                    langList.add(l)
                }
            case None => ()
        }
    }
    for (i in 0..scriptList.size) {
        for (v in [false, true]) {
            let key = gsubCacheKey(scriptList[i], langList[i], v)
            if (cache.get(key).isNone()) {
                cache.add(key, resolveGsub(program, scriptList[i], langList[i], v))
            }
        }
    }
    cache
}

func gposCacheKey(script: String, langSys: String): String {
    "${script}|${langSys}"
}

func precomputeGposLookupCache(program: GposProgram): HashMap<String, Array<Int64>> {
    let cache = HashMap<String, Array<Int64>>()
    let scriptList = ArrayList<String>()
    let langList = ArrayList<String>()
    scriptList.add("")
    langList.add("")
    for (s in program.layout.scriptOrder) {
        scriptList.add(s)
        langList.add("")
        match (program.layout.scripts.get(s)) {
            case Some(sd) =>
                for (l in sd.langOrder) {
                    scriptList.add(s)
                    langList.add(l)
                    scriptList.add("")
                    langList.add(l)
                }
            case None => ()
        }
    }
    for (i in 0..scriptList.size) {
        let key = gposCacheKey(scriptList[i], langList[i])
        if (cache.get(key).isNone()) {
            cache.add(key, program.selectLookups(scriptList[i], langList[i]))
        }
    }
    cache
}

func gposValueRecordSize(vf: Int64): Int64 {
    var n: Int64 = 0
    for (b in 0..8) {
        if (((vf >> b) & 1) != 0) { n += 2 }
    }
    n
}

func readGposValueRecord(r: FontReader, off: Int64, vf: Int64): Array<Float64> {
    let out: Array<Float64> = [0.0, 0.0, 0.0, 0.0]
    if (off < 0 || off + gposValueRecordSize(vf) > r.length) { return out }
    var p = off
    if ((vf & 0x0001) != 0) { out[0] = Float64(r.i16(p)); p += 2 }
    if ((vf & 0x0002) != 0) { out[1] = Float64(r.i16(p)); p += 2 }
    if ((vf & 0x0004) != 0) { out[2] = Float64(r.i16(p)); p += 2 }
    if ((vf & 0x0008) != 0) { out[3] = Float64(r.i16(p)); p += 2 }
    out
}

func parseClassDef(r: FontReader, off: Int64): HashMap<Int64, Int64> {
    let out = HashMap<Int64, Int64>()
    if (off < 0 || off + 4 > r.length) { return out }
    let fmt = r.u16(off)
    if (fmt == 1 && off + 6 <= r.length) {
        let start = r.u16(off + 2)
        let cnt = r.u16(off + 4)
        for (i in 0..cnt) {
            let pos = off + 6 + i * 2
            if (pos + 2 > r.length) { break }
            out.add(start + i, r.u16(pos))
        }
    } else if (fmt == 2) {
        let cnt = r.u16(off + 2)
        for (i in 0..cnt) {
            let b = off + 4 + i * 6
            if (b + 6 > r.length) { break }
            let st = r.u16(b)
            let en = r.u16(b + 2)
            let cl = r.u16(b + 4)
            if (en >= st && en - st < 65536) {
                for (g in st..(en + 1)) { out.add(g, cl) }
            }
        }
    }
    out
}

func parseGposSubtable(r: FontReader, subOff: Int64, lookupType: Int64): Option<GposSubtableData> {
    if (subOff < 0 || subOff + 6 > r.length) { return None }
    var base = subOff
    var ltype = lookupType
    if (ltype == 9) {
        if (r.u16(subOff) != 1) { return None }
        ltype = r.u16(subOff + 2)
        let extOff = r.u32(subOff + 4)
        base = subOff + extOff
        if (base < 0 || base + 6 > r.length) { return None }
    }
    if (ltype != 2 || base + 8 > r.length) { return None }
    let fmt = r.u16(base)
    let vf1 = r.u16(base + 4)
    let vf2 = r.u16(base + 6)
    let size1 = gposValueRecordSize(vf1)
    let size2 = gposValueRecordSize(vf2)
    if (fmt == 1) {
        if (base + 10 > r.length) { return None }
        let covOff = base + r.u16(base + 2)
        let covList = coverageGlyphList(r, covOff)
        let covMap = HashMap<Int64, Bool>()
        for (g in covList) { covMap.add(g, true) }
        let pairSetCount = r.u16(base + 8)
        let pairs = HashMap<Int64, GposAdjustment>()
        let recSize = 2 + size1 + size2
        for (ci in 0..pairSetCount) {
            if (ci >= covList.size) { break }
            let poff = base + 10 + ci * 2
            if (poff + 2 > r.length) { break }
            let pso = base + r.u16(poff)
            if (pso < 0 || pso + 2 > r.length) { continue }
            let pvc = r.u16(pso)
            for (k in 0..pvc) {
                let rec = pso + 2 + k * recSize
                if (rec + recSize > r.length) { break }
                let second = r.u16(rec)
                let v1 = readGposValueRecord(r, rec + 2, vf1)
                let v2 = readGposValueRecord(r, rec + 2 + size1, vf2)
                let key = covList[ci] * 65536 + second
                if (pairs.get(key).isNone()) {
                    pairs.add(key, GposAdjustment(xPlacement: v1[0], yPlacement: v1[1], xAdvance: v1[2],
                        yAdvance: v1[3], xPlacement2: v2[0], yPlacement2: v2[1], xAdvance2: v2[2],
                        yAdvance2: v2[3]))
                }
            }
        }
        Some(GposSubtableData(1, covMap, pairs, HashMap<Int64, Int64>(), HashMap<Int64, Int64>(), 0, 0,
            Array<GposAdjustment>()))
    } else if (fmt == 2) {
        if (base + 16 > r.length) { return None }
        let covOff = base + r.u16(base + 2)
        let covList = coverageGlyphList(r, covOff)
        let covMap = HashMap<Int64, Bool>()
        for (g in covList) { covMap.add(g, true) }
        let cd1 = parseClassDef(r, base + r.u16(base + 8))
        let cd2 = parseClassDef(r, base + r.u16(base + 10))
        let c1 = r.u16(base + 12)
        let c2 = r.u16(base + 14)
        let total = c1 * c2
        let recSize = size1 + size2
        let matrix = ArrayList<GposAdjustment>()
        if (recSize > 0 && total > 0 && total <= 1048576 && base + 16 + total * recSize <= r.length) {
            for (i in 0..c1) {
                for (j in 0..c2) {
                    let rec = base + 16 + (i * c2 + j) * recSize
                    let v1 = readGposValueRecord(r, rec, vf1)
                    let v2 = readGposValueRecord(r, rec + size1, vf2)
                    matrix.add(GposAdjustment(xPlacement: v1[0], yPlacement: v1[1], xAdvance: v1[2],
                        yAdvance: v1[3], xPlacement2: v2[0], yPlacement2: v2[1], xAdvance2: v2[2],
                        yAdvance2: v2[3]))
                }
            }
        }
        Some(GposSubtableData(2, covMap, HashMap<Int64, GposAdjustment>(), cd1, cd2, c1, c2, matrix.toArray()))
    } else {
        None
    }
}

func parseGposProgram(gpos: FontReader, limits: FontLimits): GposProgram {
    if (gpos.length < 10) { return GposProgram.empty() }
    let layout = parseLayoutTables(gpos)
    let lookupListOff = gpos.u16(8)
    let out = ArrayList<GposLookupData>()
    if (lookupListOff <= 0 || lookupListOff + 2 > gpos.length) {
        return GposProgram(layout, out.toArray())
    }
    let lookupCount = gpos.u16(lookupListOff)
    if (lookupCount < 0 || lookupCount > 4096) {
        return GposProgram(layout, out.toArray())
    }
    for (li in 0..lookupCount) {
        let lo = lookupListOff + 2 + li * 2
        let subtables = ArrayList<GposSubtableData>()
        if (lo + 2 <= gpos.length) {
            let lookupOff = lookupListOff + gpos.u16(lo)
            if (lookupOff >= 0 && lookupOff + 6 <= gpos.length) {
                let lookupType = gpos.u16(lookupOff)
                let subCount = gpos.u16(lookupOff + 4)
                if ((lookupType == 2 || lookupType == 9) && subCount >= 0 && subCount < 1024) {
                    for (si in 0..subCount) {
                        let so = lookupOff + 6 + si * 2
                        if (so + 2 > gpos.length) { break }
                        let subOff = lookupOff + gpos.u16(so)
                        match (parseGposSubtable(gpos, subOff, lookupType)) {
                            case Some(st) => subtables.add(st)
                            case None => ()
                        }
                    }
                }
            }
        }
        out.add(GposLookupData(subtables.toArray()))
    }
    GposProgram(layout, out.toArray())
}
