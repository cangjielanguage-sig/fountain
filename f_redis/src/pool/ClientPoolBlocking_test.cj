package fountain::f_redis.pool

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class ClientPoolBlocking_test {
    /** 假服务端：循环 accept 并计数，每个连接写脚本后读到关闭。 */
    private func serveCounted(script: String, accepts: Int64, accepted: AtomicInt64): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let addr = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = script.unsafeBytes()
        spawn {
            for (_ in 0..accepts) {
                try (client = server.accept()) {
                    accepted.fetchAdd(1)
                    client.write(payload)
                    let buf = Array<Byte>(256, repeat: 0)
                    while (client.read(buf) > 0) {}
                }
            }
        }
        return (server, addr)
    }

    @TestCase
    public func blockingPoolDoesNotPrewarm(): Unit {
        let accepted = AtomicInt64(0)
        let (server, port) = serveCounted("%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n$1\r\nv\r\n", 4, accepted)
        let p = ClientPool.blocking(EndpointConfig("127.0.0.1", port), borrowTimeout: 500 * Duration.millisecond,
                      commandTimeout: Some(1 * Duration.second))
        // 空闲不留连接：构建后不应有任何连接建立
        sleep(200 * Duration.millisecond)
        @Assert(0, accepted.load())
        let c = p.borrow()
        @Assert(1, accepted.load())
        @Assert(Some("v"), c.get("k"))
        p.release(c)
        p.close()
        server.close()
    }

    @TestCase
    public func blockIngPoolRejectsAfterClose(): Unit {
        let accepted = AtomicInt64(0)
        let (server, port) = serveCounted("%1\r\n+proto\r\n:3\r\n+PONG\r\n", 2, accepted)
        let p = ClientPool.blocking(EndpointConfig("127.0.0.1", port), borrowTimeout: 500 * Duration.millisecond,
                      commandTimeout: Some(1 * Duration.second))
        p.close()
        var failed = false
        try {
            p.borrow()
        } catch (e: Exception) {
            failed = true
        }
        @Assert(true, failed)
        server.close()
    }
}
