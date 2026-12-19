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

import std.collection.*
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

/** CodeLanguage 中一个 `<text>` 排版元素的只读视图。 */
public class CodeLanguageText {
    public let content: String
    public let x: Float64
    public let y: Float64
    public let fontSize: Float64
    public let fontFamily: ?String
    public let letterSpacing: ?Float64
    public let fill: ?String
    public let element: SvgElement

    internal init(element: SvgElement) {
        this.element = element
        this.content = element.text()
        this.x = match (element.attr("x")) {
            case Some(text) => qwenFirstNumber(text)
            case None => 0.0
        }
        this.y = match (element.attr("y")) {
            case Some(text) => qwenFirstNumber(text)
            case None => 0.0
        }
        this.fontSize = match (element.attr("font-size")) {
            case Some(text) => qwenFirstNumber(text)
            case None => 0.0
        }
        this.fontFamily = match (element.attr("font-family")) {
            case Some(text) => Some(text)
            case None => None
        }
        this.letterSpacing = match (element.attr("letter-spacing")) {
            case Some(text) => qwenParseNumberStripUnit(text)
            case None => None
        }
        this.fill = match (element.attr("fill")) {
            case Some(text) => Some(text)
            case None => None
        }
    }
}

/** 书法字形的一条笔顺轨迹（`median` 路径）。 */
public class CodeLanguageStroke {
    public let order: Int64
    public let path: String
    public let width: ?Float64
    public let region: ?String
    public let element: SvgElement

    internal init(order: Int64, element: SvgElement) {
        this.order = order
        this.element = element
        this.path = element.attr("d") ?? ""
        this.width = match (element.attr("data-width")) {
            case Some(text) => qwenParseFloat(text)
            case None => None
        }
        this.region = match (element.attr("data-region")) {
            case Some(text) => Some(text)
            case None => None
        }
    }
}

internal class CodeLanguageStrokeEntry {
    let order: Int64
    let index: Int64
    let stroke: CodeLanguageStroke

    init(order: Int64, index: Int64, stroke: CodeLanguageStroke) {
        this.order = order
        this.index = index
        this.stroke = stroke
    }
}

/** 书法字形：`data-glyph` 分组及其轮廓 / 笔顺。 */
public class CodeLanguageGlyph {
    public let id: ?String
    public let character: String
    public let transform: ?String
    private let inkElement: ?SvgElement
    private let strokeList: ArrayList<CodeLanguageStroke>

    internal init(
        id: ?String,
        character: String,
        transform: ?String,
        inkElement: ?SvgElement,
        strokeList: ArrayList<CodeLanguageStroke>
    ) {
        this.id = id
        this.character = character
        this.transform = transform
        this.inkElement = inkElement
        this.strokeList = strokeList
    }

    /** `class` 含 `ink` 的轮廓路径数据；不存在返回 None。 */
    public func inkPath(): ?String {
        match (this.inkElement) {
            case Some(element) => Some(element.attr("d") ?? "")
            case None => None
        }
    }

    /** 按 `data-order` 升序排列的笔顺轨迹。 */
    public func strokes(): ArrayList<CodeLanguageStroke> {
        ArrayList<CodeLanguageStroke>(this.strokeList)
    }

    /** 轮廓路径元素。 */
    public func inkElementOrNone(): ?SvgElement {
        this.inkElement
    }
}

/** CodeLanguage 语义视图：排版文本与书法字形。 */
public class CodeLanguage {
    private let document: SvgDocument

    protected init(document: SvgDocument) {
        this.document = document
    }

    /** 按文档顺序提取 `<text>`。 */
    public func texts(): ArrayList<CodeLanguageText> {
        let result = ArrayList<CodeLanguageText>()
        let elements = qwenCollectDescendants(
            this.document.root,
            {element => element.tag == "text" && !qwenInsideTag(element, "audio")},
            includeRoot: true
        )
        for (element in elements) {
            result.add(CodeLanguageText(element))
        }
        result
    }

    /** 提取带 `data-glyph` 或 `data-text` 的字形分组。 */
    public func glyphs(): ArrayList<CodeLanguageGlyph> {
        let result = ArrayList<CodeLanguageGlyph>()
        let groups = qwenCollectDescendants(
            this.document.root,
            {element =>
                element.tag == "g" && !qwenInsideTag(element, "audio") &&
                (element.attr("data-glyph").isSome() || element.attr("data-text").isSome())
            },
            includeRoot: true
        )
        for (group in groups) {
            let character = group.attr("data-glyph") ?? group.attr("data-text") ?? ""
            var inkElement: ?SvgElement = None
            let entries = ArrayList<CodeLanguageStrokeEntry>()
            let descendants = qwenCollectDescendants(
                group,
                {element => element.tag == "path"}
            )
            var index: Int64 = 0
            for (element in descendants) {
                if (qwenHasClassToken(element, "ink") && inkElement.isNone()) {
                    inkElement = Some(element)
                } else if (qwenHasClassToken(element, "median")) {
                    let order = match (element.attr("data-order")) {
                        case Some(text) => match (qwenParseInt(text)) {
                            case Some(value) => value
                            case None => Int64.Max
                        }
                        case None => Int64.Max
                    }
                    entries.add(CodeLanguageStrokeEntry(order, index, CodeLanguageStroke(order, element)))
                }
                index++
            }
            stableSortStrokeEntries(entries)
            let strokes = ArrayList<CodeLanguageStroke>()
            for (entry in entries) {
                strokes.add(entry.stroke)
            }
            result.add(
                CodeLanguageGlyph(
                    group.attr("id"),
                    character,
                    group.attr("transform"),
                    inkElement,
                    strokes
                )
            )
        }
        result
    }

    /** 按字符查找首个匹配字形。 */
    public func glyphByCharacter(ch: String): ?CodeLanguageGlyph {
        for (glyph in this.glyphs()) {
            if (glyph.character == ch) {
                return Some(glyph)
            }
        }
        None
    }

    /** 按分组 id 查找字形。 */
    public func glyphById(id: String): ?CodeLanguageGlyph {
        for (glyph in this.glyphs()) {
            match (glyph.id) {
                case Some(value) =>
                    if (value == id) {
                        return Some(glyph)
                    }
                case None => ()
            }
        }
        None
    }

    /** 改写第 `index` 个 `<text>` 的文本内容；越界返回 false。 */
    public func setContent(index: Int64, content: String): Bool {
        if (index < 0) {
            return false
        }
        let elements = qwenCollectDescendants(
            this.document.root,
            {element => element.tag == "text" && !qwenInsideTag(element, "audio")},
            includeRoot: true
        )
        if (index >= elements.size) {
            return false
        }
        let element = elements[index]
        while (!element.children.isEmpty()) {
            element.removeChild(element.children[0])
        }
        element.appendText(content)
        true
    }

    /** 为指定字形输出按笔顺包含各轨迹路径的 SVG 指引；缺失或没有轨迹返回 None。 */
    public func strokeGuideSvg(glyphId: String): ?String {
        let glyph = match (this.glyphById(glyphId)) {
            case Some(value) => value
            case None => return None
        }
        let strokes = glyph.strokes()
        if (strokes.isEmpty()) {
            return None
        }
        let builder = StringBuilder()
        builder.append("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"200\" viewBox=\"0 0 200 200\">")
        for (stroke in strokes) {
            builder.append("<path class=\"median\" data-order=\"")
            builder.append(stroke.order)
            builder.append("\" d=\"")
            builder.append(qwenEscapeXmlAttr(stroke.path))
            builder.append("\" fill=\"none\" stroke=\"#202936\" stroke-width=\"2\"/>")
        }
        builder.append("</svg>")
        builder.toString()
    }
}

private func stableSortStrokeEntries(entries: ArrayList<CodeLanguageStrokeEntry>): Unit {
    var i = 0
    while (i < entries.size) {
        var j = i
        while (j > 0) {
            let left = entries[j - 1]
            let right = entries[j]
            let swap = left.order > right.order || (left.order == right.order && left.index > right.index)
            if (!swap) {
                break
            }
            entries[j - 1] = right
            entries[j] = left
            j--
        }
        i++
    }
}
