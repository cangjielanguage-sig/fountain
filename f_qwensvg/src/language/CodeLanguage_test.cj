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
package fountain::f_qwensvg.language

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_svg.*

let CODE_LANGUAGE_SVG: String = """
<svg xmlns="http://www.w3.org/2000/svg" width="200" height="200">
  <text x="20" y="40" font-family="FandolKai" font-size="18" letter-spacing="2" fill="#333">春眠不觉晓</text>
  <text x="0" y="80">Hope is the thing with feathers</text>
  <g id="verse-1" data-verse="春眠">
    <g id="glyph-01" data-glyph="春" transform="translate(0 94) scale(.074 -.074)">
      <path class="ink" fill="#202936" d="M0 0Q10 10 20 0Z"/>
      <path class="median" fill="none" data-width="2" data-region="glyph-01-region-2" data-order="2" d="M2 2L4 4"/>
      <path class="median" fill="none" data-width="3" data-region="glyph-01-region-1" data-order="1" d="M1 1L3 3"/>
      <path class="median" fill="none" d="M9 9L8 8"/>
    </g>
    <g id="glyph-02" data-text="眠">
      <path class="ink" d="M5 5L6 6"/>
      <path class="median" data-order="1" d="M7 7L8 8"/>
    </g>
  </g>
</svg>
"""

@Test
public class CodeLanguage_test {
    /** 多语种排版文本提取。 */
    @TestCase
    public func extractsTexts(): Unit {
        let language = CodeLanguage(SvgParser.parse(CODE_LANGUAGE_SVG))
        let texts = language.texts()
        @Assert(texts.size == 2)
        @Assert(texts[0].content == "春眠不觉晓")
        @Assert(qwenTestNear(texts[0].x, 20.0))
        @Assert(qwenTestNear(texts[0].y, 40.0))
        @Assert(qwenTestNear(texts[0].fontSize, 18.0))
        @Assert(texts[0].fontFamily.getOrThrow() == "FandolKai")
        @Assert(qwenTestNear(texts[0].letterSpacing.getOrThrow(), 2.0))
        @Assert(texts[0].fill.getOrThrow() == "#333")
        @Assert(texts[1].content == "Hope is the thing with feathers")
        @Assert(texts[1].fontFamily.isNone())
        @Assert(texts[1].letterSpacing.isNone())
        @Assert(texts[1].fill.isNone())
    }

    /** 改写文本内容并序列化。 */
    @TestCase
    public func rewritesText(): Unit {
        let document = SvgParser.parse(CODE_LANGUAGE_SVG)
        let language = CodeLanguage(document)
        @Assert(language.setContent(0, "处处闻啼鸟"))
        let text = writeSvgString(document)
        @Assert(text.contains("处处闻啼鸟"))
        @Assert(!text.contains("春眠不觉晓"))
        @Assert(!language.setContent(5, "x"))
        @Assert(!language.setContent(-1, "x"))
    }

    /** 字形、轮廓与按 data-order 排序的笔顺。 */
    @TestCase
    public func extractsGlyphsAndStrokes(): Unit {
        let language = CodeLanguage(SvgParser.parse(CODE_LANGUAGE_SVG))
        let glyphs = language.glyphs()
        @Assert(glyphs.size == 2)
        let spring = glyphs[0]
        @Assert(spring.character == "春")
        @Assert(spring.id.getOrThrow() == "glyph-01")
        @Assert(spring.transform.getOrThrow().contains("translate"))
        @Assert(spring.inkPath().getOrThrow() == "M0 0Q10 10 20 0Z")
        let strokes = spring.strokes()
        @Assert(strokes.size == 3)
        @Assert(strokes[0].order == 1)
        @Assert(strokes[0].path == "M1 1L3 3")
        @Assert(qwenTestNear(strokes[0].width.getOrThrow(), 3.0))
        @Assert(strokes[0].region.getOrThrow() == "glyph-01-region-1")
        @Assert(strokes[1].order == 2)
        @Assert(strokes[2].order == Int64.Max)
        @Assert(strokes[2].path == "M9 9L8 8")
        let sleep = glyphs[1]
        @Assert(sleep.character == "眠")
        @Assert(sleep.inkPath().getOrThrow() == "M5 5L6 6")
    }

    /** 按字符与 id 查找。 */
    @TestCase
    public func lookupGlyphs(): Unit {
        let language = CodeLanguage(SvgParser.parse(CODE_LANGUAGE_SVG))
        @Assert(language.glyphByCharacter("春").getOrThrow().id.getOrThrow() == "glyph-01")
        @Assert(language.glyphByCharacter("眠").getOrThrow().id.getOrThrow() == "glyph-02")
        @Assert(language.glyphByCharacter("秋").isNone())
        @Assert(language.glyphById("glyph-02").getOrThrow().character == "眠")
        @Assert(language.glyphById("missing").isNone())
    }

    /** 笔顺指引 SVG。 */
    @TestCase
    public func strokeGuideSvg(): Unit {
        let language = CodeLanguage(SvgParser.parse(CODE_LANGUAGE_SVG))
        let guide = language.strokeGuideSvg("glyph-01").getOrThrow()
        let first = guide.indexOf("M1 1L3 3").getOrThrow()
        let second = guide.indexOf("M2 2L4 4").getOrThrow()
        @Assert(first >= 0 && second > first)
        @Assert(guide.startsWith("<svg"))
        @Assert(language.strokeGuideSvg("missing").isNone())
    }
}
