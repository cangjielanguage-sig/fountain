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

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.ConnectionException
import std.collection.ArrayList
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** 握手后等到收到 SUBSCRIBE 再断开的小服务端（模拟订阅建立后对端断线）。 */
class MiniPeer {
    let server: TcpServerSocket
    let port: UInt16
    init() {
        this.server = TcpServerSocket(bindAt: 0)
        this.server.bind()
        this.port = (this.server.localAddress as IPSocketAddress)?.port ?? 0
        let srv = this.server
        spawn {
            try {
                try (client = srv.accept()) {
                    let buf = Array<Byte>(512, repeat: 0)
                    while (true) {
                        let n = client.read(buf)
                        if (n <= 0) {
                            return
                        }
                        let req = String.fromUtf8(buf[0..n])
                        if (req.contains("HELLO")) {
                            client.write("%1\r\n+proto\r\n:3\r\n".unsafeBytes())
                        } else if (req.contains("PING")) {
                            client.write("+PONG\r\n".unsafeBytes())
                        } else if (req.contains("SUBSCRIBE")) {
                            return
                        }
                    }
                }
            } catch (e: Exception) {
            }
        }
    }
    func close(): Unit {
        try {
            server.close()
        } catch (e: Exception) {
        }
    }
}

/** 记录收到的每条请求的服务端（握手正常应答，不断开）；requests 访问加锁。 */
class RecordingPeer {
    let server: TcpServerSocket
    let port: UInt16
    private let mutex = Mutex()
    private let requests = ArrayList<String>()

    init() {
        this.server = TcpServerSocket(bindAt: 0)
        this.server.bind()
        this.port = (this.server.localAddress as IPSocketAddress)?.port ?? 0
        let srv = this.server
        let reqs = this.requests
        let mtx = this.mutex
        spawn {
            try {
                try (client = srv.accept()) {
                    let buf = Array<Byte>(512, repeat: 0)
                    while (true) {
                        let n = client.read(buf)
                        if (n <= 0) {
                            return
                        }
                        let req = String.fromUtf8(buf[0..n])
                        if (req.contains("HELLO")) {
                            client.write("%1\r\n+proto\r\n:3\r\n".unsafeBytes())
                        } else if (req.contains("PING")) {
                            client.write("+PONG\r\n".unsafeBytes())
                        } else {
                            synchronized(mtx) {
                                reqs.add(req)
                            }
                        }
                    }
                }
            } catch (e: Exception) {
            }
        }
    }

    func hasRequest(needle: String): Bool {
        synchronized(mutex) {
            for (r in requests) {
                if (r.contains(needle)) {
                    return true
                }
            }
        }
        return false
    }

    func requestCount(): Int64 {
        synchronized(mutex) {
            return requests.size
        }
    }

    func close(): Unit {
        try {
            server.close()
        } catch (e: Exception) {
        }
    }
}

@Test
public class Subscription_test {
    private func serve(script: String, holdOpen!: Bool = true): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = script.unsafeBytes()
        spawn {
            try {
                try (client = server.accept()) {
                    client.write(payload)
                    if (holdOpen) {
                        let buf = Array<Byte>(256, repeat: 0)
                        while (client.read(buf) > 0) {}
                    }
                }
            } catch (e: Exception) {
            }
        }
        return (server, port)
    }

    @TestCase
    public func subscribeConfirmationThenMessages(): Unit {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
            ">3\r\n$9\r\nsubscribe\r\n$2\r\nch\r\n:1\r\n" +
            ">3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$2\r\nhi\r\n" +
            ">4\r\n$8\r\npmessage\r\n$3\r\nch*\r\n$2\r\nch\r\n$3\r\nbye\r\n"
        let (server, port) = serve(script)
        let sub = Subscription(EndpointConfig("127.0.0.1", port))
        try {
            sub.subscribe(["ch"])
            let m1 = sub.next(timeout: Some(2 * Duration.second))
            @Assert(true, m1.isSome())
            @Assert("subscribe", m1.getOrThrow().kind)
            @Assert("ch", m1.getOrThrow().channel)
            let m2 = sub.next(timeout: Some(2 * Duration.second))
            @Assert(true, m2.isSome())
            @Assert("message", m2.getOrThrow().kind)
            @Assert("ch", m2.getOrThrow().channel)
            @Assert("hi", m2.getOrThrow().payloadText().getOrThrow())
            let m3 = sub.next(timeout: Some(2 * Duration.second))
            @Assert(true, m3.isSome())
            @Assert("pmessage", m3.getOrThrow().kind)
            @Assert(Some("ch*"), m3.getOrThrow().pattern)
            @Assert("bye", m3.getOrThrow().payloadText().getOrThrow())
        } finally {
            sub.close()
            server.close()
        }
    }

    @TestCase
    public func timeoutReturnsNoneWithoutClosingConnection(): Unit {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n>3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$2\r\nhi\r\n"
        let (server, port) = serve(script)
        let sub = Subscription(EndpointConfig("127.0.0.1", port))
        try {
            sub.subscribe(["ch"])
            let m = sub.next(timeout: Some(2 * Duration.second))
            @Assert(true, m.isSome())
            @Assert("hi", m.getOrThrow().payloadText().getOrThrow())
            // 队列已空：超时返回 None，连接仍活着
            let none = sub.next(timeout: Some(30 * Duration.millisecond))
            @Assert(true, none.isNone())
            @Assert(false, sub.isClosed())
            sub.close()
            @Assert(true, sub.isClosed())
            @Assert(true, sub.next(timeout: Some(30 * Duration.millisecond)).isNone())
        } finally {
            sub.close()
            server.close()
        }
    }

    @TestCase
    public func peerCloseEndsSubscriptionWithNone(): Unit {
        let peer = MiniPeer()
        var sub: ?Subscription = None
        try {
            let s = Subscription(EndpointConfig("127.0.0.1", peer.port))
            sub = Some(s)
            s.subscribe(["ch"])
            // 对端在收到 SUBSCRIBE 后断开：读线程遇 EOF 停止，next 返回 None 而非抛异常
            let m = s.next(timeout: Some(2 * Duration.second))
            @Assert(true, m.isNone())
            @Assert(true, s.isClosed())
        } finally {
            match (sub) {
                case Some(s) => s.close()
                case None => ()
            }
            peer.close()
        }
    }

    @TestCase
    public func closeUnsubscribesBeforeClosing(): Unit {
        let peer = RecordingPeer()
        let sub = Subscription(EndpointConfig("127.0.0.1", peer.port))
        try {
            sub.subscribe(["ch1"])
            var subscribed = false
            for (_ in 0..80) {
                if (peer.hasRequest("SUBSCRIBE")) {
                    subscribed = true
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert(true, subscribed)
            sub.close()
            var seen = false
            for (_ in 0..60) {
                if (peer.hasRequest("UNSUBSCRIBE") && peer.hasRequest("ch1")) {
                    seen = true
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert(true, seen)
        } finally {
            sub.close()
            peer.close()
        }
    }

    /** RESP2 回落连接上的订阅数组帧不得被静默丢弃。 */
    @TestCase
    public func resp2FallbackSubscriptionReceivesMessages(): Unit {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        spawn {
            try {
                try (client = server.accept()) {
                    client.write("-ERR unknown command 'HELLO'\r\n+PONG\r\n".unsafeBytes())
                    let buf = Array<Byte>(512, repeat: 0)
                    var pushed = false
                    while (true) {
                        let n = client.read(buf)
                        if (n <= 0) {
                            return
                        }
                        // RESP2 回落握手完成后收到 SUBSCRIBE，再推送数组帧
                        if (!pushed && String.fromUtf8(buf[0..n]).contains("SUBSCRIBE")) {
                            pushed = true
                            client.write(("*3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$2\r\nhi\r\n").unsafeBytes())
                        }
                    }
                }
            } catch (e: Exception) {
            }
        }
        let sub = Subscription(EndpointConfig("127.0.0.1", port))
        try {
            sub.subscribe(["ch"])
            let m = sub.next(timeout: Some(2 * Duration.second))
            @Assert(true, m.isSome())
            @Assert("message", m.getOrThrow().kind)
            @Assert("ch", m.getOrThrow().channel)
            @Assert("hi", m.getOrThrow().payloadText().getOrThrow())
        } finally {
            sub.close()
            server.close()
        }
    }

    /** 非 UTF-8 订阅负载不杀死读线程，payload 保持原始字节且 payloadText 返回 None。 */
    @TestCase
    public func nonUtf8PayloadKeepsReaderAliveAndBinarySafe(): Unit {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        spawn {
            try {
                try (client = server.accept()) {
                    client.write(("%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
                        ">3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$2\r\n").unsafeBytes())
                    let raw: Array<Byte> = [UInt8(0xFF), UInt8(0xFE)]
                    client.write(raw)
                    client.write("\r\n".unsafeBytes())
                    let buf = Array<Byte>(256, repeat: 0)
                    while (client.read(buf) > 0) {}
                }
            } catch (e: Exception) {
            }
        }
        let sub = Subscription(EndpointConfig("127.0.0.1", port))
        try {
            sub.subscribe(["ch"])
            let m = sub.next(timeout: Some(2 * Duration.second))
            @Assert(true, m.isSome())
            @Assert("message", m.getOrThrow().kind)
            @Assert(2, m.getOrThrow().payload.size)
            @Assert(UInt8(0xFF), m.getOrThrow().payload[0])
            @Assert(true, m.getOrThrow().payloadText().isNone())
            @Assert(false, sub.isStopped())
            @Assert(false, sub.isClosed())
        } finally {
            sub.close()
            server.close()
        }
    }

    /** W8：订阅队列达到上限后丢弃最旧消息并累计丢弃计数。 */
    @TestCase
    public func queueLimitDropsOldestAndCounts(): Unit {
        let chunks = ArrayList<String>()
        chunks.add("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        let frame = ">3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$2\r\nhi\r\n"
        let total = SUBSCRIPTION_QUEUE_LIMIT + 16
        for (_ in 0..total) {
            chunks.add(frame)
        }
        let script = String.join(chunks.toArray(), delimiter: "")
        let (server, port) = serve(script)
        let sub = Subscription(EndpointConfig("127.0.0.1", port))
        try {
            sub.subscribe(["ch"])
            var dropped = false
            for (_ in 0..400) {
                if (sub.droppedCount() >= 16) {
                    dropped = true
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert(true, dropped)
            @Assert(16, sub.droppedCount())
            let m = sub.next(timeout: Some(1 * Duration.second))
            @Assert(true, m.isSome())
            @Assert("message", m.getOrThrow().kind)
        } finally {
            sub.close()
            server.close()
        }
    }

    /** W8：并发订阅/退订与 close 不崩溃，关闭后连接态一致且拒绝新订阅。 */
    @TestCase
    public func concurrentSubscribeAndCloseIsSafe(): Unit {
        let peer = RecordingPeer()
        let sub = Subscription(EndpointConfig("127.0.0.1", peer.port))
        try {
            sub.subscribe(["base"])
            var ready = false
            for (_ in 0..80) {
                if (peer.hasRequest("SUBSCRIBE")) {
                    ready = true
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert(true, ready)
            let done = AtomicInt64(0)
            for (i in 0..6) {
                let idx = i
                spawn {
                    try {
                        if (idx == 0) {
                            sub.close()
                        } else if (idx % 2 == 0) {
                            sub.subscribe(["c" + idx.toString()])
                        } else {
                            sub.unsubscribe(["base"])
                        }
                    } catch (e: Exception) {
                        // 关闭后写入抛 ConnectionException 属预期
                    }
                    done.fetchAdd(1)
                }
            }
            var waited = 0
            while (done.load() < 6 && waited < 400) {
                sleep(5 * Duration.millisecond)
                waited += 1
            }
            @Assert(6, done.load())
            @Assert(true, sub.isClosed())
            var rejected = false
            try {
                sub.subscribe(["after"])
            } catch (e: ConnectionException) {
                rejected = true
            }
            @Assert(true, rejected)
            @Assert(true, peer.requestCount() >= 1)
        } finally {
            sub.close()
            peer.close()
        }
    }
}
