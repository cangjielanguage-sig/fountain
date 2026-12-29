/*
Copyright (c) 2025 WuJingrun（吴京润）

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
package fountain::f_cache

import std.unittest.*
import std.unittest.testmacro.*
import std.time.DateTime
import std.collection.ArrayList

/**
 * P0-02 条目状态更新热路径的语义与并发回归：
 * `set` 已有键 / `once` / 两个 `prolong` 重载在单次 `p.lock` 内完成判定与更新，
 * 语义与 ref 计数口径保持改造前行为（旧实现上作为 characterization 基线通过）。
 */
@Test
public class HeapCache_entryLock_test {
    private func mustEntry(cache: HeapCache<Test>, key: String): Priority<Test> {
        cache.priorityForTest(key).getOrThrow()
    }

    private func refOf(p: Priority<Test>): Int64 {
        synchronized(p.lock) {
            p.refLocked()
        }
    }

    @TestCase
    public func testSetExistingRefCountIsPlusTwo(): Unit {
        let cache = HeapCache<Test>(maxLife: Duration.second * 30, maxSize: 100,
            checkDuration: Duration.second * 30)
        let created = cache.set('k', Test(1))
        @Assert(true, created.isNone())
        let p = mustEntry(cache, 'k')
        @Assert(1, refOf(p))
        let old1 = cache.set('k', Test(2))
        @Assert(true, old1.isSome())
        @Assert(1, old1.getOrThrow().value)
        @Assert(3, refOf(p))
        let old2 = cache.set('k', Test(3))
        @Assert(true, old2.isSome())
        @Assert(2, old2.getOrThrow().value)
        @Assert(5, refOf(p))
        @Assert(3, cache.get('k').getOrThrow().value)
        cache.close()
    }

    @TestCase
    public func testSetExistingReturnsOldAndAppliesLifeAndOnce(): Unit {
        let cache = HeapCache<Test>(maxLife: Duration.second * 30, maxSize: 100,
            checkDuration: Duration.second * 30)
        let _ = cache.set('k', Test(1))
        let p = mustEntry(cache, 'k')
        let birth = p.birthNanos
        sleep(Duration.millisecond * 20)
        let old = cache.set('k', Test(2), life: Duration.millisecond * 200, once: true)
        @Assert(true, old.isSome())
        @Assert(1, old.getOrThrow().value)
        @Assert(true, p.once)
        //once=true 后死亡时间从 birth 起算：必须等于 birth + 新 life
        @Assert(birth + (Duration.millisecond * 200).toNanoseconds(), p.deathNanos)
        @Assert(2, cache.get('k').getOrThrow().value)
        sleep(Duration.millisecond * 300)
        @Assert(false, cache.contains('k'))
        cache.close()
    }

    @TestCase
    public func testOnceExpiredRejectsWithoutMutation(): Unit {
        let cache = HeapCache<Test>(maxLife: Duration.second * 30, maxSize: 100,
            checkDuration: Duration.second * 30)
        let _ = cache.set('k', Test(1))
        let _ = cache.set('k', Test(2), life: Duration.millisecond * 100)
        sleep(Duration.millisecond * 300)
        let p = mustEntry(cache, 'k')
        let ref0 = refOf(p)
        let last0 = p.lastUsedNanos
        let death0 = p.deathNanos
        let once0 = p.once
        let max0 = p.maxLife
        @Assert(false, cache.once('k'))
        @Assert(ref0, refOf(p))
        @Assert(last0, p.lastUsedNanos)
        @Assert(death0, p.deathNanos)
        @Assert(once0, p.once)
        @Assert(max0, p.maxLife)
        cache.close()
    }

    @TestCase
    public func testProlongExpiredRejectsWithoutMutation(): Unit {
        let cache = HeapCache<Test>(maxLife: Duration.second * 30, maxSize: 100,
            checkDuration: Duration.second * 30)
        let _ = cache.set('k', Test(1))
        let _ = cache.set('k', Test(2), life: Duration.millisecond * 100)
        sleep(Duration.millisecond * 300)
        let p = mustEntry(cache, 'k')
        let ref0 = refOf(p)
        let last0 = p.lastUsedNanos
        let death0 = p.deathNanos
        let once0 = p.once
        let max0 = p.maxLife
        @Assert(false, cache.prolong('k', Duration.second * 5))
        @Assert(false, cache.prolong('k', DateTime.now() + Duration.second * 5))
        @Assert(ref0, refOf(p))
        @Assert(last0, p.lastUsedNanos)
        @Assert(death0, p.deathNanos)
        @Assert(once0, p.once)
        @Assert(max0, p.maxLife)
        @Assert(false, cache.contains('k'))
        cache.close()
    }

    @TestCase
    public func testOnceAliveUpdatesFieldsAndRef(): Unit {
        let cache = HeapCache<Test>(maxLife: Duration.second * 30, maxSize: 100,
            checkDuration: Duration.second * 30)
        let _ = cache.set('k', Test(1))
        let p = mustEntry(cache, 'k')
        let birth = p.birthNanos
        let last0 = p.lastUsedNanos
        sleep(Duration.millisecond * 10)
        @Assert(true, cache.once('k'))
        @Assert(2, refOf(p))
        @Assert(true, p.once)
        @Assert(true, p.lastUsedNanos > last0)
        //once=true 后死亡时间按 birth + maxLife（默认 30s）
        @Assert(birth + (Duration.second * 30).toNanoseconds(), p.deathNanos)
        cache.close()
    }

    @TestCase
    public func testProlongAliveUpdatesFieldsAndRef(): Unit {
        let cache = HeapCache<Test>(maxLife: Duration.second * 30, maxSize: 100,
            checkDuration: Duration.second * 30)
        let _ = cache.set('k', Test(1))
        let p = mustEntry(cache, 'k')
        let last0 = p.lastUsedNanos
        sleep(Duration.millisecond * 10)
        @Assert(true, cache.prolong('k', Duration.millisecond * 500, once: false))
        @Assert(2, refOf(p))
        @Assert(true, p.lastUsedNanos > last0)
        @Assert(Duration.millisecond * 500, p.maxLife)
        @Assert(false, p.once)
        let used = p.lastUsedNanos
        @Assert(used + (Duration.millisecond * 500).toNanoseconds(), p.deathNanos)

        let _ = cache.set('d', Test(1))
        sleep(Duration.millisecond * 30)
        let p2 = mustEntry(cache, 'd')
        let birth2 = p2.birthNanos
        let used0 = p2.lastUsedNanos
        let dt = DateTime.now() + Duration.second * 10
        let expect = dt.toUnixTimeStamp().toNanoseconds()
        @Assert(true, cache.prolong('d', dt))
        @Assert(true, p2.once)
        @Assert(2, refOf(p2))
        @Assert(true, p2.lastUsedNanos > used0)
        let death2 = p2.deathNanos
        //保持现有字段写入顺序：先按旧 once_ 以 lastUsed 折算 maxLife，再切 once
        @Assert(true, death2 < expect)
        @Assert(true, death2 > expect - Duration.second.toNanoseconds())
        @Assert(true, birth2 < death2)
        @Assert(true, cache.contains('d'))
        cache.close()
    }

    @TestCase
    public func testIsAliveLockedBoundary(): Unit {
        let p = Priority<Test>('k', Test(1), Duration.millisecond * 200, Duration.second, false)
        let dead = p.deathNanos
        synchronized(p.lock) {
            @Assert(true, p.isAliveLocked(dead - 1))
            @Assert(false, p.isAliveLocked(dead))
            @Assert(false, p.isAliveLocked(dead + 1))
        }
    }

    @TestCase
    public func testConcurrentOverwriteSameKeyChain(): Unit {
        let cache = HeapCache<Test>(maxSize: 100, maxLife: Duration.second * 30,
            checkDuration: Duration.second * 30)
        let _ = cache.set('k', Test(0))
        let p = mustEntry(cache, 'k')
        let threads = 4
        let per = 200
        let total = threads * per
        let futures = ArrayList<Future<ArrayList<Int64>>>()
        for (t in 0..threads) {
            let myT = t
            futures.add(spawn {
                let out = ArrayList<Int64>()
                for (i in 0..per) {
                    let token = myT * per + i + 1
                    if (let Some(old) <- cache.set('k', Test(token))) {
                        out.add(old.value)
                    } else {
                        out.add(-1)
                    }
                }
                out
            })
        }
        let olds = ArrayList<Int64>()
        for (f in futures) {
            olds.add(all: f.get())
        }
        @Assert(total, olds.size)
        let seen = Array<Bool>(total + 1, repeat: false)
        var initialCount = 0
        var invalid = 0
        var duplicates = 0
        for (v in olds) {
            if (v == 0) {
                initialCount++
            } else if (v < 0 || v > total) {
                invalid++
            } else if (seen[v]) {
                duplicates++
            } else {
                seen[v] = true
            }
        }
        @Assert(1, initialCount)
        @Assert(0, invalid)
        @Assert(0, duplicates)
        @Assert(1, cache.size)
        //初始 ref=1；N 次已有键 set 各 +2
        @Assert(1 + 2 * total, refOf(p))
        let finalVal = cache.get('k').getOrThrow().value
        @Assert(true, finalVal >= 1 && finalVal <= total)
        @Assert(false, seen[finalVal])
        var unexpectedMissing = 0
        for (v in 1..(total + 1)) {
            if (v != finalVal && !seen[v]) {
                unexpectedMissing++
            }
        }
        @Assert(0, unexpectedMissing)
        cache.close()
    }

    @TestCase
    public func testConcurrentExpiredOnceProlongNeverRevive(): Unit {
        let cache = HeapCache<Test>(maxSize: 100, maxLife: Duration.second * 30,
            checkDuration: Duration.second * 30)
        let _ = cache.set('k', Test(1), life: Duration.millisecond * 100)
        sleep(Duration.millisecond * 300)
        let p = mustEntry(cache, 'k')
        let ref0 = refOf(p)
        let last0 = p.lastUsedNanos
        let death0 = p.deathNanos
        let once0 = p.once
        let threads = 4
        let loops = 50
        let futures = ArrayList<Future<Int64>>()
        for (_ in 0..threads) {
            futures.add(spawn {
                var succeeded: Int64 = 0
                for (_ in 0..loops) {
                    if (cache.once('k')) {
                        succeeded++
                    }
                    if (cache.prolong('k', Duration.second * 5)) {
                        succeeded++
                    }
                    if (cache.prolong('k', DateTime.now() + Duration.second * 5)) {
                        succeeded++
                    }
                }
                succeeded
            })
        }
        var totalSucceeded: Int64 = 0
        for (f in futures) {
            totalSucceeded += f.get()
        }
        @Assert(0, totalSucceeded)
        @Assert(ref0, refOf(p))
        @Assert(last0, p.lastUsedNanos)
        @Assert(death0, p.deathNanos)
        @Assert(once0, p.once)
        @Assert(1, cache.size)
        @Assert(false, cache.contains('k'))
        //set 仍可覆盖重建（包括已过期未清扫条目）
        let rebuilt = cache.set('k', Test(2))
        @Assert(true, rebuilt.isSome())
        @Assert(1, rebuilt.getOrThrow().value)
        @Assert(2, cache.get('k').getOrThrow().value)
        cache.close()
    }

    @TestCase
    public func testConcurrentAliveMixedOperationsRefAccounting(): Unit {
        let cache = HeapCache<Test>(maxSize: 100, maxLife: Duration.second * 30,
            checkDuration: Duration.second * 30)
        let _ = cache.set('k', Test(0))
        let p = mustEntry(cache, 'k')
        let threads = 4
        let per = 50
        let futures = ArrayList<Future<OpCounts>>()
        for (t in 0..threads) {
            let myT = t
            futures.add(spawn {
                let c = OpCounts()
                for (i in 0..per) {
                    if (cache.get('k').isSome()) {
                        c.gets++
                    }
                    let _ = cache.set('k', Test(myT * 1000 + i + 1))
                    c.sets++
                    if (cache.once('k')) {
                        c.onces++
                    }
                    if (cache.prolong('k', Duration.second * 60)) {
                        c.prolongs++
                    }
                }
                c
            })
        }
        var gets: Int64 = 0
        var sets: Int64 = 0
        var onces: Int64 = 0
        var prolongs: Int64 = 0
        for (f in futures) {
            let c = f.get()
            gets += c.gets
            sets += c.sets
            onces += c.onces
            prolongs += c.prolongs
        }
        let total = threads * per
        @Assert(total, gets)
        @Assert(total, sets)
        @Assert(total, onces)
        @Assert(total, prolongs)
        @Assert(1, cache.size)
        @Assert(1 + 2 * sets + gets + onces + prolongs, refOf(p))
        cache.close()
    }
}

class OpCounts {
    var gets: Int64 = 0
    var sets: Int64 = 0
    var onces: Int64 = 0
    var prolongs: Int64 = 0
}
