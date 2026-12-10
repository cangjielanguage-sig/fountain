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
        r.close()
        server.close()
    }

    @TestCase
    public func errorInMiddleThrows(): Unit {
        // 方向 B：错误帧即异常。管道遇到错误立即抛出，后续回复不再读取。
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n-ERR bad\r\n+OK\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let cmds: Array<(String, Array<String>)> = [
            pair("BAD", ["x"]), pair("SET", ["k", "v"])
        ]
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
        r.close()
        server.close()
    }

    @TestCase
    public func emptyPipelineDoesNothing(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let cmds: Array<(String, Array<String>)> = []
        let replies = r.pipeline(cmds)
        @Assert(0, replies.size)
        r.close()
        server.close()
    }
}
