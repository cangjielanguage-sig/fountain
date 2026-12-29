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

internal func qrTestParseEcc(name: String): QrEccLevel {
    match (name) {
        case "L" => QrEccLevel.L
        case "M" => QrEccLevel.M
        case "Q" => QrEccLevel.Q
        case "H" => QrEccLevel.H
        case _ => throw Exception("未知纠错等级：${name}")
    }
}

internal func qrTestParseMode(mode: String): ?QrMode {
    match (mode) {
        case "" => None
        case "numeric" => Some(QrMode.Numeric)
        case "alphanumeric" => Some(QrMode.Alphanumeric)
        case "byte" => Some(QrMode.Byte)
        case "kanji" => Some(QrMode.Kanji)
        case "hanzi" => Some(QrMode.Hanzi)
        case "eci" => Some(QrMode.Byte)
        case _ => throw Exception("未知模式：${mode}")
    }
}

internal func qrGoldenOptions(
    family: String, versionNum: Int64, height: Int64, width: Int64,
    ecc: String, mode: String, expectedMask: Int64, maskForced: Bool
): QrEncodeOptions {
    let options = QrEncodeOptions()
    options.mode = qrTestParseMode(mode)
    match (family) {
        case "qr" =>
            options.family = QrFamily.QrModel2
            options.version = Some(QrVersion.Model2(versionNum))
            options.ecc = qrTestParseEcc(ecc)
        case "micro" =>
            options.family = QrFamily.MicroQr
            options.version = Some(QrVersion.Micro(versionNum))
            if (ecc.size > 0) {
                options.ecc = qrTestParseEcc(ecc)
            }
            options.encoding = QrTextEncoding.Utf8
        case "rmqr" =>
            options.family = QrFamily.Rmqr
            options.version = Some(QrVersion.Rmqr(height, width))
            options.ecc = qrTestParseEcc(ecc)
        case _ => throw Exception("未知 family：${family}")
    }
    if (mode == "eci") {
        options.mode = Some(QrMode.Byte)
        options.encoding = QrTextEncoding.Utf8
        options.eci = Some(26)
    }
    if (maskForced) {
        options.mask = Some(expectedMask)
    }
    options
}

@Test
public class QrGolden_test {
    @TestCase
    public func goldenVectors(): Unit {
        for (item in QR_GOLDEN_CASES) {
            let options = qrGoldenOptions(
                item.family, item.versionNum, item.height, item.width,
                item.ecc, item.mode, item.expectedMask, item.maskForced
            )
            let code = QrEncoder.encode(item.content, options: options)
            let lines = code.matrix().toLines()
            let fp = qrFingerprint(lines)
            if (code.mask() != item.expectedMask || fp != item.expectedFingerprint) {
                throw Exception(
                    "golden 不匹配 family=${item.family} version=${item.versionNum} height=${item.height} width=${item.width} " +
                    "ecc=${item.ecc} mode=${item.mode} content=${item.content} " +
                    "mask=${code.mask()} expectMask=${item.expectedMask} fp=${fp} expectFp=${item.expectedFingerprint} " +
                    "rows=${lines.size} row0=${if (lines.size > 0) { lines[0] } else { "" }}"
                )
            }
            let expectedW = if (item.family == "micro") {
                9 + 2 * item.versionNum
            } else if (item.family == "qr") {
                17 + 4 * item.versionNum
            } else {
                item.width
            }
            let expectedH = if (item.family == "rmqr") {
                item.height
            } else {
                expectedW
            }
            @Assert(code.width() == expectedW && code.height() == expectedH)
        }
    }

    @TestCase
    public func goldenFullMatrices(): Unit {
        for (item in QR_GOLDEN_FULL_CASES) {
            let options = qrGoldenOptions(
                item.family, item.versionNum, item.height, item.width,
                item.ecc, item.mode, item.expectedMask, false
            )
            let code = QrEncoder.encode(item.content, options: options)
            let lines = code.matrix().toLines()
            if (code.mask() != item.expectedMask) {
                throw Exception("full matrix mask 不匹配 ${item.family}/${item.content}: ${code.mask()} != ${item.expectedMask}")
            }
            if (lines.size != item.lines.size) {
                throw Exception("full matrix 行数不匹配 ${item.family}/${item.content}: ${lines.size} != ${item.lines.size}")
            }
            for (y in 0..lines.size) {
                if (lines[y] != item.lines[y]) {
                    let actualBytes = lines[y].toArray()
                    let expectedBytes = item.lines[y].toArray()
                    var col = 0
                    while (col < actualBytes.size && col < expectedBytes.size && actualBytes[col] == expectedBytes[col]) {
                        col += 1
                    }
                    throw Exception(
                        "full matrix 首处差异 ${item.family}/${item.content} row=${y} col=${col}: " +
                        "expect=${item.lines[y]} actual=${lines[y]}"
                    )
                }
            }
        }
    }

    @TestCase
    public func goldenStructuredAppend(): Unit {
        let options = QrEncodeOptions()
        options.family = QrFamily.QrModel2
        options.version = Some(QrVersion.Model2(1))
        options.ecc = QrEccLevel.L
        options.mode = Some(QrMode.Byte)
        let codes = QrEncoder.encodeStructured(QR_GOLDEN_SEQUENCE_CONTENT, options: options)
        @Assert(codes.size == QR_GOLDEN_SEQUENCE_MASKS.size)
        for (i in 0..codes.size) {
            @Assert(codes[i].mask() == QR_GOLDEN_SEQUENCE_MASKS[i])
            @Assert(qrFingerprint(codes[i].matrix().toLines()) == QR_GOLDEN_SEQUENCE_FPS[i])
            match (codes[i].structuredAppend()) {
                case Some(info) =>
                    @Assert(info.index == i && info.total == codes.size)
                case None => throw Exception("缺少结构化追加信息")
            }
        }
    }
}
