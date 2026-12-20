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

import fountain::f_redis.config.EndpointConfig
import fountain::f_redis.exception.CrossSlotException
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

/** MultiPool 实现 Command：有键按哈希路由到子池；多键要求同节点；无键显式不支持。 */
@Test
public class MultiPoolCommand_test {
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
    public func keyedCommandRoutesToOwningNode(): Unit {
        let fakeA = TestFakeRedis(handlerFor("A"))
        let fakeB = TestFakeRedis(handlerFor("B"))
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", fakeA.port))
        cfgs.add(EndpointConfig("127.0.0.1", fakeB.port))
        let pool = MultiPool(cfgs, initSize: 1, minSize: 1, maxSize: 2,
                             commandTimeout: Some(1 * Duration.second))
        // 找到分属两个节点的键
        var keyA = ""
        var keyB = ""
        let peerA = pool.peerOf("k0")
        for (i in 1..200) {
            let k = "k" + i.toString()
            if (pool.peerOf(k) != peerA) {
                keyA = "k0"
                keyB = k
                break
            }
        }
        @Assert(true, keyB.size > 0)
        let va = pool.get(keyA)
        let vb = pool.get(keyB)
        @Assert(true, va != vb)
        @Assert(true, (va == Some("A") && vb == Some("B")) || (va == Some("B") && vb == Some("A")))
        pool.close()
        fakeA.close()
        fakeB.close()
    }

    @TestCase
    public func keylessCommandThrowsOnMultiNodePool(): Unit {
        let fakeA = TestFakeRedis(handlerFor("A"))
        let fakeB = TestFakeRedis(handlerFor("B"))
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", fakeA.port))
        cfgs.add(EndpointConfig("127.0.0.1", fakeB.port))
        let pool = MultiPool(cfgs, initSize: 0, minSize: 0, maxSize: 1,
                             commandTimeout: Some(1 * Duration.second))
        var thrown = false
        var message = ""
        try {
            pool.ping()
        } catch (e: Exception) {
            thrown = true
            message = e.message
        }
        @Assert(true, thrown)
        @Assert(true, message.contains("not supported on a multi-node pool"))
        pool.close()
        fakeA.close()
        fakeB.close()
    }

    /** V1：带 blockMilliseconds 的 TS.READ/XREAD/XREADGROUP 走独立阻塞池，普通池占满仍可执行。 */
    @TestCase
    public func conditionalBlockingCommandsUseDedicatedPool(): Unit {
        let fake = TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") {
                "%1\r\n+proto\r\n:3\r\n"
            } else if (c == "PING") {
                "+PONG\r\n"
            } else if (c == "TS.READ") {
                "+OK\r\n"
            } else if (c == "XREAD" || c == "XREADGROUP") {
                "*-1\r\n"
            } else {
                "+OK\r\n"
            }
        })
        let cfg = EndpointConfig("127.0.0.1", fake.port)
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(cfg)
        let pool = MultiPool(cfgs, initSize: 0, minSize: 0, maxSize: 1,
                             borrowTimeout: 150 * Duration.millisecond,
                             commandTimeout: Some(1 * Duration.second),
                             checkOnBorrowing: false)
        let sub = pool.poolOf(cfg.peer())
        let held = sub.borrowRaw()
        try {
            let _ts = pool.tsRead("ts", "0", blockMilliseconds: Some(1))
            let keys: Array<String> = ["s"]
            let ids: Array<String> = ["0"]
            @Assert(true, pool.xread(keys, ids, blockMilliseconds: Some(1)).isNone())
            @Assert(true, pool.xreadgroup("g", "c", keys, ids, blockMilliseconds: Some(1)).isNone())
        } finally {
            try {
                sub.releaseClient(held)
            } catch (e: Exception) {
                held.close()
            }
            pool.close()
            fake.close()
        }
    }

    /** V3：SORT BY/GET 外部键跨节点时在发送前拒绝。 */
    @TestCase
    public func sortExternalKeysAreValidatedOnMultiPool(): Unit {
        let fakeA = TestFakeRedis(handlerFor("A"))
        let fakeB = TestFakeRedis(handlerFor("B"))
        let cfgs = ArrayList<EndpointConfig>()
        cfgs.add(EndpointConfig("127.0.0.1", fakeA.port))
        cfgs.add(EndpointConfig("127.0.0.1", fakeB.port))
        let pool = MultiPool(cfgs, initSize: 0, minSize: 0, maxSize: 2,
                             commandTimeout: Some(1 * Duration.second))
        let peerA = "127.0.0.1:" + fakeA.port.toString()
        var keyA = ""
        var keyB = ""
        for (i in 0..500) {
            let k = "sortx:" + i.toString()
            if (pool.peerOf(k) == peerA && keyA.size == 0) { keyA = k }
            if (pool.peerOf(k) != peerA && keyB.size == 0) { keyB = k }
        }
        @Assert(true, keyA.size > 0 && keyB.size > 0)
        try {
            var rejected = false
            try {
                let _ = pool.sort(keyA, byPattern: Some(keyB + "->f"))
            } catch (e: CrossSlotException) {
                rejected = true
            }
            @Assert(true, rejected)
            rejected = false
            try {
                let _ = pool.sortStore(keyA, keyA, getPatterns: [keyB + "->f"])
            } catch (e: CrossSlotException) {
                rejected = true
            }
            @Assert(true, rejected)
        } finally {
            pool.close()
            fakeA.close()
            fakeB.close()
        }
    }
}
