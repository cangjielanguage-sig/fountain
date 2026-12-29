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

import std.collection.{ArrayList, HashMap}

internal enum ResolverOrigin {
    | HeaderImplicit
    | HeaderExplicit
    | Dotted
    | ArrayElement
    | Root
}

internal enum ResolverEntryKind {
    | Table
    | ArrayTable
    | Scalar
    | Inline
}

internal class ResolverArray {
    let elements = ArrayList<ResolverTable>()
}

internal class ResolverEntry {
    var kind: ResolverEntryKind
    var table: ?ResolverTable = None
    var array: ?ResolverArray = None

    init(kind: ResolverEntryKind) {
        this.kind = kind
    }

    static func tableOf(node: ResolverTable): ResolverEntry {
        let entry = ResolverEntry(ResolverEntryKind.Table)
        entry.table = Some(node)
        entry
    }

    static func arrayOf(array: ResolverArray): ResolverEntry {
        let entry = ResolverEntry(ResolverEntryKind.ArrayTable)
        entry.array = Some(array)
        entry
    }
}

internal class ResolverTable {
    var origin: ResolverOrigin
    let members = HashMap<String, ResolverEntry>()

    init(origin: ResolverOrigin) {
        this.origin = origin
    }
}

internal class TomlTableResolver {
    private let options: TomlParserOptions
    private let root: ResolverTable
    private var current: ResolverTable

    init(options!: TomlParserOptions = TomlParserOptions()) {
        this.options = options
        let rootNode = ResolverTable(ResolverOrigin.Root)
        this.root = rootNode
        this.current = rootNode
    }

    private func conflict(message: String): TomlException {
        TomlException(message, 0, 0, kind: TomlErrorKind.TableConflict)
    }

    private func checkPath(path: TomlKeyPath, allowEmpty: Bool): Bool {
        if (path.segments.size == 0) {
            if (!allowEmpty) {
                throw TomlException("表头路径不能为空", 0, 0, kind: TomlErrorKind.Syntax)
            }
            return false
        }
        if (path.segments.size > this.options.maxNestingDepth) {
            throw TomlException(
                "表路径深度超过上限 ${this.options.maxNestingDepth}",
                0,
                0,
                kind: TomlErrorKind.LimitExceeded
            )
        }
        true
    }

    private func resolveHeaderParent(path: TomlKeyPath): ResolverTable {
        var table = this.root
        let count = path.segments.size
        for (i in 0..(count - 1)) {
            let segment = path.segments[i]
            match (table.members.get(segment)) {
                case Some(entry) =>
                    match (entry.kind) {
                        case Table => table = entry.table.getOrThrow()
                        case ArrayTable =>
                            let array = entry.array.getOrThrow()
                            if (array.elements.size == 0) {
                                throw this.conflict("表数组「${segment}」没有元素")
                            }
                            table = array.elements[array.elements.size - 1]
                        case Scalar => throw this.conflict("路径段「${segment}」是标量或普通数组，不能作为表")
                        case Inline => throw this.conflict("路径段「${segment}」是内联表，不能扩展")
                    }
                case None =>
                    let child = ResolverTable(ResolverOrigin.HeaderImplicit)
                    table.members[segment] = ResolverEntry.tableOf(child)
                    table = child
            }
        }
        table
    }

    func openStandardTable(path: TomlKeyPath): Unit {
        this.checkPath(path, false)
        let parent = this.resolveHeaderParent(path)
        let finalSegment = path.segments[path.segments.size - 1]
        match (parent.members.get(finalSegment)) {
            case Some(entry) =>
                match (entry.kind) {
                    case Table =>
                        let node = entry.table.getOrThrow()
                        match (node.origin) {
                            case HeaderImplicit =>
                                node.origin = ResolverOrigin.HeaderExplicit
                                this.current = node
                            case HeaderExplicit => throw this.conflict("表「${finalSegment}」已定义")
                            case Dotted => throw this.conflict("表「${finalSegment}」已由点分键定义，不能再用表头重定义")
                            case ArrayElement => throw this.conflict("表「${finalSegment}」是表数组元素，不能重定义")
                            case Root => throw this.conflict("根表不能作为表头终点")
                        }
                    case ArrayTable => throw this.conflict("表「${finalSegment}」已是表数组，不能定义为标准表")
                    case Inline => throw this.conflict("「${finalSegment}」是内联表，不能扩展")
                    case Scalar => throw this.conflict("「${finalSegment}」是标量或普通数组，不能作表")
                }
            case None =>
                let node = ResolverTable(ResolverOrigin.HeaderExplicit)
                parent.members[finalSegment] = ResolverEntry.tableOf(node)
                this.current = node
        }
    }

    func openArrayTable(path: TomlKeyPath): Unit {
        this.checkPath(path, false)
        let parent = this.resolveHeaderParent(path)
        let finalSegment = path.segments[path.segments.size - 1]
        match (parent.members.get(finalSegment)) {
            case Some(entry) =>
                match (entry.kind) {
                    case ArrayTable =>
                        let array = entry.array.getOrThrow()
                        let element = ResolverTable(ResolverOrigin.ArrayElement)
                        array.elements.add(element)
                        this.current = element
                    case Table => throw this.conflict("表「${finalSegment}」已是标准表，不能定义为表数组")
                    case Inline => throw this.conflict("「${finalSegment}」是内联表，不能定义为表数组")
                    case Scalar => throw this.conflict("「${finalSegment}」是标量或普通数组，不能定义为表数组")
                }
            case None =>
                let array = ResolverArray()
                let element = ResolverTable(ResolverOrigin.ArrayElement)
                array.elements.add(element)
                parent.members[finalSegment] = ResolverEntry.arrayOf(array)
                this.current = element
        }
    }

    func defineKey(key: TomlKeyPath, isInline!: Bool = false): Unit {
        this.checkPath(key, false)
        let count = key.segments.size
        var table = this.current
        for (i in 0..(count - 1)) {
            let segment = key.segments[i]
            match (table.members.get(segment)) {
                case Some(entry) =>
                    match (entry.kind) {
                        case Table =>
                            let node = entry.table.getOrThrow()
                            match (node.origin) {
                                case HeaderExplicit =>
                                    throw this.conflict("点分键不能穿过已用表头定义的表「${segment}」")
                                case HeaderImplicit =>
                                    node.origin = ResolverOrigin.Dotted
                                    table = node
                                case Dotted => table = node
                                case ArrayElement =>
                                    throw this.conflict("点分键不能穿过表数组元素「${segment}」")
                                case Root => throw this.conflict("点分键不能穿过根表")
                            }
                        case ArrayTable => throw this.conflict("点分键不能穿过表数组「${segment}」")
                        case Inline => throw this.conflict("点分键不能穿过内联表「${segment}」")
                        case Scalar => throw this.conflict("点分键不能穿过标量或普通数组「${segment}」")
                    }
                case None =>
                    let child = ResolverTable(ResolverOrigin.Dotted)
                    table.members[segment] = ResolverEntry.tableOf(child)
                    table = child
            }
        }
        let last = key.segments[count - 1]
        if (table.members.contains(last)) {
            throw TomlException("键「${last}」重复定义", 0, 0, kind: TomlErrorKind.DuplicateKey)
        }
        if (isInline) {
            table.members[last] = ResolverEntry(ResolverEntryKind.Inline)
        } else {
            table.members[last] = ResolverEntry(ResolverEntryKind.Scalar)
        }
    }
    func restoreCurrent(path: TomlKeyPath): Unit {
        var table = this.root
        for (segment in path.segments) {
            match (table.members.get(segment)) {
                case Some(entry) =>
                    match (entry.kind) {
                        case Table => table = entry.table.getOrThrow()
                        case ArrayTable =>
                            let array = entry.array.getOrThrow()
                            if (array.elements.size == 0) {
                                throw this.conflict("表数组「${segment}」没有元素")
                            }
                            table = array.elements[array.elements.size - 1]
                        case _ => throw this.conflict("路径段「${segment}」不是可进入的表")
                    }
                case None => throw this.conflict("表路径「${path.toString()}」不存在")
            }
        }
        this.current = table
    }

}
