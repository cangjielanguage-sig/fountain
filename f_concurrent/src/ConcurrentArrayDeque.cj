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

import std.collection.{ArrayList, Deque}
import std.sync.Mutex

/**
 * 可扩容的并发环形数组双端队列。
 * 双端操作由内部 Mutex 串行化；满时按 2 倍扩容，复制旧数组使用 Array.copyTo。
 */
public class ConcurrentArrayDeque<T> <: Deque<T> {
    private let lock = Mutex()
    private var capacity_: Int64
    private var slots: Array<?T>
    private var head = 0i64
    private var count = 0i64

    public init(initialCapacity!: Int64 = 16) {
        capacity_ = normalizeConcurrentQueueCapacity(initialCapacity)
        slots = Array<?T>(capacity_, repeat: None<T>)
    }

    private func growLocked(): Unit {
        let oldCap = capacity_
        let newCap = oldCap * 2
        let next = Array<?T>(newCap, repeat: None<T>)
        let first = if (oldCap - head < count) { oldCap - head } else { count }
        if (first > 0) {
            slots.copyTo(next, head, 0, first)
        }
        let rest = count - first
        if (rest > 0) {
            slots.copyTo(next, 0, first, rest)
        }
        slots = next
        head = 0
        capacity_ = newCap
    }

    public func addFirst(element: T): Unit {
        synchronized(lock) {
            if (count == capacity_) {
                growLocked()
            }
            head = (head - 1 + capacity_) % capacity_
            slots[head] = Some(element)
            count += 1
        }
    }

    public func addLast(element: T): Unit {
        synchronized(lock) {
            if (count == capacity_) {
                growLocked()
            }
            slots[(head + count) % capacity_] = Some(element)
            count += 1
        }
    }

    public func removeFirst(): ?T {
        synchronized(lock) {
            if (count == 0) {
                return None<T>
            }
            let value = slots[head]
            slots[head] = None<T>
            head = (head + 1) % capacity_
            count -= 1
            value
        }
    }

    public func removeLast(): ?T {
        synchronized(lock) {
            if (count == 0) {
                return None<T>
            }
            let index = (head + count - 1) % capacity_
            let value = slots[index]
            slots[index] = None<T>
            count -= 1
            value
        }
    }

    public prop first: ?T {
        get() {
            synchronized(lock) {
                if (count == 0) {
                    None<T>
                } else {
                    slots[head]
                }
            }
        }
    }

    public prop last: ?T {
        get() {
            synchronized(lock) {
                if (count == 0) {
                    None<T>
                } else {
                    slots[(head + count - 1) % capacity_]
                }
            }
        }
    }

    public func toArray(): Array<T> {
        synchronized(lock) {
            let list = ArrayList<T>()
            for (i in 0..count) {
                if (let Some(value) <- slots[(head + i) % capacity_]) {
                    list.add(value)
                }
            }
            list.toArray()
        }
    }

    public func iterator(): Iterator<T> {
        ConcurrentSnapshotIterator<T>(toArray())
    }

    public func isEmpty(): Bool {
        synchronized(lock) {
            count == 0
        }
    }

    public prop size: Int64 {
        get() {
            synchronized(lock) {
                count
            }
        }
    }

    public prop capacity: Int64 {
        get() {
            synchronized(lock) {
                capacity_
            }
        }
    }
}
