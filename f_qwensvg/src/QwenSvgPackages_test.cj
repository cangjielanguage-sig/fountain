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

import std.collection.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_qwensvg.base.*
import fountain::f_qwensvg.image.*
import fountain::f_qwensvg.language.*
import fountain::f_qwensvg.audio.*
import fountain::f_qwensvg.video.*

@Test
public class QwenSvgPackages_test {
    /** 公开类型可按子包路径显式导入，并与根包统一文档互通。 */
    @TestCase
    public func publicTypesResolveAcrossSubpackages(): Unit {
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\">" +
            "<style>@keyframes a { from { opacity: 0; } to { opacity: 1; } } .x { animation: a 1s linear; }</style>" +
            "<rect class=\"x\" width=\"2\" height=\"2\"/>" +
            "<text x=\"0\" y=\"5\">hi</text>" +
            "<audio data-sr=\"16000\" data-n=\"4\"></audio>" +
            "</svg>"
        let scene = QwenSvgDocument.parse(svg)
        let image: CodeImage = scene.image()
        let video: CodeVideo = scene.video()
        let language: CodeLanguage = scene.language()
        let audio: CodeAudio = scene.audios()[0]
        let summary: QwenSvgSummary = scene.summary()
        let shape: CodeImageShape = image.shapes()[0]
        let rule: CssKeyframesRule = video.keyframes()[0]
        let animation: CssAnimation = video.animations()[0]
        let textItem: CodeLanguageText = language.texts()[0]
        let builder: AudioCodeBuilder = AudioCodeBuilder()
        let decodeOptions = AudioDecodeOptions()
        let encodeOptions = CodeAudioEncodeOptions()
        let error = QwenSvgException("路径拆分", kind: QwenSvgErrorKind.InvalidArgument, path: "packages")
        @Assert(shape.tag == "rect")
        @Assert(rule.stops.size == 2)
        @Assert(animation.name == "a")
        @Assert(textItem.content == "hi")
        @Assert(audio.frameCount() == 0)
        @Assert(builder.build().bandCount() == 0)
        @Assert(decodeOptions.peakLimit && encodeOptions.groupSize == 16)
        @Assert(summary.shapes == 1 && summary.keyframeRules == 1)
        @Assert(summary.texts == 1 && summary.audioElements == 1)
        @Assert(error.kind == QwenSvgErrorKind.InvalidArgument && error.path == "packages")
    }
}
