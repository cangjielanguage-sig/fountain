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

class ConcurrentLinkedDequeNode<T> {
    var value: ?T
    var prev: ?ConcurrentLinkedDequeNode<T> = None
    var next: ?ConcurrentLinkedDequeNode<T> = None

    init(value: ?T) {
        this.value = value
    }
}

/**
 * 可无界增长的并发双向链表双端队列。
 * 两端操作由内部 Mutex 串行化以保证双端线性一致性。
 */
public class ConcurrentLinkedDeque<T> <: Deque<T> {
    private let lock = Mutex()
    private let head: ConcurrentLinkedDequeNode<T>
    private let tail: ConcurrentLinkedDequeNode<T>
    private var size_ = 0i64

    public init() {
        let h = ConcurrentLinkedDequeNode<T>(None<T>)
        let t = ConcurrentLinkedDequeNode<T>(None<T>)
        h.next = Some(t)
        t.prev = Some(h)
        head = h
        tail = t
    }

    public func addFirst(element: T): Unit {
        synchronized(lock) {
            let node = ConcurrentLinkedDequeNode<T>(Some(element))
            let oldFirst = head.next.getOrThrow()
            node.prev = Some(head)
            node.next = Some(oldFirst)
            head.next = Some(node)
            oldFirst.prev = Some(node)
            size_ += 1
        }
    }

    public func addLast(element: T): Unit {
        synchronized(lock) {
            let node = ConcurrentLinkedDequeNode<T>(Some(element))
            let oldLast = tail.prev.getOrThrow()
            node.prev = Some(oldLast)
            node.next = Some(tail)
            oldLast.next = Some(node)
            tail.prev = Some(node)
            size_ += 1
        }
    }

    public func removeFirst(): ?T {
        synchronized(lock) {
            let first = head.next.getOrThrow()
            if (refEq(first, tail)) {
                return None<T>
            }
            let second = first.next.getOrThrow()
            head.next = Some(second)
            second.prev = Some(head)
            first.prev = None
            first.next = None
            size_ -= 1
            first.value
        }
    }

    public func removeLast(): ?T {
        synchronized(lock) {
            let last = tail.prev.getOrThrow()
            if (refEq(last, head)) {
                return None<T>
            }
            let prevNode = last.prev.getOrThrow()
            tail.prev = Some(prevNode)
            prevNode.next = Some(tail)
            last.prev = None
            last.next = None
            size_ -= 1
            last.value
        }
    }

    public prop first: ?T {
        get() {
            synchronized(lock) {
                let firstNode = head.next.getOrThrow()
                if (refEq(firstNode, tail)) {
                    None<T>
                } else {
                    firstNode.value
                }
            }
        }
    }

    public prop last: ?T {
        get() {
            synchronized(lock) {
                let lastNode = tail.prev.getOrThrow()
                if (refEq(lastNode, head)) {
                    None<T>
                } else {
                    lastNode.value
                }
            }
        }
    }

    public func toArray(): Array<T> {
        synchronized(lock) {
            let list = ArrayList<T>()
            var current = head.next
            while (let Some(node) <- current) {
                if (refEq(node, tail)) {
                    break
                }
                if (let Some(value) <- node.value) {
                    list.add(value)
                }
                current = node.next
            }
            list.toArray()
        }
    }

    public func iterator(): Iterator<T> {
        ConcurrentSnapshotIterator<T>(toArray())
    }

    public func isEmpty(): Bool {
        synchronized(lock) {
            size_ == 0
        }
    }

    public prop size: Int64 {
        get() {
            synchronized(lock) {
                size_
            }
        }
    }
}
