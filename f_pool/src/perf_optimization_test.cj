// SPDX-License-Identifier: Apache-2.0
package fountain::f_pool

import std.collection.ArrayList
import std.sync.AtomicInt64
import std.unittest.*
import std.unittest.testmacro.*

class PerfRingItem {
    var valid: Bool
    let id: Int64
    PerfRingItem(id: Int64) {
        this.id = id
        this.valid = true
    }
}

@Test
public class PerfOptimizationTest {
    private func waitPoolReady(n: Int64, destroyed: AtomicInt64): Pool<Array<Int64>> {
        let pool = Pool<Array<Int64>>(
            initSize: n,
            minSize: 0,
            maxSize: n,
            idleTimeout: Duration.hour,
            checkOnCreation: false,
            checkOnBorrowing: false,
            checkOnReturning: false,
            clearOnReturning: false,
            checkInterval: Duration.millisecond * 20,
            creator: {=> Array<Int64>(1, repeat: 1)},
            checker: {a: Array<Int64> => a[0] != 0},
            destroier: {_ => destroyed.fetchAdd(1)}
        )
        // 等异步创建完成并稳定（一次拿满 n 个）
        var ok = false
        for (_ in 0..500) {
            let b = pool.getMany(n, timeout: Duration.Zero)
            if (b.size == n) {
                pool.giveBackMany(b)
                ok = true
                break
            }
            pool.giveBackMany(b)
            sleep(Duration.millisecond * 5)
        }
        @Assert(ok)
        pool
    }

    @TestCase
    public func ringCheckRemovesInvalidAndKeepsOrder(): Unit {
        let destroyed = AtomicInt64(0)
        let created = ArrayList<PerfRingItem>()
        let pool = Pool<PerfRingItem>(
            initSize: 3,
            minSize: 0,
            maxSize: 3,
            idleTimeout: Duration.hour,
            checkOnCreation: false,
            checkOnBorrowing: false,
            checkOnReturning: false,
            clearOnReturning: false,
            checkInterval: Duration.millisecond * 20,
            creator: {=>
                let item = PerfRingItem(created.size)
                created.add(item)
                item
            },
            checker: {item: PerfRingItem => item.valid},
            destroier: {_ => destroyed.fetchAdd(1)}
        )
        var avail = 0i64
        for (_ in 0..500) {
            let b = pool.getMany(10, timeout: Duration.Zero)
            avail = b.size
            pool.giveBackMany(b)
            if (avail == 3) {
                break
            }
            sleep(Duration.millisecond * 5)
        }
        @Assert(avail, 3)
        // 让中间项失效：巡检摘掉并销毁它，同时补建一个新项（maxSize=3）
        created[1].valid = false
        for (_ in 0..300) {
            if (created.size >= 4 && destroyed.load() == 1) {
                break
            }
            sleep(Duration.millisecond * 5)
        }
        @Assert(destroyed.load(), 1)
        @Assert(created.size, 4)
        let left = pool.getMany(10, timeout: Duration.Zero)
        @Assert(left.size, 3)
        // FIFO 顺序：失效项之前的保留项在前，替换项在尾部
        @Assert(refEq(left[0], created[0]), true)
        @Assert(refEq(left[1], created[2]), true)
        @Assert(refEq(left[2], created[3]), true)
        pool.giveBackMany(left)
        pool.close()
        sleep(Duration.millisecond * 50)
    }

    @TestCase
    public func ringCloseDestroysAllIdle(): Unit {
        let destroyed = AtomicInt64(0)
        let pool = waitPoolReady(5, destroyed)
        pool.close()
        @Assert(destroyed.load(), 5)
    }

    @TestCase
    public func getManyAndGiveBackMany(): Unit {
        let pool = Pool<Box<Int64>>(
            initSize: 4,
            minSize: 0,
            maxSize: 4,
            idleTimeout: Duration.hour,
            checkOnCreation: false,
            checkOnBorrowing: false,
            checkOnReturning: false,
            clearOnReturning: false,
            checkInterval: Duration.Zero,
            creator: {=> Box<Int64>(1)},
            checker: {_ => true},
            destroier: {_ => ()}
        )
        // 等待异步创建
        var ready = ArrayList<Box<Int64>>()
        for (_ in 0..500) {
            ready = pool.getMany(10, timeout: Duration.Zero)
            if (ready.size == 4) {
                break
            }
            pool.giveBackMany(ready)
            sleep(Duration.millisecond * 2)
        }
        @Assert(ready.size, 4)
        pool.giveBackMany(ready)
        let first = pool.getMany(3, timeout: Duration.Zero)
        @Assert(first.size, 3)
        let second = pool.getMany(10, timeout: Duration.Zero)
        @Assert(second.size, 1)
        @Assert(pool.getMany(1, timeout: Duration.Zero).size, 0)
        pool.giveBackMany(first)
        pool.giveBackMany(second)
        let again = pool.getMany(10, timeout: Duration.Zero)
        @Assert(again.size, 4)
        @Assert(pool.getMany(0, timeout: Duration.Zero).size, 0)
        pool.giveBackMany(again)
        pool.close()
    }

    @TestCase
    public func batchWithChecksAndClearFallback(): Unit {
        let borrowChecks = AtomicInt64(0)
        let returnChecks = AtomicInt64(0)
        let clears = AtomicInt64(0)
        let pool = Pool<Box<Int64>>(
            initSize: 3,
            minSize: 0,
            maxSize: 3,
            idleTimeout: Duration.hour,
            checkOnCreation: false,
            checkOnBorrowing: true,
            checkOnReturning: true,
            clearOnReturning: true,
            checkInterval: Duration.Zero,
            creator: {=> Box<Int64>(1)},
            checker: {_ =>
                borrowChecks.fetchAdd(1)
                true
            },
            destroier: {_ => ()},
            clear: {_ => clears.fetchAdd(1)}
        )
        var batch = ArrayList<Box<Int64>>()
        for (_ in 0..500) {
            batch = pool.getMany(10, timeout: Duration.Zero)
            if (batch.size == 3) {
                break
            }
            pool.giveBackMany(batch)
            sleep(Duration.millisecond * 2)
        }
        @Assert(batch.size, 3)
        @Assert(borrowChecks.load() >= 3, true)
        let beforeReturns = borrowChecks.load()
        pool.giveBackMany(batch)
        @Assert(clears.load(), 3)
        @Assert(borrowChecks.load() >= beforeReturns + 3, true)
        pool.close()
    }

    @TestCase
    public func batchAfterClose(): Unit {
        let destroyed = AtomicInt64(0)
        let pool = Pool<Box<Int64>>(
            initSize: 2,
            minSize: 0,
            maxSize: 2,
            idleTimeout: Duration.hour,
            checkOnCreation: false,
            checkOnBorrowing: false,
            checkOnReturning: false,
            clearOnReturning: false,
            checkInterval: Duration.Zero,
            creator: {=> Box<Int64>(1)},
            checker: {_ => true},
            destroier: {_ => destroyed.fetchAdd(1)}
        )
        var batch = ArrayList<Box<Int64>>()
        for (_ in 0..500) {
            batch = pool.getMany(10, timeout: Duration.Zero)
            if (batch.size == 2) {
                break
            }
            pool.giveBackMany(batch)
            sleep(Duration.millisecond * 2)
        }
        @Assert(batch.size, 2)
        pool.close()
        @Assert(pool.getMany(2, timeout: Duration.Zero).size, 0)
        pool.giveBackMany(batch)
        @Assert(destroyed.load(), 2)
    }
}
