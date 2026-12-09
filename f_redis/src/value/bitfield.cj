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
package fountain::f_redis.value

import std.collection.ArrayList

/**
 * `BITFIELD` 的一条子指令。
 *
 * `BITFIELD` 是**变长指令序列**（`GET`/`SET`/`INCRBY`/`OVERFLOW` 可在一次调用里混排、重复出现），
 * 固定签名无法表达，因此用构建器：调用方按需拼序列，再交给 `bitfieldOps` 一次发送。
 */
public class BitfieldOp {
    private let parts: ArrayList<String>

    private init(parts: ArrayList<String>) {
        this.parts = parts
    }

    public static func get(encoding: String, offset: Int64): BitfieldOp {
        let p = ArrayList<String>()
        p.add("GET")
        p.add(encoding)
        p.add(offset.toString())
        return BitfieldOp(p)
    }

    public static func set(encoding: String, offset: Int64, value: Int64): BitfieldOp {
        let p = ArrayList<String>()
        p.add("SET")
        p.add(encoding)
        p.add(offset.toString())
        p.add(value.toString())
        return BitfieldOp(p)
    }

    public static func incrBy(encoding: String, offset: Int64, increment: Int64): BitfieldOp {
        let p = ArrayList<String>()
        p.add("INCRBY")
        p.add(encoding)
        p.add(offset.toString())
        p.add(increment.toString())
        return BitfieldOp(p)
    }

    /** `OVERFLOW WRAP|SAT|FAIL`：影响**其后**的 SET/INCRBY，位置敏感。 */
    public static func overflow(mode: String): BitfieldOp {
        let p = ArrayList<String>()
        p.add("OVERFLOW")
        p.add(mode)
        return BitfieldOp(p)
    }

    /** 供客户端按序拼接（internal::value 包内使用）。 */
    protected func appendTo(args: ArrayList<String>): Unit {
        for (x in parts) {
            args.add(x)
        }
    }

    public func text(): String {
        return String.join(parts.toArray(), delimiter: " ")
    }
}
