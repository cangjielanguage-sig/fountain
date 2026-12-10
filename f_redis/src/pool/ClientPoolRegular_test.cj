package fountain::f_redis.pool

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.PoolExhaustedException
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class ClientPoolRegular_test {
    /** 假服务端：循环 accept，每个连接先写脚本（握手 + 一条回复）再读到关闭。 */
    private func serveLoop(script: String, accepts: Int64): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let addr = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = script.unsafeBytes()
        spawn {
            for (_ in 0..accepts) {
                try (client = server.accept()) {
                    client.write(payload)
                    let buf = Array<Byte>(256, repeat: 0)
                    while (client.read(buf) > 0) {}
                }
            }
        }
        return (server, addr)
    }

    private func pool(port: UInt16): ClientPool {
        // 关键：给命令层设超时，否则服务端不再接受连接时握手读会永久阻塞
        return ClientPool.regular(EndpointConfig("127.0.0.1", port), initSize: 1, minSize: 1, maxSize: 1,
                          borrowTimeout: 500 * Duration.millisecond,
                          commandTimeout: Some(1 * Duration.second))
    }

    @TestCase
    public func borrowAndReuseConnection(): Unit {
        let (server, port) = serveLoop("%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n$1\r\nv\r\n+PONG\r\n$1\r\nv\r\n", 8)
        let p = pool(port)
        let c1 = p.borrowRaw()
        @Assert(Some("v"), c1.get("k"))
        p.releaseClient(c1)
        let c2 = p.borrowRaw()
        @Assert(Some("v"), c2.get("k"))
        p.releaseClient(c2)
        p.close()
        server.close()
    }

    @TestCase
    public func closedPoolIsClosed(): Unit {
        let (server, port) = serveLoop("%1\r\n+proto\r\n:3\r\n+PONG\r\n", 8)
        let p = pool(port)
        @Assert(false, p.isClosed())
        p.close()
        @Assert(true, p.isClosed())
        server.close()
    }

    @TestCase
    public func borrowFromClosedPoolFailsFast(): Unit {
        let (server, port) = serveLoop("%1\r\n+proto\r\n:3\r\n+PONG\r\n", 8)
        let p = pool(port)
        p.close()
        var failed = false
        try {
            p.borrowRaw()
        } catch (e: PoolExhaustedException) {
            failed = true
        }
        @Assert(true, failed)
        server.close()
    }
}
