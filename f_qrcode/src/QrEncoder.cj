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

public class QrEncodeOptions {
    public var family: QrFamily
    public var version: ?QrVersion
    public var ecc: QrEccLevel
    public var mask: ?Int64
    public var mode: ?QrMode
    public var encoding: QrTextEncoding
    public var eci: ?Int64
    public var gs1: Bool
    public var structuredAppend: ?QrStructuredAppendInfo
    public var optimizeSegments: Bool
    public var boostEcc: Bool

    public init() {
        this.family = QrFamily.QrModel2
        this.version = None
        this.ecc = QrEccLevel.M
        this.mask = None
        this.mode = None
        this.encoding = QrTextEncoding.Utf8
        this.eci = None
        this.gs1 = false
        this.structuredAppend = None
        this.optimizeSegments = true
        this.boostEcc = false
    }
}

func qrModel2VersionGroup(version: Int64): Int64 {
    if (version <= 9) {
        0
    } else if (version <= 26) {
        1
    } else {
        2
    }
}

func qrVersionToModel2(option: ?QrVersion): ?Int64 {
    match (option) {
        case None => None
        case Some(QrVersion.Model2(v)) => Some(v)
        case Some(_) => throw QrException("family=QrModel2 时版本必须为 Model2(v)", kind: QrErrorKind.InvalidVersion)
    }
}

func qrVersionToMicro(option: ?QrVersion): ?Int64 {
    match (option) {
        case None => None
        case Some(QrVersion.Micro(v)) => Some(v)
        case Some(_) => throw QrException("family=MicroQr 时版本必须为 Micro(v)", kind: QrErrorKind.InvalidVersion)
    }
}

func qrVersionToRmqr(option: ?QrVersion): ?(Int64, Int64) {
    match (option) {
        case None => None
        case Some(QrVersion.Rmqr(h, w)) => Some((h, w))
        case Some(_) => throw QrException("family=Rmqr 时版本必须为 Rmqr(h, w)", kind: QrErrorKind.InvalidVersion)
    }
}

func qrForcedSegment(text: String, options: QrEncodeOptions): QrSegment {
    match (options.mode) {
        case Some(QrMode.Numeric) => QrSegment.numeric(text)
        case Some(QrMode.Alphanumeric) => QrSegment.alphanumeric(text)
        case Some(QrMode.Byte) => QrSegment.text(text, encoding: options.encoding)
        case Some(QrMode.Kanji) => QrSegment.kanji(text)
        case Some(QrMode.Hanzi) =>
            if (options.family != QrFamily.QrModel2) {
                throw QrException("Hanzi 模式仅支持 Model 2", kind: QrErrorKind.Unsupported)
            }
            QrSegment.hanzi(text)
        case Some(_) => throw QrException("不支持强制该内容模式", kind: QrErrorKind.InvalidArgument)
        case None => throw QrException("未指定模式", kind: QrErrorKind.InvalidArgument)
    }
}

func qrHeuristicSegmentsFor(text: String, encoding: QrTextEncoding, allowHanzi: Bool): Array<QrSegment> {
    let runes = qrRuneArray(text)
    if (runes.size == 0) {
        throw QrException("内容不能为空", kind: QrErrorKind.InvalidArgument)
    }
    var allDigits = true
    var allAlnum = true
    for (r in runes) {
        let cp = Int64(UInt32(r))
        let isDigit = cp >= 48 && cp <= 57
        if (!isDigit) {
            allDigits = false
        }
        if (qrAlnumValue(cp) < 0) {
            allAlnum = false
        }
    }
    if (allDigits) {
        return [QrSegment.numeric(text)]
    }
    if (allAlnum) {
        return [QrSegment.alphanumeric(text)]
    }
    match (qrTryKanji(text)) {
        case Some(seg) => return [seg]
        case None => ()
    }
    if (allowHanzi) {
        match (qrTryHanzi(text)) {
            case Some(seg) => return [seg]
            case None => ()
        }
    }
    [QrSegment.text(text, encoding: encoding)]
}

func qrApplyControlPrefix(segments: Array<QrSegment>, options: QrEncodeOptions): Array<QrSegment> {
    let out = ArrayList<QrSegment>()
    if (options.gs1) {
        var hasFnc1 = false
        for (s in segments) {
            if (s.mode == QrMode.Fnc1First) {
                hasFnc1 = true
            }
        }
        if (!hasFnc1) {
            out.add(QrSegment.fnc1FirstPosition())
        }
    }
    match (options.eci) {
        case Some(assignment) =>
            var hasEci = false
            for (s in segments) {
                if (s.mode == QrMode.Eci) {
                    hasEci = true
                }
            }
            if (!hasEci) {
                out.add(QrSegment.eci(assignment))
            }
        case None => ()
    }
    for (s in segments) {
        out.add(s)
    }
    out.toArray()
}

func qrHasControlSegments(segments: Array<QrSegment>): Bool {
    for (s in segments) {
        if (s.mode == QrMode.Eci || s.mode == QrMode.Fnc1First || s.mode == QrMode.Fnc1Second ||
            s.mode == QrMode.StructuredAppend || s.mode == QrMode.Hanzi) {
            return true
        }
    }
    false
}

func qrSelectModel2Version(
    segments: Array<QrSegment>,
    ecc: QrEccLevel,
    saInfo: ?QrStructuredAppendInfo,
    versionOption: ?Int64
): Int64 {
    match (versionOption) {
        case Some(v) =>
            if (v < 1 || v > 40) {
                throw QrException("QR Model 2 版本必须在 1..40：${v}", kind: QrErrorKind.InvalidVersion)
            }
            let bits = qrModel2SegmentsBits(segments, v, saInfo)
            if (bits < 0 || bits > qrModel2CapacityBits(v, ecc)) {
                throw QrException("数据超出指定版本容量", kind: QrErrorKind.DataTooLong)
            }
            v
        case None =>
            var v = 1
            while (v <= 40) {
                let bits = qrModel2SegmentsBits(segments, v, saInfo)
                if (bits >= 0 && bits <= qrModel2CapacityBits(v, ecc)) {
                    return v
                }
                v += 1
            }
            throw QrException("数据超出 Model 2 最大容量", kind: QrErrorKind.DataTooLong)
    }
}

func qrSelectMicroVersion(
    segments: Array<QrSegment>,
    ecc: QrEccLevel,
    versionOption: ?Int64
): Int64 {
    match (versionOption) {
        case Some(v) =>
            if (v < 1 || v > 4) {
                throw QrException("Micro QR 版本必须在 M1..M4：${v}", kind: QrErrorKind.InvalidVersion)
            }
            let levelOpt: ?QrMicroLevel = if (v == 1) {
                qrMicroLevel(1, None)
            } else {
                qrMicroLevel(v, Some(ecc))
            }
            let level = match (levelOpt) {
                case Some(l) => l
                case None => throw QrException("Micro QR 纠错等级组合非法", kind: QrErrorKind.Unsupported)
            }
            let bits = qrMicroSegmentsBits(segments, v)
            if (bits < 0) {
                throw QrException("Micro QR 不支持该模式或字符计数越界", kind: QrErrorKind.Unsupported)
            }
            if (bits > level.dataBits) {
                throw QrException("数据超出 Micro QR 指定版本容量", kind: QrErrorKind.DataTooLong)
            }
            v
        case None =>
            var v = 2
            while (v <= 4) {
                match (qrMicroLevel(v, Some(ecc))) {
                    case Some(level) =>
                        let bits = qrMicroSegmentsBits(segments, v)
                        if (bits >= 0 && bits <= level.dataBits) {
                            return v
                        }
                    case None => ()
                }
                v += 1
            }
            throw QrException("数据超出 Micro QR 容量", kind: QrErrorKind.DataTooLong)
    }
}

func qrSelectRmqrVersion(
    segments: Array<QrSegment>,
    ecc: QrEccLevel,
    versionOption: ?(Int64, Int64)
): QrRmqrSpec {
    let isH = match (ecc) {
        case QrEccLevel.M => false
        case QrEccLevel.H => true
        case _ => throw QrException("rMQR 只支持 M / H 纠错等级", kind: QrErrorKind.Unsupported)
    }
    match (versionOption) {
        case Some(pair) =>
            let (h, w) = pair
            let spec = match (qrRmqrFind(h, w)) {
                case Some(s) => s
                case None => throw QrException("非法 rMQR 尺寸：R${h}x${w}", kind: QrErrorKind.InvalidVersion)
            }
            let bits = qrRmqrSegmentsBits(segments, spec)
            if (bits < 0) {
                throw QrException("rMQR 不支持该模式或字符计数越界", kind: QrErrorKind.Unsupported)
            }
            let capacity = if (isH) {
                spec.dataBitsH
            } else {
                spec.dataBitsM
            }
            if (bits > capacity) {
                throw QrException("数据超出 rMQR 指定版本容量", kind: QrErrorKind.DataTooLong)
            }
            spec
        case None =>
            for (spec in QR_RMQR_SPECS) {
                let bits = qrRmqrSegmentsBits(segments, spec)
                let capacity = if (isH) {
                    spec.dataBitsH
                } else {
                    spec.dataBitsM
                }
                if (bits >= 0 && bits <= capacity) {
                    return spec
                }
            }
            throw QrException("数据超出 rMQR 最大容量", kind: QrErrorKind.DataTooLong)
    }
}

func qrBoostEccModel2(
    segments: Array<QrSegment>,
    version: Int64,
    ecc: QrEccLevel,
    saInfo: ?QrStructuredAppendInfo
): QrEccLevel {
    var current = ecc
    let bits = qrModel2SegmentsBits(segments, version, saInfo)
    if (bits < 0) {
        return current
    }
    let order = [QrEccLevel.L, QrEccLevel.M, QrEccLevel.Q, QrEccLevel.H]
    var idx = 0
    while (idx < order.size) {
        if (order[idx] == current) {
            break
        }
        idx += 1
    }
    var next = idx + 1
    while (next < order.size) {
        if (bits <= qrModel2CapacityBits(version, order[next])) {
            current = order[next]
        }
        next += 1
    }
    current
}

func qrEncodePrepared(segments: Array<QrSegment>, options: QrEncodeOptions): QrCode {
    match (options.family) {
        case QrFamily.QrModel2 =>
            if (options.structuredAppend.isSome()) {
                let info = match (options.structuredAppend) {
                    case Some(i) => i
                    case None => QrStructuredAppendInfo()
                }
                if (info.total < 2 || info.total > 16 || info.index < 0 || info.index >= info.total) {
                    throw QrException("结构化追加参数非法", kind: QrErrorKind.InvalidArgument)
                }
            }
            let segs = qrApplyControlPrefix(segments, options)
            let saInfo = options.structuredAppend
            let versionOpt = qrVersionToModel2(options.version)
            let version = qrSelectModel2Version(segs, options.ecc, saInfo, versionOpt)
            var ecc = options.ecc
            if (options.boostEcc) {
                ecc = qrBoostEccModel2(segs, version, ecc, saInfo)
            }
            qrEncodeModel2(segs, version, ecc, options.mask, saInfo)
        case QrFamily.MicroQr =>
            if (options.eci.isSome() || options.gs1 || options.structuredAppend.isSome()) {
                throw QrException("Micro QR 不支持 ECI / FNC1 / Structured Append", kind: QrErrorKind.Unsupported)
            }
            if (qrHasControlSegments(segments)) {
                throw QrException("Micro QR 不支持控制段（ECI/FNC1/SA/Hanzi）", kind: QrErrorKind.Unsupported)
            }
            let version = qrSelectMicroVersion(segments, options.ecc, qrVersionToMicro(options.version))
            qrEncodeMicro(segments, version, Some(options.ecc), options.mask)
        case QrFamily.Rmqr =>
            if (options.eci.isSome() || options.gs1 || options.structuredAppend.isSome()) {
                throw QrException("rMQR 不支持 ECI / FNC1 / Structured Append", kind: QrErrorKind.Unsupported)
            }
            if (qrHasControlSegments(segments)) {
                throw QrException("rMQR 不支持控制段（ECI/FNC1/SA/Hanzi）", kind: QrErrorKind.Unsupported)
            }
            let spec = qrSelectRmqrVersion(segments, options.ecc, qrVersionToRmqr(options.version))
            qrEncodeRmqr(segments, spec.height, spec.width, Some(options.ecc), options.mask)
    }
}

func qrBuildContentSegments(content: String, options: QrEncodeOptions): Array<QrSegment> {
    match (options.family) {
        case QrFamily.QrModel2 =>
            if (options.mode.isSome() || !options.optimizeSegments) {
                if (options.mode.isSome()) {
                    return [qrForcedSegment(content, options)]
                }
                return qrHeuristicSegmentsFor(content, options.encoding, true)
            }
            // 先用版本组 0 优化；若最终版本组不同，由调用方再次优化
            qrOptimizeModel2(content, 0, options.encoding)
        case QrFamily.MicroQr =>
            if (options.mode.isSome()) {
                return [qrForcedSegment(content, options)]
            }
            qrHeuristicSegmentsFor(content, options.encoding, false)
        case QrFamily.Rmqr =>
            if (options.mode.isSome()) {
                return [qrForcedSegment(content, options)]
            }
            qrHeuristicSegmentsFor(content, options.encoding, false)
    }
}

func qrSaSymbolCount(
    splitMode: QrMode,
    runeCount: Int64,
    byteCount: Int64,
    ecc: QrEccLevel,
    version: Int64
): Int64 {
    let cc = qrModel2CharCountBits(splitMode, version)
    var overhead: Int64 = 4 + cc + 20
    if (splitMode == QrMode.Hanzi) {
        overhead += 4
    }
    var dataBits: Int64 = 0
    if (splitMode == QrMode.Numeric) {
        dataBits = qrNumericDataBits(runeCount)
    } else if (splitMode == QrMode.Alphanumeric) {
        dataBits = qrAlnumDataBits(runeCount)
    } else if (splitMode == QrMode.Byte) {
        dataBits = 8 * byteCount
    } else {
        dataBits = 13 * runeCount
    }
    let capacity = qrModel2CapacityBits(version, ecc)
    if (capacity <= 0) {
        return 999
    }
    var total = overhead + dataBits
    var cnt = (total + capacity - 1) / capacity
    total += 20 * (cnt - 1)
    cnt = (total + capacity - 1) / capacity
    cnt
}

public class QrEncoder {
    public static func capacityBits(version: QrVersion, ecc: ?QrEccLevel): Int64 {
        match (version) {
            case QrVersion.Model2(v) =>
                if (v < 1 || v > 40) {
                    throw QrException("QR Model 2 版本必须在 1..40：${v}", kind: QrErrorKind.InvalidVersion)
                }
                match (ecc) {
                    case Some(level) => qrModel2CapacityBits(v, level)
                    case None => throw QrException("Model 2 必须指定纠错等级", kind: QrErrorKind.Unsupported)
                }
            case QrVersion.Micro(v) =>
                if (v < 1 || v > 4) {
                    throw QrException("Micro QR 版本必须在 M1..M4：${v}", kind: QrErrorKind.InvalidVersion)
                }
                match (qrMicroLevel(v, ecc)) {
                    case Some(level) => level.dataBits
                    case None => throw QrException("Micro QR 纠错等级组合非法", kind: QrErrorKind.Unsupported)
                }
            case QrVersion.Rmqr(h, w) =>
                match (qrRmqrFind(h, w)) {
                    case Some(spec) =>
                        match (ecc) {
                            case Some(QrEccLevel.M) => spec.dataBitsM
                            case Some(QrEccLevel.H) => spec.dataBitsH
                            case _ => throw QrException("rMQR 只支持 M / H 纠错等级", kind: QrErrorKind.Unsupported)
                        }
                    case None => throw QrException("非法 rMQR 尺寸：R${h}x${w}", kind: QrErrorKind.InvalidVersion)
                }
        }
    }

    public static func supportedModes(version: QrVersion, ecc: ?QrEccLevel): Array<QrMode> {
        match (QrEncoder.capacityBits(version, ecc)) {
            case _ => ()
        }
        match (version) {
            case QrVersion.Model2(_) => [
                QrMode.Numeric, QrMode.Alphanumeric, QrMode.Byte, QrMode.Kanji, QrMode.Hanzi,
                QrMode.Eci, QrMode.Fnc1First, QrMode.Fnc1Second, QrMode.StructuredAppend
            ]
            case QrVersion.Micro(v) =>
                match (v) {
                    case 1 => [QrMode.Numeric]
                    case 2 => [QrMode.Numeric, QrMode.Alphanumeric]
                    case _ => [QrMode.Numeric, QrMode.Alphanumeric, QrMode.Byte, QrMode.Kanji]
                }
            case QrVersion.Rmqr(_, _) => [QrMode.Numeric, QrMode.Alphanumeric, QrMode.Byte, QrMode.Kanji]
        }
    }

    public static func encode(content: String, options!: QrEncodeOptions = QrEncodeOptions()): QrCode {
        if (content.size == 0) {
            throw QrException("内容不能为空", kind: QrErrorKind.InvalidArgument)
        }
        var segments = qrBuildContentSegments(content, options)
        if (options.family == QrFamily.QrModel2 && options.mode.isNone() && options.optimizeSegments) {
            let prepared = qrApplyControlPrefix(segments, options)
            let versionOpt = qrVersionToModel2(options.version)
            let version = qrSelectModel2Version(prepared, options.ecc, options.structuredAppend, versionOpt)
            let group = qrModel2VersionGroup(version)
            if (group != 0) {
                let reoptimized = qrOptimizeModel2(content, group, options.encoding)
                let prepared2 = qrApplyControlPrefix(reoptimized, options)
                // 保持版本选择与优化结果一致；若新分段在指定版本下放不下则沿用原分段
                let fits = qrModel2SegmentsBits(prepared2, version, options.structuredAppend)
                if (fits >= 0 && fits <= qrModel2CapacityBits(version, options.ecc)) {
                    segments = reoptimized
                }
            }
        }
        qrEncodePrepared(segments, options)
    }

    public static func encodeBytes(data: Array<Byte>, options!: QrEncodeOptions = QrEncodeOptions()): QrCode {
        if (data.size == 0) {
            throw QrException("字节内容不能为空", kind: QrErrorKind.InvalidArgument)
        }
        match (options.mode) {
            case Some(QrMode.Byte) => ()
            case Some(_) => throw QrException("encodeBytes 只支持 Byte 模式", kind: QrErrorKind.InvalidArgument)
            case None => ()
        }
        qrEncodePrepared([QrSegment.bytes(data)], options)
    }

    public static func encodeSegments(
        segments: Array<QrSegment>,
        options!: QrEncodeOptions = QrEncodeOptions()
    ): QrCode {
        if (segments.size == 0) {
            throw QrException("分段列表不能为空", kind: QrErrorKind.InvalidArgument)
        }
        qrEncodePrepared(segments, options)
    }

    public static func encodeStructured(
        content: String,
        options!: QrEncodeOptions = QrEncodeOptions()
    ): Array<QrCode> {
        if (options.family != QrFamily.QrModel2) {
            throw QrException("结构化追加只支持 Model 2", kind: QrErrorKind.Unsupported)
        }
        if (options.gs1 || options.eci.isSome() || options.structuredAppend.isSome()) {
            throw QrException("encodeStructured 不支持 gs1 / eci / structuredAppend 选项", kind: QrErrorKind.Unsupported)
        }
        if (content.size == 0) {
            throw QrException("内容不能为空", kind: QrErrorKind.InvalidArgument)
        }
        let explicit = qrVersionToModel2(options.version)
        // 1. 先尝试单符号
        var singleSegments = qrBuildContentSegments(content, options)
        singleSegments = qrApplyControlPrefix(singleSegments, options)
        try {
            let singleVersion = qrSelectModel2Version(singleSegments, options.ecc, None, explicit)
            return [qrEncodeModel2(singleSegments, singleVersion, options.ecc, options.mask, None)]
        } catch (e: QrException) {
            if (e.kind != QrErrorKind.DataTooLong) {
                throw e
            }
        }
        // 2. 确定拆分模式
        var splitMode = QrMode.Byte
        match (options.mode) {
            case Some(m) => splitMode = m
            case None =>
                let runes = qrRuneArray(content)
                var allDigits = true
                var allAlnum = true
                for (r in runes) {
                    let cp = Int64(UInt32(r))
                    if (cp < 48 || cp > 57) {
                        allDigits = false
                    }
                    if (qrAlnumValue(cp) < 0) {
                        allAlnum = false
                    }
                }
                if (allDigits) {
                    splitMode = QrMode.Numeric
                } else if (allAlnum) {
                    splitMode = QrMode.Alphanumeric
                }
        }
        if (splitMode != QrMode.Numeric && splitMode != QrMode.Alphanumeric && splitMode != QrMode.Byte &&
            splitMode != QrMode.Kanji && splitMode != QrMode.Hanzi) {
            throw QrException("encodeStructured 不支持该模式", kind: QrErrorKind.Unsupported)
        }
        let runes = qrRuneArray(content)
        let contentBytes = qrEncodeCharset(content, options.encoding)
        var parity: Int64 = 0
        for (b in contentBytes) {
            parity ^= Int64(b)
        }
        var version: Int64 = 0
        var count: Int64 = 0
        match (explicit) {
            case Some(v) =>
                if (v < 1 || v > 40) {
                    throw QrException("QR Model 2 版本必须在 1..40：${v}", kind: QrErrorKind.InvalidVersion)
                }
                version = v
                count = qrSaSymbolCount(splitMode, runes.size, contentBytes.size, options.ecc, v)
            case None =>
                var v = 1
                while (v <= 40) {
                    let c = qrSaSymbolCount(splitMode, runes.size, contentBytes.size, options.ecc, v)
                    if (c >= 2 && c <= 16) {
                        version = v
                        count = c
                        break
                    }
                    v += 1
                }
                if (version == 0) {
                    throw QrException("数据超出结构化追加容量", kind: QrErrorKind.DataTooLong)
                }
        }
        if (count > 16) {
            throw QrException("结构化追加符号数超过 16", kind: QrErrorKind.DataTooLong)
        }
        if (count < 2) {
            throw QrException("数据无法拆分为多个符号", kind: QrErrorKind.DataTooLong)
        }
        let baseLen = runes.size / count
        let extra = runes.size % count
        let results = ArrayList<QrCode>()
        var start = 0
        var index: Int64 = 0
        while (index < count) {
            var len = baseLen
            if (index < extra) {
                len += 1
            }
            let chunk = String(runes[start..(start + len)])
            start += len
            var seg: QrSegment = QrSegment.text(chunk, encoding: options.encoding)
            if (splitMode == QrMode.Numeric) {
                seg = QrSegment.numeric(chunk)
            } else if (splitMode == QrMode.Alphanumeric) {
                seg = QrSegment.alphanumeric(chunk)
            } else if (splitMode == QrMode.Kanji) {
                seg = QrSegment.kanji(chunk)
            } else if (splitMode == QrMode.Hanzi) {
                seg = QrSegment.hanzi(chunk)
            }
            let sa = QrStructuredAppendInfo(index: index, total: count, parity: parity)
            let bits = qrModel2SegmentsBits([seg], version, Some(sa))
            if (bits < 0 || bits > qrModel2CapacityBits(version, options.ecc)) {
                throw QrException("结构化追加分片超出容量", kind: QrErrorKind.DataTooLong)
            }
            results.add(qrEncodeModel2([seg], version, options.ecc, options.mask, Some(sa)))
            index += 1
        }
        results.toArray()
    }
}
