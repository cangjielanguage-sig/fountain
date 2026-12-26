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
package fountain::f_toml

import std.io.InputStream
import std.collection.ArrayList
import std.convert.*
import fountain::f_base.StringGenerator

internal func utf8EncodedLength(cp: Int64): Int64 {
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

internal class TomlStringCollector {
    private let limit: Int64
    private let out = StringGenerator()
    private var bytes: Int64 = 0

    init(limit: Int64) {
        this.limit = limit
    }

    func appendRune(r: Rune, line: Int64, column: Int64): Unit {
        let count = utf8EncodedLength(r.position())
        if (this.bytes + count > this.limit) {
            throw TomlException(
                "字符串解码后的 UTF-8 字节数超过上限 ${this.limit}",
                line,
                column,
                kind: TomlErrorKind.LimitExceeded
            )
        }
        this.bytes += count
        this.out.append(r)
    }

    func appendCp(cp: Int64, line: Int64, column: Int64): Unit {
        this.appendRune(Rune(cp), line, column)
    }

    func result(): String {
        this.out.toString()
    }
}

internal func isBareKeyChar(cp: Int64): Bool {
    (cp >= 48 && cp <= 57) || (cp >= 65 && cp <= 90) || (cp >= 97 && cp <= 122) || cp == 95 || cp == 45
}

internal func isHorizontalWs(cp: Int64): Bool {
    cp == 0x20 || cp == 0x09
}

internal func isForbiddenSingleLineControl(cp: Int64): Bool {
    (cp < 0x20 && cp != 0x09) || cp == 0x7F
}

internal func isForbiddenMultilineControl(cp: Int64): Bool {
    (cp < 0x20 && cp != 0x09 && cp != 0x0A) || cp == 0x7F
}

internal func hexValueOf(cp: Int64): Int64 {
    if (cp >= 48 && cp <= 57) {
        cp - 48
    } else if (cp >= 65 && cp <= 70) {
        cp - 65 + 10
    } else if (cp >= 97 && cp <= 102) {
        cp - 97 + 10
    } else {
        -1
    }
}

internal func decimalDigit(cp: Int64): Int64 {
    if (cp >= 48 && cp <= 57) {
        cp - 48
    } else {
        -1
    }
}

internal func isAsciiLetter(cp: Int64): Bool {
    (cp >= 65 && cp <= 90) || (cp >= 97 && cp <= 122)
}

internal func isValueBoundary(cp: Int64): Bool {
    cp == 0x20 || cp == 0x09 || cp == 0x0A || cp == 44 || cp == 93 || cp == 125 || cp == 35
}

internal func isValueTokenStart(cp: Int64): Bool {
    cp == 43 || cp == 45 || cp == 46 || cp == 95 || (cp >= 48 && cp <= 57) || isAsciiLetter(cp)
}

internal func startsWithAscii(text: String, prefix: String): Bool {
    let textBytes = text.toArray()
    let prefixBytes = prefix.toArray()
    if (textBytes.size < prefixBytes.size) {
        return false
    }
    for (i in 0..prefixBytes.size) {
        if (textBytes[i] != prefixBytes[i]) {
            return false
        }
    }
    true
}

internal func containsFloatMarker(token: String): Bool {
    let bytes = token.toArray()
    for (b in bytes) {
        let cp = Int64(b)
        if (cp == 46 || cp == 101 || cp == 69) {
            return true
        }
    }
    false
}

internal func isLeapYear(year: Int64): Bool {
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

internal func daysInMonth(year: Int64, month: Int64): Int64 {
    if (month == 2) {
        if (isLeapYear(year)) {
            29
        } else {
            28
        }
    } else if (month == 4 || month == 6 || month == 9 || month == 11) {
        30
    } else if (month == 1 || month == 3 || month == 5 || month == 7 || month == 8 || month == 10 || month == 12) {
        31
    } else {
        0
    }
}

internal func isValidTomlDate(year: Int64, month: Int64, day: Int64): Bool {
    if (year < 0 || year > 9999 || month < 1 || month > 12) {
        return false
    }
    day >= 1 && day <= daysInMonth(year, month)
}

internal class TomlScanner {
    let chars: TomlCharStream
    let options: TomlParserOptions

    init(text: String, options!: TomlParserOptions = TomlParserOptions()) {
        this.chars = TomlCharStream(text)
        this.options = options
    }

    init(input: InputStream, options!: TomlParserOptions = TomlParserOptions()) {
        this.chars = TomlCharStream(input)
        this.options = options
    }

    func skipWs(): Unit {
        while (true) {
            match (this.chars.peek()) {
                case Some(r) =>
                    if (isHorizontalWs(r.position())) {
                        this.chars.advance()
                    } else {
                        return
                    }
                case None => return
            }
        }
    }

    func readKeyPath(): TomlKeyPath {
        let segments = ArrayList<String>()
        while (true) {
            this.skipWs()
            let startLine = this.chars.line
            let startColumn = this.chars.column
            let segment = this.readKeySegment()
            segments.add(segment)
            if (segments.size > this.options.maxNestingDepth) {
                throw TomlException(
                    "键路径深度超过上限 ${this.options.maxNestingDepth}",
                    startLine,
                    startColumn,
                    kind: TomlErrorKind.LimitExceeded
                )
            }
            this.skipWs()
            var hasDot = false
            match (this.chars.peek()) {
                case Some(r) => if (r.position() == 46) {
                    hasDot = true
                }
                case None => ()
            }
            if (hasDot) {
                this.chars.advance()
            } else {
                return TomlKeyPath(segments.toArray())
            }
        }
        TomlKeyPath([])
    }

    private func readKeySegment(): String {
        let line = this.chars.line
        let column = this.chars.column
        match (this.chars.peek()) {
            case Some(r) =>
                let cp = r.position()
                if (cp == 34) {
                    return this.readSingleLineBasicString()
                }
                if (cp == 39) {
                    return this.readSingleLineLiteralString()
                }
                if (!isBareKeyChar(cp)) {
                    throw TomlException("键名包含非法字符", line, column, kind: TomlErrorKind.Syntax)
                }
                let out = ArrayList<Rune>()
                var scanning = true
                while (scanning) {
                    match (this.chars.peek()) {
                        case Some(c) =>
                            if (isBareKeyChar(c.position())) {
                                this.chars.advance()
                                out.add(c)
                            } else {
                                scanning = false
                            }
                        case None => scanning = false
                    }
                }
                if (out.size == 0) {
                    throw TomlException("键段不能为空", line, column, kind: TomlErrorKind.Syntax)
                }
                String(out.toArray())
            case None =>
                throw TomlException("期望键名，但已到文件末尾", line, column, kind: TomlErrorKind.Syntax)
        }
    }

    func readStringLiteral(): String {
        let line = this.chars.line
        let column = this.chars.column
        match (this.chars.peek()) {
            case Some(r) =>
                let cp = r.position()
                if (cp == 34) {
                    return this.readBasicString()
                }
                if (cp == 39) {
                    return this.readLiteralString()
                }
                throw TomlException("期望字符串", line, column, kind: TomlErrorKind.Syntax)
            case None =>
                throw TomlException("期望字符串，但已到文件末尾", line, column, kind: TomlErrorKind.Syntax)
        }
    }

    func readValue(): TomlValue {
        this.readValueAt(0)
    }

    private func readBasicString(): String {
        let second = this.chars.peek(1)
        let third = this.chars.peek(2)
        var triple = false
        if (let Some(r1) <- second) {
            if (r1.position() == 34) {
                if (let Some(r2) <- third) {
                    if (r2.position() == 34) {
                        triple = true
                    }
                }
            }
        }
        if (triple) {
            this.readMultilineBasicString()
        } else {
            this.readSingleLineBasicString()
        }
    }

    private func readLiteralString(): String {
        let second = this.chars.peek(1)
        let third = this.chars.peek(2)
        var triple = false
        if (let Some(r1) <- second) {
            if (r1.position() == 39) {
                if (let Some(r2) <- third) {
                    if (r2.position() == 39) {
                        triple = true
                    }
                }
            }
        }
        if (triple) {
            this.readMultilineLiteralString()
        } else {
            this.readSingleLineLiteralString()
        }
    }

    private func readSingleLineBasicString(): String {
        let startLine = this.chars.line
        let startColumn = this.chars.column
        this.chars.advance()
        let out = TomlStringCollector(this.options.maxStringBytes)
        while (true) {
            match (this.chars.peek()) {
                case None =>
                    throw TomlException("未闭合的基本字符串", startLine, startColumn, kind: TomlErrorKind.Syntax)
                case Some(r) =>
                    let cp = r.position()
                    if (cp == 34) {
                        this.chars.advance()
                        return out.result()
                    }
                    if (cp == 92) {
                        let escapeLine = this.chars.line
                        let escapeColumn = this.chars.column
                        this.chars.advance()
                        this.readEscapeInto(out, false, escapeLine, escapeColumn)
                    } else if (cp == 10) {
                        throw TomlException(
                            "单行基本字符串不能包含换行",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    } else if (isForbiddenSingleLineControl(cp)) {
                        throw TomlException(
                            "基本字符串包含未转义控制字符",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    } else {
                        let posLine = this.chars.line
                        let posColumn = this.chars.column
                        this.chars.advance()
                        out.appendRune(r, posLine, posColumn)
                    }
            }
        }
        ""
    }

    private func readMultilineBasicString(): String {
        let startLine = this.chars.line
        let startColumn = this.chars.column
        for (_ in 0..3) {
            this.chars.advance()
        }
        this.trimFirstNewline()
        let out = TomlStringCollector(this.options.maxStringBytes)
        while (true) {
            match (this.chars.peek()) {
                case None =>
                    throw TomlException("未闭合的多行基本字符串", startLine, startColumn, kind: TomlErrorKind.Syntax)
                case Some(r) =>
                    let cp = r.position()
                    if (cp == 34) {
                        let quoteLine = this.chars.line
                        let quoteColumn = this.chars.column
                        let count = this.countQuoteRun(34)
                        if (count >= 6) {
                            throw TomlException(
                                "多行基本字符串中连续引号过多",
                                quoteLine,
                                quoteColumn,
                                kind: TomlErrorKind.Syntax
                            )
                        }
                        if (count >= 3) {
                            for (_ in 0..count) {
                                this.chars.advance()
                            }
                            for (_ in 0..(count - 3)) {
                                out.appendCp(34, quoteLine, quoteColumn)
                            }
                            return out.result()
                        }
                        for (_ in 0..count) {
                            this.chars.advance()
                            out.appendCp(34, quoteLine, quoteColumn)
                        }
                    } else if (cp == 92) {
                        let escapeLine = this.chars.line
                        let escapeColumn = this.chars.column
                        this.chars.advance()
                        this.readEscapeInto(out, true, escapeLine, escapeColumn)
                    } else if (cp == 10) {
                        let posLine = this.chars.line
                        let posColumn = this.chars.column
                        this.chars.advance()
                        out.appendRune(r, posLine, posColumn)
                    } else if (isForbiddenMultilineControl(cp)) {
                        throw TomlException(
                            "多行基本字符串包含未转义控制字符",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    } else {
                        let posLine = this.chars.line
                        let posColumn = this.chars.column
                        this.chars.advance()
                        out.appendRune(r, posLine, posColumn)
                    }
            }
        }
        ""
    }

    private func readSingleLineLiteralString(): String {
        let startLine = this.chars.line
        let startColumn = this.chars.column
        this.chars.advance()
        let out = TomlStringCollector(this.options.maxStringBytes)
        while (true) {
            match (this.chars.peek()) {
                case None =>
                    throw TomlException("未闭合的字面字符串", startLine, startColumn, kind: TomlErrorKind.Syntax)
                case Some(r) =>
                    let cp = r.position()
                    if (cp == 39) {
                        this.chars.advance()
                        return out.result()
                    }
                    if (cp == 10) {
                        throw TomlException(
                            "单行字面字符串不能包含换行",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    }
                    if (isForbiddenSingleLineControl(cp)) {
                        throw TomlException(
                            "字面字符串包含未转义控制字符",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    }
                    let posLine = this.chars.line
                    let posColumn = this.chars.column
                    this.chars.advance()
                    out.appendRune(r, posLine, posColumn)
            }
        }
        ""
    }

    private func readMultilineLiteralString(): String {
        let startLine = this.chars.line
        let startColumn = this.chars.column
        for (_ in 0..3) {
            this.chars.advance()
        }
        this.trimFirstNewline()
        let out = TomlStringCollector(this.options.maxStringBytes)
        while (true) {
            match (this.chars.peek()) {
                case None =>
                    throw TomlException("未闭合的多行字面字符串", startLine, startColumn, kind: TomlErrorKind.Syntax)
                case Some(r) =>
                    let cp = r.position()
                    if (cp == 39) {
                        let quoteLine = this.chars.line
                        let quoteColumn = this.chars.column
                        let count = this.countQuoteRun(39)
                        if (count >= 6) {
                            throw TomlException(
                                "多行字面字符串中连续引号过多",
                                quoteLine,
                                quoteColumn,
                                kind: TomlErrorKind.Syntax
                            )
                        }
                        if (count >= 3) {
                            for (_ in 0..count) {
                                this.chars.advance()
                            }
                            for (_ in 0..(count - 3)) {
                                out.appendCp(39, quoteLine, quoteColumn)
                            }
                            return out.result()
                        }
                        for (_ in 0..count) {
                            this.chars.advance()
                            out.appendCp(39, quoteLine, quoteColumn)
                        }
                    } else if (cp == 10) {
                        let posLine = this.chars.line
                        let posColumn = this.chars.column
                        this.chars.advance()
                        out.appendRune(r, posLine, posColumn)
                    } else if (isForbiddenMultilineControl(cp)) {
                        throw TomlException(
                            "多行字面字符串包含未转义控制字符",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    } else {
                        let posLine = this.chars.line
                        let posColumn = this.chars.column
                        this.chars.advance()
                        out.appendRune(r, posLine, posColumn)
                    }
            }
        }
        ""
    }

    private func trimFirstNewline(): Unit {
        match (this.chars.peek()) {
            case Some(r) => if (r.position() == 10) {
                this.chars.advance()
            }
            case None => ()
        }
    }

    private func countQuoteRun(quoteCp: Int64): Int64 {
        var count: Int64 = 0
        var scanning = true
        while (scanning) {
            match (this.chars.peek(count)) {
                case Some(r) =>
                    if (r.position() == quoteCp) {
                        count++
                    } else {
                        scanning = false
                    }
                case None => scanning = false
            }
        }
        count
    }

    private func readEscapeInto(
        out: TomlStringCollector,
        multiline: Bool,
        escapeLine: Int64,
        escapeColumn: Int64
    ): Unit {
        if (multiline) {
            var offset: Int64 = 0
            var scanning = true
            while (scanning) {
                match (this.chars.peek(offset)) {
                    case Some(r) =>
                        if (isHorizontalWs(r.position())) {
                            offset++
                        } else {
                            scanning = false
                        }
                    case None => scanning = false
                }
            }
            var isContinuation = false
            match (this.chars.peek(offset)) {
                case Some(r) => if (r.position() == 10) {
                    isContinuation = true
                }
                case None => ()
            }
            if (isContinuation) {
                var consumed: Int64 = 0
                while (consumed <= offset) {
                    this.chars.advance()
                    consumed++
                }
                var trimming = true
                while (trimming) {
                    match (this.chars.peek()) {
                        case Some(r) =>
                            let cp = r.position()
                            if (isHorizontalWs(cp) || cp == 10) {
                                this.chars.advance()
                            } else {
                                trimming = false
                            }
                        case None => trimming = false
                    }
                }
                return
            }
        }
        match (this.chars.advance()) {
            case None =>
                throw TomlException(
                    "转义序列不完整",
                    escapeLine,
                    escapeColumn,
                    kind: TomlErrorKind.InvalidValue
                )
            case Some(r) =>
                let cp = r.position()
                if (cp == 34) {
                    out.appendCp(34, escapeLine, escapeColumn)
                } else if (cp == 92) {
                    out.appendCp(92, escapeLine, escapeColumn)
                } else if (cp == 98) {
                    out.appendCp(8, escapeLine, escapeColumn)
                } else if (cp == 102) {
                    out.appendCp(12, escapeLine, escapeColumn)
                } else if (cp == 110) {
                    out.appendCp(10, escapeLine, escapeColumn)
                } else if (cp == 114) {
                    out.appendCp(13, escapeLine, escapeColumn)
                } else if (cp == 116) {
                    out.appendCp(9, escapeLine, escapeColumn)
                } else if (cp == 117) {
                    this.readHexEscape(out, 4, escapeLine, escapeColumn)
                } else if (cp == 85) {
                    this.readHexEscape(out, 8, escapeLine, escapeColumn)
                } else {
                    throw TomlException(
                        "非法转义序列",
                        escapeLine,
                        escapeColumn,
                        kind: TomlErrorKind.InvalidValue
                    )
                }
        }
    }

    private func readHexEscape(
        out: TomlStringCollector,
        digits: Int64,
        escapeLine: Int64,
        escapeColumn: Int64
    ): Unit {
        var value: Int64 = 0
        for (_ in 0..digits) {
            match (this.chars.advance()) {
                case Some(r) =>
                    let digit = hexValueOf(r.position())
                    if (digit < 0) {
                        throw TomlException(
                            "Unicode 转义需要十六进制数字",
                            escapeLine,
                            escapeColumn,
                            kind: TomlErrorKind.InvalidValue
                        )
                    }
                    value = value * 16 + digit
                case None =>
                    throw TomlException(
                        "Unicode 转义序列不完整",
                        escapeLine,
                        escapeColumn,
                        kind: TomlErrorKind.InvalidValue
                    )
            }
        }
        if (value > 0x10FFFF || (value >= 0xD800 && value <= 0xDFFF)) {
            throw TomlException(
                "Unicode 转义超出合法标量值范围",
                escapeLine,
                escapeColumn,
                kind: TomlErrorKind.InvalidValue
            )
        }
        out.appendCp(value, escapeLine, escapeColumn)
    }

    private func cpAt(offset: Int64): Int64 {
        match (this.chars.peek(offset)) {
            case Some(r) => r.position()
            case None => -1
        }
    }

    private func digitsAt(offset: Int64, count: Int64): Bool {
        for (i in 0..count) {
            let cp = this.cpAt(offset + i)
            if (cp < 48 || cp > 57) {
                return false
            }
        }
        true
    }

    private func looksLikeDate(): Bool {
        this.digitsAt(0, 4) && this.cpAt(4) == 45 && this.digitsAt(5, 2) && this.cpAt(7) == 45 &&
            this.digitsAt(8, 2)
    }

    private func looksLikeTimeAt(offset: Int64): Bool {
        this.digitsAt(offset, 2) && this.cpAt(offset + 2) == 58 && this.digitsAt(offset + 3, 2) &&
            this.cpAt(offset + 5) == 58 && this.digitsAt(offset + 6, 2)
    }

    private func looksLikeDateOrTime(): Bool {
        this.looksLikeDate() || this.looksLikeTimeAt(0)
    }

    private func invalidValue(message: String, line: Int64, column: Int64): TomlException {
        TomlException(message, line, column, kind: TomlErrorKind.InvalidValue)
    }

    private func readFixedDigits(count: Int64, startLine: Int64, startColumn: Int64): Int64 {
        var value: Int64 = 0
        for (_ in 0..count) {
            match (this.chars.advance()) {
                case Some(r) =>
                    let digit = decimalDigit(r.position())
                    if (digit < 0) {
                        throw this.invalidValue("非法日期时间数字", startLine, startColumn)
                    }
                    value = value * 10 + digit
                case None =>
                    throw this.invalidValue("日期时间表示不完整", startLine, startColumn)
            }
        }
        value
    }

    private func expectChar(expected: Int64, startLine: Int64, startColumn: Int64): Unit {
        match (this.chars.advance()) {
            case Some(r) => if (r.position() != expected) {
                throw this.invalidValue("非法日期时间分隔符", startLine, startColumn)
            }
            case None =>
                throw this.invalidValue("日期时间表示不完整", startLine, startColumn)
        }
    }

    private func readTimeField(startLine: Int64, startColumn: Int64): TomlTime {
        let hour = this.readFixedDigits(2, startLine, startColumn)
        this.expectChar(58, startLine, startColumn)
        let minute = this.readFixedDigits(2, startLine, startColumn)
        this.expectChar(58, startLine, startColumn)
        let second = this.readFixedDigits(2, startLine, startColumn)
        if (hour > 23 || minute > 59 || second > 60) {
            throw this.invalidValue("时间字段超出合法范围", startLine, startColumn)
        }
        var fraction = ""
        if (this.cpAt(0) == 46) {
            this.chars.advance()
            let digits = StringGenerator()
            var count: Int64 = 0
            var scanning = true
            while (scanning) {
                match (this.chars.peek()) {
                    case Some(r) =>
                        if (decimalDigit(r.position()) >= 0) {
                            this.chars.advance()
                            digits.append(r)
                            count++
                        } else {
                            scanning = false
                        }
                    case None => scanning = false
                }
            }
            if (count == 0) {
                throw this.invalidValue("小数秒必须至少有一位数字", startLine, startColumn)
            }
            fraction = digits.toString()
        }
        TomlTime(hour, minute, second, fraction: fraction)
    }

    private func readOffsetField(startLine: Int64, startColumn: Int64): Int64 {
        let sign = if (this.cpAt(0) == 45) {
            -1
        } else {
            1
        }
        this.chars.advance()
        let hour = this.readFixedDigits(2, startLine, startColumn)
        this.expectChar(58, startLine, startColumn)
        let minute = this.readFixedDigits(2, startLine, startColumn)
        if (hour > 23 || minute > 59) {
            throw this.invalidValue("时区偏移超出合法范围", startLine, startColumn)
        }
        sign * (hour * 60 + minute)
    }

    private func ensureValueBoundary(startLine: Int64, startColumn: Int64): Unit {
        match (this.chars.peek()) {
            case Some(r) => if (!isValueBoundary(r.position())) {
                throw this.invalidValue("日期时间值后存在多余字符", startLine, startColumn)
            }
            case None => ()
        }
    }

    private func readDateTimeValue(startLine: Int64, startColumn: Int64): TomlValue {
        if (this.looksLikeTimeAt(0)) {
            let time = this.readTimeField(startLine, startColumn)
            this.ensureValueBoundary(startLine, startColumn)
            return TomlValue.LocalTimeValue(TomlLocalTime(time))
        }
        let year = this.readFixedDigits(4, startLine, startColumn)
        this.expectChar(45, startLine, startColumn)
        let month = this.readFixedDigits(2, startLine, startColumn)
        this.expectChar(45, startLine, startColumn)
        let day = this.readFixedDigits(2, startLine, startColumn)
        if (!isValidTomlDate(year, month, day)) {
            throw this.invalidValue("非法公历日期", startLine, startColumn)
        }
        let date = TomlDate(year, month, day)
        var hasTime = false
        var time = TomlTime(0, 0, 0)
        if (this.cpAt(0) == 84 || this.cpAt(0) == 116) {
            this.chars.advance()
            hasTime = true
            time = this.readTimeField(startLine, startColumn)
        } else if (this.cpAt(0) == 32 && this.looksLikeTimeAt(1)) {
            this.chars.advance()
            hasTime = true
            time = this.readTimeField(startLine, startColumn)
        }
        if (!hasTime) {
            this.ensureValueBoundary(startLine, startColumn)
            return TomlValue.LocalDateValue(TomlLocalDate(date))
        }
        var offset: ?Int64 = None
        let next = this.cpAt(0)
        if (next == 90 || next == 122) {
            this.chars.advance()
            offset = Some(0)
        } else if (next == 43 || next == 45) {
            offset = Some(this.readOffsetField(startLine, startColumn))
        }
        this.ensureValueBoundary(startLine, startColumn)
        match (offset) {
            case Some(offsetMinutes) =>
                TomlValue.OffsetDateTimeValue(TomlOffsetDateTime(date, time, offsetMinutes))
            case None => TomlValue.LocalDateTimeValue(TomlLocalDateTime(date, time))
        }
    }

    private func consumeKeyword(word: String, line: Int64, column: Int64): Unit {
        let bytes = word.toArray()
        for (i in 0..bytes.size) {
            match (this.chars.peek(i)) {
                case Some(r) => if (r.position() != Int64(bytes[i])) {
                    throw TomlException("非法布尔值", line, column, kind: TomlErrorKind.Syntax)
                }
                case None =>
                    throw TomlException("非法布尔值", line, column, kind: TomlErrorKind.Syntax)
            }
        }
        match (this.chars.peek(bytes.size)) {
            case Some(r) => if (!isValueBoundary(r.position())) {
                throw TomlException("非法布尔值", line, column, kind: TomlErrorKind.Syntax)
            }
            case None => ()
        }
        for (_ in 0..bytes.size) {
            this.chars.advance()
        }
    }

    private func readValueToken(): String {
        let token = StringGenerator()
        var scanning = true
        while (scanning) {
            match (this.chars.peek()) {
                case Some(r) =>
                    if (isValueBoundary(r.position())) {
                        scanning = false
                    } else {
                        this.chars.advance()
                        token.append(r)
                    }
                case None => scanning = false
            }
        }
        token.toString()
    }

    private func digitValueForBase(cp: Int64, base: Int64): Int64 {
        let decimal = decimalDigit(cp)
        if (decimal >= 0 && decimal < base) {
            return decimal
        }
        if (base == 16) {
            let hex = hexValueOf(cp)
            if (hex >= 0 && hex < base) {
                return hex
            }
        }
        -1
    }

    private func cleanDigitsForBase(
        bytes: Array<Byte>,
        beginIndex: Int64,
        endIndex: Int64,
        base: Int64,
        allowLeadingZero: Bool,
        line: Int64,
        column: Int64
    ): String {
        if (beginIndex >= endIndex) {
            throw this.invalidValue("数字不能为空", line, column)
        }
        let out = StringGenerator()
        var digits: Int64 = 0
        var firstDigit: Int64 = -1
        var previousUnderscore = false
        var i = beginIndex
        while (i < endIndex) {
            let cp = Int64(bytes[i])
            if (cp == 95) {
                if (digits == 0 || previousUnderscore) {
                    throw this.invalidValue("下划线位置非法", line, column)
                }
                previousUnderscore = true
            } else {
                let digit = this.digitValueForBase(cp, base)
                if (digit < 0) {
                    throw this.invalidValue("非法数字字符", line, column)
                }
                if (digits == 0) {
                    firstDigit = digit
                }
                digits++
                previousUnderscore = false
                out.append(Rune(cp))
            }
            i++
        }
        if (digits == 0 || previousUnderscore) {
            throw this.invalidValue("下划线位置非法", line, column)
        }
        if (!allowLeadingZero && digits > 1 && firstDigit == 0) {
            throw this.invalidValue("数字不允许前导零", line, column)
        }
        out.toString()
    }

    private func parsePrefixedInteger(token: String, base: Int64, line: Int64, column: Int64): Int64 {
        let bytes = token.toArray()
        let cleaned = this.cleanDigitsForBase(bytes, 2, bytes.size, base, true, line, column)
        match (Int64.tryParse(cleaned, radix: base)) {
            case Some(value) => value
            case None => throw this.invalidValue("整数超出 Int64 范围", line, column)
        }
    }

    private func parseDecimalInteger(token: String, line: Int64, column: Int64): Int64 {
        let bytes = token.toArray()
        var pos: Int64 = 0
        var sign = ""
        if (pos < bytes.size) {
            let first = Int64(bytes[pos])
            if (first == 43 || first == 45) {
                if (first == 45) {
                    sign = "-"
                }
                pos++
            }
        }
        let cleaned = this.cleanDigitsForBase(bytes, pos, bytes.size, 10, false, line, column)
        match (Int64.tryParse(sign + cleaned)) {
            case Some(value) => value
            case None => throw this.invalidValue("整数超出 Int64 范围", line, column)
        }
    }

    private func validateFloatToken(token: String, line: Int64, column: Int64): Unit {
        let bytes = token.toArray()
        if (bytes.size == 0) {
            throw this.invalidValue("浮点数不能为空", line, column)
        }
        for (b in bytes) {
            if (Int64(b) > 0x7F) {
                throw this.invalidValue("浮点数包含非 ASCII 字符", line, column)
            }
        }
        var pos: Int64 = 0
        let first = Int64(bytes[pos])
        if (first == 43 || first == 45) {
            pos++
        }
        let intStart = pos
        while (pos < bytes.size) {
            let c = Int64(bytes[pos])
            if (c == 46 || c == 101 || c == 69) {
                break
            }
            pos++
        }
        this.cleanDigitsForBase(bytes, intStart, pos, 10, false, line, column)
        var hasPart = false
        if (pos < bytes.size && Int64(bytes[pos]) == 46) {
            hasPart = true
            pos++
            let fracStart = pos
            while (pos < bytes.size) {
                let c = Int64(bytes[pos])
                if (c == 101 || c == 69) {
                    break
                }
                pos++
            }
            this.cleanDigitsForBase(bytes, fracStart, pos, 10, true, line, column)
        }
        if (pos < bytes.size && (Int64(bytes[pos]) == 101 || Int64(bytes[pos]) == 69)) {
            hasPart = true
            pos++
            if (pos < bytes.size && (Int64(bytes[pos]) == 43 || Int64(bytes[pos]) == 45)) {
                pos++
            }
            let expStart = pos
            pos = bytes.size
            this.cleanDigitsForBase(bytes, expStart, pos, 10, true, line, column)
        }
        if (!hasPart || pos != bytes.size) {
            throw this.invalidValue("非法浮点数格式", line, column)
        }
    }

    private func parseFloatToken(token: String, line: Int64, column: Int64): Float64 {
        this.validateFloatToken(token, line, column)
        let bytes = token.toArray()
        let out = StringGenerator()
        var i: Int64 = 0
        while (i < bytes.size) {
            let c = Int64(bytes[i])
            if (c == 95) {
                i++
                continue
            }
            if (c == 43 && (i == 0 || Int64(bytes[i - 1]) == 101 || Int64(bytes[i - 1]) == 69)) {
                i++
                continue
            }
            out.append(Rune(c))
            i++
        }
        let cleaned = out.toString()
        match (Float64.tryParse(cleaned)) {
            case Some(value) =>
                if (value.isInf() || value.isNaN()) {
                    throw this.invalidValue("浮点数溢出 IEEE 754 binary64 范围", line, column)
                }
                value
            case None => throw this.invalidValue("无法解析浮点数", line, column)
        }
    }

    private func readNumberValue(startLine: Int64, startColumn: Int64): TomlValue {
        let token = this.readValueToken()
        if (token.size == 0) {
            throw TomlException("期望值", startLine, startColumn, kind: TomlErrorKind.Syntax)
        }
        if (token == "inf" || token == "+inf") {
            return TomlValue.FloatValue(Float64.Inf)
        }
        if (token == "-inf") {
            return TomlValue.FloatValue(-Float64.Inf)
        }
        if (token == "nan" || token == "+nan" || token == "-nan") {
            return TomlValue.FloatValue(Float64.NaN)
        }
        if (startsWithAscii(token, "0x")) {
            return TomlValue.IntegerValue(this.parsePrefixedInteger(token, 16, startLine, startColumn))
        }
        if (startsWithAscii(token, "0o")) {
            return TomlValue.IntegerValue(this.parsePrefixedInteger(token, 8, startLine, startColumn))
        }
        if (startsWithAscii(token, "0b")) {
            return TomlValue.IntegerValue(this.parsePrefixedInteger(token, 2, startLine, startColumn))
        }
        if (containsFloatMarker(token)) {
            return TomlValue.FloatValue(this.parseFloatToken(token, startLine, startColumn))
        }
        TomlValue.IntegerValue(this.parseDecimalInteger(token, startLine, startColumn))
    }

    private func readValueAt(depth: Int64): TomlValue {
        let startLine = this.chars.line
        let startColumn = this.chars.column
        match (this.chars.peek()) {
            case None =>
                throw TomlException("期望值，但已到文件末尾", startLine, startColumn, kind: TomlErrorKind.Syntax)
            case Some(r) =>
                let cp = r.position()
                if (cp == 34 || cp == 39) {
                    return TomlValue.StringValue(this.readStringLiteral())
                }
                if (cp == 91) {
                    return TomlValue.ArrayValue(this.readArrayAt(depth))
                }
                if (cp == 123) {
                    return TomlValue.TableValue(this.readInlineTableAt(depth))
                }
                if (cp == 116) {
                    this.consumeKeyword("true", startLine, startColumn)
                    return TomlValue.BooleanValue(true)
                }
                if (cp == 102) {
                    this.consumeKeyword("false", startLine, startColumn)
                    return TomlValue.BooleanValue(false)
                }
                if (this.looksLikeDateOrTime()) {
                    return this.readDateTimeValue(startLine, startColumn)
                }
                if (isValueTokenStart(cp)) {
                    return this.readNumberValue(startLine, startColumn)
                }
                throw TomlException("非法值起始字符", startLine, startColumn, kind: TomlErrorKind.Syntax)
        }
    }

    func skipComment(): Unit {
        if (this.cpAt(0) != 35) {
            return
        }
        this.chars.advance()
        var scanning = true
        while (scanning) {
            match (this.chars.peek()) {
                case Some(r) =>
                    let cp = r.position()
                    if (cp == 10) {
                        scanning = false
                    } else if (isForbiddenSingleLineControl(cp)) {
                        throw TomlException(
                            "注释包含非法控制字符",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    } else {
                        this.chars.advance()
                    }
                case None => scanning = false
            }
        }
    }

    private func skipArrayTrivia(): Unit {
        var scanning = true
        while (scanning) {
            match (this.chars.peek()) {
                case Some(r) =>
                    let cp = r.position()
                    if (isHorizontalWs(cp) || cp == 10) {
                        this.chars.advance()
                    } else if (cp == 35) {
                        this.skipComment()
                    } else {
                        scanning = false
                    }
                case None => scanning = false
            }
        }
    }

    private func readArrayAt(depth: Int64): TomlArray {
        let startLine = this.chars.line
        let startColumn = this.chars.column
        let nextDepth = depth + 1
        if (nextDepth > this.options.maxNestingDepth) {
            throw TomlException(
                "数组嵌套深度超过上限 ${this.options.maxNestingDepth}",
                startLine,
                startColumn,
                kind: TomlErrorKind.LimitExceeded
            )
        }
        this.chars.advance()
        let array = TomlArray()
        this.skipArrayTrivia()
        var empty = false
        match (this.chars.peek()) {
            case Some(r) => if (r.position() == 93) {
                this.chars.advance()
                empty = true
            }
            case None =>
                throw TomlException("未闭合的数组", startLine, startColumn, kind: TomlErrorKind.Syntax)
        }
        if (empty) {
            return array
        }
        while (true) {
            let value = this.readValueAt(nextDepth)
            array.add(value)
            this.skipArrayTrivia()
            match (this.chars.peek()) {
                case None =>
                    throw TomlException("未闭合的数组", startLine, startColumn, kind: TomlErrorKind.Syntax)
                case Some(r) =>
                    let cp = r.position()
                    if (cp == 44) {
                        this.chars.advance()
                        this.skipArrayTrivia()
                        var closed = false
                        match (this.chars.peek()) {
                            case Some(nextR) => if (nextR.position() == 93) {
                                this.chars.advance()
                                closed = true
                            }
                            case None =>
                                throw TomlException("未闭合的数组", startLine, startColumn, kind: TomlErrorKind.Syntax)
                        }
                        if (closed) {
                            return array
                        }
                    } else if (cp == 93) {
                        this.chars.advance()
                        return array
                    } else {
                        throw TomlException(
                            "数组元素之间缺少逗号",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    }
            }
        }
        array
    }

    private func appendPathKey(prefix: String, segment: String): String {
        "${prefix}${segment.size}:${segment}|"
    }

    private func insertInlineEntry(
        root: TomlTable,
        key: TomlKeyPath,
        value: TomlValue,
        sealedPaths: ArrayList<String>,
        line: Int64,
        column: Int64
    ): Unit {
        var table = root
        var prefix = ""
        for (i in 0..(key.segments.size - 1)) {
            let segment = key.segments[i]
            prefix = this.appendPathKey(prefix, segment)
            if (sealedPaths.contains(prefix)) {
                throw TomlException(
                    "内联表「${segment}」不能通过点分键扩展",
                    line,
                    column,
                    kind: TomlErrorKind.TableConflict
                )
            }
            match (table.get(segment)) {
                case Some(TomlValue.TableValue(child)) => table = child
                case Some(_) =>
                    throw TomlException(
                        "点分键不能穿过非表值「${segment}」",
                        line,
                        column,
                        kind: TomlErrorKind.TableConflict
                    )
                case None =>
                    let child = TomlTable(kind: TomlTableKind.Inline)
                    table.set(segment, TomlValue.TableValue(child))
                    table = child
            }
        }
        let last = key.segments[key.segments.size - 1]
        if (table.contains(last)) {
            throw TomlException("内联表键「${last}」重复定义", line, column, kind: TomlErrorKind.DuplicateKey)
        }
        table.set(last, value)
        let fullPath = this.appendPathKey(prefix, last)
        match (value) {
            case TomlValue.TableValue(inner) => if (inner.kind == TomlTableKind.Inline) {
                sealedPaths.add(fullPath)
            }
            case _ => ()
        }
    }

    private func readInlineTableAt(depth: Int64): TomlTable {
        let startLine = this.chars.line
        let startColumn = this.chars.column
        let nextDepth = depth + 1
        if (nextDepth > this.options.maxNestingDepth) {
            throw TomlException(
                "内联表嵌套深度超过上限 ${this.options.maxNestingDepth}",
                startLine,
                startColumn,
                kind: TomlErrorKind.LimitExceeded
            )
        }
        this.chars.advance()
        let table = TomlTable(kind: TomlTableKind.Inline)
        let sealedPaths = ArrayList<String>()
        this.skipWs()
        var empty = false
        match (this.chars.peek()) {
            case Some(r) => if (r.position() == 125) {
                this.chars.advance()
                empty = true
            }
            case None =>
                throw TomlException("未闭合的内联表", startLine, startColumn, kind: TomlErrorKind.Syntax)
        }
        if (empty) {
            return table
        }
        while (true) {
            let keyLine = this.chars.line
            let keyColumn = this.chars.column
            let key = this.readKeyPath()
            this.skipWs()
            let equalsCp = this.cpAt(0)
            if (equalsCp != 61) {
                throw TomlException("内联表键值缺少 =", keyLine, keyColumn, kind: TomlErrorKind.Syntax)
            }
            this.chars.advance()
            this.skipWs()
            let value = this.readValueAt(nextDepth)
            this.insertInlineEntry(table, key, value, sealedPaths, keyLine, keyColumn)
            this.skipWs()
            match (this.chars.peek()) {
                case None =>
                    throw TomlException("未闭合的内联表", startLine, startColumn, kind: TomlErrorKind.Syntax)
                case Some(r) =>
                    let cp = r.position()
                    if (cp == 44) {
                        this.chars.advance()
                        this.skipWs()
                        match (this.chars.peek()) {
                            case Some(nextR) => if (nextR.position() == 125) {
                                throw TomlException(
                                    "内联表不允许尾随逗号",
                                    this.chars.line,
                                    this.chars.column,
                                    kind: TomlErrorKind.Syntax
                                )
                            }
                            case None =>
                                throw TomlException("未闭合的内联表", startLine, startColumn, kind: TomlErrorKind.Syntax)
                        }
                    } else if (cp == 125) {
                        this.chars.advance()
                        return table
                    } else if (cp == 10 || cp == 35) {
                        throw TomlException(
                            "内联表结构内不允许换行或注释",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    } else {
                        throw TomlException(
                            "内联表键值对之间缺少逗号",
                            this.chars.line,
                            this.chars.column,
                            kind: TomlErrorKind.Syntax
                        )
                    }
            }
        }
        table
    }
}
