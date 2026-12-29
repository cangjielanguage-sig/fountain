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

import std.collection.ArrayList

public enum TomlTableKind <: Equatable<TomlTableKind> & ToString {
    | Root
    | Standard
    | ArrayElement
    | Inline

    public operator func ==(that: TomlTableKind): Bool {
        match ((this, that)) {
            case (Root, Root) => true
            case (Standard, Standard) => true
            case (ArrayElement, ArrayElement) => true
            case (Inline, Inline) => true
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Root => "Root"
            case Standard => "Standard"
            case ArrayElement => "ArrayElement"
            case Inline => "Inline"
        }
    }
}

public struct TomlEntry {
    public let key: String
    public let value: TomlValue

    public init(key: String, value: TomlValue) {
        this.key = key
        this.value = value
    }
}

public class TomlTable <: ToString {
    public var kind: TomlTableKind
    public let entries = ArrayList<TomlEntry>()

    public init(kind!: TomlTableKind = TomlTableKind.Standard) {
        this.kind = kind
    }

    public func get(key: String): ?TomlValue {
        for (entry in this.entries) {
            if (entry.key == key) {
                return Some(entry.value)
            }
        }
        None
    }

    public func contains(key: String): Bool {
        for (entry in this.entries) {
            if (entry.key == key) {
                return true
            }
        }
        false
    }

    public func keys(): Array<String> {
        let out = ArrayList<String>()
        for (entry in this.entries) {
            out.add(entry.key)
        }
        out.toArray()
    }

    public func set(key: String, value: TomlValue): Unit {
        for (i in 0..this.entries.size) {
            if (this.entries[i].key == key) {
                this.entries[i] = TomlEntry(key, value)
                return
            }
        }
        this.entries.add(TomlEntry(key, value))
    }

    public func table(key: String): ?TomlTable {
        match (this.get(key)) {
            case Some(TomlValue.TableValue(table)) => Some(table)
            case _ => None
        }
    }

    public func array(key: String): ?TomlArray {
        match (this.get(key)) {
            case Some(TomlValue.ArrayValue(array)) => Some(array)
            case _ => None
        }
    }

    public func getPath(path: Array<String>): ?TomlValue {
        if (path.size == 0) {
            return None
        }
        var current = this
        for (i in 0..path.size) {
            let value = current.get(path[i])
            if (let Some(found) <- value) {
                if (i == path.size - 1) {
                    return Some(found)
                }
                match (found) {
                    case TomlValue.TableValue(next) => current = next
                    case _ => return None
                }
            } else {
                return None
            }
        }
        None
    }

    public func toString(): String {
        let copy = TomlTable(kind: this.kind)
        for (entry in this.entries) {
            copy.entries.add(entry)
        }
        tomlTableText(copy)
    }
}

public class TomlArray <: ToString {
    public let items = ArrayList<TomlValue>()

    public init(items!: Array<TomlValue> = []) {
        this.items.add(all: items)
    }

    public func add(value: TomlValue): TomlArray {
        this.items.add(value)
        this
    }

    public func size(): Int64 {
        this.items.size
    }

    public func get(index: Int64): ?TomlValue {
        if (index < 0 || index >= this.items.size) {
            return None
        }
        Some(this.items[index])
    }

    public func toString(): String {
        let parts = ArrayList<String>()
        for (item in this.items) {
            parts.add(tomlLiteral(item))
        }
        "[${joinTexts(parts.toArray(), ", ")}]"
    }
}

public class TomlDocument <: ToString {
    public let root: TomlTable

    public init() {
        this.root = TomlTable(kind: TomlTableKind.Root)
    }

    public init(root: TomlTable) {
        this.root = root
    }

    public func get(key: String): ?TomlValue {
        this.root.get(key)
    }

    public func getPath(path: Array<String>): ?TomlValue {
        this.root.getPath(path)
    }

    public func toString(): String {
        tomlDocumentText(TomlDocument(this.root))
    }
}

public enum TomlValue <: ToString {
    | StringValue(String)
    | IntegerValue(Int64)
    | FloatValue(Float64)
    | BooleanValue(Bool)
    | OffsetDateTimeValue(TomlOffsetDateTime)
    | LocalDateTimeValue(TomlLocalDateTime)
    | LocalDateValue(TomlLocalDate)
    | LocalTimeValue(TomlLocalTime)
    | ArrayValue(TomlArray)
    | TableValue(TomlTable)

    public func toString(): String {
        tomlLiteral(this)
    }
}
