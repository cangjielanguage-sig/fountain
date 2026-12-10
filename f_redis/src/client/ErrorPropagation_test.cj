package fountain::f_redis.client

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.Resp
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** 失败即抛：服务端错误帧立即转 `RedisErrorException`，客户端不做任何重试。 */
@Test
public class ErrorPropagation_test {
    private func open(script: String, accepts: Int64, accepted: AtomicInt64): (SingleClient, TcpServerSocket) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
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
        let c = SingleClient(Resp(EndpointConfig("127.0.0.1", port, connectTimeout: 1 * Duration.second)),
                             timeout: Some(1 * Duration.second))
        return (c, server)
    }

    @TestCase
    public func serverErrorThrowsImmediately(): Unit {
        let accepted = AtomicInt64(0)
        var message = ""
        var thrown = false
        var holder: ?SingleClient = None
        try {
            let (c, _) = open("%1\r\n+proto\r\n:3\r\n-WRONGTYPE bad\r\n", 4, accepted)
            holder = Some(c)
            c.get("k")
        } catch (e: Exception) {
            thrown = true
            message = e.message
        }
        @Assert(true, thrown)
        @Assert("WRONGTYPE bad", message)
        // 不重试：只建立过一次连接、只发过一条命令
        @Assert(1, accepted.load())
        match (holder) {
            case Some(c) => c.close()
            case None => ()
        }
    }

    @TestCase
    public func movedAlsoThrowsImmediately(): Unit {
        let accepted = AtomicInt64(0)
        var message = ""
        var thrown = false
        var holder: ?SingleClient = None
        try {
            let (c, _) = open("%1\r\n+proto\r\n:3\r\n-MOVED 1234 127.0.0.1:7000\r\n", 4, accepted)
            holder = Some(c)
            c.get("k")
        } catch (e: Exception) {
            thrown = true
            message = e.message
        }
        @Assert(true, thrown)
        @Assert(true, message.startsWith("MOVED"))
        @Assert(1, accepted.load())
        match (holder) {
            case Some(c) => c.close()
            case None => ()
        }
    }

    @TestCase
    public func writeTimeoutThrowsWithoutRetry(): Unit {
        let accepted = AtomicInt64(0)
        var thrown = false
        var holder: ?SingleClient = None
        try {
            let (c, _) = open("%1\r\n+proto\r\n:3\r\n", 4, accepted)
            holder = Some(c)
            c.set("k", "v")
        } catch (e: Exception) {
            thrown = true
        }
        @Assert(true, thrown)
        @Assert(1, accepted.load())
        match (holder) {
            case Some(c) => c.close()
            case None => ()
        }
    }
}
