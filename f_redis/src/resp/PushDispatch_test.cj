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
import std.collection.ArrayList
import std.net.*
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class PushDispatch_test {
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
    public func pushBetweenRepliesGoesToHandler(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n>2\r\n+message\r\n+x\r\n+OK\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let frames = ArrayList<Int64>()
        r.onPush({ f: PushFrame =>
            frames.add(f.items.size)
        })
        try {
            let reply = r.execute("PING", Array<String>())
            if (let _: ReplySimple <- reply) {} else { @Fail("expected ReplySimple") }
            @Assert(1, frames.size)
            @Assert(2, frames[0])
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func pushWithoutHandlerIsCounted(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n>1\r\n+message\r\n+OK\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        try {
            let reply = r.execute("PING", Array<String>())
            if (let _: ReplySimple <- reply) {} else { @Fail("expected ReplySimple") }
            @Assert(1, r.droppedPushCount())
        } finally {
            r.close()
            server.close()
        }
    }

    @TestCase
    public func pushInsidePipelineDoesNotConsumeSlot(): Unit {
        let (server, port) = serve("%1\r\n+proto\r\n:3\r\n+PONG\r\n>1\r\n+message\r\n+OK\r\n:2\r\n")
        let r = Resp(EndpointConfig("127.0.0.1", port))
        let hits = ArrayList<Bool>()
        r.onPush({ _: PushFrame =>
            hits.add(true)
        })
        try {
            let cmds: Array<(String, Array<String>)> = [("SET", ["k", "v"]), ("INCR", ["k"])]
            let replies = r.pipeline(cmds)
            @Assert(2, replies.size)
            @Assert(1, hits.size)
            if (let i: ReplyInteger <- replies[1]) {
                @Assert(2, i.value)
            } else {
                @Fail("第 2 条应为整数")
            }
        } finally {
            r.close()
            server.close()
        }
    }
}
