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
package fountain::f_redis.command

import std.collection.{ArrayList, HashMap}
import fountain::f_redis.convert.*
import fountain::f_redis.resp.{Reply, ReplyError, ReplySimple}

/**
 * 返回类型尚未定型的命令的承载对象：**不抛异常，返回一个可检查的值**。
 *
 * 两种来源：
 * - 服务端真实回复（`PendingReply(reply)`）：命令已执行，调用方用 `texts()/number()/...` 取值；
 * - 客户端本地失败（`PendingReply.error(msg)`）：参数拼装尚未支持时不发命令，把原因作为错误值返回。
 *
 * 这样调用方永远拿到对象，用 `isError()` 判断即可，不需要 try/catch 包裹每次调用；
 * T3.4 定型后这些签名会替换成专用类型，本类随之缩减。
 */
public class PendingReply {
    private let reply: Reply

    protected init(reply: Reply) {
        this.reply = reply
    }

    /** 本地失败值：不发送命令，直接带上原因。 */
    protected static func error(message: String): PendingReply {
        return PendingReply(ReplyError(message))
    }

    /** 本地成功占位值（不需要回复的命令）。 */
    protected static func ok(): PendingReply {
        return PendingReply(ReplySimple("OK"))
    }

    public func isError(): Bool {
        match (this.reply) {
            case e: ReplyError => return true
            case _ => return false
        }
    }

    public func errorMessage(): ?String {
        match (this.reply) {
            case e: ReplyError => return Some(e.message)
            case _ => return None
        }
    }

    public func isNull(): Bool {
        return this.reply.isNull()
    }

    public func text(): ?String {
        return asString(this.reply)
    }

    public func number(): Int64 {
        return asInt(this.reply)
    }

    public func decimal(): Float64 {
        return asFloat(this.reply)
    }

    public func flag(): Bool {
        return asBool(this.reply)
    }

    public func texts(): ArrayList<String> {
        return asStringList(this.reply)
    }

    public func stringMap(): HashMap<String, String> {
        return asStringMap(this.reply)
    }

    public func scoredPairs(): ArrayList<(String, Float64)> {
        return asScoredPairs(this.reply)
    }
}
