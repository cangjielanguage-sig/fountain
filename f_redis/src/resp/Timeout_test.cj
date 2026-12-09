package fountain::f_redis.resp

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.ConnectionException
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Timeout_test {
    private func noArgs(): Array<String> {
        return Array<String>()
    }

    private func argv(): Array<String> {
        let a: Array<String> = ["k"]
        return a
    }

    private func serve(script: String): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let addr = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = script.unsafeBytes()
        spawn {
            try (client = server.accept()) {
                client.write(payload)
                let buf = Array<Byte>(256, repeat: 0)
                while (client.read(buf) > 0) {}
            }
        }
        return (server, addr)
    }

    @TestCase
    public func noReplyTimesOut(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        var timedOut = false
        try {
            r.execute("GET", argv(), timeout: 200 * Duration.millisecond)
        } catch (e: ConnectionException) {
            timedOut = true
        }
        @Assert(true, timedOut)
        @Assert(true, r.isClosed())
        server.close()
    }

    @TestCase
    public func halfFrameTimesOut(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n$5\r\nab")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        var timedOut = false
        try {
            r.execute("GET", argv(), timeout: 200 * Duration.millisecond)
        } catch (e: ConnectionException) {
            timedOut = true
        }
        @Assert(true, timedOut)
        @Assert(true, r.isClosed())
        server.close()
    }

    @TestCase
    public func noTimeoutStillWorks(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n+OK\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let reply = r.execute("PING", noArgs())
        if (let _: ReplySimple <- reply) {} else { @Fail("expected ReplySimple") }
        r.close()
        server.close()
    }
}
