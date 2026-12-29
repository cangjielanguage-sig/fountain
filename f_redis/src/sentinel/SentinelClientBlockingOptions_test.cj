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
package fountain::f_redis.sentinel

import std.collection.{ArrayList, HashMap}
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*
import fountain::f_redis.config.{BlockingPoolOptions, EndpointConfig}
import fountain::f_redis.exception.{PoolExhaustedException, RedisErrorException}
import fountain::f_redis.pool.{ClientPool, TestFakeRedis}

private class SentinelBlockingScript {
    let masterPorts = HashMap<String, UInt16>()

    func handle(command: String, args: ArrayList<String>): String {
        if (command == "HELLO") {
            return "%1\r\n+proto\r\n:3\r\n"
        }
        if (command == "PING") {
            return "+PONG\r\n"
        }
        if (command == "GET") {
            return "$2\r\nok\r\n"
        }
        if (command == "SENTINEL" && args.size > 1) {
            if (args[1] == "GET-MASTER-ADDR-BY-NAME" && args.size > 2) {
                let port = masterPorts.get(args[2]) ?? UInt16(0)
                let p = port.toString()
                return "*2\r\n$9\r\n127.0.0.1\r\n$" + p.size.toString() + "\r\n" + p + "\r\n"
            }
            if (args[1] == "REPLICAS") {
                return "*0\r\n"
            }
        }
        return "*0\r\n"
    }
}

private func dataClientPool(client: SentinelClient): ClientPool {
    let pool = match (client.dataPool) {
        case Some(p) => p
        case None => throw RedisErrorException("sentinel data pool was not created")
    }
    if (let cp: ClientPool <- pool) {
        return cp
    }
    throw RedisErrorException("sentinel data pool is not a ClientPool")
}

private func expectBlockingCapacity(pool: ClientPool): Unit {
    let (node, borrowed) = pool.borrowBlocking()
    var rejected = false
    try {
        pool.borrowBlocking()
    } catch (e: PoolExhaustedException) {
        rejected = true
    }
    @Assert(true, rejected)
    pool.releaseBlocking(node, borrowed)
}

@Test
public class SentinelClientBlockingOptions_test {
    private func blockingOptions(): BlockingPoolOptions {
        return BlockingPoolOptions(maxSize: 1, borrowTimeout: 50 * Duration.millisecond,
                                   checkOnBorrowing: false, checkOnReturning: false)
    }

    @TestCase
    public func blockingOptionsSurviveInitialBuildAndTopologyRebuild(): Unit {
        let script = SentinelBlockingScript()
        let sentinelFake = TestFakeRedis({ c: String, a: ArrayList<String> => script.handle(c, a) })
        let master1 = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$2\r\nok\r\n" }
            else { "+OK\r\n" }
        })
        let master2 = TestFakeRedis({ c: String, a: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$2\r\nok\r\n" }
            else { "+OK\r\n" }
        })
        script.masterPorts["mymaster"] = master1.port
        let client = SentinelClient(EndpointConfig("127.0.0.1", sentinelFake.port), "mymaster",
                                    timeout: Some(1 * Duration.second),
                                    initSize: 0, minSize: 0, maxSize: 1,
                                    checkOnBorrowing: false, checkOnReturning: false,
                                    blocking: blockingOptions())
        try {
            @Assert(Some("ok"), client.get("k"))
            expectBlockingCapacity(dataClientPool(client))

            // 拓扑变化触发重建后的数据池继续使用同一阻塞池配置
            script.masterPorts["mymaster"] = master2.port
            client.refreshShard()
            @Assert(Some("ok"), client.get("k"))
            expectBlockingCapacity(dataClientPool(client))
        } finally {
            client.close()
            sentinelFake.close()
            master1.close()
            master2.close()
        }
    }

    @TestCase
    public func blockingOptionsApplyToMultiMasterTopology(): Unit {
        let script = SentinelBlockingScript()
        let sentinelFake = TestFakeRedis({ c: String, a: ArrayList<String> => script.handle(c, a) })
        let entered = AtomicBool(false)
        let release = AtomicBool(false)
        let dataHandler = { c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$2\r\nok\r\n" }
            else if (c == "BLPOP") {
                entered.store(true)
                while (!release.load()) {
                    sleep(10 * Duration.millisecond)
                }
                "*-1\r\n"
            } else { "+OK\r\n" }
        }
        let master1 = TestFakeRedis(dataHandler)
        let master2 = TestFakeRedis(dataHandler)
        script.masterPorts["m1"] = master1.port
        script.masterPorts["m2"] = master2.port
        let client = SentinelClient([EndpointConfig("127.0.0.1", sentinelFake.port)], ["m1", "m2"],
                                    timeout: Some(1 * Duration.second),
                                    initSize: 0, minSize: 0, maxSize: 1,
                                    checkOnBorrowing: false, checkOnReturning: false,
                                    blocking: BlockingPoolOptions(maxSize: 1, borrowTimeout: 50 * Duration.millisecond,
                                                                  commandTimeout: Some(2 * Duration.second),
                                                                  checkOnBorrowing: false, checkOnReturning: false))
        try {
            spawn {
                try {
                    let _v = client.blpop(["l"], 5 * Duration.second)
                } catch (e: Exception) {}
            }
            for (_ in 0..100) {
                if (entered.load()) {
                    break
                }
                sleep(10 * Duration.millisecond)
            }
            @Assert(true, entered.load())
            var message = ""
            var rejected = false
            try {
                let _v = client.blpop(["l"], 5 * Duration.second)
            } catch (e: PoolExhaustedException) {
                rejected = true
                message = e.message
            }
            @Assert(true, rejected)
            @Assert(true, message.contains("max 1"))
            @Assert(true, message.contains("50ms"))
        } finally {
            release.store(true)
            sleep(30 * Duration.millisecond)
            client.close()
            sentinelFake.close()
            master1.close()
            master2.close()
        }
    }
}
