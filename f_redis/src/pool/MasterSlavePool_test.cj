package fountain::f_redis.pool

import fountain::f_base.UnsafeBytes
import fountain::f_redis.config.EndpointConfig
import std.net.*
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class MasterSlavePool_test {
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

    @TestCase
    public func activeIsMasterAndSwitchWorks(): Unit {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n+PONG\r\n$1\r\nv\r\n"
        let m = AtomicInt64(0)
        let s = AtomicInt64(0)
        let (ms, mp) = serve(script, 8, m)
        let (ss, sp) = serve(script, 8, s)
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", mp), [EndpointConfig("127.0.0.1", sp)],
                                   initSize: 1, minSize: 1, maxSize: 1,
                                   commandTimeout: Some(1 * Duration.second))
        @Assert("127.0.0.1:" + mp.toString(), pool.activeNode())
        // 主可用：借用并取值
        let (node1, c1) = pool.borrow()
        @Assert(pool.activeNode(), node1)
        @Assert(Some("v"), c1.get("k"))
        pool.release(node1, c1)
        // 只为 active 建池：从节点此刻不应被连过
        @Assert(0, s.load())
        // 切到从：active 变化，借用打到从节点
        pool.switchActive("127.0.0.1", sp)
        @Assert("127.0.0.1:" + sp.toString(), pool.activeNode())
        let (node2, c2) = pool.borrow()
        @Assert("127.0.0.1:" + sp.toString(), node2)
        @Assert(Some("v"), c2.get("k"))
        pool.release(node2, c2)
        // 切换后才为目标节点建池
        @Assert(true, s.load() > 0)
        pool.close()
        ms.close()
        ss.close()
    }

    @TestCase
    public func switchingToUnknownNodeThrows(): Unit {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n"
        let (ms, mp) = serve(script, 2, AtomicInt64(0))
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", mp), [],
                                   initSize: 0, minSize: 0, maxSize: 1)
        var failed = false
        try {
            pool.switchActive("127.0.0.1", 1)
        } catch (e: Exception) {
            failed = true
        }
        @Assert(true, failed)
        pool.close()
        ms.close()
    }

    @TestCase
    public func switchingToCurrentIsIdempotent(): Unit {
        let script = "%1\r\n+proto\r\n:3\r\n+PONG\r\n"
        let (ms, mp) = serve(script, 2, AtomicInt64(0))
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", mp), [],
                                   initSize: 0, minSize: 0, maxSize: 1)
        let key = pool.activeNode()
        pool.switchActive("127.0.0.1", mp)
        @Assert(key, pool.activeNode())
        pool.close()
        ms.close()
    }
}
