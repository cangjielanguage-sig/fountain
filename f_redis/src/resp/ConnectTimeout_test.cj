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
public class ConnectTimeout_test {
    /** 假服务端：接受连接但一个字节都不写（握手永远等不到回复）。 */
    private func silentServer(): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let addr = (server.localAddress as IPSocketAddress)?.port ?? 0
        spawn {
            try (client = server.accept()) {
                let buf = Array<Byte>(64, repeat: 0)
                while (client.read(buf) > 0) {}
            }
        }
        return (server, addr)
    }

    @TestCase
    public func handshakeTimesOutOnSilentServer(): Unit {
        let (server, port) = silentServer()
        let start = MonoTime.now()
        var failed = false
        try {
            let r = Resp(EndpointConfig("127.0.0.1", port, connectTimeout: 300 * Duration.millisecond))
            r.close()
        } catch (e: ConnectionException) {
            failed = true
        }
        let elapsed = MonoTime.now() - start
        @Assert(true, failed)
        // 必须在远小于默认 3s 的时间内失败，不能永久挂住
        @Assert(true, elapsed < 2 * Duration.second)
        server.close()
    }

    @TestCase
    public func normalHandshakeStillWorks(): Unit {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = "%1\r\n+proto\r\n:3\r\n+PONG\r\n".unsafeBytes()
        spawn {
            try (client = server.accept()) {
                client.write(payload)
                let buf = Array<Byte>(64, repeat: 0)
                while (client.read(buf) > 0) {}
            }
        }
        let r = Resp(EndpointConfig("127.0.0.1", port, connectTimeout: 1 * Duration.second))
        @Assert(RespProtocol.Resp3, r.protocol())
        r.close()
        server.close()
    }
}
