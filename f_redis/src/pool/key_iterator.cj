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

import std.collection.ArrayList

/**
 * 跨节点键遍历：把"每个节点各自一条 SCAN 游标链"拼成一条连续的键流。
 *
 * 游标语义（Redis SCAN）：返回 `0` 表示该节点遍历完成；**空页不代表结束**——只要游标非 0
 * 就要继续向同一节点要下一页，否则会漏键。
 *
 * 扫描动作以函数注入（`scan(node, cursor, count) -> (nextCursor, keys)`），
 * 这样遍历逻辑可以脱离网络单测；接真实 `SCAN` 需要先等 T3.4 把返回类型定型。
 */
protected class KeyIterator {
    private let nodes: ArrayList<String>
    private let scan: (String, String, Int64) -> (String, ArrayList<String>)
    private let count: Int64
    private var idx: Int64 = 0
    private var cursor = "0"
    private var buffer = ArrayList<String>()
    private var bufPos: Int64 = 0
    private var done = false

    protected init(nodes: ArrayList<String>, scan: (String, String, Int64) -> (String, ArrayList<String>),
                   count!: Int64 = 10) {
        this.nodes = nodes
        this.scan = scan
        this.count = count
    }

    protected func next(): ?String {
        while (bufPos >= buffer.size) {
            if (done) {
                return None
            }
            if (idx >= nodes.size) {
                done = true
                return None
            }
            let (next, keys) = scan(nodes[idx], cursor, count)
            buffer = keys
            bufPos = 0
            cursor = next
            if (cursor == "0") {
                idx += 1
                cursor = "0"
            }
        }
        let k = buffer[bufPos]
        bufPos += 1
        return Some(k)
    }

    /** 已遍历的节点数（供调用方统计进度）。 */
    protected func nodeIndex(): Int64 {
        return idx
    }
}
