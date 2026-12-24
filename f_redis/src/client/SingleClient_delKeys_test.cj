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
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.resp.Resp
import std.collection.ArrayList
import std.convert.*
import std.net.*
import std.sync.*
import std.unittest.*
import std.unittest.testmacro.*

/** 本包内的最小可编程假 RESP 服务端：避免 client 测试反向依赖 pool 包（会造成包循环依赖）。 */
private class MiniFakeRedis {
    private let server: TcpServerSocket
    public let port: UInt16
    private let handler: (String, ArrayList<String>) -> String
    private let running = AtomicBool(true)
    private let clients = ArrayList<TcpSocket>()
    private let clientsMutex = Mutex()

    init(handler: (String, ArrayList<String>) -> String) {
        this.handler = handler
        this.server = TcpServerSocket(bindAt: 0)
        this.server.bind()
        this.port = (this.server.localAddress as IPSocketAddress)?.port ?? 0
        spawn {
            for (_ in 0..16) {
                if (!running.load()) {
                    break
                }
                let socket = try {
                    this.server.accept()
                } catch (e: Exception) {
                    break
                }
                if (!running.load()) {
                    try {
                        socket.close()
                    } catch (e: Exception) {}
                    break
                }
                synchronized(this.clientsMutex) {
                    this.clients.add(socket)
                }
                spawn {
                    try {
                        this.serveConnection(socket)
                    } catch (e: Exception) {
                    } finally {
                        try {
                            socket.close()
                        } catch (e: Exception) {}
                    }
                }
            }
        }
    }

    private func serveConnection(client: TcpSocket): Unit {
        let buf = ArrayList<Byte>()
        let chunk = Array<Byte>(1024, repeat: 0)
        while (true) {
            let n = client.read(chunk)
            if (n <= 0) {
                return
            }
            for (i in 0..n) {
                buf.add(chunk[i])
            }
            while (true) {
                match (this.parseOne(buf)) {
                    case Some(pair) =>
                        let args = pair[0]
                        let consumed = pair[1]
                        let rest = ArrayList<Byte>()
                        for (i in consumed..buf.size) {
                            rest.add(buf[i])
                        }
                        buf.clear()
                        buf.add(all: rest)
                        if (args.size > 0) {
                            let reply = this.handler(args[0].toAsciiUpper(), args)
                            if (reply.size > 0) {
                                client.write(reply.unsafeBytes())
                            }
                        }
                    case None => break
                }
            }
        }
    }

    private func findCrlf(buf: ArrayList<Byte>, from: Int64): ?Int64 {
        var i = from
        while (i + 1 < buf.size) {
            if (buf[i] == 13 && buf[i + 1] == 10) {
                return Some(i)
            }
            i += 1
        }
        return None
    }

    private func sliceOf(buf: ArrayList<Byte>, from: Int64, to: Int64): Array<Byte> {
        let out = ArrayList<Byte>()
        for (i in from..to) {
            out.add(buf[i])
        }
        return out.toArray()
    }

    private func parseOne(buf: ArrayList<Byte>): ?(ArrayList<String>, Int64) {
        if (buf.size == 0) {
            return None
        }
        if (buf[0] != 42) {
            match (this.findCrlf(buf, 0)) {
                case Some(p) => return (ArrayList<String>(), p + 2)
                case None => return None
            }
        }
        let headerEnd = this.findCrlf(buf, 0)
        if (headerEnd.isNone()) {
            return None
        }
        let header = String.fromUtf8(this.sliceOf(buf, 1, headerEnd.getOrThrow()))
        let count = Int64.tryParse(header) ?? 0
        var pos = headerEnd.getOrThrow() + 2
        let args = ArrayList<String>()
        for (_ in 0..count) {
            if (pos >= buf.size || buf[pos] != 36) {
                return None
            }
            let elemEnd = this.findCrlf(buf, pos)
            if (elemEnd.isNone()) {
                return None
            }
            let lenText = String.fromUtf8(this.sliceOf(buf, pos + 1, elemEnd.getOrThrow()))
            let len = Int64.tryParse(lenText) ?? 0
            let dataStart = elemEnd.getOrThrow() + 2
            let dataEnd = dataStart + len
            if (dataEnd + 2 > buf.size) {
                return None
            }
            args.add(String.fromUtf8(this.sliceOf(buf, dataStart, dataEnd)))
            pos = dataEnd + 2
        }
        return (args, pos)
    }

    public func close(): Unit {
        if (!this.running.compareAndSwap(true, false)) {
            return
        }
        try {
            this.server.close()
        } catch (e: Exception) {}
        let snapshot = ArrayList<TcpSocket>()
        synchronized(this.clientsMutex) {
            for (c in this.clients) {
                snapshot.add(c)
            }
            this.clients.clear()
        }
        for (c in snapshot) {
            try {
                c.close()
            } catch (e: Exception) {}
        }
    }
}

@Test
public class SingleClient_delKeys_test {
    private func bulk(s: String): String {
        return "$" + s.size.toString() + "\r\n" + s + "\r\n"
    }

    private func scanReply(cursor: String, keys: Array<String>): String {
        let parts = ArrayList<String>()
        parts.add("*2\r\n")
        parts.add(bulk(cursor))
        parts.add("*" + keys.size.toString() + "\r\n")
        for (k in keys) {
            parts.add(bulk(k))
        }
        return String.join(parts.toArray(), delimiter: "")
    }

    private func numberedKeys(prefix: String, n: Int64): Array<String> {
        let out = ArrayList<String>()
        for (i in 0..n) {
            out.add(prefix + i.toString())
        }
        return out.toArray()
    }

    private func open(handler: (String, ArrayList<String>) -> String): (SingleClient, MiniFakeRedis) {
        let fake = MiniFakeRedis(handler)
        let client = SingleClient(Resp(EndpointConfig("127.0.0.1", fake.port)))
        return (client, fake)
    }

    @TestCase
    public func delKeysLoopsCursorAndDeletesInPages(): Unit {
        let scans = AtomicInt64(0)
        let dels = AtomicInt64(0)
        let deletedArgs = AtomicInt64(0)
        let seenScans = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                let prev = seenScans.load().value
                let line = String.join(a.toArray(), delimiter: "|")
                seenScans.store(Box<String>(prev + (if (prev.size == 0) { "" } else { ";" }) + line))
                let cur = if (a.size > 1) { a[1] } else { "0" }
                if (cur == "0") {
                    scanReply("7", ["k1", "k2"])
                } else {
                    scanReply("0", ["k3"])
                }
            } else if (c == "DEL") {
                dels.fetchAdd(1)
                deletedArgs.fetchAdd(a.size - 1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        try {
            @Assert(3, client.delKeys(2, "k*"))
            @Assert(2, scans.load())
            @Assert(2, dels.load())
            @Assert(3, deletedArgs.load())
            let seen = seenScans.load().value
            @Assert(true, seen.contains("SCAN|0|MATCH|k*|COUNT|2"))
            @Assert(true, seen.contains("SCAN|7|MATCH|k*|COUNT|2"))
        } finally {
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func delKeysContinuesOnEmptyNonZeroCursorPage(): Unit {
        let scans = AtomicInt64(0)
        let dels = AtomicInt64(0)
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                let cur = if (a.size > 1) { a[1] } else { "0" }
                if (cur == "0") {
                    scanReply("11", [])
                } else {
                    scanReply("0", ["z1"])
                }
            } else if (c == "DEL") {
                dels.fetchAdd(1)
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        try {
            @Assert(1, client.delKeys(10, "k*"))
            @Assert(2, scans.load())
            @Assert(1, dels.load())
        } finally {
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func delKeysEmptyResultReturnsZeroWithoutDel(): Unit {
        let dels = AtomicInt64(0)
        let (client, fake) = open({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scanReply("0", [])
            } else if (c == "DEL") {
                dels.fetchAdd(1)
                ":0\r\n"
            } else {
                "+OK\r\n"
            }
        })
        try {
            @Assert(0, client.delKeys(10, "k*"))
            @Assert(0, dels.load())
        } finally {
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func delKeysOneArgUsesDefaultCountAndPattern(): Unit {
        let seen = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                seen.store(Box<String>(String.join(a.toArray(), delimiter: "|")))
                scanReply("0", ["u1"])
            } else if (c == "DEL") {
                ":" + (a.size - 1).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        try {
            @Assert(1, client.delKeys("user:*"))
            @Assert("SCAN|0|MATCH|user:*|COUNT|100000", seen.load().value)
        } finally {
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func delKeysSplitsLargePageIntoBoundedBatches(): Unit {
        let scans = AtomicInt64(0)
        let delCalls = AtomicInt64(0)
        let total = AtomicInt64(0)
        let batches = AtomicReference<Box<String>>(Box<String>(""))
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scans.fetchAdd(1)
                scanReply("0", numberedKeys("k", 2500))
            } else if (c == "DEL") {
                delCalls.fetchAdd(1)
                let n = a.size - 1
                total.fetchAdd(n)
                let prev = batches.load().value
                batches.store(Box<String>(prev + (if (prev.size == 0) { "" } else { "," }) + n.toString()))
                ":" + n.toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        try {
            @Assert(2500, client.delKeys(100000, "*"))
            @Assert(1, scans.load())
            @Assert(3, delCalls.load())
            @Assert(2500, total.load())
            @Assert("1000,1000,500", batches.load().value)
        } finally {
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func delKeysReturnsActualDeletedCountFromDelReplies(): Unit {
        let (client, fake) = open({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "SCAN") {
                scanReply("0", ["k1", "k2", "k3"])
            } else if (c == "DEL") {
                // 模拟扫描到 3 个键但其中 2 个已过期：服务端只实际删除 1 个
                ":" + (if (a.size - 1 >= 3) { 1 } else { a.size - 1 }).toString() + "\r\n"
            } else {
                "+OK\r\n"
            }
        })
        try {
            @Assert(1, client.delKeys(10, "k*"))
        } finally {
            client.close()
            fake.close()
        }
    }

    @TestCase
    public func delKeysRejectsNonPositiveScanSizeBeforeIo(): Unit {
        let ops = AtomicInt64(0)
        let (client, fake) = open({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else {
                if (c == "SCAN" || c == "DEL") {
                    ops.fetchAdd(1)
                }
                "+OK\r\n"
            }
        })
        try {
            var msg = ""
            try {
                client.delKeys(0, "k*")
            } catch (e: RedisErrorException) {
                msg = e.message
            }
            @Assert("scanSize must be positive", msg)
            msg = ""
            try {
                client.delKeys(-3, "k*")
            } catch (e: RedisErrorException) {
                msg = e.message
            }
            @Assert("scanSize must be positive", msg)
            @Assert(0, ops.load())
        } finally {
            client.close()
            fake.close()
        }
    }
}
