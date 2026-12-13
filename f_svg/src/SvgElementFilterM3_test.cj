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
import std.unittest.*
import std.unittest.testmacro.*

private func elementFilterDoc(body: String): SvgDocument {
    SvgParser.parse(
        StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"60\" height=\"40\">")
            .append("<defs>")
            .append("<filter id=\"shift\" filterUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\" ")
            .append("width=\"60\" height=\"40\"><feOffset dx=\"5\" dy=\"0\"/></filter>")
            .append("<filter id=\"shift3\" filterUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\" ")
            .append("width=\"60\" height=\"40\"><feOffset dx=\"3\" dy=\"0\"/></filter>")
            .append("<filter id=\"blur\" filterUnits=\"userSpaceOnUse\" x=\"0\" y=\"0\" ")
            .append("width=\"60\" height=\"40\"><feGaussianBlur stdDeviation=\"1.5\"/></filter>")
            .append("</defs>")
            .append(body)
            .append("</svg>")
            .toString()
    )
}

private func renderSvg(body: String): SvgBitmap {
    SvgRenderer(options: SvgRenderOptions(samplesPerPixel: 1)).render(elementFilterDoc(body))
}

@Test
public class SvgElementFilterM3_test {
    /** 组 filter 与把同一 filter 写在子元素上输出一致。 */
    @TestCase
    public func groupFilterApplies(): Unit {
        let grouped = renderSvg(
            StringGenerator("<g filter=\"url(#shift)\"><rect x=\"10\" y=\"10\" width=\"10\" height=\"10\" ")
                .append("fill=\"red\"/></g>")
                .toString()
        )
        let element = renderSvg(
            StringGenerator("<rect x=\"10\" y=\"10\" width=\"10\" height=\"10\" fill=\"red\" ")
                .append("filter=\"url(#shift)\"/>")
                .toString()
        )
        @Assert(grouped.pixels == element.pixels)
        @Assert(colorNear(grouped.pixel(20, 15), SvgColor.fromRgb(255, 0, 0)))
        @Assert(grouped.pixel(12, 15).alpha == 0.0)
    }

    /** 填充 + 描边作为一个图层只滤镜一次。 */
    @TestCase
    public func fillAndStrokeFilteredOnce(): Unit {
        let body =
            StringGenerator("<rect x=\"10\" y=\"10\" width=\"20\" height=\"20\" fill=\"red\" ")
                .append("stroke=\"blue\" stroke-width=\"6\" filter=\"url(#blur)\"/>")
                .toString()
        let actual = renderSvg(body)
        let plainDocument = elementFilterDoc(
            StringGenerator("<rect x=\"10\" y=\"10\" width=\"20\" height=\"20\" fill=\"red\" ")
                .append("stroke=\"blue\" stroke-width=\"6\"/>")
                .toString()
        )
        let plain = SvgRenderer(options: SvgRenderOptions(samplesPerPixel: 1)).render(plainDocument)
        let filter = (findSvgElementById(Some(plainDocument.root), "blur").getOrThrow() as SvgFilter)
            .getOrThrow()
        let expected = SvgFilterRenderer().apply(
            filter,
            plain,
            SvgBounds(10.0, 10.0, 20.0, 20.0),
            SvgMatrix.identity,
            SvgRenderOptions(samplesPerPixel: 1)
        )
        @Assert(actual.pixels == expected.pixels)
    }

    /** marker 内容进入元素滤镜输入。 */
    @TestCase
    public func markerParticipatesInFilter(): Unit {
        let bitmap = renderSvg(
            StringGenerator("<defs><marker id=\"m\" markerWidth=\"6\" markerHeight=\"6\">")
                .append("<rect width=\"6\" height=\"6\" fill=\"red\"/></marker></defs>")
                .append("<path d=\"M 10 10 L 30 10\" stroke=\"black\" marker-end=\"url(#m)\" ")
                .append("filter=\"url(#shift)\"/>")
                .toString()
        )
        @Assert(colorNear(bitmap.pixel(38, 10), SvgColor.fromRgb(255, 0, 0)))
        @Assert(bitmap.pixel(31, 10).alpha == 0.0)
    }

    /** 组 filter 与子元素 filter 各自独立叠加。 */
    @TestCase
    public func groupAndChildFiltersStack(): Unit {
        let bitmap = renderSvg(
            StringGenerator("<g filter=\"url(#shift)\"><rect x=\"10\" y=\"10\" width=\"10\" height=\"10\" ")
                .append("fill=\"red\" filter=\"url(#shift3)\"/></g>")
                .toString()
        )
        @Assert(colorNear(bitmap.pixel(23, 15), SvgColor.fromRgb(255, 0, 0)))
        @Assert(bitmap.pixel(14, 15).alpha == 0.0)
    }

    /** 缺字文本带 filter 时仍按占位字形绘制，不因包围盒为空整段消失。 */
    @TestCase
    public func missingGlyphTextSurvivesFilter(): Unit {
        let registry = SvgFontRegistry()
        registry.register("Single", SingleGlyphFont())
        let renderer = SvgRenderer(
            options: SvgRenderOptions(samplesPerPixel: 1, fonts: Some(registry))
        )
        let bitmap = renderer.render(
            SvgParser.parse(
                StringGenerator("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"60\" height=\"40\">")
                    .append("<defs><filter id=\"f\"><feOffset dx=\"2\" dy=\"0\"/></filter></defs>")
                    .append("<text x=\"5\" y=\"20\" font-family=\"Single\" font-size=\"12\" ")
                    .append("fill=\"black\" filter=\"url(#f)\">AB</text></svg>")
                    .toString()
            )
        )
        var visible = false
        var index = 0
        while (index < bitmap.width * bitmap.height) {
            if (bitmap.pixels[index * 4 + 3] > 0) {
                visible = true
            }
            index++
        }
        @Assert(visible)
    }
}
