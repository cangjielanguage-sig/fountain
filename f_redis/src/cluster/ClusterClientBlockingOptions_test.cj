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
package fountain::f_redis.cluster

import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig}
import fountain::f_redis.exception.{PoolExhaustedException, RedisErrorException}
import fountain::f_redis.pool.{ClientPool, MasterSlavePool, TestFakeRedis}

private class ClusterBlockingNode {
    var port: UInt16 = 0
    var ownerPort: UInt16 = 0
    var ownerReplicaPort: UInt16 = 0

    func handle(command: String, _: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "CLUSTER") {
            let owner = if (ownerPort == 0) { port } else { ownerPort }
            let op = owner.toString()
            let masterEntry = "*3\r\n$9\r\n127.0.0.1\r\n$" + op.size.toString() + "\r\n" + op + "\r\n$5\r\nid-a1\r\n"
            if (ownerReplicaPort == 0) {
                return "*1\r\n*3\r\n:0\r\n:16383\r\n" + masterEntry
            }
            let rp = ownerReplicaPort.toString()
            let replicaEntry = "*3\r\n$9\r\n127.0.0.1\r\n$" + rp.size.toString() + "\r\n" + rp + "\r\n$5\r\nid-a2\r\n"
            return "*1\r\n*4\r\n:0\r\n:16383\r\n" + masterEntry + replicaEntry
        }
        if (command == "GET") {
            return "$2\r\nok\r\n"
        }
        return "+OK\r\n"
    }
}

private func expectClusterBlockingCapacity(pool: ClientPool): Unit {
    let (node, client) = pool.borrowBlocking()
    var rejected = false
    try {
        pool.borrowBlocking()
    } catch (e: PoolExhaustedException) {
        rejected = true
    }
    @Assert(true, rejected)
    pool.releaseBlocking(node, client)
}

private func expectClusterMasterSlaveBlockingCapacity(pool: MasterSlavePool): Unit {
    let (node, client) = pool.borrowBlocking()
    var rejected = false
    try {
        pool.borrowBlocking()
    } catch (e: PoolExhaustedException) {
        rejected = true
    }
    @Assert(true, rejected)
    pool.releaseBlocking(node, client)
}

@Test
public class ClusterBlockingOptions_test {
    private func blockingOptions(): BlockingPoolOptions {
        return BlockingPoolOptions(maxSize: 1, borrowTimeout: 50 * Duration.millisecond,
                                   checkOnBorrowing: false, checkOnReturning: false)
    }

    @TestCase
    public func blockingOptionsSurviveShardRefreshAndReplicaTopology(): Unit {
        let nodeA = ClusterBlockingNode()
        let nodeB = ClusterBlockingNode()
        let nodeC = ClusterBlockingNode()
        let fakeA = TestFakeRedis({ c: String, a: ArrayList<String> => nodeA.handle(c, a) })
        let fakeB = TestFakeRedis({ c: String, a: ArrayList<String> => nodeB.handle(c, a) })
        let fakeC = TestFakeRedis({ c: String, a: ArrayList<String> => nodeC.handle(c, a) })
        nodeA.port = fakeA.port
        nodeB.port = fakeB.port
        nodeC.port = fakeC.port
        let peerB = "127.0.0.1:" + fakeB.port.toString()
        let client = ClusterClient([EndpointConfig("127.0.0.1", fakeA.port)],
                                   commandTimeout: Some(1 * Duration.second),
                                   initSize: 0, minSize: 0, maxSize: 1,
                                   checkOnBorrowing: false,
                                   blocking: blockingOptions())
        try {
            @Assert(Some("ok"), client.get("foo"))
            let firstPool = match (client.pools.get("127.0.0.1:" + fakeA.port.toString())) {
                case Some(p) => p
                case None => throw RedisErrorException("shard pool for node A missing")
            }
            var checkedA = false
            if (let cp: ClientPool <- firstPool) {
                checkedA = true
                expectClusterBlockingCapacity(cp)
            }
            @Assert(true, checkedA)

            // 槽表刷新后分片迁移到 B（带从节点 C），新建分片池仍带阻塞池配置
            nodeA.ownerPort = fakeB.port
            nodeA.ownerReplicaPort = fakeC.port
            client.refreshSlots()
            @Assert(Some("ok"), client.get("foo"))
            let secondPool = match (client.pools.get(peerB)) {
                case Some(p) => p
                case None => throw RedisErrorException("shard pool for node B missing")
            }
            var checkedB = false
            if (let msp: MasterSlavePool <- secondPool) {
                checkedB = true
                expectClusterMasterSlaveBlockingCapacity(msp)
            }
            @Assert(true, checkedB)
        } finally {
            client.close()
            fakeA.close()
            fakeB.close()
            fakeC.close()
        }
    }
}
