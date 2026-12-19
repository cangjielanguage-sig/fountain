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

internal func qrTestExpectKind(action: () -> Unit, kind: QrErrorKind): Unit {
    try {
        action()
    } catch (error: QrException) {
        @Assert(error.kind == kind)
        return
    }
    throw Exception("期望抛出 QrException(${kind})，实际没有抛出")
}

internal func qrTestHasMode(modes: Array<QrMode>, mode: QrMode): Bool {
    for (m in modes) {
        if (m == mode) {
            return true
        }
    }
    false
}

@Test
public class QrBase_test {
    @TestCase
    public func typesAndToString(): Unit {
        @Assert(QrFamily.QrModel2.toString() == "QrModel2")
        @Assert(QrFamily.MicroQr.toString() == "MicroQr")
        @Assert(QrFamily.Rmqr.toString() == "Rmqr")
        @Assert(QrVersion.Model2(7).toString() == "7")
        @Assert(QrVersion.Micro(1).toString() == "M1")
        @Assert(QrVersion.Rmqr(7, 43).toString() == "R7x43")
        @Assert(QrVersion.v(3) == QrVersion.Model2(3))
        @Assert(QrVersion.m(4) == QrVersion.Micro(4))
        @Assert(QrVersion.rmqr(11, 77) == QrVersion.Rmqr(11, 77))
        @Assert(QrVersion.Model2(1) != QrVersion.Micro(1))
        @Assert(QrEccLevel.L.toString() == "L")
        @Assert(QrEccLevel.M.toString() == "M")
        @Assert(QrEccLevel.Q.toString() == "Q")
        @Assert(QrEccLevel.H.toString() == "H")
        @Assert(QrMode.Numeric.toString() == "Numeric")
        @Assert(QrMode.StructuredAppend.toString() == "StructuredAppend")
        @Assert(QrTextEncoding.Utf8.toString() == "Utf8")
        @Assert(QrTextEncoding.Iso8859_1.toString() == "Iso8859_1")
        let info = QrStructuredAppendInfo(index: 0, total: 2, parity: 0x5A)
        @Assert(info.index == 0 && info.total == 2 && info.parity == 0x5A)
    }

    @TestCase
    public func exceptionCarriesKind(): Unit {
        let error = QrException("boom", kind: QrErrorKind.DataTooLong)
        @Assert(error.kind == QrErrorKind.DataTooLong)
        @Assert(error.message.contains("boom"))
        @Assert(QrErrorKind.InvalidArgument != QrErrorKind.Unsupported)
        @Assert(QrErrorKind.StyleUnsafe.toString() == "StyleUnsafe")
    }

    @TestCase
    public func matrixBasics(): Unit {
        let matrix = QrMatrix(21, 21)
        @Assert(matrix.width() == 21 && matrix.height() == 21)
        @Assert(!matrix.get(0, 0))
        matrix.set(0, 0, true)
        matrix.set(20, 20, false)
        @Assert(matrix.get(0, 0))
        @Assert(!matrix.get(20, 20))
        qrTestExpectKind({ => matrix.get(21, 0) }, QrErrorKind.InvalidArgument)
        qrTestExpectKind({ => matrix.set(-1, 0, true) }, QrErrorKind.InvalidArgument)
        qrTestExpectKind({ => QrMatrix(0, 1) }, QrErrorKind.InvalidArgument)
        qrTestExpectKind({ => QrMatrix(178, 1) }, QrErrorKind.InvalidArgument)
        qrTestExpectKind({ => QrMatrix(1, 178) }, QrErrorKind.InvalidArgument)
        let maxMatrix = QrMatrix(177, 177)
        @Assert(maxMatrix.width() == 177 && maxMatrix.height() == 177)
    }

    @TestCase
    public func matrixQuietZoneAndLines(): Unit {
        let matrix = QrMatrix(3, 2)
        matrix.set(0, 0, true)
        matrix.set(2, 1, true)
        let padded = matrix.withQuietZone(2)
        @Assert(padded.width() == 7 && padded.height() == 6)
        @Assert(matrix.width() == 3 && matrix.height() == 2)
        @Assert(padded.get(2, 2))
        @Assert(padded.get(4, 3))
        @Assert(!padded.get(0, 0))
        @Assert(!padded.get(1, 1))
        @Assert(matrix.toLines() == ["#..", "..#"])
        @Assert(padded.toLines()[1] == ".......")
    }

    @TestCase
    public func galoisAndReedSolomon(): Unit {
        @Assert(qrGfMul(2, 0x80) == 0x1D)
        @Assert(qrGfMul(3, 5) == qrGfMul(5, 3))
        @Assert(qrGfDiv(qrGfMul(123, 45), 45) == 123)
        @Assert(qrGfExp(qrGfLog(200)) == 200)
        let rs7 = qrRsEncode([32, 91, 11, 120, 209, 114, 220, 77, 67, 64, 236, 17, 236], 7)
        @Assert(rs7 == [159, 234, 60, 167, 51, 102, 147])
        let rs10 = qrRsEncode([16, 32, 12, 86, 97, 128, 236, 17, 236], 10)
        @Assert(rs10 == [248, 17, 49, 14, 76, 48, 137, 168, 208, 193])
    }

    @TestCase
    public func bchVectors(): Unit {
        @Assert(qrFormatBits(QrEccLevel.L, 0) == 0x77c4)
        @Assert(qrFormatBits(QrEccLevel.M, 0) == 0x5412)
        @Assert(qrFormatBits(QrEccLevel.Q, 0) == 0x355f)
        @Assert(qrFormatBits(QrEccLevel.H, 0) == 0x1689)
        @Assert(qrFormatBits(QrEccLevel.L, 7) == 0x6976)
        @Assert(qrVersionBits(7) == 0x7c94)
        @Assert(qrVersionBits(40) == 0x28c69)
        @Assert(qrMicroFormatBits(1, None, 0) == 0x4445)
        @Assert(qrMicroFormatBits(2, Some(QrEccLevel.L), 0) == 0x55ae)
        @Assert(qrMicroFormatBits(4, Some(QrEccLevel.Q), 0) == 0x34e3)
        @Assert(qrRmqrFormatBits(0, false) == 0)
        @Assert(qrRmqrFormatBits(31, true) == 0x3FB85)
        @Assert((qrRmqrFormatBits(31, true) ^ 0x1FAB2) == 0x20137)
        @Assert((qrRmqrFormatBits(31, true) ^ 0x20A7B) == 0x1F1FE)
    }

    @TestCase
    public func capacityAnchors(): Unit {
        @Assert(QrEncoder.capacityBits(QrVersion.Model2(1), Some(QrEccLevel.L)) == 152)
        @Assert(QrEncoder.capacityBits(QrVersion.Model2(40), Some(QrEccLevel.L)) == 23648)
        @Assert(QrEncoder.capacityBits(QrVersion.Model2(1), Some(QrEccLevel.H)) == 72)
        @Assert(QrEncoder.capacityBits(QrVersion.Micro(1), None) == 20)
        @Assert(QrEncoder.capacityBits(QrVersion.Micro(4), Some(QrEccLevel.Q)) == 80)
        @Assert(QrEncoder.capacityBits(QrVersion.Rmqr(7, 43), Some(QrEccLevel.M)) == 48)
        @Assert(QrEncoder.capacityBits(QrVersion.Rmqr(17, 139), Some(QrEccLevel.H)) == 608)
        qrTestExpectKind({ => QrEncoder.capacityBits(QrVersion.Model2(41), Some(QrEccLevel.L)) }, QrErrorKind.InvalidVersion)
        qrTestExpectKind({ => QrEncoder.capacityBits(QrVersion.Rmqr(14, 55), Some(QrEccLevel.M)) }, QrErrorKind.InvalidVersion)
        qrTestExpectKind({ => QrEncoder.capacityBits(QrVersion.Micro(2), Some(QrEccLevel.Q)) }, QrErrorKind.Unsupported)
        qrTestExpectKind({ => QrEncoder.capacityBits(QrVersion.Rmqr(7, 43), Some(QrEccLevel.L)) }, QrErrorKind.Unsupported)
    }

    @TestCase
    public func supportedModesQuery(): Unit {
        let m1 = QrEncoder.supportedModes(QrVersion.Micro(1), None)
        @Assert(m1.size == 1 && m1[0] == QrMode.Numeric)
        let m2 = QrEncoder.supportedModes(QrVersion.Micro(2), Some(QrEccLevel.L))
        @Assert(m2.size == 2 && qrTestHasMode(m2, QrMode.Numeric) && qrTestHasMode(m2, QrMode.Alphanumeric))
        let qr = QrEncoder.supportedModes(QrVersion.Model2(1), Some(QrEccLevel.M))
        @Assert(qrTestHasMode(qr, QrMode.Numeric) && qrTestHasMode(qr, QrMode.Alphanumeric))
        @Assert(qrTestHasMode(qr, QrMode.Byte) && qrTestHasMode(qr, QrMode.Kanji))
        @Assert(qrTestHasMode(qr, QrMode.Hanzi) && qrTestHasMode(qr, QrMode.Eci))
        @Assert(qrTestHasMode(qr, QrMode.Fnc1First) && qrTestHasMode(qr, QrMode.Fnc1Second))
        @Assert(qrTestHasMode(qr, QrMode.StructuredAppend))
        let rmqr = QrEncoder.supportedModes(QrVersion.Rmqr(7, 43), Some(QrEccLevel.M))
        @Assert(rmqr.size == 4)
    }

    @TestCase
    public func versionValidationAtEntry(): Unit {
        let zero = QrEncodeOptions()
        zero.version = Some(QrVersion.Model2(0))
        qrTestExpectKind({ => QrEncoder.encode("1", options: zero) }, QrErrorKind.InvalidVersion)
        let m5 = QrEncodeOptions()
        m5.family = QrFamily.MicroQr
        m5.version = Some(QrVersion.Micro(5))
        qrTestExpectKind({ => QrEncoder.encode("1", options: m5) }, QrErrorKind.InvalidVersion)
        qrTestExpectKind({ => QrEncoder.capacityBits(QrVersion.Micro(5), Some(QrEccLevel.L)) }, QrErrorKind.InvalidVersion)
        qrTestExpectKind({ => QrEncoder.capacityBits(QrVersion.Model2(0), Some(QrEccLevel.L)) }, QrErrorKind.InvalidVersion)
    }

    @TestCase
    public func metadataAndFunctionFlags(): Unit {
        let options = QrEncodeOptions()
        options.version = Some(QrVersion.Model2(1))
        options.ecc = QrEccLevel.Q
        let code = QrEncoder.encode("HELLO WORLD", options: options)
        @Assert(code.family() == QrFamily.QrModel2)
        @Assert(code.version() == QrVersion.Model2(1))
        match (code.ecc()) {
            case Some(level) => @Assert(level == QrEccLevel.Q)
            case None => throw Exception("Model 2 应带纠错等级")
        }
        @Assert(code.width() == 21 && code.height() == 21)
        @Assert(code.quietZone() == 4)
        @Assert(code.mask() >= 0 && code.mask() <= 7)
        for (xy in [[0, 0], [3, 3], [20, 0], [0, 20], [10, 10]]) {
            @Assert(code.moduleAt(xy[0], xy[1]) == code.matrix().get(xy[0], xy[1]))
        }
        @Assert(code.moduleAt(0, 0))
        // Micro QR 功能模块标记：定位、时序、格式信息区
        let microOptions = QrEncodeOptions()
        microOptions.family = QrFamily.MicroQr
        microOptions.version = Some(QrVersion.Micro(2))
        microOptions.ecc = QrEccLevel.L
        let micro = QrEncoder.encode("12345", options: microOptions)
        @Assert(micro.isFunctionModule(0, 0) && micro.isFunctionModule(3, 3))
        @Assert(micro.isFunctionModule(0, 8))
        @Assert(micro.isFunctionModule(8, 4))
        @Assert(micro.quietZone() == 2)
        // rMQR 功能模块标记：主/副定位、角部、时序、对齐、格式信息
        let rmqrOptions = QrEncodeOptions()
        rmqrOptions.family = QrFamily.Rmqr
        rmqrOptions.version = Some(QrVersion.Rmqr(7, 43))
        rmqrOptions.ecc = QrEccLevel.M
        let rmqr = QrEncoder.encode("12", options: rmqrOptions)
        @Assert(rmqr.isFunctionModule(0, 0) && rmqr.isFunctionModule(3, 3))
        @Assert(rmqr.isFunctionModule(42, 6))
        @Assert(rmqr.isFunctionModule(7, 1))
        @Assert(rmqr.isFunctionModule(8, 1))
        @Assert(rmqr.isFunctionModule(20, 0))
        @Assert(rmqr.quietZone() == 2)
    }

    @TestCase
    public func determinismAndImmutability(): Unit {
        let options = QrEncodeOptions()
        options.version = Some(QrVersion.Model2(1))
        options.ecc = QrEccLevel.M
        let first = QrEncoder.encode("HELLO WORLD", options: options)
        let second = QrEncoder.encode("HELLO WORLD", options: options)
        @Assert(first.matrix().toLines() == second.matrix().toLines())
        @Assert(first.mask() == second.mask())
        @Assert(first.version() == second.version())
        let before = first.matrix().toLines()
        let svg = first.toSvg()
        let png = first.toPng()
        @Assert(svg.size > 0 && png.size > 0)
        @Assert(first.matrix().toLines() == before)
    }

    @TestCase
    public func defensiveCopiesAndWarningsContract(): Unit {
        let options = QrEncodeOptions()
        options.version = Some(QrVersion.Model2(1))
        options.ecc = QrEccLevel.M
        let code = QrEncoder.encode("HELLO WORLD", options: options)
        let originalMode = code.segments()[0].mode
        var segs = code.segments()
        segs[0] = QrSegment.numeric("123")
        @Assert(code.segments()[0].mode == originalMode)
        @Assert(code.warnings().size == 0)
        // 构造带编码期告警的 QrCode，验证防御性拷贝
        var warns: Array<QrStyleWarning> = [
            QrStyleWarning(kind: QrStyleWarningKind.LowContrast, message: "encoding-warning")
        ]
        let manual = QrCode(
            family: QrFamily.QrModel2, version: QrVersion.Model2(1), ecc: Some(QrEccLevel.M),
            mask: 0, matrix: QrMatrix(21, 21), quietZone: 4, segments: [QrSegment.numeric("1")],
            eci: None, structuredAppend: None, functionFlags: Array<Bool>(441, repeat: false),
            warnings: warns
        )
        warns[0] = QrStyleWarning(kind: QrStyleWarningKind.InvalidColor, message: "changed")
        @Assert(manual.warnings().size == 1)
        @Assert(manual.warnings()[0].kind == QrStyleWarningKind.LowContrast)
        var returned = manual.warnings()
        returned[0] = QrStyleWarning(kind: QrStyleWarningKind.InvalidLogo, message: "mutated")
        @Assert(manual.warnings()[0].kind == QrStyleWarningKind.LowContrast)
        // 样式告警只由 validate 返回，编码结果不被渲染隐式修改
        let badStyle = QrRenderOptions()
        badStyle.foreground = "#777777"
        badStyle.background = Some("#888888")
        let styleWarnings = QrStyleValidator.validate(code, badStyle)
        @Assert(qrTestWarnContains(styleWarnings, QrStyleWarningKind.LowContrast))
        @Assert(code.warnings().size == 0)
        let linesBefore = code.matrix().toLines()
        qrTestParseOk(code.toSvg(options: badStyle))
        @Assert(code.matrix().toLines() == linesBefore)
        @Assert(code.warnings().size == 0)
    }

    @TestCase
    public func tableCompleteness(): Unit {
        @Assert(QR_MODEL2_ECC.size == 40)
        for (row in QR_MODEL2_ECC) {
            @Assert(row.size == 4)
            for (groups in row) {
                @Assert(groups.size >= 1 && groups.size <= 2)
                for (group in groups) {
                    @Assert(group.count > 0 && group.data > 0 && group.total >= group.data)
                }
            }
        }
        @Assert(QR_MODEL2_ALIGN.size == 40)
        @Assert(QR_MODEL2_ALIGN[0].size == 0)
        @Assert(QR_MODEL2_ALIGN[1] == [6, 18])
        @Assert(QR_MODEL2_ALIGN[5] == [6, 34])
        @Assert(QR_MODEL2_ALIGN[6] == [6, 22, 38])
        @Assert(QR_MODEL2_ALIGN[39] == [6, 30, 58, 86, 114, 142, 170])
        @Assert(QR_MODEL2_REMAINDER.size == 40)
        @Assert(QR_MODEL2_REMAINDER[0] == 0)
        @Assert(QR_MODEL2_REMAINDER[1] == 7)
        @Assert(QR_MODEL2_REMAINDER[13] == 3)
        @Assert(QR_MODEL2_REMAINDER[21] == 4)
        @Assert(QR_MICRO_SPECS.size == 4)
        @Assert(QR_MICRO_SPECS[0].levels.size == 1)
        @Assert(QR_MICRO_SPECS[1].levels.size == 2)
        @Assert(QR_MICRO_SPECS[2].levels.size == 2)
        @Assert(QR_MICRO_SPECS[3].levels.size == 3)
        @Assert(QR_RMQR_SPECS.size == 32)
        for (spec in QR_RMQR_SPECS) {
            @Assert(spec.groupsM.size >= 1 && spec.groupsH.size >= 1)
            @Assert(spec.totalCodewords > 0 && spec.dataBitsM > 0 && spec.dataBitsH > 0)
        }
        @Assert(qrRmqrFind(7, 43).isSome() && qrRmqrFind(17, 139).isSome())
        @Assert(qrRmqrFind(14, 55).isNone())
        let spec7 = match (qrRmqrFind(7, 43)) {
            case Some(value) => value
            case None => throw Exception("缺少 R7x43 规格")
        }
        @Assert(spec7.totalCodewords == 13)
        let spec17 = match (qrRmqrFind(17, 139)) {
            case Some(value) => value
            case None => throw Exception("缺少 R17x139 规格")
        }
        @Assert(spec17.dataBitsM == 1216)
        @Assert(qrRmqrAlignColumns(27).size == 0)
        @Assert(qrRmqrAlignColumns(43) == [21])
        @Assert(qrRmqrAlignColumns(139) == [27, 55, 83, 111])
    }

    @TestCase
    public func maskPenaltyVectors(): Unit {
        // 合成矩阵：dark iff ((x*7 + y*3) % 5 < 2)，标准评分总分 10
        let synthetic = QrMatrix(21, 21)
        for (y in 0..21) {
            for (x in 0..21) {
                if (((x * 7 + y * 3) % 5) < 2) {
                    synthetic.set(x, y, true)
                }
            }
        }
        @Assert(qrModel2Penalty(synthetic) == 10)
        // 单个 1:1:3:1:1 图案（前后各 4 个浅色模块），标准评分总分 2056
        let n3 = QrMatrix(21, 21)
        for (x in [6, 8, 9, 10, 12]) {
            n3.set(x, 10, true)
        }
        @Assert(qrModel2Penalty(n3) == 2056)
    }
}
