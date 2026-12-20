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

import std.collection.ArrayList
import fountain::f_util.Crc16

/**
 * Redis Cluster 的哈希槽计算：CRC16(XMODEM) 后对 16384 取模。
 *
 * 关键点是 **hash tag**：`{user1000}.following` 只对花括号内内容求 CRC16，
 * 使同组键落在同一槽；空花括号 `{}` 视为无 tag（整键参与计算）。
 * 这两条规则决定了多键命令能否在一个节点上原子执行，算错会直接产生 `CROSSSLOT`。
 */
public const SLOT_COUNT: Int64 = 16384

/**
 * Redis 用的 CRC16 = **CRC-16/XMODEM**（poly=0x1021、init=0x0000、非反射）。
 *
 * 复用 `f_util` 的通用实现，避免自己维护一份查表/位运算（那样只能在本模块被验证，
 * 而 `f_util` 的实现已被其自身用例覆盖全部变体）。
 */
public func crc16(bytes: Array<Byte>): UInt16 {
    return Crc16.xmodem.compute(bytes)
}

/** 取 hash tag 内的字节；无 tag 或空 tag 时返回整键。 */
public func hashTagOf(key: String): Array<Byte> {
    let bytes = key.toArray()
    let open = indexOf(bytes, 123) // '{'
    if (open.isNone()) {
        return bytes
    }
    let close = indexOfFrom(bytes, 125, open.getOrThrow() + 1) // '}'
    if (close.isNone()) {
        return bytes
    }
    let start = open.getOrThrow() + 1
    let end = close.getOrThrow()
    if (end == start) {
        return bytes
    }
    let out = ArrayList<Byte>()
    for (i in start..end) {
        out.add(bytes[i])
    }
    return out.toArray()
}

/** 键 → 槽号（0..16383）。 */
public func slotOf(key: String): Int64 {
    return Int64(crc16(hashTagOf(key))) % SLOT_COUNT
}

private func indexOf(bytes: Array<Byte>, target: Byte): ?Int64 {
    var i = 0
    while (i < bytes.size) {
        if (bytes[i] == target) {
            return Some(i)
        }
        i += 1
    }
    return None
}

private func indexOfFrom(bytes: Array<Byte>, target: Byte, from: Int64): ?Int64 {
    var i = from
    while (i < bytes.size) {
        if (bytes[i] == target) {
            return Some(i)
        }
        i += 1
    }
    return None
}
