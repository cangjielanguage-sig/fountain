/*
Copyright (c) 2027 WuJingrun（吴京润）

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
package fountain::f_ui.reactive

import std.collection.{ArrayList, HashMap}

public class ReactiveException <: Exception {
    public init(message: String) {
        super(message)
    }
}

public enum EqualityPolicy {
    | Default
    | Never
}

public interface Readable<T> {
    func get(): T
}

public interface Dependency {
    func dependencyId(): Int64
    func addObserver(observer: Observer): Unit
    func removeObserver(observer: Observer): Unit
}

public interface Observer {
    func observerId(): Int64
    func markDirty(): Unit
}

public interface Disposable {
    func dispose(): Unit
}

var nextReactiveId: Int64 = 1

func newReactiveId(): Int64 {
    let id = nextReactiveId
    nextReactiveId += 1
    id
}

public func allocateObserverId(): Int64 {
    newReactiveId()
}

class Tracker {
    let ownerId: Int64
    let deps = ArrayList<Dependency>()
    let seen = HashMap<Int64, Bool>()

    init(ownerId: Int64) {
        this.ownerId = ownerId
    }

    func hasDependency(id: Int64): Bool {
        this.seen.get(id).isSome()
    }

    func track(source: Dependency): Unit {
        let id = source.dependencyId()
        if (this.seen.get(id).isNone()) {
            this.seen.add(id, true)
            this.deps.add(source)
        }
    }
}

var currentTracker: Option<Tracker> = None
var activeEffect: Option<Effect> = None
var batchDepth: Int64 = 0
let batchPending = ArrayList<Observer>()
let batchPendingIds = HashMap<Int64, Bool>()
let pendingEffects = ArrayList<Effect>()
let pendingEffectIds = HashMap<Int64, Bool>()

func trackRead(source: Dependency): Unit {
    match (currentTracker) {
        case Some(t) => t.track(source)
        case None => ()
    }
}

func notifySelfWrite(sourceId: Int64): Unit {
    match (activeEffect) {
        case Some(e) =>
            match (currentTracker) {
                case Some(t) =>
                    if (t.hasDependency(sourceId)) {
                        e.markDirty()
                    }
                case None => ()
            }
        case None => ()
    }
}

func notifyObserver(observer: Observer): Unit {
    if (batchDepth > 0) {
        let id = observer.observerId()
        if (batchPendingIds.get(id).isNone()) {
            batchPendingIds.add(id, true)
            batchPending.add(observer)
        }
    } else {
        observer.markDirty()
    }
}

func flushPendingObservers(): Unit {
    if (batchPending.size == 0) {
        return
    }
    let snapshot = batchPending.toArray()
    batchPending.clear()
    batchPendingIds.clear()
    for (o in snapshot) {
        o.markDirty()
    }
}

func queueEffect(effect: Effect): Unit {
    let id = effect.observerId()
    if (pendingEffectIds.get(id).isNone()) {
        pendingEffectIds.add(id, true)
        pendingEffects.add(effect)
    }
}

func removeObserverFromList(list: ArrayList<Observer>, observer: Observer): Unit {
    let oid = observer.observerId()
    for (i in 0..list.size) {
        if (list[i].observerId() == oid) {
            list.remove(at: i)
            return
        }
    }
}

func removeFromDeps(observer: Observer, deps: ArrayList<Dependency>): Unit {
    for (d in deps) {
        d.removeObserver(observer)
    }
    deps.clear()
}

/** 可写状态；读取时自动登记依赖，写入按判等策略通知订阅者。 */
public class Signal<T> <: Dependency & Readable<T> where T <: Equatable<T> {
    let id: Int64
    var current: T
    public var version: Int64 = 0
    let compare: Option<(T, T) -> Bool>
    let policy: EqualityPolicy
    let observers = ArrayList<Observer>()

    public init(initial: T, compare!: Option<(T, T) -> Bool> = None,
        policy!: EqualityPolicy = EqualityPolicy.Default) {
        this.id = newReactiveId()
        this.current = initial
        this.compare = compare
        this.policy = policy
    }

    public mut prop value: T {
        get() {
            trackRead(this)
            this.current
        }
        set(v) {
            this.write(v)
        }
    }

    public func get(): T {
        trackRead(this)
        this.current
    }

    public func set(v: T): Unit {
        this.write(v)
    }

    func shouldNotify(old: T, fresh: T): Bool {
        match (this.policy) {
            case Never => true
            case Default =>
                match (this.compare) {
                    case Some(cmp) => !cmp(old, fresh)
                    case None => !(old == fresh)
                }
        }
    }

    func write(v: T): Unit {
        let old = this.current
        if (!this.shouldNotify(old, v)) {
            return
        }
        this.current = v
        this.version += 1
        let snapshot = this.observers.toArray()
        for (o in snapshot) {
            notifyObserver(o)
        }
        notifySelfWrite(this.id)
    }

    /** 原地修改后绕过判等强制通知；回调抛异常时不通知。 */
    public func modify(fn: (T) -> Unit): Unit {
        fn(this.current)
        this.version += 1
        let snapshot = this.observers.toArray()
        for (o in snapshot) {
            notifyObserver(o)
        }
    }

    public func observerCount(): Int64 {
        this.observers.size
    }

    public func dependencyId(): Int64 {
        this.id
    }

    public func addObserver(observer: Observer): Unit {
        let oid = observer.observerId()
        for (o in this.observers) {
            if (o.observerId() == oid) {
                return
            }
        }
        this.observers.add(observer)
    }

    public func removeObserver(observer: Observer): Unit {
        removeObserverFromList(this.observers, observer)
    }
}

/** 派生值：懒求值、缓存、版本戳校验；依赖变化只标脏并向下游传播，读取时重算一次。 */
public class Computed<T> <: Dependency & Observer & Disposable {
    let id: Int64
    let fn: () -> T
    var valueOpt: Option<T> = None
    var dirty: Bool = true
    var disposed: Bool = false
    var version: Int64 = 0
    let deps = ArrayList<Dependency>()
    let observers = ArrayList<Observer>()

    public init(fn: () -> T, scope!: Option<Scope> = None) {
        this.id = newReactiveId()
        this.fn = fn
        match (scope) {
            case Some(s) => s.add(this)
            case None => ()
        }
    }

    public prop value: T {
        get() {
            trackRead(this)
            if (this.dirty) {
                this.recompute()
            }
            match (this.valueOpt) {
                case Some(v) => v
                case None => throw ReactiveException("Computed 尚未求值")
            }
        }
    }

    func recompute(): Unit {
        removeFromDeps(this, this.deps)
        let tracker = Tracker(this.id)
        let save = currentTracker
        currentTracker = Some(tracker)
        var fresh: T
        try {
            fresh = this.fn()
        } catch (e: Exception) {
            currentTracker = save
            throw e
        }
        currentTracker = save
        this.valueOpt = Some(fresh)
        for (d in tracker.deps) {
            d.addObserver(this)
            this.deps.add(d)
        }
        this.dirty = false
        this.version += 1
    }

    public func observerId(): Int64 {
        this.id
    }

    public func markDirty(): Unit {
        if (this.disposed) {
            return
        }
        if (!this.dirty) {
            this.dirty = true
            let snapshot = this.observers.toArray()
            for (o in snapshot) {
                notifyObserver(o)
            }
        }
    }

    public func dependencyId(): Int64 {
        this.id
    }

    public func addObserver(observer: Observer): Unit {
        let oid = observer.observerId()
        for (o in this.observers) {
            if (o.observerId() == oid) {
                return
            }
        }
        this.observers.add(observer)
    }

    public func removeObserver(observer: Observer): Unit {
        removeObserverFromList(this.observers, observer)
    }

    public func dispose(): Unit {
        if (this.disposed) {
            return
        }
        this.disposed = true
        removeFromDeps(this, this.deps)
        this.observers.clear()
    }
}

/** 副作用：脏了才执行，由 `flushEffects()` 统一刷新；执行中写自身依赖会再执行一次（有上限）。 */
public class Effect <: Observer & Disposable {
    let id: Int64
    let fn: () -> Unit
    let maxReentry: Int64
    var dirty: Bool = true
    var disposed: Bool = false
    var running: Bool = false
    let deps = ArrayList<Dependency>()

    public init(fn: () -> Unit, maxReentry!: Int64 = 100, scope!: Option<Scope> = None) {
        this.id = newReactiveId()
        this.fn = fn
        this.maxReentry = maxReentry
        queueEffect(this)
        match (scope) {
            case Some(s) => s.add(this)
            case None => ()
        }
    }

    public func observerId(): Int64 {
        this.id
    }

    public func markDirty(): Unit {
        if (this.disposed) {
            return
        }
        if (this.running) {
            this.dirty = true
            return
        }
        if (!this.dirty) {
            this.dirty = true
            queueEffect(this)
        }
    }

    func executeIfDirty(): Unit {
        if (this.disposed || !this.dirty) {
            return
        }
        var rounds = 0
        while (this.dirty && !this.disposed) {
            rounds += 1
            if (rounds > this.maxReentry) {
                this.dirty = false
                throw ReactiveException("Effect 重入次数超过上限：${this.maxReentry}")
            }
            this.dirty = false
            this.running = true
            removeFromDeps(this, this.deps)
            let tracker = Tracker(this.id)
            let save = currentTracker
            let saveEffect = activeEffect
            currentTracker = Some(tracker)
            activeEffect = Some(this)
            try {
                this.fn()
            } catch (e: Exception) {
                currentTracker = save
                activeEffect = saveEffect
                this.running = false
                throw e
            }
            currentTracker = save
            activeEffect = saveEffect
            for (d in tracker.deps) {
                d.addObserver(this)
                this.deps.add(d)
            }
            this.running = false
        }
    }

    public func dispose(): Unit {
        if (this.disposed) {
            return
        }
        this.disposed = true
        this.dirty = false
        removeFromDeps(this, this.deps)
    }
}

/** 生命周期域：统一收集并逆序释放订阅、副作用、派生值与子域。 */
public class Scope <: Disposable {
    let items = ArrayList<Disposable>()
    var disposed: Bool = false

    public init() {}

    public func add(item: Disposable): Unit {
        if (this.disposed) {
            item.dispose()
            return
        }
        this.items.add(item)
    }

    public func effect(fn: () -> Unit, maxReentry!: Int64 = 100): Effect {
        let e = Effect(fn, maxReentry: maxReentry)
        this.add(e)
        e
    }

    public func computed<T>(fn: () -> T): Computed<T> {
        let c = Computed(fn)
        this.add(c)
        c
    }

    public func child(): Scope {
        let s = Scope()
        this.add(s)
        s
    }

    public func dispose(): Unit {
        if (this.disposed) {
            return
        }
        this.disposed = true
        var i = this.items.size - 1
        while (i >= 0) {
            this.items[i].dispose()
            i -= 1
        }
        this.items.clear()
    }

    public func isDisposed(): Bool {
        this.disposed
    }
}

/** 批量更新：最外层结束时统一通知并去重待通知观察者。 */
public func batch(fn: () -> Unit): Unit {
    batchDepth += 1
    try {
        fn()
    } catch (e: Exception) {
        batchDepth -= 1
        if (batchDepth == 0) {
            flushPendingObservers()
        }
        throw e
    }
    batchDepth -= 1
    if (batchDepth == 0) {
        flushPendingObservers()
    }
}

/** 不建立依赖的读取。 */
public func untracked<T>(fn: () -> T): T {
    let save = currentTracker
    currentTracker = None
    var result: T
    try {
        result = fn()
    } catch (e: Exception) {
        currentTracker = save
        throw e
    }
    currentTracker = save
    result
}

/** 在 `fn` 执行期间收集读取到的依赖，不自动注册观察者。 */
public func collectDependencies<T>(fn: () -> T): (Array<Dependency>, T) {
    let tracker = Tracker(0)
    let save = currentTracker
    currentTracker = Some(tracker)
    var result: T
    try {
        result = fn()
    } catch (e: Exception) {
        currentTracker = save
        throw e
    }
    currentTracker = save
    (tracker.deps.toArray(), result)
}

/** 执行所有脏副作用（含执行中新标脏的）直到稳定。 */
public func flushEffects(): Unit {
    var guard = 0
    while (pendingEffects.size > 0) {
        guard += 1
        if (guard > 100000) {
            throw ReactiveException("flushEffects 循环次数超过上限")
        }
        let snapshot = pendingEffects.toArray()
        pendingEffects.clear()
        pendingEffectIds.clear()
        for (e in snapshot) {
            e.executeIfDirty()
        }
    }
}

/** 便捷构造：永不相等策略（每次写入都通知）。 */
public func neverEqualSignal<T>(initial: T): Signal<T> where T <: Equatable<T> {
    Signal<T>(initial, policy: EqualityPolicy.Never)
}
