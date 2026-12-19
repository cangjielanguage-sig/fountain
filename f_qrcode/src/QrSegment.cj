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
import cangjie_tpc::charset4cj.charset.Charsets

/** 按指定字符集把文本编码成字节；无法编码时抛 `InvalidCharacter`。 */
func qrEncodeCharset(text: String, encoding: QrTextEncoding): Array<Byte> {
    match (encoding) {
        case QrTextEncoding.Utf8 => text.toArray()
        case QrTextEncoding.Iso8859_1 =>
            let out = ArrayList<Byte>()
            for (r in text.runes()) {
                let cp = Int64(UInt32(r))
                if (cp > 0xFF) {
                    throw QrException("字符超出 ISO-8859-1 范围", kind: QrErrorKind.InvalidCharacter)
                }
                out.add(UInt8(cp))
            }
            out.toArray()
        case QrTextEncoding.ShiftJis =>
            try {
                Charsets.SHIFT_JIS.newEncoder().encode(text)
            } catch (_: Exception) {
                throw QrException("字符无法按 Shift_JIS 编码", kind: QrErrorKind.InvalidCharacter)
            }
        case QrTextEncoding.Gb2312 =>
            try {
                Charsets.GBK.newEncoder().encode(text)
            } catch (_: Exception) {
                throw QrException("字符无法按 GB2312/GBK 编码", kind: QrErrorKind.InvalidCharacter)
            }
    }
}

func qrAlnumValue(cp: Int64): Int64 {
    if (cp >= 48 && cp <= 57) {
        return cp - 48
    }
    if (cp >= 65 && cp <= 90) {
        return cp - 55
    }
    match (cp) {
        case 32 => 36
        case 36 => 37
        case 37 => 38
        case 42 => 39
        case 43 => 40
        case 45 => 41
        case 46 => 42
        case 47 => 43
        case 58 => 44
        case _ => -1
    }
}

func qrModel2ModeValue(mode: QrMode): Int64 {
    match (mode) {
        case QrMode.Numeric => 1
        case QrMode.Alphanumeric => 2
        case QrMode.Byte => 4
        case QrMode.Kanji => 8
        case QrMode.Hanzi => 13
        case QrMode.Eci => 7
        case QrMode.Fnc1First => 5
        case QrMode.Fnc1Second => 9
        case QrMode.StructuredAppend => 3
    }
}

func qrMicroModeValue(mode: QrMode): Int64 {
    match (mode) {
        case QrMode.Numeric => 0
        case QrMode.Alphanumeric => 1
        case QrMode.Byte => 2
        case QrMode.Kanji => 3
        case _ => throw QrException("Micro QR 不支持该模式：${mode}", kind: QrErrorKind.Unsupported)
    }
}

func qrRmqrModeValue(mode: QrMode): Int64 {
    match (mode) {
        case QrMode.Numeric => 1
        case QrMode.Alphanumeric => 2
        case QrMode.Byte => 3
        case QrMode.Kanji => 4
        case _ => throw QrException("rMQR 不支持该模式：${mode}", kind: QrErrorKind.Unsupported)
    }
}

func qrModel2CharCountBits(mode: QrMode, version: Int64): Int64 {
    var group = 0
    if (version > 9 && version <= 26) {
        group = 1
    } else if (version > 26) {
        group = 2
    }
    match (mode) {
        case QrMode.Numeric => [10, 12, 14][group]
        case QrMode.Alphanumeric => [9, 11, 13][group]
        case QrMode.Byte => [8, 16, 16][group]
        case QrMode.Kanji => [8, 10, 12][group]
        case QrMode.Hanzi => [8, 10, 12][group]
        case _ => throw QrException("该模式没有字符计数指示符：${mode}", kind: QrErrorKind.Unsupported)
    }
}

func qrMicroCharCountBits(mode: QrMode, microVersion: Int64): Int64 {
    match (mode) {
        case QrMode.Numeric => [3, 4, 5, 6][microVersion - 1]
        case QrMode.Alphanumeric =>
            if (microVersion < 2) {
                throw QrException("Micro QR M1 不支持 Alphanumeric", kind: QrErrorKind.Unsupported)
            }
            [3, 4, 5][microVersion - 2]
        case QrMode.Byte =>
            if (microVersion < 3) {
                throw QrException("Micro QR ${microVersion} 不支持 Byte", kind: QrErrorKind.Unsupported)
            }
            [4, 5][microVersion - 3]
        case QrMode.Kanji =>
            if (microVersion < 3) {
                throw QrException("Micro QR ${microVersion} 不支持 Kanji", kind: QrErrorKind.Unsupported)
            }
            [3, 4][microVersion - 3]
        case _ => throw QrException("Micro QR 不支持该模式：${mode}", kind: QrErrorKind.Unsupported)
    }
}

func qrCharCountFits(count: Int64, ccBits: Int64): Bool {
    if (count < 0 || ccBits <= 0 || ccBits >= 31) {
        return false
    }
    count < (1 << ccBits)
}

public class QrSegment {
    public let mode: QrMode
    public let bitLength: Int64
    public let charCount: Int64
    let bits: Array<Bool>
    let encoding: ?QrTextEncoding
    let specialValue: Int64

    init(
        mode!: QrMode,
        charCount!: Int64,
        bits!: Array<Bool>,
        encoding!: ?QrTextEncoding = None,
        specialValue!: Int64 = 0
    ) {
        this.mode = mode
        this.charCount = charCount
        this.bits = bits
        this.bitLength = bits.size
        this.encoding = encoding
        this.specialValue = specialValue
    }

    public static func numeric(text: String): QrSegment {
        let runes = ArrayList<Int64>()
        for (r in text.runes()) {
            let cp = Int64(UInt32(r))
            if (cp < 48 || cp > 57) {
                throw QrException("Numeric 段包含非数字字符", kind: QrErrorKind.InvalidCharacter)
            }
            runes.add(cp - 48)
        }
        if (runes.size == 0) {
            throw QrException("Numeric 段不能为空", kind: QrErrorKind.InvalidArgument)
        }
        let buffer = QrBitBuffer()
        var i = 0
        while (i < runes.size) {
            let remaining = runes.size - i
            if (remaining >= 3) {
                buffer.appendBits(runes[i] * 100 + runes[i + 1] * 10 + runes[i + 2], 10)
                i += 3
            } else if (remaining == 2) {
                buffer.appendBits(runes[i] * 10 + runes[i + 1], 7)
                i += 2
            } else {
                buffer.appendBits(runes[i], 4)
                i += 1
            }
        }
        QrSegment(mode: QrMode.Numeric, charCount: runes.size, bits: buffer.toBoolArray())
    }

    public static func alphanumeric(text: String): QrSegment {
        let values = ArrayList<Int64>()
        for (r in text.runes()) {
            let value = qrAlnumValue(Int64(UInt32(r)))
            if (value < 0) {
                throw QrException("Alphanumeric 段包含非法字符", kind: QrErrorKind.InvalidCharacter)
            }
            values.add(value)
        }
        if (values.size == 0) {
            throw QrException("Alphanumeric 段不能为空", kind: QrErrorKind.InvalidArgument)
        }
        let buffer = QrBitBuffer()
        var i = 0
        while (i < values.size) {
            if (i + 1 < values.size) {
                buffer.appendBits(values[i] * 45 + values[i + 1], 11)
                i += 2
            } else {
                buffer.appendBits(values[i], 6)
                i += 1
            }
        }
        QrSegment(mode: QrMode.Alphanumeric, charCount: values.size, bits: buffer.toBoolArray())
    }

    public static func bytes(data: Array<Byte>): QrSegment {
        if (data.size == 0) {
            throw QrException("Byte 段不能为空", kind: QrErrorKind.InvalidArgument)
        }
        let buffer = QrBitBuffer()
        for (b in data) {
            buffer.appendByte(Int64(b))
        }
        QrSegment(mode: QrMode.Byte, charCount: data.size, bits: buffer.toBoolArray())
    }

    public static func text(text: String, encoding!: QrTextEncoding = QrTextEncoding.Utf8): QrSegment {
        if (text.size == 0) {
            throw QrException("文本段不能为空", kind: QrErrorKind.InvalidArgument)
        }
        let data = qrEncodeCharset(text, encoding)
        let buffer = QrBitBuffer()
        for (b in data) {
            buffer.appendByte(Int64(b))
        }
        QrSegment(mode: QrMode.Byte, charCount: data.size, bits: buffer.toBoolArray(), encoding: encoding)
    }

    public static func kanji(text: String): QrSegment {
        let data = qrEncodeCharset(text, QrTextEncoding.ShiftJis)
        if (data.size == 0 || data.size % 2 != 0) {
            throw QrException("Kanji 段必须是非空双字节 Shift_JIS 文本", kind: QrErrorKind.InvalidCharacter)
        }
        let buffer = QrBitBuffer()
        var i = 0
        while (i < data.size) {
            let code = Int64(data[i]) * 256 + Int64(data[i + 1])
            var diff = 0
            if (code >= 0x8140 && code <= 0x9FFC) {
                diff = code - 0x8140
            } else if (code >= 0xE040 && code <= 0xEBBF) {
                diff = code - 0xC140
            } else {
                throw QrException("Kanji 字符不在 Shift_JIS 双字节区间", kind: QrErrorKind.InvalidCharacter)
            }
            let value = (diff >> 8) * 0xC0 + (diff & 0xFF)
            buffer.appendBits(value, 13)
            i += 2
        }
        QrSegment(mode: QrMode.Kanji, charCount: data.size / 2, bits: buffer.toBoolArray())
    }

    public static func hanzi(text: String): QrSegment {
        let data = qrEncodeCharset(text, QrTextEncoding.Gb2312)
        if (data.size == 0 || data.size % 2 != 0) {
            throw QrException("Hanzi 段必须是非空双字节 GB2312 文本", kind: QrErrorKind.InvalidCharacter)
        }
        let buffer = QrBitBuffer()
        var i = 0
        while (i < data.size) {
            let code = Int64(data[i]) * 256 + Int64(data[i + 1])
            var diff = 0
            if (code >= 0xA1A1 && code <= 0xAAFE) {
                diff = code - 0xA1A1
            } else if (code >= 0xB0A1 && code <= 0xFAFE) {
                diff = code - 0xA6A1
            } else {
                throw QrException("Hanzi 字符不在 GB2312 双字节区间", kind: QrErrorKind.InvalidCharacter)
            }
            let value = (diff >> 8) * 0x60 + (diff & 0xFF)
            buffer.appendBits(value, 13)
            i += 2
        }
        QrSegment(mode: QrMode.Hanzi, charCount: data.size / 2, bits: buffer.toBoolArray())
    }

    public static func eci(assignment: Int64): QrSegment {
        if (assignment < 0 || assignment > 999999) {
            throw QrException("ECI 赋值号必须在 0..999999", kind: QrErrorKind.InvalidArgument)
        }
        QrSegment(mode: QrMode.Eci, charCount: 0, bits: Array<Bool>(), specialValue: assignment)
    }

    public static func fnc1FirstPosition(): QrSegment {
        QrSegment(mode: QrMode.Fnc1First, charCount: 0, bits: Array<Bool>())
    }

    public static func fnc1SecondPosition(applicationIndicator: Int64): QrSegment {
        if (applicationIndicator < 0 || applicationIndicator > 255) {
            throw QrException("FNC1 第二位置应用指示符必须在 0..255", kind: QrErrorKind.InvalidArgument)
        }
        QrSegment(mode: QrMode.Fnc1Second, charCount: 0, bits: Array<Bool>(), specialValue: applicationIndicator)
    }
}
