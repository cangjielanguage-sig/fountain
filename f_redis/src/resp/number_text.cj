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
package fountain::f_redis.resp

import fountain::f_redis.exception.RedisErrorException

private let MAX_SAFE_EXPONENT: Int64 = 10000
private let MAX_RESP_DOUBLE_DIGITS: Int64 = 1024

/** 严格解析十进制整数文本（支持可选 +/- 号），溢出或非法字符返回 None。 */
public func parseRespInt(text: String): ?Int64 {
    let bytes = text.toArray()
    if (bytes.size == 0) {
        return None
    }
    var i = 0
    var neg = false
    if (bytes[0] == 45) {
        neg = true
        i = 1
    } else if (bytes[0] == 43) {
        i = 1
    }
    if (i >= bytes.size) {
        return None
    }
    var value: Int64 = 0
    var sawDigit = false
    while (i < bytes.size) {
        let c = Int64(bytes[i])
        if (c < 48 || c > 57) {
            return None
        }
        let d = c - 48
        if (value > 922337203685477580) {
            return None
        }
        if (value == 922337203685477580 && d > 7) {
            if (neg && d == 8 && i + 1 == bytes.size) {
                return Some(Int64.Min)
            }
            return None
        }
        value = value * 10 + d
        sawDigit = true
        i += 1
    }
    if (!sawDigit) {
        return None
    }
    return Some(if (neg) { -value } else { value })
}

private func asciiLower(b: Byte): Byte {
    if (b >= 65 && b <= 90) {
        return UInt8(Int64(b) + 32)
    }
    return b
}

private func matchesWord(bytes: Array<Byte>, start: Int64, word: String): Bool {
    let w = word.toArray()
    if (start + w.size != bytes.size) {
        return false
    }
    for (j in 0..w.size) {
        if (asciiLower(bytes[start + j]) != w[j]) {
            return false
        }
    }
    return true
}

/**
 * 严格解析浮点文本：支持 `+`/`-`、小数、指数 `e/E`、`inf`/`-inf`/`nan`，
 * 拒绝尾随字符与缺失数字；指数上限避免超长循环。非法文本返回 None。
 */
public func parseRespDouble(text: String): ?Float64 {
    let bytes = text.toArray()
    if (bytes.size == 0) {
        return None
    }
    var i = 0
    var neg = false
    if (bytes[0] == 45) {
        neg = true
        i = 1
    } else if (bytes[0] == 43) {
        i = 1
    }
    if (i >= bytes.size) {
        return None
    }
    if (matchesWord(bytes, i, "inf") || matchesWord(bytes, i, "infinity")) {
        return Some(if (neg) { -Float64.Inf } else { Float64.Inf })
    }
    if (matchesWord(bytes, i, "nan")) {
        return Some(Float64.NaN)
    }
    var mantissa: Float64 = 0.0
    var digits: Int64 = 0
    var fracDigits: Int64 = 0
    while (i < bytes.size && bytes[i] >= 48 && bytes[i] <= 57) {
        digits += 1
        if (digits > MAX_RESP_DOUBLE_DIGITS) {
            throw RedisErrorException("RESP double mantissa digits exceed limit")
        }
        mantissa = mantissa * 10.0 + Float64(Int64(bytes[i]) - 48)
        i += 1
    }
    if (i < bytes.size && bytes[i] == 46) {
        i += 1
        while (i < bytes.size && bytes[i] >= 48 && bytes[i] <= 57) {
            fracDigits += 1
            digits += 1
            if (digits > MAX_RESP_DOUBLE_DIGITS) {
                throw RedisErrorException("RESP double mantissa digits exceed limit")
            }
            mantissa = mantissa * 10.0 + Float64(Int64(bytes[i]) - 48)
            i += 1
        }
    }
    if (digits == 0) {
        return None
    }
    var exponent: Int64 = 0
    if (i < bytes.size && (bytes[i] == 101 || bytes[i] == 69)) {
        i += 1
        var expNeg = false
        if (i < bytes.size && bytes[i] == 45) {
            expNeg = true
            i += 1
        } else if (i < bytes.size && bytes[i] == 43) {
            i += 1
        }
        var expDigits: Int64 = 0
        while (i < bytes.size && bytes[i] >= 48 && bytes[i] <= 57) {
            exponent = exponent * 10 + (Int64(bytes[i]) - 48)
            expDigits += 1
            if (exponent > MAX_SAFE_EXPONENT) {
                return None
            }
            i += 1
        }
        if (expDigits == 0) {
            return None
        }
        if (expNeg) {
            exponent = -exponent
        }
    }
    if (i != bytes.size) {
        return None
    }
    let exp10 = exponent - fracDigits
    if (mantissa == 0.0) {
        return Some(if (neg) { -0.0 } else { 0.0 })
    }
    if (exp10 > 320) {
        return Some(if (neg) { -Float64.Inf } else { Float64.Inf })
    }
    if (exp10 < -330) {
        return Some(if (neg) { -0.0 } else { 0.0 })
    }
    var factor: Float64 = 1.0
    let steps = if (exp10 > 0) { exp10 } else { -exp10 }
    for (_ in 0..steps) {
        factor = if (exp10 > 0) { factor * 10.0 } else { factor / 10.0 }
    }
    let result = mantissa * factor
    return Some(if (neg) { -result } else { result })
}
