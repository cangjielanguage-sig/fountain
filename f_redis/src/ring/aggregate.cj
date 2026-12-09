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

import std.collection.{ArrayList, HashMap}
import fountain::f_redis.exception.RedisErrorException
import fountain::f_redis.convert.asInt
import fountain::f_redis.resp.*

/**
 * 跨节点聚合策略：可拆分的多键命令按节点分组、并发下发、再按语义合并。
 *
 * 与"拒绝跨节点"的区别：`MGET`/`MSET`/`DEL`/`UNLINK`/`EXISTS`/`TOUCH` 这类命令的每个键
 * 彼此独立，可以安全拆分；而 `RENAME`/`SMOVE`/`BLPOP`（多键存在相互依赖）**不能**拆分，
 * 仍走 `sameNodeOrThrow` 直接拒绝。
 */
internal enum MergeMode {
    /** 按原键顺序拼接（`MGET`：各节点返回的列表按原下标就位） */
    | ConcatOrdered
    /** 求和（`DEL`/`UNLINK`/`TOUCH`） */
    | Sum
    /** 全真才真（`EXISTS` 的"每个键是否都存在"语义由调用方决定，这里按 1/0 合并） */
    | AllTrue
}

/** 一次多键命令的分片计划：每个节点负责哪些原下标。 */
internal class KeyPartition {
    internal let groups: ArrayList<(String, ArrayList<Int64>)>

    internal init(groups: ArrayList<(String, ArrayList<Int64>)>) {
        this.groups = groups
    }
}

/** 按键所属节点分组，保持原下标（用于合并时还原顺序）。 */
internal func partitionByNode(ring: HashRing, keys: Array<String>): KeyPartition {
    let order = ArrayList<String>()      // 节点首次出现顺序
    let buckets = HashMap<String, ArrayList<Int64>>()
    for (i in 0..keys.size) {
        let node = match (ring.route(keys[i])) {
            case Some(p) => p
            case None => throw RedisErrorException("hash ring is empty")
        }
        if (!buckets.contains(node)) {
            buckets[node] = ArrayList<Int64>()
            order.add(node)
        }
        buckets[node].add(i)
    }
    let groups = ArrayList<(String, ArrayList<Int64>)>()
    for (node in order) {
        groups.add((node, buckets[node]))
    }
    return KeyPartition(groups)
}

/** 按策略合并各节点的回复；`results` 与 `parts.groups` 一一对应。 */
internal func mergeReplies(mode: MergeMode, parts: KeyPartition, results: ArrayList<Reply>): Reply {
    if (results.size != parts.groups.size) {
        throw RedisErrorException(
            "merge expects ${parts.groups.size} results, got ${results.size}"
        )
    }
    match (mode) {
        case ConcatOrdered =>
            var total = 0
            for ((_, idx) in parts.groups) {
                total += idx.size
            }
            let slots = ArrayList<Reply>()
            for (_ in 0..total) {
                slots.add(ReplyNull())
            }
            for (g in 0..parts.groups.size) {
                let idx = parts.groups[g][1]
                if (let arr: ReplyArray <- results[g]) {
                    if (arr.items.size != idx.size) {
                        throw RedisErrorException("node reply size mismatch: expected ${idx.size}, got ${arr.items.size}")
                    }
                    for (j in 0..idx.size) {
                        slots[idx[j]] = arr.items[j]
                    }
                } else {
                    throw RedisErrorException("ConcatOrdered expects array replies")
                }
            }
            return ReplyArray(slots)
        case Sum =>
            var total: Int64 = 0
            for (r in results) {
                total += asInt(r)
            }
            return ReplyInteger(total)
        case AllTrue =>
            for (r in results) {
                if (asInt(r) == 0) {
                    return ReplyInteger(0)
                }
            }
            return ReplyInteger(1)
    }
}
