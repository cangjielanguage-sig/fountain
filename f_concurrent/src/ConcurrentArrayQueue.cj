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

import std.collection.{ArrayList, Queue}
import std.sync.{AtomicBool, AtomicInt64, AtomicReference}

/** 环形队列槽位：seq 编码该槽位当前轮次的绝对位置（空闲为 pos，已发布为 pos+1）。 */
class ConcurrentArrayQueueSlot<T> {
    var value: ?T = None<T>
    let seq: AtomicInt64

    init(seq: Int64) {
        this.seq = AtomicInt64(seq)
    }
}

/** 不可变环形缓冲区描述；扩容时整体替换。 */
class ConcurrentArrayQueueBuffer<T> {
    let slots: Array<ConcurrentArrayQueueSlot<T>>
    let capacity: Int64
    let mask: Int64

    init(capacity: Int64) {
        this.capacity = capacity
        this.mask = capacity - 1
        let arr = Array<ConcurrentArrayQueueSlot<T>>(capacity) { _ =>
            ConcurrentArrayQueueSlot<T>(0)
        }
        for (i in 0..capacity) {
            arr[i].seq.store(i)
        }
        this.slots = arr
    }
}

/**
 * 可扩容的无锁 MPMC 数组队列（有界槽位序号协议）。
 *
 * - 常规 add/remove/peek 无互斥锁：槽位 seq 编码轮次，避免 ABA；
 * - 满时按 2 倍扩容，旧数组到新数组用 Array.copyTo 分段复制；
 * - 扩容通过 resizing + active 屏障与在途操作协调（低频控制路径）。
 */
public class ConcurrentArrayQueue<T> <: Queue<T> {
    private let buffer: AtomicReference<ConcurrentArrayQueueBuffer<T>>
    private let head = AtomicInt64(0)
    private let tail = AtomicInt64(0)
    private let resizing = AtomicBool(false)
    private let active = AtomicInt64(0)

    public init(initialCapacity!: Int64 = 16) {
        let cap = normalizeConcurrentQueueCapacity(initialCapacity)
        buffer = AtomicReference<ConcurrentArrayQueueBuffer<T>>(ConcurrentArrayQueueBuffer<T>(cap))
    }

    /** 进入一个操作区间：扩容期间等待，确保操作期间 buffer 不变。 */
    private func enter(): ConcurrentArrayQueueBuffer<T> {
        while (true) {
            while (resizing.load()) {
                sleep(Duration.Zero)
            }
            active.fetchAdd(1)
            if (!resizing.load()) {
                return buffer.load()
            }
            active.fetchSub(1)
        }
        throw IllegalStateException("unreachable")
    }

    private func exit(): Unit {
        active.fetchSub(1)
    }

    private func tryEnqueue(buf: ConcurrentArrayQueueBuffer<T>, element: T): Bool {
        while (true) {
            let pos = tail.load()
            let slot = buf.slots[pos & buf.mask]
            let seq = slot.seq.load()
            if (seq == pos) {
                if (tail.compareAndSwap(pos, pos + 1)) {
                    slot.value = Some(element)
                    slot.seq.store(pos + 1)
                    return true
                }
            } else if (seq < pos) {
                // 区分「真满」与「消费者已 CAS head 尚未写回 seq」：后者重试
                let h = head.load()
                if (pos - h >= buf.capacity) {
                    return false
                }
                sleep(Duration.Zero)
            }
        }
        false
    }

    private func tryDequeue(buf: ConcurrentArrayQueueBuffer<T>): ?T {
        while (true) {
            let pos = head.load()
            let slot = buf.slots[pos & buf.mask]
            let seq = slot.seq.load()
            if (seq == pos + 1) {
                if (head.compareAndSwap(pos, pos + 1)) {
                    let value = slot.value
                    slot.value = None<T>
                    slot.seq.store(pos + buf.capacity)
                    return value
                }
            } else if (seq < pos + 1) {
                // 区分「真空」与「生产者已 CAS tail 尚未发布」：后者自旋等待发布
                if (pos >= tail.load()) {
                    return None<T>
                }
                sleep(Duration.Zero)
            }
        }
        None<T>
    }

    private func growIfNeeded(): Unit {
        if (!resizing.compareAndSwap(false, true)) {
            while (resizing.load()) {
                sleep(Duration.Zero)
            }
            return
        }
        while (active.load() != 0) {
            sleep(Duration.Zero)
        }
        let oldBuf = buffer.load()
        let h = head.load()
        let t = tail.load()
        let count = if (t > h) { t - h } else { 0i64 }
        let oldCap = oldBuf.capacity
        if (count < oldCap) {
            // 进入屏障期间已有消费者释放空间：无需扩容，直接放行等待者
            resizing.store(false)
            return
        }
        let newBuf = ConcurrentArrayQueueBuffer<T>(oldCap * 2)
        if (count > 0) {
            let start = h & oldBuf.mask
            let first = if (oldCap - start < count) { oldCap - start } else { count }
            oldBuf.slots.copyTo(newBuf.slots, start, 0, first)
            let rest = count - first
            if (rest > 0) {
                oldBuf.slots.copyTo(newBuf.slots, 0, first, rest)
            }
            for (i in 0..count) {
                // 复制出的槽位已有值，重置为“已发布”状态（绝对位置 i 对应 seq=i+1）
                newBuf.slots[i].seq.store(i + 1)
            }
        }
        head.store(0)
        tail.store(count)
        buffer.store(newBuf)
        resizing.store(false)
    }

    public func add(element: T): Unit {
        while (true) {
            let buf = enter()
            let ok = tryEnqueue(buf, element)
            exit()
            if (ok) {
                return
            }
            growIfNeeded()
        }
    }

    public func peek(): ?T {
        let buf = enter()
        let pos = head.load()
        var result: ?T = None<T>
        if (pos < tail.load()) {
            let slot = buf.slots[pos & buf.mask]
            if (slot.seq.load() == pos + 1) {
                result = slot.value
            }
        }
        exit()
        result
    }

    public func remove(): ?T {
        let buf = enter()
        let result = tryDequeue(buf)
        exit()
        result
    }

    public func toArray(): Array<T> {
        let buf = enter()
        let h = head.load()
        let t = tail.load()
        let list = ArrayList<T>()
        if (t > h) {
            for (pos in h..t) {
                let slot = buf.slots[pos & buf.mask]
                if (slot.seq.load() == pos + 1) {
                    if (let Some(value) <- slot.value) {
                        list.add(value)
                    }
                }
            }
        }
        exit()
        list.toArray()
    }

    public func iterator(): Iterator<T> {
        ConcurrentSnapshotIterator<T>(toArray())
    }

    public func isEmpty(): Bool {
        let buf = enter()
        let empty = head.load() == tail.load()
        exit()
        empty
    }

    public prop size: Int64 {
        get() {
            let buf = enter()
            let h = head.load()
            let t = tail.load()
            exit()
            if (t >= h) { t - h } else { 0i64 }
        }
    }

    public prop capacity: Int64 {
        get() {
            buffer.load().capacity
        }
    }
}
