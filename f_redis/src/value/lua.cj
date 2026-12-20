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
import fountain::f_redis.convert.{asString, itemsOf}
import fountain::f_redis.resp.*

/**
 * 脚本返回值：`EVAL`/`EVALSHA`/`FCALL` 的回复可以是**任意嵌套**结构
 * （nil / bool / 整数 / 浮点 / 字符串 / 数组 / map），因此无法用固定结构体定型。
 *
 * 这里采用"**包装 + 按需取值**"：内部持有原始回复，调用方按已知形状取值；
 * 取错形状返回 `None` 而不是抛错，数组/映射的子项再包装成 `LuaValue`（递归）。
 */
public class LuaValue {
    private let reply: Reply

    protected init(reply: Reply) {
        this.reply = reply
    }

    public func isNull(): Bool {
        return reply.isNull()
    }

    public func isArray(): Bool {
        match (reply) {
            case _: ReplyArray => return true
            case _: ReplySet => return true
            case _: ReplyMap => return true
            case _ => return false
        }
    }

    private func stringValue(): Option<String> {
        match (reply) {
            case b: ReplyBulk => return Some(String.fromUtf8(b.bytes))
            case s: ReplySimple => return Some(s.text)
            case v: ReplyVerbatim => return Some(v.text)
            case n: ReplyBigNumber => return Some(n.text)
            case _ => return None
        }
    }

    /** 整数取值：整数/浮点/可解析字符串都接受，形状不符返回 `None`。 */
    public func integer(): Option<Int64> {
        match (lenientFloat(reply)) {
            case Some(f) => return Some(Int64(f))
            case None => return None
        }
    }

    public func decimal(): Option<Float64> {
        return lenientFloat(reply)
    }

    public func boolean(): Option<Bool> {
        match (reply) {
            case b: ReplyBool => return Some(b.value)
            case i: ReplyInteger => return Some(i.value != 0)
            case _ => return None
        }
    }

    public func str(): Option<String> {
        return stringValue()
    }

    /** 数组元素（每个再包装为 `LuaValue`）；非数组时返回 `None`。 */
    public func items(): Option<ArrayList<LuaValue>> {
        if (!isArray()) {
            return None
        }
        let out = ArrayList<LuaValue>()
        for (item in itemsOf(reply)) {
            out.add(LuaValue(item))
        }
        return Some(out)
    }

    public func raw(): PendingReply {
        return PendingReply(reply)
    }
}
