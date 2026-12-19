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
package fountain::f_qrcode

import std.collection.ArrayList
import std.fs.{File, Path}
import std.math.*
import fountain::f_svg.{
    SvgBuilder, SvgDocument, SvgViewBox, SvgElement, SvgContainer, SvgContainerKind, SvgNode, SvgPath,
    SvgLinearGradient, SvgRadialGradient, SvgStop, SvgFilter, SvgFeDropShadow,
    SvgRenderOptions, SvgRenderer, SvgPngEncoder, SvgColor, SvgText, formatSvgNumber, writeSvgString
}

class QrRenderGeometry {
    let x0: Float64
    let y0: Float64
    let ms: Float64
    let canvasW: Float64
    let canvasH: Float64
    let circular: Bool
    let margin: Int64
    let circleR: Float64

    init(
        x0!: Float64, y0!: Float64, ms!: Float64, canvasW!: Float64, canvasH!: Float64,
        circular!: Bool, margin!: Int64, circleR!: Float64
    ) {
        this.x0 = x0
        this.y0 = y0
        this.ms = ms
        this.canvasW = canvasW
        this.canvasH = canvasH
        this.circular = circular
        this.margin = margin
        this.circleR = circleR
    }
}

class QrFrameMetrics {
    let finalW: Float64
    let finalH: Float64
    let offsetX: Float64
    let offsetY: Float64
    let framePad: Float64
    let textBand: Float64

    init(
        finalW!: Float64, finalH!: Float64, offsetX!: Float64, offsetY!: Float64,
        framePad!: Float64, textBand!: Float64
    ) {
        this.finalW = finalW
        this.finalH = finalH
        this.offsetX = offsetX
        this.offsetY = offsetY
        this.framePad = framePad
        this.textBand = textBand
    }
}

class QrCell {
    let x: Int64
    let y: Int64

    init(x!: Int64, y!: Int64) {
        this.x = x
        this.y = y
    }
}

class QrFinderBox {
    let fx: Int64
    let fy: Int64
    let size: Int64

    init(fx!: Int64, fy!: Int64, size!: Int64) {
        this.fx = fx
        this.fy = fy
        this.size = size
    }
}

class QrLogoBox {
    let hasLogo: Bool
    let lx: Float64
    let ly: Float64
    let size: Float64
    let clearX: Float64
    let clearY: Float64
    let clearSize: Float64
    let logo: ?QrLogo

    init(
        hasLogo!: Bool, lx!: Float64, ly!: Float64, size!: Float64,
        clearX!: Float64, clearY!: Float64, clearSize!: Float64, logo!: ?QrLogo
    ) {
        this.hasLogo = hasLogo
        this.lx = lx
        this.ly = ly
        this.size = size
        this.clearX = clearX
        this.clearY = clearY
        this.clearSize = clearSize
        this.logo = logo
    }
}

func qrMaxF(a: Float64, b: Float64): Float64 {
    if (a > b) {
        a
    } else {
        b
    }
}

func qrMinF(a: Float64, b: Float64): Float64 {
    if (a < b) {
        a
    } else {
        b
    }
}

func qrClampF(value: Float64, low: Float64, high: Float64): Float64 {
    if (value < low) {
        low
    } else if (value > high) {
        high
    } else {
        value
    }
}

func qrN(value: Float64): String {
    formatSvgNumber(value)
}

func qrValidColorOr(value: String, fallback: String): String {
    if (SvgColor.tryParse(value).isSome()) {
        value
    } else {
        fallback
    }
}

func qrResolvePaint(specific: ?String, basePaint: String): String {
    match (specific) {
        case Some(value) =>
            if (SvgColor.tryParse(value).isSome()) {
                value
            } else {
                basePaint
            }
        case None => basePaint
    }
}

func qrGeometry(code: QrCode, options: QrRenderOptions): QrRenderGeometry {
    let margin = match (options.margin) {
        case Some(value) => value
        case None => code.quietZone()
    }
    if (margin < 0) {
        throw QrException("静区不能为负：${margin}", kind: QrErrorKind.InvalidArgument)
    }
    if (options.moduleSize <= 0.0) {
        throw QrException("moduleSize 必须为正数", kind: QrErrorKind.InvalidArgument)
    }
    let circular = options.layout == QrLayout.Circular || options.style.circular
    let w = Float64(code.width())
    let h = Float64(code.height())
    let m = Float64(margin)
    var canvasW: Float64 = 0.0
    var canvasH: Float64 = 0.0
    var circleR: Float64 = 0.0
    var x0: Float64 = 0.0
    var y0: Float64 = 0.0
    var ms = options.moduleSize
    if (circular) {
        let base = 2.0 * (0.5 * sqrt(w * w + h * h) + m)
        match (options.outputSize) {
            case Some(os) =>
                if (os <= 0.0) {
                    throw QrException("outputSize 必须为正数", kind: QrErrorKind.InvalidArgument)
                }
                ms = os / base
            case None => ()
        }
        canvasW = base * ms
        canvasH = canvasW
        circleR = canvasW / 2.0
        x0 = canvasW / 2.0 - w * ms / 2.0
        y0 = canvasH / 2.0 - h * ms / 2.0
    } else {
        let baseW = w + 2.0 * m
        let baseH = h + 2.0 * m
        match (options.outputSize) {
            case Some(os) =>
                if (os <= 0.0) {
                    throw QrException("outputSize 必须为正数", kind: QrErrorKind.InvalidArgument)
                }
                ms = os / qrMaxF(baseW, baseH)
            case None => ()
        }
        canvasW = baseW * ms
        canvasH = baseH * ms
        x0 = m * ms
        y0 = m * ms
    }
    QrRenderGeometry(
        x0: x0, y0: y0, ms: ms, canvasW: canvasW, canvasH: canvasH,
        circular: circular, margin: margin, circleR: circleR
    )
}

func qrFrameMetrics(geom: QrRenderGeometry, options: QrRenderOptions): QrFrameMetrics {
    match (options.style.frameStyle) {
        case Some(frame) =>
            let pad = frame.padding * geom.ms
            var textBand = 0.0
            match (frame.text) {
                case Some(text) =>
                    if (text.size > 0) {
                        textBand = 5.0 * geom.ms
                    }
                case None => ()
            }
            var offsetY = pad
            if (frame.textPosition == QrFrameTextPosition.Top) {
                offsetY += textBand
            }
            QrFrameMetrics(
                finalW: geom.canvasW + 2.0 * pad, finalH: geom.canvasH + 2.0 * pad + textBand,
                offsetX: pad, offsetY: offsetY, framePad: pad, textBand: textBand
            )
        case None => QrFrameMetrics(
            finalW: geom.canvasW, finalH: geom.canvasH, offsetX: 0.0, offsetY: 0.0, framePad: 0.0, textBand: 0.0
        )
    }
}

func qrAddGradient(defs: SvgContainer, id: String, gradient: QrGradient, fallback: String): Unit {
    match (gradient.kind) {
        case QrGradientKind.Linear =>
            let g = SvgLinearGradient()
            g.setAttr("id", id)
            g.setAttr("x1", qrN(gradient.x1))
            g.setAttr("y1", qrN(gradient.y1))
            g.setAttr("x2", qrN(gradient.x2))
            g.setAttr("y2", qrN(gradient.y2))
            for (stop in gradient.stops) {
                let s = SvgStop()
                s.setAttr("offset", qrN(qrClampF(stop.offset, 0.0, 1.0)))
                s.setAttr("stop-color", qrValidColorOr(stop.color, fallback))
                s.setAttr("stop-opacity", qrN(qrClampF(stop.opacity, 0.0, 1.0)))
                g.appendElement(s)
            }
            defs.appendElement(g)
        case QrGradientKind.Radial =>
            let g = SvgRadialGradient()
            g.setAttr("id", id)
            g.setAttr("cx", qrN(gradient.cx))
            g.setAttr("cy", qrN(gradient.cy))
            g.setAttr("r", qrN(gradient.radius))
            for (stop in gradient.stops) {
                let s = SvgStop()
                s.setAttr("offset", qrN(qrClampF(stop.offset, 0.0, 1.0)))
                s.setAttr("stop-color", qrValidColorOr(stop.color, fallback))
                s.setAttr("stop-opacity", qrN(qrClampF(stop.opacity, 0.0, 1.0)))
                g.appendElement(s)
            }
            defs.appendElement(g)
    }
}

func qrAddFilter(
    defs: SvgContainer, id: String, dx: Float64, dy: Float64, blur: Float64,
    color: String, opacity: Float64
): Unit {
    let filter = SvgFilter()
    filter.setAttr("id", id)
    filter.setAttr("x", "-20%")
    filter.setAttr("y", "-20%")
    filter.setAttr("width", "140%")
    filter.setAttr("height", "140%")
    let shadow = SvgFeDropShadow()
    shadow.setAttr("dx", qrN(dx))
    shadow.setAttr("dy", qrN(dy))
    shadow.setAttr("stdDeviation", qrN(blur))
    shadow.setAttr("flood-color", color)
    shadow.setAttr("flood-opacity", qrN(opacity))
    filter.appendElement(shadow)
    defs.appendElement(filter)
}

func qrAppendRectBlock(sb: StringBuilder, x: Float64, y: Float64, w: Float64, h: Float64): Unit {
    sb.append("M${qrN(x)} ${qrN(y)} H${qrN(x + w)} V${qrN(y + h)} H${qrN(x)} Z ")
}

func qrAppendCircle(sb: StringBuilder, cx: Float64, cy: Float64, r: Float64): Unit {
    sb.append("M${qrN(cx - r)} ${qrN(cy)} ")
    sb.append("A${qrN(r)} ${qrN(r)} 0 1 0 ${qrN(cx + r)} ${qrN(cy)} ")
    sb.append("A${qrN(r)} ${qrN(r)} 0 1 0 ${qrN(cx - r)} ${qrN(cy)} Z ")
}

func qrAppendRoundedRect(
    sb: StringBuilder, x: Float64, y: Float64, w: Float64, h: Float64, radiusIn: Float64
): Unit {
    var radius = radiusIn
    let limit = qrMinF(w, h) / 2.0
    if (radius > limit) {
        radius = limit
    }
    if (radius <= 0.000001) {
        qrAppendRectBlock(sb, x, y, w, h)
        return
    }
    let x1 = x + w
    let y1 = y + h
    sb.append("M${qrN(x + radius)} ${qrN(y)} ")
    sb.append("H${qrN(x1 - radius)} ")
    sb.append("A${qrN(radius)} ${qrN(radius)} 0 0 1 ${qrN(x1)} ${qrN(y + radius)} ")
    sb.append("V${qrN(y1 - radius)} ")
    sb.append("A${qrN(radius)} ${qrN(radius)} 0 0 1 ${qrN(x1 - radius)} ${qrN(y1)} ")
    sb.append("H${qrN(x + radius)} ")
    sb.append("A${qrN(radius)} ${qrN(radius)} 0 0 1 ${qrN(x)} ${qrN(y1 - radius)} ")
    sb.append("V${qrN(y + radius)} ")
    sb.append("A${qrN(radius)} ${qrN(radius)} 0 0 1 ${qrN(x + radius)} ${qrN(y)} Z ")
}

func qrAppendLeaf(sb: StringBuilder, cx: Float64, cy: Float64, r: Float64): Unit {
    sb.append("M${qrN(cx)} ${qrN(cy - r)} Q${qrN(cx + r)} ${qrN(cy)} ${qrN(cx)} ${qrN(cy + r)} ")
    sb.append("Q${qrN(cx - r)} ${qrN(cy)} ${qrN(cx)} ${qrN(cy - r)} Z ")
}

func qrAppendHexagon(sb: StringBuilder, cx: Float64, cy: Float64, r: Float64): Unit {
    let px: Array<Float64> = [
        cx + r, cx + 0.5 * r, cx - 0.5 * r, cx - r, cx - 0.5 * r, cx + 0.5 * r
    ]
    let py: Array<Float64> = [
        cy, cy + 0.866025403784 * r, cy + 0.866025403784 * r, cy,
        cy - 0.866025403784 * r, cy - 0.866025403784 * r
    ]
    sb.append("M${qrN(px[0])} ${qrN(py[0])} ")
    for (i in 1..6) {
        sb.append("L${qrN(px[i])} ${qrN(py[i])} ")
    }
    sb.append("Z ")
}

func qrAppendStar(sb: StringBuilder, cx: Float64, cy: Float64, radius: Float64): Unit {
    let xs: Array<Float64> = [
        0.0, 0.2351141009, 0.9510565163, 0.3804226065, 0.5877852523,
        0.0, -0.5877852523, -0.3804226065, -0.9510565163, -0.2351141009
    ]
    let ys: Array<Float64> = [
        -1.0, -0.3236067977, -0.3090169944, 0.1236067977, 0.8090169944,
        0.4, 0.8090169944, 0.1236067977, -0.3090169944, -0.3236067977
    ]
    sb.append("M${qrN(cx + radius * xs[0])} ${qrN(cy + radius * ys[0])} ")
    for (i in 1..10) {
        sb.append("L${qrN(cx + radius * xs[i])} ${qrN(cy + radius * ys[i])} ")
    }
    sb.append("Z ")
}

func qrAppendModuleShape(
    sb: StringBuilder, shape: QrModuleShape, left: Float64, top: Float64, ms: Float64, inset: Float64
): Unit {
    let cellSize = ms * (1.0 - 2.0 * inset)
    let x = left + inset * ms
    let y = top + inset * ms
    let cx = left + ms / 2.0
    let cy = top + ms / 2.0
    let r = cellSize / 2.0
    match (shape) {
        case QrModuleShape.Square => qrAppendRectBlock(sb, x, y, cellSize, cellSize)
        case QrModuleShape.RoundedSquare(radius) =>
            qrAppendRoundedRect(sb, x, y, cellSize, cellSize, qrClampF(radius, 0.0, 0.5) * cellSize)
        case QrModuleShape.Circle => qrAppendCircle(sb, cx, cy, r)
        case QrModuleShape.Diamond =>
            sb.append("M${qrN(cx)} ${qrN(cy - r)} L${qrN(cx + r)} ${qrN(cy)} L${qrN(cx)} ${qrN(cy + r)} L${qrN(cx - r)} ${qrN(cy)} Z ")
        case QrModuleShape.Triangle =>
            sb.append("M${qrN(cx)} ${qrN(cy - r)} L${qrN(cx + 0.8660254 * r)} ${qrN(cy + 0.5 * r)} L${qrN(cx - 0.8660254 * r)} ${qrN(cy + 0.5 * r)} Z ")
        case QrModuleShape.Hexagon => qrAppendHexagon(sb, cx, cy, r)
        case QrModuleShape.Star => qrAppendStar(sb, cx, cy, r)
        case QrModuleShape.Leaf => qrAppendLeaf(sb, cx, cy, r)
        case _ => qrAppendRectBlock(sb, x, y, cellSize, cellSize)
    }
}

func qrBackgroundPathD(shape: QrBackgroundShape, w: Float64, h: Float64): String {
    let sb = StringBuilder()
    match (shape) {
        case QrBackgroundShape.Rect => qrAppendRectBlock(sb, 0.0, 0.0, w, h)
        case QrBackgroundShape.Rounded(radius) =>
            qrAppendRoundedRect(sb, 0.0, 0.0, w, h, qrClampF(radius, 0.0, 0.5) * qrMinF(w, h))
        case QrBackgroundShape.Capsule => qrAppendRoundedRect(sb, 0.0, 0.0, w, h, qrMinF(w, h) / 2.0)
        case QrBackgroundShape.Circle => qrAppendCircle(sb, w / 2.0, h / 2.0, qrMinF(w, h) / 2.0)
        case QrBackgroundShape.Hexagon =>
            sb.append("M${qrN(w * 0.25)} 0 H${qrN(w * 0.75)} L${qrN(w)} ${qrN(h / 2.0)} ")
            sb.append("L${qrN(w * 0.75)} ${qrN(h)} H${qrN(w * 0.25)} L0 ${qrN(h / 2.0)} Z ")
        case QrBackgroundShape.CustomPath(_) => ()
        case QrBackgroundShape.NoBackground => ()
    }
    sb.toString()
}

func qrRenderBackground(
    builder: SvgBuilder, shape: QrBackgroundShape, paint: String, w: Float64, h: Float64,
    strokeWidth: Float64, strokeColor: ?String
): Unit {
    match (shape) {
        case QrBackgroundShape.NoBackground => return
        case QrBackgroundShape.CustomPath(template) =>
            let p = builder.path(d: template)
            p.attr("transform", "scale(${qrN(w / 100.0)} ${qrN(h / 100.0)})")
            p.fill(paint)
        case _ =>
            let p = builder.path(d: qrBackgroundPathD(shape, w, h))
            p.fill(paint)
            if (strokeWidth > 0.0) {
                match (strokeColor) {
                    case Some(color) =>
                        p.stroke(qrValidColorOr(color, "#000000"))
                        p.strokeWidth(strokeWidth)
                    case None => ()
                }
            }
    }
}

func qrDrawCells(
    builder: SvgBuilder, cells: ArrayList<QrCell>, shape: QrModuleShape, paint: String,
    geom: QrRenderGeometry, inset: Float64, gridW: Int64, gridH: Int64
): Unit {
    if (cells.size == 0) {
        return
    }
    match (shape) {
        case QrModuleShape.CustomPath(template) =>
            let inner = geom.ms * (1.0 - 2.0 * inset)
            for (cell in cells) {
                let left = geom.x0 + Float64(cell.x) * geom.ms + inset * geom.ms
                let top = geom.y0 + Float64(cell.y) * geom.ms + inset * geom.ms
                let p = builder.path(d: template)
                p.attr("transform", "translate(${qrN(left)} ${qrN(top)}) scale(${qrN(inner)})")
                p.fill(paint)
            }
        case QrModuleShape.Connected =>
            let present = Array<Bool>(gridW * gridH, repeat: false)
            for (cell in cells) {
                present[cell.y * gridW + cell.x] = true
            }
            let circleSb = StringBuilder()
            let bridgeSb = StringBuilder()
            let cellSize = geom.ms * (1.0 - 2.0 * inset)
            let radius = cellSize / 2.0
            let bridge = cellSize * 0.72
            for (cell in cells) {
                let left = geom.x0 + Float64(cell.x) * geom.ms
                let top = geom.y0 + Float64(cell.y) * geom.ms
                let cx = left + geom.ms / 2.0
                let cy = top + geom.ms / 2.0
                qrAppendCircle(circleSb, cx, cy, radius)
                if (cell.x + 1 < gridW && present[cell.y * gridW + cell.x + 1]) {
                    qrAppendRectBlock(bridgeSb, cx, cy - bridge / 2.0, geom.ms, bridge)
                }
                if (cell.y + 1 < gridH && present[(cell.y + 1) * gridW + cell.x]) {
                    qrAppendRectBlock(bridgeSb, cx - bridge / 2.0, cy, bridge, geom.ms)
                }
            }
            builder.path(d: circleSb.toString()).fill(paint)
            if (bridgeSb.toString().size > 0) {
                builder.path(d: bridgeSb.toString()).fill(paint)
            }
        case _ =>
            let sb = StringBuilder()
            for (cell in cells) {
                let left = geom.x0 + Float64(cell.x) * geom.ms
                let top = geom.y0 + Float64(cell.y) * geom.ms
                qrAppendModuleShape(sb, shape, left, top, geom.ms, inset)
            }
            if (sb.toString().size > 0) {
                builder.path(d: sb.toString()).fill(paint)
            }
    }
}

func qrRenderFinder(
    builder: SvgBuilder, shape: QrFinderShape, outerPaint: String, innerPaint: String,
    fxModules: Float64, fyModules: Float64, boxModules: Float64, geom: QrRenderGeometry
): Unit {
    let left = geom.x0 + fxModules * geom.ms
    let top = geom.y0 + fyModules * geom.ms
    let boxPx = boxModules * geom.ms
    let cx = left + boxPx / 2.0
    let cy = top + boxPx / 2.0
    let ms = geom.ms
    let outerR = boxPx / 2.0
    let holeR = outerR - ms
    let coreModules = if (boxModules >= 7.0) {
        1.5
    } else {
        0.5
    }
    let coreR = coreModules * ms
    match (shape) {
        case QrFinderShape.Square =>
            let sb = StringBuilder()
            qrAppendRectBlock(sb, left, top, boxPx, boxPx)
            qrAppendRectBlock(sb, left + ms, top + ms, boxPx - 2.0 * ms, boxPx - 2.0 * ms)
            builder.path(d: sb.toString()).attr("fill-rule", "evenodd").fill(outerPaint)
            let core = StringBuilder()
            qrAppendRectBlock(core, cx - coreR, cy - coreR, coreR * 2.0, coreR * 2.0)
            builder.path(d: core.toString()).fill(innerPaint)
        case QrFinderShape.Rounded(radius) =>
            let rad = qrClampF(radius, 0.0, 0.5)
            let sb = StringBuilder()
            qrAppendRoundedRect(sb, left, top, boxPx, boxPx, rad * boxPx)
            let holePx = boxPx - 2.0 * ms
            qrAppendRoundedRect(sb, left + ms, top + ms, holePx, holePx, rad * holePx)
            builder.path(d: sb.toString()).attr("fill-rule", "evenodd").fill(outerPaint)
            let core = StringBuilder()
            qrAppendRoundedRect(core, cx - coreR, cy - coreR, coreR * 2.0, coreR * 2.0, rad * coreR * 2.0)
            builder.path(d: core.toString()).fill(innerPaint)
        case QrFinderShape.Circle =>
            let sb = StringBuilder()
            qrAppendCircle(sb, cx, cy, outerR)
            qrAppendCircle(sb, cx, cy, holeR)
            builder.path(d: sb.toString()).attr("fill-rule", "evenodd").fill(outerPaint)
            let core = StringBuilder()
            qrAppendCircle(core, cx, cy, coreR)
            builder.path(d: core.toString()).fill(innerPaint)
        case QrFinderShape.Leaf =>
            let sb = StringBuilder()
            qrAppendLeaf(sb, cx, cy, outerR)
            qrAppendLeaf(sb, cx, cy, holeR)
            builder.path(d: sb.toString()).attr("fill-rule", "evenodd").fill(outerPaint)
            let core = StringBuilder()
            qrAppendLeaf(core, cx, cy, coreR)
            builder.path(d: core.toString()).fill(innerPaint)
        case QrFinderShape.CustomPath(template) =>
            let corePx = coreR * 2.0
            let outer = builder.path(d: template)
            outer.attr("transform", "translate(${qrN(left)} ${qrN(top)}) scale(${qrN(boxPx)})")
            outer.fill(outerPaint)
            let inner = builder.path(d: template)
            inner.attr("transform", "translate(${qrN(cx - coreR)} ${qrN(cy - coreR)}) scale(${qrN(corePx)})")
            inner.fill(innerPaint)
    }
}

func qrFinderBoxes(code: QrCode): Array<QrFinderBox> {
    let w = code.width()
    let h = code.height()
    match (code.family()) {
        case QrFamily.QrModel2 => [
            QrFinderBox(fx: 0, fy: 0, size: 7),
            QrFinderBox(fx: w - 7, fy: 0, size: 7),
            QrFinderBox(fx: 0, fy: h - 7, size: 7)
        ]
        case QrFamily.MicroQr => [QrFinderBox(fx: 0, fy: 0, size: 7)]
        case QrFamily.Rmqr => [
            QrFinderBox(fx: 0, fy: 0, size: 7),
            QrFinderBox(fx: w - 5, fy: h - 5, size: 5)
        ]
    }
}

func qrInFinderBox(x: Int64, y: Int64, boxes: Array<QrFinderBox>): Bool {
    for (box in boxes) {
        if (x >= box.fx && x < box.fx + box.size && y >= box.fy && y < box.fy + box.size) {
            return true
        }
    }
    false
}

func qrModuleKind(code: QrCode, x: Int64, y: Int64, boxes: Array<QrFinderBox>): Int64 {
    if (!code.isFunctionModule(x, y)) {
        return 0
    }
    if (qrInFinderBox(x, y, boxes)) {
        return 1
    }
    let w = code.width()
    let h = code.height()
    match (code.family()) {
        case QrFamily.QrModel2 =>
            let version = match (code.version()) {
                case QrVersion.Model2(v) => v
                case _ => 1
            }
            if (version >= 2) {
                let pos = qrModel2Align(version)
                let minPos = pos[0]
                let maxPos = pos[pos.size - 1]
                for (rowC in pos) {
                    for (colC in pos) {
                        if ((rowC == minPos && colC == minPos) || (rowC == minPos && colC == maxPos) ||
                            (rowC == maxPos && colC == minPos)) {
                            continue
                        }
                        if (x >= colC - 2 && x <= colC + 2 && y >= rowC - 2 && y <= rowC + 2) {
                            return 2
                        }
                    }
                }
            }
            if (x == 6 || y == 6) {
                return 3
            }
            0
        case QrFamily.MicroQr =>
            if (x == 0 || y == 0) {
                return 3
            }
            0
        case QrFamily.Rmqr =>
            let alignCols = qrRmqrAlignColumns(w)
            for (colC in alignCols) {
                if (x >= colC - 1 && x <= colC + 1 && (y <= 2 || y >= h - 3)) {
                    return 2
                }
            }
            if ((x <= 2 && y >= h - 2) || (x >= w - 2 && y <= 1)) {
                return 4
            }
            if (y == 0 || y == h - 1 || x == 0 || x == w - 1) {
                return 3
            }
            0
    }
}

func qrLogoBox(code: QrCode, options: QrRenderOptions, geom: QrRenderGeometry): QrLogoBox {
    match (options.style.logo) {
        case Some(logo) =>
            let symbolW = Float64(code.width()) * geom.ms
            let symbolH = Float64(code.height()) * geom.ms
            let side = qrMinF(symbolW, symbolH)
            let cx = geom.x0 + symbolW / 2.0
            let cy = geom.y0 + symbolH / 2.0
            if (geom.circular) {
                let logoSize = qrClampF(logo.ratio, 0.0, 1.5) * side
                let padding = qrMaxF(logo.padding, 0.0)
                let clearSize = logoSize + 2.0 * padding * geom.ms
                QrLogoBox(
                    hasLogo: logoSize > 0.0, lx: cx - logoSize / 2.0, ly: cy - logoSize / 2.0, size: logoSize,
                    clearX: cx - clearSize / 2.0, clearY: cy - clearSize / 2.0, clearSize: clearSize, logo: Some(logo)
                )
            } else {
                let fit = qrLogoFit(code, logo)
                let logoSize = fit.logoHalf * 2.0 * geom.ms
                let clearSize = fit.clearHalf * 2.0 * geom.ms
                let hasLogo = fit.enabled && logoSize > 0.0
                QrLogoBox(
                    hasLogo: hasLogo, lx: cx - logoSize / 2.0, ly: cy - logoSize / 2.0, size: logoSize,
                    clearX: cx - clearSize / 2.0, clearY: cy - clearSize / 2.0, clearSize: clearSize, logo: Some(logo)
                )
            }
        case None => QrLogoBox(
            hasLogo: false, lx: 0.0, ly: 0.0, size: 0.0, clearX: 0.0, clearY: 0.0, clearSize: 0.0, logo: None
        )
    }
}

func qrCellCleared(code: QrCode, x: Int64, y: Int64, geom: QrRenderGeometry, logoBox: QrLogoBox): Bool {
    if (!logoBox.hasLogo) {
        return false
    }
    let logo = match (logoBox.logo) {
        case Some(value) => value
        case None => return false
    }
    if (!logo.clearModules) {
        return false
    }
    if (code.isFunctionModule(x, y)) {
        return false
    }
    let cx = geom.x0 + (Float64(x) + 0.5) * geom.ms
    let cy = geom.y0 + (Float64(y) + 0.5) * geom.ms
    cx >= logoBox.clearX && cx <= logoBox.clearX + logoBox.clearSize &&
        cy >= logoBox.clearY && cy <= logoBox.clearY + logoBox.clearSize
}


func qrCollectSunBits(code: QrCode): Array<Bool> {
    let boxes = qrFinderBoxes(code)
    let bits = ArrayList<Bool>()
    for (y in 0..code.height()) {
        for (x in 0..code.width()) {
            if (qrInFinderBox(x, y, boxes)) {
                continue
            }
            bits.add(code.moduleAt(x, y))
        }
    }
    bits.toArray()
}

func qrComputeSunRayLengths(totalCells: Int64, rayCount: Int64): Array<Int64> {
    let weights = Array<Float64>(rayCount, repeat: 0.0)
    var totalWeight = 0.0
    for (i in 0..rayCount) {
        let w = if ((i % 2) == 0) {
            1.0
        } else {
            0.62
        }
        weights[i] = w
        totalWeight += w
    }
    let base = Float64(totalCells) / totalWeight
    let lengths = Array<Int64>(rayCount, repeat: 0)
    let fractions = Array<Float64>(rayCount, repeat: 0.0)
    var assigned: Int64 = 0
    for (i in 0..rayCount) {
        let raw = weights[i] * base
        var count = Int64(raw)
        if (count < 1) {
            count = 1
        }
        lengths[i] = count
        fractions[i] = raw - Float64(count)
        assigned += count
    }
    var diff = totalCells - assigned
    while (diff > 0) {
        var best = 0
        var bestFrac = -1000000.0
        for (i in 0..rayCount) {
            if (fractions[i] > bestFrac) {
                bestFrac = fractions[i]
                best = i
            }
        }
        lengths[best] += 1
        fractions[best] -= 1.0
        diff -= 1
    }
    while (diff < 0) {
        var worst = -1
        var worstFrac = 1000000.0
        for (i in 0..rayCount) {
            if (lengths[i] > 1 && fractions[i] < worstFrac) {
                worstFrac = fractions[i]
                worst = i
            }
        }
        if (worst < 0) {
            break
        }
        lengths[worst] -= 1
        fractions[worst] += 1.0
        diff += 1
    }
    lengths
}

func qrDrawRadialSunCode(
    builder: SvgBuilder, code: QrCode, geom: QrRenderGeometry, logoBox: QrLogoBox,
    fgPaint: String, finderOuterPaint: String, finderInnerPaint: String, knockoutPaint: String
): Unit {
    let cx = geom.canvasW / 2.0
    let cy = geom.canvasH / 2.0
    let outerR = geom.circleR
    let bits = qrCollectSunBits(code)
    let rayCount: Int64 = 72
    let lengths = qrComputeSunRayLengths(bits.size, rayCount)
    var maxLen: Int64 = 1
    for (length in lengths) {
        if (length > maxLen) {
            maxLen = length
        }
    }
    var rIn = outerR * 0.12
    if (logoBox.hasLogo) {
        let logoClearR = logoBox.clearSize * 0.70710678
        if (logoClearR > rIn) {
            rIn = logoClearR
        }
    }
    let rOut = outerR * 0.90
    let span = rOut - rIn
    let cellSize = span / Float64(maxLen)
    let rayWidth = qrMinF(cellSize * 0.50, outerR * 0.030)
    builder.group(id: "qr-sun-rays")
    let raySb = StringBuilder()
    var cursor = 0
    let tau = 6.283185307179586
    let half = 1.5707963267948966
    for (ray in 0..rayCount) {
        let len = lengths[ray]
        let theta = -half + Float64(ray) * tau / Float64(rayCount)
        let cosT = cos(theta)
        let sinT = sin(theta)
        for (k in 0..len) {
            if (cursor >= bits.size) {
                break
            }
            let dark = bits[cursor]
            cursor += 1
            if (!dark) {
                continue
            }
            let r0 = rIn + Float64(k) * cellSize + cellSize * 0.18
            let r1 = rIn + Float64(k + 1) * cellSize - cellSize * 0.18
            if (r1 > r0) {
                raySb.append("M${qrN(cx + cosT * r0)} ${qrN(cy + sinT * r0)} L${qrN(cx + cosT * r1)} ${qrN(cy + sinT * r1)} ")
            }
        }
    }
    if (raySb.toString().size > 0) {
        let p = builder.path(d: raySb.toString())
        p.stroke(fgPaint)
        p.strokeWidth(rayWidth)
        p.attr("stroke-linecap", "round")
    }
    builder.end()
    builder.group(id: "qr-sun-locators")
    let a = outerR * 0.52
    let rb = outerR * 0.115
    let locators: Array<Array<Float64>> = [
        [cx - a, cy - a], [cx + a, cy - a], [cx - a, cy + a]
    ]
    for (loc in locators) {
        let lx = loc[0]
        let ly = loc[1]
        let knock = StringBuilder()
        qrAppendCircle(knock, lx, ly, rb * 1.28)
        builder.path(d: knock.toString()).fill(knockoutPaint)
        let ring = StringBuilder()
        qrAppendCircle(ring, lx, ly, rb)
        qrAppendCircle(ring, lx, ly, rb * 0.68)
        builder.path(d: ring.toString()).attr("fill-rule", "evenodd").fill(finderOuterPaint)
        let core = StringBuilder()
        qrAppendCircle(core, lx, ly, rb * 0.20)
        builder.path(d: core.toString()).fill(finderInnerPaint)
    }
    let ax = cx + a
    let ay = cy + a
    let auxKnock = StringBuilder()
    qrAppendCircle(auxKnock, ax, ay, rb * 0.55)
    builder.path(d: auxKnock.toString()).fill(knockoutPaint)
    let auxDot = StringBuilder()
    qrAppendCircle(auxDot, ax, ay, rb * 0.24)
    builder.path(d: auxDot.toString()).fill(finderOuterPaint)
    builder.end()
}

func qrBuildSvgDocument(code: QrCode, options: QrRenderOptions): SvgDocument {
    let warnings = QrStyleValidator.validate(code, options)
    if (options.strict && warnings.size > 0) {
        let first = warnings[0]
        throw QrException("样式不安全（${first.kind}）：${first.message}", kind: QrErrorKind.StyleUnsafe)
    }
    let geom = qrGeometry(code, options)
    let frameM = qrFrameMetrics(geom, options)
    let style = options.style
    let builder = SvgBuilder(frameM.finalW, frameM.finalH, viewBox: SvgViewBox(0.0, 0.0, frameM.finalW, frameM.finalH))
    let defs = SvgContainer(SvgContainerKind.Defs)
    defs.setAttr("id", "qr-defs")
    let fgColor = qrValidColorOr(match (style.foreground) {
        case Some(value) => value
        case None => options.foreground
    }, "#000000")
    var fgPaint = fgColor
    match (style.foregroundGradient) {
        case Some(gradient) =>
            if (gradient.stops.size > 0) {
                qrAddGradient(defs, "qr-fg", gradient, fgColor)
                fgPaint = "url(#qr-fg)"
            }
        case None => ()
    }
    let bgOption: ?String = match (style.background) {
        case Some(value) => Some(value)
        case None => options.background
    }
    var bgPaint: ?String = None
    match (style.backgroundGradient) {
        case Some(gradient) =>
            if (gradient.stops.size > 0) {
                qrAddGradient(defs, "qr-bg", gradient, "#ffffff")
                bgPaint = Some("url(#qr-bg)")
            }
        case None => ()
    }
    if (bgPaint.isNone()) {
        match (bgOption) {
            case Some(value) =>
                if (value != "none" && SvgColor.tryParse(value).isSome()) {
                    bgPaint = Some(value)
                }
            case None => ()
        }
    }
    // 阴影 / 发光滤镜
    if (style.shadow) {
        qrAddFilter(defs, "qr-shadow", geom.ms * 0.25, geom.ms * 0.25, geom.ms * 0.35, "#000000", 0.45)
    } else if (style.glow) {
        qrAddFilter(defs, "qr-glow", 0.0, 0.0, geom.ms * 0.5, fgColor, 0.8)
    }
    // 外框背景（位于内容之下）
    match (style.frameStyle) {
        case Some(frame) =>
            match (frame.background) {
                case Some(bg) =>
                    if (SvgColor.tryParse(bg).isSome()) {
                        qrRenderBackground(
                            builder, frame.shape, bg, frameM.finalW, frameM.finalH,
                            frame.borderWidth, frame.borderColor
                        )
                    }
                case None => ()
            }
        case None => ()
    }
    // 内容组
    builder.group(id: "qr-content")
    builder.transform("translate(${qrN(frameM.offsetX)} ${qrN(frameM.offsetY)})")
    if (geom.circular) {
        let circleClip = SvgContainer(SvgContainerKind.ClipPath)
        circleClip.setAttr("id", "qr-circle-clip")
        let circlePath = SvgPath()
        let circleSb = StringBuilder()
        qrAppendCircle(circleSb, geom.canvasW / 2.0, geom.canvasH / 2.0, geom.circleR)
        circlePath.setAttr("d", circleSb.toString())
        circleClip.appendElement(circlePath)
        defs.appendElement(circleClip)
        builder.attr("clip-path", "url(#qr-circle-clip)")
    }
    if (style.shadow) {
        builder.attr("filter", "url(#qr-shadow)")
    } else if (style.glow) {
        builder.attr("filter", "url(#qr-glow)")
    }
    // 内层背景
    var innerBgShape = style.backgroundShape
    if (geom.circular && innerBgShape == QrBackgroundShape.Rect) {
        innerBgShape = QrBackgroundShape.Circle
    }
    match (bgPaint) {
        case Some(paint) =>
            qrRenderBackground(builder, innerBgShape, paint, geom.canvasW, geom.canvasH, 0.0, None)
        case None => ()
    }
    let logoBox = qrLogoBox(code, options, geom)
    let finderOuterPaint = qrResolvePaint(style.finderOuterColor, fgPaint)
    let finderInnerPaint = qrResolvePaint(style.finderInnerColor, fgPaint)
    if (geom.circular) {
        let bgSolidColor = match (bgOption) {
            case Some(value) => qrValidColorOr(value, "#ffffff")
            case None => "#ffffff"
        }
        qrDrawRadialSunCode(
            builder, code, geom, logoBox, fgPaint, finderOuterPaint, finderInnerPaint, bgSolidColor
        )
    } else {
        // 模块分类
        let boxes = qrFinderBoxes(code)
        let dataCells = ArrayList<QrCell>()
        let alignmentCells = ArrayList<QrCell>()
        let timingCells = ArrayList<QrCell>()
        let finderExtraCells = ArrayList<QrCell>()
        for (y in 0..code.height()) {
            for (x in 0..code.width()) {
                if (!code.moduleAt(x, y)) {
                    continue
                }
                let kind = qrModuleKind(code, x, y, boxes)
                if (kind == 1) {
                    continue
                }
                if (qrCellCleared(code, x, y, geom, logoBox)) {
                    continue
                }
                let cell = QrCell(x: x, y: y)
                if (kind == 2) {
                    alignmentCells.add(cell)
                } else if (kind == 3) {
                    timingCells.add(cell)
                } else if (kind == 4) {
                    finderExtraCells.add(cell)
                } else {
                    dataCells.add(cell)
                }
            }
        }
        let dataShape = style.dataShape
        let alignmentShape = match (style.alignmentShape) {
            case Some(shape) => shape
            case None => style.dataShape
        }
        let timingShape = match (style.timingShape) {
            case Some(shape) => shape
            case None => style.dataShape
        }
        let alignmentPaint = qrResolvePaint(style.alignmentColor, fgPaint)
        let timingPaint = qrResolvePaint(style.timingColor, fgPaint)
        // 数据模块
        builder.group(id: "qr-data")
        qrDrawCells(builder, dataCells, dataShape, fgPaint, geom, style.moduleInset, code.width(), code.height())
        builder.end()
        // 校正图案
        if (alignmentCells.size > 0) {
            builder.group(id: "qr-alignment")
            qrDrawCells(builder, alignmentCells, alignmentShape, alignmentPaint, geom, style.moduleInset, code.width(), code.height())
            builder.end()
        }
        // 时序图案
        if (timingCells.size > 0) {
            builder.group(id: "qr-timing")
            qrDrawCells(builder, timingCells, timingShape, timingPaint, geom, style.moduleInset, code.width(), code.height())
            builder.end()
        }
        // 定位图案（圆形布局强制使用同心圆环样式）
        let finderShape = if (geom.circular) {
            match (style.finderShape) {
                case QrFinderShape.Square => QrFinderShape.Circle
                case other => other
            }
        } else {
            style.finderShape
        }
        builder.group(id: "qr-finder")
        for (box in boxes) {
            qrRenderFinder(
                builder, finderShape, finderOuterPaint, finderInnerPaint,
                Float64(box.fx), Float64(box.fy), Float64(box.size), geom
            )
        }
        if (finderExtraCells.size > 0) {
            qrDrawCells(
                builder, finderExtraCells, dataShape, finderOuterPaint, geom,
                style.moduleInset, code.width(), code.height()
            )
        }
        builder.end()
    }
    // Logo
    match (style.logo) {
        case Some(logo) =>
            if (logoBox.hasLogo) {
                builder.group(id: "qr-logo")
                match (logo.background) {
                    case Some(bg) =>
                        if (SvgColor.tryParse(bg).isSome()) {
                            let sb = StringBuilder()
                            qrAppendRoundedRect(
                                sb, logoBox.clearX, logoBox.clearY, logoBox.clearSize, logoBox.clearSize,
                                qrClampF(logo.rounding, 0.0, 0.5) * logoBox.clearSize
                            )
                            builder.path(d: sb.toString()).fill(bg)
                        }
                    case None => ()
                }
                let imageBuilder = builder.image(
                    href: logo.href, x: logoBox.lx, y: logoBox.ly, width: logoBox.size, height: logoBox.size
                )
                if (logo.rounding > 0.0) {
                    let clip = SvgContainer(SvgContainerKind.ClipPath)
                    clip.setAttr("id", "qr-logo-clip")
                    let cp = SvgPath()
                    let csb = StringBuilder()
                    qrAppendRoundedRect(
                        csb, logoBox.lx, logoBox.ly, logoBox.size, logoBox.size,
                        qrClampF(logo.rounding, 0.0, 0.5) * logoBox.size
                    )
                    cp.setAttr("d", csb.toString())
                    clip.appendElement(cp)
                    defs.appendElement(clip)
                    imageBuilder.attr("clip-path", "url(#qr-logo-clip)")
                }
                builder.end()
            }
        case None => ()
    }
    builder.end() // 结束 qr-content
    let doc = builder.document()
    let root = doc.root
    // 外框文字（单独成组，避免 SvgBuilder.text 单值 x 覆盖每个字符的 x 位置）
    match (style.frameStyle) {
        case Some(frame) =>
            match (frame.text) {
                case Some(text) =>
                    if (text.size > 0) {
                        let fontSize = frameM.textBand * 0.62
                        var baseline = frameM.finalH - frameM.framePad - frameM.textBand * 0.28
                        if (frame.textPosition == QrFrameTextPosition.Top) {
                            baseline = frameM.framePad + frameM.textBand * 0.62
                        }
                        let textGroup = SvgContainer(SvgContainerKind.Group)
                        textGroup.setAttr("transform", "translate(${qrN(frameM.finalW / 2.0)} ${qrN(baseline)})")
                        let textElement = SvgText()
                        textElement.setAttr("font-family", "Hershey")
                        textElement.setAttr("font-size", qrN(fontSize))
                        textElement.setAttr("fill", qrValidColorOr(frame.foreground, "#000000"))
                        textElement.setAttr("text-anchor", "middle")
                        textElement.appendText(text)
                        textGroup.appendElement(textElement)
                        root.appendElement(textGroup)
                    }
                case None => ()
            }
        case None => ()
    }
    if (defsUsed(defs)) {
        var ref: ?SvgElement = None
        if (root.children.size > 0) {
            match (root.children[0]) {
                case SvgNode.ElementNode(element) => ref = Some(element)
                case _ => ()
            }
        }
        root.insertBefore(SvgNode.ElementNode(defs), ref)
    }
    match (options.title) {
        case Some(titleText) =>
            let titleElement = SvgElement("title")
            titleElement.appendText(titleText)
            root.insertBefore(SvgNode.ElementNode(titleElement))
        case None => ()
    }
    doc
}

func defsUsed(defs: SvgContainer): Bool {
    for (child in defs.children) {
        match (child) {
            case SvgNode.ElementNode(_) => return true
            case _ => ()
        }
    }
    false
}

func qrRenderSvgString(code: QrCode, options: QrRenderOptions): String {
    let doc = qrBuildSvgDocument(code, options)
    writeSvgString(doc)
}

func qrSaveSvg(code: QrCode, path: String, options: QrRenderOptions): Unit {
    let svg = qrRenderSvgString(code, options)
    try {
        File.writeTo(Path(path), svg.toArray())
    } catch (_: Exception) {
        throw QrException("写入 SVG 失败：${path}", kind: QrErrorKind.RenderError)
    }
}

func qrCeilToInt(value: Float64): Int64 {
    let truncated = Int64(value)
    if (Float64(truncated) < value) {
        truncated + 1
    } else {
        truncated
    }
}

func qrRoundToInt(value: Float64): Int64 {
    let truncated = Int64(value + 0.5)
    if (truncated < 1) {
        1
    } else {
        truncated
    }
}

func qrRenderPng(code: QrCode, options: QrRenderOptions): Array<Byte> {
    let geom = qrGeometry(code, options)
    let frameM = qrFrameMetrics(geom, options)
    let doc = qrBuildSvgDocument(code, options)
    let naturalW = qrCeilToInt(frameM.finalW)
    let naturalH = qrCeilToInt(frameM.finalH)
    var width: Int64 = naturalW
    var height: Int64 = naturalH
    match (options.pngWidth) {
        case Some(w) =>
            width = w
            match (options.pngHeight) {
                case Some(h) => height = h
                case None =>
                    if (frameM.finalW > 0.0) {
                        height = qrRoundToInt(Float64(w) * frameM.finalH / frameM.finalW)
                    }
            }
        case None =>
            match (options.pngHeight) {
                case Some(h) =>
                    height = h
                    if (frameM.finalH > 0.0) {
                        width = qrRoundToInt(Float64(h) * frameM.finalW / frameM.finalH)
                    }
                case None => ()
            }
    }
    if (width <= 0 || height <= 0) {
        throw QrException("PNG 尺寸必须为正数", kind: QrErrorKind.InvalidArgument)
    }
    try {
        let renderOptions = SvgRenderOptions(width: width, height: height, background: None)
        let bitmap = SvgRenderer(options: renderOptions).render(doc)
        SvgPngEncoder.encode(bitmap)
    } catch (e: QrException) {
        throw e
    } catch (_: Exception) {
        throw QrException("PNG 渲染失败", kind: QrErrorKind.RenderError)
    }
}

func qrSavePng(code: QrCode, path: String, options: QrRenderOptions): Unit {
    let bytes = qrRenderPng(code, options)
    try {
        File.writeTo(Path(path), bytes)
    } catch (_: Exception) {
        throw QrException("写入 PNG 失败：${path}", kind: QrErrorKind.RenderError)
    }
}
