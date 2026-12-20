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
import std.sync.{AtomicBool, AtomicInt64, Mutex}
import std.time.*
import fountain::f_log.*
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
    private let pushMutex = Mutex()
    private var pushHandler: ?(PushFrame) -> Unit = None
    private let droppedPush = AtomicInt64(0)
    private static let log = LoggerFactory.getLogger('fountain::f_redis.resp')

    protected init(config: EndpointConfig) {
        this.peer = config.peer()
        this.socket = TcpSocket(config.host, config.port)
        try {
            this.socket.connect(timeout: config.connectTimeout)
        } catch (e: Exception) {
            try {
                this.socket.close()
            } catch (_: Exception) {
            }
            this.closed.store(true)
            log.warn("connect failed ${peer}: ${e.message}")
            throw ConnectionException(peer + " connect failed: " + e.message, e)
        }
        try {
            let handshake = Handshake(config)
            while (!handshake.isDone()) {
                if (let Some((command, args)) <- handshake.current()) {
                    try {
                        this.socket.write(encodeCommand(command, args))
                    } catch (e: Exception) {
                        throw ConnectionException(peer + " write failed: " + e.message, e)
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
            let protoName = if (this.proto == RespProtocol.Resp2) { "RESP2" } else { "RESP3" }
            log.debug("connected ${peer} (${protoName})")
        } catch (e: Exception) {
            closeSocket()
            if (let ce: ConnectionException <- e) {
                throw ce
            }
            if (let re: RedisErrorException <- e) {
                throw re
            }
            log.warn("handshake failed ${peer}: ${e.message}")
            throw ConnectionException(peer + " handshake failed: " + e.message, e)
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
            closeSocket()
            log.warn("write failed ${peer}: ${e.message}")
            throw ConnectionException(peer + " write failed: " + e.message, e)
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
            closeSocket()
            log.warn("write failed ${peer}: ${e.message}")
            throw ConnectionException(peer + " write failed: " + e.message, e)
        }
        let reply = readWithTimeout(timeout)
        return ensureNotError(normalizeReply(command, Array<String>(), reply))
    }

    /**
     * 带超时的读：通过 socket 的 readTimeout 生效，不为每条命令创建看门狗线程。
     * 超时后连接一律判死（半包/未回包状态未知，不能归还给池）。
     */
    private func readWithTimeout(timeout: ?Duration): Reply {
        match (timeout) {
            case Some(d) =>
                if (d > Duration.Zero) {
                    socket.readTimeout = d
                } else {
                    socket.readTimeout = None
                }
            case None => socket.readTimeout = None
        }
        return readReply()
    }

    /** 只写出命令、不等回复（订阅类命令的确认走推送帧，不能按普通回复等）。 */
    protected func submit(command: String, args: Array<String>): Unit {
        if (closed.load()) {
            throw ConnectionException(peer + " is closed")
        }
        try {
            this.socket.write(encodeCommand(command, args))
        } catch (e: Exception) {
            closeSocket()
            log.warn("write failed ${peer}: ${e.message}")
            throw ConnectionException(peer + " write failed: " + e.message, e)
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
            match (decodeNext()) {
                case Some(reply) => return reply
                case None => ()
            }
            let buf = Array<Byte>(4096, repeat: 0)
            var n: Int64 = 0
            try {
                n = this.socket.read(buf)
            } catch (e: Exception) {
                closeSocket()
                log.warn("read failed ${peer}: ${e.message}")
                throw ConnectionException(peer + " read failed: " + e.message, e)
            }
            if (n <= 0) {
                closeSocket()
                log.warn("connection closed by peer ${peer}")
                throw ConnectionException(peer + " closed by peer")
            }
            feedDecoder(buf[0..n])
        }
        throw RedisErrorException("unreachable")
    }

    /**
     * 流水线：一次写出全部命令，再按序收齐回复。
     *
     * 某条回复是错误时抛出 `RedisErrorException` 并关闭连接（方向 B：失败即抛，
     * 未读回复留在连接上，必须丢弃连接而不是放回池）。
     */
    protected func pipeline(commands: Array<(String, Array<String>)>, timeout!: ?Duration = None): Array<Reply> {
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
        try {
            this.socket.write(out.toArray())
        } catch (e: Exception) {
            closeSocket()
            log.warn("write failed ${peer}: ${e.message}")
            throw ConnectionException(peer + " write failed: " + e.message, e)
        }
        let replies = ArrayList<Reply>()
        try {
            for (c in commands) {
                replies.add(ensureNotError(normalizeReply(c[0], c[1], readWithTimeout(timeout))))
            }
        } catch (e: Exception) {
            closeSocket()
            if (let re: RedisErrorException <- e) {
                throw re
            }
            if (let ce: ConnectionException <- e) {
                throw ce
            }
            throw ConnectionException(peer + " pipeline read failed: " + e.message, e)
        }
        return replies.toArray()
    }

    /** 注册 RESP3 推送处理方（pub/sub 消息、client tracking 失效通知）。 */
    protected func onPush(handler: (PushFrame) -> Unit): Unit {
        synchronized(pushMutex) {
            this.pushHandler = handler
        }
    }

    /** 未注册处理方时被丢弃的推送帧数量（丢弃不影响命令回复的完整性）。 */
    protected func droppedPushCount(): Int64 {
        return droppedPush.load()
    }

    public func isClosed(): Bool {
        return closed.load()
    }

    public func close(): Unit {
        closeSocket()
    }

    private func closeSocket(): Unit {
        if (closed.compareAndSwap(false, true)) {
            log.debug("connection closed ${peer}")
        }
        try {
            this.socket.close()
        } catch (_: Exception) {
        }
    }

    private func decodeNext(): ?Reply {
        try {
            return decoder.next()
        } catch (e: Exception) {
            closeSocket()
            if (let re: RedisErrorException <- e) {
                throw re
            }
            log.warn("protocol error ${peer}: ${e.message}")
            throw ConnectionException(peer + " protocol error: " + e.message, e)
        }
    }

    private func feedDecoder(bytes: Array<Byte>): Unit {
        try {
            decoder.feed(bytes)
        } catch (e: Exception) {
            closeSocket()
            if (let re: RedisErrorException <- e) {
                throw re
            }
            log.warn("protocol error ${peer}: ${e.message}")
            throw ConnectionException(peer + " protocol error: " + e.message, e)
        }
    }

    /** 读满一帧；对端关闭、读取失败或协议错误都关闭连接（协议层不重试）。 */
    private func readReply(): Reply {
        while (true) {
            match (decodeNext()) {
                case Some(reply) =>
                    if (let push: ReplyPush <- reply) {
                        dispatchPush(push)
                        continue
                    }
                    return reply
                case None => ()
            }
            let buf = Array<Byte>(4096, repeat: 0)
            var n: Int64 = 0
            try {
                n = this.socket.read(buf)
            } catch (e: Exception) {
                closeSocket()
                log.warn("read failed ${peer}: ${e.message}")
                throw ConnectionException(peer + " read failed: " + e.message, e)
            }
            if (n <= 0) {
                closeSocket()
                log.warn("connection closed by peer ${peer}")
                throw ConnectionException(peer + " closed by peer")
            }
            feedDecoder(buf[0..n])
        }
        throw RedisErrorException("unreachable")
    }

    private func dispatchPush(push: ReplyPush): Unit {
        var handler: ?(PushFrame) -> Unit = None
        synchronized(pushMutex) {
            handler = pushHandler
        }
        match (handler) {
            case Some(h) => h(PushFrame(push.items))
            case None => droppedPush.fetchAdd(1)
        }
    }
}

/**
 * 错误帧统一转异常（design §15 方向 B）：失败即抛，不做任何重试或分流。
 * `MOVED`/`ASK` 也走 `RedisErrorException`，需要时由上层按消息前缀处理。
 */
private func ensureNotError(reply: Reply): Reply {
    if (!reply.isError()) {
        return reply
    }
    match (reply.errorMessage()) {
        case Some(message) => throw RedisErrorException(message)
        case None => throw RedisErrorException("server returned error frame without message")
    }
}
