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
// FifoPool 的无锁队列适配：底层为 f_concurrent.ConcurrentArrayQueue。
// 2026-12-29 同窗口 A/B 测评（-O2，3 轮中位数）显示：8 线程 Pool 场景快 1.68×–2.09×，
// 单线程场景慢约 11%–21%；按并发优先原则采用（详见 docs/perf/2026-12-29/f_pool-lockfree-queue.md）。
protected package fountain::f_pool.base.collection

import std.collection.ArrayList
import std.sync.{AtomicBool, AtomicInt64}
import fountain::f_concurrent.ConcurrentArrayQueue
import fountain::f_pool.diagnostics.PoolDiagnostics

protected class ConcurrentFifoDeque<T> {
    private let q = ConcurrentArrayQueue<T>()
    private let total = AtomicInt64(0)
    /** check() 正在清空-回填队列：此时取不到项先等待，避免并发 get(timeout: 0) 看到假空。 */
    private let checking = AtomicBool(false)

    private func pollItem(): ?T {
        while (true) {
            match (q.remove()) {
                case Some(v) => return Some(v)
                case None =>
                    if (!checking.load()) {
                        return None<T>
                    }
                    sleep(Duration.Zero)
            }
        }
        None<T>
    }

    private func discardBorrowed(value: T, destroier: (T) -> Unit): Unit {
        try {
            destroier(value)
        } catch (e: Exception) {
            PoolDiagnostics.onCallbackError()
        }
        PoolDiagnostics.onItemDestroyed()
        total.fetchSub(1)
    }

    public func insertTail(value: T): Unit {
        q.add(value)
        total.fetchAdd(1)
        PoolDiagnostics.onItemAdded()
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
        q.add(value)
        PoolDiagnostics.onItemReturned()
    }

    public func appendNoCheck(value: T, destroier: (T) -> Unit): Unit {
        q.add(value)
        PoolDiagnostics.onItemReturned()
    }

    public func appendManyNoCheck(values: ArrayList<T>): Unit {
        if (values.size == 0) {
            return
        }
        for (v in values) {
            q.add(v)
            PoolDiagnostics.onItemReturned()
        }
    }

    public func removeNoCheck(): ?T {
        let taken = pollItem()
        if (taken.isSome()) {
            PoolDiagnostics.onItemBorrowed()
        }
        taken
    }

    public func remove(checker: (T) -> Bool, destroier: (T) -> Unit): ?T {
        while (true) {
            match (pollItem()) {
                case Some(v) =>
                    PoolDiagnostics.onItemBorrowed()
                    var valid = false
                    try {
                        valid = checker(v)
                    } catch (e: Exception) {
                        discardBorrowed(v, destroier)
                        throw e
                    }
                    if (valid) {
                        return Some(v)
                    }
                    discardBorrowed(v, destroier)
                case None => return None<T>
            }
        }
        None<T>
    }

    public func removeManyNoCheck(maxCount: Int64): ArrayList<T> {
        let result = ArrayList<T>()
        if (maxCount <= 0) {
            return result
        }
        while (result.size < maxCount) {
            match (pollItem()) {
                case Some(v) =>
                    result.add(v)
                    PoolDiagnostics.onItemBorrowed()
                case None => break
            }
        }
        result
    }

    public func check(running: () -> Bool, checker: (T) -> Bool, taskPusher: () -> Unit): Int64 {
        checking.store(true)
        try {
            checkBody(running, checker, taskPusher)
        } finally {
            checking.store(false)
        }
    }

    private func checkBody(running: () -> Bool, checker: (T) -> Bool, taskPusher: () -> Unit): Int64 {
        let items = ArrayList<T>()
        while (let Some(v) <- q.remove()) {
            items.add(v)
        }
        let keep = ArrayList<T>()
        var removed = 0i64
        var i = 0i64
        while (i < items.size) {
            let v = items[i]
            if (!running()) {
                keep.add(v)
                i += 1
                continue
            }
            var valid = true
            try {
                valid = checker(v)
            } catch (e: Exception) {
                keep.add(v)
                i += 1
                while (i < items.size) {
                    keep.add(items[i])
                    i += 1
                }
                for (x in keep) {
                    q.add(x)
                }
                throw e
            }
            if (valid) {
                keep.add(v)
            } else {
                removed += 1
                total.fetchSub(1)
            }
            i += 1
        }
        for (x in keep) {
            q.add(x)
        }
        var k = 0i64
        while (k < removed) {
            taskPusher()
            k += 1
        }
        removed
    }

    public func audit(): Int64 {
        0
    }

    public prop size: Int64 {
        get() {
            total.load()
        }
    }
}
