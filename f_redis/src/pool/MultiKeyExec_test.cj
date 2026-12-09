package fountain::f_redis.pool

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.resp.*
import fountain::f_redis.ring.{MergeMode, partitionByNode}
import std.collection.ArrayList
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class MultiKeyExec_test {
    private func serve(script: String, accepts: Int64): (TcpServerSocket, UInt16) {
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

    private func twoNodes(script: String): (MultiPool, ArrayList<UInt16>, TcpServerSocket, TcpServerSocket) {
        let (s1, p1) = serve(script, 8)
        let (s2, p2) = serve(script, 8)
        let configs = ArrayList<EndpointConfig>()
        configs.add(EndpointConfig("127.0.0.1", p1))
        configs.add(EndpointConfig("127.0.0.1", p2))
        let mp = MultiPool(configs, initSize: 1, minSize: 1, maxSize: 1,
                           commandTimeout: Some(1 * Duration.second))
        let ports = ArrayList<UInt16>()
        ports.add(p1)
        ports.add(p2)
        return (mp, ports, s1, s2)
    }

    @TestCase
    public func mgetMergesAcrossTwoNodes(): Unit {
        // 每个节点：握手 + 探活 PONG + 一条 MGET 回复（单键 -> $1 v）
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n*1\r\n$1\r\nv\r\n"
        let (mp, ports, s1, s2) = twoNodes(script)
        // 选两个落在不同节点的键
        var keys: Array<String> = []
        for (i in 0..100) {
            for (j in i + 1..100) {
                let a = "k:" + i.toString()
                let b = "k:" + j.toString()
                if (mp.peerOf(a) != mp.peerOf(b)) {
                    keys = [a, b]
                    break
                }
            }
            if (keys.size == 2) {
                break
            }
        }
        @Assert(2, keys.size)
        let merged = mp.executeMultiKey("MGET", keys, MergeMode.ConcatOrdered)
        if (let arr: ReplyArray <- merged) {
            @Assert(2, arr.items.size)
            for (item in arr.items) {
                if (let b: ReplyBulk <- item) {
                    @Assert("v", String.fromUtf8(b.bytes))
                } else {
                    @Fail("每项应为 $1 v")
                }
            }
        } else {
            @Fail("expected ReplyArray")
        }
        mp.close()
        s1.close()
        s2.close()
    }

    @TestCase
    public func delSumsAcrossNodes(): Unit {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n:1\r\n"
        let (mp, ports, s1, s2) = twoNodes(script)
        var keys: Array<String> = []
        for (i in 0..100) {
            for (j in i + 1..100) {
                let a = "k:" + i.toString()
                let b = "k:" + j.toString()
                if (mp.peerOf(a) != mp.peerOf(b)) {
                    keys = [a, b]
                    break
                }
            }
            if (keys.size == 2) {
                break
            }
        }
        let merged = mp.executeMultiKey("DEL", keys, MergeMode.Sum)
        if (let n: ReplyInteger <- merged) {
            @Assert(2, n.value)
        } else {
            @Fail("expected ReplyInteger")
        }
        mp.close()
        s1.close()
        s2.close()
    }
}
