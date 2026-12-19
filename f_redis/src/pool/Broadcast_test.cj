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
        let r = mp.broadcast("FLUSHALL", [])
        @Assert(true, r.isComplete())
        @Assert(2, r.succeeded.size)
        @Assert(true, ca.load() >= 1)
        @Assert(true, cb.load() >= 1)
        mp.close()
        sa.close()
        sb.close()
    }

    @TestCase
    public func partialFailureKeepsGoingAndReportsNode(): Unit {
        let ok = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n+OK\r\n"
        let dead = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n"
        let (mp, sa, sb, ca, cb) = build(ok, dead)
        let r = mp.broadcast("FLUSHALL", [], allowPartial: true)
        @Assert(false, r.isComplete())
        @Assert(1, r.failed.size)
        @Assert(1, r.succeeded.size)
        // 两个节点都被尝试过：失败的那个也建立了连接
        @Assert(true, cb.load() >= 1)
        mp.close()
        sa.close()
        sb.close()
    }

    @TestCase
    public func strictModeThrowsAfterTryingAll(): Unit {
        let ok = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n+OK\r\n"
        let dead = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n"
        let (mp, sa, sb, ca, cb) = build(ok, dead)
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
        mp.close()
        sa.close()
        sb.close()
    }
}
