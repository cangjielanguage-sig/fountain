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
package fountain::f_concurrent

import std.unittest.*
import std.unittest.testmacro.*
import std.collection.{ArrayList, HashSet}
import std.sync.*

@Test
public class ConcurrentQueues_test {
    @TestCase
    public func arrayQueueFifoAndEmpty(): Unit {
        let q = ConcurrentArrayQueue<Int64>()
        @Assert(q.isEmpty())
        @Assert(q.peek().isNone())
        @Assert(q.remove().isNone())
        for (i in 0..5) {
            q.add(i)
        }
        @Assert(q.size, 5)
        @Assert(q.isEmpty(), false)
        @Assert(q.peek().getOrThrow(), 0)
        for (i in 0..5) {
            @Assert(q.remove().getOrThrow(), i)
        }
        @Assert(q.remove().isNone())
        @Assert(q.isEmpty())
    }

    @TestCase
    public func arrayQueueGrowAndWrap(): Unit {
        let q = ConcurrentArrayQueue<Int64>(initialCapacity: 2)
        @Assert(q.capacity, 16)
        for (i in 0..100) {
            q.add(i)
        }
        @Assert(q.size, 100)
        @Assert(q.capacity >= 128)
        for (i in 0..100) {
            @Assert(q.remove().getOrThrow(), i)
        }
        @Assert(q.isEmpty())
        // 在未超过容量时反复回绕，覆盖环形槽位复用
        for (round in 0..5) {
            let base = round * 16
            for (i in 0..16) {
                q.add(base + i)
            }
            for (i in 0..16) {
                @Assert(q.remove().getOrThrow(), base + i)
            }
        }
        @Assert(q.isEmpty())
    }

    @TestCase
    public func arrayQueueInvalidCapacity(): Unit {
        var threw = false
        try {
            let _ = ConcurrentArrayQueue<Int64>(initialCapacity: 0)
        } catch (e: IllegalArgumentException) {
            threw = true
        }
        @Assert(threw)
        threw = false
        try {
            let _ = ConcurrentArrayQueue<Int64>(initialCapacity: -1)
        } catch (e: IllegalArgumentException) {
            threw = true
        }
        @Assert(threw)
    }

    @TestCase
    public func arrayQueueSnapshotIterator(): Unit {
        let q = ConcurrentArrayQueue<Int64>(initialCapacity: 16)
        for (i in 0..10) {
            q.add(i)
        }
        let arr = q.toArray()
        @Assert(arr.size, 10)
        for (i in 0..10) {
            @Assert(arr[i], i)
        }
        let it = q.iterator()
        for (i in 0..10) {
            @Assert(it.next().getOrThrow(), i)
        }
        @Assert(it.next().isNone())
        @Assert(q.size, 10)
    }

    @TestCase
    public func arrayQueueConcurrentMPMC(): Unit {
        let producers = 4i64
        let consumers = 4i64
        let perProducer = 500i64
        let total = producers * perProducer
        let q = ConcurrentArrayQueue<Int64>(initialCapacity: 4)
        let producerFuts = ArrayList<Future<Unit>>()
        for (p in 0..producers) {
            let fut = spawn {
                for (i in 0..perProducer) {
                    q.add(p * perProducer + i)
                }
            }
            producerFuts.add(fut)
        }
        let consumerFuts = ArrayList<Future<ArrayList<Int64>>>()
        for (_ in 0..consumers) {
            let fut = spawn {
                let local = ArrayList<Int64>()
                while (local.size < perProducer) {
                    if (let Some(v) <- q.remove()) {
                        local.add(v)
                    } else {
                        sleep(Duration.Zero)
                    }
                }
                local
            }
            consumerFuts.add(fut)
        }
        for (fut in producerFuts) {
            fut.get()
        }
        let seen = HashSet<Int64>()
        var consumed = 0i64
        for (fut in consumerFuts) {
            let local = fut.get()
            consumed += local.size
            for (v in local) {
                seen.add(v)
            }
        }
        @Assert(consumed, total)
        @Assert(seen.size, total)
        @Assert(q.isEmpty())
        @Assert(q.remove().isNone())
    }

    @TestCase
    public func arrayQueueFullCapacityNoSpuriousEmpty(): Unit {
        let q = ConcurrentArrayQueue<Int64>(initialCapacity: 16)
        for (i in 0..16) {
            q.add(i)
        }
        @Assert(q.capacity, 16)
        let noneCount = AtomicInt64(0)
        let okCount = AtomicInt64(0)
        let futs = ArrayList<Future<Unit>>()
        for (_ in 0..8) {
            let fut = spawn {
                for (_ in 0..5000) {
                    match (q.remove()) {
                        case Some(v) =>
                            q.add(v)
                            okCount.fetchAdd(1)
                        case None =>
                            noneCount.fetchAdd(1)
                            sleep(Duration.Zero)
                    }
                }
            }
            futs.add(fut)
        }
        for (f in futs) {
            f.get()
        }
        @Assert(noneCount.load(), 0)
        @Assert(okCount.load(), 40000)
        @Assert(q.size, 16)
        let seen = HashSet<Int64>()
        while (let Some(v) <- q.remove()) {
            seen.add(v)
        }
        @Assert(seen.size, 16)
        for (i in 0..16) {
            @Assert(seen.contains(i))
        }
    }

    @TestCase
    public func linkedQueueFifoAndGrow(): Unit {
        let q = ConcurrentLinkedQueue<Int64>()
        @Assert(q.isEmpty())
        @Assert(q.peek().isNone())
        @Assert(q.remove().isNone())
        for (i in 0..1000) {
            q.add(i)
        }
        @Assert(q.size, 1000)
        @Assert(q.peek().getOrThrow(), 0)
        for (i in 0..1000) {
            @Assert(q.remove().getOrThrow(), i)
        }
        @Assert(q.isEmpty())
        @Assert(q.remove().isNone())
    }

    @TestCase
    public func linkedQueueConcurrentMPMC(): Unit {
        let producers = 4i64
        let consumers = 4i64
        let perProducer = 500i64
        let total = producers * perProducer
        let q = ConcurrentLinkedQueue<Int64>()
        let producerFuts = ArrayList<Future<Unit>>()
        for (p in 0..producers) {
            let fut = spawn {
                for (i in 0..perProducer) {
                    q.add(p * perProducer + i)
                }
            }
            producerFuts.add(fut)
        }
        let consumerFuts = ArrayList<Future<ArrayList<Int64>>>()
        for (_ in 0..consumers) {
            let fut = spawn {
                let local = ArrayList<Int64>()
                while (local.size < perProducer) {
                    if (let Some(v) <- q.remove()) {
                        local.add(v)
                    } else {
                        sleep(Duration.Zero)
                    }
                }
                local
            }
            consumerFuts.add(fut)
        }
        for (fut in producerFuts) {
            fut.get()
        }
        let seen = HashSet<Int64>()
        var consumed = 0i64
        for (fut in consumerFuts) {
            let local = fut.get()
            consumed += local.size
            for (v in local) {
                seen.add(v)
            }
        }
        @Assert(consumed, total)
        @Assert(seen.size, total)
        @Assert(q.isEmpty())
    }

    @TestCase
    public func arrayDequeBasicAndGrow(): Unit {
        let d = ConcurrentArrayDeque<Int64>(initialCapacity: 2)
        @Assert(d.capacity, 16)
        @Assert(d.isEmpty())
        @Assert(d.first.isNone())
        @Assert(d.last.isNone())
        @Assert(d.removeFirst().isNone())
        @Assert(d.removeLast().isNone())
        d.addLast(1)
        d.addLast(2)
        d.addFirst(0)
        @Assert(d.first.getOrThrow(), 0)
        @Assert(d.last.getOrThrow(), 2)
        @Assert(d.size, 3)
        @Assert(d.removeFirst().getOrThrow(), 0)
        @Assert(d.removeLast().getOrThrow(), 2)
        @Assert(d.removeFirst().getOrThrow(), 1)
        @Assert(d.removeFirst().isNone())
        // 扩容
        for (i in 0..100) {
            if (i % 2 == 0) {
                d.addLast(i)
            } else {
                d.addFirst(i)
            }
        }
        @Assert(d.size, 100)
        @Assert(d.capacity >= 128)
        // 偶在后段递增，奇在前段递减：校验 toArray 两端顺序
        let arr = d.toArray()
        @Assert(arr.size, 100)
        for (i in 0..arr.size) {
            // 前半为倒序奇数（99,97,...1），后半为偶数（0,2,...98）
            if (i < 50) {
                @Assert(arr[i], 99 - i * 2)
            } else {
                @Assert(arr[i], (i - 50) * 2)
            }
        }
        var removed = 0i64
        while (let Some(_) <- d.removeFirst()) {
            removed += 1
        }
        @Assert(removed, 100)
        @Assert(d.isEmpty())
    }

    @TestCase
    public func arrayDequeConcurrentBothEnds(): Unit {
        let producers = 4i64
        let consumers = 4i64
        let perProducer = 300i64
        let total = producers * perProducer
        let d = ConcurrentArrayDeque<Int64>(initialCapacity: 4)
        let producerFuts = ArrayList<Future<Unit>>()
        for (p in 0..producers) {
            let fut = spawn {
                for (i in 0..perProducer) {
                    if ((i & 1) == 0) {
                        d.addFirst(p * perProducer + i)
                    } else {
                        d.addLast(p * perProducer + i)
                    }
                }
            }
            producerFuts.add(fut)
        }
        let consumerFuts = ArrayList<Future<ArrayList<Int64>>>()
        for (_ in 0..consumers) {
            let fut = spawn {
                let local = ArrayList<Int64>()
                while (local.size < perProducer) {
                    let value = if ((local.size & 1) == 0) {
                        d.removeFirst()
                    } else {
                        d.removeLast()
                    }
                    if (let Some(v) <- value) {
                        local.add(v)
                    } else {
                        sleep(Duration.Zero)
                    }
                }
                local
            }
            consumerFuts.add(fut)
        }
        for (fut in producerFuts) {
            fut.get()
        }
        let seen = HashSet<Int64>()
        var consumed = 0i64
        for (fut in consumerFuts) {
            let local = fut.get()
            consumed += local.size
            for (v in local) {
                seen.add(v)
            }
        }
        @Assert(consumed, total)
        @Assert(seen.size, total)
        @Assert(d.isEmpty())
    }

    @TestCase
    public func linkedDequeBasicAndGrow(): Unit {
        let d = ConcurrentLinkedDeque<Int64>()
        @Assert(d.isEmpty())
        @Assert(d.first.isNone())
        @Assert(d.last.isNone())
        @Assert(d.removeFirst().isNone())
        @Assert(d.removeLast().isNone())
        d.addLast(1)
        d.addLast(2)
        d.addFirst(0)
        @Assert(d.first.getOrThrow(), 0)
        @Assert(d.last.getOrThrow(), 2)
        @Assert(d.removeFirst().getOrThrow(), 0)
        @Assert(d.removeLast().getOrThrow(), 2)
        @Assert(d.removeFirst().getOrThrow(), 1)
        @Assert(d.isEmpty())
        for (i in 0..1000) {
            d.addLast(i)
        }
        @Assert(d.size, 1000)
        for (i in 0..1000) {
            @Assert(d.first.getOrThrow(), i)
            @Assert(d.removeFirst().getOrThrow(), i)
        }
        @Assert(d.isEmpty())
        let it = d.iterator()
        @Assert(it.next().isNone())
        for (i in 0..10) {
            d.addFirst(i)
        }
        let arr = d.toArray()
        @Assert(arr.size, 10)
        for (i in 0..10) {
            @Assert(arr[i], 9 - i)
        }
    }

    @TestCase
    public func linkedDequeConcurrentBothEnds(): Unit {
        let producers = 4i64
        let consumers = 4i64
        let perProducer = 300i64
        let total = producers * perProducer
        let d = ConcurrentLinkedDeque<Int64>()
        let producerFuts = ArrayList<Future<Unit>>()
        for (p in 0..producers) {
            let fut = spawn {
                for (i in 0..perProducer) {
                    if ((i & 1) == 0) {
                        d.addFirst(p * perProducer + i)
                    } else {
                        d.addLast(p * perProducer + i)
                    }
                }
            }
            producerFuts.add(fut)
        }
        let consumerFuts = ArrayList<Future<ArrayList<Int64>>>()
        for (_ in 0..consumers) {
            let fut = spawn {
                let local = ArrayList<Int64>()
                while (local.size < perProducer) {
                    let value = if ((local.size & 1) == 0) {
                        d.removeFirst()
                    } else {
                        d.removeLast()
                    }
                    if (let Some(v) <- value) {
                        local.add(v)
                    } else {
                        sleep(Duration.Zero)
                    }
                }
                local
            }
            consumerFuts.add(fut)
        }
        for (fut in producerFuts) {
            fut.get()
        }
        let seen = HashSet<Int64>()
        var consumed = 0i64
        for (fut in consumerFuts) {
            let local = fut.get()
            consumed += local.size
            for (v in local) {
                seen.add(v)
            }
        }
        @Assert(consumed, total)
        @Assert(seen.size, total)
        @Assert(d.isEmpty())
    }
}
