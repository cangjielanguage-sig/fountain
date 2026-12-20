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
package fountain::f_redis.client

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{ConnectionException, RedisErrorException}
import fountain::f_redis.resp.Resp
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** 失败即抛：服务端错误帧立即转 `RedisErrorException`，客户端不做任何重试。 */
@Test
public class ErrorPropagation_test {
    /**
     * 假服务端：先完成成功握手（HELLO 回复 + PONG），再发送指定命令的错误帧/静默。
     * 返回 `(client, server, accepted)`，调用方需在 `finally` 中关闭 `client` 与 `server`。
     */
    private func open(script: String, accepted: AtomicInt64): (SingleClient, TcpServerSocket) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = script.unsafeBytes()
        spawn {
            for (_ in 0..4) {
                try (client = server.accept()) {
                    accepted.fetchAdd(1)
                    client.write(payload)
                    let buf = Array<Byte>(256, repeat: 0)
                    while (client.read(buf) > 0) {}
                } catch (e: Exception) {
                    return
                }
            }
        }
        let c = SingleClient(Resp(EndpointConfig("127.0.0.1", port, connectTimeout: 1 * Duration.second)),
                             timeout: Some(300 * Duration.millisecond))
        return (c, server)
    }

    @TestCase
    public func serverErrorThrowsImmediately(): Unit {
        let accepted = AtomicInt64(0)
        // 握手成功（HELLO map + PONG），随后 GET 收到错误帧
        let (c, server) = open("%1\r\n+proto\r\n:3\r\n+PONG\r\n-WRONGTYPE bad\r\n", accepted)
        try {
            var thrown = false
            var message = ""
            try {
                let _ = c.get("k")
            } catch (e: RedisErrorException) {
                thrown = true
                message = e.message
            }
            @Assert(true, thrown)
            @Assert("WRONGTYPE bad", message)
            // 不重试：只建立过一次连接
            @Assert(1, accepted.load())
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func movedAlsoThrowsImmediately(): Unit {
        let accepted = AtomicInt64(0)
        let (c, server) = open("%1\r\n+proto\r\n:3\r\n+PONG\r\n-MOVED 1234 127.0.0.1:7000\r\n", accepted)
        try {
            var thrown = false
            var message = ""
            try {
                let _ = c.get("k")
            } catch (e: RedisErrorException) {
                thrown = true
                message = e.message
            }
            @Assert(true, thrown)
            @Assert(true, message.startsWith("MOVED"))
            @Assert(1, accepted.load())
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func writeTimeoutThrowsWithoutRetry(): Unit {
        let accepted = AtomicInt64(0)
        // 握手成功但 SET 不回包 → 读超时关连接，不重试
        let (c, server) = open("%1\r\n+proto\r\n:3\r\n+PONG\r\n", accepted)
        try {
            var thrown = false
            try {
                c.set("k", "v")
            } catch (e: ConnectionException) {
                thrown = true
            }
            @Assert(true, thrown)
            @Assert(1, accepted.load())
            @Assert(true, c.isClosed())
        } finally {
            c.close()
            server.close()
        }
    }
}
