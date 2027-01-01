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
package fountain::f_font.layout

import std.collection.ArrayList
import fountain::f_font.shape.*

let btL: Int64 = 1
let btR: Int64 = 2
let btAL: Int64 = 3
let btEN: Int64 = 4
let btES: Int64 = 5
let btET: Int64 = 6
let btAN: Int64 = 7
let btCS: Int64 = 8
let btNSM: Int64 = 9
let btBN: Int64 = 10
let btB: Int64 = 11
let btS: Int64 = 12
let btWS: Int64 = 13
let btON: Int64 = 14
let btLRE: Int64 = 15
let btRLE: Int64 = 16
let btLRO: Int64 = 17
let btRLO: Int64 = 18
let btPDF: Int64 = 19
let btLRI: Int64 = 20
let btRLI: Int64 = 21
let btFSI: Int64 = 22
let btPDI: Int64 = 23

/** UAX#9 简化字符类型分类（覆盖测试与常用拉丁/希伯来/阿拉伯/数字/标点/括号/显式格式符）。 */
func bidiClass(cp: Int64): Int64 {
    if (cp >= 0x202A && cp <= 0x202E) {
        if (cp == 0x202A) { return btLRE }
        if (cp == 0x202B) { return btRLE }
        if (cp == 0x202C) { return btPDF }
        if (cp == 0x202D) { return btLRO }
        return btRLO
    }
    if (cp >= 0x2066 && cp <= 0x2069) {
        if (cp == 0x2066) { return btLRI }
        if (cp == 0x2067) { return btRLI }
        if (cp == 0x2068) { return btFSI }
        return btPDI
    }
    if (cp == 0 || (cp >= 1 && cp <= 8) || (cp >= 0x0E && cp <= 0x1B) || (cp >= 0x7F && cp <= 0x84) ||
        (cp >= 0x86 && cp <= 0x9F) || cp == 0xAD || cp == 0x200B || cp == 0x2060 || cp == 0xFEFF) {
        return btBN
    }
    if (cp == 0x0A || cp == 0x0D || (cp >= 0x1C && cp <= 0x1E) || cp == 0x85 || cp == 0x2029) { return btB }
    if (cp == 0x09 || cp == 0x0B || cp == 0x1F) { return btS }
    if (cp == 0x0C || cp == 0x20 || cp == 0x1680 || (cp >= 0x2000 && cp <= 0x200A) || cp == 0x2028 ||
        cp == 0x205F || cp == 0x3000) {
        return btWS
    }
    if ((cp >= 0x0300 && cp <= 0x036F) || (cp >= 0x0483 && cp <= 0x0489) || (cp >= 0x0591 && cp <= 0x05BD) ||
        cp == 0x05BF || (cp >= 0x05C1 && cp <= 0x05C2) || (cp >= 0x05C4 && cp <= 0x05C5) || cp == 0x05C7 ||
        (cp >= 0x0610 && cp <= 0x061A) || (cp >= 0x064B && cp <= 0x065F) || cp == 0x0670 ||
        (cp >= 0x06D6 && cp <= 0x06DC) || (cp >= 0x06DF && cp <= 0x06E4) || (cp >= 0x06E7 && cp <= 0x06E8) ||
        (cp >= 0x06EA && cp <= 0x06ED) || (cp >= 0x20D0 && cp <= 0x20FF) || (cp >= 0xFE00 && cp <= 0xFE0F)) {
        return btNSM
    }
    if (cp >= 0x30 && cp <= 0x39) { return btEN }
    if ((cp >= 0x0660 && cp <= 0x0669) || cp == 0x066B || cp == 0x066C || cp == 0x06DD ||
        (cp >= 0x0600 && cp <= 0x0605)) {
        return btAN
    }
    if (cp >= 0x06F0 && cp <= 0x06F9) { return btEN }
    if (cp >= 0xFF10 && cp <= 0xFF19) { return btEN }
    if (cp == 0x2B || cp == 0x2D) { return btES }
    if (cp == 0x23 || cp == 0x24 || cp == 0x25 || cp == 0x066A || (cp >= 0xA2 && cp <= 0xA5) ||
        (cp >= 0x20A0 && cp <= 0x20CF)) {
        return btET
    }
    if (cp == 0x2C || cp == 0x2E || cp == 0x3A || cp == 0xA0 || cp == 0x060C || cp == 0x202F || cp == 0x2044 ||
        cp == 0xFE50) {
        return btCS
    }
    if ((cp >= 0x590 && cp <= 0x5FF) || (cp >= 0xFB1D && cp <= 0xFB4F) || (cp >= 0x10800 && cp <= 0x10FFF) ||
        (cp >= 0x1E800 && cp <= 0x1EFFF)) {
        return btR
    }
    if ((cp >= 0x600 && cp <= 0x6FF) || (cp >= 0x700 && cp <= 0x74F) || (cp >= 0x750 && cp <= 0x77F) ||
        (cp >= 0xFB50 && cp <= 0xFDFF) || (cp >= 0xFE70 && cp <= 0xFEFF)) {
        return btAL
    }
    if ((cp >= 0x41 && cp <= 0x5A) || (cp >= 0x61 && cp <= 0x7A) || (cp >= 0xC0 && cp <= 0x24F) ||
        (cp >= 0x370 && cp <= 0x58F) || (cp >= 0x900 && cp <= 0x1FFF) || (cp >= 0x2C00 && cp <= 0xD7FF) ||
        (cp >= 0xF900 && cp <= 0xFAFF) || (cp >= 0x20000 && cp <= 0x323AF)) {
        return btL
    }
    btON
}

func bracketPairClose(cp: Int64): Int64 {
    match (cp) {
        case 0x28 => 0x29
        case 0x5B => 0x5D
        case 0x7B => 0x7D
        case 0x2045 => 0x2046
        case 0x2329 => 0x232A
        case 0x3008 => 0x3009
        case 0x300A => 0x300B
        case 0x300C => 0x300D
        case 0x300E => 0x300F
        case 0x3010 => 0x3011
        case 0x3014 => 0x3015
        case 0x3016 => 0x3017
        case 0x3018 => 0x3019
        case 0x301A => 0x301B
        case 0xFF08 => 0xFF09
        case 0xFF3B => 0xFF3D
        case 0xFF5B => 0xFF5D
        case 0xFF5F => 0xFF60
        case 0xFF62 => 0xFF63
        case _ => -1
    }
}

func bracketOpenFor(cp: Int64): Int64 {
    match (cp) {
        case 0x29 => 0x28
        case 0x5D => 0x5B
        case 0x7D => 0x7B
        case 0x2046 => 0x2045
        case 0x232A => 0x2329
        case 0x3009 => 0x3008
        case 0x300B => 0x300A
        case 0x300D => 0x300C
        case 0x300F => 0x300E
        case 0x3011 => 0x3010
        case 0x3015 => 0x3014
        case 0x3017 => 0x3016
        case 0x3019 => 0x3018
        case 0x301B => 0x301A
        case 0xFF09 => 0xFF08
        case 0xFF3D => 0xFF3B
        case 0xFF5D => 0xFF5B
        case 0xFF60 => 0xFF5F
        case 0xFF63 => 0xFF62
        case _ => -1
    }
}

func isNeutralBidiType(t: Int64): Bool {
    t == btWS || t == btON || t == btB || t == btS || t == btNSM
}

func bidiStrongOf(t: Int64): Int64 {
    if (t == btL) { return btL }
    if (t == btR || t == btEN || t == btAN) { return btR }
    0
}

func segmentBaseRtl(seg: TextSegment): Option<Bool> {
    for (r in seg.runes) {
        let t = bidiClass(Int64(UInt32(r)))
        if (t == btL) { return Some(false) }
        if (t == btR || t == btAL) { return Some(true) }
    }
    None
}

func fsiIsRtl(origTypes: Array<Int64>, idx: Int64, baseLevel: Int64): Bool {
    var depth: Int64 = 0
    var i = idx + 1
    while (i < origTypes.size) {
        let t = origTypes[i]
        if (t == btLRI || t == btRLI || t == btFSI) {
            depth += 1
        } else if (t == btPDI) {
            if (depth == 0) { break }
            depth -= 1
        } else if (depth == 0) {
            if (t == btL) { return false }
            if (t == btR || t == btAL) { return true }
        }
        i += 1
    }
    baseLevel % 2 != 0
}

func applyBracketPairs(glyphs: Array<ShapedGlyph>, wt: Array<Int64>, wl: Array<Int64>): Unit {
    let m = glyphs.size
    let stackIdx = ArrayList<Int64>()
    let stackClose = ArrayList<Int64>()
    let pairOpen = ArrayList<Int64>()
    let pairClose = ArrayList<Int64>()
    for (i in 0..m) {
        let cp = glyphs[i].codePoint
        let closeCp = bracketPairClose(cp)
        if (closeCp >= 0) {
            stackIdx.add(i)
            stackClose.add(closeCp)
            continue
        }
        let openCp = bracketOpenFor(cp)
        if (openCp >= 0) {
            var found: Int64 = -1
            var s = stackIdx.size - 1
            while (s >= 0) {
                if (stackClose[s] == cp && glyphs[stackIdx[s]].codePoint == openCp) {
                    found = s
                    break
                }
                s -= 1
            }
            if (found >= 0) {
                pairOpen.add(stackIdx[found])
                pairClose.add(i)
                while (stackIdx.size > found) {
                    stackIdx.remove(at: stackIdx.size - 1)
                    stackClose.remove(at: stackClose.size - 1)
                }
            }
        }
    }
    // 按开启位置升序排列
    var a = 1
    while (a < pairOpen.size) {
        let co = pairOpen[a]
        let cc = pairClose[a]
        var j = a - 1
        while (j >= 0 && pairOpen[j] > co) {
            pairOpen[j + 1] = pairOpen[j]
            pairClose[j + 1] = pairClose[j]
            j -= 1
        }
        pairOpen[j + 1] = co
        pairClose[j + 1] = cc
        a += 1
    }
    for (p in 0..pairOpen.size) {
        let o = pairOpen[p]
        let c = pairClose[p]
        let e = if (wl[o] % 2 == 0) { btL } else { btR }
        var hasE = false
        var hasO = false
        var k = o + 1
        while (k < c) {
            let s = bidiStrongOf(wt[k])
            if (s != 0) {
                if (s == e) { hasE = true } else { hasO = true }
            }
            k += 1
        }
        if (hasE) {
            wt[o] = e
            wt[c] = e
        } else if (hasO) {
            var ctx = e
            var j = o - 1
            var foundCtx = false
            while (j >= 0) {
                if (wl[j] != wl[o]) { break }
                let s = bidiStrongOf(wt[j])
                if (s != 0) {
                    ctx = s
                    foundCtx = true
                    break
                }
                j -= 1
            }
            if (!foundCtx) { ctx = e }
            wt[o] = ctx
            wt[c] = ctx
        }
    }
}

func bidiNeutralSide(wt: Array<Int64>, idx: Int64, bound: Int64, level: Int64): Int64 {
    if (idx < 0 || idx >= bound) {
        return if (level % 2 == 0) { btL } else { btR }
    }
    let s = bidiStrongOf(wt[idx])
    if (s != 0) { return s }
    if (level % 2 == 0) { btL } else { btR }
}

/** UAX#9 双向算法：显式嵌入/隔离、W1–W7 弱类型、N0 括号配对、N1–N2、I1–I2、L1 重置与 L2 反转。 */
func reorderBidi(glyphs: Array<ShapedGlyph>, baseRtl: Bool): Array<ShapedGlyph> {
    let n = glyphs.size
    if (n == 0) { return glyphs }
    let baseLevel: Int64 = if (baseRtl) { 1 } else { 0 }
    let origTypes = Array<Int64>(n, { i => bidiClass(glyphs[i].codePoint) })
    let levels = Array<Int64>(n, repeat: 0)
    let types = Array<Int64>(n, { i => origTypes[i] })
    let keep = Array<Bool>(n, repeat: false)
    let stackLevel = ArrayList<Int64>()
    let stackOverride = ArrayList<Int64>()
    let stackIsolate = ArrayList<Bool>()
    stackLevel.add(baseLevel)
    stackOverride.add(0)
    stackIsolate.add(false)
    var overflowIsolate: Int64 = 0
    var overflowEmbedding: Int64 = 0
    var validIsolate: Int64 = 0
    for (i in 0..n) {
        let t = origTypes[i]
        let top = stackLevel.size - 1
        let cur = stackLevel[top]
        let ov = stackOverride[top]
        if (t == btLRE || t == btRLE || t == btLRO || t == btRLO) {
            levels[i] = cur
            if (overflowIsolate > 0) {
                overflowEmbedding += 1
                continue
            }
            let nl = if (t == btRLE || t == btRLO) {
                if (cur % 2 == 0) { cur + 1 } else { cur + 2 }
            } else {
                if (cur % 2 == 0) { cur + 2 } else { cur + 1 }
            }
            if (nl <= 125) {
                stackLevel.add(nl)
                stackOverride.add(if (t == btLRO) { 1 } else if (t == btRLO) { 2 } else { 0 })
                stackIsolate.add(false)
            } else {
                overflowEmbedding += 1
            }
            continue
        }
        if (t == btRLI || t == btLRI || t == btFSI) {
            levels[i] = cur
            if (overflowIsolate > 0 || overflowEmbedding > 0) {
                overflowIsolate += 1
                continue
            }
            var rtl = (t == btRLI)
            if (t == btFSI) { rtl = fsiIsRtl(origTypes, i, baseLevel) }
            let nl = if (rtl) {
                if (cur % 2 == 0) { cur + 1 } else { cur + 2 }
            } else {
                if (cur % 2 == 0) { cur + 2 } else { cur + 1 }
            }
            if (nl <= 125) {
                stackLevel.add(nl)
                stackOverride.add(0)
                stackIsolate.add(true)
                validIsolate += 1
            } else {
                overflowIsolate += 1
            }
            continue
        }
        if (t == btPDI) {
            if (overflowIsolate > 0) {
                overflowIsolate -= 1
            } else if (validIsolate == 0) {
                // 无匹配隔离：忽略
            } else {
                overflowEmbedding = 0
                while (stackLevel.size > 1 && !stackIsolate[stackIsolate.size - 1]) {
                    stackLevel.remove(at: stackLevel.size - 1)
                    stackOverride.remove(at: stackOverride.size - 1)
                    stackIsolate.remove(at: stackIsolate.size - 1)
                }
                if (stackLevel.size > 1) {
                    stackLevel.remove(at: stackLevel.size - 1)
                    stackOverride.remove(at: stackOverride.size - 1)
                    stackIsolate.remove(at: stackIsolate.size - 1)
                }
                validIsolate -= 1
            }
            levels[i] = stackLevel[stackLevel.size - 1]
            continue
        }
        if (t == btPDF) {
            levels[i] = cur
            if (overflowIsolate > 0) {
                continue
            }
            if (overflowEmbedding > 0) {
                overflowEmbedding -= 1
            } else if (stackLevel.size > 1 && !stackIsolate[stackIsolate.size - 1]) {
                stackLevel.remove(at: stackLevel.size - 1)
                stackOverride.remove(at: stackOverride.size - 1)
                stackIsolate.remove(at: stackIsolate.size - 1)
            }
            continue
        }
        if (t == btBN) {
            levels[i] = cur
            continue
        }
        levels[i] = cur
        if (ov == 1) {
            types[i] = btL
        } else if (ov == 2) {
            types[i] = btR
        }
        keep[i] = true
    }
    let keptIdx = ArrayList<Int64>()
    for (i in 0..n) {
        if (keep[i]) { keptIdx.add(i) }
    }
    let m = keptIdx.size
    if (m == 0) { return Array<ShapedGlyph>() }
    let wGlyphs = Array<ShapedGlyph>(m, { k => glyphs[keptIdx[k]] })
    let wt = Array<Int64>(m, { k => types[keptIdx[k]] })
    let wl = Array<Int64>(m, { k => levels[keptIdx[k]] })
    let wtOrig = Array<Int64>(m, { k => origTypes[keptIdx[k]] })
    // W1
    for (k in 0..m) {
        if (wt[k] == btNSM) {
            if (k == 0) {
                wt[k] = if (wl[k] % 2 == 0) { btL } else { btR }
            } else {
                wt[k] = wt[k - 1]
            }
        }
    }
    // W2
    var lastStrong = if (baseLevel % 2 == 0) { btL } else { btR }
    for (k in 0..m) {
        if (wt[k] == btEN && lastStrong == btAL) { wt[k] = btAN }
        if (wt[k] == btR || wt[k] == btL || wt[k] == btAL) { lastStrong = wt[k] }
    }
    // W3
    for (k in 0..m) {
        if (wt[k] == btAL) { wt[k] = btR }
    }
    // W4
    for (k in 1..(m - 1)) {
        if (wt[k] == btES && wt[k - 1] == btEN && wt[k + 1] == btEN) {
            wt[k] = btEN
        } else if (wt[k] == btCS && wt[k - 1] == btEN && wt[k + 1] == btEN) {
            wt[k] = btEN
        } else if (wt[k] == btCS && wt[k - 1] == btAN && wt[k + 1] == btAN) {
            wt[k] = btAN
        }
    }
    // W5
    var k = 0
    while (k < m) {
        if (wt[k] == btET) {
            var j = k
            while (j < m && wt[j] == btET) { j += 1 }
            let prevEn = k > 0 && wt[k - 1] == btEN
            let nextEn = j < m && wt[j] == btEN
            if (prevEn || nextEn) {
                for (x in k..j) { wt[x] = btEN }
            }
            k = j
        } else {
            k += 1
        }
    }
    // W6
    for (x in 0..m) {
        if (wt[x] == btES || wt[x] == btET || wt[x] == btCS) { wt[x] = btON }
    }
    // W7
    lastStrong = if (baseLevel % 2 == 0) { btL } else { btR }
    for (x in 0..m) {
        if (wt[x] == btEN && lastStrong == btL) { wt[x] = btL }
        if (wt[x] == btL || wt[x] == btR) { lastStrong = wt[x] }
    }
    // N0
    applyBracketPairs(wGlyphs, wt, wl)
    // N1/N2
    k = 0
    while (k < m) {
        if (isNeutralBidiType(wt[k])) {
            var j = k
            while (j < m && isNeutralBidiType(wt[j])) { j += 1 }
            let lead = bidiNeutralSide(wt, k - 1, m, wl[k])
            let trail = bidiNeutralSide(wt, j, m, wl[j - 1])
            let dir = if (lead == trail) { lead } else { if (wl[k] % 2 == 0) { btL } else { btR } }
            for (x in k..j) { wt[x] = dir }
            k = j
        } else {
            k += 1
        }
    }
    // I1/I2
    for (x in 0..m) {
        var lv = wl[x]
        let t = wt[x]
        if (lv % 2 == 0) {
            if (t == btR) {
                lv += 1
            } else if (t == btEN || t == btAN) {
                lv += 2
            }
        } else {
            if (t == btL || t == btEN || t == btAN) { lv += 1 }
        }
        wl[x] = lv
    }
    // L1
    for (x in 0..m) {
        if (wtOrig[x] == btS || wtOrig[x] == btB) { wl[x] = baseLevel }
    }
    var tEnd = m - 1
    while (tEnd >= 0 && (wtOrig[tEnd] == btWS || wtOrig[tEnd] == btS || wtOrig[tEnd] == btB)) {
        wl[tEnd] = baseLevel
        tEnd -= 1
    }
    for (x in 0..(m - 1)) {
        if (wtOrig[x] == btWS && (wtOrig[x + 1] == btS || wtOrig[x + 1] == btB)) { wl[x] = baseLevel }
    }
    // L2
    var maxLv: Int64 = 0
    var minOdd: Int64 = 999
    for (lv in wl) {
        if (lv > maxLv) { maxLv = lv }
        if (lv % 2 == 1 && lv < minOdd) { minOdd = lv }
    }
    if (minOdd > maxLv) { minOdd = maxLv + 1 }
    let out = Array<ShapedGlyph>(m, { x => wGlyphs[x] })
    let lv = Array<Int64>(m, { x => wl[x] })
    var lev = maxLv
    while (lev >= minOdd) {
        var a = 0
        while (a < m) {
            if (lv[a] >= lev) {
                var b = a
                while (b < m && lv[b] >= lev) { b += 1 }
                var x = a
                var y = b - 1
                while (x < y) {
                    let tg = out[x]
                    out[x] = out[y]
                    out[y] = tg
                    let tl = lv[x]
                    lv[x] = lv[y]
                    lv[y] = tl
                    x += 1
                    y -= 1
                }
                a = b
            } else {
                a += 1
            }
        }
        lev -= 1
    }
    out
}
