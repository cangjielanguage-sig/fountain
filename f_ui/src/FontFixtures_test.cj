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
package fountain::f_ui

import std.collection.ArrayList
import fountain::f_gfx.geom.Color
import fountain::f_font.engine.TextEngine
import fountain::f_font.ttf.OutlinePoint
import fountain::f_ui.layout.UiException
import fountain::f_ui.runtime.{UiApp, UiOptions}
import fountain::f_ui.widgets.Widget

class UiByteWriter {
    let buf = ArrayList<Byte>()

    func u8(v: Int64): Unit {
        this.buf.add(UInt8(v & 0xFF))
    }

    func u16(v: Int64): Unit {
        this.u8((v >> 8) & 0xFF)
        this.u8(v & 0xFF)
    }

    func i16(v: Int64): Unit {
        this.u16(if (v < 0) { v + 65536 } else { v })
    }

    func u32(v: Int64): Unit {
        this.u16((v >> 16) & 0xFFFF)
        this.u16(v & 0xFFFF)
    }

    func bytes(arr: Array<Byte>): Unit {
        for (b in arr) {
            this.buf.add(b)
        }
    }

    func toArray(): Array<Byte> {
        this.buf.toArray()
    }

    func size(): Int64 {
        this.buf.size
    }
}

func uiSimpleGlyph(x0: Int64, y0: Int64, x1: Int64, y1: Int64): Array<Byte> {
    if (x1 <= x0 || y1 <= y0) {
        return Array<Byte>()
    }
    let w = UiByteWriter()
    w.i16(1)
    w.i16(x0)
    w.i16(y0)
    w.i16(x1)
    w.i16(y1)
    w.u16(3)
    w.u16(0)
    w.u8(0x01)
    w.u8(0x01)
    w.u8(0x01)
    w.u8(0x01)
    let xs: Array<Int64> = [x0, x1, x1, x0]
    let ys: Array<Int64> = [y0, y0, y1, y1]
    var px = 0
    var py = 0
    for (i in 0..4) {
        w.i16(xs[i] - px)
        px = xs[i]
    }
    for (i in 0..4) {
        w.i16(ys[i] - py)
        py = ys[i]
    }
    w.toArray()
}

func makeUiFont(): Array<Byte> {
    let glyphBytes = ArrayList<Byte>()
    let offsets = ArrayList<Int64>()
    let glyphs: Array<Array<Byte>> = [
        Array<Byte>(),
        uiSimpleGlyph(0, 0, 500, 700),
        uiSimpleGlyph(0, 0, 500, 700),
        Array<Byte>(),
        uiSimpleGlyph(0, 0, 900, 900),
        uiSimpleGlyph(0, 0, 900, 900)
    ]
    let advances: Array<Int64> = [600, 500, 500, 250, 1000, 1000]
    for (g in glyphs) {
        offsets.add(glyphBytes.size)
        for (b in g) {
            glyphBytes.add(b)
        }
    }
    offsets.add(glyphBytes.size)
    let head = UiByteWriter()
    head.u32(0x00010000)
    head.u32(0)
    head.u32(0)
    head.u32(0x5F0F3CF5)
    head.u16(0)
    head.u16(1000)
    head.u32(0)
    head.u32(0)
    head.u32(0)
    head.u32(0)
    head.i16(0)
    head.i16(0)
    head.i16(1000)
    head.i16(1000)
    head.u16(0)
    head.u16(8)
    head.i16(2)
    head.i16(1)
    head.i16(0)
    let hhea = UiByteWriter()
    hhea.u32(0x00010000)
    hhea.i16(800)
    hhea.i16(-200)
    hhea.i16(0)
    hhea.u16(1000)
    hhea.i16(0)
    hhea.i16(0)
    hhea.i16(1000)
    hhea.i16(1)
    hhea.i16(0)
    hhea.i16(0)
    hhea.u16(0)
    hhea.u16(0)
    hhea.u16(0)
    hhea.u16(0)
    hhea.i16(0)
    hhea.u16(6)
    let maxp = UiByteWriter()
    maxp.u32(0x00010000)
    maxp.u16(6)
    for (_ in 0..26) {
        maxp.u8(0)
    }
    let hmtx = UiByteWriter()
    for (a in advances) {
        hmtx.u16(a)
        hmtx.i16(0)
    }
    let loca = UiByteWriter()
    for (off in offsets) {
        loca.u32(off)
    }
    let cmap = UiByteWriter()
    cmap.u16(0)
    cmap.u16(1)
    cmap.u16(3)
    cmap.u16(1)
    cmap.u32(12)
    // format 4：每个映射一段 + 哨兵
    let pairs: Array<(Int64, Int64)> = [(0x20, 3), (0x41, 1), (0x42, 2), (0x4E2D, 4), (0x6587, 5)]
    let segCount = pairs.size + 1
    let subLen = 16 + segCount * 8
    cmap.u16(4)
    cmap.u16(subLen)
    cmap.u16(0)
    cmap.u16(segCount * 2)
    cmap.u16(0)
    cmap.u16(0)
    cmap.u16(0)
    for (p in pairs) {
        cmap.u16(p[0])
    }
    cmap.u16(0xFFFF)
    cmap.u16(0)
    for (p in pairs) {
        cmap.u16(p[0])
    }
    cmap.u16(0xFFFF)
    for (p in pairs) {
        cmap.i16(p[1] - p[0])
    }
    cmap.i16(1)
    for (_ in 0..segCount) {
        cmap.u16(0)
    }
    let tables = ArrayList<String>()
    let datas = ArrayList<Array<Byte>>()
    tables.add("head")
    datas.add(head.toArray())
    tables.add("hhea")
    datas.add(hhea.toArray())
    tables.add("maxp")
    datas.add(maxp.toArray())
    tables.add("hmtx")
    datas.add(hmtx.toArray())
    tables.add("loca")
    datas.add(loca.toArray())
    tables.add("glyf")
    datas.add(glyphBytes.toArray())
    tables.add("cmap")
    datas.add(cmap.toArray())
    let n = tables.size
    let headerSize = 12 + n * 16
    let offs = ArrayList<Int64>()
    let lens = ArrayList<Int64>()
    var cursor = headerSize
    for (i in 0..n) {
        cursor = (cursor + 3) / 4 * 4
        offs.add(cursor)
        lens.add(datas[i].size)
        cursor += datas[i].size
    }
    let out = UiByteWriter()
    out.u32(0x00010000)
    out.u16(n)
    out.u16(0)
    out.u16(0)
    out.u16(0)
    for (i in 0..n) {
        let tag = tables[i].toArray()
        for (k in 0..4) {
            out.u8(Int64(tag[k]))
        }
        out.u32(0)
        out.u32(offs[i])
        out.u32(lens[i])
    }
    for (i in 0..n) {
        while (out.size() < offs[i]) {
            out.u8(0)
        }
        out.bytes(datas[i])
    }
    out.toArray()
}

func newUiEngine(family!: String = "Sans"): TextEngine {
    let engine = TextEngine()
    engine.register(makeUiFont(), family)
    engine
}

func contrastRatio(a: Color, b: Color): Float64 {
    let la = luminance(a)
    let lb = luminance(b)
    let hi = if (la > lb) { la } else { lb }
    let lo = if (la > lb) { lb } else { la }
    (hi + 0.05) / (lo + 0.05)
}

func luminance(c: Color): Float64 {
    let r = lin(c.red)
    let g = lin(c.green)
    let b = lin(c.blue)
    0.2126 * r + 0.7152 * g + 0.0722 * b
}

func lin(v0: Float64): Float64 {
    let v = if (v0 <= 0.03928) { v0 / 12.92 } else { powF((v0 + 0.055) / 1.055, 2.4) }
    v
}

func powF(base: Float64, exp: Float64): Float64 {
    let x = logF(base)
    expF(x * exp)
}

func logF(x: Float64): Float64 {
    // 简单自然对数：对 (0,1] 使用 atanh 级数
    var v = x
    var k = 0.0
    while (v > 2.0) {
        v = v / 2.0
        k += 1.0
    }
    while (v < 0.5) {
        v = v * 2.0
        k -= 1.0
    }
    let z = (v - 1.0) / (v + 1.0)
    var z2 = z * z
    var term = z
    var sum = 0.0
    for (i in 0..40) {
        sum += term / Float64(2 * i + 1)
        term *= z2
    }
    2.0 * sum + k * 0.6931471805599453
}

func expF(x: Float64): Float64 {
    var sum = 1.0
    var term = 1.0
    for (i in 1..40) {
        term *= x / Float64(i)
        sum += term
    }
    sum
}

func nearVal(a: Float64, b: Float64): Bool {
    let d = a - b
    (if (d < 0.0) { -d } else { d }) < 1e-4
}

func expectUiError(action: () -> Unit, kind: String): Unit {
    var caught = false
    try {
        action()
    } catch (e: UiException) {
        caught = true
        if (e.kind.toString() != kind) {
            @Assert(false)
        }
    }
    @Assert(caught)
}

func frameOnce(view: () -> Widget, options!: Option<UiOptions> = None): UiApp {
    let opts = match (options) {
        case Some(o) => o
        case None => UiOptions(textEngine: Some(newUiEngine()))
    }
    let app = UiApp(view, options: opts)
    app.frame()
    app
}
