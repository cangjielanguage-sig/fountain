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

import fountain::f_redis.exception.RedisErrorException
import std.unittest.*
import std.unittest.testmacro.*

/** T7.2：不可变槽表——区间二分、覆盖/重叠校验、single 退化、withRange 不可变更新。 */
@Test
public class SlotTable_test {
    @TestCase
    public func singleCoversAllSlotsAndBinarySearchFindsBoundaries(): Unit {
        let t = SlotTable.single("127.0.0.1:7000")
        @Assert(Some("127.0.0.1:7000"), t.lookup(0))
        @Assert(Some("127.0.0.1:7000"), t.lookup(8192))
        @Assert(Some("127.0.0.1:7000"), t.lookup(16383))
        @Assert(true, t.lookup(-1).isNone())
        @Assert(true, t.lookup(16384).isNone())
        @Assert(1, t.allNodes().size)
    }

    @TestCase
    public func fromRangesRequiresFullCoverageAndNoOverlap(): Unit {
        let t = SlotTable.fromRanges([(0, 8191, "a:1"), (8192, 16383, "b:1")])
        @Assert(Some("a:1"), t.lookup(8191))
        @Assert(Some("b:1"), t.lookup(8192))
        var gap = false
        try {
            SlotTable.fromRanges([(0, 8191, "a:1"), (8193, 16383, "b:1")])
        } catch (e: RedisErrorException) {
            gap = true
        }
        @Assert(true, gap)
        var overlap = false
        try {
            SlotTable.fromRanges([(0, 9000, "a:1"), (8192, 16383, "b:1")])
        } catch (e: RedisErrorException) {
            overlap = true
        }
        @Assert(true, overlap)
    }

    @TestCase
    public func withRangeReturnsNewTableAndSplitsRanges(): Unit {
        let t = SlotTable.fromRanges([(0, 8191, "a:1"), (8192, 16383, "b:1")])
        let t2 = t.withRange(4000, 12000, "c:1")
        @Assert(Some("a:1"), t.lookup(4000))
        @Assert(Some("b:1"), t.lookup(12000))
        @Assert(Some("a:1"), t2.lookup(3999))
        @Assert(Some("c:1"), t2.lookup(4000))
        @Assert(Some("c:1"), t2.lookup(12000))
        @Assert(Some("b:1"), t2.lookup(12001))
    }
}
