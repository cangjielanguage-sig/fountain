/*
Copyright (c) 2026 WuJingrun（吴京润）

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
 */
package fountain::f_redis.resp

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{ConnectionException, RedisErrorException}
import std.collection.ArrayList
import std.net.*
import std.sync.*
import std.time.*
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
        try {
            @Assert(RespProtocol.Resp3, r.protocol())
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func resp2FallbackHandshake(): Unit {
        let (server, port) = serve("-ERR unknown command 'HELLO'\r\n+OK\r\n+OK\r\n+PONG\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port, password: Some("p"), db: 1))
        try {
            @Assert(RespProtocol.Resp2, r.protocol())
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func wrongPasswordFailsAndCloses(): Unit {
        let (server, port) = serve("-WRONGPASS invalid username-password pair\r\n")
        var failed = false
        try {
            var probe: ?Resp = None
            try {
                let r = Resp(EndpointConfig("127.0.0.1", port, password: Some("bad")))
                probe = Some(r)
            } catch (e: RedisErrorException) {
                failed = true
            } finally {
                match (probe) {
                    case Some(r) => r.close()
                    case None => ()
                }
            }
            @Assert(true, failed)
        } finally {
            server.close()
        }
    }

    /** 写失败/对端断连后 `close()` 幂等且后续使用抛连接关闭异常。 */
    @TestCase
    public func peerCloseThenCloseIsIdempotent(): Unit {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = "%1\r\n+proto\r\n:3\r\n+PONG\r\n".unsafeBytes()
        spawn {
            try {
                try (client = server.accept()) {
                    client.write(payload)
                    // 等到 GET 命令到达后直接断开（不回复），触发读/写失败路径
                    let buf = Array<Byte>(256, repeat: 0)
                    let seen = ArrayList<Byte>()
                    while (true) {
                        let n = client.read(buf)
                        if (n <= 0) {
                            return
                        }
                        for (i in 0..n) {
                            seen.add(buf[i])
                        }
                        if (String.fromUtf8(seen.toArray()).contains("GET")) {
                            return
                        }
                    }
                }
            } catch (e: Exception) {
            }
        }
        let r = Resp(EndpointConfig("127.0.0.1", port, connectTimeout: 1 * Duration.second))
        let argv: Array<String> = ["k"]
        try {
            // 服务端写完握手即关连接：写/读失败路径都应关闭 socket 并置终态
            var failed = false
            try {
                let _ = r.execute("GET", argv, timeout: 500 * Duration.millisecond)
            } catch (e: ConnectionException) {
                failed = true
            }
            @Assert(true, failed)
            @Assert(true, r.isClosed())
            // close 幂等：重复调用不抛异常
            r.close()
            r.close()
            @Assert(true, r.isClosed())
            var rejected = false
            try {
                let _ = r.execute("GET", argv)
            } catch (e: ConnectionException) {
                rejected = true
            }
            @Assert(true, rejected)
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func executeAfterHandshake(): Unit {
        // HELLO 成功 → PING/PONG → 之后 GET 返回 $3 foo
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n$3\r\nfoo\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let argv: Array<String> = ["k"]
        try {
            let reply = r.execute("GET", argv)
            if (let b: ReplyBulk <- reply) {
                @Assert("foo", String.fromUtf8(b.bytes))
            } else {
                @Fail("expected ReplyBulk")
            }
        } finally {
            r.close()
            server.close()
        }
    }

    /** T8.5：协议解析中途失败后连接关闭，再次 execute 抛 ConnectionException。 */
    @TestCase
    public func protocolErrorClosesConnectionAndRejectsReuse(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\nQ1\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port, connectTimeout: 1 * Duration.second))
        let argv: Array<String> = ["k"]
        try {
            var protocolError = false
            try {
                let _ = r.execute("GET", argv)
            } catch (e: RedisErrorException) {
                protocolError = true
            }
            @Assert(true, protocolError)
            @Assert(true, r.isClosed())
            var rejected = false
            try {
                let _ = r.execute("GET", argv)
            } catch (e: ConnectionException) {
                rejected = true
            }
            @Assert(true, rejected)
        } finally {
            r.close()
            server.close()
        }
    }
}
