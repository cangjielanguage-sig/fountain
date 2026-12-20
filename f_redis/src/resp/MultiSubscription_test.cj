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
import fountain::f_base.BaseException
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.RedisErrorException
import std.net.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** T6.2 多节点订阅：每节点一条订阅、消息聚合；任一节点断开 → 整体关闭。 */
/** 可编程迷你服务端：读命令、按命令应答；`dropOnSubscribe` 时读到 SUBSCRIBE 直接断开。 */
private class Mini {
    let server: TcpServerSocket
    let port: UInt16
    init(dropOnSubscribe: Bool) {
        this.server = TcpServerSocket(bindAt: 0)
        this.server.bind()
        this.port = (this.server.localAddress as IPSocketAddress)?.port ?? 0
        let srv = this.server
        spawn {
            try (client = srv.accept()) {
                let buf = Array<Byte>(512, repeat: 0)
                while (true) {
                    let n = client.read(buf)
                    if (n <= 0) {
                        return
                    }
                    let req = String.fromUtf8(buf[0..n])
                    if (req.contains("HELLO")) {
                        client.write("%1\r\n+proto\r\n:3\r\n".unsafeBytes())
                    } else if (req.contains("PING")) {
                        client.write("+PONG\r\n".unsafeBytes())
                    } else if (req.contains("SUBSCRIBE")) {
                        if (dropOnSubscribe) {
                            return   // 断开
                        }
                        client.write(">3\r\n$9\r\nsubscribe\r\n$2\r\nch\r\n:1\r\n".unsafeBytes())
                    }
                }
            }
        }
    }
    func close(): Unit {
        server.close()
    }
}


@Test
public class MultiSubscription_test {
    private func serve(script: String, holdOpen!: Bool = true): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = script.unsafeBytes()
        spawn {
            try (client = server.accept()) {
                client.write(payload)
                if (holdOpen) {
                    let buf = Array<Byte>(256, repeat: 0)
                    while (client.read(buf) > 0) {}
                }
                // holdOpen=false：写完脚本即关闭连接（模拟对端断开）
            }
        }
        return (server, port)
    }

    @TestCase
    public func aggregatesMessagesFromAllNodes(): Unit {
        let a = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
            ">3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$1\r\nA\r\n")
        let b = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
            ">3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$1\r\nB\r\n")
        let multi = MultiSubscription([EndpointConfig("127.0.0.1", a[1]), EndpointConfig("127.0.0.1", b[1])])
        multi.subscribe(["ch"])
        var payloads = ""
        for (_ in 0..2) {
            let m = multi.next(timeout: Some(2 * Duration.second))
            @Assert(true, m.isSome())
            @Assert("message", m.getOrThrow().kind)
            payloads += m.getOrThrow().payloadText().getOrThrow()
        }
        @Assert(true, payloads == "AB" || payloads == "BA")
        @Assert(false, multi.isClosed())
        multi.close()
        @Assert(true, multi.isClosed())
        @Assert(true, multi.next(timeout: Some(30 * Duration.millisecond)).isNone())
        a[0].close()
        b[0].close()
    }

    @TestCase
    public func anyNodeDisconnectClosesWhole(): Unit {
        let good = Mini(false)
        let dropping = Mini(true)   // 收到 SUBSCRIBE 就断开
        let multi = MultiSubscription([EndpointConfig("127.0.0.1", good.port),
                                       EndpointConfig("127.0.0.1", dropping.port)])
        multi.subscribe(["ch"])
        // 断开节点的 pump 结束 → 整体关闭；先取到的可能是 good 的 subscribe 确认，最终必为 None
        var sawNone = false
        for (_ in 0..6) {
            let m = multi.next(timeout: Some(2 * Duration.second))
            if (m.isNone()) {
                sawNone = true
                break
            }
        }
        @Assert(true, sawNone)
        @Assert(true, multi.isClosed())
        good.close()
        dropping.close()
    }

    @TestCase
    public func emptyNodesRejectedAsModuleException(): Unit {
        let empty: Array<EndpointConfig> = []
        var hit = false
        var message = ""
        try {
            let _m = MultiSubscription(empty)
        } catch (e: RedisErrorException) {
            hit = true
            message = e.message
        }
        @Assert(true, hit)
        @Assert(true, message.contains("at least one node"))
        var baseHit = false
        try {
            let _m = MultiSubscription(empty)
        } catch (e: BaseException) {
            baseHit = true
        }
        @Assert(true, baseHit)
    }

    /** V5：聚合队列有界，满后丢弃最旧消息并通过 droppedCount() 可观测。 */
    @TestCase
    public func boundedQueueDropsOldestAndCounts(): Unit {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        spawn {
            try (client = server.accept()) {
                let buf = Array<Byte>(1024, repeat: 0)
                var sent = false
                while (true) {
                    let n = client.read(buf)
                    if (n <= 0) { return }
                    let req = String.fromUtf8(buf[0..n])
                    if (req.contains("HELLO")) {
                        client.write("%1\r\n+proto\r\n:3\r\n".unsafeBytes())
                    } else if (req.contains("PING")) {
                        client.write("+PONG\r\n".unsafeBytes())
                    } else if (req.contains("SUBSCRIBE") && !sent) {
                        sent = true
                        client.write(">3\r\n$9\r\nsubscribe\r\n$2\r\nch\r\n:1\r\n".unsafeBytes())
                        for (_ in 0..104) {
                            var batch = ""
                            for (_ in 0..100) {
                                batch += ">3\r\n$7\r\nmessage\r\n$2\r\nch\r\n$1\r\nx\r\n"
                            }
                            client.write(batch.unsafeBytes())
                            sleep(5 * Duration.millisecond)
                        }
                    }
                }
            }
        }
        let multi = MultiSubscription([EndpointConfig("127.0.0.1", port)])
        try {
            multi.subscribe(["ch"])
            var dropped: Int64 = 0
            for (_ in 0..200) {
                dropped = multi.droppedCount()
                if (dropped > 0) { break }
                sleep(25 * Duration.millisecond)
            }
            @Assert(true, dropped > 0)
        } finally {
            multi.close()
            server.close()
        }
    }
}
