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
protected package fountain::f_pool.base.collection

import std.collection.ArrayList
import std.sync.Mutex
import fountain::f_pool.diagnostics.PoolDiagnostics

/**
 * 环形缓冲双端队列（FifoPool / LifoPool 热路径）。
 *
 * 取代链表节点：借出/归还只改数组下标与计数，单次操作零节点分配、无原子引用字段；
 * 所有结构状态由单个 `Mutex` 保护。`WeakFifoPool` / `WeakLifoPool` 仍使用 `SyncDeque`。
 */
protected class RingDeque<T> <: Deque<T> {
    private let lock = Mutex()
    private var capacity = 16i64
    private var slots = Array<?T>(16, repeat: None<T>)
    private var head = 0i64
    /** 当前队列内元素数（不含已借出项）。 */
    private var count = 0i64
    /** 存活项总数（队列内 + 借出中），对应原 `SyncDeque.s`。 */
    private var total = 0i64

    private func growLocked(): Unit {
        let newCap = capacity * 2
        let next = Array<?T>(newCap, repeat: None<T>)
        for (i in 0..count) {
            let idx = (head + i) % capacity
            next[i] = slots[idx]
        }
        slots = next
        head = 0
        capacity = newCap
    }
    private func pushBackLocked(value: T): Unit {
        if (count == capacity) {
            growLocked()
        }
        slots[(head + count) % capacity] = Some(value)
        count += 1
    }
    private func pushFrontLocked(value: T): Unit {
        if (count == capacity) {
            growLocked()
        }
        head = (head - 1 + capacity) % capacity
        slots[head] = Some(value)
        count += 1
    }
    private func popFrontLocked(): ?T {
        if (count == 0) {
            return None<T>
        }
        let v = slots[head]
        slots[head] = None<T>
        head = (head + 1) % capacity
        count -= 1
        v
    }
    private func discardBorrowed(value: T, destroier: (T) -> Unit): Unit {
        try {
            destroier(value)
        } catch (e: Exception) {
            PoolDiagnostics.onCallbackError()
        }
        PoolDiagnostics.onItemDestroyed()
        synchronized(lock) {
            total -= 1
        }
    }
    public func insertHead(value: T): Unit {
        synchronized(lock) {
            pushFrontLocked(value)
            total += 1
        }
        PoolDiagnostics.onItemAdded()
    }
    public func insertTail(value: T): Unit {
        synchronized(lock) {
            pushBackLocked(value)
            total += 1
        }
        PoolDiagnostics.onItemAdded()
    }
    public func prepend(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Unit {
        var valid = false
        try {
            valid = checker(value)
        } catch (e: Exception) {
            discardBorrowed(value, destroier)
            throw e
        }
        if (!valid) {
            discardBorrowed(value, destroier)
            return
        }
        synchronized(lock) {
            pushFrontLocked(value)
        }
        PoolDiagnostics.onItemReturned()
    }
    public func append(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Unit {
        var valid = false
        try {
            valid = checker(value)
        } catch (e: Exception) {
            discardBorrowed(value, destroier)
            throw e
        }
        if (!valid) {
            discardBorrowed(value, destroier)
            return
        }
        synchronized(lock) {
            pushBackLocked(value)
        }
        PoolDiagnostics.onItemReturned()
    }
    public func prependNoCheck(value: T, destroier: (T) -> Unit): Unit {
        synchronized(lock) {
            pushFrontLocked(value)
        }
        PoolDiagnostics.onItemReturned()
    }
    public func appendNoCheck(value: T, destroier: (T) -> Unit): Unit {
        synchronized(lock) {
            pushBackLocked(value)
        }
        PoolDiagnostics.onItemReturned()
    }
    public func remove(checker: (T) -> Bool, destroier: (T) -> Unit): ?T {
        while (true) {
            var taken = None<T>
            synchronized(lock) {
                taken = popFrontLocked()
                if (taken.isSome()) {
                    PoolDiagnostics.onItemBorrowed()
                }
            }
            if (let Some(v) <- taken) {
                var valid = false
                try {
                    valid = checker(v)
                } catch (e: Exception) {
                    discardBorrowed(v, destroier)
                    throw e
                }
                if (valid) {
                    return v
                }
                discardBorrowed(v, destroier)
            } else {
                break
            }
        }
        None
    }
    public func removeNoCheck(): ?T {
        synchronized(lock) {
            let taken = popFrontLocked()
            if (taken.isSome()) {
                PoolDiagnostics.onItemBorrowed()
            }
            taken
        }
    }
    /**
     * 巡检：锁内快照检查（保持队列对并发取可见，不把元素临时搬空）；
     * 无效项计数删除并调 `taskPusher`（与原 `SyncDeque.check` 语义一致）。
     */
    public func check(running: () -> Bool, checker: (T) -> Bool, taskPusher: () -> Unit): Int64 {
        var removed = 0i64
        synchronized(lock) {
            if (count == 0) {
                return 0
            }
            let snapshot = ArrayList<T>(count)
            for (i in 0..count) {
                snapshot.add(slots[(head + i) % capacity].getOrThrow())
            }
            let validItems = ArrayList<T>(count)
            for (v in snapshot) {
                if (!running()) {
                    validItems.add(v)
                    continue
                }
                if (checker(v)) {
                    validItems.add(v)
                } else {
                    removed += 1
                    total -= 1
                }
                sleep(Duration.Zero)
            }
            if (removed > 0) {
                let fresh = Array<?T>(capacity, repeat: None<T>)
                for (i in 0..validItems.size) {
                    fresh[i] = Some(validItems[i])
                }
                slots = fresh
                head = 0
                count = validItems.size
            }
        }
        var i = 0i64
        while (i < removed) {
            taskPusher()
            i += 1
        }
        removed
    }
    /** 一次锁内批量取最多 maxCount 个（无校验热路径）。 */
    public func removeManyNoCheck(maxCount: Int64): ArrayList<T> {
        let result = ArrayList<T>()
        if (maxCount <= 0) {
            return result
        }
        synchronized(lock) {
            while (result.size < maxCount && count > 0) {
                if (let Some(v) <- popFrontLocked()) {
                    result.add(v)
                    PoolDiagnostics.onItemBorrowed()
                }
            }
        }
        result
    }
    /** 一次锁内批量归还（尾插，无校验）。 */
    public func appendManyNoCheck(values: ArrayList<T>): Unit {
        if (values.size == 0) {
            return
        }
        synchronized(lock) {
            for (v in values) {
                pushBackLocked(v)
            }
        }
        for (_ in values) {
            PoolDiagnostics.onItemReturned()
        }
    }
    /** 一次锁内批量归还（头插，无校验）。 */
    public func prependManyNoCheck(values: ArrayList<T>): Unit {
        if (values.size == 0) {
            return
        }
        synchronized(lock) {
            for (v in values) {
                pushFrontLocked(v)
            }
        }
        for (_ in values) {
            PoolDiagnostics.onItemReturned()
        }
    }
    public func audit(): Int64 {
        0
    }
    public prop size: Int64 {
        get() {
            synchronized(lock) {
                total
            }
        }
    }
}
