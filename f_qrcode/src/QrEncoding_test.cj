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
}
