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
package fountain::f_qwensvg.image

import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

let CODE_IMAGE_SVG: String = """
<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32">
  <defs><linearGradient id="g1"><stop offset="0" stop-color="#fff"/></linearGradient></defs>
  <g id="obj"><path id="petal" d="M0 0L10 10" fill="url(#g1)"/></g>
  <rect id="glass" x="0" y="0" width="20" height="20" fill="#f00" opacity="0.5"/>
</svg>
"""

@Test
public class CodeImage_test {
    private func shapeById(image: CodeImage, id: String): CodeImageShape {
        for (shape in image.shapes()) {
            match (shape.id) {
                case Some(value) =>
                    if (value == id) {
                        return shape
                    }
                case None => ()
            }
        }
        throw QwenSvgException("找不到形状 ${id}")
    }

    /** 形状 / 分组 / 渐变索引。 */
    @TestCase
    public func indexesShapesGroupsGradients(): Unit {
        let image = CodeImage(SvgParser.parse(CODE_IMAGE_SVG))
        @Assert(image.shapes().size == 2)
        let path = this.shapeById(image, "petal")
        @Assert(path.tag == "path")
        @Assert(path.usesGradient)
        @Assert(path.fill.getOrThrow() == "url(#g1)")
        let rect = this.shapeById(image, "glass")
        @Assert(rect.tag == "rect")
        @Assert(!rect.usesGradient)
        @Assert(qwenTestNear(rect.opacity.getOrThrow(), 0.5))
        @Assert(image.groups().size == 1)
        @Assert(image.groups()[0].attr("id").getOrThrow() == "obj")
        @Assert(image.gradients().size == 1)
        @Assert(image.gradients()[0].attr("id").getOrThrow() == "g1")
        @Assert(image.paths().size == 1)
        @Assert(image.elementById("petal").isSome())
    }

    /** 按 id 修改填充 / 透明度 / 变换并反映到序列化。 */
    @TestCase
    public func editsById(): Unit {
        let document = SvgParser.parse(CODE_IMAGE_SVG)
        let image = CodeImage(document)
        @Assert(image.setFill("petal", "#8e6bbf"))
        @Assert(image.setOpacity("glass", 0.6))
        @Assert(image.setTransform("petal", "translate(2 3)"))
        let text = writeSvgString(document)
        @Assert(text.contains("fill=\"#8e6bbf\""))
        @Assert(text.contains("opacity=\"0.6\""))
        @Assert(text.contains("translate(2 3)"))
        @Assert(!image.setFill("missing", "red"))
        @Assert(!image.setOpacity("missing", 0.5))
        @Assert(!image.setTransform("missing", "scale(2)"))
    }

    /** 透明度越界抛 InvalidAttribute。 */
    @TestCase
    public func opacityOutOfRangeThrows(): Unit {
        let image = CodeImage(SvgParser.parse(CODE_IMAGE_SVG))
        @Assert(qwenTestExpectKind({=> image.setOpacity("glass", 1.5)}, QwenSvgErrorKind.InvalidAttribute))
        @Assert(qwenTestExpectKind({=> image.setOpacity("glass", -0.1)}, QwenSvgErrorKind.InvalidAttribute))
        @Assert(qwenTestExpectKind({=> image.setOpacity("glass", Float64.NaN)}, QwenSvgErrorKind.InvalidAttribute))
    }

    /** 渲染 PNG 且结果确定。 */
    @TestCase
    public func rendersPngDeterministically(): Unit {
        let image = CodeImage(SvgParser.parse(CODE_IMAGE_SVG))
        let first = image.renderPng(32, 32)
        let second = image.renderPng(32, 32)
        @Assert(qwenTestPNG(first))
        @Assert(first == second)
    }
}
