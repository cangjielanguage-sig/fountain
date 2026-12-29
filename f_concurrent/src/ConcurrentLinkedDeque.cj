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
import std.sync.{AtomicInt64, AtomicOptionReference, AtomicReference}

private let LINKED_DEQUE_HOPS = 2i64

class ConcurrentLinkedDequeNode<T> {
    let prev = AtomicOptionReference<ConcurrentLinkedDequeNode<T>>()
    let next = AtomicOptionReference<ConcurrentLinkedDequeNode<T>>()
    let item = AtomicOptionReference<Box<T>>()

    init() {}

    init(element: T) {
        item.store(Some(Box<T>(element)))
    }
}

/**
 * 无锁双向链表双端队列（Michael-Scott / Java ConcurrentLinkedDeque 风格）。
 *
 * - 节点 prev/next 为原子引用，item 通过 CAS Some(box) -> None 逻辑删除，再执行 unlink；
 * - 每个实例持有 head/tail 原子引用与两个终止哨兵节点（prevTerminator 的 next 自指，
 *   nextTerminator 的 prev 自指），替代 Java 的静态泛型 terminator；
 * - size 为弱一致原子计数；toArray/iterator 返回弱一致快照。
 */
public class ConcurrentLinkedDeque<T> <: Deque<T> {
    private let head: AtomicReference<ConcurrentLinkedDequeNode<T>>
    private let tail: AtomicReference<ConcurrentLinkedDequeNode<T>>
    private let prevTerminator: ConcurrentLinkedDequeNode<T>
    private let nextTerminator: ConcurrentLinkedDequeNode<T>
    private let size_ = AtomicInt64(0)

    public init() {
        let dummy = ConcurrentLinkedDequeNode<T>()
        let pt = ConcurrentLinkedDequeNode<T>()
        pt.next.store(Some(pt))
        let nt = ConcurrentLinkedDequeNode<T>()
        nt.prev.store(Some(nt))
        prevTerminator = pt
        nextTerminator = nt
        head = AtomicReference<ConcurrentLinkedDequeNode<T>>(dummy)
        tail = AtomicReference<ConcurrentLinkedDequeNode<T>>(dummy)
    }

    private func itemExists(node: ConcurrentLinkedDequeNode<T>): Bool {
        node.item.load().isSome()
    }

    private func prevIsSelf(node: ConcurrentLinkedDequeNode<T>): Bool {
        match (node.prev.load()) {
            case Some(prev) => refEq(prev, node)
            case None => false
        }
    }

    private func nextIsSelf(node: ConcurrentLinkedDequeNode<T>): Bool {
        match (node.next.load()) {
            case Some(next) => refEq(next, node)
            case None => false
        }
    }

    private func sameOpt(a: ?ConcurrentLinkedDequeNode<T>, b: ?ConcurrentLinkedDequeNode<T>): Bool {
        match ((a, b)) {
            case (Some(x), Some(y)) => refEq(x, y)
            case (None, None) => true
            case _ => false
        }
    }

    /** 第一个节点：p.prev == null && p.next != p；可能已被逻辑删除。 */
    private func firstNode(): ConcurrentLinkedDequeNode<T> {
        while (true) {
            var h = head.load()
            var p = h
            while (true) {
                match (p.prev.load()) {
                    case Some(q1) =>
                        p = q1
                        match (p.prev.load()) {
                            case Some(q2) =>
                                let newH = head.load()
                                if (!refEq(h, newH)) {
                                    h = newH
                                    p = h
                                } else {
                                    p = q2
                                }
                                continue
                            case None => ()
                        }
                    case None => ()
                }
                if (refEq(p, h) || head.compareAndSwap(h, p)) {
                    return p
                }
                break
            }
        }
        throw IllegalStateException("unreachable")
    }

    /** 最后一个节点：p.next == null && p.prev != p；可能已被逻辑删除。 */
    private func lastNode(): ConcurrentLinkedDequeNode<T> {
        while (true) {
            var t = tail.load()
            var p = t
            while (true) {
                match (p.next.load()) {
                    case Some(q1) =>
                        p = q1
                        match (p.next.load()) {
                            case Some(q2) =>
                                let newT = tail.load()
                                if (!refEq(t, newT)) {
                                    t = newT
                                    p = t
                                } else {
                                    p = q2
                                }
                                continue
                            case None => ()
                        }
                    case None => ()
                }
                if (refEq(p, t) || tail.compareAndSwap(t, p)) {
                    return p
                }
                break
            }
        }
        throw IllegalStateException("unreachable")
    }

    private func linkFirst(element: T): Unit {
        let newNode = ConcurrentLinkedDequeNode<T>(element)
        while (true) {
            var h = head.load()
            var p = h
            while (true) {
                match (p.prev.load()) {
                    case Some(q1) =>
                        p = q1
                        match (p.prev.load()) {
                            case Some(q2) =>
                                let newH = head.load()
                                if (!refEq(h, newH)) {
                                    h = newH
                                    p = h
                                } else {
                                    p = q2
                                }
                                continue
                            case None => ()
                        }
                    case None => ()
                }
                if (nextIsSelf(p)) {
                    break
                }
                // p is first node
                newNode.next.store(Some(p))
                if (p.prev.compareAndSwap(None<ConcurrentLinkedDequeNode<T>>, Some(newNode))) {
                    if (!refEq(p, h)) {
                        let _ = head.compareAndSwap(h, newNode)
                    }
                    size_.fetchAdd(1)
                    return
                }
            }
        }
    }

    private func linkLast(element: T): Unit {
        let newNode = ConcurrentLinkedDequeNode<T>(element)
        while (true) {
            var t = tail.load()
            var p = t
            while (true) {
                match (p.next.load()) {
                    case Some(q1) =>
                        p = q1
                        match (p.next.load()) {
                            case Some(q2) =>
                                let newT = tail.load()
                                if (!refEq(t, newT)) {
                                    t = newT
                                    p = t
                                } else {
                                    p = q2
                                }
                                continue
                            case None => ()
                        }
                    case None => ()
                }
                if (prevIsSelf(p)) {
                    break
                }
                // p is last node
                newNode.prev.store(Some(p))
                if (p.next.compareAndSwap(None<ConcurrentLinkedDequeNode<T>>, Some(newNode))) {
                    if (!refEq(p, t)) {
                        let _ = tail.compareAndSwap(t, newNode)
                    }
                    size_.fetchAdd(1)
                    return
                }
            }
        }
    }

    private func updateHead(): Unit {
        while (true) {
            let h = head.load()
            if (itemExists(h)) {
                return
            }
            match (h.prev.load()) {
                case None => return
                case Some(p0) =>
                    var p = p0
                    var restart = false
                    while (true) {
                        match (p.prev.load()) {
                            case None =>
                                if (head.compareAndSwap(h, p)) {
                                    return
                                }
                                restart = true
                                break
                            case Some(q1) =>
                                p = q1
                                match (p.prev.load()) {
                                    case None =>
                                        if (head.compareAndSwap(h, p)) {
                                            return
                                        }
                                        restart = true
                                        break
                                    case Some(q2) =>
                                        if (!refEq(h, head.load())) {
                                            restart = true
                                            break
                                        }
                                        p = q2
                                }
                        }
                    }
                    if (restart) {
                        continue
                    }
            }
        }
    }

    private func updateTail(): Unit {
        while (true) {
            let t = tail.load()
            if (itemExists(t)) {
                return
            }
            match (t.next.load()) {
                case None => return
                case Some(p0) =>
                    var p = p0
                    var restart = false
                    while (true) {
                        match (p.next.load()) {
                            case None =>
                                if (tail.compareAndSwap(t, p)) {
                                    return
                                }
                                restart = true
                                break
                            case Some(q1) =>
                                p = q1
                                match (p.next.load()) {
                                    case None =>
                                        if (tail.compareAndSwap(t, p)) {
                                            return
                                        }
                                        restart = true
                                        break
                                    case Some(q2) =>
                                        if (!refEq(t, tail.load())) {
                                            restart = true
                                            break
                                        }
                                        p = q2
                                }
                        }
                    }
                    if (restart) {
                        continue
                    }
            }
        }
    }

    private func skipDeletedPredecessors(x: ConcurrentLinkedDequeNode<T>): Unit {
        while (true) {
            let prevOpt = x.prev.load()
            if (prevOpt.isNone()) {
                return
            }
            let prev = prevOpt.getOrThrow()
            var p = prev
            var retry = false
            while (true) {
                if (itemExists(p)) {
                    break
                }
                match (p.prev.load()) {
                    case None =>
                        if (nextIsSelf(p)) {
                            retry = true
                            break
                        }
                        break
                    case Some(q) =>
                        if (refEq(p, q)) {
                            retry = true
                            break
                        }
                        p = q
                }
            }
            if (retry) {
                if (!(itemExists(x) || x.next.load().isNone())) {
                    return
                }
                continue
            }
            if (refEq(prev, p) || x.prev.compareAndSwap(Some(prev), Some(p))) {
                return
            }
            if (!(itemExists(x) || x.next.load().isNone())) {
                return
            }
        }
    }

    private func skipDeletedSuccessors(x: ConcurrentLinkedDequeNode<T>): Unit {
        while (true) {
            let nextOpt = x.next.load()
            if (nextOpt.isNone()) {
                return
            }
            let next = nextOpt.getOrThrow()
            var p = next
            var retry = false
            while (true) {
                if (itemExists(p)) {
                    break
                }
                match (p.next.load()) {
                    case None =>
                        if (prevIsSelf(p)) {
                            retry = true
                            break
                        }
                        break
                    case Some(q) =>
                        if (refEq(p, q)) {
                            retry = true
                            break
                        }
                        p = q
                }
            }
            if (retry) {
                if (!(itemExists(x) || x.prev.load().isNone())) {
                    return
                }
                continue
            }
            if (refEq(next, p) || x.next.compareAndSwap(Some(next), Some(p))) {
                return
            }
            if (!(itemExists(x) || x.prev.load().isNone())) {
                return
            }
        }
    }

    private func unlink(x: ConcurrentLinkedDequeNode<T>): Unit {
        let prevOpt = x.prev.load()
        let nextOpt = x.next.load()
        if (prevOpt.isNone()) {
            if (let Some(next) <- nextOpt) {
                unlinkFirst(x, next)
            }
            return
        }
        if (nextOpt.isNone()) {
            unlinkLast(x, prevOpt.getOrThrow())
            return
        }
        let prev = prevOpt.getOrThrow()
        let next = nextOpt.getOrThrow()
        var activePred = prev
        var activeSucc = next
        var isFirst = false
        var isLast = false
        var hops = 1i64

        var p = prev
        while (true) {
            if (itemExists(p)) {
                activePred = p
                isFirst = false
                break
            }
            match (p.prev.load()) {
                case None =>
                    if (nextIsSelf(p)) {
                        return
                    }
                    activePred = p
                    isFirst = true
                    break
                case Some(q) =>
                    if (refEq(p, q)) {
                        return
                    }
                    hops += 1
                    p = q
            }
        }

        p = next
        while (true) {
            if (itemExists(p)) {
                activeSucc = p
                isLast = false
                break
            }
            match (p.next.load()) {
                case None =>
                    if (prevIsSelf(p)) {
                        return
                    }
                    activeSucc = p
                    isLast = true
                    break
                case Some(q) =>
                    if (refEq(p, q)) {
                        return
                    }
                    hops += 1
                    p = q
            }
        }

        if (hops < LINKED_DEQUE_HOPS && (isFirst || isLast)) {
            return
        }

        skipDeletedSuccessors(activePred)
        skipDeletedPredecessors(activeSucc)

        if ((isFirst || isLast) &&
            sameOpt(activePred.next.load(), Some(activeSucc)) &&
            sameOpt(activeSucc.prev.load(), Some(activePred)) &&
            (if (isFirst) { activePred.prev.load().isNone() } else { itemExists(activePred) }) &&
            (if (isLast) { activeSucc.next.load().isNone() } else { itemExists(activeSucc) })) {
            updateHead()
            updateTail()
            if (isFirst) {
                x.prev.store(Some(prevTerminator))
            } else {
                x.prev.store(Some(x))
            }
            if (isLast) {
                x.next.store(Some(nextTerminator))
            } else {
                x.next.store(Some(x))
            }
        }
    }

    private func unlinkFirst(first: ConcurrentLinkedDequeNode<T>, next: ConcurrentLinkedDequeNode<T>): Unit {
        var o: ?ConcurrentLinkedDequeNode<T> = None
        var p = next
        while (true) {
            let qOpt = p.next.load()
            if (itemExists(p) || qOpt.isNone()) {
                if (let Some(oo) <- o) {
                    if (!prevIsSelf(p) && first.next.compareAndSwap(Some(next), Some(p))) {
                        skipDeletedPredecessors(p)
                        if (first.prev.load().isNone() &&
                            (p.next.load().isNone() || itemExists(p)) &&
                            sameOpt(p.prev.load(), Some(first))) {
                            updateHead()
                            updateTail()
                            oo.next.store(Some(oo))
                            oo.prev.store(Some(prevTerminator))
                        }
                    }
                }
                return
            }
            let q = qOpt.getOrThrow()
            if (refEq(p, q)) {
                return
            }
            o = Some(p)
            p = q
        }
    }

    private func unlinkLast(last: ConcurrentLinkedDequeNode<T>, prev: ConcurrentLinkedDequeNode<T>): Unit {
        var o: ?ConcurrentLinkedDequeNode<T> = None
        var p = prev
        while (true) {
            let qOpt = p.prev.load()
            if (itemExists(p) || qOpt.isNone()) {
                if (let Some(oo) <- o) {
                    if (!nextIsSelf(p) && last.prev.compareAndSwap(Some(prev), Some(p))) {
                        skipDeletedSuccessors(p)
                        if (last.next.load().isNone() &&
                            (p.prev.load().isNone() || itemExists(p)) &&
                            sameOpt(p.next.load(), Some(last))) {
                            updateHead()
                            updateTail()
                            oo.prev.store(Some(oo))
                            oo.next.store(Some(nextTerminator))
                        }
                    }
                }
                return
            }
            let q = qOpt.getOrThrow()
            if (refEq(p, q)) {
                return
            }
            o = Some(p)
            p = q
        }
    }

    private func pollFirst(): ?T {
        while (true) {
            let firstN = firstNode()
            var p = firstN
            while (true) {
                match (p.item.load()) {
                    case Some(box) =>
                        if (firstN.prev.load().isSome()) {
                            break
                        }
                        if (p.item.compareAndSwap(Some(box), None<Box<T>>)) {
                            unlink(p)
                            size_.fetchSub(1)
                            return Some(box.value)
                        }
                    case None => ()
                }
                match (p.next.load()) {
                    case Some(next) =>
                        if (refEq(p, next)) {
                            break
                        }
                        p = next
                    case None =>
                        if (firstN.prev.load().isSome()) {
                            break
                        }
                        return None<T>
                }
            }
        }
        None<T>
    }

    private func pollLast(): ?T {
        while (true) {
            let lastN = lastNode()
            var p = lastN
            while (true) {
                match (p.item.load()) {
                    case Some(box) =>
                        if (lastN.next.load().isSome()) {
                            break
                        }
                        if (p.item.compareAndSwap(Some(box), None<Box<T>>)) {
                            unlink(p)
                            size_.fetchSub(1)
                            return Some(box.value)
                        }
                    case None => ()
                }
                match (p.prev.load()) {
                    case Some(prev) =>
                        if (refEq(p, prev)) {
                            break
                        }
                        p = prev
                    case None =>
                        if (lastN.next.load().isSome()) {
                            break
                        }
                        return None<T>
                }
            }
        }
        None<T>
    }

    private func peekFirst(): ?T {
        while (true) {
            let firstN = firstNode()
            var p = firstN
            var result: ?T = None<T>
            var found = false
            var restart = false
            while (true) {
                match (p.item.load()) {
                    case Some(box) =>
                        result = Some(box.value)
                        found = true
                        break
                    case None => ()
                }
                match (p.next.load()) {
                    case Some(next) =>
                        if (refEq(p, next)) {
                            restart = true
                            break
                        }
                        p = next
                    case None => break
                }
            }
            if (restart) {
                continue
            }
            if (firstN.prev.load().isSome()) {
                continue
            }
            if (found) {
                return result
            }
            return None<T>
        }
        None<T>
    }

    private func peekLast(): ?T {
        while (true) {
            let lastN = lastNode()
            var p = lastN
            var result: ?T = None<T>
            var found = false
            var restart = false
            while (true) {
                match (p.item.load()) {
                    case Some(box) =>
                        result = Some(box.value)
                        found = true
                        break
                    case None => ()
                }
                match (p.prev.load()) {
                    case Some(prev) =>
                        if (refEq(p, prev)) {
                            restart = true
                            break
                        }
                        p = prev
                    case None => break
                }
            }
            if (restart) {
                continue
            }
            if (lastN.next.load().isSome()) {
                continue
            }
            if (found) {
                return result
            }
            return None<T>
        }
        None<T>
    }

    public func addFirst(element: T): Unit {
        linkFirst(element)
    }

    public func addLast(element: T): Unit {
        linkLast(element)
    }

    public func removeFirst(): ?T {
        pollFirst()
    }

    public func removeLast(): ?T {
        pollLast()
    }

    public prop first: ?T {
        get() {
            peekFirst()
        }
    }

    public prop last: ?T {
        get() {
            peekLast()
        }
    }

    public func toArray(): Array<T> {
        let list = ArrayList<T>()
        var p = firstNode()
        while (true) {
            if (let Some(box) <- p.item.load()) {
                list.add(box.value)
            }
            match (p.next.load()) {
                case Some(next) =>
                    if (refEq(p, next)) {
                        let f = firstNode()
                        if (refEq(f, p)) {
                            break
                        }
                        p = f
                    } else {
                        p = next
                    }
                case None => break
            }
        }
        list.toArray()
    }

    public func iterator(): Iterator<T> {
        ConcurrentSnapshotIterator<T>(toArray())
    }

    public func isEmpty(): Bool {
        peekFirst().isNone()
    }

    public prop size: Int64 {
        get() {
            size_.load()
        }
    }
}
