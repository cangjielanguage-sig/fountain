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
import fountain::f_redis.exception.ConnectionException
import fountain::f_redis.resp.{PushFrame, Resp}
import std.convert.*
import std.collection.ArrayList
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class SingleClient_test {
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

    private func openClient(script: String): (SingleClient, TcpServerSocket) {
        let (server, port) = serve(script)
        let resp = Resp(EndpointConfig("127.0.0.1", port))
        return (SingleClient(resp), server)
    }

    @TestCase
    public func getReturnsString(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n$3\r\nfoo\r\n")
        try {
            @Assert(Some("foo"), c.get("k"))
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func setReturnsTrue(): Unit {
        // SET 带 EX 60：假服务端只回 OK，这里验证返回转换与令牌拼装不崩
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n+OK\r\n")
        try {
            @Assert(true, c.set("k", "v", exSeconds: Some(60)))
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func zcardReturnsInt(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n:5\r\n")
        try {
            @Assert(5, c.zcard("z"))
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func closedClientRejectsCommands(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n")
        try {
            c.close()
            @Assert(true, c.isClosed())
            var failed = false
            try {
                c.get("k")
            } catch (e: ConnectionException) {
                failed = true
            }
            @Assert(true, failed)
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func mgetAndHmgetKeepNilPositions(): Unit {
        let (c1, s1) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
            "*3\r\n$1\r\na\r\n$-1\r\n$1\r\nc\r\n")
        try {
            let m = c1.mget(["k1", "k2", "k3"])
            @Assert(3, m.size)
            @Assert(Some("a"), m[0])
            @Assert(true, m[1].isNone())
            @Assert(Some("c"), m[2])
        } finally {
            c1.close()
            s1.close()
        }
        let (c2, s2) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
            "*2\r\n$-1\r\n$1\r\nv\r\n")
        try {
            let h = c2.hmget("h", ["f1", "f2"])
            @Assert(2, h.size)
            @Assert(true, h[0].isNone())
            @Assert(Some("v"), h[1])
        } finally {
            c2.close()
            s2.close()
        }
    }

    @TestCase
    public func zscoreAndRanksReturnNoneOnNil(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
            "$-1\r\n$-1\r\n$-1\r\n$3\r\n1.5\r\n:2\r\n:7\r\n")
        try {
            @Assert(true, c.zscore("z", "m").isNone())
            @Assert(true, c.zrank("z", "m").isNone())
            @Assert(true, c.zrevrank("z", "m").isNone())
            @Assert(Some(1.5), c.zscore("z", "m"))
            @Assert(Some(2), c.zrank("z", "m"))
            @Assert(Some(7), c.zrevrank("z", "m"))
        } finally {
            c.close()
            server.close()
        }
    }

    @TestCase
    public func listAndRankVariants(): Unit {
        let (c, server) = openClient("%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
            "$1\r\nx\r\n*2\r\n$1\r\na\r\n$1\r\nb\r\n*2\r\n:1\r\n$3\r\n1.5\r\n")
        try {
            @Assert(Some("x"), c.lpop("l"))
            let picked = c.lpopCount("l", 2)
            @Assert(2, picked.size)
            @Assert("a", picked[0])
            @Assert("b", picked[1])
            let rs = c.zrankWithScore("z", "m")
            @Assert(true, rs.isSome())
            @Assert(1, rs.getOrThrow()[0])
            @Assert(1.5, rs.getOrThrow()[1])
        } finally {
            c.close()
            server.close()
        }
    }

    private func parseRawCommand(buf: ArrayList<Byte>): ?(ArrayList<Array<Byte>>, Int64) {
        if (buf.size == 0) {
            return None
        }
        var i = 0
        if (buf[0] != 42) { // '*'
            while (i + 1 < buf.size) {
                if (buf[i] == 13 && buf[i + 1] == 10) {
                    return (ArrayList<Array<Byte>>(), i + 2)
                }
                i += 1
            }
            return None
        }
        var lineEnd = -1
        var j = 1
        while (j + 1 < buf.size) {
            if (buf[j] == 13 && buf[j + 1] == 10) {
                lineEnd = j
                break
            }
            j += 1
        }
        if (lineEnd < 0) {
            return None
        }
        let countText = String.fromUtf8(buf[1..lineEnd].toArray())
        let count = Int64.tryParse(countText) ?? 0
        var pos = lineEnd + 2
        let args = ArrayList<Array<Byte>>()
        for (_ in 0..count) {
            if (pos >= buf.size || buf[pos] != 36) { // '$'
                return None
            }
            var e = pos + 1
            var elemEnd = -1
            while (e + 1 < buf.size) {
                if (buf[e] == 13 && buf[e + 1] == 10) {
                    elemEnd = e
                    break
                }
                e += 1
            }
            if (elemEnd < 0) {
                return None
            }
            let len = Int64.tryParse(String.fromUtf8(buf[(pos + 1)..elemEnd].toArray())) ?? 0
            let dataStart = elemEnd + 2
            let dataEnd = dataStart + len
            if (dataEnd + 2 > buf.size) {
                return None
            }
            args.add(buf[dataStart..dataEnd].toArray())
            pos = dataEnd + 2
        }
        return (args, pos)
    }

    @TestCase
    public func rawExecuteBytesPreservesNonUtf8Bytes(): Unit {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        let captured = AtomicReference<Box<Array<Byte>>>(Box<Array<Byte>>(Array<Byte>()))
        let done = AtomicBool(false)
        spawn {
            try (client = server.accept()) {
                let acc = ArrayList<Byte>()
                let tmp = Array<Byte>(512, repeat: 0)
                while (true) {
                    var progressed = true
                    while (progressed) {
                        progressed = false
                        match (parseRawCommand(acc)) {
                            case Some((parts, consumed)) =>
                                let rest = ArrayList<Byte>()
                                for (k in consumed..acc.size) { rest.add(acc[k]) }
                                acc.clear()
                                acc.add(all: rest)
                                if (parts.size > 0) {
                                    let cmd = String.fromUtf8(parts[0])
                                    if (cmd == "HELLO") {
                                        client.write("%1\r\n+proto\r\n:3\r\n".unsafeBytes())
                                        progressed = true
                                    } else if (cmd == "PING") {
                                        client.write("+PONG\r\n".unsafeBytes())
                                        progressed = true
                                    } else if (cmd == "SET") {
                                        if (parts.size >= 2) {
                                            captured.store(Box<Array<Byte>>(parts[1]))
                                        }
                                        client.write("+OK\r\n".unsafeBytes())
                                        done.store(true)
                                        progressed = true
                                    }
                                }
                            case None => ()
                        }
                    }
                    let n = client.read(tmp)
                    if (n <= 0) {
                        break
                    }
                    for (k in 0..n) {
                        acc.add(tmp[k])
                    }
                }
            }
        }
        let c = SingleClient(Resp(EndpointConfig("127.0.0.1", port)))
        try {
            let arg: Array<Byte> = [UInt8(0), UInt8(255), UInt8(65)]
            let r = c.rawExecuteBytes("SET", [arg])
            for (_ in 0..100) {
                if (done.load()) {
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert(true, done.load())
            let bytes = captured.load().value
            @Assert(3, bytes.size)
            @Assert(UInt8(0), bytes[0])
            @Assert(UInt8(255), bytes[1])
            @Assert(UInt8(65), bytes[2])
        } finally {
            c.close()
            server.close()
        }
    }

    /** W7：SingleClient 上 CLIENT TRACKING 推送接线与丢弃计数。 */
    @TestCase
    public func clientTrackingPushWiresOnPushAndDroppedCount(): Unit {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n" +
            "+OK\r\n" +   // CLIENT TRACKING ON
            ">2\r\n$10\r\ninvalidate\r\n$1\r\nk\r\n$1\r\nv\r\n" +
            ">2\r\n$10\r\ninvalidate\r\n$1\r\nk\r\n$1\r\nv\r\n"
        let (c, server) = openClient(script)
        try {
            let _ = c.rawExecute("CLIENT", ["TRACKING", "ON"])
            @Assert(Some("v"), c.get("k"))
            @Assert(1, c.droppedPushCount())
            let frames = ArrayList<Int64>()
            c.onPush({ f: PushFrame => frames.add(f.items.size) })
            @Assert(Some("v"), c.get("k"))
            @Assert(1, frames.size)
            @Assert(2, frames[0])
            @Assert(1, c.droppedPushCount())
        } finally {
            c.close()
            server.close()
        }
    }
}
