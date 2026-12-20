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

import fountain::f_redis.resp.*
import std.collection.{ArrayList, HashMap}
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Aggregate_test {
    private func ring3(): HashRing {
        let r = HashRing()
        r.addNode("a:6379")
        r.addNode("b:6379")
        r.addNode("c:6379")
        return r
    }

    private func str(s: String): Reply {
        return ReplyBulk(s.toArray())
    }

    private func argv(items: Array<String>): Array<String> {
        return items
    }

    @TestCase
    public func partitionCoversEveryKeyExactlyOnce(): Unit {
        let r = ring3()
        let keys: Array<String> = ["k:1", "k:2", "k:3", "k:4", "k:5"]
        let parts = partitionByNode(r, keys)
        var total = 0
        let seen = ArrayList<Bool>(keys.size) { _ => false }
        for ((_, idx) in parts.groups) {
            total += idx.size
            for (i in idx) {
                @Assert(false, seen[i]) // 不允许重复出现
                seen[i] = true
            }
        }
        @Assert(keys.size, total)
        for (v in seen) {
            @Assert(true, v)
        }
    }

    @TestCase
    public func mgetMergeKeepsOriginalOrder(): Unit {
        let r = ring3()
        // 构造 4 个键，按分片结果造两组回复，验证合并后顺序与原键顺序一致
        let keys: Array<String> = ["k:1", "k:2", "k:3", "k:4"]
        let parts = partitionByNode(r, keys)
        let perNode = ArrayList<Reply>()
        for ((node, idx) in parts.groups) {
            let items = ArrayList<Reply>()
            for (i in idx) {
                items.add(str("v-" + keys[i]))
            }
            perNode.add(ReplyArray(items))
        }
        let merged = mergeReplies(MergeMode.ConcatOrdered, parts, perNode)
        if (let arr: ReplyArray <- merged) {
            @Assert(keys.size, arr.items.size)
            for (i in 0..keys.size) {
                if (let b: ReplyBulk <- arr.items[i]) {
                    @Assert("v-" + keys[i], String.fromUtf8(b.bytes))
                } else {
                    @Fail("第 ${i} 项应为批量串")
                }
            }
        } else {
            @Fail("expected ReplyArray")
        }
    }

    @TestCase
    public func delMergeSumsCounts(): Unit {
        let r = ring3()
        let keys: Array<String> = ["k:1", "k:2", "k:3", "k:4"]
        let parts = partitionByNode(r, keys)
        let perNode = ArrayList<Reply>()
        for ((_, idx) in parts.groups) {
            perNode.add(ReplyInteger(idx.size))
        }
        let merged = mergeReplies(MergeMode.Sum, parts, perNode)
        if (let i: ReplyInteger <- merged) {
            @Assert(4, i.value)
        } else {
            @Fail("expected ReplyInteger")
        }
    }

    @TestCase
    public func hitCountMergeSumsCounts(): Unit {
        let r = ring3()
        let keys: Array<String> = ["k:1", "k:2", "k:3"]
        let parts = partitionByNode(r, keys)
        let truthy = ArrayList<Reply>(parts.groups.size) { _ => ReplyInteger(1) }
        if (let b: ReplyInteger <- mergeReplies(MergeMode.HitCount, parts, truthy)) {
            @Assert(parts.groups.size, b.value)
        } else {
            @Fail("expected ReplyInteger")
        }
        let mixed = ArrayList<Reply>()
        for (i in 0..parts.groups.size) {
            mixed.add(ReplyInteger(if (i == 0) { 0 } else { 1 }))
        }
        if (let b: ReplyInteger <- mergeReplies(MergeMode.HitCount, parts, mixed)) {
            @Assert(parts.groups.size - 1, b.value)
        } else {
            @Fail("expected ReplyInteger")
        }
        var emptyRejected = false
        try {
            let _ = partitionByNode(r, Array<String>())
        } catch (e: Exception) {
            emptyRejected = true
        }
        @Assert(true, emptyRejected)
    }

    @TestCase
    public func singleNodeStillPartitions(): Unit {
        let r = HashRing()
        r.addNode("only:6379")
        let keys: Array<String> = ["a", "b", "c"]
        let parts = partitionByNode(r, keys)
        @Assert(1, parts.groups.size)
        @Assert(3, parts.groups[0][1].size)
    }
}
