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
import std.net.TcpSocket
import std.sync.AtomicBool
import std.time.*
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.ConnectionException
import fountain::f_redis.exception.RedisErrorException

/**
 * 一条 Redis 连接的协议实现（模块内唯一入口，模块外不可见）。
 *
 * 职责：建连与握手（`AUTH` + `HELLO` 协商）、命令编码发送、回复解码与归一、推送帧分离。
 * 不做重试、不做类型转换——那是命令层的事（见 08 文档）。
 */
protected class Resp <: Resource {
    private let socket: TcpSocket
    private let peer: String
    private var decoder: FrameDecoder = Resp3Decoder()
    private var proto: RespProtocol = RespProtocol.Resp3
    private let closed = AtomicBool(false)
    private var pushHandler: ?(PushFrame) -> Unit = None
    private var droppedPush: Int64 = 0

    protected init(config: EndpointConfig) {
        this.peer = config.peer()
        this.socket = TcpSocket(config.host, config.port)
        // 建连也受 connectTimeout 约束：看门狗在超时后关闭 socket，让阻塞的 connect/read 返回错误
        let connected = AtomicBool(false)
        spawn {
            sleep(config.connectTimeout)
            if (!connected.load() && !closed.load()) {
                closed.store(true)
                socket.close()
            }
        }
        this.socket.connect()
        connected.store(true)
        try {
            let handshake = Handshake(config)
            while (!handshake.isDone()) {
                if (let Some((command, args)) <- handshake.current()) {
                    try {
                        this.socket.write(encodeCommand(command, args))
                    } catch (e: Exception) {
                        throw ConnectionException(peer + " write failed: " + e.message)
                    }
                    handshake.onReply(readWithTimeout(Some(config.connectTimeout)))
                } else {
                    break
                }
            }
            this.proto = handshake.protocol()
            if (this.proto == RespProtocol.Resp2) {
                this.decoder = Resp2Decoder()
            }
        } catch (e: Exception) {
            this.socket.close()
            this.closed.store(true)
            throw e
        }
    }

    protected func protocol(): RespProtocol {
        return proto
    }

    /** `host:port`，异常消息与日志用。 */
    protected func peerName(): String {
        return peer
    }

    /** 执行一条命令：编码 → 发送 → 读一帧 → 按命令上下文归一。 */
    protected func execute(command: String, args: Array<String>, timeout!: ?Duration = None): Reply {
        if (closed.load()) {
            throw ConnectionException(peer + " is closed")
        }
        try {
            this.socket.write(encodeCommand(command, args))
        } catch (e: Exception) {
            closed.store(true)
            throw ConnectionException(peer + " write failed: " + e.message)
        }
        let reply = readWithTimeout(timeout)
        return ensureNotError(normalizeReply(command, args, reply))
    }

    /** 二进制安全版本：参数按原始字节编码（不经过 String/UTF-8），用于含 0x00/0xFF 等非文本字节的场景。 */
    protected func executeBytes(command: String, args: Array<Array<Byte>>, timeout!: ?Duration = None): Reply {
        if (closed.load()) {
            throw ConnectionException(peer + " is closed")
        }
        try {
            this.socket.write(encodeCommandBytes(command, args))
        } catch (e: Exception) {
            closed.store(true)
            throw ConnectionException(peer + " write failed: " + e.message)
        }
        let reply = readWithTimeout(timeout)
        return ensureNotError(normalizeReply(command, Array<String>(), reply))
    }

    /**
     * 带超时的读：超时由看门狗线程关闭 socket 触发（读操作本身没有超时开关）。
     *
     * 超时后连接一律判死——半包/未回包都属于"状态未知"，不能归还给池（08 文档 7 节）。
     */
    private func readWithTimeout(timeout: ?Duration): Reply {
        match (timeout) {
            case None => return readReply()
            case Some(d) =>
                if (d <= Duration.Zero) {
                    return readReply()
                }
                let done = AtomicBool(false)
                spawn {
                    sleep(d)
                    if (!done.load() && !closed.load()) {
                        closed.store(true)
                        socket.close()
                    }
                }
                try {
                    let reply = readReply()
                    done.store(true)
                    return reply
                } catch (e: Exception) {
                    done.store(true)
                    throw e
                }
        }
    }

    /**
     * 流水线：一次写出全部命令，再按序收齐回复。
     *
     * 某条回复是错误时**遇错即止**：读到错误帧立即抛 `RedisErrorException`，不返回后续结果
     * （与 design §15.4 一致）。推送帧不占位（见 `onPush`）。
     */
    /** 只写出命令、不等回复（订阅类命令的确认走推送帧，不能按普通回复等）。 */
    protected func submit(command: String, args: Array<String>): Unit {
        if (closed.load()) {
            throw ConnectionException(peer + " is closed")
        }
        try {
            this.socket.write(encodeCommand(command, args))
        } catch (e: Exception) {
            closed.store(true)
            throw ConnectionException(peer + " write failed: " + e.message)
        }
    }

    /**
     * 读**一帧**（含推送帧，不派发给 onPush）——订阅读循环专用。
     * 与 readReply 的区别：推送帧原样返回给调用方自行消费。
     */
    protected func readRawFrame(): Reply {
        if (closed.load()) {
            throw ConnectionException(peer + " is closed")
        }
        while (true) {
            if (let Some(reply) <- decoder.next()) {
                return reply
            }
            let buf = Array<Byte>(4096, repeat: 0)
            var n: Int64 = 0
            try {
                n = this.socket.read(buf)
            } catch (e: Exception) {
                closed.store(true)
                this.socket.close()
                throw ConnectionException(peer + " read failed: " + e.message)
            }
            if (n <= 0) {
                closed.store(true)
                this.socket.close()
                throw ConnectionException(peer + " closed by peer")
            }
            decoder.feed(buf[0..n])
        }
        throw RedisErrorException("unreachable")
    }

    protected func pipeline(commands: Array<(String, Array<String>)>): Array<Reply> {
        if (closed.load()) {
            throw ConnectionException(peer + " is closed")
        }
        if (commands.size == 0) {
            return Array<Reply>()
        }
        let out = ArrayList<Byte>()
        for (c in commands) {
            out.add(all: encodeCommand(c[0], c[1]))
        }
        this.socket.write(out.toArray())
        let replies = ArrayList<Reply>()
        for (c in commands) {
            replies.add(ensureNotError(normalizeReply(c[0], c[1], readReply())))
        }
        return replies.toArray()
    }

    /** 注册 RESP3 推送处理方（pub/sub 消息、client tracking 失效通知）。 */
    protected func onPush(handler: (PushFrame) -> Unit): Unit {
        this.pushHandler = handler
    }

    /** 未注册处理方时被丢弃的推送帧数量（丢弃不影响命令回复的完整性）。 */
    protected func droppedPushCount(): Int64 {
        return droppedPush
    }

    public func isClosed(): Bool {
        return closed.load()
    }

    public func close(): Unit {
        if (!closed.load()) {
            closed.store(true)
            this.socket.close()
        }
    }

    /** 读满一帧；对端关闭或读取失败按连接异常处理（协议层不重试）。 */
    private func readReply(): Reply {
        while (true) {
            if (let Some(reply) <- decoder.next()) {
                if (let push: ReplyPush <- reply) {
                    dispatchPush(push)
                    continue
                }
                return reply
            }
            let buf = Array<Byte>(4096, repeat: 0)
            var n: Int64 = 0
            try {
                n = this.socket.read(buf)
            } catch (e: Exception) {
                // 看门狗关连接、对端 RST、半包中断都落到这里：一律按连接异常上报
                closed.store(true)
                this.socket.close()
                throw ConnectionException(peer + " read failed: " + e.message)
            }
            if (n <= 0) {
                closed.store(true)
                this.socket.close()
                throw ConnectionException(peer + " closed by peer")
            }
            decoder.feed(buf[0..n])
        }
        throw RedisErrorException("unreachable")
    }

    private func dispatchPush(push: ReplyPush): Unit {
        match (pushHandler) {
            case Some(h) => h(PushFrame(push.items))
            case None => droppedPush += 1
        }
    }
}


/** 前缀比较：逐字节对比，避免依赖 String 的高层 API。 */
/**
 * 错误帧统一转异常（design §15 方向 B）：失败即抛，不做任何重试或分流。
 * `MOVED`/`ASK` 也走 `RedisErrorException`，需要时由上层按消息前缀处理。
 */
private func ensureNotError(reply: Reply): Reply {
    if (!reply.isError()) {
        return reply
    }
    throw RedisErrorException(reply.errorMessage() ?? "")
}
