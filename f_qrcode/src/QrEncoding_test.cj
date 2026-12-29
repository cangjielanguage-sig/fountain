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

internal func qrTestModel2Codewords(
    segments: Array<QrSegment>, version: Int64, ecc: QrEccLevel,
    sa: ?QrStructuredAppendInfo
): Array<Int64> {
    let capacity = qrModel2CapacityBits(version, ecc)
    let buffer = qrWriteModel2BitStream(segments, version, sa)
    qrModel2PadData(buffer, capacity)
    @Assert(buffer.size() == capacity)
    buffer.toInts()
}

internal func qrTestMicroCodewords(
    segments: Array<QrSegment>, microVersion: Int64, ecc: ?QrEccLevel
): Array<Int64> {
    let levelOpt = if (microVersion == 1) {
        qrMicroLevel(1, None)
    } else {
        qrMicroLevel(microVersion, ecc)
    }
    let level = match (levelOpt) {
        case Some(l) => l
        case None => throw Exception("非法 Micro level")
    }
    let buffer = qrWriteMicroBitStream(segments, microVersion)
    qrMicroPadData(buffer, level.dataBits, microVersion)
    @Assert(buffer.size() == level.dataBits)
    buffer.toInts()
}

internal func qrTestAssertPadCodewords(bytes: Array<Int64>, firstPad: Int64): Unit {
    for (i in firstPad..bytes.size) {
        let expected = if (((i - firstPad) % 2) == 0) {
            0xEC
        } else {
            0x11
        }
        @Assert(bytes[i] == expected)
    }
}

internal func qrTestEciHeader(assignment: Int64, width: Int64): Unit {
    let buf = qrWriteModel2BitStream([QrSegment.eci(assignment), QrSegment.alphanumeric("A")], 1, None)
    @Assert(!buf.get(0) && buf.get(1) && buf.get(2) && buf.get(3))
    let value: Int64 = if (width == 8) {
        assignment
    } else if (width == 16) {
        0x8000 | assignment
    } else {
        0xC00000 | assignment
    }
    for (i in 0..width) {
        let shift = width - 1 - i
        @Assert(buf.get(4 + i) == (((value >> shift) & 1) == 1))
    }
    @Assert(buf.size() == 4 + width + 19)
}

@Test
public class QrEncoding_test {
    @TestCase
    public func segmentEncoding(): Unit {
        let num = QrSegment.numeric("01234567")
        @Assert(num.mode == QrMode.Numeric)
        @Assert(num.charCount == 8)
        @Assert(num.bitLength == 10 + 10 + 7)
        let alnum = QrSegment.alphanumeric("HELLO")
        @Assert(alnum.mode == QrMode.Alphanumeric && alnum.charCount == 5)
        @Assert(alnum.bitLength == 11 + 11 + 6)
        let bytes = QrSegment.text("fountain")
        @Assert(bytes.mode == QrMode.Byte && bytes.charCount == 8 && bytes.bitLength == 64)
        let kanji = QrSegment.kanji("点茗")
        @Assert(kanji.mode == QrMode.Kanji && kanji.charCount == 2 && kanji.bitLength == 26)
        let hanzi = QrSegment.hanzi("书读")
        @Assert(hanzi.mode == QrMode.Hanzi && hanzi.charCount == 2 && hanzi.bitLength == 26)
        let eci = QrSegment.eci(26)
        @Assert(eci.mode == QrMode.Eci && eci.bitLength == 0)
        @Assert(QrSegment.fnc1FirstPosition().mode == QrMode.Fnc1First)
        @Assert(QrSegment.fnc1SecondPosition(7).mode == QrMode.Fnc1Second)
        qrTestExpectKind({ => QrSegment.numeric("12a") }, QrErrorKind.InvalidCharacter)
        qrTestExpectKind({ => QrSegment.alphanumeric("abc") }, QrErrorKind.InvalidCharacter)
        qrTestExpectKind({ => QrSegment.numeric("") }, QrErrorKind.InvalidArgument)
        qrTestExpectKind({ => QrSegment.kanji("ab") }, QrErrorKind.InvalidCharacter)
    }

    @TestCase
    public func automaticSegmentationAndVersion(): Unit {
        let options = QrEncodeOptions()
        options.mode = None
        let code = QrEncoder.encode("ABC1234567890def", options: options)
        @Assert(code.family() == QrFamily.QrModel2)
        @Assert(code.version() == QrVersion.Model2(1))
        @Assert(code.segments().size >= 2)
        // 自动版本：最小满足版本
        let small = QrEncoder.encode("1234567890", options: options)
        @Assert(small.version() == QrVersion.Model2(1))
        // 单模式与自动优化一致（纯数字）
        let forcedOptions = QrEncodeOptions()
        forcedOptions.mode = Some(QrMode.Numeric)
        let forced = QrEncoder.encode("1234567890", options: forcedOptions)
        @Assert(forced.version() == QrVersion.Model2(1))
        // 指定版本放不下
        let tinyOptions = QrEncodeOptions()
        tinyOptions.version = Some(QrVersion.Model2(1))
        tinyOptions.ecc = QrEccLevel.H
        qrTestExpectKind({ => QrEncoder.encode("fountain-qrcode", options: tinyOptions) }, QrErrorKind.DataTooLong)
    }

    @TestCase
    public func errorCases(): Unit {
        let emptyOptions = QrEncodeOptions()
        qrTestExpectKind({ => QrEncoder.encode("", options: emptyOptions) }, QrErrorKind.InvalidArgument)
        qrTestExpectKind({ => QrEncoder.encodeBytes(Array<Byte>(), options: emptyOptions) }, QrErrorKind.InvalidArgument)
        let badMask = QrEncodeOptions()
        badMask.mask = Some(9)
        qrTestExpectKind({ => QrEncoder.encode("123", options: badMask) }, QrErrorKind.InvalidMask)
        let m1 = QrEncodeOptions()
        m1.family = QrFamily.MicroQr
        m1.version = Some(QrVersion.Micro(1))
        m1.mode = Some(QrMode.Byte)
        qrTestExpectKind({ => QrEncoder.encode("a", options: m1) }, QrErrorKind.Unsupported)
        let m2q = QrEncodeOptions()
        m2q.family = QrFamily.MicroQr
        m2q.version = Some(QrVersion.Micro(2))
        m2q.ecc = QrEccLevel.Q
        qrTestExpectKind({ => QrEncoder.encode("12", options: m2q) }, QrErrorKind.Unsupported)
        let badRmqr = QrEncodeOptions()
        badRmqr.family = QrFamily.Rmqr
        badRmqr.version = Some(QrVersion.Rmqr(14, 55))
        qrTestExpectKind({ => QrEncoder.encode("12", options: badRmqr) }, QrErrorKind.InvalidVersion)
        let rmqrECI = QrEncodeOptions()
        rmqrECI.family = QrFamily.Rmqr
        rmqrECI.version = Some(QrVersion.Rmqr(7, 43))
        rmqrECI.eci = Some(26)
        qrTestExpectKind({ => QrEncoder.encode("12", options: rmqrECI) }, QrErrorKind.Unsupported)
        let badMicroMask = QrEncodeOptions()
        badMicroMask.family = QrFamily.MicroQr
        badMicroMask.version = Some(QrVersion.Micro(2))
        badMicroMask.mask = Some(4)
        qrTestExpectKind({ => QrEncoder.encode("12", options: badMicroMask) }, QrErrorKind.InvalidMask)
    }

    @TestCase
    public func bytesSegmentsAndStructuredAppend(): Unit {
        let bytesOptions = QrEncodeOptions()
        bytesOptions.mode = Some(QrMode.Byte)
        let fromBytes = QrEncoder.encodeBytes("fountain".toArray(), options: bytesOptions)
        @Assert(fromBytes.family() == QrFamily.QrModel2)
        let segOptions = QrEncodeOptions()
        let segs: Array<QrSegment> = [
            QrSegment.alphanumeric("HELLO "),
            QrSegment.numeric("12345")
        ]
        let fromSegs = QrEncoder.encodeSegments(segs, options: segOptions)
        @Assert(fromSegs.segments().size == 2)
        let gs1 = QrEncodeOptions()
        gs1.gs1 = true
        let gs1Code = QrEncoder.encode("0101234567890128", options: gs1)
        @Assert(gs1Code.segments().size >= 1)
        let eciOptions = QrEncodeOptions()
        eciOptions.mode = Some(QrMode.Byte)
        eciOptions.eci = Some(26)
        let eciCode = QrEncoder.encode("fountain 二维码", options: eciOptions)
        match (eciCode.eci()) {
            case Some(value) => @Assert(value == 26)
            case None => throw Exception("ECI 未记录")
        }
        // 结构化追加：单符号容纳时不拆分
        let singleSeq = QrEncoder.encodeStructured("HELLO", options: QrEncodeOptions())
        @Assert(singleSeq.size == 1)
        @Assert(singleSeq[0].structuredAppend().isNone())
        // 超过 16 片
        let manyOptions = QrEncodeOptions()
        manyOptions.version = Some(QrVersion.Model2(1))
        manyOptions.ecc = QrEccLevel.L
        manyOptions.mode = Some(QrMode.Byte)
        let longContent = String(Array<Rune>(400, repeat: Rune(UInt32(97))))
        qrTestExpectKind({ => QrEncoder.encodeStructured(longContent, options: manyOptions) }, QrErrorKind.DataTooLong)
    }

    @TestCase
    public func functionModuleFlags(): Unit {
        let options = QrEncodeOptions()
        options.version = Some(QrVersion.Model2(1))
        options.ecc = QrEccLevel.M
        let code = QrEncoder.encode("HELLO WORLD", options: options)
        @Assert(code.isFunctionModule(0, 0))
        @Assert(code.isFunctionModule(3, 3))
        @Assert(code.isFunctionModule(8, 20))
        @Assert(!code.isFunctionModule(20, 20))
        @Assert(code.isFunctionModule(8, 6))
    }

    @TestCase
    public func autoVersionFor200Bits(): Unit {
        let content = String(Array<Rune>(24, repeat: Rune(UInt32(65))))
        let options = QrEncodeOptions()
        options.ecc = QrEccLevel.M
        options.mode = Some(QrMode.Byte)
        let code = QrEncoder.encode(content, options: options)
        @Assert(code.version() == QrVersion.Model2(2))
        let dataBits: Int64 = 4 + 8 + 24 * 8
        @Assert(dataBits > QrEncoder.capacityBits(QrVersion.Model2(1), Some(QrEccLevel.M)))
        @Assert(dataBits <= QrEncoder.capacityBits(QrVersion.Model2(2), Some(QrEccLevel.M)))
    }

    @TestCase
    public func mixedSegmentationOptimalAndReference(): Unit {
        let mixedOptions = QrEncodeOptions()
        mixedOptions.ecc = QrEccLevel.M
        let mixed = QrEncoder.encode("ABC1234567890def", options: mixedOptions)
        @Assert(mixed.version() == QrVersion.Model2(1))
        @Assert(mixed.segments().size >= 2)
        let singleOptions = QrEncodeOptions()
        singleOptions.ecc = QrEccLevel.M
        singleOptions.optimizeSegments = false
        let single = QrEncoder.encode("ABC1234567890def", options: singleOptions)
        let mixedBits = qrModel2SegmentsBits(mixed.segments(), 1, None)
        let singleBits = qrModel2SegmentsBits(single.segments(), 1, None)
        @Assert(mixedBits > 0 && mixedBits <= singleBits)
        // 显式混合分段黄金矩阵（Alphanumeric "ABC1234567890" + Byte "def"）
        let segOptions = QrEncodeOptions()
        segOptions.version = Some(QrVersion.Model2(1))
        segOptions.ecc = QrEccLevel.M
        let explicit = QrEncoder.encodeSegments(
            [QrSegment.alphanumeric("ABC1234567890"), QrSegment.text("def")], options: segOptions
        )
        @Assert(explicit.mask() == QR_GOLDEN_MIXED_MASK)
        @Assert(qrFingerprint(explicit.matrix().toLines()) == QR_GOLDEN_MIXED_FP)
        // 长数字 + 短字母：混合分段所需版本应小于整段 Byte 编码
        let longContent = String(Array<Rune>(150, repeat: Rune(UInt32(49)))) + "abc"
        let longMixedOptions = QrEncodeOptions()
        longMixedOptions.ecc = QrEccLevel.L
        let longMixed = QrEncoder.encode(longContent, options: longMixedOptions)
        let longSingleOptions = QrEncodeOptions()
        longSingleOptions.ecc = QrEccLevel.L
        longSingleOptions.optimizeSegments = false
        let longSingle = QrEncoder.encode(longContent, options: longSingleOptions)
        @Assert(longMixed.version() == QrVersion.Model2(4))
        @Assert(longSingle.version() == QrVersion.Model2(7))
        @Assert(longMixed.segments().size >= 2)
        @Assert(qrModel2SegmentsBits(longMixed.segments(), 7, None) < qrModel2SegmentsBits(longSingle.segments(), 7, None))
        // gs1 选项应产生 FNC1 第一位置段
        let gs1Options = QrEncodeOptions()
        gs1Options.gs1 = true
        let gs1Code = QrEncoder.encode("0101234567890128", options: gs1Options)
        @Assert(gs1Code.segments().size >= 2)
        @Assert(gs1Code.segments()[0].mode == QrMode.Fnc1First)
    }

    @TestCase
    public func structuredParityAndFnc1Headers(): Unit {
        let options = QrEncodeOptions()
        options.version = Some(QrVersion.Model2(1))
        options.ecc = QrEccLevel.L
        options.mode = Some(QrMode.Byte)
        let codes = QrEncoder.encodeStructured(QR_GOLDEN_SEQUENCE_CONTENT, options: options)
        var expectedParity: Int64 = 0
        for (b in QR_GOLDEN_SEQUENCE_CONTENT.toArray()) {
            expectedParity ^= Int64(b)
        }
        @Assert(codes.size == 3)
        for (code in codes) {
            match (code.structuredAppend()) {
                case Some(info) =>
                    @Assert(info.parity == expectedParity)
                    @Assert(info.total == 3)
                case None => throw Exception("缺少结构化追加信息")
            }
        }
        // FNC1 第一位置：模式指示符 0101
        let fnc1Segments: Array<QrSegment> = [QrSegment.fnc1FirstPosition(), QrSegment.alphanumeric("HELLO")]
        let fnc1Buffer = qrWriteModel2BitStream(fnc1Segments, 1, None)
        @Assert(!fnc1Buffer.get(0) && fnc1Buffer.get(1) && !fnc1Buffer.get(2) && fnc1Buffer.get(3))
        // FNC1 第二位置：模式 1001 + 8 bit 应用指示符（7 = 00000111）
        let fnc2Segments: Array<QrSegment> = [QrSegment.fnc1SecondPosition(7), QrSegment.alphanumeric("HELLO")]
        let fnc2Buffer = qrWriteModel2BitStream(fnc2Segments, 1, None)
        @Assert(fnc2Buffer.get(0) && !fnc2Buffer.get(1) && !fnc2Buffer.get(2) && fnc2Buffer.get(3))
        @Assert(!fnc2Buffer.get(4) && !fnc2Buffer.get(5) && !fnc2Buffer.get(6) && !fnc2Buffer.get(7))
        @Assert(!fnc2Buffer.get(8) && fnc2Buffer.get(9) && fnc2Buffer.get(10) && fnc2Buffer.get(11))
    }

    @TestCase
    public func rmqrEccRestrictions(): Unit {
        let rmqrL = QrEncodeOptions()
        rmqrL.family = QrFamily.Rmqr
        rmqrL.version = Some(QrVersion.Rmqr(7, 43))
        rmqrL.ecc = QrEccLevel.L
        qrTestExpectKind({ => QrEncoder.encode("12", options: rmqrL) }, QrErrorKind.Unsupported)
        let rmqrQ = QrEncodeOptions()
        rmqrQ.family = QrFamily.Rmqr
        rmqrQ.version = Some(QrVersion.Rmqr(7, 43))
        rmqrQ.ecc = QrEccLevel.Q
        qrTestExpectKind({ => QrEncoder.encode("12", options: rmqrQ) }, QrErrorKind.Unsupported)
    }

    @TestCase
    public func paddingAlignedBitStreams(): Unit {
        // v10-M Numeric 6 位：4 + 12 + 20 + 4 = 40 bit 已对齐，不追加 0x00 码字
        let v10 = qrTestModel2Codewords([QrSegment.numeric("123456")], 10, QrEccLevel.M, None)
        @Assert(v10.size == QrEncoder.capacityBits(QrVersion.Model2(10), Some(QrEccLevel.M)) / 8)
        @Assert(v10[5] == 0xEC)
        qrTestAssertPadCodewords(v10, 5)
        // v1-M Byte：单字节段始终对齐（4+8+8n+4 = 16+8n），覆盖 24/32/40/48 bit
        for (n in [1, 2, 3, 4]) {
            let content = String(Array<Rune>(n, repeat: Rune(UInt32(65))))
            let bytes = qrTestModel2Codewords([QrSegment.text(content)], 1, QrEccLevel.M, None)
            @Assert(bytes[2 + n] == 0xEC)
            qrTestAssertPadCodewords(bytes, 2 + n)
        }
        // 未对齐：v1-M Numeric "12" 为 4+10+7+4=25 bit，补 7 bit 后 32 bit
        let unaligned = qrTestModel2Codewords([QrSegment.numeric("12")], 1, QrEccLevel.M, None)
        @Assert(unaligned.size == 16)
        @Assert(unaligned[4] == 0xEC)
        qrTestAssertPadCodewords(unaligned, 4)
        // Micro M4-L Numeric "1234"：3+6+14+9=32 bit 已对齐
        let m4 = qrTestMicroCodewords([QrSegment.numeric("1234")], 4, Some(QrEccLevel.L))
        @Assert(m4.size == QrEncoder.capacityBits(QrVersion.Micro(4), Some(QrEccLevel.L)) / 8)
        @Assert(m4[4] == 0xEC)
        qrTestAssertPadCodewords(m4, 4)
        // Micro M2-L Numeric "12345"：1+4+17+5=27 bit，补 5 bit 后 32 bit（4 字节），剩 1 填充码字
        let m2 = qrTestMicroCodewords([QrSegment.numeric("12345")], 2, Some(QrEccLevel.L))
        @Assert(m2.size == 5)
        @Assert(m2[4] == 0xEC)
        qrTestAssertPadCodewords(m2, 4)
    }

    @TestCase
    public func microAutoVersionAndErrors(): Unit {
        let auto = QrEncodeOptions()
        auto.family = QrFamily.MicroQr
        auto.ecc = QrEccLevel.M
        let code = QrEncoder.encode("12345", options: auto)
        @Assert(code.version() == QrVersion.Micro(1))
        @Assert(code.width() == 11 && code.height() == 11)
        @Assert(code.ecc().isNone())
        @Assert(code.quietZone() == 2)
        // M1 忽略 L/M/Q
        let autoQ = QrEncodeOptions()
        autoQ.family = QrFamily.MicroQr
        autoQ.ecc = QrEccLevel.Q
        let codeQ = QrEncoder.encode("12345", options: autoQ)
        @Assert(codeQ.version() == QrVersion.Micro(1))
        @Assert(codeQ.ecc().isNone())
        // 非 Numeric 内容自动选更高版本
        let abOptions = QrEncodeOptions()
        abOptions.family = QrFamily.MicroQr
        let abCode = QrEncoder.encode("AB", options: abOptions)
        @Assert(abCode.version() == QrVersion.Micro(2))
        // ecc = H 一律 Unsupported（自动与显式 M1/M2）
        let hAuto = QrEncodeOptions()
        hAuto.family = QrFamily.MicroQr
        hAuto.ecc = QrEccLevel.H
        qrTestExpectKind({ => QrEncoder.encode("12345", options: hAuto) }, QrErrorKind.Unsupported)
        let hExplicit = QrEncodeOptions()
        hExplicit.family = QrFamily.MicroQr
        hExplicit.version = Some(QrVersion.Micro(2))
        hExplicit.ecc = QrEccLevel.H
        qrTestExpectKind({ => QrEncoder.encode("12", options: hExplicit) }, QrErrorKind.Unsupported)
        let hM1 = QrEncodeOptions()
        hM1.family = QrFamily.MicroQr
        hM1.version = Some(QrVersion.Micro(1))
        hM1.ecc = QrEccLevel.H
        hM1.mode = Some(QrMode.Numeric)
        qrTestExpectKind({ => QrEncoder.encode("1", options: hM1) }, QrErrorKind.Unsupported)
        // 合法组合但容量不足 → DataTooLong
        let m2Full = QrEncodeOptions()
        m2Full.family = QrFamily.MicroQr
        m2Full.version = Some(QrVersion.Micro(2))
        m2Full.ecc = QrEccLevel.L
        m2Full.mode = Some(QrMode.Numeric)
        qrTestExpectKind({ => QrEncoder.encode("12345678901", options: m2Full) }, QrErrorKind.DataTooLong)
    }

    @TestCase
    public func structuredAppendCountAndParity(): Unit {
        let content = String(Array<Rune>(31, repeat: Rune(UInt32(97))))
        let options = QrEncodeOptions()
        options.version = Some(QrVersion.Model2(1))
        options.ecc = QrEccLevel.L
        options.mode = Some(QrMode.Byte)
        let codes = QrEncoder.encodeStructured(content, options: options)
        @Assert(codes.size == 3)
        var expectedParity: Int64 = 0
        for (b in content.toArray()) {
            expectedParity ^= Int64(b)
        }
        for (i in 0..codes.size) {
            match (codes[i].structuredAppend()) {
                case Some(info) =>
                    @Assert(info.total == 3 && info.index == i && info.parity == expectedParity)
                    let bits = qrModel2SegmentsBits(codes[i].segments(), 1, Some(info))
                    @Assert(bits > 0 && bits <= QrEncoder.capacityBits(QrVersion.Model2(1), Some(QrEccLevel.L)))
                case None => throw Exception("缺少结构化追加信息")
            }
        }
        // Kanji parity 按 Shift_JIS 字节计算
        let kanjiContent = "点茗日本語漢字処理試験点茗日本語漢字処理試験点茗"
        let kanjiOptions = QrEncodeOptions()
        kanjiOptions.version = Some(QrVersion.Model2(1))
        kanjiOptions.ecc = QrEccLevel.L
        kanjiOptions.mode = Some(QrMode.Kanji)
        let kanjiCodes = QrEncoder.encodeStructured(kanjiContent, options: kanjiOptions)
        @Assert(kanjiCodes.size == 3)
        var kanjiParity: Int64 = 0
        for (b in qrEncodeCharset(kanjiContent, QrTextEncoding.ShiftJis)) {
            kanjiParity ^= Int64(b)
        }
        var kanjiUtf8Parity: Int64 = 0
        for (b in kanjiContent.toArray()) {
            kanjiUtf8Parity ^= Int64(b)
        }
        @Assert(kanjiParity != kanjiUtf8Parity)
        for (code in kanjiCodes) {
            match (code.structuredAppend()) {
                case Some(info) => @Assert(info.parity == kanjiParity)
                case None => throw Exception("缺少结构化追加信息")
            }
        }
        // Hanzi parity 按 GB2312 字节计算
        let hanziContent = "书读百遍书读百遍书读百遍书读百遍书读百遍"
        let hanziOptions = QrEncodeOptions()
        hanziOptions.version = Some(QrVersion.Model2(1))
        hanziOptions.ecc = QrEccLevel.L
        hanziOptions.mode = Some(QrMode.Hanzi)
        let hanziCodes = QrEncoder.encodeStructured(hanziContent, options: hanziOptions)
        @Assert(hanziCodes.size == 3)
        var hanziParity: Int64 = 0
        for (b in qrEncodeCharset(hanziContent, QrTextEncoding.Gb2312)) {
            hanziParity ^= Int64(b)
        }
        for (code in hanziCodes) {
            match (code.structuredAppend()) {
                case Some(info) => @Assert(info.parity == hanziParity)
                case None => throw Exception("缺少结构化追加信息")
            }
        }
    }

    @TestCase
    public func gs1LiteralPercent(): Unit {
        let gs1 = QrEncodeOptions()
        gs1.gs1 = true
        gs1.mode = Some(QrMode.Alphanumeric)
        gs1.version = Some(QrVersion.Model2(1))
        let code = QrEncoder.encode("A%B", options: gs1)
        @Assert(code.segments().size == 2)
        @Assert(code.segments()[0].mode == QrMode.Fnc1First)
        @Assert(code.segments()[1].mode == QrMode.Alphanumeric)
        @Assert(code.segments()[1].charCount == 3)
        let manual = QrEncodeOptions()
        manual.version = Some(QrVersion.Model2(1))
        manual.mode = Some(QrMode.Alphanumeric)
        let manualCode = QrEncoder.encodeSegments(
            [QrSegment.fnc1FirstPosition(), QrSegment.alphanumeric("A%B")], options: manual
        )
        @Assert(code.matrix().toLines() == manualCode.matrix().toLines())
        @Assert(code.mask() == manualCode.mask())
    }

    @TestCase
    public func boostEccAndEciHeaders(): Unit {
        let boost = QrEncodeOptions()
        boost.version = Some(QrVersion.Model2(1))
        boost.ecc = QrEccLevel.L
        boost.boostEcc = true
        boost.mode = Some(QrMode.Alphanumeric)
        let boosted = QrEncoder.encode("HELLO WORLD", options: boost)
        match (boosted.ecc()) {
            case Some(level) => @Assert(level == QrEccLevel.Q)
            case None => throw Exception("Model 2 应带纠错等级")
        }
        let plain = QrEncodeOptions()
        plain.version = Some(QrVersion.Model2(1))
        plain.ecc = QrEccLevel.L
        plain.mode = Some(QrMode.Alphanumeric)
        let unboosted = QrEncoder.encode("HELLO WORLD", options: plain)
        match (unboosted.ecc()) {
            case Some(level) => @Assert(level == QrEccLevel.L)
            case None => throw Exception("Model 2 应带纠错等级")
        }
        let stay = QrEncodeOptions()
        stay.version = Some(QrVersion.Model2(1))
        stay.ecc = QrEccLevel.L
        stay.boostEcc = true
        stay.mode = Some(QrMode.Byte)
        let stayCode = QrEncoder.encode(String(Array<Rune>(15, repeat: Rune(UInt32(97)))), options: stay)
        match (stayCode.ecc()) {
            case Some(level) => @Assert(level == QrEccLevel.L)
            case None => throw Exception("Model 2 应带纠错等级")
        }
        qrTestEciHeader(26, 8)
        qrTestEciHeader(200, 16)
        qrTestEciHeader(100000, 24)
        @Assert(qrModel2SegmentsBits([QrSegment.eci(26)], 1, None) == 12)
        @Assert(qrModel2SegmentsBits([QrSegment.eci(200)], 1, None) == 20)
        @Assert(qrModel2SegmentsBits([QrSegment.eci(100000)], 1, None) == 28)
    }

    @TestCase
    public func iso88591AndInvalidCharacters(): Unit {
        let bytes = qrEncodeCharset("café", QrTextEncoding.Iso8859_1)
        @Assert(bytes.size == 4)
        @Assert(bytes[0] == UInt8(99) && bytes[1] == UInt8(97) && bytes[2] == UInt8(102) && bytes[3] == UInt8(233))
        let iso = QrEncodeOptions()
        iso.mode = Some(QrMode.Byte)
        iso.encoding = QrTextEncoding.Iso8859_1
        let code = QrEncoder.encode("café", options: iso)
        @Assert(code.segments()[0].charCount == 4)
        @Assert(code.segments()[0].bitLength == 32)
        let bad = QrEncodeOptions()
        bad.mode = Some(QrMode.Byte)
        bad.encoding = QrTextEncoding.Iso8859_1
        qrTestExpectKind({ => QrEncoder.encode("二维码", options: bad) }, QrErrorKind.InvalidCharacter)
    }

    @TestCase
    public func structuredAppendSingleSymbolOption(): Unit {
        let opts = QrEncodeOptions()
        opts.version = Some(QrVersion.Model2(1))
        opts.ecc = QrEccLevel.M
        opts.mode = Some(QrMode.Alphanumeric)
        opts.structuredAppend = Some(QrStructuredAppendInfo(index: 1, total: 3, parity: 0x5A))
        let code = QrEncoder.encode("HELLO", options: opts)
        let info = match (code.structuredAppend()) {
            case Some(value) => value
            case None => throw Exception("缺少结构化追加信息")
        }
        @Assert(info.index == 1 && info.total == 3 && info.parity == 0x5A)
        let buf = qrWriteModel2BitStream(code.segments(), 1, code.structuredAppend())
        // 0011 0001 0010 01011010
        @Assert(!buf.get(0) && !buf.get(1) && buf.get(2) && buf.get(3))
        @Assert(!buf.get(4) && !buf.get(5) && !buf.get(6) && buf.get(7))
        @Assert(!buf.get(8) && !buf.get(9) && buf.get(10) && !buf.get(11))
        let parityBits: Array<Bool> = [false, true, false, true, true, false, true, false]
        for (i in 0..8) {
            @Assert(buf.get(12 + i) == parityBits[i])
        }
        let bad = QrEncodeOptions()
        bad.version = Some(QrVersion.Model2(1))
        bad.ecc = QrEccLevel.M
        bad.mode = Some(QrMode.Alphanumeric)
        bad.structuredAppend = Some(QrStructuredAppendInfo(index: 0, total: 1, parity: 0))
        qrTestExpectKind({ => QrEncoder.encode("HELLO", options: bad) }, QrErrorKind.InvalidArgument)
    }

    @TestCase
    public func inputLimits(): Unit {
        let digits = String(Array<Rune>(7089, repeat: Rune(UInt32(49))))
        let numOpts = QrEncodeOptions()
        numOpts.mode = Some(QrMode.Numeric)
        numOpts.ecc = QrEccLevel.L
        let code = QrEncoder.encode(digits, options: numOpts)
        @Assert(code.version() == QrVersion.Model2(40))
        match (code.ecc()) {
            case Some(level) => @Assert(level == QrEccLevel.L)
            case None => throw Exception("Model 2 应带纠错等级")
        }
        let tooMany = String(Array<Rune>(7090, repeat: Rune(UInt32(49))))
        qrTestExpectKind({ => QrEncoder.encode(tooMany, options: numOpts) }, QrErrorKind.DataTooLong)
        let okBytes = Array<Byte>(2953, repeat: UInt8(97))
        let byteOpts = QrEncodeOptions()
        byteOpts.ecc = QrEccLevel.L
        let byteCode = QrEncoder.encodeBytes(okBytes, options: byteOpts)
        @Assert(byteCode.version() == QrVersion.Model2(40))
        let tooManyBytes = Array<Byte>(2954, repeat: UInt8(97))
        qrTestExpectKind({ => QrEncoder.encodeBytes(tooManyBytes, options: byteOpts) }, QrErrorKind.DataTooLong)
        let longText = String(Array<Rune>(11813, repeat: Rune(UInt32(97))))
        let textOpts = QrEncodeOptions()
        textOpts.mode = Some(QrMode.Byte)
        textOpts.ecc = QrEccLevel.L
        qrTestExpectKind({ => QrEncoder.encode(longText, options: textOpts) }, QrErrorKind.DataTooLong)
        let huge = String(Array<Rune>(113425, repeat: Rune(UInt32(97))))
        qrTestExpectKind({ => QrEncoder.encodeStructured(huge, options: QrEncodeOptions()) }, QrErrorKind.DataTooLong)
    }
}
