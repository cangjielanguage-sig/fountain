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
package fountain::f_data.test.enclavefixture

public open class EnclaveBase {
    public var baseValue: Int64 = 7
    public var parentLabel: String = "p"
    public let baseCode: String = "bc"
}

public class EnclaveNested {
    public var city: String = "bj"
    public var zip: Int64 = 100
}

public class EnclaveChild <: EnclaveBase {
    public var ownValue: Int64 = 1
    public var nested: EnclaveNested = EnclaveNested()
    public let id: String = "id"
    public prop readonlyLabel: String {
        get() {
            "child"
        }
    }
    private var secret: Int64 = 2
    public func secretValue(): Int64 {
        secret
    }
}

public class EnclaveSibling {
    public var count: Int64 = 5
}

public class GenericBox<T> {
    public var item: T
    public var label: String

    public init(item: T, label!: String = "") {
        this.item = item
        this.label = label
    }
}
