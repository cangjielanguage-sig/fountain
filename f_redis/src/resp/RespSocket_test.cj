package fountain::f_redis.resp

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException
import std.net.*
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class RespSocket_test {
    /** 起一个假服务端：接受连接后一次性写完整脚本，再读空直到对端关闭。 */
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
    public func resp3Handshake(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        @Assert(RespProtocol.Resp3, r.protocol())
        r.close()
        server.close()
    }

    @TestCase
    public func resp2FallbackHandshake(): Unit {
        let (server, port) = serve("-ERR unknown command 'HELLO'\r\n+OK\r\n+OK\r\n+PONG\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port, password: Some("p"), db: 1))
        @Assert(RespProtocol.Resp2, r.protocol())
        r.close()
        server.close()
    }

    @TestCase
    public func wrongPasswordFailsAndCloses(): Unit {
        let (server, port) = serve("-WRONGPASS invalid username-password pair\r\n")
        var failed = false
        try {
            let r = Resp(EndpointConfig("127.0.0.1", port, password: Some("bad")))
            r.close()
        } catch (e: RedisErrorException) {
            failed = true
        }
        @Assert(true, failed)
        server.close()
    }

    @TestCase
    public func executeAfterHandshake(): Unit {
        // HELLO 成功 → PING/PONG → 之后 GET 返回 $3 foo
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n$3\r\nfoo\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let argv: Array<String> = ["k"]
        let reply = r.execute("GET", argv)
        if (let b: ReplyBulk <- reply) {
            @Assert("foo", String.fromUtf8(b.bytes))
        } else {
            @Fail("expected ReplyBulk")
        }
        r.close()
        server.close()
    }
}
