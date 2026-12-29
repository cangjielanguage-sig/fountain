/*
Copyright (c) 2025 WuJingrun（吴京润）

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
package fountain::f_log.base

import std.collection.ArrayList
import std.env
import std.time.DateTime
import stdx.log.{LogLevel, LogWriter}
import fountain::f_base.*
import fountain::f_log.output.LineBuffer
import fountain::f_version.*

public class LogPattern <: LogPart & Hashable & Equatable<LogPattern> {
    private static let appLogPart = AppLogPart()
    private static let appVersionLogPart = AppVersionLogPart()
    private static let levelLogPart = LevelLogPart()
    private static let nameLogPart = NameLogPart()
    private static let messageLogPart = MessageLogPart()
    private static let threadIdLogPart = ThreadIdLogPart()
    private static let threadNameLogPart = ThreadNameLogPart()
    private static let processIdLogPart = ProcessIdLogPart()
    private static let fountainVersionLogPart = FountainVersionLogPart()
    public static let default = LogPattern("[%level-%name] %d{yyyy/MM/dd,HH:mm:ss.SSS}|%m") //pattern共44个字符
    private static let newlineBytes = OS.current.nextLine.toArray()
    private let patterns: ArrayList<LogPart>
    private let fastParts: ArrayList<FastPart>
    private let pattern: String
    public init(pattern: String) {
        this.pattern = pattern
        patterns = compile(pattern)
        fastParts = compileFast(pattern)
    }
    public operator func ==(that: LogPattern): Bool {
        this.pattern == that.pattern
    }
    public func hashCode(): Int64 {
        pattern.hashCode()
    }

    private static func compile(pattern: String): ArrayList<LogPart> {
        let patterns = ArrayList<LogPart>()
        let origin = ArrayList<Byte>()
        func appendOrigin() {
            if (origin.size > 0) {
                patterns.add(OriginLogPart(String.unsafeUtf8(origin.toArray())))
                origin.clear()
            }
        }
        var i = 0
        let size = pattern.size
        while (i < size) {
            let c = pattern[i]
            if (c == b'%') {
                if (i + 5 < size && pattern[i + 1..=i + 5] == "level") {
                    appendOrigin()
                    patterns.add(levelLogPart)
                    i += 6
                } else if (i + 3 < size && pattern[i + 1..=i + 3] == "app") {
                    appendOrigin()
                    patterns.add(appLogPart)
                    i += 4
                } else if (i + 6 < size && pattern[i + 1..=i + 6] == "appver") {
                    appendOrigin()
                    patterns.add(appVersionLogPart)
                    i += 7
                } else if (i + 4 < size && pattern[i + 1..=i + 4] == "name") {
                    appendOrigin()
                    patterns.add(nameLogPart)
                    i += 5
                } else if (i + 4 < size && pattern[i + 1..=i + 4] == "fver") {
                    appendOrigin()
                    patterns.add(fountainVersionLogPart)
                    i += 5
                } else if (i + 5 < size && pattern[i + 1..=i + 5] == "tname") {
                    appendOrigin()
                    patterns.add(threadNameLogPart)
                    i += 6
                } else if (i + 3 < size && pattern[i + 1 ..= i + 3] == 'tid') {
                    appendOrigin()
                    patterns.add(threadIdLogPart)
                    i += 4
                } else if (i + 3 < size && pattern[i + 1 ..= i + 3] == 'pid') {
                    appendOrigin()
                    patterns.add(processIdLogPart)
                    i += 4
                } else if (i + 3 < size && pattern[i + 1] == b'd') {
                    if (pattern[i + 2] == b'{') {
                        let ds = i + 3
                        var di = ds
                        while (di < size && pattern[di] != b'}') {
                            di++
                        }
                        if (di < size) {
                            appendOrigin()
                            patterns.add(TimeLogPart(pattern[ds..di]))
                            i = di + 1
                        } else {
                            origin.add(c)
                            i++
                        }
                    } else {
                        appendOrigin()
                        patterns.add(TimeLogPart())
                        i += 2
                    }
                } else if (i + 1 < size && pattern[i + 1] == b'm') {
                    appendOrigin()
                    patterns.add(messageLogPart)
                    i += 2
                } else {
                    origin.add(c)
                    i++
                }
            } else {
                origin.add(c)
                i++
            }
        }
        appendOrigin()
        patterns
    }

    public func generate(name: String, level: LogLevel, message: ToString, current: DateTime, tid: Int64, writer: LogWriter): Unit {
        for (p in patterns) {
            p.generate(name, level, message, current, tid, writer)
        }
        writer.writeString(OS.current.nextLine)
    }

    private static func compileFast(pattern: String): ArrayList<FastPart> {
        let parts = ArrayList<FastPart>()
        let origin = ArrayList<Byte>()
        func appendOrigin() {
            if (origin.size > 0) {
                parts.add(FastPart(0, origin.toArray(), None<TimeLogPart>))
                origin.clear()
            }
        }
        var i = 0
        let size = pattern.size
        while (i < size) {
            let c = pattern[i]
            if (c == b'%') {
                if (i + 5 < size && pattern[i + 1..=i + 5] == "level") {
                    appendOrigin()
                    parts.add(FastPart(1, [], None<TimeLogPart>))
                    i += 6
                } else if (i + 3 < size && pattern[i + 1..=i + 3] == "app") {
                    appendOrigin()
                    parts.add(FastPart(7, AppVersion.name.toArray(), None<TimeLogPart>))
                    i += 4
                } else if (i + 6 < size && pattern[i + 1..=i + 6] == "appver") {
                    appendOrigin()
                    parts.add(FastPart(8, AppVersion.version.toArray(), None<TimeLogPart>))
                    i += 7
                } else if (i + 4 < size && pattern[i + 1..=i + 4] == "name") {
                    appendOrigin()
                    parts.add(FastPart(2, [], None<TimeLogPart>))
                    i += 5
                } else if (i + 4 < size && pattern[i + 1..=i + 4] == "fver") {
                    appendOrigin()
                    parts.add(FastPart(9, FountainVersion.toArray(), None<TimeLogPart>))
                    i += 5
                } else if (i + 5 < size && pattern[i + 1..=i + 5] == "tname") {
                    appendOrigin()
                    parts.add(FastPart(10, [], None<TimeLogPart>))
                    i += 6
                } else if (i + 3 < size && pattern[i + 1 ..= i + 3] == 'tid') {
                    appendOrigin()
                    parts.add(FastPart(4, [], None<TimeLogPart>))
                    i += 4
                } else if (i + 3 < size && pattern[i + 1 ..= i + 3] == 'pid') {
                    appendOrigin()
                    parts.add(FastPart(11, env.getProcessId().toString().toArray(), None<TimeLogPart>))
                    i += 4
                } else if (i + 3 < size && pattern[i + 1] == b'd') {
                    if (pattern[i + 2] == b'{') {
                        let ds = i + 3
                        var di = ds
                        while (di < size && pattern[di] != b'}') {
                            di++
                        }
                        if (di < size) {
                            appendOrigin()
                            parts.add(FastPart(5, [], Some(TimeLogPart(pattern[ds..di]))))
                            i = di + 1
                        } else {
                            origin.add(c)
                            i++
                        }
                    } else {
                        appendOrigin()
                        parts.add(FastPart(5, [], Some(TimeLogPart())))
                        i += 2
                    }
                } else if (i + 1 < size && pattern[i + 1] == b'm') {
                    appendOrigin()
                    parts.add(FastPart(3, [], None<TimeLogPart>))
                    i += 2
                } else {
                    origin.add(c)
                    i++
                }
            } else {
                origin.add(c)
                i++
            }
        }
        appendOrigin()
        parts
    }

    public func generateFast(name: String, level: LogLevel, message: String, current: DateTime, tid: Int64, buf: LineBuffer): Unit {
        for (p in fastParts) {
            let k = p.kind
            if (k == 0) {
                buf.append(p.bytes)
            } else if (k == 1) {
                buf.append(level.text.unsafeBytes())
            } else if (k == 2) {
                buf.append(name.unsafeBytes())
            } else if (k == 3) {
                buf.append(message.unsafeBytes())
            } else if (k == 4) {
                buf.appendInt(tid)
            } else if (k == 5) {
                if (let Some(t) <- p.time) {
                    t.appendFast(buf, current)
                }
            } else if (k == 7 || k == 8 || k == 9 || k == 11) {
                buf.append(p.bytes)
            } else if (k == 10) {
                buf.append(Thread.currentThread.name.unsafeBytes())
            }
        }
        buf.append(LogPattern.newlineBytes)
    }

}

private class FastPart {
    FastPart(let kind: Int64, let bytes: Array<Byte>, let time: ?TimeLogPart) {}
}

public interface LogPart {
    func generate(name: String, level: LogLevel, message: ToString, current: DateTime, tid: Int64, writer: LogWriter): Unit
}

class OriginLogPart <: LogPart {
    OriginLogPart(private let txt: String) {}
    public func generate(_: String, _: LogLevel, _: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeString(txt)
    }
}

class LevelLogPart <: LogPart {
    init() {}
    public func generate(_: String, level: LogLevel, _: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeString(level.text)
    }
}

class NameLogPart <: LogPart {
    init() {}
    public func generate(name: String, _: LogLevel, _: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeString(name)
    }
}

class AppLogPart <: LogPart {
    init() {}
    private let app = AppVersion.name
    public func generate(_: String, _: LogLevel, _: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeString(app)
    }
}
class AppVersionLogPart <: LogPart { 
    init(){}
    private let version = AppVersion.version
    public func generate(_: String, _: LogLevel, _: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeString(version)
    }
}

class TimeLogPart <: LogPart {
    private let format: String
    private let fast: ?FastTimeFormat
    TimeLogPart(format: String) {
        this.format = format
        this.fast = TimeLogPart.compileFormat(format)
    }
    init() {
        this("yyyy-MM-dd,HH:mm:ss.SSS")
    }
    public func generate(_: String, _: LogLevel, _: ToString, datetime: DateTime, _: Int64, writer: LogWriter): Unit {
        if (let Some(f) <- fast) {
            if (datetime.year >= 0 && datetime.year <= 9999) {
                writer.writeString(f.format(datetime))
                return
            }
        }
        writer.writeString(datetime.format(format))
    }
    func appendFast(buf: LineBuffer, datetime: DateTime): Unit {
        if (let Some(f) <- fast) {
            if (f.appendTo(buf, datetime)) {
                return
            }
        }
        buf.append(datetime.format(format).unsafeBytes())
    }
    private static func compileFormat(fmt: String): ?FastTimeFormat {
        let bytes = fmt.unsafeBytes()
        if (bytes.size == 0) {
            return None<FastTimeFormat>
        }
        let kinds = ArrayList<Int64>()
        let texts = ArrayList<String>()
        let textBytes = ArrayList<Array<Byte>>()
        let literal = ArrayList<Byte>()
        var totalLen = 0
        var needDate = false
        var needTime = false
        var needNs = false
        func flushLiteral(): Unit {
            if (literal.size > 0) {
                let b = literal.toArray()
                kinds.add(0)
                texts.add(String.unsafeUtf8(b))
                textBytes.add(b)
                totalLen += b.size
                literal.clear()
            }
        }
        var i = 0
        while (i < bytes.size) {
            let c = bytes[i]
            if (c == b'y' || c == b'M' || c == b'd' || c == b'H' || c == b'm' || c == b's' || c == b'S') {
                var j = i + 1
                while (j < bytes.size && bytes[j] == c) {
                    j++
                }
                let count = j - i
                let kind: Int64 = if (c == b'y') {
                    if (count == 4) { 1 } else if (count == 2) { 2 } else { -1 }
                } else if (c == b'M') {
                    if (count == 2) { 3 } else { -1 }
                } else if (c == b'd') {
                    if (count == 2) { 4 } else { -1 }
                } else if (c == b'H') {
                    if (count == 2) { 5 } else { -1 }
                } else if (c == b'm') {
                    if (count == 2) { 6 } else { -1 }
                } else if (c == b's') {
                    if (count == 2) { 7 } else { -1 }
                } else {
                    if (count == 1) { 8 } else if (count == 2) { 9 } else if (count == 3) { 10 } else { -1 }
                }
                if (kind < 0) {
                    return None<FastTimeFormat>
                }
                flushLiteral()
                kinds.add(kind)
                texts.add("")
                textBytes.add([])
                if (kind == 1) {
                    totalLen += 4
                    needDate = true
                } else if (kind <= 4) {
                    totalLen += 2
                    needDate = true
                } else if (kind <= 7) {
                    totalLen += 2
                    needTime = true
                } else if (kind == 8) {
                    totalLen += 3
                    needNs = true
                } else if (kind == 9) {
                    totalLen += 6
                    needNs = true
                } else {
                    totalLen += 9
                    needNs = true
                }
                i = j
            } else if ((c >= b'a' && c <= b'z') || (c >= b'A' && c <= b'Z')) {
                return None<FastTimeFormat>
            } else {
                literal.add(c)
                i++
            }
        }
        flushLiteral()
        Some(FastTimeFormat(kinds.toArray(), texts.toArray(), textBytes.toArray(), totalLen, needDate, needTime, needNs))
    }
}

class FastTimeFormat {
    private static let DIGITS: Array<String> = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
    FastTimeFormat(
        private let kinds: Array<Int64>,
        private let texts: Array<String>,
        private let textBytes: Array<Array<Byte>>,
        private let totalLen: Int64,
        private let needDate: Bool,
        private let needTime: Bool,
        private let needNs: Bool
    ) {}
    func format(dt: DateTime): String {
        let sb = StringBuilder()
        let year = dt.year
        let month = dt.month.toInteger()
        let day = dt.dayOfMonth
        let hour = dt.hour
        let minute = dt.minute
        let second = dt.second
        let ns = dt.nanosecond
        for (i in 0..kinds.size) {
            let k = kinds[i]
            if (k == 0) {
                sb.append(texts[i])
            } else if (k == 1) {
                sb.append(FastTimeFormat.DIGITS[year / 1000])
                sb.append(FastTimeFormat.DIGITS[(year / 100) % 10])
                sb.append(FastTimeFormat.DIGITS[(year / 10) % 10])
                sb.append(FastTimeFormat.DIGITS[year % 10])
            } else if (k == 2) {
                FastTimeFormat.append2(sb, year % 100)
            } else if (k == 3) {
                FastTimeFormat.append2(sb, month)
            } else if (k == 4) {
                FastTimeFormat.append2(sb, day)
            } else if (k == 5) {
                FastTimeFormat.append2(sb, hour)
            } else if (k == 6) {
                FastTimeFormat.append2(sb, minute)
            } else if (k == 7) {
                FastTimeFormat.append2(sb, second)
            } else if (k == 8) {
                FastTimeFormat.append3(sb, ns / 1_000_000)
            } else if (k == 9) {
                FastTimeFormat.append3(sb, ns / 1_000_000)
                FastTimeFormat.append3(sb, (ns / 1_000) % 1_000)
            } else {
                FastTimeFormat.append3(sb, ns / 1_000_000)
                FastTimeFormat.append3(sb, (ns / 1_000) % 1_000)
                FastTimeFormat.append3(sb, ns % 1_000)
            }
        }
        sb.toString()
    }
    func appendTo(buf: LineBuffer, dt: DateTime): Bool {
        var year: Int64 = 0
        var month: Int64 = 0
        var day: Int64 = 0
        var hour: Int64 = 0
        var minute: Int64 = 0
        var second: Int64 = 0
        var ns: Int64 = 0
        if (needDate) {
            let (y, m, d) = dt.date
            year = y
            month = m.toInteger()
            day = d
        } else {
            year = dt.year
        }
        if (year < 0 || year > 9999) {
            return false
        }
        if (needTime) {
            let (h, mi, s) = dt.time
            hour = h
            minute = mi
            second = s
        }
        if (needNs) {
            ns = dt.nanosecond
        }
        buf.ensure(totalLen)
        let data = buf.data
        var pos = buf.len
        for (i in 0..kinds.size) {
            let k = kinds[i]
            if (k == 0) {
                let b = textBytes[i]
                b.copyTo(data, 0, pos, b.size)
                pos += b.size
            } else if (k == 1) {
                data[pos] = Byte(48 + (year / 1000) % 10)
                data[pos + 1] = Byte(48 + (year / 100) % 10)
                data[pos + 2] = Byte(48 + (year / 10) % 10)
                data[pos + 3] = Byte(48 + year % 10)
                pos += 4
            } else if (k == 2) {
                data[pos] = Byte(48 + (year / 10) % 10)
                data[pos + 1] = Byte(48 + year % 10)
                pos += 2
            } else if (k == 3) {
                data[pos] = Byte(48 + (month / 10) % 10)
                data[pos + 1] = Byte(48 + month % 10)
                pos += 2
            } else if (k == 4) {
                data[pos] = Byte(48 + (day / 10) % 10)
                data[pos + 1] = Byte(48 + day % 10)
                pos += 2
            } else if (k == 5) {
                data[pos] = Byte(48 + (hour / 10) % 10)
                data[pos + 1] = Byte(48 + hour % 10)
                pos += 2
            } else if (k == 6) {
                data[pos] = Byte(48 + (minute / 10) % 10)
                data[pos + 1] = Byte(48 + minute % 10)
                pos += 2
            } else if (k == 7) {
                data[pos] = Byte(48 + (second / 10) % 10)
                data[pos + 1] = Byte(48 + second % 10)
                pos += 2
            } else if (k == 8) {
                let ms = ns / 1_000_000
                data[pos] = Byte(48 + (ms / 100) % 10)
                data[pos + 1] = Byte(48 + (ms / 10) % 10)
                data[pos + 2] = Byte(48 + ms % 10)
                pos += 3
            } else if (k == 9) {
                let us = ns / 1_000
                data[pos] = Byte(48 + (us / 100_000) % 10)
                data[pos + 1] = Byte(48 + (us / 10_000) % 10)
                data[pos + 2] = Byte(48 + (us / 1_000) % 10)
                data[pos + 3] = Byte(48 + (us / 100) % 10)
                data[pos + 4] = Byte(48 + (us / 10) % 10)
                data[pos + 5] = Byte(48 + us % 10)
                pos += 6
            } else {
                data[pos] = Byte(48 + (ns / 100_000_000) % 10)
                data[pos + 1] = Byte(48 + (ns / 10_000_000) % 10)
                data[pos + 2] = Byte(48 + (ns / 1_000_000) % 10)
                data[pos + 3] = Byte(48 + (ns / 100_000) % 10)
                data[pos + 4] = Byte(48 + (ns / 10_000) % 10)
                data[pos + 5] = Byte(48 + (ns / 1_000) % 10)
                data[pos + 6] = Byte(48 + (ns / 100) % 10)
                data[pos + 7] = Byte(48 + (ns / 10) % 10)
                data[pos + 8] = Byte(48 + ns % 10)
                pos += 9
            }
        }
        buf.len = pos
        true
    }
    private static func append2(sb: StringBuilder, v: Int64): Unit {
        sb.append(DIGITS[v / 10])
        sb.append(DIGITS[v % 10])
    }
    private static func append3(sb: StringBuilder, v: Int64): Unit {
        sb.append(DIGITS[v / 100])
        sb.append(DIGITS[(v / 10) % 10])
        sb.append(DIGITS[v % 10])
    }
}

class MessageLogPart <: LogPart {
    init() {}
    public func generate(_: String, _: LogLevel, message: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeString(message.toString())
    }
}
class ThreadIdLogPart <: LogPart {
    init(){}
    public func generate(_: String, _: LogLevel, _: ToString, _: DateTime, tid: Int64, writer: LogWriter): Unit {
        writer.writeInt(tid)
    }
}
class ThreadNameLogPart <: LogPart { 
    init(){}
    public func generate(_: String, _: LogLevel, _: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeString(Thread.currentThread.name)
    }
}
class ProcessIdLogPart <: LogPart {
    init(){}
    private let pid = env.getProcessId()
    public func generate(_: String, _: LogLevel, _: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeInt(pid)
    }
}
class FountainVersionLogPart <: LogPart { 
    init(){}
    public func generate(_: String, _: LogLevel, _: ToString, _: DateTime, _: Int64, writer: LogWriter): Unit {
        writer.writeString(FountainVersion)
    }
}