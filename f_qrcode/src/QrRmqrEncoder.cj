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

func qrRmqrCharCountBits(spec: QrRmqrSpec, mode: QrMode): Int64 {
    match (mode) {
        case QrMode.Numeric => spec.ccNumeric
        case QrMode.Alphanumeric => spec.ccAlnum
        case QrMode.Byte => spec.ccByte
        case QrMode.Kanji => spec.ccKanji
        case _ => throw QrException("rMQR 不支持该模式：${mode}", kind: QrErrorKind.Unsupported)
    }
}

func qrRmqrSegmentAllowed(seg: QrSegment): Bool {
    seg.mode == QrMode.Numeric || seg.mode == QrMode.Alphanumeric || seg.mode == QrMode.Byte ||
        seg.mode == QrMode.Kanji
}

func qrRmqrSegmentsBits(segments: Array<QrSegment>, spec: QrRmqrSpec): Int64 {
    var total: Int64 = 0
    for (seg in segments) {
        if (!qrRmqrSegmentAllowed(seg)) {
            return -1
        }
        let cc = qrRmqrCharCountBits(spec, seg.mode)
        if (!qrCharCountFits(seg.charCount, cc)) {
            return -1
        }
        total += 3 + cc + seg.bits.size
    }
    total
}

func qrWriteRmqrFormat(matrix: QrMatrix, indicator: Int64, isH: Bool): Unit {
    let height = matrix.height()
    let width = matrix.width()
    let raw = qrRmqrFormatBits(indicator, isH)
    let left = raw ^ 0x1FAB2
    let right = raw ^ 0x20A7B
    for (n in 0..18) {
        let di = n % 5
        let dj = n / 5
        let dark = ((left >> n) & 1) == 1
        matrix.set(8 + dj, 1 + di, dark)
    }
    let si = height - 6
    let sj = width - 8
    for (n in 0..15) {
        let di = n % 5
        let dj = n / 5
        let dark = ((right >> n) & 1) == 1
        matrix.set(sj + dj, si + di, dark)
    }
    matrix.set(width - 5, height - 6, ((right >> 15) & 1) == 1)
    matrix.set(width - 4, height - 6, ((right >> 16) & 1) == 1)
    matrix.set(width - 3, height - 6, ((right >> 17) & 1) == 1)
}

func qrEncodeRmqr(
    segments: Array<QrSegment>,
    height: Int64,
    width: Int64,
    eccOption: ?QrEccLevel,
    maskOption: ?Int64
): QrCode {
    let spec = match (qrRmqrFind(height, width)) {
        case Some(s) => s
        case None => throw QrException("非法 rMQR 尺寸：R${height}x${width}", kind: QrErrorKind.InvalidVersion)
    }
    var isH = false
    match (eccOption) {
        case Some(QrEccLevel.M) => isH = false
        case Some(QrEccLevel.H) => isH = true
        case _ => throw QrException("rMQR 只支持 M / H 纠错等级", kind: QrErrorKind.Unsupported)
    }
    match (maskOption) {
        case Some(m) =>
            if (m != 0) {
                throw QrException("rMQR 仅支持标准单掩模（mask = 0）", kind: QrErrorKind.InvalidMask)
            }
        case None => ()
    }
    let dataBitsMax = if (isH) {
        spec.dataBitsH
    } else {
        spec.dataBitsM
    }
    let buffer = QrBitBuffer()
    for (seg in segments) {
        if (!qrRmqrSegmentAllowed(seg)) {
            throw QrException("rMQR 不支持该模式：${seg.mode}", kind: QrErrorKind.Unsupported)
        }
        buffer.appendBits(qrRmqrModeValue(seg.mode), 3)
        let cc = qrRmqrCharCountBits(spec, seg.mode)
        if (!qrCharCountFits(seg.charCount, cc)) {
            throw QrException("rMQR 字符计数越界", kind: QrErrorKind.DataTooLong)
        }
        buffer.appendBits(seg.charCount, cc)
        for (bit in seg.bits) {
            buffer.appendBit(bit)
        }
    }
    if (buffer.size() > dataBitsMax) {
        throw QrException("rMQR 数据超出容量", kind: QrErrorKind.DataTooLong)
    }
    if (buffer.size() + 3 <= dataBitsMax) {
        buffer.appendZeros(3)
    }
    let dataCodewordsCount = dataBitsMax / 8
    let temp = buffer.toInts()
    let dataCw = Array<Int64>(dataCodewordsCount, repeat: 0)
    for (i in 0..dataCodewordsCount) {
        if (i < temp.size) {
            dataCw[i] = temp[i]
        } else {
            let padIndex = i - temp.size
            if ((padIndex % 2) == 0) {
                dataCw[i] = 0xEC
            } else {
                dataCw[i] = 0x11
            }
        }
    }
    let groups = if (isH) {
        spec.groupsH
    } else {
        spec.groupsM
    }
    let blockDataList = ArrayList<Array<Int64>>()
    let blockEccList = ArrayList<Array<Int64>>()
    var offset = 0
    for (group in groups) {
        var b = 0
        while (b < group.count) {
            let blockData = Array<Int64>(group.data, repeat: 0)
            for (k in 0..group.data) {
                blockData[k] = dataCw[offset + k]
            }
            offset += group.data
            let eccWords = qrRsEncode(blockData, group.total - group.data)
            blockDataList.add(blockData)
            blockEccList.add(eccWords)
            b += 1
        }
    }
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
    finalBits.appendZeros(spec.remainderBits)
    let bits = finalBits.toBoolArray()
    // 构建矩阵
    let state = QrMatrixState(width, height)
    // 主定位图案 7x7 + 分隔符
    for (r in 0..7) {
        for (c in 0..7) {
            let dark = r == 0 || r == 6 || c == 0 || c == 6 || (r >= 2 && r <= 4 && c >= 2 && c <= 4)
            state.setFunc(c, r, dark)
        }
    }
    for (n in 0..8) {
        if (n < height) {
            state.setFunc(7, n, false)
        }
        if (height >= 9) {
            state.setFunc(n, 7, false)
        }
    }
    // 副定位图案 5x5（右下）
    for (i in 0..5) {
        for (j in 0..5) {
            let row = height - 1 - i
            let col = width - 1 - j
            let dark = i == 0 || i == 4 || j == 0 || j == 4
            state.setFunc(col, row, dark)
        }
    }
    state.setFunc(width - 3, height - 3, true)
    // 角部定位图案
    state.setFunc(0, height - 1, true)
    state.setFunc(1, height - 1, true)
    state.setFunc(2, height - 1, true)
    if (height >= 11) {
        state.setFunc(0, height - 2, true)
        state.setFunc(1, height - 2, false)
    }
    state.setFunc(width - 1, 0, true)
    state.setFunc(width - 2, 0, true)
    state.setFunc(width - 1, 1, true)
    state.setFunc(width - 2, 1, false)
    // 对齐图案（上下边）
    let alignCols = qrRmqrAlignColumns(width)
    for (centerX in alignCols) {
        for (i in 0..3) {
            for (j in 0..3) {
                let dark = i == 0 || i == 2 || j == 0 || j == 2
                let col = centerX + j - 1
                state.setFunc(col, i, dark)
                state.setFunc(col, height - 1 - i, dark)
            }
        }
    }
    // 水平时序
    for (col in 0..width) {
        let dark = (col % 2) == 0
        if (!state.isFunc(col, 0)) {
            state.setFunc(col, 0, dark)
        }
        if (!state.isFunc(col, height - 1)) {
            state.setFunc(col, height - 1, dark)
        }
    }
    // 垂直时序
    let vCols = ArrayList<Int64>()
    vCols.add(0)
    vCols.add(width - 1)
    for (c in alignCols) {
        vCols.add(c)
    }
    for (row in 0..height) {
        let dark = (row % 2) == 0
        for (col in vCols) {
            if (!state.isFunc(col, row)) {
                state.setFunc(col, row, dark)
            }
        }
    }
    // 预留格式信息位（18 + 18）
    for (n in 0..18) {
        let di = n % 5
        let dj = n / 5
        state.markFunc(8 + dj, 1 + di)
    }
    let si = height - 6
    let sj = width - 8
    for (n in 0..15) {
        let di = n % 5
        let dj = n / 5
        state.markFunc(sj + dj, si + di)
    }
    for (k in 0..3) {
        state.markFunc(width - 5 + k, height - 6)
    }
    // 数据放置
    var bitIdx = 0
    var cx = width - 2
    var cy = height - 6
    var dy: Int64 = -1
    let guardLimit = width * height * 4 + 16
    var guard = 0
    while (bitIdx < bits.size && guard < guardLimit) {
        guard += 1
        for (dx in 0..2) {
            let x = cx - dx
            if (x >= 0 && x < width && cy >= 0 && cy < height && !state.isFunc(x, cy)) {
                if (bitIdx < bits.size) {
                    state.matrix.set(x, cy, bits[bitIdx])
                    bitIdx += 1
                }
            }
        }
        if (bitIdx >= bits.size) {
            break
        }
        if (dy < 0 && cy == 1) {
            cx -= 2
            dy = 1
        } else if (dy > 0 && cy == height - 2) {
            cx -= 2
            dy = -1
        } else {
            cy += dy
        }
    }
    if (bitIdx != bits.size) {
        throw QrException("rMQR 数据放置位数不匹配：${bitIdx}/${bits.size}", kind: QrErrorKind.EncodingError)
    }
    // 掩模（标准单掩模）
    for (y in 0..height) {
        for (x in 0..width) {
            if (!state.isFunc(x, y)) {
                if (qrModel2MaskBit(y, x, 4)) {
                    state.matrix.set(x, y, !state.matrix.get(x, y))
                }
            }
        }
    }
    qrWriteRmqrFormat(state.matrix, spec.indicator, isH)
    QrCode(
        family: QrFamily.Rmqr, version: QrVersion.Rmqr(height, width),
        ecc: Some(if (isH) {
            QrEccLevel.H
        } else {
            QrEccLevel.M
        }),
        mask: 0, matrix: state.matrix, quietZone: 2, segments: segments,
        eci: None, structuredAppend: None, functionFlags: qrCopyBoolArray(state.funcs)
    )
}
