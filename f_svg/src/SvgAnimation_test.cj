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
import std.math.*
import fountain::f_base.*
import std.unittest.*
import std.unittest.testmacro.*

internal func animationDoc(body: String): SvgDocument {
    SvgParser.parse('<svg xmlns="http://www.w3.org/2000/svg">${body}</svg>')
}

internal func sampleAttribute(document: SvgDocument, time: Float64, id: String, name: String): String {
    let snapshot = SvgTimeline(document).sample(time)
    match (snapshot.elementById(id)) {
        case Some(element) => element.attr(name) ?? "<missing>"
        case None => "<missing-element>"
    }
}

internal func numericListOf(text: String): Array<Float64> {
    tryParseSvgNumberArray(text.replace(",", " ")) ?? Array<Float64>()
}

internal func sampleTransformMatrix(document: SvgDocument, time: Float64, id: String): SvgMatrix {
    let text = sampleAttribute(document, time, id, "transform")
    if (text == "<missing>" || text == "<missing-element>") {
        return SvgMatrix.identity
    }
    match (tryParseSvgTransform(text)) {
        case Some(transform) => transform.toMatrix()
        case None => SvgMatrix.identity
    }
}

@Test
public class SvgAnimation_test {
    /** 四类动画识别与缺失属性 warning。 */
    @TestCase
    public func animationKindsAndWarnings(): Unit {
        let document = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="2s"/>')
                .append('<animateTransform attributeName="transform" type="translate" from="0 0" to="10 0" dur="2s"/>')
                .append('<animateMotion path="M0 0 L10 0" dur="2s"/>')
                .append('<set attributeName="fill" to="red" dur="1s"/>')
                .append('</rect>')
                .toString()
        )
        let timeline = SvgTimeline(document)
        let animations = timeline.animations()
        @Assert(animations.size == 4)
        @Assert(animations[0].kind == SvgAnimationKind.Animate)
        @Assert(animations[1].kind == SvgAnimationKind.AnimateTransform)
        @Assert(animations[2].kind == SvgAnimationKind.AnimateMotion)
        @Assert(animations[3].kind == SvgAnimationKind.Set)

        let missing = animationDoc(
            StringGenerator('<rect width="10" height="10">')
                .append('<animate from="0" to="10" dur="1s"/>')
                .append('<animateTransform from="0 0" to="1 1" dur="1s"/>')
                .append('<animateMotion dur="1s"/>')
                .append('</rect>')
                .toString()
        )
        let missingTimeline = SvgTimeline(missing)
        @Assert(missingTimeline.warnings.size >= 3)
        @Assert(missingTimeline.animations().size == 0)
        @Assert(near(missingTimeline.duration(), 0.0))
        @Assert(missingTimeline.sample(0.5).toString() == missing.toString())

        let missingType = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animateTransform attributeName="transform" dur="1s"/></rect>')
                .toString()
        )
        let missingTypeTimeline = SvgTimeline(missingType)
        @Assert(missingTypeTimeline.animations().size == 0)
        @Assert(missingTypeTimeline.warnings.size >= 1)
    }

    /** 时间解析：s / ms / indefinite / id.begin / id.end / 事件型。 */
    @TestCase
    public func timeParsing(): Unit {
        let document = animationDoc(
            StringGenerator('<rect width="10" height="10">')
                .append('<animate id="a" attributeName="x" from="0" to="10" dur="2s"/>')
                .append('<animate id="b" attributeName="y" from="0" to="10" begin="a.begin" dur="1s"/>')
                .append('<animate id="c" attributeName="width" from="0" to="10" begin="a.end" dur="500ms"/>')
                .append('<animate id="d" attributeName="height" from="0" to="10" begin="indefinite" dur="1s"/>')
                .append('<animate id="e" attributeName="opacity" from="0" to="1" begin="click" dur="1s"/>')
                .append('</rect>')
                .toString()
        )
        let timeline = SvgTimeline(document)
        let animations = timeline.animations()
        @Assert(near(animations[0].begin, 0.0) && near(animations[0].end, 2.0))
        @Assert(near(animations[1].begin, 0.0) && near(animations[1].end, 1.0))
        @Assert(near(animations[2].begin, 2.0))
        @Assert(near(animations[2].end, 2.5))
        @Assert(animations[3].begin.isInf())
        @Assert(near(timeline.duration(), 2.5))
        @Assert(timeline.warnings.size >= 1)
    }

    /** repeatCount、repeatDur、fill remove / freeze。 */
    @TestCase
    public func repeatAndFill(): Unit {
        let frozen = animationDoc(
            StringGenerator('<rect id="r" x="99" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="1s" repeatCount="2.5" fill="freeze"/>')
                .append('</rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(frozen, 0.5, "r", "x"))), 5.0))
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(frozen, 1.5, "r", "x"))), 5.0))
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(frozen, 2.4, "r", "x"))), 4.0))
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(frozen, 2.6, "r", "x"))), 10.0))

        let removed = animationDoc(
            StringGenerator('<rect id="r" x="99" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="1s" repeatCount="2.5"/>')
                .append('</rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(removed, 2.6, "r", "x"))), 99.0))

        let repeatDurDocument = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="1s" repeatCount="10" repeatDur="1.5s" fill="freeze"/>')
                .append('</rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(repeatDurDocument, 1.2, "r", "x"))), 2.0))
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(repeatDurDocument, 1.6, "r", "x"))), 10.0))
    }

    /** animateTransform 五种 type 与 additive=sum。 */
    @TestCase
    public func animateTransforms(): Unit {
        for (kind in ["translate", "scale", "rotate", "skewX", "skewY"]) {
            let from = match (kind) {
                case "translate" => "0 0"
                case "scale" => "1 1"
                case "rotate" => "0"
                case "skewX" => "0"
                case _ => "0"
            }
            let to = match (kind) {
                case "translate" => "10 20"
                case "scale" => "2 3"
                case "rotate" => "90"
                case "skewX" => "45"
                case _ => "45"
            }
            let document = animationDoc(
                StringGenerator('<rect id="r" width="10" height="10">')
                    .append('<animateTransform type="')
                    .append(kind)
                    .append('" from="')
                    .append(from)
                    .append('" to="')
                    .append(to)
                    .append('" dur="2s" fill="freeze"/></rect>')
                    .toString()
            )
            let matrix = sampleTransformMatrix(document, 1.0, "r")
            if (kind == "translate") {
                @Assert(near(matrix.e, 5.0) && near(matrix.f, 10.0))
            } else if (kind == "scale") {
                @Assert(near(matrix.a, 1.5) && near(matrix.d, 2.0))
            } else if (kind == "rotate") {
                @Assert(near(matrix.a, cos(45.0 * 3.141592653589793 / 180.0)))
            } else if (kind == "skewX") {
                @Assert(near(matrix.c, tan(22.5 * 3.141592653589793 / 180.0)))
            } else {
                @Assert(near(matrix.b, tan(22.5 * 3.141592653589793 / 180.0)))
            }
        }

        let additive = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10" transform="translate(100 0)">')
                .append('<animateTransform type="translate" from="0 0" to="10 0" dur="2s" additive="sum" fill="freeze"/>')
                .append('</rect>')
                .toString()
        )
        let additiveMatrix = sampleTransformMatrix(additive, 1.0, "r")
        @Assert(near(additiveMatrix.e, 105.0))
    }

    /** animateMotion：直线、rotate auto / 角度。 */
    @TestCase
    public func animateMotion(): Unit {
        let line = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animateMotion path="M0 0 L10 0" dur="2s" fill="freeze"/></rect>')
                .toString()
        )
        let lineMatrix = sampleTransformMatrix(line, 1.0, "r")
        @Assert(near(lineMatrix.e, 5.0) && near(lineMatrix.f, 0.0))

        let diagonal = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animateMotion path="M0 0 L10 10" dur="2s" rotate="auto" fill="freeze"/></rect>')
                .toString()
        )
        let diagonalMatrix = sampleTransformMatrix(diagonal, 1.0, "r")
        @Assert(near(diagonalMatrix.e, 5.0) && near(diagonalMatrix.f, 5.0))
        @Assert(near(diagonalMatrix.a, cos(45.0 * 3.141592653589793 / 180.0)))

        let fixedRotation = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animateMotion path="M0 0 L10 0" dur="2s" rotate="90" fill="freeze"/></rect>')
                .toString()
        )
        let fixedMatrix = sampleTransformMatrix(fixedRotation, 1.0, "r")
        @Assert(near(fixedMatrix.a, 0.0))
        @Assert(near(fixedMatrix.b, 1.0))
    }

    /** calcMode=paced 按数值距离分配时间。 */
    @TestCase
    public func pacedInterpolation(): Unit {
        let middle = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" values="0;10;0" calcMode="paced" dur="1s" fill="freeze"/></rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(middle, 0.5, "r", "x"))), 10.0))

        let uneven = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" values="0;2;10" calcMode="paced" dur="1s" fill="freeze"/></rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(uneven, 0.5, "r", "x"))), 5.0))

        let linear = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" values="0;2;10" dur="1s" fill="freeze"/></rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(linear, 0.5, "r", "x"))), 2.0))
    }

    /** animateMotion：keyPoints 与 keyTimes 映射路径进度。 */
    @TestCase
    public func animateMotionKeyPoints(): Unit {
        let line = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animateMotion path="M0 0 L10 0" keyPoints="0;0.5" keyTimes="0;1" dur="1s" fill="freeze"/>')
                .append('</rect>')
                .toString()
        )
        let lineMatrix = sampleTransformMatrix(line, 0.5, "r")
        @Assert(near(lineMatrix.e, 2.5) && near(lineMatrix.f, 0.0))

        let curve = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animateMotion path="M0 0 C0 10 10 10 10 0" keyPoints="0;1" keyTimes="0;1" dur="1s" fill="freeze"/>')
                .append('</rect>')
                .toString()
        )
        let curveMatrix = sampleTransformMatrix(curve, 0.5, "r")
        @Assert(near(curveMatrix.e, 5.0))
        @Assert(curveMatrix.f > 0.0)

        let invalid = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animateMotion path="M0 0 L10 0" keyPoints="0;2;-1" dur="1s" fill="freeze"/></rect>')
                .toString()
        )
        let invalidTimeline = SvgTimeline(invalid)
        invalidTimeline.sample(0.5)
        @Assert(invalidTimeline.warnings.size >= 1)
    }

    /** keyTimes / keySplines 数量不符时回退并记 warning。 */
    @TestCase
    public func keyTimesAndSplinesWarnings(): Unit {
        let badKeyTimes = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" values="0;10;20" keyTimes="0;1" dur="1s" fill="freeze"/></rect>')
                .toString()
        )
        let keyTimesTimeline = SvgTimeline(badKeyTimes)
        keyTimesTimeline.sample(0.5)
        var keyTimesWarning = false
        for (warning in keyTimesTimeline.warnings) {
            if (warning.contains("keyTimes")) {
                keyTimesWarning = true
            }
        }
        @Assert(keyTimesWarning)

        let badSplines = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" values="0;10;20" calcMode="spline" keySplines="0 0 1 1" ')
                .append('dur="1s" fill="freeze"/></rect>')
                .toString()
        )
        let splineTimeline = SvgTimeline(badSplines)
        splineTimeline.sample(0.5)
        var splineWarning = false
        for (warning in splineTimeline.warnings) {
            if (warning.contains("keySplines")) {
                splineWarning = true
            }
        }
        @Assert(splineWarning)
    }

    /** duration / animations / 同元素多动画 / by / additive / accumulate。 */
    @TestCase
    public func timelineSemantics(): Unit {
        let overridden = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="2s"/>')
                .append('<animate attributeName="x" from="0" to="100" begin="1s" dur="2s"/>')
                .append('</rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(overridden, 0.5, "r", "x"))), 2.5))
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(overridden, 1.5, "r", "x"))), 25.0))

        let byDocument = animationDoc(
            StringGenerator('<rect id="r" x="5" width="10" height="10">')
                .append('<animate attributeName="x" by="10" dur="2s" fill="freeze"/></rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(byDocument, 1.0, "r", "x"))), 10.0))

        let additiveDocument = animationDoc(
            StringGenerator('<rect id="r" x="5" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="2s" additive="sum" fill="freeze"/></rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(additiveDocument, 1.0, "r", "x"))), 10.0))

        let accumulateDocument = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="1s" repeatCount="2" accumulate="sum" fill="freeze"/>')
                .append('</rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(accumulateDocument, 1.5, "r", "x"))), 15.0))
    }

    /** 无 id 的动画目标按结构路径定位，同名兄弟按序号区分。 */
    @TestCase
    public func targetWithoutId(): Unit {
        let document = animationDoc(
            StringGenerator('<rect width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="1s"/></rect>')
                .toString()
        )
        let snapshot = SvgTimeline(document).sample(0.5)
        let rects = snapshot.elementsByTag("rect")
        @Assert(rects.size == 1)
        @Assert(near(parseNumericAttribute(rects[0].attr("x")), 5.0))
        @Assert(document.elementsByTag("rect")[0].attr("x").isNone())

        let siblings = animationDoc(
            StringGenerator('<rect width="1" height="1"/>')
                .append('<rect width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="1s"/></rect>')
                .toString()
        )
        let siblingSnapshot = SvgTimeline(siblings).sample(0.5)
        let siblingRects = siblingSnapshot.elementsByTag("rect")
        @Assert(siblingRects.size == 2)
        @Assert(siblingRects[0].attr("x").isNone())
        @Assert(near(parseNumericAttribute(siblingRects[1].attr("x")), 5.0))
    }

    /** 同一元素多个动画按 begin 升序应用，后开始者覆盖先开始者。 */
    @TestCase
    public func beginOrdering(): Unit {
        let document = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="100" begin="1s" dur="2s"/>')
                .append('<animate attributeName="x" from="0" to="10" begin="0s" dur="2s"/>')
                .append('</rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(document, 1.5, "r", "x"))), 25.0))

        let sameBegin = animationDoc(
            StringGenerator('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="1s"/>')
                .append('<animate attributeName="x" from="0" to="20" dur="1s"/>')
                .append('</rect>')
                .toString()
        )
        @Assert(near(parseNumericAttribute(Some(sampleAttribute(sameBegin, 0.5, "r", "x"))), 10.0))
    }

    /** 数值列表插值、by、additive、accumulate 与长度不等补齐。 */
    @TestCase
    public func numericListInterpolation(): Unit {
        let document = animationDoc(
            StringGenerator('<rect id="r" points="0 0" width="10" height="10">')
                .append('<animate attributeName="points" from="0 0" to="10 20" dur="1s" fill="freeze"/></rect>')
                .toString()
        )
        let middle = numericListOf(sampleAttribute(document, 0.5, "r", "points"))
        @Assert(middle.size == 2)
        @Assert(near(middle[0], 5.0) && near(middle[1], 10.0))

        let byDocument = animationDoc(
            StringGenerator('<rect id="r" points="10 20" width="10" height="10">')
                .append('<animate attributeName="points" by="1 2" dur="2s" fill="freeze"/></rect>')
                .toString()
        )
        let byResult = numericListOf(sampleAttribute(byDocument, 2.0, "r", "points"))
        @Assert(byResult.size == 2)
        @Assert(near(byResult[0], 11.0) && near(byResult[1], 22.0))

        let additiveDocument = animationDoc(
            StringGenerator('<rect id="r" points="10 20" width="10" height="10">')
                .append('<animate attributeName="points" from="0 0" to="10 20" dur="2s" additive="sum" fill="freeze"/>')
                .append('</rect>')
                .toString()
        )
        let additiveResult = numericListOf(sampleAttribute(additiveDocument, 2.0, "r", "points"))
        @Assert(additiveResult.size == 2)
        @Assert(near(additiveResult[0], 20.0) && near(additiveResult[1], 40.0))

        let accumulateDocument = animationDoc(
            StringGenerator('<rect id="r" points="0 0" width="10" height="10">')
                .append('<animate attributeName="points" from="0 0" to="10 20" dur="1s" repeatCount="2" ')
                .append('accumulate="sum" fill="freeze"/></rect>')
                .toString()
        )
        let accumulateResult = numericListOf(sampleAttribute(accumulateDocument, 1.5, "r", "points"))
        @Assert(accumulateResult.size == 2)
        @Assert(near(accumulateResult[0], 15.0) && near(accumulateResult[1], 30.0))

        let unevenDocument = animationDoc(
            StringGenerator('<rect id="r" points="0" width="10" height="10">')
                .append('<animate attributeName="points" from="0 0" to="10 20 30" dur="1s" fill="freeze"/></rect>')
                .toString()
        )
        let uneven = numericListOf(sampleAttribute(unevenDocument, 0.5, "r", "points"))
        @Assert(uneven.size == 3)
        @Assert(near(uneven[0], 5.0) && near(uneven[1], 10.0) && near(uneven[2], 15.0))
    }

    /** 深拷贝保留具体子类、elementById 可用，原文档不变。 */
    @TestCase
    public func deepCloneAndNoMutation(): Unit {
        let document = SvgParser.parse(
            StringGenerator('<svg xmlns="http://www.w3.org/2000/svg"><defs><linearGradient id="g">')
                .append('<stop offset="0" stop-color="red"/></linearGradient></defs>')
                .append('<g id="grp"><path id="p" d="M0 0 L10 10"/><text id="t">A</text></g>')
                .append('<rect id="r" width="10" height="10">')
                .append('<animate attributeName="x" from="0" to="10" dur="2s"/></rect></svg>')
                .toString()
        )
        let before = document.toString()
        let snapshot = SvgTimeline(document).sample(1.0)
        @Assert(document.toString() == before)
        @Assert(snapshot.toString() != before)
        @Assert(document.elementsByTag("rect")[0].attr("x").isNone())
        match (snapshot.elementById("p")) {
            case Some(element) => match (element) {
                case _: SvgPath => ()
                case _ => @Fail("path 深拷贝丢失具体类型")
            }
            case None => @Fail("快照缺少 path")
        }
        match (snapshot.elementById("t")) {
            case Some(element) => match (element) {
                case _: SvgText => ()
                case _ => @Fail("text 深拷贝丢失具体类型")
            }
            case None => @Fail("快照缺少 text")
        }
        match (snapshot.elementById("g")) {
            case Some(element) => match (element) {
                case _: SvgLinearGradient => ()
                case _ => @Fail("渐变深拷贝丢失具体类型")
            }
            case None => @Fail("快照缺少渐变")
        }
        @Assert(snapshot.root.tag == "svg")
    }

    /** mpath 循环引用只记 warning，不按深度超限抛异常。 */
    @TestCase
    public func mpathCycleWarns(): Unit {
        let document = animationDoc(
            StringGenerator('<path id="p0"><animateMotion dur="1s"><mpath href="#p1"/></animateMotion></path>')
                .append('<path id="p1"><animateMotion dur="1s"><mpath href="#p0"/></animateMotion></path>')
                .append('<rect id="r" width="10" height="10">')
                .append('<animateMotion dur="1s"><mpath href="#p0"/></animateMotion></rect>')
                .toString()
        )
        let timeline = SvgTimeline(document)
        var cycleWarning = false
        for (warning in timeline.warnings) {
            if (warning.contains("循环")) {
                cycleWarning = true
            }
        }
        @Assert(cycleWarning)
        timeline.sample(0.5)
    }

    /** 硬上限：values 10001、mpath 深度 64。 */
    @TestCase
    public func animationLimits(): Unit {
        let builder = StringBuilder()
        builder.append("0")
        for (index in 1..=10001) {
            builder.append(";1")
        }
        let valuesDocument = animationDoc(
            StringGenerator('<rect width="10" height="10"><animate attributeName="x" values="')
                .append(builder.toString())
                .append('" dur="1s"/></rect>')
                .toString()
        )
        let valuesError = expectSvgException({=> SvgTimeline(valuesDocument).sample(0.0)})
        @Assert(valuesError.kind == SvgErrorKind.Limit)

        let chain = StringBuilder()
        for (index in 0..67) {
            chain.append('<path id="p' + index.toString() + '"')
            if (index == 66) {
                chain.append(' d="M0 0 L10 0"')
            }
            chain.append('>')
            if (index < 66) {
                chain.append('<animateMotion dur="1s"><mpath href="#p' + (index + 1).toString() + '"/></animateMotion>')
            }
            chain.append('</path>')
        }
        let mpathDocument = animationDoc(chain.toString())
        let mpathError = expectSvgException({=> SvgTimeline(mpathDocument)})
        @Assert(mpathError.kind == SvgErrorKind.Limit)
    }
}
