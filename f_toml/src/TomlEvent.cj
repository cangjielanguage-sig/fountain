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

internal func eventPathText(path: TomlKeyPath): String {
    if (path.isRoot()) {
        "[]"
    } else {
        "[${path.toString()}]"
    }
}

public enum TomlEvent <: ToString {
    | StartDocument
    | StartTable(TomlKeyPath, TomlTableKind)
    | KeyValue(TomlKeyPath, TomlValue)
    | EndTable(TomlKeyPath)
    | EndDocument

    public func toString(): String {
        match (this) {
            case StartDocument => "START document"
            case StartTable(path, kind) => "START table ${eventPathText(path)} ${kind.toString()}"
            case KeyValue(path, value) => "VALUE ${eventPathText(path)} ${tomlLiteral(value)}"
            case EndTable(path) => "END table ${eventPathText(path)}"
            case EndDocument => "END document"
        }
    }
}

public enum TomlAction <: Equatable<TomlAction> & ToString {
    | Continue
    | SkipTable
    | Stop

    public operator func ==(that: TomlAction): Bool {
        match ((this, that)) {
            case (Continue, Continue) => true
            case (SkipTable, SkipTable) => true
            case (Stop, Stop) => true
            case _ => false
        }
    }

    public func toString(): String {
        match (this) {
            case Continue => "Continue"
            case SkipTable => "SkipTable"
            case Stop => "Stop"
        }
    }
}

public interface TomlEventHandler {
    func onStartDocument(): TomlAction {
        TomlAction.Continue
    }

    func onStartTable(path: TomlKeyPath, kind: TomlTableKind): TomlAction {
        TomlAction.Continue
    }

    func onKeyValue(key: TomlKeyPath, value: TomlValue): TomlAction {
        TomlAction.Continue
    }

    func onEndTable(path: TomlKeyPath): TomlAction {
        TomlAction.Continue
    }

    func onEndDocument(): TomlAction {
        TomlAction.Continue
    }
}
