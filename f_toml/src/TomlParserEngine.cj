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

internal class TomlHeaderStmt {
    let path: TomlKeyPath
    let kind: TomlTableKind
    let line: Int64
    let column: Int64

    init(path: TomlKeyPath, kind: TomlTableKind, line: Int64, column: Int64) {
        this.path = path
        this.kind = kind
        this.line = line
        this.column = column
    }
}

internal class TomlKeyValueStmt {
    let key: TomlKeyPath
    let value: TomlValue
    let line: Int64
    let column: Int64

    init(key: TomlKeyPath, value: TomlValue, line: Int64, column: Int64) {
        this.key = key
        this.value = value
        this.line = line
        this.column = column
    }
}

internal class TomlParserEngine {
    private let scanner: TomlScanner
    private let chars: TomlCharStream
    private let resolver: TomlTableResolver
    private let pending = ArrayList<TomlEvent>()
    private var started = false
    private var finished = false
    private var sectionPath: ?TomlKeyPath = None
    var canSkip: Bool = false

    init(input: InputStream, options!: TomlParserOptions = TomlParserOptions()) {
        this.scanner = TomlScanner(input, options: options)
        this.chars = this.scanner.chars
        this.resolver = TomlTableResolver(options: options)
    }

    init(text: String, options!: TomlParserOptions = TomlParserOptions()) {
        this.scanner = TomlScanner(text, options: options)
        this.chars = this.scanner.chars
        this.resolver = TomlTableResolver(options: options)
    }

    private func cpAt0(): Int64 {
        match (this.chars.peek()) {
            case Some(r) => r.position()
            case None => -1
        }
    }

    private func popEvent(): TomlEvent {
        let event = this.pending.remove(at: 0)
        match (event) {
            case TomlEvent.StartTable(_, _) => this.canSkip = true
            case _ => this.canSkip = false
        }
        event
    }

    func nextEvent(): ?TomlEvent {
        if (this.pending.size > 0) {
            return Some(this.popEvent())
        }
        if (this.finished) {
            this.canSkip = false
            return None
        }
        if (!this.started) {
            this.started = true
            this.pending.add(TomlEvent.StartDocument)
            this.pending.add(TomlEvent.StartTable(TomlKeyPath([]), TomlTableKind.Root))
            return Some(this.popEvent())
        }
        while (this.pending.size == 0 && !this.finished) {
            this.advanceDocument()
        }
        if (this.pending.size > 0) {
            return Some(this.popEvent())
        }
        this.canSkip = false
        None
    }

    private func skipDocumentTrivia(): Unit {
        var scanning = true
        while (scanning) {
            match (this.chars.peek()) {
                case Some(r) =>
                    let cp = r.position()
                    if (isHorizontalWs(cp) || cp == 10) {
                        this.chars.advance()
                    } else if (cp == 35) {
                        this.scanner.skipComment()
                    } else {
                        scanning = false
                    }
                case None => scanning = false
            }
        }
    }

    private func finishDocument(): Unit {
        match (this.sectionPath) {
            case Some(path) =>
                this.pending.add(TomlEvent.EndTable(path))
                this.sectionPath = None
            case None => ()
        }
        this.pending.add(TomlEvent.EndTable(TomlKeyPath([])))
        this.pending.add(TomlEvent.EndDocument)
        this.finished = true
    }

    private func advanceDocument(): Unit {
        this.skipDocumentTrivia()
        match (this.chars.peek()) {
            case None => this.finishDocument()
            case Some(r) =>
                if (r.position() == 91) {
                    let header = this.readHeader()
                    this.applyHeader(header)
                    match (this.sectionPath) {
                        case Some(previous) => this.pending.add(TomlEvent.EndTable(previous))
                        case None => ()
                    }
                    this.pending.add(TomlEvent.StartTable(header.path, header.kind))
                    this.sectionPath = Some(header.path)
                } else {
                    let stmt = this.readKeyValue()
                    this.applyKeyValue(stmt)
                    this.pending.add(TomlEvent.KeyValue(this.absoluteKey(stmt.key), stmt.value))
                }
        }
    }

    private func readHeader(): TomlHeaderStmt {
        let line = this.chars.line
        let column = this.chars.column
        this.chars.advance()
        var isArray = false
        if (this.cpAt0() == 91) {
            isArray = true
            this.chars.advance()
        }
        this.scanner.skipWs()
        let path = this.scanner.readKeyPath()
        this.scanner.skipWs()
        if (isArray) {
            if (this.cpAt0() != 93) {
                throw TomlException("表数组表头缺少 ]]", line, column, kind: TomlErrorKind.Syntax)
            }
            this.chars.advance()
            if (this.cpAt0() != 93) {
                throw TomlException("表数组表头缺少 ]]", line, column, kind: TomlErrorKind.Syntax)
            }
            this.chars.advance()
        } else {
            if (this.cpAt0() != 93) {
                throw TomlException("表头缺少 ]", line, column, kind: TomlErrorKind.Syntax)
            }
            this.chars.advance()
        }
        this.scanner.skipWs()
        if (this.cpAt0() == 35) {
            this.scanner.skipComment()
        }
        match (this.chars.peek()) {
            case None => ()
            case Some(r) => if (r.position() == 10) {
                this.chars.advance()
            } else {
                throw TomlException(
                    "表头后存在多余内容",
                    this.chars.line,
                    this.chars.column,
                    kind: TomlErrorKind.Syntax
                )
            }
        }
        let kind = if (isArray) {
            TomlTableKind.ArrayElement
        } else {
            TomlTableKind.Standard
        }
        TomlHeaderStmt(path, kind, line, column)
    }

    private func readKeyValue(): TomlKeyValueStmt {
        let line = this.chars.line
        let column = this.chars.column
        let key = this.scanner.readKeyPath()
        this.scanner.skipWs()
        if (this.cpAt0() != 61) {
            throw TomlException("键值对缺少 =", line, column, kind: TomlErrorKind.Syntax)
        }
        this.chars.advance()
        this.scanner.skipWs()
        let value = this.scanner.readValue()
        this.scanner.skipWs()
        if (this.cpAt0() == 35) {
            this.scanner.skipComment()
        }
        match (this.chars.peek()) {
            case None => ()
            case Some(r) => if (r.position() == 10) {
                this.chars.advance()
            } else {
                throw TomlException(
                    "键值对后存在多余内容",
                    this.chars.line,
                    this.chars.column,
                    kind: TomlErrorKind.Syntax
                )
            }
        }
        TomlKeyValueStmt(key, value, line, column)
    }

    private func applyHeader(header: TomlHeaderStmt): Unit {
        try {
            match (header.kind) {
                case TomlTableKind.Standard => this.resolver.openStandardTable(header.path)
                case TomlTableKind.ArrayElement => this.resolver.openArrayTable(header.path)
                case _ => ()
            }
        } catch (e: TomlException) {
            if (e.line == 0 && e.column == 0) {
                throw TomlException(e.message, header.line, header.column, kind: e.kind)
            }
            throw e
        }
    }

    private func applyKeyValue(stmt: TomlKeyValueStmt): Unit {
        var isInline = false
        match (stmt.value) {
            case TomlValue.TableValue(_) => isInline = true
            case _ => ()
        }
        try {
            this.resolver.defineKey(stmt.key, isInline: isInline)
        } catch (e: TomlException) {
            if (e.line == 0 && e.column == 0) {
                throw TomlException(e.message, stmt.line, stmt.column, kind: e.kind)
            }
            throw e
        }
    }

    private func absoluteKey(key: TomlKeyPath): TomlKeyPath {
        let segments = ArrayList<String>()
        match (this.sectionPath) {
            case Some(section) => segments.add(all: section.segments)
            case None => ()
        }
        segments.add(all: key.segments)
        TomlKeyPath(segments.toArray())
    }

    private func isDescendantPath(parent: TomlKeyPath, child: TomlKeyPath): Bool {
        if (child.segments.size <= parent.segments.size) {
            return false
        }
        for (i in 0..parent.segments.size) {
            if (child.segments[i] != parent.segments[i]) {
                return false
            }
        }
        true
    }

    func skipTable(): Unit {
        if (!this.canSkip) {
            throw TomlException("skipTable 必须在 StartTable 之后立即调用", 0, 0, kind: TomlErrorKind.Syntax)
        }
        this.canSkip = false
        match (this.sectionPath) {
            case None => this.skipRootTable()
            case Some(skipPath) => this.skipSubtree(skipPath)
        }
    }

    private func skipRootTable(): Unit {
        while (!this.finished) {
            this.skipDocumentTrivia()
            match (this.chars.peek()) {
                case None =>
                    this.pending.add(TomlEvent.EndTable(TomlKeyPath([])))
                    this.pending.add(TomlEvent.EndDocument)
                    this.finished = true
                case Some(r) =>
                    if (r.position() == 91) {
                        let header = this.readHeader()
                        this.applyHeader(header)
                    } else {
                        let stmt = this.readKeyValue()
                        this.applyKeyValue(stmt)
                    }
            }
        }
    }

    private func skipSubtree(skipPath: TomlKeyPath): Unit {
        var skipping = true
        while (skipping && !this.finished) {
            this.skipDocumentTrivia()
            match (this.chars.peek()) {
                case None =>
                    this.pending.add(TomlEvent.EndTable(skipPath))
                    this.pending.add(TomlEvent.EndTable(TomlKeyPath([])))
                    this.pending.add(TomlEvent.EndDocument)
                    this.sectionPath = None
                    this.finished = true
                    skipping = false
                case Some(r) =>
                    if (r.position() == 91) {
                        let header = this.readHeader()
                        this.applyHeader(header)
                        if (!this.isDescendantPath(skipPath, header.path)) {
                            this.pending.add(TomlEvent.EndTable(skipPath))
                            this.pending.add(TomlEvent.StartTable(header.path, header.kind))
                            this.sectionPath = Some(header.path)
                            skipping = false
                        }
                    } else {
                        let stmt = this.readKeyValue()
                        this.applyKeyValue(stmt)
                    }
            }
        }
    }

    func close(): Unit {
        this.chars.close()
    }
}
