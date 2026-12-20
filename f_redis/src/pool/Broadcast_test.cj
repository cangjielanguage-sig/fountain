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
import fountain::f_redis.exception.BroadcastException
import std.collection.ArrayList
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Broadcast_test {
    private func serve(script: String, accepts: Int64, accepted: AtomicInt64): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let port = (server.localAddress as IPSocketAddress)?.port ?? 0
        let payload = script.unsafeBytes()
        spawn {
            for (_ in 0..accepts) {
                try (client = server.accept()) {
                    accepted.fetchAdd(1)
                    client.write(payload)
                    let buf = Array<Byte>(256, repeat: 0)
                    while (client.read(buf) > 0) {}
                }
            }
        }
        return (server, port)
    }

    private func build(scriptA: String, scriptB: String): (MultiPool, TcpServerSocket, TcpServerSocket, AtomicInt64, AtomicInt64) {
        let ca = AtomicInt64(0)
        let cb = AtomicInt64(0)
        let (sa, pa) = serve(scriptA, 8, ca)
        let (sb, pb) = serve(scriptB, 8, cb)
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", pa))
        cfgs.add(EndpointConfig("127.0.0.1", pb))
        let mp = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 1,
                           commandTimeout: Some(1 * Duration.second))
        return (mp, sa, sb, ca, cb)
    }

    @TestCase
    public func broadcastReachesEveryNode(): Unit {
        let ok = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n+OK\r\n"
        let (mp, sa, sb, ca, cb) = build(ok, ok)
        try {
            let r = mp.broadcast("FLUSHALL", [])
            @Assert(true, r.isComplete())
            @Assert(2, r.succeeded.size)
            // 广播顺序固定为节点字典序
            @Assert(true, r.succeeded[0] < r.succeeded[1])
            @Assert(true, ca.load() >= 1)
            @Assert(true, cb.load() >= 1)
        } finally {
            mp.close()
            sa.close()
            sb.close()
        }
    }

    @TestCase
    public func partialFailureKeepsGoingAndReportsNode(): Unit {
        let ok = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n+OK\r\n"
        let dead = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n"
        let (mp, sa, sb, ca, cb) = build(ok, dead)
        try {
            let r = mp.broadcast("FLUSHALL", [], allowPartial: true)
            @Assert(false, r.isComplete())
            @Assert(1, r.failed.size)
            @Assert(1, r.succeeded.size)
            // 两个节点都被尝试过：失败的那个也建立了连接
            @Assert(true, cb.load() >= 1)
        } finally {
            mp.close()
            sa.close()
            sb.close()
        }
    }

    @TestCase
    public func strictModeThrowsAfterTryingAll(): Unit {
        let ok = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n+OK\r\n"
        let dead = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n"
        let (mp, sa, sb, ca, cb) = build(ok, dead)
        try {
            var failed = false
            try {
                mp.broadcast("FLUSHALL", [])
            } catch (e: BroadcastException) {
                failed = true
            }
            @Assert(true, failed)
            // 抛出前仍然尝试了所有节点
            @Assert(true, ca.load() >= 1)
            @Assert(true, cb.load() >= 1)
        } finally {
            mp.close()
            sa.close()
            sb.close()
        }
    }

    /** WARNING#1：串行广播中借连接失败（池已关闭）也必须记入 failed，且不阻断其余节点。 */
    @TestCase
    public func borrowFailureIsRecordedAndOtherNodesStillTried(): Unit {
        let ok = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n+OK\r\n"
        let (mp, sa, sb, ca, cb) = build(ok, ok)
        try {
            let peers = mp.sortedNodes()
            @Assert(2, peers.size)
            let first = peers[0]
            mp.pools[first].close()
            let r = mp.broadcast("FLUSHALL", [], allowPartial: true)
            @Assert(false, r.isComplete())
            @Assert(1, r.failed.size)
            @Assert(1, r.succeeded.size)
            @Assert(first, r.failed[0][0])
            @Assert(true, r.succeeded[0] != first)
            var threw = false
            try {
                mp.broadcast("FLUSHALL", [])
            } catch (e: BroadcastException) {
                threw = true
            }
            @Assert(true, threw)
        } finally {
            mp.close()
            sa.close()
            sb.close()
        }
    }

    /** WARNING#1：多主多从广播同样把借连接失败记入 failed 并继续其余分片。 */
    @TestCase
    public func multiMasterSlaveBorrowFailureIsRecorded(): Unit {
        let ok = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n+OK\r\n"
        let fa = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else { "+OK\r\n" }
        })
        let fb = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else { "+OK\r\n" }
        })
        let pa = "127.0.0.1:" + fa.port.toString()
        let pb = "127.0.0.1:" + fb.port.toString()
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", fa.port), []),
            (EndpointConfig("127.0.0.1", fb.port), [])
        ]
        let mms = MultiMasterSlavePool(shards, initSize: 0, minSize: 0, maxSize: 1,
                                       commandTimeout: Some(1 * Duration.second))
        try {
            let first = if (pa < pb) { pa } else { pb }
            mms.masters[first].close()
            let r = mms.broadcast("FLUSHALL", [], allowPartial: true)
            @Assert(false, r.isComplete())
            @Assert(1, r.failed.size)
            @Assert(1, r.succeeded.size)
            @Assert(first, r.failed[0][0])
            var threw = false
            try {
                mms.broadcast("FLUSHALL", [])
            } catch (e: BroadcastException) {
                threw = true
            }
            @Assert(true, threw)
        } finally {
            mms.close()
            fa.close()
            fb.close()
        }
    }
}
