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
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException

/**
 * 握手状态机：不碰 socket，只负责"下一条发什么"与"收到回复后怎么走"。
 *
 * 流程：`HELLO 3 [AUTH user pass] [SETNAME name]`
 *   - 成功 → RESP3，接着 `PING` 校验；
 *   - `unknown command` / `NOPROTO` → 回落 RESP2，按需 `AUTH` → `SELECT db` → `PING`；
 *   - `WRONGPASS` / `NOAUTH` → 致命，直接抛错（不重试，避免锁死账号）。
 */
internal class Handshake {
    private let config: EndpointConfig
    private var step: Int64 = 0 // 0=HELLO 1=AUTH 2=SELECT 3=PING 4=DONE
    private var proto = RespProtocol.Resp3

    init(config: EndpointConfig) {
        this.config = config
    }

    func protocol(): RespProtocol {
        return proto
    }

    func isDone(): Bool {
        return step == 4
    }

    /** 当前应发送的命令；已完成时返回 None。 */
    func current(): ?(String, Array<String>) {
        match (step) {
            case 0 =>
                let args = ArrayList<String>()
                args.add("3")
                if (let Some(u) <- config.user) {
                    args.add("AUTH")
                    args.add(u)
                    if (let Some(p) <- config.password) {
                        args.add(p)
                    } else {
                        args.add("")
                    }
                } else if (let Some(p) <- config.password) {
                    args.add("AUTH")
                    args.add("default")
                    args.add(p)
                }
                if (let Some(n) <- config.clientName) {
                    args.add("SETNAME")
                    args.add(n)
                }
                return Some(("HELLO", args.toArray()))
            case 1 =>
                let args = ArrayList<String>()
                if (let Some(u) <- config.user) {
                    args.add(u)
                } else {
                    args.add("default")
                }
                if (let Some(p) <- config.password) {
                    args.add(p)
                } else {
                    args.add("")
                }
                return Some(("AUTH", args.toArray()))
            case 2 =>
                let args = ArrayList<String>()
                args.add(config.db.toString())
                return Some(("SELECT", args.toArray()))
            case 3 => return Some(("PING", Array<String>()))
            case _ => return None
        }
    }

    /** 处理上一条命令的回复，推进状态；致命错误直接抛异常。 */
    func onReply(reply: Reply): Unit {
        if (step == 0) {
            match (reply) {
                case e: ReplyError =>
                    let msg = e.message
                    if (isFallbackable(msg)) {
                        proto = RespProtocol.Resp2
                        step = if (hasCredentials()) { 1 } else { if (config.db != 0) { 2 } else { 3 } }
                        return
                    }
                    throw RedisErrorException(msg)
                case _ =>
                    proto = RespProtocol.Resp3
                    step = if (config.db != 0) { 2 } else { 3 }
                    return
            }
        }
        if (step == 1) {
            failIfError(reply)
            step = if (config.db != 0) { 2 } else { 3 }
            return
        }
        if (step == 2) {
            failIfError(reply)
            step = 3
            return
        }
        if (step == 3) {
            failIfError(reply)
            match (reply) {
                case s: ReplySimple =>
                    if (s.text == "PONG") {
                        step = 4
                        return
                    }
                    throw RedisErrorException("unexpected PING reply: ${s.text}")
                case _ => throw RedisErrorException("unexpected PING reply type")
            }
        }
    }

    private func hasCredentials(): Bool {
        return config.user != None || config.password != None
    }

    private func isFallbackable(msg: String): Bool {
        return msg.startsWith("ERR unknown command") || msg.startsWith("NOPROTO") ||
            msg.contains("unknown command 'HELLO'") || msg.contains("unknown command \"HELLO\"")
    }

    private func failIfError(reply: Reply): Unit {
        match (reply) {
            case e: ReplyError => throw RedisErrorException(e.message)
            case _ => return
        }
    }
}
