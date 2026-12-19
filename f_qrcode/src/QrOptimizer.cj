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

func qrGroupVersion(group: Int64): Int64 {
    if (group == 1) {
        10
    } else if (group == 2) {
        27
    } else {
        1
    }
}

func qrUtf8Length(cp: Int64): Int64 {
    if (cp < 0x80) {
        1
    } else if (cp < 0x800) {
        2
    } else if (cp < 0x10000) {
        3
    } else {
        4
    }
}

func qrRuneArray(text: String): Array<Rune> {
    let list = ArrayList<Rune>()
    for (r in text.runes()) {
        list.add(r)
    }
    list.toArray()
}

func qrNumericDataBits(len: Int64): Int64 {
    let rem = len % 3
    let remBits = if (rem == 1) {
        4
    } else if (rem == 2) {
        7
    } else {
        0
    }
    (len / 3) * 10 + remBits
}

func qrAlnumDataBits(len: Int64): Int64 {
    (len / 2) * 11 + (len % 2) * 6
}

func qrTryKanji(text: String): ?QrSegment {
    try {
        Some(QrSegment.kanji(text))
    } catch (_: QrException) {
        None
    }
}

func qrTryHanzi(text: String): ?QrSegment {
    try {
        Some(QrSegment.hanzi(text))
    } catch (_: QrException) {
        None
    }
}

/** 单模式启发式：全数字→Numeric，全字母数字→Alphanumeric，否则 Byte（优先尝试 Kanji/Hanzi）。 */
func qrHeuristicSegments(text: String, encoding: QrTextEncoding): Array<QrSegment> {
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
    match (qrTryHanzi(text)) {
        case Some(seg) => return [seg]
        case None => ()
    }
    [QrSegment.text(text, encoding: encoding)]
}

/** Model 2 自动分段动态规划（Numeric / Alphanumeric / Byte，另比较整段 Kanji / Hanzi）。 */
func qrOptimizeModel2(text: String, versionGroup: Int64, encoding: QrTextEncoding): Array<QrSegment> {
    let runes = qrRuneArray(text)
    let n = runes.size
    if (n == 0) {
        throw QrException("内容不能为空", kind: QrErrorKind.InvalidArgument)
    }
    let digit = Array<Bool>(n, repeat: false)
    let alnum = Array<Bool>(n, repeat: false)
    let prefixBytes = Array<Int64>(n + 1, repeat: 0)
    let version = qrGroupVersion(versionGroup)
    for (i in 0..n) {
        let cp = Int64(UInt32(runes[i]))
        digit[i] = cp >= 48 && cp <= 57
        alnum[i] = qrAlnumValue(cp) >= 0
        prefixBytes[i + 1] = prefixBytes[i] + qrUtf8Length(cp)
    }
    let numericCC = qrModel2CharCountBits(QrMode.Numeric, version)
    let alnumCC = qrModel2CharCountBits(QrMode.Alphanumeric, version)
    let byteCC = qrModel2CharCountBits(QrMode.Byte, version)
    let maxNumeric = (1 << numericCC) - 1
    let maxAlnum = (1 << alnumCC) - 1
    let maxByte = (1 << byteCC) - 1
    let inf: Int64 = 1 << 60
    let dp = Array<Int64>(n + 1, repeat: inf)
    let prev = Array<Int64>(n + 1, repeat: -1)
    let prevMode = Array<Int64>(n + 1, repeat: -1)
    dp[0] = 0
    for (i in 0..n) {
        if (dp[i] >= inf) {
            continue
        }
        // Numeric
        var j = i
        while (j < n && digit[j]) {
            let len = j - i + 1
            if (len > maxNumeric) {
                break
            }
            let cost = dp[i] + 4 + numericCC + qrNumericDataBits(len)
            if (cost < dp[j + 1]) {
                dp[j + 1] = cost
                prev[j + 1] = i
                prevMode[j + 1] = 0
            }
            j += 1
        }
        // Alphanumeric
        j = i
        while (j < n && alnum[j]) {
            let len = j - i + 1
            if (len > maxAlnum) {
                break
            }
            let cost = dp[i] + 4 + alnumCC + qrAlnumDataBits(len)
            if (cost < dp[j + 1]) {
                dp[j + 1] = cost
                prev[j + 1] = i
                prevMode[j + 1] = 1
            }
            j += 1
        }
        // Byte
        j = i + 1
        while (j <= n) {
            let byteLen = prefixBytes[j] - prefixBytes[i]
            if (byteLen > maxByte) {
                break
            }
            let cost = dp[i] + 4 + byteCC + 8 * byteLen
            if (cost < dp[j]) {
                dp[j] = cost
                prev[j] = i
                prevMode[j] = 2
            }
            j += 1
        }
    }
    // 整段 Kanji / Hanzi 候选
    var bestBits = dp[n]
    var singleSegment: ?QrSegment = None
    let kanjiCC = qrModel2CharCountBits(QrMode.Kanji, version)
    let hanziCC = qrModel2CharCountBits(QrMode.Hanzi, version)
    match (qrTryKanji(text)) {
        case Some(seg) =>
            if (qrCharCountFits(seg.charCount, kanjiCC)) {
                let bits = 4 + kanjiCC + seg.bitLength
                if (bits < bestBits) {
                    bestBits = bits
                    singleSegment = Some(seg)
                }
            }
        case None => ()
    }
    match (qrTryHanzi(text)) {
        case Some(seg) =>
            if (qrCharCountFits(seg.charCount, hanziCC)) {
                let bits = 8 + hanziCC + seg.bitLength
                if (bits < bestBits) {
                    bestBits = bits
                    singleSegment = Some(seg)
                }
            }
        case None => ()
    }
    match (singleSegment) {
        case Some(seg) => return [seg]
        case None => ()
    }
    // 回溯
    let starts = ArrayList<Int64>()
    let ends = ArrayList<Int64>()
    let modes = ArrayList<Int64>()
    var cur = n
    while (cur > 0) {
        let p = prev[cur]
        if (p < 0) {
            throw QrException("自动分段失败", kind: QrErrorKind.EncodingError)
        }
        starts.add(p)
        ends.add(cur)
        modes.add(prevMode[cur])
        cur = p
    }
    let segments = ArrayList<QrSegment>()
    var idx = starts.size - 1
    while (idx >= 0) {
        let part = String(runes[starts[idx]..ends[idx]])
        let m = modes[idx]
        if (m == 0) {
            segments.add(QrSegment.numeric(part))
        } else if (m == 1) {
            segments.add(QrSegment.alphanumeric(part))
        } else {
            segments.add(QrSegment.text(part, encoding: encoding))
        }
        idx -= 1
    }
    segments.toArray()
}
