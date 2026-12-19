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
import std.fs.Path
import std.sync.Mutex
import fountain::f_svg.*

private let QWEN_SMIL_TAGS: Array<String> = ["animate", "animateTransform", "animateMotion", "set"]

private func isSmilTag(tag: String): Bool {
    for (item in QWEN_SMIL_TAGS) {
        if (item == tag) {
            return true
        }
    }
    false
}

/** Qwen-SVG 统一文档：一份 SVG 同时提供四类代码视图与摘要。 */
public class QwenSvgDocument {
    private let document: SvgDocument
    private var imageView: ?CodeImage = None
    private var videoView: ?CodeVideo = None
    private var languageView: ?CodeLanguage = None
    private let viewLock = Mutex()

    private init(document: SvgDocument) {
        this.document = document
    }

    /** 解析 SVG 文本；非法 XML / SVG 包装为 ParseError。 */
    public static func parse(text: String): QwenSvgDocument {
        try {
            QwenSvgDocument(SvgParser.parse(text))
        } catch (error: SvgException) {
            throw QwenSvgException(error.message, kind: QwenSvgErrorKind.ParseError, path: "document.parse")
        }
    }

    /** 解析 SVG 字节；非法 XML / SVG 包装为 ParseError。 */
    public static func parse(bytes: Array<Byte>): QwenSvgDocument {
        try {
            QwenSvgDocument(SvgParser.parse(bytes))
        } catch (error: SvgException) {
            throw QwenSvgException(error.message, kind: QwenSvgErrorKind.ParseError, path: "document.parse")
        }
    }

    /** 解析 SVG 文件；非法 XML / SVG 包装为 ParseError。 */
    public static func parse(path: Path): QwenSvgDocument {
        try {
            QwenSvgDocument(SvgParser.parse(path))
        } catch (error: SvgException) {
            throw QwenSvgException(error.message, kind: QwenSvgErrorKind.ParseError, path: "document.parse")
        }
    }

    /** 底层 `f_svg` 文档对象。 */
    public func svgDocument(): SvgDocument {
        this.document
    }

    public func image(): CodeImage {
        synchronized(this.viewLock) {
            match (this.imageView) {
                case Some(_) => ()
                case None => this.imageView = Some(CodeImage(this.document))
            }
        }
        this.imageView.getOrThrow()
    }

    public func video(): CodeVideo {
        synchronized(this.viewLock) {
            match (this.videoView) {
                case Some(_) => ()
                case None => this.videoView = Some(CodeVideo(this.document))
            }
        }
        this.videoView.getOrThrow()
    }

    public func language(): CodeLanguage {
        synchronized(this.viewLock) {
            match (this.languageView) {
                case Some(_) => ()
                case None => this.languageView = Some(CodeLanguage(this.document))
            }
        }
        this.languageView.getOrThrow()
    }

    /** 所有 `<audio>` 视图。 */
    public func audios(): ArrayList<CodeAudio> {
        CodeAudio.fromDocument(this.document)
    }

    /** 首个 `<audio>`；不存在时返回 None。 */
    public func audio(): ?CodeAudio {
        let list = this.audios()
        if (list.isEmpty()) {
            None
        } else {
            Some(list[0])
        }
    }

    /** 文档摘要计数。 */
    public func summary(): QwenSvgSummary {
        let image = this.image()
        let language = this.language()
        let video = this.video()
        let audios = this.audios()
        var cosineFrames: Int64 = 0
        var bands: Int64 = 0
        for (audio in audios) {
            cosineFrames += audio.frameCount()
            bands += audio.bandCount()
        }
        var smilCount: Int64 = 0
        for (element in qwenCollectDescendants(
            this.document.root,
            {item => isSmilTag(item.tag) && !qwenInsideTag(item, "audio")},
            includeRoot: true
        )) {
            smilCount++
        }
        QwenSvgSummary(
            shapes: image.shapes().size,
            groups: image.groups().size,
            gradients: image.gradients().size,
            animations: smilCount,
            keyframeRules: video.keyframes().size,
            texts: language.texts().size,
            glyphs: language.glyphs().size,
            audioElements: audios.size,
            cosineFrames: cosineFrames,
            bands: bands
        )
    }

    /** 序列化为 SVG 文本。 */
    public func toSvg(): String {
        writeSvgString(this.document)
    }

    /** 按时刻渲染合并动画帧为 PNG。 */
    public func renderFramePng(
        time: Float64,
        options!: SvgRenderOptions = SvgRenderOptions()
    ): Array<Byte> {
        this.video().renderFramePng(time, options: options)
    }
}
