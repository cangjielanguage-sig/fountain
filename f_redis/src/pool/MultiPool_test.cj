package fountain::f_redis.pool

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import std.collection.ArrayList
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class MultiPool_test {
    private func serveCounted(script: String, accepts: Int64, accepted: AtomicInt64): (TcpServerSocket, UInt16) {
        let server = TcpServerSocket(bindAt: 0)
        server.bind()
        let addr = (server.localAddress as IPSocketAddress)?.port ?? 0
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
        return (server, addr)
    }

    private func twoNodes(): (MultiPool, TcpServerSocket, TcpServerSocket, AtomicInt64, AtomicInt64) {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n$1\r\nv\r\n"
        let c1 = AtomicInt64(0)
        let c2 = AtomicInt64(0)
        let (s1, p1) = serveCounted(script, 8, c1)
        let (s2, p2) = serveCounted(script, 8, c2)
        let configs = ArrayList<EndpointConfig>()
        configs.add(EndpointConfig("127.0.0.1", p1))
        configs.add(EndpointConfig("127.0.0.1", p2))
        let mp = MultiPool(configs, maxSize: 1, commandTimeout: Some(1 * Duration.second))
        return (mp, s1, s2, c1, c2)
    }

    @TestCase
    public func borrowReturnsNodeOwningKey(): Unit {
        let (mp, s1, s2, c1, c2) = twoNodes()
        let key = "user:42"
        let expected = mp.peerOf(key)
        let (peer, client) = mp.borrow(key)
        @Assert(expected, peer)
        @Assert(Some("v"), client.get("k"))
        mp.release(peer, client)
        mp.close()
        s1.close()
        s2.close()
    }

    @TestCase
    public func everyNodeCanBeReached(): Unit {
        let (mp, s1, s2, c1, c2) = twoNodes()
        let seen = ArrayList<String>()
        var i = 0
        while (seen.size < 2 && i < 50) {
            let (peer, client) = mp.borrow("k:" + i.toString())
            if (!seen.contains(peer)) {
                seen.add(peer)
                @Assert(Some("v"), client.get("k"))
                mp.release(peer, client)
            } else {
                mp.release(peer, client)
            }
            i += 1
        }
        @Assert(2, seen.size)
        // 每个节点池预热 5 条（ClientPool.regular 默认），这里只断言两节点都真的被连过
        @Assert(true, c1.load() > 0 && c2.load() > 0)
        mp.close()
        s1.close()
        s2.close()
    }

    @TestCase
    public func closeClosesAllNodes(): Unit {
        let (mp, s1, s2, c1, c2) = twoNodes()
        mp.close()
        @Assert(true, mp.isClosed())
        var failed = false
        try {
            mp.borrow("k")
        } catch (e: Exception) {
            failed = true
        }
        @Assert(true, failed)
        s1.close()
        s2.close()
    }
}
