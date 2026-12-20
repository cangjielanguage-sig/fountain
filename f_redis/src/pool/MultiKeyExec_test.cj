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
import fountain::f_redis.resp.*
import fountain::f_redis.ring.{MergeMode, partitionByNode}
import std.collection.ArrayList
import std.time.*
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class MultiKeyExec_test {
    private func serve(): TestFakeRedis {
        return TestFakeRedis({ c: String, _: ArrayList<String> =>
            if (c == "HELLO") { "%1\r\n+proto\r\n:3\r\n" }
            else if (c == "PING") { "+PONG\r\n" }
            else if (c == "MGET") { "*1\r\n$1\r\nv\r\n" }
            else if (c == "DEL") { ":1\r\n" }
            else { "+OK\r\n" }
        })
    }

    private func twoNodes(): (MultiPool, TestFakeRedis, TestFakeRedis) {
        let f1 = serve()
        let f2 = serve()
        let configs = ArrayList<EndpointConfig>()
        configs.add(EndpointConfig("127.0.0.1", f1.port))
        configs.add(EndpointConfig("127.0.0.1", f2.port))
        let mp = MultiPool(configs, initSize: 1, minSize: 1, maxSize: 1,
                           commandTimeout: Some(1 * Duration.second))
        return (mp, f1, f2)
    }

    private func pickTwoNodes(mp: MultiPool): Array<String> {
        for (i in 0..100) {
            for (j in i + 1..100) {
                let a = "k:" + i.toString()
                let b = "k:" + j.toString()
                if (mp.peerOf(a) != mp.peerOf(b)) {
                    return [a, b]
                }
            }
        }
        return []
    }

    @TestCase
    public func mgetMergesAcrossTwoNodes(): Unit {
        let (mp, f1, f2) = twoNodes()
        try {
            let keys = pickTwoNodes(mp)
            @Assert(2, keys.size)
            let merged = mp.executeMultiKey("MGET", keys, MergeMode.ConcatOrdered)
            if (let arr: ReplyArray <- merged) {
                @Assert(2, arr.items.size)
                for (item in arr.items) {
                    if (let b: ReplyBulk <- item) {
                        @Assert("v", String.fromUtf8(b.bytes))
                    } else {
                        @Fail("每项应为 $1 v")
                    }
                }
            } else {
                @Fail("expected ReplyArray")
            }
        } finally {
            mp.close()
            f1.close()
            f2.close()
        }
    }

    @TestCase
    public func delSumsAcrossNodes(): Unit {
        let (mp, f1, f2) = twoNodes()
        try {
            let keys = pickTwoNodes(mp)
            let merged = mp.executeMultiKey("DEL", keys, MergeMode.Sum)
            if (let n: ReplyInteger <- merged) {
                @Assert(2, n.value)
            } else {
                @Fail("expected ReplyInteger")
            }
        } finally {
            mp.close()
            f1.close()
            f2.close()
        }
    }
}
