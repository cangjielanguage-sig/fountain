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


/** 从 SORT BY/GET 模式中提取可静态校验的键；含通配符/`#`/`nosort` 时返回 None。 */
public func externalKeyOfPattern(pattern: String): ?String {
    let bytes = pattern.toArray()
    if (bytes.size == 0) {
        return None
    }
    var arrow = -1
    var i = 0
    while (i + 1 < bytes.size) {
        if (bytes[i] == 45 && bytes[i + 1] == 62) { // "->"
            arrow = i
            break
        }
        i += 1
    }
    let end = if (arrow >= 0) { arrow } else { bytes.size }
    var out = ""
    for (j in 0..end) {
        let b = bytes[j]
        if (b == 42 || b == 63 || b == 91 || b == 35) { // '*', '?', '[', '#'
            return None
        }
        out += String.fromUtf8([UInt8(b)])
    }
    if (out.size == 0 || out == "nosort") {
        return None
    }
    return Some(out)
}
