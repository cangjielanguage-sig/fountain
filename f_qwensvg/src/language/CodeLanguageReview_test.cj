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
import std.collection.*
import fountain::f_svg.*
import fountain::f_qwensvg.image.*

@Test
public class CodeLanguageReview_test {
    /** #13 笔顺指引输出必须转义 XML 属性特殊字符。 */
    @TestCase
    public func strokeGuideEscapesXml(): Unit {
        let dangerous = "M0 0L1 1\" /><script>alert(1)</script>&<>'"
        let encoded = "M0 0L1 1&quot; /&gt;&lt;script&gt;alert(1)&lt;/script&gt;&amp;&lt;&gt;&apos;"
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"20\" height=\"20\">" +
            "<g id=\"g1\" data-glyph=\"x\">" +
            "<path class=\"ink\" d=\"M0 0L1 1\"/>" +
            "<path class=\"median\" data-order=\"1\" d=\"${encoded}\"/>" +
            "</g></svg>"
        let guide = CodeLanguage(SvgParser.parse(svg)).strokeGuideSvg("g1").getOrThrow()
        @Assert(!guide.contains("\" /><script>"))
        @Assert(guide.contains("&quot;") || guide.contains("&amp;"))
        let wrapped = "<svg xmlns=\"http://www.w3.org/2000/svg\">${guide}</svg>"
        let reparsed = CodeImage(SvgParser.parse(wrapped))
        let paths = reparsed.paths()
        @Assert(paths.size == 1)
        @Assert(paths[0].attr("d").getOrThrow() == dangerous)
    }
}
