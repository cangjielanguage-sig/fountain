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
import fountain::f_redis.exception.RedisErrorException

/**
 * 一致性哈希环：每个节点 160 个虚拟节点，键按 `murmurHash` 的**完整 128 位**落到环上。
 *
 * 环里只存 `host:port`（不存池引用）——缩容时漏掉一个池引用就是泄漏，而漏掉一个
 * 虚拟节点只是路由少一条（04 文档 5.3）。
 *
 * ## 为什么用「升序 ArrayList + 二分」而不是 `TreeMap<UInt128, String>`
 *
 * 1. `TreeMap` 其实**能**做后继查询（`forward(mark, inclusive: true)` + `first` 回绕），
 *    语义完全正确；早先 design 写"缺少导航 API"是错的，已更正。
 * 2. 但实测 `forward()` 每次约 **233 µs**（50k 次 11.6 s），而升序数组二分 + 一次 `murmurHash`
 *    合计约 **6.1 µs**——慢 38 倍；`TreeMap.get(精确键)` 只需 5.5 µs，说明树本身不慢，
 *    慢在 `forward()`（疑似每次物化尾部集合）。
 * 3. 环的插入/删除是低频路径（只在拓扑变更时），O(n) 移动的代价可接受；查询是每条命令都走
 *    的热路径，必须最快。两条曲线正好互补，所以选数组。
 * 4. 平级收益：数组实现下 `vkeys` 与 `owner` 靠下标对齐，环内"同一性"判断全部用下标/长度，
 *    不依赖 `UInt128` 的 `==`（实测该运算符在判重时会误判，详见 design §12.1）。
 *
 * 若将来 `TreeMap.forward()` 改为惰性迭代器，可重新评估——届时树结构能省掉 `owner` 映射。
 */
protected class HashRing {
    private static const VNODES_PER_NODE: Int64 = 160
    private var vkeys = ArrayList<UInt128>()              // 升序
    private var owner = HashMap<UInt128, String>()
    private var nodes = HashMap<String, ArrayList<UInt128>>()

    protected init() {}

    protected func addNode(peer: String): Unit {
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

    protected func removeNode(peer: String): Unit {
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
    protected func route(key: String): ?String {
        if (vkeys.size == 0) {
            return None
        }
        let idx = lowerBound(murmurHash(key))
        let h = if (idx >= vkeys.size) { vkeys[0] } else { vkeys[idx] }
        return owner.get(h)
    }

    /**
     * 路由并跳过"不被 accept 接受"的残留节点（规范：环上残留条目）。
     * 从键哈希位置按环序扫描，第一个被接受的 owner 胜出；沿途被拒绝的 peer 收进返回的 stale 列表，
     * 供调用方在持锁下惰性清理（removeNode），不把命令发往对应池已不存在的节点。
     */
    protected func routeSkippingStale(key: String, accept: (String) -> Bool): (?(String), ArrayList<String>) {
        let stale = ArrayList<String>()
        if (vkeys.size == 0) {
            return (None, stale)
        }
        let n = vkeys.size
        let start = lowerBound(murmurHash(key))
        var step: Int64 = 0
        while (step < n) {
            let idx = (start + step) % n
            let h = vkeys[idx]
            match (owner.get(h)) {
                case Some(p) =>
                    if (accept(p)) {
                        return (Some(p), stale)
                    }
                    if (!stale.contains(p)) {
                        stale.add(p)
                    }
                case None => ()
            }
            step += 1
        }
        return (None, stale)
    }

    /** 清理所有不被 accept 接受（如对应池已不存在）的节点及其全部虚拟节点（调用方持锁）。 */
    protected func pruneMissing(accept: (String) -> Bool): Unit {
        let bad = ArrayList<String>()
        for ((p, _) in nodes) {
            if (!accept(p)) {
                bad.add(p)
            }
        }
        for (p in bad) {
            removeNode(p)
        }
    }

    protected func virtualNodeCount(): Int64 {
        return vkeys.size
    }

    protected func nodeCount(): Int64 {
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
        if (idx < vkeys.size && vkeys[idx] == h) {
            vkeys.remove(at: idx)
        } else {
            throw RedisErrorException("virtual node not found in hash ring")
        }
    }
}
