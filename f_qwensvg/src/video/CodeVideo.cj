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
import fountain::f_svg.*
import fountain::f_qwensvg.base.*

private func collectCssText(document: SvgDocument): String {
    let builder = StringBuilder()
    for (style in document.elementsByTag("style")) {
        builder.append(style.text())
        builder.append("\n")
    }
    builder.toString()
}

private func maxFloat64(a: Float64, b: Float64): Float64 {
    if (a.isInf() || b.isInf()) {
        return Float64.Inf
    }
    if (a > b) { a } else { b }
}

/** CodeVideo 语义视图：CSS `@keyframes` 与 SMIL 动画的统一采样。 */
public class CodeVideo {
    private let document: SvgDocument
    private let animationSet: CssAnimationSet
    private let smilDuration: Float64
    private let cssDuration: Float64

    protected init(document: SvgDocument) {
        this.document = document
        this.animationSet = CssAnimationSet.parse(collectCssText(document))
        let timeline = SvgTimeline(document)
        var smil = timeline.duration()
        for (info in timeline.animations()) {
            if (info.begin.isInf() || info.end.isInf()) {
                smil = Float64.Inf
            }
        }
        this.smilDuration = smil
        this.cssDuration = this.animationSet.totalDuration()
        this.animationSet.collectDocumentWarnings(document)
    }

    /** 全部 `@keyframes` 规则。 */
    public func keyframes(): ArrayList<CssKeyframesRule> {
        ArrayList<CssKeyframesRule>(this.animationSet.keyframeRules)
    }

    /** 全部 CSS 动画声明。 */
    public func animations(): ArrayList<CssAnimation> {
        ArrayList<CssAnimation>(this.animationSet.animations)
    }

    /** 已解析的关键帧规则名。 */
    public func keyframeNames(): ArrayList<String> {
        let names = ArrayList<String>()
        for (rule in this.animationSet.keyframeRules) {
            names.add(rule.name)
        }
        names
    }

    /** CSS 解析过程中的非致命告警。 */
    public func warnings(): ArrayList<String> {
        ArrayList<String>(this.animationSet.warnings)
    }

    /** 所有动画（含 SMIL）总时长的最大值；存在无限迭代或无限 SMIL 时为正无穷。 */
    public func duration(): Float64 {
        maxFloat64(this.cssDuration, this.smilDuration)
    }

    /** 求值给定时刻的动画并返回新的 SVG 文档；不修改原文档。 */
    public func sample(time: Float64): SvgDocument {
        if (time.isNaN() || time.isInf() || time < 0.0 || time > MAX_CSS_TIME_SECONDS) {
            throw qwenInvalidArgument("采样时间超出允许范围", path: "video.sample")
        }
        let snapshot = SvgTimeline(this.document).sample(time)
        this.animationSet.apply(snapshot, time)
        snapshot
    }

    /** 渲染指定时刻的帧为 PNG。 */
    public func renderFramePng(time: Float64, options!: SvgRenderOptions = SvgRenderOptions()): Array<Byte> {
        renderToPng(this.sample(time), options: options)
    }
}
