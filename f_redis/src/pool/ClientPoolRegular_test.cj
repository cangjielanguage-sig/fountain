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
package fountain::f_redis.pool

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{ConnectionException, PoolExhaustedException}
import fountain::f_redis.resp.PushFrame
import std.collection.ArrayList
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
        try {
            let c1 = p.borrowRaw()
            @Assert(Some("v"), c1.get("k"))
            p.releaseClient(c1)
            let c2 = p.borrowRaw()
            @Assert(Some("v"), c2.get("k"))
            p.releaseClient(c2)
        } finally {
            p.close()
            server.close()
        }
    }

    @TestCase
    public func closedPoolIsClosed(): Unit {
        let (server, port) = serveLoop("%1\r\n+proto\r\n:3\r\n+PONG\r\n", 8)
        let p = pool(port)
        try {
            @Assert(false, p.isClosed())
            p.close()
            @Assert(true, p.isClosed())
        } finally {
            p.close()
            server.close()
        }
    }

    @TestCase
    public func borrowFromClosedPoolFailsFast(): Unit {
        let (server, port) = serveLoop("%1\r\n+proto\r\n:3\r\n+PONG\r\n", 8)
        let p = pool(port)
        try {
            p.close()
            var failed = false
            try {
                p.borrowRaw()
            } catch (e: ConnectionException) {
                failed = true
            }
            @Assert(true, failed)
        } finally {
            p.close()
            server.close()
        }
    }

    /** 规格「单节点并发」：多线程并发借还，连接不共享且并发数/常驻连接数不超过 maxSize。 */
    @TestCase
    public func concurrentBorrowsStayWithinMaxSize(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$1\r\nv\r\n" }
            else { "+OK\r\n" }
        })
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 2, borrowTimeout: 500 * Duration.millisecond,
                                   commandTimeout: Some(1 * Duration.second), checkOnBorrowing: false)
        try {
            let active = AtomicInt64(0)
            let violations = AtomicInt64(0)
            let failures = AtomicInt64(0)
            let done = AtomicInt64(0)
            for (_ in 0..4) {
                spawn {
                    for (_ in 0..4) {
                        try {
                            let c = p.borrowRaw()
                            let now = active.fetchAdd(1) + 1
                            if (now > 2) {
                                violations.fetchAdd(1)
                            }
                            let v = c.get("k")
                            if (v != Some("v")) {
                                failures.fetchAdd(1)
                            }
                            sleep(20 * Duration.millisecond)
                            active.fetchSub(1)
                            p.releaseClient(c)
                        } catch (e: Exception) {
                            failures.fetchAdd(1)
                        }
                    }
                    done.fetchAdd(1)
                }
            }
            for (_ in 0..400) {
                if (done.load() == 4) {
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert(4, done.load())
            @Assert(0, violations.load())
            @Assert(0, failures.load())
            @Assert(true, fake.accepted.load() <= 2)
        } finally {
            p.close()
            fake.close()
        }
    }

    /** W7：池入口推送分发——无回调计数、注册后转发（含 CLIENT TRACKING 失效推送）。 */
    @TestCase
    public func clientTrackingPushDispatchWiresAndCountsDropped(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "CLIENT") {
                "+OK\r\n"
            } else if (c == "GET") {
                ">2\r\n$10\r\ninvalidate\r\n$1\r\nk\r\n$1\r\nv\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let p = ClientPool.regular(EndpointConfig("127.0.0.1", fake.port), initSize: 0, minSize: 0,
                                   maxSize: 1, commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false)
        try {
            let _ = p.rawExecute("CLIENT", ["TRACKING", "ON"])
            @Assert(Some("v"), p.get("k"))
            @Assert(1, p.droppedPushCount())
            let frames = ArrayList<Int64>()
            p.onPush({ f: PushFrame => frames.add(f.items.size) })
            @Assert(Some("v"), p.get("k"))
            @Assert(1, frames.size)
            @Assert(2, frames[0])
            @Assert(1, p.droppedPushCount())
        } finally {
            p.close()
            fake.close()
        }
    }
}
