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

class Radii8 {
    let tlX: Float64
    let tlY: Float64
    let trX: Float64
    let trY: Float64
    let brX: Float64
    let brY: Float64
    let blX: Float64
    let blY: Float64

    init(tlX: Float64, tlY: Float64, trX: Float64, trY: Float64, brX: Float64, brY: Float64,
        blX: Float64, blY: Float64) {
        this.tlX = if (tlX > 0.0) { tlX } else { 0.0 }
        this.tlY = if (tlY > 0.0) { tlY } else { 0.0 }
        this.trX = if (trX > 0.0) { trX } else { 0.0 }
        this.trY = if (trY > 0.0) { trY } else { 0.0 }
        this.brX = if (brX > 0.0) { brX } else { 0.0 }
        this.brY = if (brY > 0.0) { brY } else { 0.0 }
        this.blX = if (blX > 0.0) { blX } else { 0.0 }
        this.blY = if (blY > 0.0) { blY } else { 0.0 }
    }

    func isZero(): Bool {
        this.tlX <= 0.0 && this.tlY <= 0.0 && this.trX <= 0.0 && this.trY <= 0.0 &&
            this.brX <= 0.0 && this.brY <= 0.0 && this.blX <= 0.0 && this.blY <= 0.0
    }

    func isUniform(): Bool {
        this.tlX == this.tlY && this.trX == this.trY && this.brX == this.brY && this.blX == this.blY &&
            this.tlX == this.trX && this.tlX == this.brX && this.tlX == this.blX
    }
}

/** 四角椭圆圆角矩形路径（按 CSS 规则：相邻半径和超过边长时整体等比缩放）。 */
func roundedRectPathEachEllipse(rect: Rect, tlXIn: Float64, tlYIn: Float64, trXIn: Float64, trYIn: Float64,
    brXIn: Float64, brYIn: Float64, blXIn: Float64, blYIn: Float64): Path {
    let r = rect.normalized()
    let x = r.x
    let y = r.y
    let w = r.width
    let h = r.height
    var tlX = if (tlXIn > 0.0) { tlXIn } else { 0.0 }
    var tlY = if (tlYIn > 0.0) { tlYIn } else { 0.0 }
    var trX = if (trXIn > 0.0) { trXIn } else { 0.0 }
    var trY = if (trYIn > 0.0) { trYIn } else { 0.0 }
    var brX = if (brXIn > 0.0) { brXIn } else { 0.0 }
    var brY = if (brYIn > 0.0) { brYIn } else { 0.0 }
    var blX = if (blXIn > 0.0) { blXIn } else { 0.0 }
    var blY = if (blYIn > 0.0) { blYIn } else { 0.0 }
    var factor = 1.0
    if (tlX + trX > w && tlX + trX > 0.0) { factor = min(factor, w / (tlX + trX)) }
    if (blX + brX > w && blX + brX > 0.0) { factor = min(factor, w / (blX + brX)) }
    if (tlY + blY > h && tlY + blY > 0.0) { factor = min(factor, h / (tlY + blY)) }
    if (trY + brY > h && trY + brY > 0.0) { factor = min(factor, h / (trY + brY)) }
    tlX *= factor
    tlY *= factor
    trX *= factor
    trY *= factor
    brX *= factor
    brY *= factor
    blX *= factor
    blY *= factor
    let pi = Float64.getPI()
    let b = Path.builder()
    b.moveTo(x + tlX, y)
    b.lineTo(x + w - trX, y)
    if (trX > 0.0 && trY > 0.0) { b.arcTo(x + w - trX, y + trY, trX, trY, -pi / 2.0, 0.0) }
    b.lineTo(x + w, y + h - brY)
    if (brX > 0.0 && brY > 0.0) { b.arcTo(x + w - brX, y + h - brY, brX, brY, 0.0, pi / 2.0) }
    b.lineTo(x + blX, y + h)
    if (blX > 0.0 && blY > 0.0) { b.arcTo(x + blX, y + h - blY, blX, blY, pi / 2.0, pi) }
    b.lineTo(x, y + tlY)
    if (tlX > 0.0 && tlY > 0.0) { b.arcTo(x + tlX, y + tlY, tlX, tlY, pi, 3.0 * pi / 2.0) }
    b.close().build()
}

func roundedRectPathEach(rect: Rect, tl: Float64, tr: Float64, br: Float64, bl: Float64): Path {
    roundedRectPathEachEllipse(rect, tl, tl, tr, tr, br, br, bl, bl)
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
