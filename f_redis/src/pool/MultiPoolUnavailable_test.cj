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

import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_redis.config.EndpointConfig

/** T9.4c：多主池节点不可用开关（kick 摘环重建 / 不摘保留位置失败）与恢复。 */
@Test
public class MultiPoolUnavailable_test {
    private func serve(tag: String): TestFakeRedis {
        return TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$1\r\n" + tag + "\r\n" }
            else { "+OK\r\n" }
        })
    }

    private func pickKeys(pool: MultiPool, peerA: String, peerB: String): (String, String) {
        var keyA = ""
        var keyB = ""
        for (i in 0..300) {
            let k = "k" + i.toString()
            let p = pool.peerOf(k)
            if (p == peerA && keyA.size == 0) { keyA = k }
            if (p == peerB && keyB.size == 0) { keyB = k }
        }
        return (keyA, keyB)
    }

    @TestCase
    public func kickTrueRemovesFromRingAndRestores(): Unit {
        let a = serve("A")
        let b = serve("B")
        let cA = EndpointConfig("127.0.0.1", a.port)
        let cB = EndpointConfig("127.0.0.1", b.port)
        let peerA = "127.0.0.1:" + a.port.toString()
        let peerB = "127.0.0.1:" + b.port.toString()
        let nodes = ArrayList<EndpointConfig>()
        nodes.add(cA)
        nodes.add(cB)
        let pool = MultiPool(nodes, initSize: 1, minSize: 1, maxSize: 2,
                             commandTimeout: Some(2 * Duration.second), kickUnavailable: true)
        try {
            let (keyA, keyB) = pickKeys(pool, peerA, peerB)
            @Assert(true, keyA.size > 0 && keyB.size > 0)
            @Assert(Some("A"), pool.get(keyA))
            @Assert(Some("B"), pool.get(keyB))
            // 摘除 A：keyA 改由剩余节点 B 承接；恢复后回到 A
            pool.markUnavailable(peerA)
            @Assert(true, pool.isUnavailable(peerA))
            @Assert(peerB, pool.peerOf(keyA))
            @Assert(Some("B"), pool.get(keyA))
            pool.markUnavailable(peerA, unavailable: false)
            @Assert(false, pool.isUnavailable(peerA))
            @Assert(peerA, pool.peerOf(keyA))
            @Assert(Some("A"), pool.get(keyA))
        } finally {
            pool.close()
            a.close()
            b.close()
        }
    }

    @TestCase
    public func kickFalseKeepsPositionAndFailsDirectly(): Unit {
        let a = serve("A")
        let b = serve("B")
        let peerA = "127.0.0.1:" + a.port.toString()
        let peerB = "127.0.0.1:" + b.port.toString()
        let nodes = ArrayList<EndpointConfig>()
        nodes.add(EndpointConfig("127.0.0.1", a.port))
        nodes.add(EndpointConfig("127.0.0.1", b.port))
        let pool = MultiPool(nodes, initSize: 1, minSize: 1, maxSize: 2,
                             commandTimeout: Some(2 * Duration.second), kickUnavailable: false)
        try {
            let (keyA, keyB) = pickKeys(pool, peerA, peerB)
            pool.markUnavailable(peerA)
            @Assert(peerA, pool.peerOf(keyA))
            var failed = false
            try {
                pool.get(keyA)
            } catch (e: Exception) {
                failed = true
            }
            @Assert(true, failed)
            @Assert(Some("B"), pool.get(keyB))
            pool.markUnavailable(peerA, unavailable: false)
            @Assert(Some("A"), pool.get(keyA))
        } finally {
            pool.close()
            a.close()
            b.close()
        }
    }

    @TestCase
    public func multiMasterSlaveUnavailableAndRestore(): Unit {
        let a = serve("A")
        let a2 = serve("a")
        let b = serve("B")
        let peerA = "127.0.0.1:" + a.port.toString()
        let peerB = "127.0.0.1:" + b.port.toString()
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", a.port), [EndpointConfig("127.0.0.1", a2.port)]),
            (EndpointConfig("127.0.0.1", b.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(2 * Duration.second), kickUnavailable: false)
        try {
            var keyA = ""
            var keyB = ""
            for (i in 0..300) {
                let k = "m" + i.toString()
                let p = pool.peerOf(k)
                if (p == peerA && keyA.size == 0) { keyA = k }
                if (p == peerB && keyB.size == 0) { keyB = k }
            }
            // 读分流：A 分片有可达从节点 a2 → 只读带键命令读从
            @Assert(Some("a"), pool.get(keyA))
            pool.markUnavailable(peerA)
            var failed = false
            try {
                pool.get(keyA)
            } catch (e: Exception) {
                failed = true
            }
            @Assert(true, failed)
            @Assert(Some("B"), pool.get(keyB))
            pool.markUnavailable(peerA, unavailable: false)
            @Assert(false, pool.isUnavailable(peerA))
            // 恢复后重建主从分片：写走主并记录读己之写，同线程读回主；新线程读仍分流到从
            @Assert(true, pool.set(keyA, "v"))
            @Assert(Some("A"), pool.get(keyA))
        } finally {
            pool.close()
            a.close()
            a2.close()
            b.close()
        }
    }
}
