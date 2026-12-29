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
package fountain::f_qwensvg.video

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

let CODE_VIDEO_SVG: String = """
<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
  <style>
    @keyframes move { from { transform: translate(2px, -54px); } to { transform: translate(2px, 0px); } }
    .kf_cup { animation: move 1s linear; }
    @keyframes blink { 0% { opacity: 0; } 100% { opacity: 1; } }
    .kf_blink { animation: blink 0.5s steps(1, end) forwards; }
    @keyframes stick { 0% { opacity: 0.2; } 100% { opacity: 0.8; } }
    .kf_stick { animation: stick 0.4s steps(2, end) forwards; }
  </style>
  <rect class="kf_cup" x="0" y="0" width="10" height="10"/>
  <rect class="kf_blink" x="20" y="0" width="10" height="10" opacity="0"/>
  <rect class="kf_stick" x="40" y="0" width="10" height="10" opacity="0.2"/>
  <rect id="smil" x="60" y="0" width="10" height="10">
    <animateTransform attributeName="transform" type="translate" from="0 0" to="10 0" dur="1s" repeatCount="indefinite"/>
  </rect>
</svg>
"""

@Test
public class CodeVideo_test {
    private func rectByClass(document: SvgDocument, className: String): SvgElement {
        for (element in document.elementsByTag("rect")) {
            if (qwenHasClassToken(element, className)) {
                return element
            }
        }
        throw QwenSvgException("找不到 .${className}")
    }

    /** transform 线性插值。 */
    @TestCase
    public func interpolatesTranslate(): Unit {
        let video = CodeVideo(SvgParser.parse(CODE_VIDEO_SVG))
        let frame = video.sample(0.5)
        let cup = this.rectByClass(frame, "kf_cup")
        @Assert(cup.attr("transform").getOrThrow() == "translate(2,-27)")
    }

    /** steps(1,end) 离散切换。 */
    @TestCase
    public func stepsDiscreteSwitch(): Unit {
        let video = CodeVideo(SvgParser.parse(CODE_VIDEO_SVG))
        let before = this.rectByClass(video.sample(0.375), "kf_blink")
        @Assert(before.attr("opacity").getOrThrow() == "0")
        let start = this.rectByClass(video.sample(0.0), "kf_blink")
        @Assert(start.attr("opacity").getOrThrow() == "0")
        let end = this.rectByClass(video.sample(0.5), "kf_blink")
        @Assert(end.attr("opacity").getOrThrow() == "1")
    }

    /** steps(2,end) 中间值插值。 */
    @TestCase
    public func stepsTwoInterpolates(): Unit {
        let video = CodeVideo(SvgParser.parse(CODE_VIDEO_SVG))
        let stick = this.rectByClass(video.sample(0.3), "kf_stick")
        @Assert(stick.attr("opacity").getOrThrow() == "0.5")
    }

    /** 采样不修改原文档，且结果确定。 */
    @TestCase
    public func sampleDoesNotMutateOriginal(): Unit {
        let document = SvgParser.parse(CODE_VIDEO_SVG)
        let before = writeSvgString(document)
        let video = CodeVideo(document)
        let first = writeSvgString(video.sample(0.5))
        let second = writeSvgString(video.sample(0.5))
        @Assert(writeSvgString(document) == before)
        @Assert(first == second)
    }

    /** 与 SMIL animateTransform 叠加。 */
    @TestCase
    public func combinesSmilAnimation(): Unit {
        let video = CodeVideo(SvgParser.parse(CODE_VIDEO_SVG))
        let frame = video.sample(0.5)
        let smil = frame.elementById("smil").getOrThrow()
        let transform = smil.attr("transform").getOrThrow()
        @Assert(transform.contains("5"))
    }

    /** 有限总时长与无限时长。 */
    @TestCase
    public func durationFiniteAndInfinite(): Unit {
        let finiteSvg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"><style>" +
            "@keyframes a { from { opacity: 0; } to { opacity: 1; } } " +
            ".x { animation: a 2s linear 1s 3; }</style><rect class=\"x\" width=\"5\" height=\"5\"/></svg>"
        let finite = CodeVideo(SvgParser.parse(finiteSvg))
        @Assert(qwenTestNear(finite.duration(), 7.0))
        let infiniteSvg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"><style>" +
            "@keyframes a { from { opacity: 0; } to { opacity: 1; } } " +
            ".x { animation: a 2s linear infinite; }</style><rect class=\"x\" width=\"5\" height=\"5\"/></svg>"
        let infinite = CodeVideo(SvgParser.parse(infiniteSvg))
        @Assert(infinite.duration().isInf())
    }

    /** 迭代、延迟、方向与 fill-mode。 */
    @TestCase
    public func iterationDelayDirectionFillMode(): Unit {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"><style>" +
            "@keyframes a { from { opacity: 0; } to { opacity: 1; } } " +
            ".x { animation: a 1s linear 1s 2 alternate both; }</style>" +
            "<rect class=\"x\" width=\"5\" height=\"5\"/></svg>"
        let video = CodeVideo(SvgParser.parse(svg))
        // delay 前：backwards 填 0% 值
        let before = video.sample(0.5).elementsByTag("rect")[0]
        @Assert(before.attr("opacity").getOrThrow() == "0")
        // 第一轮中段
        let first = video.sample(1.5).elementsByTag("rect")[0]
        @Assert(first.attr("opacity").getOrThrow() == "0.5")
        // 第二轮反向后中段（iteration 1 从 1 回到 0）
        let second = video.sample(2.5).elementsByTag("rect")[0]
        @Assert(second.attr("opacity").getOrThrow() == "0.5")
        // 结束后 forwards 保持最后一个值（alternate 第 2 轮结束在 0）
        let after = video.sample(3.5).elementsByTag("rect")[0]
        @Assert(after.attr("opacity").getOrThrow() == "0")
    }

    /** 选择器：id、tag、复合与组合符末项。 */
    @TestCase
    public func selectorMatching(): Unit {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"><style>" +
            "@keyframes a { from { opacity: 0; } to { opacity: 1; } } " +
            "#hero { animation: a 1s linear forwards; } " +
            "g > .child { animation: a 1s linear forwards; }</style>" +
            "<rect id=\"hero\" width=\"5\" height=\"5\"/>" +
            "<g><circle class=\"child\" cx=\"2\" cy=\"2\" r=\"2\"/></g></svg>"
        let video = CodeVideo(SvgParser.parse(svg))
        let frame = video.sample(1.0)
        @Assert(frame.elementById("hero").getOrThrow().attr("opacity").getOrThrow() == "1")
        @Assert(frame.elementsByTag("circle")[0].attr("opacity").getOrThrow() == "1")
    }

    /** 帧渲染 PNG。 */
    @TestCase
    public func renderFramePng(): Unit {
        let video = CodeVideo(SvgParser.parse(CODE_VIDEO_SVG))
        let png = video.renderFramePng(0.5, options: SvgRenderOptions(width: 32, height: 32))
        @Assert(qwenTestPNG(png))
    }
}
