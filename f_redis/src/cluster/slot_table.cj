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

import std.collection.{ArrayList, HashSet}
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.value.ClusterSlot

/**
 * 集群槽表：**不可变**的槽区间列表（`SlotRange` 按起点升序、互不重叠、完整覆盖 0..16383）。
 *
 * 读路径用 `lookup(slot)` 做区间二分；拓扑变化时构造新表并整体替换（`ClusterClient` 用
 * `AtomicReference<SlotTable>` 存储），旧表仍可被并发读，不需要锁。
 */
public class SlotTable {
    private let starts: ArrayList<Int64>
    private let ends: ArrayList<Int64>
    private let nodes: ArrayList<String>

    private init(starts: ArrayList<Int64>, ends: ArrayList<Int64>, nodes: ArrayList<String>) {
        this.starts = starts
        this.ends = ends
        this.nodes = nodes
    }

    /** 空表（槽未覆盖；仅作为构造初值，`shardAt` 会触发刷新）。 */
    public static func empty(): SlotTable {
        return SlotTable(ArrayList<Int64>(), ArrayList<Int64>(), ArrayList<String>())
    }

    /** 退化形式：全部 16384 个槽归同一个节点（单节点集群/测试）。 */
    public static func single(node: String): SlotTable {
        let starts = ArrayList<Int64>()
        let ends = ArrayList<Int64>()
        let nodes = ArrayList<String>()
        starts.add(0)
        ends.add(SLOT_COUNT - 1)
        nodes.add(node)
        return SlotTable(starts, ends, nodes)
    }

    /** 从 `(start, end, node)` 三元组构造；校验边界、无重叠、完整覆盖。 */
    public static func fromRanges(ranges: Array<(Int64, Int64, String)>): SlotTable {
        let items = ArrayList<(Int64, Int64, String)>()
        for (r in ranges) {
            items.add(r)
        }
        // 按 start 插入排序（区间数远小于槽数，避免依赖集合排序 API）
        var i = 1
        while (i < items.size) {
            let cur = items[i]
            var j = i - 1
            while (j >= 0 && items[j][0] > cur[0]) {
                items[j + 1] = items[j]
                j -= 1
            }
            items[j + 1] = cur
            i += 1
        }
        let starts = ArrayList<Int64>()
        let ends = ArrayList<Int64>()
        let nodes = ArrayList<String>()
        var expected: Int64 = 0
        for ((s, e, n) in items) {
            if (s < 0 || e < s || e >= SLOT_COUNT) {
                throw RedisErrorException("invalid cluster slot range: ${s}..${e}")
            }
            if (s < expected) {
                throw RedisErrorException("cluster slot ranges overlap at slot ${s}")
            }
            if (s > expected) {
                throw RedisErrorException("cluster slot ranges leave gap at slot ${expected}")
            }
            starts.add(s)
            ends.add(e)
            nodes.add(n)
            expected = e + 1
        }
        if (expected != SLOT_COUNT) {
            throw RedisErrorException("cluster slot ranges do not cover 0..${SLOT_COUNT - 1}")
        }
        return SlotTable(starts, ends, nodes)
    }

    /** 从 `CLUSTER SLOTS` 解析结果构造（每个区间映射到主节点 `host:port`）。 */
    public static func fromSlots(slots: ArrayList<ClusterSlot>): SlotTable {
        let ranges = ArrayList<(Int64, Int64, String)>()
        for (s in slots) {
            ranges.add((s.start, s.end, s.master.endpoint()))
        }
        return fromRanges(ranges.toArray())
    }

    /** 槽 → 节点 `host:port`；未覆盖返回 `None`（越界也返回 `None`）。 */
    public func lookup(slot: Int64): ?String {
        if (slot < 0 || slot >= SLOT_COUNT || starts.size == 0) {
            return None
        }
        var lo: Int64 = 0
        var hi: Int64 = starts.size - 1
        while (lo <= hi) {
            let mid = (lo + hi) / 2
            if (slot < starts[mid]) {
                hi = mid - 1
            } else if (slot > ends[mid]) {
                lo = mid + 1
            } else {
                return Some(nodes[mid])
            }
        }
        return None
    }

    /**
     * 不可变更新：把 `[start, end]` 改归 `node`（跨越的旧区间被裁剪/内部切开），返回新表；
     * 原表不受影响。结果仍须完整覆盖。
     */
    public func withRange(start: Int64, end: Int64, node: String): SlotTable {
        if (start < 0 || end < start || end >= SLOT_COUNT) {
            throw RedisErrorException("invalid cluster slot range: ${start}..${end}")
        }
        let out = ArrayList<(Int64, Int64, String)>()
        for (i in 0..starts.size) {
            let s = starts[i]
            let e = ends[i]
            let n = nodes[i]
            if (e < start || s > end) {
                out.add((s, e, n))
            } else {
                if (s < start) {
                    out.add((s, start - 1, n))
                }
                if (e > end) {
                    out.add((end + 1, e, n))
                }
            }
        }
        out.add((start, end, node))
        return fromRanges(out.toArray())
    }

    /** 表内出现过的全部节点。 */
    public func allNodes(): HashSet<String> {
        let out = HashSet<String>()
        for (n in nodes) {
            out.add(n)
        }
        return out
    }

    public func rangeCount(): Int64 {
        return starts.size
    }
}
