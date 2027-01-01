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
package fountain::f_font

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_font.ttf.*
import fountain::f_font.font.*
import fountain::f_font.shape.*
import fountain::f_font.layout.*

func makeLayoutFont(): Array<Byte> {
    let b = TtfFontBuilder()
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 400.0, 700.0)))
    b.addGlyph(TtfGlyph.blank())
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 400.0, 300.0, 500.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 900.0, 900.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 900.0, 900.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 300.0, 300.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 400.0, 300.0, 700.0)))
    b.addGlyph(TtfGlyph.single(squareContour(0.0, 0.0, 900.0, 900.0)))
    b.advance(0, 600).advance(1, 500).advance(2, 500).advance(3, 250).advance(4, 300)
    b.advance(5, 1000).advance(6, 1000).advance(7, 1000).advance(8, 1000).advance(9, 1000)
    b.map(0x41, 1).map(0x42, 2).map(0x20, 3).map(0x2D, 4)
    b.map(0x4E2D, 5).map(0x6587, 6).map(0x3002, 7).map(0xFF08, 8).map(0x7532, 9)
    b.build()
}

class FixedShaper <: TextShaper {
    public init() {}

    public func shape(text: String, style: TextStyle, registry: FontRegistry): ShapedText {
        let glyphs: Array<ShapedGlyph> = [ShapedGlyph(1, 1, 65, 0, 40.0)]
        ShapedText(glyphs, 40.0, 80.0, 20.0, 0)
    }
}

func setupLayout(): (FontRegistry, TextStyle, TextLayout) {
    let reg = FontRegistry()
    reg.register(TrueTypeFont.parse(makeLayoutFont()), "Layout")
    let style = TextStyle("Layout", 100.0, lineHeight: 1.5)
    (reg, style, TextLayout())
}

@Test
public class LayoutTest {
    @TestCase
    public func breakOpportunitiesAndLatin(): Unit {
        let (reg, style, layout) = setupLayout()
        let two = layout.layout("AA BB", style, reg, maxWidth: Some(120.0))
        @Assert(two.lines.size == 2)
        @Assert(close(two.lines[0].width, 100.0) && close(two.lines[1].width, 100.0))
        @Assert(two.lines[0].startCluster == 0 && two.lines[0].endCluster == 3)
        @Assert(two.lines[1].startCluster == 3 && two.lines[1].endCluster == 5)
        @Assert(!two.lines[0].hardBreak && !two.overflow)

        let word = layout.layout("AAAA", style, reg, maxWidth: Some(120.0))
        @Assert(word.lines.size == 2)
        @Assert(word.lines[0].hardBreak && word.overflow)
        @Assert(close(word.lines[0].width, 100.0))
        @Assert(word.lines[0].glyphs.size == 2 && word.lines[1].glyphs.size == 2)

        let hyphen = layout.layout("AA-BB", style, reg, maxWidth: Some(140.0))
        @Assert(hyphen.lines.size == 2)
        @Assert(close(hyphen.lines[0].width, 130.0))
        @Assert(close(hyphen.lines[1].width, 100.0))
        let fg = hyphen.lines[0].glyphs
        @Assert(fg[fg.size - 1].codePoint == 0x2D)

        let unlimited = layout.layout("AAAA", style, reg)
        @Assert(unlimited.lines.size == 1)
        @Assert(close(unlimited.width, 200.0))
    }

    @TestCase
    public func cjkBreaksAndKinsoku(): Unit {
        let (reg, style, layout) = setupLayout()
        let cjk = layout.layout("中文", style, reg, maxWidth: Some(150.0))
        @Assert(cjk.lines.size == 2)
        @Assert(close(cjk.lines[0].width, 100.0) && close(cjk.lines[1].width, 100.0))
        @Assert(cjk.lines[0].glyphs[0].codePoint == 0x4E2D)
        @Assert(cjk.lines[1].glyphs[0].codePoint == 0x6587)

        // 闭标点不单独居行首：甲移到下一行与 。同行
        let carry = layout.layout("甲中。", style, reg, maxWidth: Some(250.0))
        @Assert(carry.lines.size == 2)
        @Assert(carry.lines[0].startCluster == 0 && carry.lines[0].endCluster == 1)
        @Assert(carry.lines[0].glyphs[0].codePoint == 0x7532)
        @Assert(carry.lines[1].startCluster == 1 && carry.lines[1].endCluster == 3)
        @Assert(carry.lines[1].glyphs[0].codePoint == 0x4E2D)
        @Assert(carry.lines[1].glyphs[1].codePoint == 0x3002)

        // 开标点不留在行尾：（ 与 中 同行
        let openCarry = layout.layout("（中文", style, reg, maxWidth: Some(150.0))
        @Assert(openCarry.lines.size == 2)
        let firstLast = openCarry.lines[0].glyphs[openCarry.lines[0].glyphs.size - 1]
        @Assert(firstLast.codePoint == 0x4E2D)
        @Assert(openCarry.lines[1].glyphs[0].codePoint == 0x6587)

        // 无法再回退时整对保留在一行，不把 。放到行首
        let forced = layout.layout("中。", style, reg, maxWidth: Some(150.0))
        @Assert(forced.lines.size == 1)
        @Assert(forced.lines[0].glyphs.size == 2)
        @Assert(close(forced.lines[0].width, 200.0))
        @Assert(forced.overflow)
    }

    @TestCase
    public func explicitNewlinesAndWhitespace(): Unit {
        let (reg, style, layout) = setupLayout()
        let empty = layout.layout("", style, reg)
        @Assert(empty.lines.size == 0 && empty.width == 0.0 && empty.height == 0.0)

        let nl = layout.layout("A\nB", style, reg)
        @Assert(nl.lines.size == 2)
        @Assert(close(nl.lines[0].baselineY, 80.0))
        @Assert(close(nl.lines[1].baselineY, 150.0 + 80.0))
        @Assert(close(nl.height, 300.0))
        @Assert(close(nl.lines[0].width, 50.0))

        let blank = layout.layout("A\n\nB", style, reg)
        @Assert(blank.lines.size == 3)
        @Assert(blank.lines[1].glyphs.size == 0 && blank.lines[1].width == 0.0)
        @Assert(close(blank.lines[1].baselineY, 230.0))
        @Assert(close(blank.lines[2].baselineY, 380.0))
        @Assert(close(blank.height, 450.0))

        let crlf = layout.layout("A\r\nB", style, reg)
        @Assert(crlf.lines.size == 2)

        let tab = layout.layout("A\tB", style, reg)
        @Assert(tab.lines.size == 1)
        @Assert(close(tab.lines[0].width, 125.0))
        @Assert(tab.lines[0].glyphs.size == 3)

        let spaces = layout.layout(" A ", style, reg)
        @Assert(spaces.lines.size == 1)
        @Assert(close(spaces.lines[0].width, 50.0))
        @Assert(spaces.lines[0].glyphs.size == 3)

        let wrapped = layout.layout("A B", style, reg, maxWidth: Some(100.0))
        @Assert(wrapped.lines.size == 2)
        @Assert(close(wrapped.lines[0].width, 50.0))
        @Assert(close(wrapped.lines[1].width, 50.0))
    }

    @TestCase
    public func geometryMissingAndDeterminism(): Unit {
        let (reg, style, layout) = setupLayout()
        let miss = layout.layout("AZ", style, reg)
        @Assert(close(miss.width, 50.0 + 60.0))
        @Assert(miss.missingGlyphs == 1)
        @Assert(miss.lines[0].missingCount == 1)
        @Assert(miss.lines[0].glyphs[1].missing)

        let multi = layout.layout("AAAA\nA", style, reg)
        @Assert(multi.lines.size == 2)
        @Assert(close(multi.width, 200.0))
        @Assert(close(multi.height, 300.0))

        let a = layout.layout("中文 A\nB", style, reg, maxWidth: Some(180.0))
        let b = layout.layout("中文 A\nB", style, reg, maxWidth: Some(180.0))
        @Assert(a.lines.size == b.lines.size)
        for (i in 0..a.lines.size) {
            @Assert(a.lines[i].startCluster == b.lines[i].startCluster)
            @Assert(a.lines[i].endCluster == b.lines[i].endCluster)
            @Assert(close(a.lines[i].width, b.lines[i].width))
            @Assert(close(a.lines[i].baselineY, b.lines[i].baselineY))
        }

        expectFontError({ => layout.layout("A", style, reg, maxWidth: Some(0.0)) }, "InvalidArgument")

        // 可替换整形器：自定义 shaper 输出的前进量被布局采用
        let custom = TextLayout(shaper: FixedShaper())
        let customOut = custom.layout("ab", style, reg, maxWidth: Some(30.0))
        @Assert(customOut.lines.size == 2)
        @Assert(close(customOut.lines[0].width, 40.0))
    }
}
