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
package fountain::f_redis.pool

import std.collection.{ArrayList, HashMap}
import std.convert.*
import std.net.*
import std.sync.*
import std.time.*
import fountain::f_base.UnsafeBytes
import fountain::f_redis.exception.RedisErrorException

/**
 * 可编程假 Redis（**仅供测试**）：按请求内容逐条应答，而不是按固定脚本回放。
 *
 * 为什么需要它：串行测试用"一段固定字节流"能过，但并发/池判活场景里同一个连接会先 `PING`
 * 再 `GET`，脚本顺序一旦错位就表现为 `pool exhausted`——这类失败是测试工具不足，不是实现错误。
 * 这里的 handler 收到**命令名**（首个 bulk 的大写形式）就返回该回的回复字节，与顺序无关。
 *
 * 回复必须自带 CRLF（如 `+PONG\r\n`）。handler 返回空串表示**不回包**（用于造超时）。
 */
public class TestFakeRedis {
    private let server: TcpServerSocket
    public let port: UInt16
    private let handler: (String, ArrayList<String>) -> String
    private let accepts: Int64
    public let accepted = AtomicInt64(0)
    private let running = AtomicBool(true)
    private let clientsMutex = Mutex()
    private let clients = ArrayList<TcpSocket>()
    /** 已结束（对端关闭/读写失败）的连接数，用于断言客户端关闭连接。 */
    public let closed = AtomicInt64(0)

    public init(handler: (String, ArrayList<String>) -> String, accepts!: Int64 = 256) {
        this.handler = handler
        this.accepts = accepts
        this.server = TcpServerSocket(bindAt: 0)
        server.bind()
        this.port = (server.localAddress as IPSocketAddress)?.port ?? 0
        spawn {
            for (_ in 0..accepts) {
                if (!running.load()) {
                    break
                }
                let socket = try {
                    server.accept()
                } catch (e: Exception) {
                    break
                }
                if (!running.load()) {
                    try {
                        socket.close()
                    } catch (e: Exception) {}
                    break
                }
                accepted.fetchAdd(1)
                synchronized(clientsMutex) {
                    clients.add(socket)
                }
                // 每条连接独立线程：否则并发测试会被服务端的串行 accept 掩盖
                spawn {
                    try {
                        serveConnection(socket)
                    } catch (e: Exception) {
                    } finally {
                        closed.fetchAdd(1)
                        try {
                            socket.close()
                        } catch (e: Exception) {}
                    }
                }
            }
        }
    }

    private func serveConnection(client: TcpSocket): Unit {
        let buf = ArrayList<Byte>()
        let chunk = Array<Byte>(1024, repeat: 0)
        while (true) {
            let n = client.read(chunk)
            if (n <= 0) {
                return
            }
            for (i in 0..n) {
                buf.add(chunk[i])
            }
            // 尽量把所有完整命令都处理掉
            while (true) {
                match (parseOne(buf)) {
                    case Some(pair) =>
                        let args = pair[0]
                        let consumed = pair[1]
                        var trimmed = ArrayList<Byte>()
                        for (i in consumed..buf.size) {
                            trimmed.add(buf[i])
                        }
                        buf.clear()
                        buf.add(all: trimmed)
                        if (args.size > 0) {
                            let reply = handler(args[0].toAsciiUpper(), args)
                            if (reply.size > 0) {
                                client.write(reply.unsafeBytes())
                            }
                        }
                    case None => break
                }
            }
        }
    }

    /** 解析一条完整 RESP 数组命令；不足一条时返回 `None`。结果：`(bulk 列表, 消耗字节数)`。 */
    private func parseOne(buf: ArrayList<Byte>): ?(ArrayList<String>, Int64) {
        if (buf.size == 0) {
            return None
        }
        if (buf[0] != 42) { // '*'
            // 非数组帧：按行丢弃，避免卡死
            let idx = findCrlf(buf, 0)
            match (idx) {
                case Some(p) => return (ArrayList<String>(), p + 2)
                case None => return None
            }
        }
        let headerEnd = findCrlf(buf, 0)
        if (headerEnd.isNone()) {
            return None
        }
        let header = String.fromUtf8(sliceOf(buf, 1, headerEnd.getOrThrow()))
        let count = Int64.tryParse(header) ?? 0
        var pos = headerEnd.getOrThrow() + 2
        let args = ArrayList<String>()
        for (_ in 0..count) {
            if (pos >= buf.size || buf[pos] != 36) { // '$'
                return None
            }
            let elemEnd = findCrlf(buf, pos)
            if (elemEnd.isNone()) {
                return None
            }
            let lenText = String.fromUtf8(sliceOf(buf, pos + 1, elemEnd.getOrThrow()))
            let len = Int64.tryParse(lenText) ?? 0
            let dataStart = elemEnd.getOrThrow() + 2
            let dataEnd = dataStart + len
            if (dataEnd + 2 > buf.size) {
                return None
            }
            args.add(String.fromUtf8(sliceOf(buf, dataStart, dataEnd)))
            pos = dataEnd + 2
        }
        return (args, pos)
    }

    private func findCrlf(buf: ArrayList<Byte>, from: Int64): ?Int64 {
        var i = from
        while (i + 1 < buf.size) {
            if (buf[i] == 13 && buf[i + 1] == 10) {
                return Some(i)
            }
            i += 1
        }
        return None
    }

    private func sliceOf(buf: ArrayList<Byte>, from: Int64, to: Int64): Array<Byte> {
        let out = ArrayList<Byte>()
        for (i in from..to) {
            out.add(buf[i])
        }
        return out.toArray()
    }

    public func close(): Unit {
        synchronized(clientsMutex) {
            if (!running.load()) {
                return
            }
            running.store(false)
        }
        try {
            server.close()
        } catch (e: Exception) {
        }
        let snapshot = ArrayList<TcpSocket>()
        synchronized(clientsMutex) {
            for (c in clients) {
                snapshot.add(c)
            }
            clients.clear()
        }
        for (c in snapshot) {
            try {
                c.close()
            } catch (e: Exception) {
            }
        }
    }
}

/**
 * 测试用异步结果采集器：区分“未完成 / 返回 None / 抛异常”，超时时显式报错，
 * 避免用空串或固定 sleep 猜测后台线程状态。
 */
public class TestCollector<T> {
    private let mutex = Mutex()
    private var finished = false
    private var value: ?T = None
    private var failure: ?Exception = None

    public init() {}

    public func run(body: () -> T): Unit {
        spawn {
            try {
                let v = body()
                synchronized(mutex) {
                    value = Some(v)
                    finished = true
                }
            } catch (e: Exception) {
                synchronized(mutex) {
                    failure = Some(e)
                    finished = true
                }
            }
        }
    }

    public func await(timeout!: Duration = 2 * Duration.second): T {
        let deadline = MonoTime.now() + timeout
        while (true) {
            var done = false
            var err: ?Exception = None
            var v: ?T = None
            synchronized(mutex) {
                done = finished
                err = failure
                v = value
            }
            if (done) {
                if (let Some(e) <- err) {
                    throw e
                }
                match (v) {
                    case Some(x) => return x
                    case None => throw RedisErrorException("async task produced no value")
                }
            }
            if (MonoTime.now() >= deadline) {
                throw RedisErrorException("timeout waiting for async task result")
            }
            sleep(5 * Duration.millisecond)
        }
        throw RedisErrorException("unreachable")
    }
}

/** 按 tag 返回固定 GET/KEYS 结果的测试 handler（主从读分流用例共用）。 */
public func testHandlerByTag(tag: String, keysTag!: ?String = None): (String, ArrayList<String>) -> String {
    let kt = keysTag ?? tag
    return { c: String, _: ArrayList<String> =>
        if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
        else if (c == "PING") { "+PONG\r\n" }
        else if (c == "GET") { "$1\r\n" + tag + "\r\n" }
        else if (c == "SET") { "+OK\r\n" }
        else if (c == "KEYS") { "*1\r\n$1\r\n" + kt + "\r\n" }
        else { "+OK\r\n" }
    }
}
