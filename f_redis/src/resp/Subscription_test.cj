package fountain::f_redis.resp

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import std.collection.ArrayList
import std.net.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** T6.1 Subscription：独立连接、确认与消息分离、超时返回 None 且不杀连接、关闭后返回 None。 */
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
        }
    }
    func close(): Unit {
        server.close()
    }
}

/** 记录收到的每条请求的服务端（握手正常应答，不断开）。 */
class RecordingPeer {
    let server: TcpServerSocket
    let port: UInt16
    let requests = ArrayList<String>()

    init() {
        this.server = TcpServerSocket(bindAt: 0)
        this.server.bind()
        this.port = (this.server.localAddress as IPSocketAddress)?.port ?? 0
        let srv = this.server
        let reqs = this.requests
        spawn {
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
                        reqs.add(req)
                    }
                }
            }
        }
    }

    func close(): Unit {
        server.close()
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
            try (client = server.accept()) {
                client.write(payload)
                if (holdOpen) {
                    let buf = Array<Byte>(256, repeat: 0)
                    while (client.read(buf) > 0) {}
                }
                // holdOpen=false：写完脚本即关闭连接（模拟对端断开）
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
        sub.subscribe(["ch"])
        let m1 = sub.next(timeout: Some(2 * Duration.second))
        @Assert(true, m1.isSome())
        @Assert("subscribe", m1.getOrThrow().kind)
        @Assert("ch", m1.getOrThrow().channel)
        let m2 = sub.next(timeout: Some(2 * Duration.second))
        @Assert("message", m2.getOrThrow().kind)
        @Assert("ch", m2.getOrThrow().channel)
        @Assert("hi", m2.getOrThrow().payload)
        let m3 = sub.next(timeout: Some(2 * Duration.second))
        @Assert("pmessage", m3.getOrThrow().kind)
        @Assert(Some("ch*"), m3.getOrThrow().pattern)
        @Assert("hi", m2.getOrThrow().payload)
        @Assert("bye", m3.getOrThrow().payload)
        sub.close()
        server.close()
    }

    @TestCase
    public func timeoutReturnsNoneWithoutClosingConnection(): Unit {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n>3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$2\r\nhi\r\n"
        let (server, port) = serve(script)
        let sub = Subscription(EndpointConfig("127.0.0.1", port))
        sub.subscribe(["ch"])
        let m = sub.next(timeout: Some(2 * Duration.second))
        @Assert("hi", m.getOrThrow().payload)
        // 队列已空：超时返回 None，连接仍活着
        let none = sub.next(timeout: Some(30 * Duration.millisecond))
        @Assert(true, none.isNone())
        @Assert(false, sub.isClosed())
        sub.close()
        @Assert(true, sub.isClosed())
        @Assert(true, sub.next(timeout: Some(30 * Duration.millisecond)).isNone())
        server.close()
    }

    @TestCase
    public func peerCloseEndsSubscriptionWithNone(): Unit {
        let peer = MiniPeer()
        let sub = Subscription(EndpointConfig("127.0.0.1", peer.port))
        sub.subscribe(["ch"])
        // 对端在收到 SUBSCRIBE 后断开：读线程遇 EOF 停止，next 返回 None 而非抛异常
        let m = sub.next(timeout: Some(2 * Duration.second))
        @Assert(true, m.isNone())
        @Assert(true, sub.isClosed())
        sub.close()
        peer.close()
    }

    @TestCase
    public func closeUnsubscribesBeforeClosing(): Unit {
        let peer = RecordingPeer()
        let sub = Subscription(EndpointConfig("127.0.0.1", peer.port))
        sub.subscribe(["ch1"])
        sleep(80 * Duration.millisecond)
        sub.close()
        var seen = false
        for (_ in 0..40) {
            for (r in peer.requests) {
                if (r.contains("UNSUBSCRIBE") && r.contains("ch1")) {
                    seen = true
                }
            }
            if (seen) { break }
            sleep(25 * Duration.millisecond)
        }
        @Assert(true, seen)
        peer.close()
    }
}
