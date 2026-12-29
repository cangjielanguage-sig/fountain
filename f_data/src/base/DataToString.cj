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
package fountain::f_data.base

public struct DataToString <: ToString {
    private let builder = StringGenerator()

    /**
     * 不再向 builder 追加 `}`：旧实现每调用一次就多一个 `}`（重复调用得到 `}}`，toString 非幂等）。
     */
    public func toString(): String {
        builder.toString() + '}'
    }
    public func append<T>(): Unit {
        builder.append(TypeInfo.of<T>())
        builder.append('{')
    }
    public func append(name: String, value: Bool): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Float16): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Float32): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Float64): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Int8): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Int16): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Int32): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Int64): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: UInt8): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: UInt16): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: UInt32): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: UInt64): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: IntNative): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: UIntNative): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Rune): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: String): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Duration): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: DateTime): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: BigInt): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append(name: String, value: Decimal): Unit {
        builder.append(name).append(": ").append(value).append("; ")
    }
    public func append<T>(name: String, value: ?T): Unit {
        match (value) {
            case Some(x) => match (x) {
                case v: ToString => builder.append(name).append(": ").append(v).append("; ")
                case v: ToData => builder.append(name).append(": ").append(v.toData()).append(";")
                case v: Object => append(name, v)
                case _ => builder.append(name).append(": _; ")
            }
            case _ => builder.append(name).append(": None; ")
        }
    }
    public func append(name: String, value: Object): Unit {
        match (value) {
            case x: ToString => builder.append(name).append(": ").append(x).append("; ")
            case x: ToData => builder.append(name).append(": ").append(x.toData()).append("; ")
            case _ => builder.append(name).append(": {_}; ")
        }
    }
    public func append<T, C>(name: String, value: C): Unit where C <: Collection<T> {
        builder.append(name).append(": ")
        if (value.isEmpty()) {
            builder.append("[]; ")
            return
        } else if (let x: ToString <- value) {
            builder.append(x).append('; ')
            return
        }
        builder.append('[')
        var i = 0
        for (v in value) {
            if (i > 0) {
                builder.append(',')
            }
            if (let x: ToString <- v) {
                builder.append(x)
            } else {
                builder.append('_')
            }
            i++
        }
        builder.append(']; ')
    }
    public func append<T>(name: String, value: Array<T>): Unit {
        let c: Collection<T> = value
        append(name, c)
    }

    public func append<T>(name: String, value: ArrayList<T>): Unit {
        let c: Collection<T> = value
        append(name, c)
    }
    public func append<T>(name: String, value: LinkedList<T>): Unit {
        let c: Collection<T> = value
        append(name, c)
    }
    public func append<T>(name: String, value: HashSet<T>): Unit where T <: Hashable & Equatable<T> {
        let c: Collection<T> = value
        append(name, c)
    }
    public func append<T>(name: String, value: TreeSet<T>): Unit where T <: Comparable<T> {
        let c: Collection<T> = value
        append(name, c)
    }
    public func append<T>(name: String, value: LinkedHashSet<T>): Unit where T <: Hashable & Equatable<T> {
        let c: Collection<T> = value
        append(name, c)
    }
    public func append<T>(name: String, value: ConcurrentHashSet<T>): Unit where T <: Hashable & Equatable<T> {
        let c: Collection<T> = value
        append(name, c)
    }
    public func append<K, V, M>(name: String, value: M): Unit where K <: Equatable<K>, M <: Map<K, V> {
        builder.append(name).append(": ")
        if (value.isEmpty()) {
            builder.append("{}; ")
            return
        } else if (let x: ToString <- value) {
            builder.append(x).append('; ')
            return
        }
        builder.append('{')
        var i = 0
        for ((k, v) in value) {
            if (i > 0) {
                builder.append(',')
            }
            match ((k, v)) {
                case (x: ToString, y: ToString) => builder.append(x).append(": ").append(y)
                case (_, y: ToString) => builder.append("_: ").append(y)
                case (x: ToString, _) => builder.append(x).append(": _")
                case _ => builder.append('_')
            }
            i++
        }
        builder.append('}')
    }
    public func append<K, V>(name: String, value: HashMap<K, V>): Unit where K <: Hashable & Equatable<K> {
        let m: Map<K, V> = value
        append(name, m)
    }
    public func append<K, V>(name: String, value: TreeMap<K, V>): Unit where K <: Comparable<K> {
        let m: Map<K, V> = value
        append(name, m)
    }
    public func append<K, V>(name: String, value: LinkedHashMap<K, V>): Unit where K <: Hashable & Equatable<K> {
        let m: Map<K, V> = value
        append(name, m)
    }

    public func append<K, V>(name: String, value: ConcurrentHashMap<K, V>): Unit where K <: Hashable & Equatable<K> {
        builder.append(name).append(": ")
        if (value.isEmpty()) {
            builder.append("{}; ")
            return
        } else if (let x: ToString <- value) {
            builder.append(x).append('; ')
            return
        }
        builder.append('{')
        var i = 0
        for ((k, v) in value) {
            if (i > 0) {
                builder.append(',')
            }
            match ((k, v)) {
                case (x: ToString, y: ToString) => builder.append(x).append(": ").append(y)
                case (_, y: ToString) => builder.append("_: ").append(y)
                case (x: ToString, _) => builder.append(x).append(": _")
                case _ => builder.append('_')
            }
            i++
        }
        builder.append('}; ')
    }
}
