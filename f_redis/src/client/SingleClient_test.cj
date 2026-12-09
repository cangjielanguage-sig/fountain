package fountain::f_redis.client

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.ConnectionException
import fountain::f_redis.resp.Resp
import std.net.*
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class SingleClient_test {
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

    private func openClient(script: String): (SingleClient, TcpServerSocket) {
        let (server, port) = serve(script)
        let resp = Resp(EndpointConfig("127.0.0.1", port))
        return (SingleClient(resp), server)
    }

    @TestCase
    public func getReturnsString(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n$3\r\nfoo\r\n")
        @Assert(Some("foo"), c.get("k"))
        c.close()
        server.close()
    }

    @TestCase
    public func setReturnsTrue(): Unit {
        // SET 带 EX 60：假服务端只回 OK，这里验证返回转换与令牌拼装不崩
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n+OK\r\n")
        @Assert(true, c.set("k", "v", exSeconds: Some(60)))
        c.close()
        server.close()
    }

    @TestCase
    public func zcardReturnsInt(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n:5\r\n")
        @Assert(5, c.zcard("z"))
        c.close()
        server.close()
    }

    @TestCase
    public func closedClientRejectsCommands(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        c.close()
        @Assert(true, c.isClosed())
        var failed = false
        try {
            c.get("k")
        } catch (e: ConnectionException) {
            failed = true
        }
        @Assert(true, failed)
        server.close()
    }
}
