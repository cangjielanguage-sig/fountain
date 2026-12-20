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
package fountain::f_redis.facade

import fountain::f_redis.command.Command
import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.pool.TestFakeRedis
import fountain::f_redis.exception.RedisErrorException
import std.time.*
import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

/** T9.4a：六入口（无需真实连接的四类）接受 kickUnavailable 并构造成功；单主忽略不报错。 */
@Test
public class FacadeKickUnavailable_test {
    @TestCase
    public func entriesAcceptKickUnavailableAndSingleMasterIgnores(): Unit {
        let a = EndpointConfig("127.0.0.1", 6390)
        let b = EndpointConfig("127.0.0.1", 6395)
        // 单主：参数接受并忽略（仅提示），不改行为
        let clients = ArrayList<Command>()
        try {
            let s1 = Redis.single(a)
            clients.add(s1)
            let s2 = Redis.single(a, kickUnavailable: true)
            clients.add(s2)
            @Assert(false, s1.isClosed())
            @Assert(false, s2.isClosed())
            let ms = Redis.masterSlave(a, replicas: [b], kickUnavailable: true)
            clients.add(ms)
            @Assert(false, ms.isClosed())
            // 多主/多主多从：参数下传到池
            let m = Redis.multi([a, b], kickUnavailable: true)
            clients.add(m)
            @Assert(false, m.isClosed())
            let mms = Redis.multiMasterSlave([MasterSlaves(a, replicas: [b])], kickUnavailable: true)
            clients.add(mms)
            @Assert(false, mms.isClosed())
        } finally {
            for (c in clients) {
                c.close()
            }
        }
    }

    /** T9.3：静态拓扑哨兵入口——四种拓扑直接建池、不建控制连接；空分片抛异常。 */
    @TestCase
    public func staticSentinelTopologyBuildsPoolsWithoutControlConnection(): Unit {
        let a = EndpointConfig("127.0.0.1", 1, connectTimeout: 50 * Duration.millisecond)
        let b = EndpointConfig("127.0.0.1", 2, connectTimeout: 50 * Duration.millisecond)
        let pools = ArrayList<Command>()
        try {
            let single = Redis.sentinel([MasterSlaves(a)])
            pools.add(single)
            @Assert(false, single.isClosed())
            let ms = Redis.sentinel([MasterSlaves(a, replicas: [b])])
            pools.add(ms)
            @Assert(false, ms.isClosed())
            let mp = Redis.sentinel([MasterSlaves(a), MasterSlaves(b)])
            pools.add(mp)
            @Assert(false, mp.isClosed())
            let mms = Redis.sentinel([MasterSlaves(a, replicas: [b]), MasterSlaves(b)])
            pools.add(mms)
            @Assert(false, mms.isClosed())
        } finally {
            for (p in pools) {
                p.close()
            }
        }
        var rejected = false
        try {
            let _ = Redis.sentinel(Array<MasterSlaves>())
        } catch (e: RedisErrorException) {
            rejected = true
        }
        @Assert(true, rejected)
    }

    /** 门面统一池参数透传：自定义容量/借出超时/检查开关可正常建池与读写。 */
    @TestCase
    public func facadePoolParamsForwarded(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$2\r\nok\r\n" }
            else { "+OK\r\n" }
        })
        let cfg = EndpointConfig("127.0.0.1", fake.port, connectTimeout: 300 * Duration.millisecond)
        let cmd = Redis.single(cfg, initSize: 0, minSize: 0, maxSize: 2,
                               borrowTimeout: 500 * Duration.millisecond,
                               commandTimeout: Some(1 * Duration.second),
                               checkOnCreation: true, checkOnBorrowing: true, checkOnReturning: true)
        let ms = Redis.masterSlave(cfg, replicas: [], initSize: 0, minSize: 0, maxSize: 2,
                                   borrowTimeout: 500 * Duration.millisecond,
                                   commandTimeout: Some(1 * Duration.second),
                                   checkOnCreation: true, checkOnBorrowing: true, checkOnReturning: true)
        try {
            @Assert(Some("ok"), cmd.get("k"))
            @Assert(Some("ok"), ms.get("k"))
        } finally {
            cmd.close()
            ms.close()
            fake.close()
        }
    }

    /** 门面广播入口：MultiPool 与 MultiMasterSlavePool 均可通过 Redis.broadcast 调用。 */
    @TestCase
    public func facadeBroadcastWorksForMultiPools(): Unit {
        let fakeA = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else { "+OK\r\n" }
        })
        let fakeB = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else { "+OK\r\n" }
        })
        let a = EndpointConfig("127.0.0.1", fakeA.port)
        let b = EndpointConfig("127.0.0.1", fakeB.port)
        let mp = Redis.multi([a, b], initSize: 1, minSize: 1, maxSize: 2,
                             commandTimeout: Some(1 * Duration.second))
        let mms = Redis.multiMasterSlave([MasterSlaves(a), MasterSlaves(b)],
                                        initSize: 1, minSize: 1, maxSize: 2,
                                        commandTimeout: Some(1 * Duration.second))
        try {
            let r1 = Redis.broadcast(mp, "FLUSHALL", [])
            @Assert(true, r1.isComplete())
            @Assert(2, r1.succeeded.size)
            let r2 = Redis.broadcast(mms, "FLUSHALL", [])
            @Assert(true, r2.isComplete())
            @Assert(2, r2.succeeded.size)
        } finally {
            mp.close()
            mms.close()
            fakeA.close()
            fakeB.close()
        }
    }
}
