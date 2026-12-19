package fountain::f_redis.client

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.value.PendingReply
import fountain::f_redis.resp.Resp
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class PendingReply_test {
    private func openClient(script: String): (SingleClient, TcpServerSocket) {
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
        let resp = Resp(EndpointConfig("127.0.0.1", addr, connectTimeout: 1 * Duration.second))
        return (SingleClient(resp, timeout: Some(1 * Duration.second)), server)
    }

    @TestCase
    public func unsupportedAssemblyReturnsErrorValue(): Unit {
        // BITCONVERT 的参数拼装尚未支持：不发命令，返回带原因的错误值（不再抛异常）
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        let r = c.bitconvert("k")
        @Assert(true, r.isError())
        match (r.errorMessage()) {
            case Some(m) => @Assert(true, m.contains("T5.1b3"))
            case None => @Fail("错误值应带原因")
        }
        c.close()
        server.close()
    }

    @TestCase
    public func realReplyIsHeldAndReadable(): Unit {
        // PFDEBUG 返回类型仍未定型：命令照发，回复装进 PendingReply
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n$3\r\nfoo\r\n")
        let r = c.pfdebug("sub", "h")
        @Assert(false, r.isError())
        @Assert(Some("foo"), r.text())
        c.close()
        server.close()
    }

    @TestCase
    public func nullReplyIsDistinguishable(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n$-1\r\n")
        let r = c.pfdebug("sub", "h")
        @Assert(true, r.isNull())
        @Assert(true, r.text().isNone())
        c.close()
        server.close()
    }
}
