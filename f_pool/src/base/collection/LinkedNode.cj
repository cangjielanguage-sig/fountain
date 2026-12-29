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

import std.sync.{Mutex, AtomicInt8, AtomicOptionReference}
import fountain::f_exception.UnreachableException

const VALUE_NODE_IDLE = 0i8
const VALUE_NODE_BUSY = 1i8
const VALUE_NODE_CHECKING = 2i8
const VALUE_NODE_INVALIDATED = 3i8
protected abstract class Node<T> {
    protected open func insertPrev(value: T): ValueNode<T> {
        throw UnreachableException()
    }
    protected open func insertNext(value: T): ValueNode<T> {
        throw UnreachableException()
    }
    protected open func prevForChecking(): ?Node<T> {
        throw UnreachableException()
    }
    protected open func nextForGet(): ?T {
        throw UnreachableException()
    }
    protected open mut prop prev: Node<T>{
        get(){
            throw UnreachableException()
        }
        set(value){
            throw UnreachableException()
        }
    }
    protected open mut prop next: Node<T>{
        get(){
            throw UnreachableException()
        }
        set(value){
            throw UnreachableException()
        }
    }
}

abstract class AbstractNode<T> <: Node<T> {
    AbstractNode(
        let globalLock: Mutex
    ){}
}

protected class HeadNode<T> <: AbstractNode<T> {
    private let next_ = AtomicOptionReference<Node<T>>()
    protected let tail: TailNode<T>
    private let recycler: NodeRecycler<T>
    protected init(globalLock: Mutex){
        super(globalLock)
        let r = NodeRecycler<T>()
        this.recycler = r
        synchronized(globalLock){
            this.tail = TailNode<T>(globalLock, r)
            this.next = tail
            tail.prev = this
        }
        
    }
    protected func insertNext(value: T): ValueNode<T> {
        synchronized(globalLock){
            recycler.acquire(globalLock, this, next, value)
        }
    }
    /** 队尾入队（复用空闲节点，无新分配）。 */
    protected func insertPrevTail(value: T): ValueNode<T> {
        synchronized(globalLock){
            recycler.acquire(globalLock, tail.prev, tail, value)
        }
    }
    protected mut prop next: Node<T> {
        get(){
            this.next_.load().getOrThrow()
        }
        set(value){
            this.next_.store(value)
        }
    }
    /** 只读后继访问器（不改变任何状态），供队列统计节点数使用。 */
    protected func nextForCount(): ?Node<T> {
        match(next){
            case x: TailNode<T> => None
            case x: ValueNode<T> => x
            case _ => None
        }
    }
    protected func nextForGet(): ?T {
        match(next){
            case x: TailNode<T> => None
            case x: ValueNode<T> => 
                if(x.idle){
                    x.setBusy()
                    return x.takeValueAndRemove()
                }
                x.nextForGet()
            case _ => throw UnreachableException()
        }
    }
}
protected class TailNode<T> <: AbstractNode<T> {
    private let prev_ = AtomicOptionReference<Node<T>>()
    private let recycler: NodeRecycler<T>
    init(globalLock: Mutex, recycler: NodeRecycler<T>){
        super(globalLock)
        this.recycler = recycler
    }
    protected func insertPrev(value: T): ValueNode<T> {
        synchronized(globalLock){
            recycler.acquire(globalLock, prev, this, value)
        }
    }
    protected func prevForChecking(): ?Node<T> {
        match(prev){
            case x: HeadNode<T> => None
            case x: ValueNode<T> => 
                if(x.idle){
                    synchronized(globalLock){
                        if(x.idle){
                            x.setChecking()
                            return x
                        }
                    }
                }
                x.prevForChecking()
            case _ => throw UnreachableException()
        }
    }
    protected mut prop prev: Node<T> {
        get(){
            this.prev_.load().getOrThrow()
        }
        set(value){
            this.prev_.store(value)
        }
    }
}
/** 节点回收池：只在所属队列的 globalLock 临界区内访问；避免每次入队都新建 ValueNode。 */
class NodeRecycler<T> {
    private var freeHead: ?ValueNode<T> = None
    func acquire(globalLock: Mutex, prev: Node<T>, next: Node<T>, value: T): ValueNode<T> {
        if (let Some(n) <- freeHead) {
            freeHead = n.freeNext()
            n.reinit(prev, next, value)
            return n
        }
        ValueNode<T>(globalLock, this, prev, next, value)
    }
    func recycle(n: ValueNode<T>): Unit {
        n.setFreeNext(freeHead)
        freeHead = n
    }
}
protected class ValueNode<T> <: AbstractNode<T> {
    private let status = AtomicInt8(VALUE_NODE_IDLE)
    private let prev_ = AtomicOptionReference<Node<T>>()
    private let next_ = AtomicOptionReference<Node<T>>()
    private let recycler: NodeRecycler<T>
    private var value_: ?T
    private var freeNext_: ?ValueNode<T> = None
    ValueNode(globalLock: Mutex, recycler: NodeRecycler<T>, prev: Node<T>, next: Node<T>, value: T){
        super(globalLock)
        this.recycler = recycler
        this.value_ = Some(value)
        synchronized(globalLock){
            this.prev = prev
            this.next = next
            match(next){
                case n: TailNode<T> => n.prev = this
                case n: ValueNode<T> => n.prev = this
                case _ => throw UnreachableException()
            }
            match(prev){
                case p: HeadNode<T> => p.next = this
                case p: ValueNode<T> => p.next = this
                case _ => throw UnreachableException()
            }
        }
    }
    prop value: T {
        get(){ value_.getOrThrow() }
    }
    func freeNext(): ?ValueNode<T> { freeNext_ }
    func setFreeNext(n: ?ValueNode<T>): Unit { freeNext_ = n }
    /** 复用节点（调用方持 globalLock）：重置状态/值并重新挂链。 */
    func reinit(prev: Node<T>, next: Node<T>, value: T): Unit {
        status.store(VALUE_NODE_IDLE)
        value_ = Some(value)
        freeNext_ = None
        this.prev = prev
        this.next = next
        match(next){
            case n: TailNode<T> => n.prev = this
            case n: ValueNode<T> => n.prev = this
            case _ => throw UnreachableException()
        }
        match(prev){
            case p: HeadNode<T> => p.next = this
            case p: ValueNode<T> => p.next = this
            case _ => throw UnreachableException()
        }
    }
    /** 摘链、取走值并回收节点（调用方持 globalLock）。 */
    func takeValueAndRemove(): T {
        let v = value_.getOrThrow()
        value_ = None
        doRemove()
        recycler.recycle(this)
        v
    }
    /** 摘链并回收节点（丢弃值，调用方持 globalLock）。 */
    func removeAndRecycle(): Unit {
        value_ = None
        doRemove()
        recycler.recycle(this)
    }
    protected mut prop prev: Node<T> {
        get(){
            this.prev_.load().getOrThrow()
        }
        set(value){
            this.prev_.store(value)
        }
    }
    protected mut prop next: Node<T> {
        get(){
            this.next_.load().getOrThrow()
        }
        set(value){
            this.next_.store(value)
        }
    }
    func remove(): Unit {
        synchronized(globalLock){
            removeAndRecycle()
        }
    }
    func doRemove(): Unit {
        match(next){
            case n: TailNode<T> => n.prev = this.prev
            case n: ValueNode<T> => n.prev = this.prev
            case _ => throw UnreachableException()
        }
        match(prev){
            case p: HeadNode<T> => p.next = this.next
            case p: ValueNode<T> => p.next = this.next
            case _ => throw UnreachableException()
        }
    }
    protected func prevForChecking(): ?Node<T> {
        var node: Node<T> = this.prev
        while(let x: ValueNode<T> <- node){
            if(!x.idle){
                node = x.prev
                sleep(Duration.Zero)
                continue
            }
            synchronized(globalLock){
                if(!x.idle){
                    node = x.prev
                    sleep(Duration.Zero)
                    continue
                }
                x.setChecking()
                return x
            }
            sleep(Duration.Zero)
        }
        None
    }
    /** 只读后继访问器（不改状态）。 */
    protected func nextForCount(): ?Node<T> {
        match(next){
            case x: ValueNode<T> => x
            case _ => None
        }
    }
    protected func nextForGet(): ?T {
        var node: Node<T> = this.next
        while(let x: ValueNode<T> <- node){
            if(!x.idle){
                node = x.next
                sleep(Duration.Zero)
                continue
            }
            // 调用方已持 globalLock（SyncDeque.remove/removeNoCheck 在同一临界区内取项）
            if(x.idle){
                x.setBusy()
                return x.takeValueAndRemove()
            }
            node = x.next
            sleep(Duration.Zero)
        }
        None
    }
    prop checking: Bool {
        get(){
            status.load() == VALUE_NODE_CHECKING
        }
    }
    prop idle: Bool {
        get(){
            status.load() == VALUE_NODE_IDLE
        }
    }
    prop busy: Bool {
        get(){
            status.load() == VALUE_NODE_BUSY
        }
    }
    prop invalidated: Bool {
        get(){
            status.load() == VALUE_NODE_INVALIDATED
        }
    }
    func setIdle(): Unit {
        status.store(VALUE_NODE_IDLE)
    }
    func setBusy(): Unit {
        status.store(VALUE_NODE_BUSY)
    }
    func setInvalidated(): Unit {
        status.store(VALUE_NODE_INVALIDATED)
    }
    func setChecking(): Unit {
        status.store(VALUE_NODE_CHECKING)
    }
    /**
     * 校验池项：`fn` 为 false 时摘除该节点。
     * `onRemoved` 在**摘节点的同一临界区**内执行，供调用方把「队列计数 `s` 递减」并进来
     * —— 否则「节点已摘、计数未减」的中间态会被并发的不变量校验当成记账脱钩（见 .autocode/bugs/bug-archived-on-20261004.md 7.4）。
     *
     * `fn` 抛异常时**先把节点还原成 idle 再往外抛**：调用方 `SyncDeque.check` 的遍历会因异常退出，
     * 而本节点此刻停在「正在校验」的中间状态（CHECKING）—— 既不会被 `nextForGet` 取走，
     * 也不会再被 `prevForChecking` 挑中清理 ⇒ 等于永久丢一个池项，池会「记着有项、却一个也取不出来」
     * （历史症状见 .autocode/bugs/bug-archived-on-20261004.md 7.2）。
     */
    protected func check(fn: (T) -> Bool, onRemoved!: () -> Unit = {=>}): Bool {
        var valid = false
        try {
            valid = fn(value)
        } catch (e: Exception) {
            this.setIdle()
            throw e
        }
        if(valid){
            this.setIdle()
            true
        }else{
            synchronized(globalLock){
                removeAndRecycle()
                onRemoved()
            }
            false
        }
    }
}