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
package fountain::f_qwensvg

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

let QWEN_MIXED_SVG: String = """
<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
  <style>
    @keyframes slide { from { transform: translate(0px, 0px); } to { transform: translate(10px, 0px); } }
    .mover { animation: slide 2s linear infinite; }
  </style>
  <defs><linearGradient id="g1"><stop offset="0" stop-color="#fff"/></linearGradient></defs>
  <g id="obj">
    <path id="p1" d="M0 0L10 10" fill="url(#g1)"/>
    <rect id="r1" x="0" y="0" width="5" height="5" fill="#f00"/>
  </g>
  <g id="glyph-01" data-glyph="春">
    <path class="ink" d="M0 0L5 5"/>
    <path class="median" data-order="2" data-width="2" d="M2 2L4 4"/>
    <path class="median" data-order="1" data-width="3" data-region="r1" d="M1 1L3 3"/>
  </g>
  <text x="10" y="20" font-size="12">春</text>
  <animateTransform attributeName="transform" type="translate" from="0 0" to="10 0" dur="1s"/>
  <audio data-sr="16000" data-samples="8" data-n="4">
    <g gainDb="0">
      <cosine at="0.00025s" bins="0:9"/>
      <cosine at="0.0005s" bins="1:-3"/>
    </g>
    <band index="0" env="0:-60 0.5:-40"/>
  </audio>
</svg>
"""

@Test
public class QwenSvgDocument_test {
    /** 混合文档的摘要计数。 */
    @TestCase
    public func mixedSummary(): Unit {
        let scene = QwenSvgDocument.parse(QWEN_MIXED_SVG)
        let summary = scene.summary()
        @Assert(summary.shapes == 5)
        @Assert(summary.groups == 2)
        @Assert(summary.gradients == 1)
        @Assert(summary.animations == 1)
        @Assert(summary.keyframeRules == 1)
        @Assert(summary.texts == 1)
        @Assert(summary.glyphs == 1)
        @Assert(summary.audioElements == 1)
        @Assert(summary.cosineFrames == 2)
        @Assert(summary.bands == 1)
    }

    /** 四类视图均可访问。 */
    @TestCase
    public func viewsAccessible(): Unit {
        let scene = QwenSvgDocument.parse(QWEN_MIXED_SVG)
        @Assert(scene.image().shapes().size == 5)
        @Assert(scene.video().keyframeNames().size == 1)
        @Assert(scene.language().glyphs().size == 1)
        @Assert(scene.audio().getOrThrow().frameCount() == 2)
        @Assert(scene.audios().size == 1)
    }

    /** 没有音频时 audio() 返回 None。 */
    @TestCase
    public func noAudioReturnsNone(): Unit {
        let scene = QwenSvgDocument.parse("<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"1\" height=\"1\"/></svg>")
        @Assert(scene.audio().isNone())
    }

    /** 非法 XML 包装为 ParseError。 */
    @TestCase
    public func malformedXmlThrowsParseError(): Unit {
        @Assert(qwenTestExpectKind({=> QwenSvgDocument.parse("<svg><rect></svg>")}, QwenSvgErrorKind.ParseError))
    }

    /** 序列化往返保持四类代码。 */
    @TestCase
    public func roundTripPreservesAllFour(): Unit {
        let first = QwenSvgDocument.parse(QWEN_MIXED_SVG)
        let text = first.toSvg()
        let second = QwenSvgDocument.parse(text)
        let a = first.summary()
        let b = second.summary()
        @Assert(a.shapes == b.shapes && a.groups == b.groups && a.gradients == b.gradients)
        @Assert(a.animations == b.animations && a.keyframeRules == b.keyframeRules)
        @Assert(a.texts == b.texts && a.glyphs == b.glyphs)
        @Assert(a.audioElements == b.audioElements && a.cosineFrames == b.cosineFrames && a.bands == b.bands)
        @Assert(text.contains("data-glyph=\"春\""))
        @Assert(text.contains("bins=\"0:9\""))
        let audio = second.audio().getOrThrow()
        @Assert(audio.frames()[0].at > 0.0 && audio.frames()[0].at < 0.001)
    }

    /** 帧渲染输出 PNG。 */
    @TestCase
    public func renderFramePng(): Unit {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"32\" height=\"32\">" +
            "<style>@keyframes fade { from { opacity: 0; } to { opacity: 1; } } .m { animation: fade 1s linear; }</style>" +
            "<rect class=\"m\" width=\"32\" height=\"32\" fill=\"#f00\"/></svg>"
        let scene = QwenSvgDocument.parse(svg)
        let png = scene.renderFramePng(0.0, options: SvgRenderOptions(width: 32, height: 32))
        @Assert(qwenTestPNG(png))
    }

    /** 解析字节入口。 */
    @TestCase
    public func parseBytes(): Unit {
        let bytes = "<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"2\" height=\"2\"/></svg>".toArray()
        let scene = QwenSvgDocument.parse(bytes)
        @Assert(scene.image().shapes().size == 1)
    }
}
