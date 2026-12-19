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

private func cssDoc(style: String, body: String): String {
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"100\" height=\"100\"><style>${style}</style>${body}</svg>"
}

@Test
public class CssAnimation_test {
    /** 解析 @keyframes 与 animation 简写。 */
    @TestCase
    public func parsesKeyframesAndShorthand(): Unit {
        let style = "@keyframes slide { from { transform: translate(0px, 0px); } 50% { transform: translate(10px, 0px); } to { transform: translate(20px, 0px); } } .mover { animation: slide 2s linear infinite; }"
        let video = CodeVideo(SvgParser.parse(cssDoc(style, "<rect class=\"mover\" width=\"5\" height=\"5\"/>")))
        @Assert(video.keyframeNames().size == 1)
        @Assert(video.keyframeNames()[0] == "slide")
        let rules = video.keyframes()
        @Assert(rules[0].stops.size == 3)
        @Assert(qwenTestNear(rules[0].stops[0].offset, 0.0))
        @Assert(qwenTestNear(rules[0].stops[1].offset, 0.5))
        @Assert(qwenTestNear(rules[0].stops[2].offset, 1.0))
        @Assert(rules[0].stops[1].valueOf("transform").getOrThrow().contains("translate(10px, 0px)"))
        let animations = video.animations()
        @Assert(animations.size == 1)
        @Assert(animations[0].selector == ".mover")
        @Assert(animations[0].name == "slide")
        @Assert(qwenTestNear(animations[0].duration, 2.0))
        @Assert(qwenTestNear(animations[0].delay, 0.0))
        @Assert(animations[0].iterationCount.isInf())
        @Assert(animations[0].timingFunction == "linear")
    }

    /** 支持长写属性与多个逗号分隔关键帧偏移。 */
    @TestCase
    public func parsesLonghandAndMultiOffsets(): Unit {
        let style = "@keyframes pulse { 0%, 100% { opacity: 0; } 50% { opacity: 1; } } .p { animation-name: pulse; animation-duration: 500ms; animation-delay: 1s; animation-iteration-count: 3; animation-timing-function: ease-in; animation-fill-mode: forwards; }"
        let video = CodeVideo(SvgParser.parse(cssDoc(style, "<rect class=\"p\" width=\"5\" height=\"5\"/>")))
        let rule = video.keyframes()[0]
        @Assert(rule.stops.size == 3)
        @Assert(qwenTestNear(rule.stops[0].offset, 0.0))
        @Assert(qwenTestNear(rule.stops[1].offset, 0.5))
        @Assert(qwenTestNear(rule.stops[2].offset, 1.0))
        let animation = video.animations()[0]
        @Assert(qwenTestNear(animation.duration, 0.5))
        @Assert(qwenTestNear(animation.delay, 1.0))
        @Assert(qwenTestNear(animation.iterationCount, 3.0))
        @Assert(animation.timingFunction == "ease-in")
        @Assert(animation.fillMode == "forwards")
    }

    /** 非法偏移抛 InvalidAnimation。 */
    @TestCase
    public func invalidOffsetThrows(): Unit {
        let svg = cssDoc("@keyframes bad { 120% { opacity: 1; } }", "<rect width=\"1\" height=\"1\"/>")
        @Assert(qwenTestExpectKind({=> CodeVideo(SvgParser.parse(svg))}, QwenSvgErrorKind.InvalidAnimation))
    }

    /** 非法时间抛 InvalidAnimation。 */
    @TestCase
    public func invalidDurationThrows(): Unit {
        let svg = cssDoc(
            "@keyframes a { from { opacity: 0; } to { opacity: 1; } } .x { animation-name: a; animation-duration: abc; }",
            "<rect class=\"x\" width=\"1\" height=\"1\"/>"
        )
        @Assert(qwenTestExpectKind({=> CodeVideo(SvgParser.parse(svg))}, QwenSvgErrorKind.InvalidAnimation))
    }

    /** 未知关键字记录 warnings 而不失败。 */
    @TestCase
    public func unknownValuesWarn(): Unit {
        let svg = cssDoc(
            "@keyframes a { from { opacity: 0; } to { opacity: 1; } } .x { animation: a 1s; animation-fill-mode: sideways; }",
            "<rect class=\"x\" width=\"1\" height=\"1\"/>"
        )
        let video = CodeVideo(SvgParser.parse(svg))
        @Assert(video.warnings().size == 1)
        @Assert(video.animations().size == 1)
    }

    /** steps() 归一化与非法位置。 */
    @TestCase
    public func timingFunctions(): Unit {
        @Assert(normalizeTimingFunction("steps(1, end)") == "steps(1,end)")
        @Assert(normalizeTimingFunction("steps(2, start)") == "steps(2,start)")
        @Assert(normalizeTimingFunction("ease-in-out") == "ease-in-out")
        @Assert(qwenTestNear(applyTimingFunction("linear", 0.25), 0.25))
        @Assert(qwenTestNear(applyTimingFunction("steps(1,end)", 0.75), 0.0))
        @Assert(qwenTestNear(applyTimingFunction("steps(1,end)", 1.0), 1.0))
        @Assert(qwenTestNear(applyTimingFunction("steps(2,end)", 0.75), 0.5))
        @Assert(qwenTestNear(applyTimingFunction("steps(2,start)", 0.1), 0.5))
        @Assert(qwenTestNear(applyTimingFunction("steps(1,start)", 0.1), 1.0))
        @Assert(qwenTestExpectKind({=> normalizeTimingFunction("steps(0, end)")}, QwenSvgErrorKind.InvalidAnimation))
    }
}
