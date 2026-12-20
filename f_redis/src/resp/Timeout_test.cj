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
import fountain::f_redis.exception.ConnectionException
import std.collection.ArrayList
import std.net.*
import std.runtime.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Timeout_test {
    private func noArgs(): Array<String> {
        return Array<String>()
    }

    private func argv(): Array<String> {
        let a: Array<String> = ["k"]
        return a
    }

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
    public func noReplyTimesOut(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        try {
            var timedOut = false
            try {
                r.execute("GET", argv(), timeout: 200 * Duration.millisecond)
            } catch (e: ConnectionException) {
                timedOut = true
            }
            @Assert(true, timedOut)
            @Assert(true, r.isClosed())
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func halfFrameTimesOut(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n$5\r\nab")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        try {
            var timedOut = false
            try {
                r.execute("GET", argv(), timeout: 200 * Duration.millisecond)
            } catch (e: ConnectionException) {
                timedOut = true
            }
            @Assert(true, timedOut)
            @Assert(true, r.isClosed())
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func noTimeoutStillWorks(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n+OK\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        try {
            let reply = r.execute("PING", noArgs())
            if (let _: ReplySimple <- reply) {} else { @Fail("expected ReplySimple") }
        } finally {
            r.close()
            server.close()
        }
    }

    /** W8：大量带超时命令成功返回后不得残留休眠看门狗线程（线程数不随命令数线性增长）。 */
    @TestCase
    public func timedCommandsDoNotGrowThreadCount(): Unit {
        let parts = ArrayList<String>()
        parts.add("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        for (_ in 0..200) {
            parts.add("+OK\r\n")
        }
        let (server, port) = serve(String.join(parts.toArray(), delimiter: ""))
        let r = Resp(EndpointConfig("127.0.0.1", port))
        try {
            let before = getThreadCount()
            for (_ in 0..200) {
                let reply = r.execute("PING", noArgs(), timeout: 30 * Duration.second)
                if (let _: ReplySimple <- reply) {} else { @Fail("expected ReplySimple") }
            }
            let after = getThreadCount()
            @Assert(true, after - before < 64)
        } finally {
            r.close()
            server.close()
        }
    }
}
