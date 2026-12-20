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

import std.collection.{ArrayList, HashSet}

/**
 * 跨节点键遍历：把"每个节点各自的键来源"拼成一条连续键流（全库遍历规范）。
 *
 * 两种模式（工厂构造）：
 * - `byScan`：逐节点推进 `SCAN` 游标链；游标返回 `0` 表示该节点完成（**空页不等于结束**）；
 * - `byKeys`：一次性模式——逐节点 `KEYS` 取回全部匹配键（仅适合小库/离线任务）。
 *
 * `dedup = true`（默认）时对已产出键去重（`SCAN` 可能重复返回同一键；不承诺强一致清单）。
 * 键为 `String`；二进制键场景目前按 UTF-8 文本处理（仓颉侧无独立字节键重载）。
 */
public class KeyIterator {
    private let nodes: ArrayList<String>
    private let scanFn: ?((String, String, Int64) -> (String, ArrayList<String>))
    private let keysFn: ?((String) -> ArrayList<String>)
    private let count: Int64
    private let dedup: Bool
    private let seenLimit: Int64
    private let seen = HashSet<String>()
    private let seenOrder = ArrayList<String>()
    private var idx: Int64 = 0
    private var cursor = "0"
    private var buffer = ArrayList<String>()
    private var bufPos: Int64 = 0
    private var done = false

    /** 兼容旧用法：扫描模式构造（包内可见）。 */
    protected init(nodes: ArrayList<String>, scan: (String, String, Int64) -> (String, ArrayList<String>),
                   count!: Int64 = 10) {
        this.nodes = nodes
        this.scanFn = Some(scan)
        this.keysFn = None
        this.count = count
        this.dedup = false
        this.seenLimit = 100000
    }

    private init(nodes: ArrayList<String>, scanFn: ?((String, String, Int64) -> (String, ArrayList<String>)),
                 keysFn: ?((String) -> ArrayList<String>), count: Int64, dedup: Bool, seenLimit: Int64) {
        this.nodes = nodes
        this.scanFn = scanFn
        this.keysFn = keysFn
        this.count = count
        this.dedup = dedup
        this.seenLimit = if (seenLimit <= 0) { 100000 } else { seenLimit }
    }

    /** 扫描模式：`scan(node, cursor, count) -> (nextCursor, keys)`；游标 `"0"` 标记单节点结束。 */
    public static func byScan(nodes: Array<String>,
                              scan: (String, String, Int64) -> (String, ArrayList<String>),
                              count!: Int64 = 10, dedup!: Bool = true, seenLimit!: Int64 = 100000): KeyIterator {
        let list = ArrayList<String>()
        for (n in nodes) {
            list.add(n)
        }
        return KeyIterator(list, Some(scan), None, count, dedup, seenLimit)
    }

    /** 一次性模式：`keys(node) -> 该节点全部匹配键`。 */
    public static func byKeys(nodes: Array<String>, keys: (String) -> ArrayList<String>,
                              dedup!: Bool = true, seenLimit!: Int64 = 100000): KeyIterator {
        let list = ArrayList<String>()
        for (n in nodes) {
            list.add(n)
        }
        return KeyIterator(list, None, Some(keys), 0, dedup, seenLimit)
    }

    public func next(): ?String {
        while (true) {
            while (bufPos >= buffer.size) {
                if (done) {
                    return None
                }
                if (idx >= nodes.size) {
                    done = true
                    return None
                }
                match (keysFn) {
                    case Some(kf) =>
                        buffer = kf(nodes[idx])
                        bufPos = 0
                        idx += 1
                    case None =>
                        let scan = scanFn.getOrThrow()
                        let (next, keys) = scan(nodes[idx], cursor, count)
                        buffer = keys
                        bufPos = 0
                        cursor = next
                        if (cursor == "0") {
                            idx += 1
                            cursor = "0"
                        }
                }
            }
            let k = buffer[bufPos]
            bufPos += 1
            if (dedup) {
                if (seen.contains(k)) {
                    continue
                }
                if (seen.size >= seenLimit) {
                    let evict = seenOrder.remove(at: 0)
                    seen.remove(evict)
                }
                seen.add(k)
                seenOrder.add(k)
            }
            return Some(k)
        }
        return None
    }

    /** 已开始处理的节点数（供调用方统计进度）。 */
    public func nodeIndex(): Int64 {
        return idx
    }
}
