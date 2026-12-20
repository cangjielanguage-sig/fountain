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
    public func internalBitmapCommandsForwardRawAndWrapPendingReply(): Unit {
        // 内部位图命令（BITCONVERT/BITROAROP）已改为照发原始命令并把回复装进 PendingReply
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n$2\r\nok\r\n")
        try {
            let r = c.bitconvert("k")
            @Assert(false, r.isError())
            @Assert(Some("ok"), r.text())
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func realReplyIsHeldAndReadable(): Unit {
        // PFDEBUG 返回类型仍未定型：命令照发，回复装进 PendingReply
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n$3\r\nfoo\r\n")
        try {
            let r = c.pfdebug("sub", "h")
            @Assert(false, r.isError())
            @Assert(Some("foo"), r.text())
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func nullReplyIsDistinguishable(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n$-1\r\n")
        try {
            let r = c.pfdebug("sub", "h")
            @Assert(true, r.isNull())
            @Assert(true, r.text().isNone())
        } finally {
            c.close()
            server.close()
        }
    }
}
