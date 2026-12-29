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

/** 位缓冲：按 MSB 优先追加位，供编码管线组装数据位流。 */
class QrBitBuffer {
    private let bits = ArrayList<Bool>()

    func size(): Int64 {
        this.bits.size
    }

    func appendBit(bit: Bool): Unit {
        this.bits.add(bit)
    }

    func appendBits(value: Int64, length: Int64): Unit {
        if (length < 0) {
            throw QrException("位长度不能为负：${length}", kind: QrErrorKind.InvalidArgument)
        }
        for (i in 0..length) {
            let shift = length - 1 - i
            this.bits.add(((value >> shift) & 1) == 1)
        }
    }

    func appendByte(value: Int64): Unit {
        this.appendBits(value, 8)
    }

    func appendZeros(count: Int64): Unit {
        for (_ in 0..count) {
            this.bits.add(false)
        }
    }

    func get(index: Int64): Bool {
        this.bits[index]
    }

    func toInts(): Array<Int64> {
        let count = (this.bits.size + 7) / 8
        let result = Array<Int64>(count, repeat: 0)
        for (i in 0..count) {
            var value = 0
            for (j in 0..8) {
                let idx = i * 8 + j
                value = value << 1
                if (idx < this.bits.size && this.bits[idx]) {
                    value |= 1
                }
            }
            result[i] = value
        }
        result
    }

    func toBoolArray(): Array<Bool> {
        this.bits.toArray()
    }
}

class QrGaloisTables {
    let exp: Array<Int64>
    let log: Array<Int64>

    init() {
        let e = Array<Int64>(512, repeat: 0)
        let l = Array<Int64>(256, repeat: 0)
        var x = 1
        for (i in 0..255) {
            e[i] = x
            l[x] = i
            x <<= 1
            if ((x & 0x100) != 0) {
                x ^= 0x11D
            }
        }
        for (i in 255..512) {
            e[i] = e[i - 255]
        }
        this.exp = e
        this.log = l
    }
}

let QR_GF_TABLES = QrGaloisTables()

func qrGfExp(index: Int64): Int64 {
    let normalized = ((index % 255) + 255) % 255
    QR_GF_TABLES.exp[normalized]
}

func qrGfLog(value: Int64): Int64 {
    if (value <= 0 || value >= 256) {
        throw QrException("GF(256) 对数输入非法：${value}", kind: QrErrorKind.InvalidArgument)
    }
    QR_GF_TABLES.log[value]
}

func qrGfMul(a: Int64, b: Int64): Int64 {
    if (a == 0 || b == 0) {
        return 0
    }
    qrGfExp(qrGfLog(a) + qrGfLog(b))
}

func qrGfDiv(a: Int64, b: Int64): Int64 {
    if (b == 0) {
        throw QrException("GF(256) 除数为 0", kind: QrErrorKind.InvalidArgument)
    }
    if (a == 0) {
        return 0
    }
    qrGfExp(qrGfLog(a) + 255 - qrGfLog(b))
}

/** Reed-Solomon 生成多项式，高次在前（首项固定为 1）。 */
func qrRsGenerator(eccCount: Int64): Array<Int64> {
    if (eccCount <= 0) {
        throw QrException("纠错码字数必须为正：${eccCount}", kind: QrErrorKind.InvalidArgument)
    }
    var poly: Array<Int64> = [1]
    for (i in 0..eccCount) {
        let root = qrGfExp(i)
        let next = Array<Int64>(poly.size + 1, repeat: 0)
        for (k in 0..poly.size) {
            next[k] ^= qrGfMul(poly[k], root)
            next[k + 1] ^= poly[k]
        }
        poly = next
    }
    let result = Array<Int64>(eccCount + 1, repeat: 0)
    for (i in 0..=eccCount) {
        result[i] = poly[eccCount - i]
    }
    result
}

/** 对 data 字节序列按生成多项式计算 eccCount 个纠错码字。 */
func qrRsEncode(data: Array<Int64>, eccCount: Int64): Array<Int64> {
    if (eccCount <= 0) {
        return []
    }
    let generator = qrRsGenerator(eccCount)
    let work = Array<Int64>(data.size + eccCount, repeat: 0)
    for (i in 0..data.size) {
        work[i] = data[i] & 0xFF
    }
    for (k in 0..data.size) {
        let coef = work[k]
        if (coef != 0) {
            let lcoef = qrGfLog(coef)
            for (j in 0..generator.size) {
                let g = generator[j]
                if (g != 0) {
                    work[k + j] ^= qrGfExp(lcoef + qrGfLog(g))
                }
            }
        }
    }
    let result = Array<Int64>(eccCount, repeat: 0)
    for (i in 0..eccCount) {
        result[i] = work[data.size + i] & 0xFF
    }
    result
}

/** BCH 校验位：data << checkBits 对 generator（次数 checkBits）取余。 */
func qrBchRemainder(data: Int64, generator: Int64, checkBits: Int64): Int64 {
    let totalBits = 20
    var value = data << checkBits
    var bit = totalBits
    while (bit >= checkBits) {
        if (((value >> bit) & 1) == 1) {
            value ^= generator << (bit - checkBits)
        }
        bit -= 1
    }
    value
}

func qrFormatData(ecc: QrEccLevel, mask: Int64): Int64 {
    let indicator = match (ecc) {
        case QrEccLevel.L => 1
        case QrEccLevel.M => 0
        case QrEccLevel.Q => 3
        case QrEccLevel.H => 2
    }
    (indicator << 3) | (mask & 7)
}

func qrFormatBits(ecc: QrEccLevel, mask: Int64): Int64 {
    let data = qrFormatData(ecc, mask)
    let rem = qrBchRemainder(data, 0x537, 10)
    ((data << 10) | rem) ^ 0x5412
}

func qrVersionBits(version: Int64): Int64 {
    let rem = qrBchRemainder(version, 0x1F25, 12)
    (version << 12) | rem
}

func qrMicroFormatBits(version: Int64, ecc: ?QrEccLevel, mask: Int64): Int64 {
    var symbol = 0
    match (qrMicroLevel(version, ecc)) {
        case Some(level) => symbol = level.formatSymbol
        case None => throw QrException("Micro QR 纠错等级组合非法", kind: QrErrorKind.Unsupported)
    }
    let data = (symbol << 2) | (mask & 3)
    let rem = qrBchRemainder(data, 0x537, 10)
    ((data << 10) | rem) ^ 0x4445
}

/** rMQR 18 位格式信息（未异或两份掩模；低 12 位为 BCH 校验）。 */
func qrRmqrFormatBits(indicator: Int64, isH: Bool): Int64 {
    var data = indicator & 0x1F
    if (isH) {
        data |= 1 << 5
    }
    let rem = qrBchRemainder(data, 0x1F25, 12)
    (data << 12) | rem
}
