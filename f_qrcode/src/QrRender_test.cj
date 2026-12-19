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

import std.unittest.*
import std.unittest.testmacro.*
import std.math.*
import std.collection.ArrayList
import std.fs.*
import std.env.getProcessId
import fountain::f_svg.{SvgParser, SvgPngDecoder, SvgBitmap, SvgColor}

let QR_TEST_PNG_DATA_URI = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAFgwJ/lk3Q6wAAAABJRU5ErkJggg=="

internal func qrTestMakeModel2(): QrCode {
    let options = QrEncodeOptions()
    options.version = Some(QrVersion.Model2(1))
    options.ecc = QrEccLevel.M
    QrEncoder.encode("HELLO WORLD", options: options)
}

internal func qrTestParseOk(svg: String): Unit {
    let document = SvgParser.parse(svg)
    @Assert(document.root.attr("viewBox").isSome())
}

internal func qrTestWarnContains(warnings: Array<QrStyleWarning>, kind: QrStyleWarningKind): Bool {
    for (warning in warnings) {
        if (warning.kind == kind) {
            return true
        }
    }
    false
}


internal func qrTestPixelDark(color: SvgColor): Bool {
    color.alpha > 0.5 && (Int64(color.red) + Int64(color.green) + Int64(color.blue)) < 300
}

internal func qrTestPixelLight(color: SvgColor): Bool {
    color.alpha < 0.5 || (Int64(color.red) > 150 && Int64(color.green) > 150 && Int64(color.blue) > 150)
}

internal func qrTestAssertModuleCenters(code: QrCode, options: QrRenderOptions): Unit {
    let geom = qrGeometry(code, options)
    let bitmap = SvgPngDecoder.decode(code.toPng(options: options))
    for (y in 0..code.height()) {
        for (x in 0..code.width()) {
            let px = Int64(geom.x0 + (Float64(x) + 0.5) * geom.ms)
            let py = Int64(geom.y0 + (Float64(y) + 0.5) * geom.ms)
            let color = bitmap.pixel(px, py)
            if (code.moduleAt(x, y)) {
                if (!qrTestPixelDark(color)) {
                    throw Exception("dark center mismatch x=${x} y=${y} shape=${options.style.dataShape} rgb=${color.red},${color.green},${color.blue} a=${color.alpha}")
                }
            } else {
                if (!qrTestPixelLight(color)) {
                    throw Exception("light center mismatch x=${x} y=${y} shape=${options.style.dataShape}")
                }
            }
        }
    }
}

internal func qrTestGroupPathCount(svg: String, groupId: String): Int64 {
    let doc = SvgParser.parse(svg)
    let group = match (doc.elementById(groupId)) {
        case Some(el) => el
        case None => throw Exception("缺少分组 ${groupId}")
    }
    var count: Int64 = 0
    for (path in group.childrenOf("path")) {
        match (path.attr("d")) {
            case Some(d) =>
                for (b in d.toArray()) {
                    if (b == UInt8(77)) {
                        count += 1
                    }
                }
            case None => ()
        }
    }
    count
}

internal func qrTestGroupPaths(svg: String, groupId: String): Array<String> {
    let doc = SvgParser.parse(svg)
    let group = match (doc.elementById(groupId)) {
        case Some(el) => el
        case None => throw Exception("缺少分组 ${groupId}")
    }
    let paths = group.childrenOf("path")
    let result = Array<String>(paths.size, repeat: "")
    for (i in 0..paths.size) {
        result[i] = paths[i].attr("d") ?? ""
    }
    result
}

@Test
public class QrRender_test {
    @TestCase
    public func classicSvg(): Unit {
        let code = qrTestMakeModel2()
        let options = QrRenderOptions()
        let svg = code.toSvg(options: options)
        qrTestParseOk(svg)
        let svg2 = code.toSvg(options: options)
        @Assert(svg == svg2)
        qrTestAssertModuleCenters(code, options)
        let document = SvgParser.parse(svg)
        let widthAttr = document.root.attr("width") ?? ""
        @Assert(widthAttr == "232px" || widthAttr == "232")
        let custom = QrRenderOptions()
        custom.moduleSize = 4.0
        custom.outputSize = Some(400.0)
        custom.foreground = "#112233"
        custom.background = None
        custom.title = "发票码"
        let svgCustom = code.toSvg(options: custom)
        qrTestParseOk(svgCustom)
        let customDoc = SvgParser.parse(svgCustom)
        let customWidth = customDoc.root.attr("width") ?? ""
        @Assert(customWidth == "400px" || customWidth == "400")
        @Assert(svgCustom.contains("#112233"))
        @Assert(svgCustom.contains("<title>发票码</title>"))
        @Assert(!svgCustom.contains("url(#qr-bg)"))
        let classicDoc = SvgParser.parse(svg)
        @Assert(customDoc.elementsByTag("path").size < classicDoc.elementsByTag("path").size)
    }

    @TestCase
    public func moduleAndFinderShapes(): Unit {
        let code = qrTestMakeModel2()
        let shapes: Array<QrModuleShape> = [
            QrModuleShape.Square, QrModuleShape.RoundedSquare(0.3), QrModuleShape.Circle,
            QrModuleShape.Diamond, QrModuleShape.Triangle, QrModuleShape.Hexagon,
            QrModuleShape.Star, QrModuleShape.Leaf, QrModuleShape.Connected,
            QrModuleShape.CustomPath("M0.1 0.1 H0.9 V0.9 H0.1 Z")
        ]
        for (shape in shapes) {
            let options = QrRenderOptions()
            options.style.dataShape = shape
            let svg = code.toSvg(options: options)
            qrTestParseOk(svg)
            @Assert(svg == code.toSvg(options: options))
            qrTestAssertModuleCenters(code, options)
        }
        let finderShapes: Array<QrFinderShape> = [
            QrFinderShape.Square, QrFinderShape.Rounded(0.3), QrFinderShape.Circle,
            QrFinderShape.Leaf, QrFinderShape.CustomPath("M0.5 0 L1 0.5 L0.5 1 L0 0.5 Z")
        ]
        for (shape in finderShapes) {
            let options = QrRenderOptions()
            options.style.finderShape = shape
            qrTestParseOk(code.toSvg(options: options))
            @Assert(code.toPng(options: options).size > 8)
        }
        // Connected 连通：相邻模块存在桥接矩形
        let dotted = QrRenderOptions()
        dotted.style.dataShape = QrModuleShape.Connected
        let connectedSvg = code.toSvg(options: dotted)
        qrTestParseOk(connectedSvg)
        let solid = QrRenderOptions()
        solid.style.dataShape = QrModuleShape.Circle
        @Assert(connectedSvg != code.toSvg(options: solid))
        let boxes = qrFinderBoxes(code)
        var foundX: Int64 = -1
        var foundY: Int64 = -1
        for (y in 0..code.height()) {
            for (x in 0..(code.width() - 1)) {
                if (foundX < 0 && code.moduleAt(x, y) && code.moduleAt(x + 1, y) &&
                    qrModuleKind(code, x, y, boxes) == 0 && qrModuleKind(code, x + 1, y, boxes) == 0) {
                    foundX = x
                    foundY = y
                }
            }
        }
        @Assert(foundX >= 0)
        let connOptions = QrRenderOptions()
        connOptions.style.dataShape = QrModuleShape.Connected
        let connGeom = qrGeometry(code, connOptions)
        let connBitmap = SvgPngDecoder.decode(code.toPng(options: connOptions))
        let bridgeX = Int64(connGeom.x0 + (Float64(foundX) + 1.0) * connGeom.ms)
        let bridgeY = Int64(connGeom.y0 + (Float64(foundY) + 0.5) * connGeom.ms)
        @Assert(qrTestPixelDark(connBitmap.pixel(bridgeX, bridgeY)))
    }

    @TestCase
    public func gradientsBackgroundsAndEffects(): Unit {
        let code = qrTestMakeModel2()
        let options = QrRenderOptions()
        options.style.foregroundGradient = QrGradient.linear(start: "#ff0000", end: "#0000ff")
        options.style.backgroundGradient = QrGradient.radial(center: "#ffffff", edge: "#cccccc")
        let svg = code.toSvg(options: options)
        qrTestParseOk(svg)
        @Assert(svg.contains("linearGradient"))
        @Assert(svg.contains("radialGradient"))
        @Assert(svg.contains("qr-fg") && svg.contains("url(#qr-fg)"))
        @Assert(svg.contains("qr-bg") && svg.contains("url(#qr-bg)"))
        let shapes: Array<QrBackgroundShape> = [
            QrBackgroundShape.Rounded(0.1), QrBackgroundShape.Circle, QrBackgroundShape.Capsule,
            QrBackgroundShape.Hexagon, QrBackgroundShape.CustomPath("M0 0 H100 V100 H0 Z")
        ]
        for (shape in shapes) {
            let opts = QrRenderOptions()
            opts.style.backgroundShape = shape
            qrTestParseOk(code.toSvg(options: opts))
            let png = code.toPng(options: opts)
            @Assert(png.size > 8)
            if (shape == QrBackgroundShape.Circle || shape == QrBackgroundShape.Hexagon) {
                let bmp = SvgPngDecoder.decode(png)
                @Assert(bmp.pixel(0, 0).alpha < 0.01)
                @Assert(bmp.pixel(bmp.width / 2, bmp.height / 2).alpha > 0.99)
            }
        }
        let shadowOpts = QrRenderOptions()
        shadowOpts.style.shadow = true
        let shadowSvg = code.toSvg(options: shadowOpts)
        qrTestParseOk(shadowSvg)
        @Assert(shadowSvg.contains("filter") && shadowSvg.contains("feDropShadow"))
        @Assert(shadowSvg == code.toSvg(options: shadowOpts))
        let shadowPng1 = code.toPng(options: shadowOpts)
        let shadowPng2 = code.toPng(options: shadowOpts)
        @Assert(shadowPng1 == shadowPng2)
        let glowOpts = QrRenderOptions()
        glowOpts.style.glow = true
        let glowSvg = code.toSvg(options: glowOpts)
        qrTestParseOk(glowSvg)
        @Assert(glowSvg.contains("feDropShadow"))
        @Assert(glowSvg == code.toSvg(options: glowOpts))
        @Assert(code.toPng(options: shadowOpts).size > 8)
    }

    @TestCase
    public func logoAndFrame(): Unit {
        let code = qrTestMakeModel2()
        let base64Logo = QrLogo.fromPng([UInt8(1), UInt8(2), UInt8(3)])
        @Assert(base64Logo.href == "data:image/png;base64,AQID")
        let logo = QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2, rounding: 0.5)
        let options = QrRenderOptions()
        options.style.logo = Some(logo)
        let svg = code.toSvg(options: options)
        qrTestParseOk(svg)
        @Assert(svg.contains("data:image/png;base64,"))
        @Assert(svg.contains("qr-logo-clip"))
        let baseSvg = code.toSvg(options: QrRenderOptions())
        @Assert(svg != baseSvg)
        @Assert(svg.contains("fill-rule=\"evenodd\""))
        let baseDataCount = qrTestGroupPathCount(baseSvg, "qr-data")
        let logoDataCount = qrTestGroupPathCount(svg, "qr-data")
        @Assert(logoDataCount < baseDataCount)
        @Assert(qrTestGroupPaths(svg, "qr-finder") == qrTestGroupPaths(baseSvg, "qr-finder"))
        let logoGeom = qrGeometry(code, options)
        let logoBox = qrLogoBox(code, options, logoGeom)
        var clearedCount: Int64 = 0
        for (y in 0..code.height()) {
            for (x in 0..code.width()) {
                if (code.moduleAt(x, y) && qrCellCleared(code, x, y, logoGeom, logoBox)) {
                    clearedCount += 1
                    @Assert(!code.isFunctionModule(x, y))
                }
            }
        }
        @Assert(clearedCount > 0 && baseDataCount - logoDataCount == clearedCount)
        let png = code.toPng(options: options)
        @Assert(png.size > 8)
        let frame = QrFrame()
        frame.text = Some("扫码查看")
        frame.borderWidth = 1.0
        frame.borderColor = Some("#112233")
        let frameOptions = QrRenderOptions()
        frameOptions.style.frameStyle = Some(frame)
        let frameSvg = code.toSvg(options: frameOptions)
        qrTestParseOk(frameSvg)
        @Assert(frameSvg.contains("扫码查看"))
        @Assert(code.toPng(options: frameOptions).size > 8)
        let frameGeom = qrGeometry(code, frameOptions)
        let frameMetrics = qrFrameMetrics(frameGeom, frameOptions)
        @Assert(frameMetrics.finalW > frameGeom.canvasW && frameMetrics.finalH > frameGeom.canvasH)
        // 非法 Logo：非严格模式告警并渲染，严格模式抛 StyleUnsafe
        let badLogo = QrLogo(href: "http://example.com/logo.png")
        let badOptions = QrRenderOptions()
        badOptions.style.logo = Some(badLogo)
        let warnings = QrStyleValidator.validate(code, badOptions)
        @Assert(qrTestWarnContains(warnings, QrStyleWarningKind.InvalidLogo))
        qrTestParseOk(code.toSvg(options: badOptions))
        badOptions.strict = true
        qrTestExpectKind({ => code.toSvg(options: badOptions) }, QrErrorKind.StyleUnsafe)
    }

    @TestCase
    public func sunCodeCircularStyle(): Unit {
        let code = qrTestMakeModel2()
        let options = QrRenderOptions()
        options.style = QrStyle.sunCode()
        let svg = code.toSvg(options: options)
        qrTestParseOk(svg)
        @Assert(svg == code.toSvg(options: options))
        @Assert(svg.contains("qr-sun-rays"))
        @Assert(svg.contains("qr-sun-locators"))
        @Assert(svg.contains("qr-circle-clip"))
        @Assert(svg.contains("clip-path=\"url(#qr-circle-clip)\""))
        @Assert(!svg.contains("qr-finder"))
        let png = code.toPng(options: options)
        @Assert(png.size > 8)
        let bitmap = SvgPngDecoder.decode(png)
        @Assert(bitmap.width > 232 && bitmap.height == bitmap.width)
        @Assert(bitmap.pixel(0, 0).alpha < 0.01)
        let sunGeom = qrGeometry(code, options)
        let cx = sunGeom.canvasW / 2.0
        let cy = sunGeom.canvasH / 2.0
        let outerR = sunGeom.circleR
        @Assert(qrTestPixelLight(bitmap.pixel(Int64(cx), Int64(cy))))
        let a = outerR * 0.52
        let rb = outerR * 0.115
        let locators: Array<Array<Float64>> = [
            [cx - a, cy - a], [cx + a, cy - a], [cx - a, cy + a]
        ]
        for (loc in locators) {
            let lx = loc[0]
            let ly = loc[1]
            @Assert(qrTestPixelDark(bitmap.pixel(Int64(lx), Int64(ly))))
            @Assert(qrTestPixelLight(bitmap.pixel(Int64(lx + 0.44 * rb), Int64(ly))))
            @Assert(qrTestPixelDark(bitmap.pixel(Int64(lx + 0.84 * rb), Int64(ly))))
            @Assert(qrTestPixelLight(bitmap.pixel(Int64(lx + 1.12 * rb), Int64(ly))))
        }
        let ax = cx + a
        let ay = cy + a
        @Assert(qrTestPixelDark(bitmap.pixel(Int64(ax), Int64(ay))))
        @Assert(qrTestPixelLight(bitmap.pixel(Int64(ax + 0.40 * rb), Int64(ay))))
        var darkSamples: Int64 = 0
        for (deg in 0..360) {
            let angle = Float64(deg) * 3.141592653589793 / 180.0
            let px = Int64(cx + cos(angle) * outerR * 0.82)
            let py = Int64(cy + sin(angle) * outerR * 0.82)
            if (qrTestPixelDark(bitmap.pixel(px, py))) {
                darkSamples += 1
            }
        }
        @Assert(darkSamples > 8)
        let logoOptions = QrRenderOptions()
        logoOptions.style = QrStyle.sunCode(logo: Some(QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2, rounding: 0.5)))
        let logoSvg = code.toSvg(options: logoOptions)
        qrTestParseOk(logoSvg)
        @Assert(logoSvg.contains("qr-logo-clip") && logoSvg.contains("data:image/png;base64,"))
        @Assert(code.toPng(options: logoOptions).size > 8)
        @Assert(qrTestGroupPaths(logoSvg, "qr-sun-locators") == qrTestGroupPaths(svg, "qr-sun-locators"))
        @Assert(qrTestGroupPaths(logoSvg, "qr-sun-rays") != qrTestGroupPaths(svg, "qr-sun-rays"))
        let microOptions = QrEncodeOptions()
        microOptions.family = QrFamily.MicroQr
        microOptions.version = Some(QrVersion.Micro(2))
        microOptions.ecc = QrEccLevel.L
        let micro = QrEncoder.encode("12345", options: microOptions)
        let microRender = QrRenderOptions()
        microRender.style = QrStyle.sunCode()
        qrTestParseOk(micro.toSvg(options: microRender))
        @Assert(micro.toPng(options: microRender).size > 8)
        let rmqrOptions = QrEncodeOptions()
        rmqrOptions.family = QrFamily.Rmqr
        rmqrOptions.version = Some(QrVersion.Rmqr(7, 43))
        rmqrOptions.ecc = QrEccLevel.M
        let rmqr = QrEncoder.encode("12", options: rmqrOptions)
        let rmqrRender = QrRenderOptions()
        rmqrRender.style = QrStyle.sunCode()
        qrTestParseOk(rmqr.toSvg(options: rmqrRender))
        @Assert(rmqr.toPng(options: rmqrRender).size > 8)
        let geom = qrGeometry(rmqr, rmqrRender)
        let centerX = geom.canvasW / 2.0
        let centerY = geom.canvasH / 2.0
        let corners: Array<Array<Float64>> = [
            [geom.x0, geom.y0],
            [geom.x0 + Float64(rmqr.width()) * geom.ms, geom.y0],
            [geom.x0, geom.y0 + Float64(rmqr.height()) * geom.ms],
            [geom.x0 + Float64(rmqr.width()) * geom.ms, geom.y0 + Float64(rmqr.height()) * geom.ms]
        ]
        for (corner in corners) {
            let dx = corner[0] - centerX
            let dy = corner[1] - centerY
            @Assert(sqrt(dx * dx + dy * dy) <= geom.circleR + 0.001)
        }
    }

    @TestCase
    public func validatorAndWarnings(): Unit {
        let code = qrTestMakeModel2()
        let clean = QrRenderOptions()
        @Assert(QrStyleValidator.validate(code, clean).size == 0)
        @Assert((QrStyleValidator.contrastRatio("#000000", "#ffffff") - 21.0) < 0.01)
        @Assert((QrStyleValidator.contrastRatio("#ffffff", "#ffffff") - 1.0) < 0.001)
        // SmallQuietZone
        let small = QrRenderOptions()
        small.margin = Some(1)
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, small), QrStyleWarningKind.SmallQuietZone))
        small.strict = true
        qrTestExpectKind({ => code.toSvg(options: small) }, QrErrorKind.StyleUnsafe)
        // LowContrast
        let contrast = QrRenderOptions()
        contrast.foreground = "#777777"
        contrast.background = Some("#888888")
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, contrast), QrStyleWarningKind.LowContrast))
        // InvalidColor
        let badColor = QrRenderOptions()
        badColor.foreground = "not-a-color"
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, badColor), QrStyleWarningKind.InvalidColor))
        qrTestParseOk(code.toSvg(options: badColor))
        // LargeLogo + LowEccForLogo
        let logo = QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.3)
        let logoOptions = QrRenderOptions()
        logoOptions.style.logo = Some(logo)
        let logoWarnings = QrStyleValidator.validate(code, logoOptions)
        @Assert(qrTestWarnContains(logoWarnings, QrStyleWarningKind.LargeLogo))
        @Assert(qrTestWarnContains(logoWarnings, QrStyleWarningKind.LowEccForLogo))
        // 高纠错等级不再报 LowEccForLogo
        let highOptions = QrEncodeOptions()
        highOptions.version = Some(QrVersion.Model2(2))
        highOptions.ecc = QrEccLevel.H
        let highCode = QrEncoder.encode("HELLO WORLD", options: highOptions)
        let smallLogo = QrRenderOptions()
        smallLogo.style.logo = Some(QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2))
        @Assert(!qrTestWarnContains(QrStyleValidator.validate(highCode, smallLogo), QrStyleWarningKind.LowEccForLogo))
        // NonStandardModuleCoverage
        let coverage = QrRenderOptions()
        coverage.style.moduleInset = 0.5
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, coverage), QrStyleWarningKind.NonStandardModuleCoverage))
        // UnsupportedShape
        let shape = QrRenderOptions()
        shape.style.dataShape = QrModuleShape.RoundedSquare(0.9)
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, shape), QrStyleWarningKind.UnsupportedShape))
        let pathShape = QrRenderOptions()
        pathShape.style.dataShape = QrModuleShape.CustomPath("not a path")
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, pathShape), QrStyleWarningKind.UnsupportedShape))
    }

    @TestCase
    public func pngOutputAndFiles(): Unit {
        let code = qrTestMakeModel2()
        let options = QrRenderOptions()
        let png = code.toPng(options: options)
        @Assert(png[0] == UInt8(0x89) && png[1] == UInt8(0x50) && png[2] == UInt8(0x4E) && png[3] == UInt8(0x47))
        let bitmap = SvgPngDecoder.decode(png)
        @Assert(bitmap.width == 232 && bitmap.height == 232)
        // 定位图案左上角 (0,0) 模块中心为深色；静区为浅色
        let darkPixel = bitmap.pixel(4 * 8 + 4, 4 * 8 + 4)
        @Assert(darkPixel.red == 0 && darkPixel.green == 0 && darkPixel.blue == 0)
        let quietPixel = bitmap.pixel(2, 2)
        @Assert(quietPixel.red == 255 && quietPixel.green == 255 && quietPixel.blue == 255)
        let scaled = QrRenderOptions()
        scaled.pngWidth = Some(512)
        let scaledBitmap = SvgPngDecoder.decode(code.toPng(options: scaled))
        @Assert(scaledBitmap.width == 512 && scaledBitmap.height == 512)
        let tooBig = QrRenderOptions()
        tooBig.pngWidth = Some(20000)
        tooBig.pngHeight = Some(20000)
        qrTestExpectKind({ => code.toPng(options: tooBig) }, QrErrorKind.RenderError)
        let tag = getProcessId().toString()
        let svgPath = "/tmp/f_qrcode_test_${tag}.svg"
        let pngPath = "/tmp/f_qrcode_test_${tag}.png"
        code.saveSvg(svgPath, options: options)
        code.savePng(pngPath, options: options)
        @Assert(exists(svgPath) && exists(pngPath))
        remove(svgPath)
        remove(pngPath)
        @Assert(!exists(svgPath) && !exists(pngPath))
        qrTestExpectKind({ => code.saveSvg("/no/such/dir/qr_test.svg", options: options) }, QrErrorKind.RenderError)
        qrTestExpectKind({ => code.savePng("/no/such/dir/qr_test.png", options: options) }, QrErrorKind.RenderError)
    }

    @TestCase
    public func presetsAndWarningOrder(): Unit {
        let code = qrTestMakeModel2()
        let presetOptions = QrRenderOptions()
        presetOptions.style = QrStyle.dots()
        let manualStyle = QrStyle()
        manualStyle.dataShape = QrModuleShape.Circle
        manualStyle.finderShape = QrFinderShape.Circle
        manualStyle.moduleInset = 0.05
        let manualOptions = QrRenderOptions()
        manualOptions.style = manualStyle
        @Assert(code.toSvg(options: presetOptions) == code.toSvg(options: manualOptions))
        let roundedOptions = QrRenderOptions()
        roundedOptions.style = QrStyle.rounded()
        let roundedSvg = code.toSvg(options: roundedOptions)
        let modifiedStyle = QrStyle.rounded()
        modifiedStyle.finderShape = QrFinderShape.Leaf
        let modifiedOptions = QrRenderOptions()
        modifiedOptions.style = modifiedStyle
        let modifiedSvg = code.toSvg(options: modifiedOptions)
        qrTestParseOk(modifiedSvg)
        @Assert(modifiedSvg != roundedSvg)
        let logo = QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2)
        let frame = QrFrame()
        frame.text = Some("SCAN")
        let presets: Array<QrStyle> = [
            QrStyle.classic(), QrStyle.rounded(), QrStyle.dots(), QrStyle.liquid(),
            QrStyle.gradient(start: "#0d47a1", end: "#00c853"), QrStyle.neon(),
            QrStyle.image(logo: logo), QrStyle.frame(frame: frame),
            QrStyle.sunCode(logo: Some(logo))
        ]
        for (style in presets) {
            let renderOptions = QrRenderOptions()
            renderOptions.style = style
            qrTestParseOk(code.toSvg(options: renderOptions))
            @Assert(code.toPng(options: renderOptions).size > 8)
        }
        let neonOptions = QrRenderOptions()
        neonOptions.style = QrStyle.neon()
        @Assert(code.toSvg(options: neonOptions).contains("feDropShadow"))
        let gradientOptions = QrRenderOptions()
        gradientOptions.style = QrStyle.gradient(start: "#0d47a1", end: "#00c853")
        @Assert(code.toSvg(options: gradientOptions).contains("linearGradient"))
        let orderOptions = QrRenderOptions()
        orderOptions.margin = Some(1)
        orderOptions.foreground = "#777777"
        orderOptions.background = Some("#888888")
        orderOptions.style.logo = Some(QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.3))
        orderOptions.style.moduleInset = 0.5
        let warnings = QrStyleValidator.validate(code, orderOptions)
        let kinds = ArrayList<QrStyleWarningKind>()
        for (warning in warnings) {
            kinds.add(warning.kind)
        }
        @Assert(kinds.size == 6)
        @Assert(kinds[0] == QrStyleWarningKind.SmallQuietZone)
        @Assert(kinds[1] == QrStyleWarningKind.LowContrast)
        @Assert(kinds[2] == QrStyleWarningKind.LargeLogo)
        @Assert(kinds[3] == QrStyleWarningKind.LowEccForLogo)
        @Assert(kinds[4] == QrStyleWarningKind.LogoOverlapsFunctionPattern)
        @Assert(kinds[5] == QrStyleWarningKind.NonStandardModuleCoverage)
    }

    @TestCase
    public func logoSafetyAndColorValidation(): Unit {
        let code = qrTestMakeModel2()
        // Frame / Logo 颜色字段校验
        let frameBg = QrRenderOptions()
        let badBgFrame = QrFrame()
        badBgFrame.background = Some("bad-bg")
        frameBg.style.frameStyle = Some(badBgFrame)
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, frameBg), QrStyleWarningKind.InvalidColor))
        let frameBorder = QrRenderOptions()
        let badBorderFrame = QrFrame()
        badBorderFrame.borderColor = Some("bad-border")
        frameBorder.style.frameStyle = Some(badBorderFrame)
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, frameBorder), QrStyleWarningKind.InvalidColor))
        let frameFg = QrRenderOptions()
        let badFgFrame = QrFrame()
        badFgFrame.foreground = "bad-fg"
        frameFg.style.frameStyle = Some(badFgFrame)
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, frameFg), QrStyleWarningKind.InvalidColor))
        let logoBg = QrRenderOptions()
        logoBg.style.logo = Some(QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2, background: Some("bad-logo-bg")))
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, logoBg), QrStyleWarningKind.InvalidColor))
        // ratio <= 0 不产生任何 Logo 告警
        let zeroLogo = QrRenderOptions()
        zeroLogo.style.logo = Some(QrLogo(href: "http://bad.example/logo.png", ratio: 0.0))
        @Assert(QrStyleValidator.validate(code, zeroLogo).size == 0)
        // Logo 与功能图案重叠：告警 + 确定性收缩 + strict 抛 StyleUnsafe
        let overlapOptions = QrRenderOptions()
        overlapOptions.style.logo = Some(QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2))
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, overlapOptions), QrStyleWarningKind.LogoOverlapsFunctionPattern))
        let fit = qrLogoFit(code, QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2))
        @Assert(fit.overlaps && fit.enabled)
        let overlapGeom = qrGeometry(code, overlapOptions)
        let shrinkBox = qrLogoBox(code, overlapOptions, overlapGeom)
        @Assert(shrinkBox.hasLogo && shrinkBox.size < 0.2 * 21.0 * overlapGeom.ms)
        qrTestParseOk(code.toSvg(options: overlapOptions))
        @Assert(code.toPng(options: overlapOptions).size > 8)
        for (y in 0..code.height()) {
            for (x in 0..code.width()) {
                if (code.isFunctionModule(x, y)) {
                    let centerX = overlapGeom.x0 + (Float64(x) + 0.5) * overlapGeom.ms
                    let centerY = overlapGeom.y0 + (Float64(y) + 0.5) * overlapGeom.ms
                    let insideClear = centerX > shrinkBox.clearX &&
                        centerX < shrinkBox.clearX + shrinkBox.clearSize &&
                        centerY > shrinkBox.clearY &&
                        centerY < shrinkBox.clearY + shrinkBox.clearSize
                    @Assert(!insideClear)
                }
            }
        }
        let strictOverlap = QrRenderOptions()
        strictOverlap.style.logo = Some(QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2))
        strictOverlap.strict = true
        qrTestExpectKind({ => code.toSvg(options: strictOverlap) }, QrErrorKind.StyleUnsafe)
        // Micro M1：中心被功能图案占据，跳过 Logo
        let microM1Options = QrEncodeOptions()
        microM1Options.family = QrFamily.MicroQr
        microM1Options.version = Some(QrVersion.Micro(1))
        microM1Options.mode = Some(QrMode.Numeric)
        let microM1 = QrEncoder.encode("1", options: microM1Options)
        let microLogoSettings = QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2)
        let microFit = qrLogoFit(microM1, microLogoSettings)
        @Assert(microFit.overlaps && !microFit.enabled)
        let microRender = QrRenderOptions()
        microRender.style.logo = Some(microLogoSettings)
        @Assert(qrTestWarnContains(QrStyleValidator.validate(microM1, microRender), QrStyleWarningKind.LogoOverlapsFunctionPattern))
        let microGeom = qrGeometry(microM1, microRender)
        @Assert(!qrLogoBox(microM1, microRender, microGeom).hasLogo)
        let microSvg = microM1.toSvg(options: microRender)
        qrTestParseOk(microSvg)
        @Assert(!microSvg.contains("qr-logo"))
        @Assert(microM1.toPng(options: microRender).size > 8)
        microRender.strict = true
        qrTestExpectKind({ => microM1.toSvg(options: microRender) }, QrErrorKind.StyleUnsafe)
        // rMQR R7x43：Logo 无法容纳 → 跳过
        let rmqrOptions = QrEncodeOptions()
        rmqrOptions.family = QrFamily.Rmqr
        rmqrOptions.version = Some(QrVersion.Rmqr(7, 43))
        rmqrOptions.ecc = QrEccLevel.M
        let rmqrCode = QrEncoder.encode("12", options: rmqrOptions)
        let rmqrLogo = QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2)
        let rmqrFit = qrLogoFit(rmqrCode, rmqrLogo)
        @Assert(rmqrFit.overlaps && !rmqrFit.enabled)
        let rmqrRender = QrRenderOptions()
        rmqrRender.style.logo = Some(rmqrLogo)
        @Assert(qrTestWarnContains(QrStyleValidator.validate(rmqrCode, rmqrRender), QrStyleWarningKind.LogoOverlapsFunctionPattern))
        let rmqrSvg = rmqrCode.toSvg(options: rmqrRender)
        qrTestParseOk(rmqrSvg)
        @Assert(!rmqrSvg.contains("qr-logo"))
        @Assert(rmqrCode.toPng(options: rmqrRender).size > 8)
    }

    @TestCase
    public func sunCodeValidationAndStyleRegions(): Unit {
        let code = qrTestMakeModel2()
        let sunOptions = QrRenderOptions()
        sunOptions.style = QrStyle.sunCode()
        @Assert(QrStyleValidator.validate(code, sunOptions).size == 0)
        qrTestParseOk(code.toSvg(options: sunOptions))
        let badSun = QrRenderOptions()
        badSun.style = QrStyle.sunCode(logo: Some(QrLogo(href: "http://bad.example/logo.png", ratio: 0.2)))
        @Assert(qrTestWarnContains(QrStyleValidator.validate(code, badSun), QrStyleWarningKind.InvalidLogo))
        badSun.strict = true
        qrTestExpectKind({ => code.toSvg(options: badSun) }, QrErrorKind.StyleUnsafe)
        // 圆形布局跳过 Logo 重叠检查（保持辐射行为）
        let sunLogo = QrRenderOptions()
        sunLogo.style = QrStyle.sunCode(logo: Some(QrLogo(href: QR_TEST_PNG_DATA_URI, ratio: 0.2)))
        @Assert(!qrTestWarnContains(QrStyleValidator.validate(code, sunLogo), QrStyleWarningKind.LogoOverlapsFunctionPattern))
        qrTestParseOk(code.toSvg(options: sunLogo))
        // v2 Model 2：alignmentShape / timingShape / 区域配色 / moduleInset
        let v2Options = QrEncodeOptions()
        v2Options.version = Some(QrVersion.Model2(2))
        v2Options.ecc = QrEccLevel.M
        let v2 = QrEncoder.encode("HELLO WORLD", options: v2Options)
        let styled = QrRenderOptions()
        styled.style.alignmentShape = Some(QrModuleShape.Circle)
        styled.style.timingShape = Some(QrModuleShape.Triangle)
        styled.style.alignmentColor = Some("#ff0000")
        styled.style.timingColor = Some("#00ff00")
        styled.style.moduleInset = 0.1
        let svg = v2.toSvg(options: styled)
        qrTestParseOk(svg)
        @Assert(svg.contains("qr-alignment") && svg.contains("qr-timing"))
        @Assert(svg.contains("#ff0000") && svg.contains("#00ff00"))
        let bitmap = SvgPngDecoder.decode(v2.toPng(options: styled))
        let geom = qrGeometry(v2, styled)
        let ax = Int64(geom.x0 + 18.5 * geom.ms)
        let ay = Int64(geom.y0 + 18.5 * geom.ms)
        let color = bitmap.pixel(ax, ay)
        @Assert(color.red > 150 && color.green < 80 && color.blue < 80)
        let inset = QrRenderOptions()
        inset.style.moduleInset = 0.1
        let insetSvg = code.toSvg(options: inset)
        qrTestParseOk(insetSvg)
        @Assert(insetSvg != code.toSvg())
        qrTestAssertModuleCenters(code, inset)
    }
}
