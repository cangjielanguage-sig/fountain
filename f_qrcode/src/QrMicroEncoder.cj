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

func qrMicroMaskBit(row: Int64, col: Int64, mask: Int64): Bool {
    let prod = row * col
    match (mask) {
        case 0 => (row % 2) == 0
        case 1 => (((row / 2) + (col / 3)) % 2) == 0
        case 2 => (((prod % 2) + (prod % 3)) % 2) == 0
        case _ => ((((row + col) % 2) + (prod % 3)) % 2) == 0
    }
}

func qrMicroScore(matrix: QrMatrix): Int64 {
    let n = matrix.width()
    var sum1: Int64 = 0
    var sum2: Int64 = 0
    for (i in 1..n) {
        if (matrix.get(n - 1, i)) {
            sum1 += 1
        }
        if (matrix.get(i, n - 1)) {
            sum2 += 1
        }
    }
    let lo = if (sum1 <= sum2) {
        sum1
    } else {
        sum2
    }
    let hi = if (sum1 <= sum2) {
        sum2
    } else {
        sum1
    }
    lo * 16 + hi
}

func qrMicroSegmentAllowed(seg: QrSegment, microVersion: Int64): Bool {
    if (seg.mode == QrMode.Eci || seg.mode == QrMode.Fnc1First || seg.mode == QrMode.Fnc1Second ||
        seg.mode == QrMode.StructuredAppend || seg.mode == QrMode.Hanzi) {
        return false
    }
    if (microVersion == 1) {
        return seg.mode == QrMode.Numeric
    }
    if (seg.mode == QrMode.Alphanumeric || seg.mode == QrMode.Numeric) {
        return true
    }
    if (seg.mode == QrMode.Byte || seg.mode == QrMode.Kanji) {
        return microVersion >= 3
    }
    false
}

func qrMicroSegmentsBits(segments: Array<QrSegment>, microVersion: Int64): Int64 {
    var total: Int64 = 0
    for (seg in segments) {
        if (!qrMicroSegmentAllowed(seg, microVersion)) {
            return -1
        }
        let modeBits = if (microVersion == 1) {
            0
        } else {
            microVersion - 1
        }
        let cc = qrMicroCharCountBits(seg.mode, microVersion)
        if (!qrCharCountFits(seg.charCount, cc)) {
            return -1
        }
        total += modeBits + cc + seg.bits.size
    }
    total
}

func qrWriteMicroFormat(matrix: QrMatrix, microVersion: Int64, ecc: ?QrEccLevel, mask: Int64): Unit {
    let fmt = qrMicroFormatBits(microVersion, ecc, mask)
    for (i in 0..8) {
        let vbit = ((fmt >> i) & 1) == 1
        let hbit = ((fmt >> (14 - i)) & 1) == 1
        matrix.set(8, i + 1, vbit)
        matrix.set(i + 1, 8, hbit)
    }
}

/** Micro QR 终止符与填充：M1/M3 以 0 补满（末码字 4 bit），M2/M4 按字节对齐后填 `0xEC`/`0x11`。 */
func qrMicroPadData(buffer: QrBitBuffer, capacity: Int64, microVersion: Int64): Unit {
    if (buffer.size() > capacity) {
        throw QrException("Micro QR 数据超出容量", kind: QrErrorKind.DataTooLong)
    }
    let termFull = [3, 5, 7, 9][microVersion - 1]
    let space = capacity - buffer.size()
    let term = if (space < termFull) {
        space
    } else {
        termFull
    }
    buffer.appendZeros(term)
    if (microVersion == 1 || microVersion == 3) {
        buffer.appendZeros(capacity - buffer.size())
    } else {
        let padBits = (8 - (buffer.size() % 8)) % 8
        buffer.appendZeros(padBits)
        let padCount = capacity / 8 - buffer.size() / 8
        var p = 0
        while (p < padCount) {
            if ((p % 2) == 0) {
                buffer.appendByte(0xEC)
            } else {
                buffer.appendByte(0x11)
            }
            p += 1
        }
    }
}

func qrWriteMicroBitStream(segments: Array<QrSegment>, microVersion: Int64): QrBitBuffer {
    let buffer = QrBitBuffer()
    for (seg in segments) {
        if (!qrMicroSegmentAllowed(seg, microVersion)) {
            throw QrException("Micro QR 不支持该模式：${seg.mode}", kind: QrErrorKind.Unsupported)
        }
        if (microVersion > 1) {
            buffer.appendBits(qrMicroModeValue(seg.mode), microVersion - 1)
        }
        let cc = qrMicroCharCountBits(seg.mode, microVersion)
        if (!qrCharCountFits(seg.charCount, cc)) {
            throw QrException("Micro QR 字符计数越界", kind: QrErrorKind.DataTooLong)
        }
        buffer.appendBits(seg.charCount, cc)
        for (bit in seg.bits) {
            buffer.appendBit(bit)
        }
    }
    buffer
}

func qrEncodeMicro(
    segments: Array<QrSegment>,
    microVersion: Int64,
    eccOption: ?QrEccLevel,
    maskOption: ?Int64
): QrCode {
    let levelOpt: ?QrMicroLevel = if (microVersion == 1) {
        qrMicroLevel(1, None)
    } else {
        qrMicroLevel(microVersion, eccOption)
    }
    let level = match (levelOpt) {
        case Some(l) => l
        case None => throw QrException("Micro QR 纠错等级组合非法", kind: QrErrorKind.Unsupported)
    }
    let capacity = level.dataBits
    let buffer = qrWriteMicroBitStream(segments, microVersion)
    if (buffer.size() > capacity) {
        throw QrException("Micro QR 数据超出容量", kind: QrErrorKind.DataTooLong)
    }
    qrMicroPadData(buffer, capacity, microVersion)
    let dataBytes = buffer.toInts()
    let group = level.groups[0]
    let dataBlock = Array<Int64>(group.data, repeat: 0)
    for (k in 0..group.data) {
        dataBlock[k] = dataBytes[k]
    }
    let eccWords = qrRsEncode(dataBlock, group.total - group.data)
    let finalBits = QrBitBuffer()
    if (microVersion == 1 || microVersion == 3) {
        for (k in 0..(group.data - 1)) {
            finalBits.appendByte(dataBlock[k])
        }
        finalBits.appendBits((dataBlock[group.data - 1] >> 4) & 0x0F, 4)
    } else {
        for (k in 0..group.data) {
            finalBits.appendByte(dataBlock[k])
        }
    }
    for (b in eccWords) {
        finalBits.appendByte(b)
    }
    let bits = finalBits.toBoolArray()
    let size = 9 + 2 * microVersion
    let state = QrMatrixState(size, size)
    qrPutFinder8(state, 0, 0, 1, 1)
    var i = 8
    while (i < size) {
        let dark = (i % 2) == 0
        state.setFunc(0, i, dark)
        state.setFunc(i, 0, dark)
        i += 1
    }
    for (j in 0..9) {
        state.markFunc(j, 8)
        state.markFunc(8, j)
    }
    let inc: Int64 = if (microVersion == 1 || microVersion == 3) {
        2
    } else {
        0
    }
    var idx = 0
    var rawRight = size - 1
    while (rawRight >= 2) {
        for (vertical in 0..size) {
            for (z in 0..2) {
                let col = rawRight - z
                let upwards = ((rawRight + inc) & 2) == 0
                let row = if (upwards) {
                    size - 1 - vertical
                } else {
                    vertical
                }
                if (!state.isFunc(col, row) && idx < bits.size) {
                    state.matrix.set(col, row, bits[idx])
                    idx += 1
                }
            }
        }
        rawRight -= 2
    }
    if (idx != bits.size) {
        throw QrException("Micro QR 数据放置位数不匹配：${idx}/${bits.size}", kind: QrErrorKind.EncodingError)
    }
    let candidates = ArrayList<Int64>()
    match (maskOption) {
        case Some(m) =>
            if (m < 0 || m > 3) {
                throw QrException("Micro QR 掩模必须在 0..3：${m}", kind: QrErrorKind.InvalidMask)
            }
            candidates.add(m)
        case None =>
            var m = 0
            while (m < 4) {
                candidates.add(m)
                m += 1
            }
    }
    var bestMask: Int64 = -1
    var bestScore: Int64 = -1
    var bestMatrix = QrMatrix(size, size)
    for (m in candidates) {
        let trial = qrCopyMatrix(state.matrix)
        qrApplyMaskMatrix(trial, state.funcs, m, true)
        let score = qrMicroScore(trial)
        if (score > bestScore) {
            bestScore = score
            bestMask = m
            bestMatrix = trial
        }
    }
    qrWriteMicroFormat(bestMatrix, microVersion, level.ecc, bestMask)
    QrCode(
        family: QrFamily.MicroQr, version: QrVersion.Micro(microVersion), ecc: level.ecc,
        mask: bestMask, matrix: bestMatrix, quietZone: 2, segments: segments,
        eci: None, structuredAppend: None, functionFlags: qrCopyBoolArray(state.funcs)
    )
}
