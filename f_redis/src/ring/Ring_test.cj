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

import std.collection.{ArrayList, HashMap, HashSet}
import std.unittest.*
import std.unittest.testmacro.*

@Test
public class Ring_test {
    private func ring3(): HashRing {
        let r = HashRing()
        r.addNode("a:6379")
        r.addNode("b:6379")
        r.addNode("c:6379")
        return r
    }

    @TestCase
    public func emptyRingRoutesNowhere(): Unit {
        let r = HashRing()
        @Assert(true, r.route("k").isNone())
    }

    @TestCase
    public func sameKeyAlwaysSameNode(): Unit {
        let r = ring3()
        let first = r.route("user:1") ?? ""
        for (_ in 0..50) {
            @Assert(first, r.route("user:1") ?? "")
        }
    }

    @TestCase
    public func everyNodeGetsSomeKeys(): Unit {
        let r = ring3()
        let seen = HashSet<String>()
        for (i in 0..1000) {
            if (let Some(p) <- r.route("key:" + i.toString())) {
                seen.add(p)
            }
        }
        @Assert(3, seen.size)
    }

    @TestCase
    public func virtualNodeCountIs160PerNode(): Unit {
        let r = ring3()
        @Assert(480, r.virtualNodeCount())
    }

    @TestCase
    public func addingNodeOnlyStealsKeys(): Unit {
        let r = ring3()
        let before = HashMap<String, String>()
        for (i in 0..500) {
            let k = "k:" + i.toString()
            before[k] = r.route(k) ?? ""
        }
        r.addNode("d:6379")
        var moved = 0
        var stayed = 0
        for (i in 0..500) {
            let k = "k:" + i.toString()
            let now = r.route(k) ?? ""
            if (now != before[k]) {
                moved += 1
                @Assert("d:6379", now) // 新增节点只接管，不抢走别家的键给旧节点
            } else {
                stayed += 1
            }
        }
        @Assert(true, moved > 0)
        @Assert(true, stayed > 0)
    }

    @TestCase
    public func removedNodeDisappears(): Unit {
        let r = ring3()
        r.removeNode("b:6379")
        for (i in 0..500) {
            let p = r.route("k:" + i.toString()) ?? ""
            @Assert(false, p == "b:6379")
        }
        @Assert(320, r.virtualNodeCount())
    }

    @TestCase
    public func removingUnknownNodeIsHarmless(): Unit {
        let r = ring3()
        r.removeNode("zzz:1")
        @Assert(480, r.virtualNodeCount())
    }

    @TestCase
    public func routeSkippingStaleSkipsAndReportsOwner(): Unit {
        let r = ring3()
        let key = "stale:k"
        let first = r.route(key).getOrThrow()
        let (found, stale) = r.routeSkippingStale(key, { p: String => p != first })
        @Assert(true, stale.contains(first))
        @Assert(true, found.isSome())
        @Assert(true, found.getOrThrow() != first)
        for (s in stale) {
            r.removeNode(s)
        }
        @Assert(320, r.virtualNodeCount())
    }
}
