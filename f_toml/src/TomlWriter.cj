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

import std.io.OutputStream
import std.collection.ArrayList
import fountain::f_base.StringGenerator

internal class TomlStringOutputStream <: OutputStream {
    private let sink = ArrayList<Byte>()

    public func write(buffer: Array<Byte>): Unit {
        this.sink.add(all: buffer)
    }

    public func flush(): Unit {}

    func text(): String {
        String.fromUtf8(this.sink.toArray())
    }
}

internal func tomlTableText(table: TomlTable, options!: TomlWriterOptions = TomlWriterOptions()): String {
    let output = TomlStringOutputStream()
    let writer = TomlWriter(output, options: options)
    writer.write(table)
    writer.close()
    output.text()
}

internal func tomlDocumentText(doc: TomlDocument, options!: TomlWriterOptions = TomlWriterOptions()): String {
    let output = TomlStringOutputStream()
    let writer = TomlWriter(output, options: options)
    writer.write(doc)
    writer.close()
    output.text()
}

internal class TomlWriterFrame {
    let path: TomlKeyPath
    var sealed: Bool = false

    init(path: TomlKeyPath) {
        this.path = path
    }
}

public class TomlWriter {
    private static let FLUSH_THRESHOLD: Int64 = 16 * 1024

    private let output: OutputStream
    private let options: TomlWriterOptions
    private let buffer = StringGenerator()
    private var closed = false
    private var treeUsed = false
    private var treeWritten = false
    private var incrementalUsed = false
    private var wroteAny = false
    private var trailingAdded = false
    private let resolver = TomlTableResolver()
    private let frames = ArrayList<TomlWriterFrame>()

    public init(output: OutputStream, options!: TomlWriterOptions = TomlWriterOptions()) {
        if (options.newline != "\n" && options.newline != "\r\n") {
            throw TomlException("TomlWriterOptions.newline 只能是 \\n 或 \\r\\n", 0, 0, kind: TomlErrorKind.WriterState)
        }
        this.output = output
        this.options = options
        this.frames.add(TomlWriterFrame(TomlKeyPath([])))
    }

    private func writerError(message: String): TomlException {
        TomlException(message, 0, 0, kind: TomlErrorKind.WriterState)
    }

    private func ensureOpen(): Unit {
        if (this.closed) {
            throw this.writerError("TomlWriter 已关闭")
        }
    }

    private func ensureTreeMode(): Unit {
        if (this.incrementalUsed) {
            throw this.writerError("已使用增量接口，不能再整树写出")
        }
    }

    private func ensureIncrementalMode(): Unit {
        if (this.treeUsed) {
            throw this.writerError("已使用整树写出，不能再使用增量接口")
        }
        this.incrementalUsed = true
    }

    private func eqText(): String {
        if (this.options.spacesAroundEquals) {
            " = "
        } else {
            "="
        }
    }

    private func appendText(text: String): Unit {
        this.buffer.append<String>(text)
        if (this.buffer.size >= TomlWriter.FLUSH_THRESHOLD) {
            this.flushBuffer()
        }
    }

    private func flushBuffer(): Unit {
        if (this.buffer.size > 0) {
            let bytes = this.buffer.unsafeBytes()
            this.output.write(bytes)
            this.buffer.reset()
        }
    }

    private func appendLine(text: String): Unit {
        if (this.wroteAny) {
            this.appendText(this.options.newline)
        }
        this.appendText(text)
        this.wroteAny = true
    }

    private func finishTrailing(): Unit {
        if (this.options.trailingNewline && this.wroteAny && !this.trailingAdded) {
            this.appendText(this.options.newline)
            this.trailingAdded = true
        }
    }

    // ---------------------------------------------------------------- 校验

    private func isRefInStack(stack: ArrayList<TomlTable>, table: TomlTable): Bool {
        for (item in stack) {
            if (refEq(item, table)) {
                return true
            }
        }
        false
    }

    private func invalidValue(message: String): TomlException {
        TomlException(message, 0, 0, kind: TomlErrorKind.InvalidValue)
    }

    private func validateDate(date: TomlDate): Unit {
        if (!isValidTomlDate(date.year, date.month, date.day)) {
            throw this.invalidValue("非法日期：${date.toString()}")
        }
    }

    private func validateTime(time: TomlTime): Unit {
        if (time.hour < 0 || time.hour > 23 || time.minute < 0 || time.minute > 59 ||
            time.second < 0 || time.second > 60) {
            throw this.invalidValue("非法时间：${time.toString()}")
        }
        for (r in time.fraction.runes()) {
            if (decimalDigit(r.position()) < 0) {
                throw this.invalidValue("小数秒必须只包含数字")
            }
        }
    }

    private func validateScalar(value: TomlValue): Unit {
        match (value) {
            case TomlValue.OffsetDateTimeValue(v) =>
                this.validateDate(v.date)
                this.validateTime(v.time)
                if (v.offsetMinutes < -1439 || v.offsetMinutes > 1439) {
                    throw this.invalidValue("时区偏移超出范围")
                }
            case TomlValue.LocalDateTimeValue(v) =>
                this.validateDate(v.date)
                this.validateTime(v.time)
            case TomlValue.LocalDateValue(v) => this.validateDate(v.date)
            case TomlValue.LocalTimeValue(v) => this.validateTime(v.time)
            case _ => ()
        }
    }

    private func classifyArrayTable(array: TomlArray): Bool {
        if (array.items.size == 0) {
            return false
        }
        var hasArrayElement = false
        var allArrayElement = true
        for (item in array.items) {
            match (item) {
                case TomlValue.TableValue(table) =>
                    if (table.kind == TomlTableKind.ArrayElement) {
                        hasArrayElement = true
                    } else {
                        allArrayElement = false
                    }
                case _ => allArrayElement = false
            }
        }
        if (hasArrayElement && !allArrayElement) {
            throw this.writerError("表数组不能与其他值混合")
        }
        allArrayElement
    }

    private func validateInlineTable(table: TomlTable, stack: ArrayList<TomlTable>): Unit {
        if (this.isRefInStack(stack, table)) {
            throw this.writerError("表存在循环引用")
        }
        stack.add(table)
        let seen = ArrayList<String>()
        for (entry in table.entries) {
            if (seen.contains(entry.key)) {
                throw this.writerError("表内键重复：${entry.key}")
            }
            seen.add(entry.key)
            this.validateInlineValue(entry.value, stack)
        }
        stack.remove(at: stack.size - 1)
    }

    private func validateInlineValue(value: TomlValue, stack: ArrayList<TomlTable>): Unit {
        match (value) {
            case TomlValue.TableValue(table) =>
                match (table.kind) {
                    case TomlTableKind.Root => throw this.writerError("Root 表不能出现在值中")
                    case TomlTableKind.ArrayElement => throw this.writerError("ArrayElement 表不能出现在值中")
                    case _ => this.validateInlineTable(table, stack)
                }
            case TomlValue.ArrayValue(array) =>
                let allArrayTable = this.classifyArrayTable(array)
                if (allArrayTable) {
                    throw this.writerError("表数组只能作为表项值")
                }
                for (item in array.items) {
                    this.validateInlineValue(item, stack)
                }
            case _ => this.validateScalar(value)
        }
    }

    private func validateEntryValue(value: TomlValue, stack: ArrayList<TomlTable>): Unit {
        match (value) {
            case TomlValue.TableValue(table) =>
                match (table.kind) {
                    case TomlTableKind.Standard => this.validateTableBody(table, stack)
                    case TomlTableKind.Inline => this.validateInlineTable(table, stack)
                    case TomlTableKind.ArrayElement =>
                        throw this.writerError("ArrayElement 表不能直接作为表项值")
                    case TomlTableKind.Root => throw this.writerError("Root 表不能嵌套")
                }
            case TomlValue.ArrayValue(array) =>
                let allArrayTable = this.classifyArrayTable(array)
                if (allArrayTable) {
                    for (item in array.items) {
                        match (item) {
                            case TomlValue.TableValue(table) => this.validateTableBody(table, stack)
                            case _ => ()
                        }
                    }
                } else {
                    this.validateInlineValue(value, stack)
                }
            case _ => this.validateScalar(value)
        }
    }

    private func validateTableBody(table: TomlTable, stack: ArrayList<TomlTable>): Unit {
        if (this.isRefInStack(stack, table)) {
            throw this.writerError("表存在循环引用")
        }
        stack.add(table)
        let seen = ArrayList<String>()
        for (entry in table.entries) {
            if (seen.contains(entry.key)) {
                throw this.writerError("表内键重复：${entry.key}")
            }
            seen.add(entry.key)
            this.validateEntryValue(entry.value, stack)
        }
        stack.remove(at: stack.size - 1)
    }

    // ---------------------------------------------------------------- 整树写出

    private func isSectionEntry(value: TomlValue): Bool {
        match (value) {
            case TomlValue.TableValue(table) => table.kind == TomlTableKind.Standard
            case TomlValue.ArrayValue(array) =>
                if (array.items.size == 0) {
                    return false
                }
                for (item in array.items) {
                    match (item) {
                        case TomlValue.TableValue(table) =>
                            if (table.kind != TomlTableKind.ArrayElement) {
                                return false
                            }
                        case _ => return false
                    }
                }
                true
            case _ => false
        }
    }

    private func serializeInlineTable(table: TomlTable): String {
        if (table.entries.size == 0) {
            return "{}"
        }
        let parts = ArrayList<String>()
        for (entry in table.entries) {
            parts.add("${formatKeySegment(entry.key)}${this.eqText()}${this.serializeValue(entry.value)}")
        }
        "{ ${joinTexts(parts.toArray(), ", ")} }"
    }

    private func serializeValue(value: TomlValue): String {
        match (value) {
            case TomlValue.StringValue(text) => quoteBasicString(text)
            case TomlValue.IntegerValue(number) => number.toString()
            case TomlValue.FloatValue(number) => literalFloat(number)
            case TomlValue.BooleanValue(flag) => if (flag) {
                "true"
            } else {
                "false"
            }
            case TomlValue.OffsetDateTimeValue(v) => v.toString()
            case TomlValue.LocalDateTimeValue(v) => v.toString()
            case TomlValue.LocalDateValue(v) => v.toString()
            case TomlValue.LocalTimeValue(v) => v.toString()
            case TomlValue.ArrayValue(array) =>
                let parts = ArrayList<String>()
                for (item in array.items) {
                    parts.add(this.serializeValue(item))
                }
                "[${joinTexts(parts.toArray(), ", ")}]"
            case TomlValue.TableValue(table) =>
                match (table.kind) {
                    case TomlTableKind.Root => throw this.writerError("Root 表不能出现在值中")
                    case TomlTableKind.ArrayElement => throw this.writerError("ArrayElement 表不能出现在值中")
                    case _ => this.serializeInlineTable(table)
                }
        }
    }

    private func writeTableBody(table: TomlTable, path: TomlKeyPath): Unit {
        for (entry in table.entries) {
            if (!this.isSectionEntry(entry.value)) {
                let line = "${formatKeySegment(entry.key)}${this.eqText()}${this.serializeValue(entry.value)}"
                this.appendLine(line)
            }
        }
        for (entry in table.entries) {
            if (this.isSectionEntry(entry.value)) {
                let childPath = path.child(entry.key)
                match (entry.value) {
                    case TomlValue.TableValue(table) =>
                        this.appendLine("[${childPath.toString()}]")
                        this.writeTableBody(table, childPath)
                    case TomlValue.ArrayValue(array) =>
                        for (item in array.items) {
                            match (item) {
                                case TomlValue.TableValue(element) =>
                                    this.appendLine("[[${childPath.toString()}]]")
                                    this.writeTableBody(element, childPath)
                                case _ => ()
                            }
                        }
                    case _ => ()
                }
            }
        }
    }

    public func write(doc: TomlDocument): Unit {
        this.ensureOpen()
        this.ensureTreeMode()
        if (this.treeWritten) {
            throw this.writerError("整树写出只能调用一次")
        }
        this.treeUsed = true
        this.treeWritten = true
        let stack = ArrayList<TomlTable>()
        this.validateTableBody(doc.root, stack)
        this.writeTableBody(doc.root, TomlKeyPath([]))
        this.finishTrailing()
    }

    public func write(table: TomlTable): Unit {
        this.ensureOpen()
        this.ensureTreeMode()
        if (this.treeWritten) {
            throw this.writerError("整树写出只能调用一次")
        }
        this.treeUsed = true
        this.treeWritten = true
        let stack = ArrayList<TomlTable>()
        this.validateTableBody(table, stack)
        this.writeTableBody(table, TomlKeyPath([]))
        this.finishTrailing()
    }

    public func flush(): Unit {
        this.ensureOpen()
        this.flushBuffer()
        this.output.flush()
    }

    public func close(): Unit {
        if (this.closed) {
            return
        }
        if (this.frames.size > 1) {
            throw this.writerError("有未闭合的表，不能关闭 TomlWriter")
        }
        this.finishTrailing()
        this.flushBuffer()
        this.output.flush()
        if (let resource: Resource <- this.output) {
            resource.close()
        }
        this.closed = true
    }

    // ---------------------------------------------------------------- 增量接口

    private func absolutePath(relative: TomlKeyPath): TomlKeyPath {
        let current = this.frames[this.frames.size - 1]
        let segments = ArrayList<String>()
        segments.add(all: current.path.segments)
        segments.add(all: relative.segments)
        TomlKeyPath(segments.toArray())
    }

    public func startTable(path: TomlKeyPath, array!: Bool = false): Unit {
        this.ensureOpen()
        this.ensureIncrementalMode()
        if (path.isRoot()) {
            throw this.writerError("表路径不能为空")
        }
        let absolute = this.absolutePath(path)
        try {
            if (array) {
                this.resolver.openArrayTable(absolute)
            } else {
                this.resolver.openStandardTable(absolute)
            }
        } catch (e: TomlException) {
            throw this.writerError(e.message)
        }
        let current = this.frames[this.frames.size - 1]
        current.sealed = true
        this.frames.add(TomlWriterFrame(absolute))
        if (array) {
            this.appendLine("[[${absolute.toString()}]]")
        } else {
            this.appendLine("[${absolute.toString()}]")
        }
    }

    public func endTable(): Unit {
        this.ensureOpen()
        this.ensureIncrementalMode()
        if (this.frames.size <= 1) {
            throw this.writerError("没有可关闭的表")
        }
        this.frames.remove(at: this.frames.size - 1)
        let current = this.frames[this.frames.size - 1]
        try {
            this.resolver.restoreCurrent(current.path)
        } catch (e: TomlException) {
            throw this.writerError(e.message)
        }
    }

    public func keyValue(key: TomlKeyPath, value: TomlValue): Unit {
        this.ensureOpen()
        this.ensureIncrementalMode()
        if (key.isRoot()) {
            throw this.writerError("键路径不能为空")
        }
        let current = this.frames[this.frames.size - 1]
        if (current.sealed) {
            throw this.writerError("当前表已开启子表，不能再写键值")
        }
        let stack = ArrayList<TomlTable>()
        this.validateInlineValue(value, stack)
        var isInline = false
        match (value) {
            case TomlValue.TableValue(_) => isInline = true
            case _ => ()
        }
        try {
            this.resolver.defineKey(key, isInline: isInline)
        } catch (e: TomlException) {
            throw this.writerError(e.message)
        }
        this.appendLine("${key.toString()}${this.eqText()}${this.serializeValue(value)}")
    }
}
