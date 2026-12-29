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
import std.sync.{AtomicInt64, AtomicOptionReference, AtomicReference}

class ConcurrentLinkedQueueNode<T> {
    let value: ?T
    let next = AtomicOptionReference<ConcurrentLinkedQueueNode<T>>()

    init(value: ?T) {
        this.value = value
    }
}

/**
 * 可无界增长的 Michael-Scott 无锁并发队列。
 * 哨兵头节点 + 单链表；生产者 CAS next 挂节点并推进 tail，消费者 CAS head 前移。
 */
public class ConcurrentLinkedQueue<T> <: Queue<T> {
    private let head: AtomicReference<ConcurrentLinkedQueueNode<T>>
    private let tail: AtomicReference<ConcurrentLinkedQueueNode<T>>
    private let size_ = AtomicInt64(0)

    public init() {
        let sentinel = ConcurrentLinkedQueueNode<T>(None<T>)
        head = AtomicReference<ConcurrentLinkedQueueNode<T>>(sentinel)
        tail = AtomicReference<ConcurrentLinkedQueueNode<T>>(sentinel)
    }

    public func add(element: T): Unit {
        let node = ConcurrentLinkedQueueNode<T>(Some(element))
        while (true) {
            let t = tail.load()
            match (t.next.load()) {
                case None =>
                    if (t.next.compareAndSwap(None<ConcurrentLinkedQueueNode<T>>, Some(node))) {
                        let _ = tail.compareAndSwap(t, node)
                        size_.fetchAdd(1)
                        return
                    }
                case Some(nextNode) =>
                    let _ = tail.compareAndSwap(t, nextNode)
            }
        }
    }

    public func peek(): ?T {
        let h = head.load()
        match (h.next.load()) {
            case Some(first) => first.value
            case None => None<T>
        }
    }

    public func remove(): ?T {
        while (true) {
            let h = head.load()
            match (h.next.load()) {
                case None => return None<T>
                case Some(first) =>
                    if (head.compareAndSwap(h, first)) {
                        size_.fetchSub(1)
                        return first.value
                    }
            }
        }
        None<T>
    }

    public func toArray(): Array<T> {
        let list = ArrayList<T>()
        var node = head.load().next.load()
        while (let Some(current) <- node) {
            if (let Some(value) <- current.value) {
                list.add(value)
            }
            node = current.next.load()
        }
        list.toArray()
    }

    public func iterator(): Iterator<T> {
        ConcurrentSnapshotIterator<T>(toArray())
    }

    public func isEmpty(): Bool {
        size_.load() <= 0
    }

    public prop size: Int64 {
        get() {
            size_.load()
        }
    }
}
