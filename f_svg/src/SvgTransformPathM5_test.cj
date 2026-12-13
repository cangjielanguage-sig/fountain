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
package fountain::f_svg

import fountain::f_base.StringGenerator
import std.collection.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class SvgTransformPathM5_test {
    /** clipPath 子元素的 transform-origin 与主渲染路径一致。 */
    @TestCase
    public func clipChildTransformOriginMatchesDirect(): Unit {
        let clipped = m5RenderSvg(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<defs><clipPath id=\"c\"><rect x=\"8\" y=\"8\" width=\"40\" height=\"16\" ")
                .append("transform=\"rotate(90)\" transform-origin=\"28 16\" transform-box=\"fill-box\"/>")
                .append("</clipPath></defs>")
                .append("<rect width=\"64\" height=\"64\" fill=\"red\" clip-path=\"url(#c)\"/></svg>")
                .toString()
        )
        let direct = m5RenderSvg(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<rect x=\"8\" y=\"8\" width=\"40\" height=\"16\" fill=\"red\" ")
                .append("transform=\"rotate(90)\" transform-origin=\"28 16\" transform-box=\"fill-box\"/></svg>")
                .toString()
        )
        @Assert(clipped.pixels == direct.pixels)
    }

    /** mask 子元素的 transform-origin 与主渲染路径一致。 */
    @TestCase
    public func maskChildTransformOriginMatchesDirect(): Unit {
        let masked = m5RenderSvg(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<defs><mask id=\"m\"><rect x=\"8\" y=\"8\" width=\"40\" height=\"16\" fill=\"white\" ")
                .append("transform=\"rotate(90)\" transform-origin=\"28 16\" transform-box=\"fill-box\"/>")
                .append("</mask></defs>")
                .append("<rect width=\"64\" height=\"64\" fill=\"red\" mask=\"url(#m)\"/></svg>")
                .toString()
        )
        let direct = m5RenderSvg(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<rect x=\"8\" y=\"8\" width=\"40\" height=\"16\" fill=\"red\" ")
                .append("transform=\"rotate(90)\" transform-origin=\"28 16\" transform-box=\"fill-box\"/></svg>")
                .toString()
        )
        @Assert(masked.pixels == direct.pixels)
    }

    /** `g` 的 fill-box 百分比原点按子内容包围盒计算。 */
    @TestCase
    public func groupFillBoxOrigin(): Unit {
        let grouped = m5RenderSvg(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<g transform=\"rotate(90)\" transform-origin=\"50% 50%\" transform-box=\"fill-box\">")
                .append("<rect x=\"10\" y=\"20\" width=\"20\" height=\"10\" fill=\"red\"/></g></svg>")
                .toString()
        )
        let direct = m5RenderSvg(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<rect x=\"10\" y=\"20\" width=\"20\" height=\"10\" fill=\"red\" ")
                .append("transform=\"rotate(90)\" transform-origin=\"50% 50%\" transform-box=\"fill-box\"/></svg>")
                .toString()
        )
        @Assert(grouped.pixels == direct.pixels)
    }

    /** getCTM 与同一元素在显示列表中的矩阵一致。 */
    @TestCase
    public func ctmMatchesRenderMatrix(): Unit {
        let document = SvgParser.parse(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<g transform=\"translate(3,4)\">")
                .append("<rect id=\"r\" x=\"10\" y=\"20\" width=\"20\" height=\"10\" transform=\"rotate(30)\" ")
                .append("transform-origin=\"50% 50%\" transform-box=\"fill-box\"/></g></svg>")
                .toString()
        )
        let element = document.elementById("r") ?? throw invalidValue("缺少矩形")
        let list = SvgRenderTreeBuilder().build(document)
        var rendered: ?SvgMatrix = None
        for (command in list.commands) {
            if (command.kind == SvgDisplayCommandKind.FillPath || command.kind == SvgDisplayCommandKind.StrokePath) {
                rendered = Some(command.matrix)
            }
        }
        let matrix = match (rendered) {
            case Some(value) => value
            case None => throw invalidValue("缺少绘制指令")
        }
        let ctm = element.getCTM()
        let left = ctm.apply(SvgPoint(17.0, 23.0))
        let right = matrix.apply(SvgPoint(17.0, 23.0))
        @Assert(m5PointNear(left, right.x, right.y))
    }

    /** marker 裁剪判定计入 transform-origin，避免漏裁剪。 */
    @TestCase
    public func markerTransformOriginKeepsClip(): Unit {
        let bitmap = m5RenderSvg(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\">")
                .append("<defs><marker id=\"m\" markerWidth=\"10\" markerHeight=\"10\" refX=\"0\" refY=\"0\" ")
                .append("markerUnits=\"userSpaceOnUse\" viewBox=\"0 0 10 10\">")
                .append("<rect width=\"2\" height=\"2\" fill=\"red\" transform=\"scale(2)\" ")
                .append("transform-origin=\"50% 50%\" transform-box=\"fill-box\"/></marker></defs>")
                .append("<path d=\"M20 20 L30 20\" stroke=\"none\" fill=\"none\" marker-start=\"url(#m)\"/></svg>")
                .toString()
        )
        @Assert(bitmap.pixel(21, 21).alpha > 0.5)
        @Assert(bitmap.pixel(19, 21).alpha == 0.0)
    }

    /** getCTM 对容器 fill-box 使用内容包围盒，与显示列表矩阵一致。 */
    @TestCase
    public func ctmContainerFillBoxMatchesRender(): Unit {
        let document = SvgParser.parse(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<g id=\"g\" opacity=\"0.5\" transform=\"rotate(30)\" ")
                .append("transform-origin=\"50% 50%\" transform-box=\"fill-box\">")
                .append("<rect x=\"10\" y=\"20\" width=\"20\" height=\"10\" fill=\"red\"/></g></svg>")
                .toString()
        )
        let group = document.elementById("g") ?? throw invalidValue("缺少组")
        let list = SvgRenderTreeBuilder().build(document)
        var rendered: ?SvgMatrix = None
        for (command in list.commands) {
            if (command.kind == SvgDisplayCommandKind.GroupBegin && command.tag == "g") {
                rendered = Some(command.matrix)
            }
        }
        let matrix = match (rendered) {
            case Some(value) => value
            case None => throw invalidValue("缺少组绘制指令")
        }
        let ctm = group.getCTM()
        let left = ctm.apply(SvgPoint(15.0, 22.0))
        let right = matrix.apply(SvgPoint(15.0, 22.0))
        @Assert(m5PointNear(left, right.x, right.y))
    }

    /** `screenCTM` 支持可选样式上下文，与 `ctm` 对齐。 */
    @TestCase
    public func screenCtmAcceptsStyles(): Unit {
        let document = SvgParser.parse(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"64\" height=\"64\">")
                .append("<rect id=\"r\" x=\"10\" y=\"20\" width=\"20\" height=\"10\" ")
                .append("transform=\"rotate(30)\" transform-origin=\"50% 50%\" transform-box=\"fill-box\"/></svg>")
                .toString()
        )
        let element = document.elementById("r") ?? throw invalidValue("缺少矩形")
        let tree = SvgStyleResolver().compute(document.root, mediaWidth: 64.0, mediaHeight: 64.0)
        let viewport = SvgViewportTransform(64.0, 64.0, SvgMatrix.identity, 1.0)
        let screen = SvgGeometry.screenCTM(element, viewport, styles: tree)
        let expected = SvgGeometry.ctm(
            element,
            styles: tree,
            viewportWidth: 64.0,
            viewportHeight: 64.0
        )
        let left = screen.apply(SvgPoint(17.0, 23.0))
        let right = expected.apply(SvgPoint(17.0, 23.0))
        @Assert(m5PointNear(left, right.x, right.y))
    }

    /** `screenCTM` 的 `view-box` 百分比原点使用显式视口尺寸。 */
    @TestCase
    public func screenCtmViewBoxOriginUsesViewport(): Unit {
        let document = SvgParser.parse(
            StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\">")
                .append("<rect id=\"r\" x=\"10\" y=\"20\" width=\"20\" height=\"10\" ")
                .append("transform=\"rotate(30)\" transform-origin=\"50% 50%\" transform-box=\"view-box\"/></svg>")
                .toString()
        )
        let element = document.elementById("r") ?? throw invalidValue("缺少矩形")
        let tree = SvgStyleResolver().compute(document.root, mediaWidth: 200.0, mediaHeight: 100.0)
        let viewport = SvgViewportTransform(200.0, 100.0, SvgMatrix.identity, 1.0)
        let screen = SvgGeometry.screenCTM(element, viewport, styles: tree)
        let expected = SvgGeometry.ctm(
            element,
            styles: tree,
            viewportWidth: 200.0,
            viewportHeight: 100.0
        )
        let left = screen.apply(SvgPoint(17.0, 23.0))
        let right = expected.apply(SvgPoint(17.0, 23.0))
        @Assert(m5PointNear(left, right.x, right.y))
    }
}
