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
package fountain::f_redis.resp

import std.collection.ArrayList
import fountain::f_redis.exception.RedisErrorException

/** 增量帧解码器：两种协议各一个实现，Resp 只需面向这个接口。 */
internal interface FrameDecoder {
    func feed(bytes: Array<Byte>): Unit
    func next(): ?Reply
}

/** 连接建立时协商出的协议版本。 */
protected enum RespProtocol <: Equatable<RespProtocol> {
    | Resp2
    | Resp3

    public operator func ==(right: RespProtocol): Bool {
        match ((this, right)) {
            case (Resp2, Resp2) => true
            case (Resp3, Resp3) => true
            case _ => false
        }
    }

    public operator func !=(right: RespProtocol): Bool {
        !(this == right)
    }
}

/**
 * 协议无关的回复中间表示。RESP2 与 RESP3 解码器都产出它，由命令层再转成仓颉侧类型。
 */
protected abstract class Reply {
    /** 文本值（简单串/批量串/整数；其余 `None`）。订阅消息解析用，避免跨包 convert 依赖。 */
    protected open func textValue(): ?String {
        return None
    }

    /** 是否为服务端错误帧（`ReplyError` 覆盖）。 */
    protected open func isError(): Bool {
        return false
    }

    /** 错误文本；非错误帧返回 `None`。 */
    protected open func errorMessage(): Option<String> {
        return None
    }

    private var attrs = ArrayList<(Reply, Reply)>()

    /** 是否为 null 回复。 */
    protected open func isNull(): Bool {
        false
    }

    /** 挂在本帧上的属性（RESP3 `|`），无属性时为空。 */
    protected func attributes(): ArrayList<(Reply, Reply)> {
        return attrs
    }

    internal func attachAttributes(pairs: ArrayList<(Reply, Reply)>): Unit {
        this.attrs = pairs
    }
}

/** RESP2 的 `$-1` / `*-1` 与 RESP3 的 `_`。 */
protected class ReplyNull <: Reply {
    protected init() {}

    protected override func isNull(): Bool {
        true
    }
}

/** 简单字符串（`+OK`）。 */
protected class ReplySimple <: Reply {
    protected let text: String

    protected override func textValue(): ?String {
        return Some(text)
    }

    protected init(text: String) {
        this.text = text
    }
}

/** 错误回复（`-ERR …`）。 */
protected class ReplyError <: Reply {
    protected let message: String

    protected override func isError(): Bool {
        return true
    }

    protected override func errorMessage(): Option<String> {
        return Some(message)
    }

    protected init(message: String) {
        this.message = message
    }
}

/** 整数（`:1`）。 */
protected class ReplyInteger <: Reply {
    protected let value: Int64

    protected override func textValue(): ?String {
        return Some(value.toString())
    }

    protected init(value: Int64) {
        this.value = value
    }
}

/** 双精度（RESP3 `,1.5`；RESP2 由解码器把字符串数字转过来）。 */
protected class ReplyDouble <: Reply {
    protected let value: Float64

    protected init(value: Float64) {
        this.value = value
    }
}

/** 布尔（RESP3 `#t`/`#f`；RESP2 的 `:1`/`:0` 按命令语义转换）。 */
protected class ReplyBool <: Reply {
    protected let value: Bool

    protected init(value: Bool) {
        this.value = value
    }
}

/** 批量字符串（`$len`），保留原始字节以实现二进制安全。 */
protected class ReplyBulk <: Reply {
    protected let bytes: Array<Byte>

    protected override func textValue(): ?String {
        return Some(String.fromUtf8(bytes))
    }

    protected init(bytes: Array<Byte>) {
        this.bytes = bytes
    }
}

/** 原样串（RESP3 `=`）。 */
protected class ReplyVerbatim <: Reply {
    protected let text: String

    protected init(text: String) {
        this.text = text
    }
}

/** 大整数（RESP3 `(`）。 */
protected class ReplyBigNumber <: Reply {
    protected let text: String

    protected init(text: String) {
        this.text = text
    }
}

/** 数组（`*`）。 */
protected class ReplyArray <: Reply {
    protected let items: ArrayList<Reply>

    protected init(items: ArrayList<Reply>) {
        this.items = items
    }
}

/** 集合（RESP3 `~`；RESP2 的数组由命令上下文归一到此处）。 */
protected class ReplySet <: Reply {
    protected let items: ArrayList<Reply>

    protected init(items: ArrayList<Reply>) {
        this.items = items
    }
}

/** 映射（RESP3 `%`；RESP2 的扁平数组由命令上下文归一到此处）。 */
protected class ReplyMap <: Reply {
    protected let pairs: ArrayList<(Reply, Reply)>

    protected init(pairs: ArrayList<(Reply, Reply)>) {
        this.pairs = pairs
    }
}

/** 推送（RESP3 `>`），不进入命令返回值，交给推送处理方。 */
protected class ReplyPush <: Reply {
    protected let items: ArrayList<Reply>

    protected init(items: ArrayList<Reply>) {
        this.items = items
    }
}

/** 推送帧：已从回复流中分离出来的一帧。 */
public class PushFrame {
    protected let items: ArrayList<Reply>

    protected init(items: ArrayList<Reply>) {
        this.items = items
    }

    public func size(): Int64 {
        return items.size
    }

    public func texts(): ArrayList<String> {
        let out = ArrayList<String>()
        for (r in items) {
            match (r.textValue()) {
                case Some(s) => out.add(s)
                case None => throw RedisErrorException("push frame item is not text")
            }
        }
        return out
    }
}
