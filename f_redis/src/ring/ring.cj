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
import fountain::f_util.{murmurHash, UInt128}

/**
 * 一致性哈希环：每个节点 160 个虚拟节点，键按 `murmurHash` 的**完整 128 位**落到环上。
 *
 * 环里只存 `host:port`（不存池引用）——缩容时漏掉一个池引用就是泄漏，而漏掉一个
 * 虚拟节点只是路由少一条（04 文档 5.3）。
 */
internal class HashRing {
    private static const VNODES_PER_NODE: Int64 = 160
    private var vkeys = ArrayList<UInt128>()              // 升序
    private var owner = HashMap<UInt128, String>()
    private var nodes = HashMap<String, ArrayList<UInt128>>()

    init() {}

    func addNode(peer: String): Unit {
        if (nodes.contains(peer)) {
            return
        }
        let hashes = ArrayList<UInt128>()
        for (i in 0..VNODES_PER_NODE) {
            hashes.add(murmurHash(peer + "#" + i.toString()))
        }
        nodes[peer] = hashes
        for (h in hashes) {
            insertSorted(h)
            owner[h] = peer
        }
    }

    func removeNode(peer: String): Unit {
        match (nodes.get(peer)) {
            case None => return
            case Some(hashes) =>
                for (h in hashes) {
                    removeSorted(h)
                    owner.remove(h)
                }
                nodes.remove(peer)
        }
    }

    /** 环上第一个 >= 键哈希的虚拟节点；越过末尾则回绕到最小。 */
    func route(key: String): ?String {
        if (vkeys.size == 0) {
            return None
        }
        let idx = lowerBound(murmurHash(key))
        let h = if (idx >= vkeys.size) { vkeys[0] } else { vkeys[idx] }
        return owner.get(h)
    }

    func virtualNodeCount(): Int64 {
        return vkeys.size
    }

    func nodeCount(): Int64 {
        return nodes.size
    }

    private func lowerBound(target: UInt128): Int64 {
        var lo: Int64 = 0
        var hi: Int64 = vkeys.size
        while (lo < hi) {
            let mid = lo + (hi - lo) / 2
            if (vkeys[mid] < target) {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        return lo
    }

    private func insertSorted(h: UInt128): Unit {
        vkeys.add(h, at: lowerBound(h))
    }

    private func removeSorted(h: UInt128): Unit {
        let idx = lowerBound(h)
        if (idx < vkeys.size) {
            vkeys.remove(at: idx)
        }
    }
}
