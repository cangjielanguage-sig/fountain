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
import std.net.*
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Pipeline_test {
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

    private func pair(command: String, args: Array<String>): (String, Array<String>) {
        return (command, args)
    }

    @TestCase
    public func repliesComeBackInOrder(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n+OK\r\n:1\r\n$2\r\nab\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let cmds: Array<(String, Array<String>)> = [
            pair("SET", ["k", "v"]), pair("INCR", ["k"]), pair("GET", ["k"])
        ]
        try {
            let replies = r.pipeline(cmds)
            @Assert(3, replies.size)
            if (let _: ReplySimple <- replies[0]) {} else { @Fail("第 1 条应为简单串") }
            if (let i: ReplyInteger <- replies[1]) {
                @Assert(1, i.value)
            } else {
                @Fail("第 2 条应为整数")
            }
            if (let b: ReplyBulk <- replies[2]) {
                @Assert("ab", String.fromUtf8(b.bytes))
            } else {
                @Fail("第 3 条应为批量串")
            }
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func errorInMiddleThrows(): Unit {
        // 方向 B：错误帧即异常。管道遇到错误立即抛出，后续回复不再读取。
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n-ERR bad\r\n+OK\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let cmds: Array<(String, Array<String>)> = [
            pair("BAD", ["x"]), pair("SET", ["k", "v"])
        ]
        try {
            var thrown = false
            var message = ""
            try {
                r.pipeline(cmds)
            } catch (e: Exception) {
                thrown = true
                message = e.message
            }
            @Assert(true, thrown)
            @Assert("ERR bad", message)
        } finally {
            r.close()
            server.close()
        }
    }

    /** 规格：流水线执行 MULTI / 命令 / EXEC 时，EXEC 数组逐项对应且内嵌错误元素不丢失。 */
    @TestCase
    public func transactionExecPreservesElementErrors(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n+OK\r\n+QUEUED\r\n*3\r\n+OK\r\n:2\r\n-ERR bad element\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let cmds: Array<(String, Array<String>)> = [
            pair("MULTI", []), pair("INCR", ["k"]), pair("EXEC", [])
        ]
        try {
            let replies = r.pipeline(cmds)
            @Assert(3, replies.size)
            if (let exec: ReplyArray <- replies[2]) {
                @Assert(3, exec.items.size)
                if (let ok: ReplySimple <- exec.items[0]) {
                    @Assert("OK", ok.text)
                } else {
                    @Fail("EXEC[0] 应为简单串")
                }
                if (let n: ReplyInteger <- exec.items[1]) {
                    @Assert(2, n.value)
                } else {
                    @Fail("EXEC[1] 应为整数")
                }
                if (let err: ReplyError <- exec.items[2]) {
                    @Assert("ERR bad element", err.message)
                } else {
                    @Fail("EXEC[2] 的错误元素被丢失")
                }
            } else {
                @Fail("EXEC 应返回数组")
            }
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func emptyPipelineDoesNothing(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let cmds: Array<(String, Array<String>)> = []
        try {
            let replies = r.pipeline(cmds)
            @Assert(0, replies.size)
        } finally {
            r.close()
            server.close()
        }
    }
}
