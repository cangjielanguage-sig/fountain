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
package fountain::f_ui.runtime

import std.math.*
import std.collection.ArrayList
import fountain::f_gfx.geom.{Path, Rect}

/** 四角半径圆角矩形路径（按 CSS 规则：相邻半径和超过边长时整体等比缩放）。 */
func roundedRectPathEach(rect: Rect, tlIn: Float64, trIn: Float64, brIn: Float64, blIn: Float64): Path {
    let r = rect.normalized()
    let x = r.x
    let y = r.y
    let w = r.width
    let h = r.height
    var tl = if (tlIn > 0.0) { tlIn } else { 0.0 }
    var tr = if (trIn > 0.0) { trIn } else { 0.0 }
    var br = if (brIn > 0.0) { brIn } else { 0.0 }
    var bl = if (blIn > 0.0) { blIn } else { 0.0 }
    var factor = 1.0
    if (tl + tr > w && tl + tr > 0.0) { factor = min(factor, w / (tl + tr)) }
    if (bl + br > w && bl + br > 0.0) { factor = min(factor, w / (bl + br)) }
    if (tl + bl > h && tl + bl > 0.0) { factor = min(factor, h / (tl + bl)) }
    if (tr + br > h && tr + br > 0.0) { factor = min(factor, h / (tr + br)) }
    tl *= factor
    tr *= factor
    br *= factor
    bl *= factor
    let pi = Float64.getPI()
    let b = Path.builder()
    b.moveTo(x + tl, y)
    b.lineTo(x + w - tr, y)
    if (tr > 0.0) { b.arcTo(x + w - tr, y + tr, tr, tr, -pi / 2.0, 0.0) }
    b.lineTo(x + w, y + h - br)
    if (br > 0.0) { b.arcTo(x + w - br, y + h - br, br, br, 0.0, pi / 2.0) }
    b.lineTo(x + bl, y + h)
    if (bl > 0.0) { b.arcTo(x + bl, y + h - bl, bl, bl, pi / 2.0, pi) }
    b.lineTo(x, y + tl)
    if (tl > 0.0) { b.arcTo(x + tl, y + tl, tl, tl, pi, 3.0 * pi / 2.0) }
    b.close().build()
}

/** 输入控件单行字形盒：记录行字节范围、累计 advance（按 rune 边界）与行盒位置。 */
class InputLineBox {
    let text: String
    let byteStart: Int64
    let byteEnd: Int64
    let x: Float64
    let y: Float64
    let width: Float64
    let height: Float64
    let advances: Array<Float64>
    let runeStarts: Array<Int64>

    init(text: String, byteStart: Int64, byteEnd: Int64, x: Float64, y: Float64, width: Float64,
        height: Float64, advances: Array<Float64>, runeStarts: Array<Int64>) {
        this.text = text
        this.byteStart = byteStart
        this.byteEnd = byteEnd
        this.x = x
        this.y = y
        this.width = width
        this.height = height
        this.advances = advances
        this.runeStarts = runeStarts
    }

    func runeCount(): Int64 {
        if (this.runeStarts.size <= 1) { 0 } else { this.runeStarts.size - 1 }
    }

    func runeIndexAtRelByte(rel: Int64): Int64 {
        let n = this.runeCount()
        if (n <= 0 || rel <= 0) { return 0 }
        let target = rel
        for (i in 0..n) {
            if (target >= this.runeStarts[i] && target < this.runeStarts[i + 1]) { return i }
        }
        n
    }

    func xAtRune(idx: Int64): Float64 {
        let n = this.runeCount()
        let i = if (idx < 0) { 0 } else if (idx > n) { n } else { idx }
        this.advances[i]
    }

    func xAtRelByte(rel: Int64): Float64 {
        this.xAtRune(this.runeIndexAtRelByte(rel))
    }

    /** 行内局部 x（距行起点）映射到最近的 rune 边界下标。 */
    func runeAtLocalX(localX: Float64): Int64 {
        let n = this.runeCount()
        if (n <= 0) { return 0 }
        var best: Int64 = 0
        var bestDist = abs(localX - this.advances[0])
        for (i in 1..(n + 1)) {
            let d = abs(localX - this.advances[i])
            if (d < bestDist - 1e-9) {
                bestDist = d
                best = i
            }
        }
        best
    }
}

func runeBoundaryStarts(text: String): Array<Int64> {
    let out = ArrayList<Int64>()
    out.add(0)
    for (i in 1..text.size) {
        if ((Int64(text[i]) & 0xC0) != 0x80) {
            out.add(i)
        }
    }
    out.add(text.size)
    out.toArray()
}
