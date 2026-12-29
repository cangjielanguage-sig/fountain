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
package fountain::f_base

import std.collection.Map
import std.collection.concurrent.ConcurrentHashMap

/* 此类一般只作为局部变量使用，不会发生逃逸
   仓颉已支持类实例的逃逸分析和栈上分配
   按照HashBuilder_test的简单性能测试。
 */
public class HashBuilder <: Hashable {
    private static const a: Int64 = -7046029254386353131 // 0x9e3779b97f4a7c15
    private var hashed = 0

    /**
     * 调用一次，本类的实例回到初始状态
     */
    public func build(): Int64 {
        let h = hashed
        hashed = 0
        h
    }
    public func hashCode(): Int64 {
        build()
    }

    @OverflowWrapping
    public static func doHash(seed: Int64, arg: Int64) {
        seed ^ (arg + a + (seed << 6) + (seed >> 2))
    }
    public func append(arg: Int64): This {
        hashed = doHash(hashed, arg)
        this
    }
    // 泛型模态参数在普通（@ ~local）上下文调用时，若只有 @local? 重载会在运行期
    // 报 alloc native local object without local object region；这里按参数 mode 提供三套重载。
    // @local! 参数属于调用者 region，先转成 @local? 视图再复用 @local? 重载。
    public func append<T>(arg: T): This where T <: Hashable {
        append(arg.hashCode())
    }
    public func append<T>(arg: T @local?): This where T <: Hashable {
        append(arg.hashCode())
    }
    public func append<T>(arg: T @local!): This where T <: Hashable {
        let view: T @local? = arg
        append<T>(view)
    }
    // 注：无法用重载覆盖集合字段 —— `Array<T>`/`ArrayList<T>` 自身满足 `Hashable`，
    // 于是 `append<T>(arg: T) where T <: Hashable`（身份哈希）比 `append<T>(arg: Array<T>)` 更容易被选中。
    // 集合按内容参与哈希这件事由 `@DataAssist` 生成 hashCode 时处理（见 f_data/src/macros/DataAssist.cj）。
    public func append(arg: Int8): This {
        append(arg.hashCode())
    }
    public func append(arg: UInt8): This {
        append(arg.hashCode())
    }
    public func append(arg: Int16): This {
        append(arg.hashCode())
    }
    public func append(arg: UInt16): This {
        append(arg.hashCode())
    }
    public func append(arg: Int32): This {
        append(arg.hashCode())
    }
    public func append(arg: UInt32): This {
        append(arg.hashCode())
    }
    public func append(arg: UInt64): This {
        append(arg.hashCode())
    }
    public func append(arg: Float64): This {
        append(arg.hashCode())
    }
    public func append(arg: Float32): This {
        append(arg.hashCode())
    }
    public func append(arg: Float16): This {
        append(arg.hashCode())
    }
    public func append(arg: Rune): This {
        append(arg.hashCode())
    }
    public func append(arg: Bool): This {
        append(arg.hashCode())
    }

    public func append<T, I>(args: I): This where T <: Hashable, I <: Iterable<T> {
        if (let x: Hashable <- args) {
            append(x.hashCode())
            return this
        }
        for (arg in args) {
            append(arg.hashCode())
        }
        this
    }
    public func append<T, I>(args: I @local?): This where T <: Hashable, I <: Iterable<T> {
        if (let x: Hashable <- args) {
            append(x.hashCode())
            return this
        }
        for (arg in args) {
            append(arg.hashCode())
        }
        this
    }
    public func append<T, I>(args: I @local!): This where T <: Hashable, I <: Iterable<T> {
        let view: I @local? = args
        append<T, I>(view)
    }

    public func append<T>(args: Range<T>): This where T <: Hashable & Countable<T> & Comparable<T> & Equatable<T> {
        append(args.hashCode())
    }
    public func append<T>(args: Range<T> @local?): This where T <: Hashable & Countable<T> & Comparable<T> & Equatable<T> {
        append(args.hashCode())
    }
    public func append<T>(args: Range<T> @local!): This where T <: Hashable & Countable<T> & Comparable<T> & Equatable<T> {
        let view: Range<T> @local? = args
        append<T>(view)
    }
    public func append(arg: String): This {
        append(arg.hashCode())
    }
    public func append(arg: String @local?): This {
        append(arg.hashCode())
    }
    public func append(arg: String @local!): This {
        let view: String @local? = arg
        append(view)
    }
    public func append(arg: StringGenerator @local?): This {
        append(arg.toString())
    }
    public func append<K, V>(value: ConcurrentHashMap<K, V>): This where K <: Hashable & Equatable<K> {
        for ((k, v) in value) {
            match ((k, v)) {
                case (x: Hashable, y: Hashable) => append(x.hashCode()).append(y.hashCode())
                case (x: Hashable, y: ToString) => append(x.hashCode()).append(y.toString())
                case (x: ToString, y: Hashable) => append(x.toString()).append(y.hashCode())
                case (x: ToString, y: ToString) => append(x.toString()).append(y.toString())
                case (x: Hashable, _) => append(x.hashCode()).append('_')
                case (x: ToString, _) => append(x.toString()).append('_')
                case (_, y: Hashable) => append('_').append(y.hashCode())
                case (_, y: ToString) => append('_').append(y.toString())
                case _ => append('_').append('_')
            }
        }
        this
    }
    public func append<K, V>(value: ConcurrentHashMap<K, V> @local?): This where K <: Hashable & Equatable<K> {
        for ((k, v) in value) {
            match ((k, v)) {
                case (x: Hashable, y: Hashable) => append(x.hashCode()).append(y.hashCode())
                case (x: Hashable, y: ToString) => append(x.hashCode()).append(y.toString())
                case (x: ToString, y: Hashable) => append(x.toString()).append(y.hashCode())
                case (x: ToString, y: ToString) => append(x.toString()).append(y.toString())
                case (x: Hashable, _) => append(x.hashCode()).append('_')
                case (x: ToString, _) => append(x.toString()).append('_')
                case (_, y: Hashable) => append('_').append(y.hashCode())
                case (_, y: ToString) => append('_').append(y.toString())
                case _ => append('_').append('_')
            }
        }
        this
    }
    public func append<K, V>(value: ConcurrentHashMap<K, V> @local!): This where K <: Hashable & Equatable<K> {
        let view: ConcurrentHashMap<K, V> @local? = value
        append<K, V>(view)
    }
    public func append(value: Any @local?): This {
        match (value) {
            case x: Hashable => append(x.hashCode())
            case x: ToString => append(x.toString())
            case _ => ()
        }
        this
    }

    private func append<K, V>(value: Map<K, V>): This where K <: Equatable<K> {
        if (let x: Hashable <- value) {
            append(x.hashCode())
            return this
        }
        for ((k, v) in value) {
            match ((k, v)) {
                case (x: Hashable, y: Hashable) => append(x.hashCode()).append(y.hashCode())
                case (x: Hashable, y: ToString) => append(x.hashCode()).append(y.toString())
                case (x: ToString, y: Hashable) => append(x.toString()).append(y.hashCode())
                case (x: ToString, y: ToString) => append(x.toString()).append(y.toString())
                case (x: Hashable, _) => append(x.hashCode()).append('_')
                case (x: ToString, _) => append(x.toString()).append('_')
                case (_, y: Hashable) => append('_').append(y.hashCode())
                case (_, y: ToString) => append('_').append(y.toString())
                case _ => append('_').append('_')
            }
        }
        this
    }
    private func append<K, V>(value: Map<K, V> @local?): This where K <: Equatable<K> {
        if (let x: Hashable <- value) {
            append(x.hashCode())
            return this
        }
        for ((k, v) in value) {
            match ((k, v)) {
                case (x: Hashable, y: Hashable) => append(x.hashCode()).append(y.hashCode())
                case (x: Hashable, y: ToString) => append(x.hashCode()).append(y.toString())
                case (x: ToString, y: Hashable) => append(x.toString()).append(y.hashCode())
                case (x: ToString, y: ToString) => append(x.toString()).append(y.toString())
                case (x: Hashable, _) => append(x.hashCode()).append('_')
                case (x: ToString, _) => append(x.toString()).append('_')
                case (_, y: Hashable) => append('_').append(y.hashCode())
                case (_, y: ToString) => append('_').append(y.toString())
                case _ => append('_').append('_')
            }
        }
        this
    }
    private func append<K, V>(value: Map<K, V> @local!): This where K <: Equatable<K> {
        let view: Map<K, V> @local? = value
        append<K, V>(view)
    }
}
