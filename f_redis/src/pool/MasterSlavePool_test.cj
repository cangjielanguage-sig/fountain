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

import fountain::f_redis.client.SingleClient
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.{ConnectionException, PoolExhaustedException}
import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class MasterSlavePool_test {
    private func serve(): TestFakeRedis {
        return TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$1\r\nv\r\n" }
            else { "+OK\r\n" }
        })
    }

    @TestCase
    public func activeIsMasterAndSwitchWorks(): Unit {
        let master = serve()
        let replica = serve()
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", master.port), [EndpointConfig("127.0.0.1", replica.port)],
                                   initSize: 1, minSize: 1, maxSize: 1,
                                   commandTimeout: Some(1 * Duration.second))
        try {
            @Assert("127.0.0.1:" + master.port.toString(), pool.activeNode())
            let (node1, c1) = pool.borrow()
            @Assert(pool.activeNode(), node1)
            @Assert(Some("v"), c1.get("k"))
            pool.release(node1, c1)
            @Assert(0, replica.accepted.load())
            pool.switchActive("127.0.0.1", replica.port)
            @Assert("127.0.0.1:" + replica.port.toString(), pool.activeNode())
            let (node2, c2) = pool.borrow()
            @Assert("127.0.0.1:" + replica.port.toString(), node2)
            @Assert(Some("v"), c2.get("k"))
            pool.release(node2, c2)
            @Assert(true, replica.accepted.load() > 0)
        } finally {
            pool.close()
            master.close()
            replica.close()
        }
    }

    @TestCase
    public func switchingToUnknownNodeThrows(): Unit {
        let master = serve()
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", master.port), [],
                                   initSize: 0, minSize: 0, maxSize: 1)
        try {
            var failed = false
            try {
                pool.switchActive("127.0.0.1", 1)
            } catch (e: Exception) {
                failed = true
            }
            @Assert(true, failed)
        } finally {
            pool.close()
            master.close()
        }
    }

    @TestCase
    public func switchingToCurrentIsIdempotent(): Unit {
        let master = serve()
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", master.port), [],
                                   initSize: 0, minSize: 0, maxSize: 1)
        try {
            let key = pool.activeNode()
            pool.switchActive("127.0.0.1", master.port)
            @Assert(key, pool.activeNode())
        } finally {
            pool.close()
            master.close()
        }
    }

    /** W8：并发 switchActive 与 borrow/release 不抛错、不串池。 */
    @TestCase
    public func concurrentSwitchActiveWithBorrowRelease(): Unit {
        let m1 = TestFakeRedis(testHandlerByTag("A"))
        let m2 = TestFakeRedis(testHandlerByTag("B"))
        let pool = MasterSlavePool(EndpointConfig("127.0.0.1", m1.port),
                                   [EndpointConfig("127.0.0.1", m2.port)],
                                   initSize: 0, minSize: 0, maxSize: 4,
                                   commandTimeout: Some(1 * Duration.second),
                                   checkOnBorrowing: false, readFromReplicas: false)
        try {
            let done = AtomicInt64(0)
            let errors = AtomicInt64(0)
            let reads = AtomicInt64(0)
            // 切换线程：在 M1/M2 之间来回切换 active
            spawn {
                for (i in 0..40) {
                    try {
                        if (i % 2 == 0) {
                            pool.switchActive("127.0.0.1", m2.port)
                        } else {
                            pool.switchActive("127.0.0.1", m1.port)
                        }
                    } catch (e: Exception) {
                        errors.fetchAdd(1)
                    }
                    sleep(2 * Duration.millisecond)
                }
                done.fetchAdd(1)
            }
            for (_ in 0..2) {
                spawn {
                    for (_ in 0..40) {
                        var node = ""
                        var client: ?SingleClient = None
                        try {
                            let pair = pool.borrow()
                            node = pair[0]
                            client = Some(pair[1])
                            let v = pair[1].get("k")
                            if (v == Some("A") || v == Some("B")) {
                                reads.fetchAdd(1)
                            } else {
                                errors.fetchAdd(1)
                            }
                            pool.release(node, pair[1])
                            client = None
                        } catch (e: ConnectionException) {
                            // 切换窗口内旧快照池已关闭属预期：不归到串扰错误
                            match (client) {
                                case Some(c) =>
                                    try {
                                        pool.releaseAfterFailure(node, c)
                                    } catch (e2: Exception) {
                                        c.close()
                                    }
                                case None => ()
                            }
                        } catch (e: PoolExhaustedException) {
                            // 旧池关闭与借出竞态也可能返回 None；同样属切换窗口预期
                            match (client) {
                                case Some(c) =>
                                    try {
                                        pool.releaseAfterFailure(node, c)
                                    } catch (e2: Exception) {
                                        c.close()
                                    }
                                case None => ()
                            }
                        } catch (e: Exception) {
                            errors.fetchAdd(1)
                            match (client) {
                                case Some(c) =>
                                    try {
                                        pool.releaseAfterFailure(node, c)
                                    } catch (e2: Exception) {
                                        c.close()
                                    }
                                case None => ()
                            }
                        }
                        sleep(1 * Duration.millisecond)
                    }
                    done.fetchAdd(1)
                }
            }
            var waited = 0
            while (done.load() < 3 && waited < 600) {
                sleep(10 * Duration.millisecond)
                waited += 1
            }
            @Assert(3, done.load())
            @Assert(0, errors.load())
            @Assert(true, reads.load() > 0)
        } finally {
            pool.close()
            m1.close()
            m2.close()
        }
    }
}
