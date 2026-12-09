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

import std.collection.ArrayList
import fountain::f_redis.exception.CrossSlotException
import fountain::f_redis.exception.RedisErrorException

/**
 * 多键命令的同池校验：所有键必须落在同一个节点，否则抛 `CrossSlotException`。
 *
 * 为什么必须在**发送前**校验：多键命令（`MGET`/`MSET`/`SUNION`/`RENAME`…）一旦分属不同节点，
 * 服务端要么只读到本节点的键（结果不完整），要么直接报错；而 `f_redis` 不会替用户做跨节点聚合
 * （见 04 文档"多键命令"一节），所以只能提前拒绝，让调用方自己拆分。
 *
 * 返回落在的节点 `host:port`，供调用方直接取对应池。
 */
protected func sameNodeOrThrow(ring: HashRing, keys: Array<String>): String {
    if (keys.size == 0) {
        throw RedisErrorException("multi-key command requires at least one key")
    }
    let first = ring.route(keys[0])
    match (first) {
        case None => throw RedisErrorException("hash ring is empty")
        case Some(peer) =>
            for (i in 1..keys.size) {
                match (ring.route(keys[i])) {
                    case None => throw RedisErrorException("hash ring is empty")
                    case Some(other) =>
                        if (other != peer) {
                            throw CrossSlotException(
                                "keys span multiple nodes: '${keys[0]}' -> ${peer}, '${keys[i]}' -> ${other}"
                            )
                        }
                }
            }
            return peer
    }
}
