package fountain::f_redis.resp

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import std.net.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** T6.1 Subscription：独立连接、确认与消息分离、超时返回 None 且不杀连接、关闭后返回 None。 */
@Test
public class Subscription_test {
    private func serve(script: String): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = script.unsafeBytes()
        spawn {
            try (client = server.accept()) {
                client.write(payload)
                let buf = Array<Byte>(256, repeat: 0)
                while (client.read(buf) > 0) {}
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
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n"
        let (server, port) = serve(script)
        let sub = Subscription(EndpointConfig("127.0.0.1", port))
        sub.subscribe(["ch"])
        // 服务端脚本发完即关连接：读线程遇 EOF 停止，next 返回 None 而非抛异常
        let m = sub.next(timeout: Some(2 * Duration.second))
        @Assert(true, m.isNone())
        sub.close()
        server.close()
    }
}
