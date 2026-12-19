package fountain::f_redis.pool

import fountain::f_redis.config.EndpointConfig
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** MultiMasterSlavePool：哈希选分片 → 分片 MasterSlavePool 的 active 上执行。 */
@Test
public class MultiMasterSlavePool_test {
    private func handlerFor(tag: String): (String, ArrayList<String>) -> String {
        return { command: String, args: ArrayList<String> =>
            if (command == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (command == "PING") {
                "+PONG\r\n"
            } else if (command == "GET") {
                "$1\r\n" + tag + "\r\n"
            } else {
                "+OK\r\n"
            }
        }
    }

    @TestCase
    public func keyedCommandLandsOnOwningShardActive(): Unit {
        let mA = TestFakeRedis(handlerFor("A"))
        let sA = TestFakeRedis(handlerFor("a"))   // 从节点：未切换时不应被访问
        let mB = TestFakeRedis(handlerFor("B"))
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), [EndpointConfig("127.0.0.1", sA.port)]),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        // 扫描出分别落在 A、B 两个分片上的键（不假设 k0 归属）
        let peerA = "127.0.0.1:" + mA.port.toString()
        let peerB = "127.0.0.1:" + mB.port.toString()
        var keyA = ""
        var keyB = ""
        for (i in 0..400) {
            let k = "k" + i.toString()
            let p = pool.peerOf(k)
            if (p == peerA && keyA.size == 0) { keyA = k }
            if (p == peerB && keyB.size == 0) { keyB = k }
        }
        @Assert(true, keyA.size > 0 && keyB.size > 0)
        @Assert(Some("A"), pool.get(keyA))
        @Assert(Some("B"), pool.get(keyB))
        // 从节点未成为 active：无连接
        @Assert(0, sA.accepted.load())
        // 把 A 分片切到从节点 sA 后，同键必须命中 sA
        pool.switchActiveOf(peerA, "127.0.0.1", sA.port)
        @Assert(Some("a"), pool.get(keyA))
        @Assert(Some("B"), pool.get(keyB))
        pool.close()
        mA.close()
        sA.close()
        mB.close()
    }

    @TestCase
    public func keylessCommandThrows(): Unit {
        let mA = TestFakeRedis(handlerFor("A"))
        let mB = TestFakeRedis(handlerFor("B"))
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), []),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 0, minSize: 0, maxSize: 1,
                                        commandTimeout: Some(1 * Duration.second))
        var thrown = false
        try {
            pool.ping()
        } catch (e: Exception) {
            thrown = true
        }
        @Assert(true, thrown)
        pool.close()
        mA.close()
        mB.close()
    }

    @TestCase
    public func keyIteratorsWalkAllShards(): Unit {
        let mA = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "KEYS") { "*1\r\n$1\r\nA\r\n" }
            else if (c == "SCAN") { "*2\r\n$1\r\n0\r\n*1\r\n$1\r\nA\r\n" }
            else { "+OK\r\n" }
        })
        let mB = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "KEYS") { "*1\r\n$1\r\nB\r\n" }
            else if (c == "SCAN") { "*2\r\n$1\r\n0\r\n*1\r\n$1\r\nB\r\n" }
            else { "+OK\r\n" }
        })
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", mA.port), []),
            (EndpointConfig("127.0.0.1", mB.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        let byKeys = pool.keyIteratorByKeys("*")
        let ks = ArrayList<String>()
        while (true) {
            match (byKeys.next()) {
                case Some(k) => ks.add(k)
                case None => break
            }
        }
        @Assert(2, ks.size)
        @Assert(true, ks.contains("A") && ks.contains("B"))
        let byScan = pool.keyIteratorByScan()
        let ss = ArrayList<String>()
        while (true) {
            match (byScan.next()) {
                case Some(k) => ss.add(k)
                case None => break
            }
        }
        @Assert(2, ss.size)
        @Assert(true, ss.contains("A") && ss.contains("B"))
        pool.close()
        mA.close()
        mB.close()
    }
}
