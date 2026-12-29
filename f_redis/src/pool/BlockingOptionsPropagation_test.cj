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
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig}
import fountain::f_redis.exception.{PoolExhaustedException, RedisErrorException}

private func serveNode(tag: String): TestFakeRedis {
    return TestFakeRedis({ c: String, _: ArrayList<String> =>
        if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
        else if (c == "PING") { "+PONG\r\n" }
        else if (c == "GET") { "$" + tag.size.toString() + "\r\n" + tag + "\r\n" }
        else { "+OK\r\n" }
    })
}

private func singleBlockingOptions(): BlockingPoolOptions {
    return BlockingPoolOptions(maxSize: 1, borrowTimeout: 50 * Duration.millisecond,
                               checkOnBorrowing: false, checkOnReturning: false)
}

private func expectClientPoolBlockingCapacity(pool: ClientPool): Unit {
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

private func expectMasterSlaveBlockingCapacity(pool: MasterSlavePool): Unit {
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
public class BlockingOptionsPropagation_test {
    @TestCase
    public func masterSlavePropagatesBlockingOptionsToActiveReplicaAndSwitchedPools(): Unit {
        let master = serveNode("M")
        let replica = serveNode("R")
        let masterPeer = "127.0.0.1:" + master.port.toString()
        let replicaPeer = "127.0.0.1:" + replica.port.toString()
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", master.port),
                                   [EndpointConfig("127.0.0.1", replica.port)],
                                   initSize: 0, minSize: 0, maxSize: 2,
                                   commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false, blocking: singleBlockingOptions())
        try {
            expectMasterSlaveBlockingCapacity(pool)
            // 触发读分流，验证从节点懒建池继承阻塞池配置
            @Assert(Some("R"), pool.get("k"))
            let replicaPool = match (pool.replicaPools.get(replicaPeer)) {
                case Some(p) => p
                case None => throw RedisErrorException("replica pool was not created")
            }
            expectClientPoolBlockingCapacity(replicaPool)
            // 切主后重建池继续使用同一阻塞池配置
            pool.switchActive("127.0.0.1", replica.port)
            @Assert(replicaPeer, pool.activeNode())
            expectMasterSlaveBlockingCapacity(pool)
            @Assert(true, masterPeer.size > 0)
        } finally {
            pool.close()
            master.close()
            replica.close()
        }
    }

    @TestCase
    public func multiPoolPropagatesBlockingOptionsAcrossNodesAndRecovery(): Unit {
        let a = serveNode("A")
        let b = serveNode("B")
        let peerA = "127.0.0.1:" + a.port.toString()
        let peerB = "127.0.0.1:" + b.port.toString()
        let nodes = ArrayList<EndpointConfig>()
        nodes.add(EndpointConfig("127.0.0.1", a.port))
        nodes.add(EndpointConfig("127.0.0.1", b.port))
        let pool = MultiPool(nodes, initSize: 0, minSize: 0, maxSize: 2,
                             commandTimeout: Some(1 * Duration.second),
                             checkOnBorrowing: false, blocking: singleBlockingOptions())
        try {
            expectClientPoolBlockingCapacity(pool.pools[peerA])
            expectClientPoolBlockingCapacity(pool.pools[peerB])
            // 标记不可用再恢复，重建后的节点池继续使用原阻塞池配置
            pool.markUnavailable(peerA)
            pool.markUnavailable(peerA, unavailable: false)
            expectClientPoolBlockingCapacity(pool.pools[peerA])
            pool.markUnavailable(peerB)
            pool.markUnavailable(peerB, unavailable: false)
            expectClientPoolBlockingCapacity(pool.pools[peerB])
        } finally {
            pool.close()
            a.close()
            b.close()
        }
    }

    @TestCase
    public func multiMasterSlavePoolPropagatesBlockingOptionsAcrossShardsAndRecovery(): Unit {
        let a = serveNode("A")
        let b = serveNode("B")
        let peerA = "127.0.0.1:" + a.port.toString()
        let peerB = "127.0.0.1:" + b.port.toString()
        let shards: Array<(EndpointConfig, Array<EndpointConfig>)> = [
            (EndpointConfig("127.0.0.1", a.port), [])
        ]
        let pool = MultiMasterSlavePool(shards, initSize: 0, minSize: 0, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second),
                                        checkOnBorrowing: false, blocking: singleBlockingOptions())
        try {
            expectMasterSlaveBlockingCapacity(pool.masters[peerA])
            // addShard 路径
            pool.addShard(EndpointConfig("127.0.0.1", b.port), [])
            expectMasterSlaveBlockingCapacity(pool.masters[peerB])
            // 不可用恢复重建路径
            pool.markUnavailable(peerA)
            pool.markUnavailable(peerA, unavailable: false)
            expectMasterSlaveBlockingCapacity(pool.masters[peerA])
            pool.markUnavailable(peerB)
            pool.markUnavailable(peerB, unavailable: false)
            expectMasterSlaveBlockingCapacity(pool.masters[peerB])
        } finally {
            pool.close()
            a.close()
            b.close()
        }
    }
}
