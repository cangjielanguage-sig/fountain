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

import std.collection.*
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

/** CodeImage 中一个可绘制形状的只读视图。 */
public class CodeImageShape {
    public let id: ?String
    public let tag: String
    public let fill: ?String
    public let stroke: ?String
    public let opacity: ?Float64
    public let usesGradient: Bool
    public let element: SvgElement

    internal init(element: SvgElement) {
        this.element = element
        this.id = element.attr("id")
        this.tag = element.tag
        this.fill = element.attr("fill")
        this.stroke = element.attr("stroke")
        this.opacity = match (element.attr("opacity")) {
            case Some(text) => qwenParseFloat(text)
            case None => None
        }
        this.usesGradient = isGradientPaint(this.fill) || isGradientPaint(this.stroke)
    }
}

private func isGradientPaint(paint: ?String): Bool {
    match (paint) {
        case Some(value) =>
            let trimmed = value.trimAscii()
            trimmed.startsWith("url(")
        case None => false
    }
}

private let QWEN_SHAPE_TAGS: Array<String> = ["path", "rect", "circle", "ellipse", "line", "polyline", "polygon"]

private func isShapeTag(tag: String): Bool {
    for (item in QWEN_SHAPE_TAGS) {
        if (item == tag) {
            return true
        }
    }
    false
}

/** CodeImage 语义视图：形状 / 分组 / 渐变索引，按 id 编辑与 PNG 渲染。 */
public class CodeImage {
    private let document: SvgDocument

    protected init(document: SvgDocument) {
        this.document = document
    }

    /** 按文档顺序返回所有可绘制形状。 */
    public func shapes(): ArrayList<CodeImageShape> {
        let result = ArrayList<CodeImageShape>()
        let elements = qwenCollectDescendants(
            this.document.root,
            {element => isShapeTag(element.tag) && !qwenInsideTag(element, "audio")},
            includeRoot: true
        )
        for (element in elements) {
            result.add(CodeImageShape(element))
        }
        result
    }

    /** 所有 `<g>` 分组（排除音频子树内）。 */
    public func groups(): ArrayList<SvgElement> {
        qwenCollectDescendants(
            this.document.root,
            {element => element.tag == "g" && !qwenInsideTag(element, "audio")}
        )
    }

    /** 所有线性 / 径向渐变，保持文档顺序。 */
    public func gradients(): ArrayList<SvgElement> {
        qwenCollectDescendants(
            this.document.root,
            {element => element.tag == "linearGradient" || element.tag == "radialGradient"}
        )
    }

    /** 所有 `<path>`（排除音频子树内）。 */
    public func paths(): ArrayList<SvgElement> {
        qwenCollectDescendants(
            this.document.root,
            {element => element.tag == "path" && !qwenInsideTag(element, "audio")}
        )
    }

    /** 按 id 查找元素。 */
    public func elementById(id: String): ?SvgElement {
        this.document.elementById(id)
    }

    /** 按 id 设置填充；找不到返回 false。 */
    public func setFill(id: String, paint: String): Bool {
        if (paint.trimAscii().isEmpty()) {
            throw qwenInvalidAttribute("fill 不能为空", path: "image.${id}.fill")
        }
        match (this.document.elementById(id)) {
            case Some(element) =>
                element.setAttr("fill", paint)
                true
            case None => false
        }
    }

    /** 按 id 设置透明度；越界或非有限数抛 InvalidAttribute，找不到返回 false。 */
    public func setOpacity(id: String, value: Float64): Bool {
        if (value.isNaN() || value.isInf() || value < 0.0 || value > 1.0) {
            throw qwenInvalidAttribute("opacity 必须在 [0, 1] 内", path: "image.${id}.opacity")
        }
        match (this.document.elementById(id)) {
            case Some(element) =>
                element.setAttr("opacity", qwenFormatNumber(value))
                true
            case None => false
        }
    }

    /** 按 id 设置 transform；找不到返回 false。 */
    public func setTransform(id: String, transform: String): Bool {
        match (this.document.elementById(id)) {
            case Some(element) =>
                element.setAttr("transform", transform)
                true
            case None => false
        }
    }

    /** 按指定宽高渲染为 PNG；输出确定。 */
    public func renderPng(width: Int64, height: Int64, background!: ?SvgColor = None): Array<Byte> {
        if (width <= 0 || height <= 0) {
            throw qwenInvalidArgument("渲染宽高必须为正，实际 ${width}×${height}", path: "image.render")
        }
        let options = SvgRenderOptions(width: width, height: height, background: background)
        renderToPng(this.document, options: options)
    }
}
