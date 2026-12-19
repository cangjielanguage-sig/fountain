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

import std.collection.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

private func reviewCssDoc(style: String, body: String): String {
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\"><style>${style}</style>${body}</svg>"
}

private func reviewFindAnimation(video: CodeVideo, selector: String): CssAnimation {
    for (item in video.animations()) {
        if (item.selector == selector) {
            return item
        }
    }
    throw QwenSvgException("找不到动画 ${selector}")
}

private func reviewWarningsContain(warnings: ArrayList<String>, needle: String): Bool {
    for (item in warnings) {
        if (item.contains(needle)) {
            return true
        }
    }
    false
}

@Test
public class CssVideoReview_test {
    /** #12 关键帧解析上限与大量偏移排序。 */
    @TestCase
    public func keyframesParserLimits(): Unit {
        let offsets = StringBuilder()
        for (_ in 0..1024) {
            offsets.append("0%,")
        }
        offsets.append("0%")
        let tooManyOffsets = "@keyframes many { ${offsets.toString()} { opacity: 0; } }"
        @Assert(qwenTestExpectKind(
            {=> CodeVideo(SvgParser.parse(reviewCssDoc(tooManyOffsets, "<rect width=\"1\" height=\"1\"/>")))},
            QwenSvgErrorKind.InvalidAnimation
        ))
        let decls = StringBuilder()
        for (i in 0..257) {
            decls.append("p${i}: 1")
            if (i < 256) {
                decls.append(";")
            }
        }
        let tooManyDecls = "@keyframes manyDecls { from { ${decls.toString()} } to { opacity: 1; } }"
        @Assert(qwenTestExpectKind(
            {=> CodeVideo(SvgParser.parse(reviewCssDoc(tooManyDecls, "<rect width=\"1\" height=\"1\"/>")))},
            QwenSvgErrorKind.InvalidAnimation
        ))
        let padding = StringBuilder()
        for (_ in 0..100001) {
            padding.append("0123456789")
        }
        let hugeStyle = "${padding.toString()}@keyframes a { from { opacity: 0; } to { opacity: 1; } }"
        @Assert(qwenTestExpectKind(
            {=> CodeVideo(SvgParser.parse(reviewCssDoc(hugeStyle, "<rect width=\"1\" height=\"1\"/>")))},
            QwenSvgErrorKind.InvalidAnimation
        ))
        let hundred = StringBuilder()
        for (_ in 0..99) {
            hundred.append("0%,")
        }
        hundred.append("100%")
        let okStyle = "@keyframes ok { ${hundred.toString()} { opacity: 0.5; } } .x { animation: ok 1s linear; }"
        let video = CodeVideo(SvgParser.parse(reviewCssDoc(okStyle, "<rect class=\"x\" width=\"1\" height=\"1\"/>")))
        @Assert(video.keyframes()[0].stops.size == 100)
    }

    /** #16 animation 简写的名称/数字/时间词法边界。 */
    @TestCase
    public func animationShorthandLexing(): Unit {
        let style = "@keyframes moves { from { opacity: 0; } to { opacity: 1; } } " +
            "@keyframes spin { from { opacity: 0; } to { opacity: 1; } } " +
            ".m { animation: moves 1s linear; } " +
            ".s { animation: spin 2 1s linear; }"
        let body = "<rect class=\"m\" width=\"1\" height=\"1\"/><rect class=\"s\" width=\"1\" height=\"1\"/>"
        let video = CodeVideo(SvgParser.parse(reviewCssDoc(style, body)))
        let moves = reviewFindAnimation(video, ".m")
        @Assert(moves.name == "moves")
        @Assert(qwenTestNear(moves.duration, 1.0))
        let spin = reviewFindAnimation(video, ".s")
        @Assert(spin.name == "spin")
        @Assert(qwenTestNear(spin.duration, 1.0))
        @Assert(qwenTestNear(spin.iterationCount, 2.0))
    }

    /** #17 支持属性应用与未支持属性/未匹配选择器/缺失规则告警。 */
    @TestCase
    public func keyframePropertiesAndWarnings(): Unit {
        let style = "@keyframes a { from { font-size: 10px; visibility: hidden; foo-prop: 1; } to { font-size: 20px; visibility: visible; } } " +
            ".x { animation: a 1s linear; } " +
            ".missing { animation: a 1s linear; } " +
            ".y { animation: nope 1s linear; }"
        let body = "<rect class=\"x\" width=\"1\" height=\"1\"/>"
        let video = CodeVideo(SvgParser.parse(reviewCssDoc(style, body)))
        let warnings = video.warnings()
        @Assert(reviewWarningsContain(warnings, "foo-prop"))
        @Assert(reviewWarningsContain(warnings, ".missing"))
        @Assert(reviewWarningsContain(warnings, "nope"))
        let warningCount = warnings.size
        let frame = video.sample(0.5)
        let rect = frame.elementsByTag("rect")[0]
        @Assert(rect.attr("font-size").getOrThrow() == "15px")
        @Assert(rect.attr("visibility").getOrThrow() == "hidden")
        let again = video.sample(0.5)
        @Assert(video.warnings().size == warningCount)
        @Assert(writeSvgString(again) == writeSvgString(frame))
    }

    /** #15 带单位数值插值。 */
    @TestCase
    public func numericInterpolationUnits(): Unit {
        let style = "@keyframes px { from { stroke-width: 2px; } to { stroke-width: 4px; } } " +
            "@keyframes mixed { from { stroke-width: 2em; } to { stroke-width: 4px; } } " +
            ".p { animation: px 1s linear; } " +
            ".m { animation: mixed 1s linear forwards; }"
        let body = "<rect class=\"p\" width=\"1\" height=\"1\"/><rect class=\"m\" width=\"1\" height=\"1\"/>"
        let video = CodeVideo(SvgParser.parse(reviewCssDoc(style, body)))
        let mid = video.sample(0.5).elementsByTag("rect")
        @Assert(mid[0].attr("stroke-width").getOrThrow() == "3px")
        @Assert(mid[1].attr("stroke-width").getOrThrow() == "2em")
        let end = video.sample(1.0).elementsByTag("rect")
        @Assert(end[1].attr("stroke-width").getOrThrow() == "4px")
    }

    /** #14 仅无限 SMIL 动画时 duration 为正无穷。 */
    @TestCase
    public func infiniteSmilDuration(): Unit {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\">" +
            "<rect width=\"5\" height=\"5\">" +
            "<animateTransform attributeName=\"transform\" type=\"translate\" from=\"0 0\" to=\"10 0\" dur=\"1s\" repeatCount=\"indefinite\"/>" +
            "</rect></svg>"
        let video = CodeVideo(SvgParser.parse(svg))
        @Assert(video.duration().isInf() && video.duration() > 0.0)
    }

    /** #18 采样时间与迭代/时长边界，不抛算术异常。 */
    @TestCase
    public func sampleAndIterationBounds(): Unit {
        let infiniteStyle = "@keyframes a { from { opacity: 0; } to { opacity: 1; } } .x { animation: a 1s linear infinite; }"
        let video = CodeVideo(SvgParser.parse(
            reviewCssDoc(infiniteStyle, "<rect class=\"x\" width=\"1\" height=\"1\"/>")
        ))
        @Assert(qwenTestExpectKind(
            {=> video.sample(1.0e19)},
            QwenSvgErrorKind.InvalidArgument
        ))
        @Assert(qwenTestExpectKind(
            {=> video.sample(-1.0)},
            QwenSvgErrorKind.InvalidArgument
        ))
        let hugeIter = "@keyframes a { from { opacity: 0; } to { opacity: 1; } } " +
            ".x { animation-name: a; animation-duration: 1s; animation-iteration-count: 1e300; }"
        @Assert(qwenTestExpectKind(
            {=> CodeVideo(SvgParser.parse(reviewCssDoc(hugeIter, "<rect class=\"x\" width=\"1\" height=\"1\"/>")))},
            QwenSvgErrorKind.InvalidAnimation
        ))
        let hugeDuration = "@keyframes a { from { opacity: 0; } to { opacity: 1; } } " +
            ".x { animation-name: a; animation-duration: 1e10s; }"
        @Assert(qwenTestExpectKind(
            {=> CodeVideo(SvgParser.parse(reviewCssDoc(hugeDuration, "<rect class=\"x\" width=\"1\" height=\"1\"/>")))},
            QwenSvgErrorKind.InvalidAnimation
        ))
        let tinyDuration = "@keyframes a { from { opacity: 0; } to { opacity: 1; } } " +
            ".x { animation-name: a; animation-duration: 1e-10s; }"
        @Assert(qwenTestExpectKind(
            {=> CodeVideo(SvgParser.parse(reviewCssDoc(tinyDuration, "<rect class=\"x\" width=\"1\" height=\"1\"/>")))},
            QwenSvgErrorKind.InvalidAnimation
        ))
    }

    /** #20 重复/并发采样不共享可变 timeline 状态。 */
    @TestCase
    public func repeatedAndConcurrentSampling(): Unit {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\">" +
            "<style>@keyframes a { from { opacity: 0; } to { opacity: 1; } } .x { animation: a 1s linear 2; }</style>" +
            "<rect class=\"x\" width=\"5\" height=\"5\">" +
            "<animateTransform attributeName=\"transform\" type=\"translate\" values=\"0 0;10 0\" keyTimes=\"0;0.25;1\" dur=\"1s\" repeatCount=\"indefinite\"/>" +
            "</rect></svg>"
        let video = CodeVideo(SvgParser.parse(svg))
        let baselineWarnings = video.warnings().size
        let first = writeSvgString(video.sample(0.5))
        for (_ in 0..30) {
            @Assert(writeSvgString(video.sample(0.5)) == first)
        }
        @Assert(video.warnings().size == baselineWarnings)
        let futures = ArrayList<Future<Bool>>()
        for (_ in 0..4) {
            let f = spawn { =>
                var ok = true
                for (_ in 0..10) {
                    if (writeSvgString(video.sample(0.5)) != first) {
                        ok = false
                    }
                }
                ok
            }
            futures.add(f)
        }
        for (f in futures) {
            @Assert(f.get())
        }
        @Assert(video.warnings().size == baselineWarnings)
    }
}
