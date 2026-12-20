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
import std.collection.ArrayList
import std.sync.*
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class MultiPool_test {
    private func serve(): TestFakeRedis {
        return TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "GET") { "$1\r\nv\r\n" }
            else { "+OK\r\n" }
        })
    }

    private func twoNodes(): (MultiPool, TestFakeRedis, TestFakeRedis) {
        let f1 = serve()
        let f2 = serve()
        let configs = ArrayList<EndpointConfig>()
        configs.add(EndpointConfig("127.0.0.1", f1.port))
        configs.add(EndpointConfig("127.0.0.1", f2.port))
        let mp = MultiPool(configs, maxSize: 1, commandTimeout: Some(1 * Duration.second))
        return (mp, f1, f2)
    }

    @TestCase
    public func borrowReturnsNodeOwningKey(): Unit {
        let (mp, f1, f2) = twoNodes()
        try {
            let key = "user:42"
            let expected = mp.peerOf(key)
            let (peer, client) = mp.borrow(key)
            @Assert(expected, peer)
            @Assert(Some("v"), client.get("k"))
            mp.release(peer, client)
        } finally {
            mp.close()
            f1.close()
            f2.close()
        }
    }

    @TestCase
    public func everyNodeCanBeReached(): Unit {
        let (mp, f1, f2) = twoNodes()
        try {
            let seen = ArrayList<String>()
            var i = 0
            while (seen.size < 2 && i < 1000) {
                let (peer, client) = mp.borrow("k:" + i.toString())
                if (!seen.contains(peer)) {
                    seen.add(peer)
                    @Assert(Some("v"), client.get("k"))
                }
                mp.release(peer, client)
                i += 1
            }
            @Assert(2, seen.size)
            @Assert(true, f1.accepted.load() > 0 && f2.accepted.load() > 0)
        } finally {
            mp.close()
            f1.close()
            f2.close()
        }
    }

    @TestCase
    public func closeClosesAllNodes(): Unit {
        let (mp, f1, f2) = twoNodes()
        try {
            mp.close()
            @Assert(true, mp.isClosed())
            var failed = false
            try {
                mp.borrow("k")
            } catch (e: Exception) {
                failed = true
            }
            @Assert(true, failed)
        } finally {
            mp.close()
            f1.close()
            f2.close()
        }
    }
}
