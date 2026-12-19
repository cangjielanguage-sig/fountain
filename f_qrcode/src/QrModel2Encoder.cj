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

func qrModel2MaskBit(row: Int64, col: Int64, mask: Int64): Bool {
    let prod = row * col
    match (mask) {
        case 0 => ((row + col) % 2) == 0
        case 1 => (row % 2) == 0
        case 2 => (col % 3) == 0
        case 3 => ((row + col) % 3) == 0
        case 4 => (((row / 2) + (col / 3)) % 2) == 0
        case 5 => ((prod % 2) + (prod % 3)) == 0
        case 6 => (((prod % 2) + (prod % 3)) % 2) == 0
        case _ => ((((row + col) % 2) + (prod % 3)) % 2) == 0
    }
}

func qrN3Count(seq: Array<Bool>): Int64 {
    let pattern: Array<Bool> = [true, false, true, true, true, false, true]
    let n = seq.size
    var count: Int64 = 0
    var idx = 0
    while (idx + 7 <= n) {
        var matched = true
        for (k in 0..7) {
            if (seq[idx + k] != pattern[k]) {
                matched = false
                break
            }
        }
        if (matched) {
            var lightBefore = true
            let beforeStart = if (idx - 4 < 0) {
                0
            } else {
                idx - 4
            }
            for (k in beforeStart..idx) {
                if (seq[k]) {
                    lightBefore = false
                }
            }
            var lightAfter = true
            let afterEnd = if (idx + 11 > n) {
                n
            } else {
                idx + 11
            }
            for (k in (idx + 7)..afterEnd) {
                if (seq[k]) {
                    lightAfter = false
                }
            }
            if (idx == 0 || idx == n - 7 || lightBefore || lightAfter) {
                count += 40
                idx += 7
            } else {
                idx += 4
            }
        } else {
            idx += 1
        }
    }
    count
}

func qrModel2Penalty(matrix: QrMatrix): Int64 {
    let n = matrix.width()
    var n1: Int64 = 0
    var n2: Int64 = 0
    var n3: Int64 = 0
    var dark: Int64 = 0
    // N1 行
    for (y in 0..n) {
        var run = 1
        for (x in 1..n) {
            if (matrix.get(x, y) == matrix.get(x - 1, y)) {
                run += 1
            } else {
                if (run >= 5) {
                    n1 += run - 2
                }
                run = 1
            }
        }
        if (run >= 5) {
            n1 += run - 2
        }
    }
    // N1 列 + 暗模块计数
    for (x in 0..n) {
        var run = 1
        for (y in 0..n) {
            if (matrix.get(x, y)) {
                dark += 1
            }
            if (y > 0) {
                if (matrix.get(x, y) == matrix.get(x, y - 1)) {
                    run += 1
                } else {
                    if (run >= 5) {
                        n1 += run - 2
                    }
                    run = 1
                }
            }
        }
        if (run >= 5) {
            n1 += run - 2
        }
    }
    // N2 2x2
    for (y in 0..(n - 1)) {
        for (x in 0..(n - 1)) {
            let v = matrix.get(x, y)
            if (matrix.get(x + 1, y) == v && matrix.get(x, y + 1) == v && matrix.get(x + 1, y + 1) == v) {
                n2 += 3
            }
        }
    }
    // N3 行/列
    for (y in 0..n) {
        let line = Array<Bool>(n, repeat: false)
        for (x in 0..n) {
            line[x] = matrix.get(x, y)
        }
        n3 += qrN3Count(line)
    }
    for (x in 0..n) {
        let line = Array<Bool>(n, repeat: false)
        for (y in 0..n) {
            line[y] = matrix.get(x, y)
        }
        n3 += qrN3Count(line)
    }
    // N4 暗模块比例
    let percent = Float64(dark) * 100.0 / Float64(n * n)
    let n4 = 10 * Int64(qrAbsF(percent - 50.0) / 5.0)
    n1 + n2 + n3 + n4
}

func qrWriteModel2Format(matrix: QrMatrix, ecc: QrEccLevel, mask: Int64): Unit {
    let size = matrix.width()
    let fmt = qrFormatBits(ecc, mask)
    var voffset = 0
    var hoffset = 0
    for (i in 0..8) {
        let vbit = ((fmt >> i) & 1) == 1
        let hbit = ((fmt >> (14 - i)) & 1) == 1
        if (i == 6) {
            voffset += 1
            hoffset = 1
        }
        matrix.set(8, i + voffset, vbit)
        matrix.set(i + hoffset, 8, hbit)
        matrix.set(size - 1 - i, 8, vbit)
        matrix.set(8, size - 1 - i, hbit)
    }
    matrix.set(8, size - 8, true)
}

func qrWriteModel2Version(matrix: QrMatrix, version: Int64): Unit {
    if (version < 7) {
        return
    }
    let size = matrix.width()
    let vi = qrVersionBits(version)
    for (i in 0..6) {
        let b1 = ((vi >> (i * 3)) & 1) == 1
        let b2 = ((vi >> (i * 3 + 1)) & 1) == 1
        let b3 = ((vi >> (i * 3 + 2)) & 1) == 1
        matrix.set(i, size - 11, b1)
        matrix.set(i, size - 10, b2)
        matrix.set(i, size - 9, b3)
        matrix.set(size - 11, i, b1)
        matrix.set(size - 10, i, b2)
        matrix.set(size - 9, i, b3)
    }
}

func qrModel2SegmentsBits(segments: Array<QrSegment>, version: Int64, saInfo: ?QrStructuredAppendInfo): Int64 {
    var total: Int64 = 0
    match (saInfo) {
        case Some(_) => total += 20
        case None => ()
    }
    for (seg in segments) {
        match (seg.mode) {
            case QrMode.Eci =>
                let v = seg.specialValue
                if (v < 128) {
                    total += 12
                } else if (v < 16384) {
                    total += 20
                } else {
                    total += 28
                }
            case QrMode.Fnc1First => total += 4
            case QrMode.Fnc1Second => total += 12
            case QrMode.StructuredAppend => return -1
            case _ =>
                let cc = qrModel2CharCountBits(seg.mode, version)
                if (!qrCharCountFits(seg.charCount, cc)) {
                    return -1
                }
                total += 4 + cc + seg.bits.size
                if (seg.mode == QrMode.Hanzi) {
                    total += 4
                }
        }
    }
    total
}

func qrWriteModel2BitStream(
    segments: Array<QrSegment>,
    version: Int64,
    saInfo: ?QrStructuredAppendInfo
): QrBitBuffer {
    let buffer = QrBitBuffer()
    match (saInfo) {
        case Some(info) =>
            buffer.appendBits(3, 4)
            buffer.appendBits(info.index, 4)
            buffer.appendBits(info.total - 1, 4)
            buffer.appendBits(info.parity, 8)
        case None => ()
    }
    for (seg in segments) {
        match (seg.mode) {
            case QrMode.Eci =>
                buffer.appendBits(7, 4)
                let assignment = seg.specialValue
                if (assignment < 128) {
                    buffer.appendBits(assignment, 8)
                } else if (assignment < 16384) {
                    buffer.appendBits(0x8000 | assignment, 16)
                } else {
                    buffer.appendBits(0xC00000 | assignment, 24)
                }
            case QrMode.Fnc1First =>
                buffer.appendBits(5, 4)
            case QrMode.Fnc1Second =>
                buffer.appendBits(9, 4)
                buffer.appendBits(seg.specialValue & 0xFF, 8)
            case QrMode.StructuredAppend =>
                throw QrException("StructuredAppend 头由 saInfo 写入", kind: QrErrorKind.InvalidArgument)
            case _ =>
                buffer.appendBits(qrModel2ModeValue(seg.mode), 4)
                if (seg.mode == QrMode.Hanzi) {
                    buffer.appendBits(1, 4)
                }
                let ccBits = qrModel2CharCountBits(seg.mode, version)
                if (!qrCharCountFits(seg.charCount, ccBits)) {
                    throw QrException("字符计数超出该版本计数位宽", kind: QrErrorKind.DataTooLong)
                }
                buffer.appendBits(seg.charCount, ccBits)
                for (bit in seg.bits) {
                    buffer.appendBit(bit)
                }
        }
    }
    buffer
}

func qrModel2BaseState(version: Int64): QrMatrixState {
    let size = 17 + 4 * version
    let state = QrMatrixState(size, size)
    qrPutFinder8(state, 0, 0, 1, 1)
    qrPutFinder8(state, size - 8, 0, 1, 0)
    qrPutFinder8(state, 0, size - 8, 0, 1)
    var i = 8
    while (i < size - 8) {
        let dark = (i % 2) == 0
        state.setFunc(6, i, dark)
        state.setFunc(i, 6, dark)
        i += 1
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
                for (r in 0..5) {
                    for (c in 0..5) {
                        let dark = r == 0 || r == 4 || c == 0 || c == 4 || (r == 2 && c == 2)
                        state.setFunc(colC - 2 + c, rowC - 2 + r, dark)
                    }
                }
            }
        }
    }
    state.markFunc(8, size - 8)
    for (j in 0..9) {
        state.markFunc(j, 8)
        state.markFunc(8, j)
    }
    for (j in 0..8) {
        state.markFunc(size - 8 + j, 8)
        state.markFunc(8, size - 1 - j)
    }
    if (version >= 7) {
        for (j in 0..6) {
            state.markFunc(j, size - 11)
            state.markFunc(j, size - 10)
            state.markFunc(j, size - 9)
            state.markFunc(size - 11, j)
            state.markFunc(size - 10, j)
            state.markFunc(size - 9, j)
        }
    }
    state
}

func qrPlaceModel2Bits(state: QrMatrixState, bits: Array<Bool>): Unit {
    let size = state.matrix.width()
    var idx = 0
    var rawRight = size - 1
    while (rawRight >= 1) {
        var base = rawRight
        if (base <= 6) {
            base -= 1
        }
        for (vertical in 0..size) {
            for (z in 0..2) {
                let col = base - z
                if (col < 0) {
                    continue
                }
                var upwards = (base & 2) == 0
                if (col < 6) {
                    upwards = !upwards
                }
                var row = vertical
                if (upwards) {
                    row = size - 1 - vertical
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
        throw QrException("Model 2 数据放置位数不匹配：${idx}/${bits.size}", kind: QrErrorKind.EncodingError)
    }
}

func qrApplyMaskMatrix(matrix: QrMatrix, funcs: Array<Bool>, mask: Int64, isMicro: Bool): Unit {
    let w = matrix.width()
    let h = matrix.height()
    for (y in 0..h) {
        for (x in 0..w) {
            if (!funcs[y * w + x]) {
                let bit = if (isMicro) {
                    qrMicroMaskBit(y, x, mask)
                } else {
                    qrModel2MaskBit(y, x, mask)
                }
                if (bit) {
                    matrix.set(x, y, !matrix.get(x, y))
                }
            }
        }
    }
}

func qrFindEci(segments: Array<QrSegment>): ?Int64 {
    for (seg in segments) {
        if (seg.mode == QrMode.Eci) {
            return Some(seg.specialValue)
        }
    }
    None
}

func qrCopyBoolArray(source: Array<Bool>): Array<Bool> {
    let result = Array<Bool>(source.size, repeat: false)
    for (i in 0..source.size) {
        result[i] = source[i]
    }
    result
}

/** 终止符、字节对齐补位与 `0xEC`/`0x11` 填充码字（ISO/IEC 18004 §7.4.10）。 */
func qrModel2PadData(buffer: QrBitBuffer, capacity: Int64): Unit {
    if (buffer.size() > capacity) {
        throw QrException("数据超出容量：${buffer.size()} > ${capacity}", kind: QrErrorKind.DataTooLong)
    }
    let termSpace = capacity - buffer.size()
    let term = if (termSpace < 4) {
        termSpace
    } else {
        4
    }
    buffer.appendZeros(term)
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

/** 返回 8 个候选掩模的最小惩罚分下标；平局取较小掩模号。 */
func qrPickBestMask(penalties: Array<Int64>): Int64 {
    if (penalties.size == 0) {
        return 0
    }
    var best = 0
    var bestPenalty = penalties[0]
    for (m in 1..penalties.size) {
        if (penalties[m] < bestPenalty) {
            bestPenalty = penalties[m]
            best = m
        }
    }
    best
}

func qrEncodeModel2(
    segments: Array<QrSegment>,
    version: Int64,
    ecc: QrEccLevel,
    maskOption: ?Int64,
    saInfo: ?QrStructuredAppendInfo
): QrCode {
    let capacity = qrModel2CapacityBits(version, ecc)
    let buffer = qrWriteModel2BitStream(segments, version, saInfo)
    qrModel2PadData(buffer, capacity)
    let dataBytes = buffer.toInts()
    // 分块 + RS 纠错
    let blockDataList = ArrayList<Array<Int64>>()
    let blockEccList = ArrayList<Array<Int64>>()
    var offset = 0
    let groups = qrModel2Ecc(version, ecc)
    for (group in groups) {
        var b = 0
        while (b < group.count) {
            let blockData = Array<Int64>(group.data, repeat: 0)
            for (k in 0..group.data) {
                blockData[k] = dataBytes[offset + k]
            }
            offset += group.data
            let eccWords = qrRsEncode(blockData, group.total - group.data)
            blockDataList.add(blockData)
            blockEccList.add(eccWords)
            b += 1
        }
    }
    // 交织 + 余数位
    let finalBits = QrBitBuffer()
    var maxData = 0
    for (block in blockDataList) {
        if (block.size > maxData) {
            maxData = block.size
        }
    }
    for (i in 0..maxData) {
        for (block in blockDataList) {
            if (i < block.size) {
                finalBits.appendByte(block[i])
            }
        }
    }
    var maxEcc = 0
    for (block in blockEccList) {
        if (block.size > maxEcc) {
            maxEcc = block.size
        }
    }
    for (i in 0..maxEcc) {
        for (block in blockEccList) {
            if (i < block.size) {
                finalBits.appendByte(block[i])
            }
        }
    }
    finalBits.appendZeros(qrModel2Remainder(version))
    let bits = finalBits.toBoolArray()
    // 构建矩阵
    let state = qrModel2BaseState(version)
    qrPlaceModel2Bits(state, bits)
    // 选择掩模
    let candidates = ArrayList<Int64>()
    match (maskOption) {
        case Some(m) =>
            if (m < 0 || m > 7) {
                throw QrException("Model 2 掩模必须在 0..7：${m}", kind: QrErrorKind.InvalidMask)
            }
            candidates.add(m)
        case None =>
            var m = 0
            while (m < 8) {
                candidates.add(m)
                m += 1
            }
    }
    var bestMask: Int64 = candidates[0]
    if (candidates.size > 1) {
        let penalties = Array<Int64>(8, repeat: 0)
        for (m in 0..8) {
            let trial = qrCopyMatrix(state.matrix)
            qrApplyMaskMatrix(trial, state.funcs, m, false)
            penalties[m] = qrModel2Penalty(trial)
        }
        bestMask = qrPickBestMask(penalties)
    }
    let bestMatrix = qrCopyMatrix(state.matrix)
    qrApplyMaskMatrix(bestMatrix, state.funcs, bestMask, false)
    qrWriteModel2Format(bestMatrix, ecc, bestMask)
    qrWriteModel2Version(bestMatrix, version)
    QrCode(
        family: QrFamily.QrModel2, version: QrVersion.Model2(version), ecc: Some(ecc),
        mask: bestMask, matrix: bestMatrix, quietZone: 4, segments: segments,
        eci: qrFindEci(segments), structuredAppend: saInfo,
        functionFlags: qrCopyBoolArray(state.funcs)
    )
}
