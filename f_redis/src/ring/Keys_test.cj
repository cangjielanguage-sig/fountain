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
package fountain::f_redis.ring

import fountain::f_redis.exception.CrossSlotException
import fountain::f_redis.exception.RedisErrorException
import std.collection.ArrayList
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Keys_test {
    private func ring3(): HashRing {
        let r = HashRing()
        r.addNode("a:6379")
        r.addNode("b:6379")
        r.addNode("c:6379")
        return r
    }

    private func argv(items: Array<String>): Array<String> {
        return items
    }

    @TestCase
    public func singleKeyRoutesToItsNode(): Unit {
        let r = ring3()
        let peer = sameNodeOrThrow(r, argv(["user:1"]))
        @Assert(true, peer == "a:6379" || peer == "b:6379" || peer == "c:6379")
    }

    @TestCase
    public func duplicatedSameKeyIsFine(): Unit {
        let r = ring3()
        let a = sameNodeOrThrow(r, argv(["k:1"]))
        let b = sameNodeOrThrow(r, argv(["k:1", "k:1"]))
        @Assert(a, b)
    }

    @TestCase
    public func keysInDifferentNodesAreRejected(): Unit {
        let r = ring3()
        // 找一对落在不同节点的键（160 虚拟节点下必然存在）
        var pair: Array<String> = []
        for (i in 0..200) {
            let k1 = "k:" + i.toString()
            let p1 = r.route(k1) ?? ""
            for (j in i + 1..200) {
                let k2 = "k:" + j.toString()
                if ((r.route(k2) ?? "") != p1) {
                    pair = [k1, k2]
                    break
                }
            }
            if (pair.size == 2) {
                break
            }
        }
        @Assert(2, pair.size)
        var failed = false
        try {
            sameNodeOrThrow(r, pair)
        } catch (e: CrossSlotException) {
            failed = true
            // 消息里应能看出是哪两个节点
            @Assert(true, e.message.size > 0)
        }
        @Assert(true, failed)
    }

    @TestCase
    public func emptyKeysRejected(): Unit {
        let r = ring3()
        var failed = false
        try {
            sameNodeOrThrow(r, argv([]))
        } catch (e: RedisErrorException) {
            failed = true
        }
        @Assert(true, failed)
    }

    @TestCase
    public func emptyRingRejected(): Unit {
        let r = HashRing()
        var failed = false
        try {
            sameNodeOrThrow(r, argv(["k"]))
        } catch (e: RedisErrorException) {
            failed = true
        }
        @Assert(true, failed)
    }
}
