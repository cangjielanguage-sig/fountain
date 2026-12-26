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

internal class TomlDomBuilder {
    private let doc = TomlDocument()

    func handle(event: TomlEvent): Unit {
        match (event) {
            case TomlEvent.StartTable(path, kind) => this.handleStartTable(path, kind)
            case TomlEvent.KeyValue(path, value) => this.handleKeyValue(path, value)
            case _ => ()
        }
    }

    func document(): TomlDocument {
        this.doc
    }

    private func domConflict(message: String): TomlException {
        TomlException(message, 0, 0, kind: TomlErrorKind.TableConflict)
    }

    private func navigate(parent: TomlTable, segment: String): TomlTable {
        match (parent.get(segment)) {
            case Some(TomlValue.TableValue(table)) => table
            case Some(TomlValue.ArrayValue(array)) =>
                if (array.size() > 0) {
                    match (array.get(array.size() - 1)) {
                        case Some(TomlValue.TableValue(last)) => if (last.kind == TomlTableKind.ArrayElement) {
                            return last
                        }
                        case _ => ()
                    }
                }
                throw this.domConflict("数组路径「${segment}」不是表数组")
            case Some(_) => throw this.domConflict("路径段「${segment}」不是表")
            case None =>
                let created = TomlTable(kind: TomlTableKind.Standard)
                parent.set(segment, TomlValue.TableValue(created))
                created
        }
    }

    private func resolveParent(path: TomlKeyPath): TomlTable {
        var parent = this.doc.root
        for (i in 0..(path.segments.size - 1)) {
            parent = this.navigate(parent, path.segments[i])
        }
        parent
    }

    private func handleStartTable(path: TomlKeyPath, kind: TomlTableKind) {
        match (kind) {
            case TomlTableKind.Root => return
            case TomlTableKind.Standard =>
                if (path.isRoot()) {
                    return
                }
                let parent = this.resolveParent(path)
                let last = path.segments[path.segments.size - 1]
                match (parent.get(last)) {
                    case None =>
                        parent.set(last, TomlValue.TableValue(TomlTable(kind: TomlTableKind.Standard)))
                    case Some(TomlValue.TableValue(table)) =>
                        if (table.kind == TomlTableKind.Inline) {
                            throw this.domConflict("内联表「${last}」不能扩展")
                        }
                    case Some(_) => throw this.domConflict("「${last}」不是标准表")
                }
            case TomlTableKind.ArrayElement =>
                if (path.isRoot()) {
                    throw this.domConflict("表数组路径不能为空")
                }
                let parent = this.resolveParent(path)
                let last = path.segments[path.segments.size - 1]
                match (parent.get(last)) {
                    case None =>
                        let array = TomlArray()
                        array.add(TomlValue.TableValue(TomlTable(kind: TomlTableKind.ArrayElement)))
                        parent.set(last, TomlValue.ArrayValue(array))
                    case Some(TomlValue.ArrayValue(array)) =>
                        array.add(TomlValue.TableValue(TomlTable(kind: TomlTableKind.ArrayElement)))
                    case Some(_) => throw this.domConflict("「${last}」不是表数组")
                }
            case TomlTableKind.Inline => throw this.domConflict("事件不能打开内联表")
        }
    }

    private func handleKeyValue(path: TomlKeyPath, value: TomlValue) {
        if (path.isRoot()) {
            throw this.domConflict("键值路径不能为空")
        }
        let parent = this.resolveParent(path)
        let last = path.segments[path.segments.size - 1]
        if (parent.contains(last)) {
            throw this.domConflict("键「${last}」重复写入 DOM")
        }
        parent.set(last, value)
    }
}
