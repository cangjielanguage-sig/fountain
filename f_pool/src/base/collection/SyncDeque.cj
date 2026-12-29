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

import fountain::f_base.StringGenerator
import std.sync.{Mutex, AtomicInt64}
import std.ref.*
import fountain::f_pool.diagnostics.PoolDiagnostics

/** 操作代号 → 名字：不变量告警里带上"当时在跑哪类操作"，便于再现时定位触发源（见 .autocode/bugs/bug-archived-on-20261004.md 7.2）。 */
private let DEQUE_OP_NAMES = ['insertHead', 'insertTail', 'prepend', 'append', 'remove', 'check', 'reconcile']

protected interface Deque<T> {
    func insertHead(value: T): Unit
    func insertTail(value: T): Unit
    func prepend(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Unit
    func append(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Unit
    func prependNoCheck(value: T, destroier: (T) -> Unit): Unit
    func appendNoCheck(value: T, destroier: (T) -> Unit): Unit
    func remove(checker: (T) -> Bool, destroier: (T) -> Unit): ?T
    func removeNoCheck(): ?T
    func check(running: () -> Bool, checker: (T) -> Bool, taskPusher: () -> Unit): Int64
    /** 主动审计自愈（巡检线程每轮调用）：返回校正的动作数，见 .autocode/bugs/bug-archived-on-20261004.md 7.12。 */
    func audit(): Int64
    prop size: Int64
}
public class SyncDeque<T> <: Deque<T> {
    private let head = HeadNode<T>(Mutex())
    private var s = AtomicInt64(0)
    /** 已借出（不在队列里）的数量。不变量：s ≡ 队列节点数 + out；只在 head.globalLock 内读写。 */
    private var out = 0i64
    /**
     * 挂在队列上的 `ValueNode` 数。**只在 `head.globalLock` 临界区里**与 `s`/`out` 一起维护
     * （插入 4 处 +1、被取走/校验不过摘掉 2 处 −1），供 `selfCheck` 用 **O(1)** 判据核对
     * `s ≡ nodes + out` —— 原来那里每 1e4 次操作就在锁里实走一遍全队列，队列 50 万时单次采样 ~107 ms
     * （见 .autocode/bugs/bug-pool.md §3 `POOL-L4`）。计数的漂移由 `reconcileIfWedge()` 的实走对账并修正。
     */
    private var nodes = 0i64

    private let opCount = AtomicInt64(0)
    /** 最近一次进入的操作代号（诊断用，见 .autocode/bugs/bug-archived-on-20261004.md 7.2）。 */
    private let lastOp = AtomicInt64(0)
    /**
     * 正在执行的 `check()` 调用数（含「已标记 CHECKING、尚未处理/还原」的节点）。
     * 自愈只在它为 0 时动手：有 check 在飞时，非 idle 节点是合法的中间态（见 .autocode/bugs/bug-archived-on-20261004.md 7.2）。
     */
    private let checkers = AtomicInt64(0)

    /**
     * 低频自检：不变量 `s ≡ 挂着的节点数 + out`，**在 `head.globalLock` 临界区内**核对
     * （临界区外采集分不清「真丢项」与「并发中间态」，见 .autocode/bugs/bug-archived-on-20261004.md 7.2）。
     *
     * **O(1)**：节点数读锁内维护的 `nodes` 计数，不再实走全队列 —— 原来这里每 1e4 次操作就在锁里走一遍，
     * 队列 50 万时单次采样要 ~107 ms（见 .autocode/bugs/bug-pool.md §3 `POOL-L4`）。全遍历没有消失，
     * 只是**降级成低频 ground truth**：`reconcileIfWedge()`（每次取不到项 + 每分钟的 `audit()`）实走一遍，
     * 与 `nodes` 对账并顺手修正计数。
     *
     * 原来这里还有一条「记着有项却一个也取不出来（`idle == 0`）」的告警 —— 它的判据要数 idle 节点（O(n)），
     * 现在由同一条低频路径覆盖：取不到项时 `reconcileIfWedge()` 会救回滞留项并打 `WEDGE-HEAL`
     * （巡检被关掉的池 —— `checkInterval` 为 `Duration.Max`/`<= 0` —— 要等下一次取不到项才报）。
     * 这里只告警（不改变行为）。
     */
    private func selfCheck(): Unit {
        if (opCount.fetchAdd(1) % 10000 != 0) {
            return
        }
        // 锁内只**拼消息**，钩子统一在锁外调：钩子是应用可替换的（`redirectWarningsTo`），
        // 可能很慢、也可能再操作池 —— 不能在 `head.globalLock` 里跑（会挡住这个 deque 的所有取还，
        // 见 .autocode/bugs/bug-pool.md §3 `POOL-L1`）。
        var errorMsg: ?String = None
        synchronized(head.globalLock){
            let total = nodes
            let o = out
            let sa = s.load()
            if (sa != total + o) {
                errorMsg = "DEQUE-SELFCHECK] invariant broken: size=${sa} nodes=${total} out=${o}, lastOp=${DEQUE_OP_NAMES[lastOp.load()]}"
            }
        }
        if (let Some(m) <- errorMsg) {
            PoolDiagnostics.error(m)
        }
    }

    private func markBorrowed(): Unit {
        out += 1
    }

    private func markReturned(): Unit {
        if (out > 0) {
            out -= 1
        }
    }

    /**
     * 只读遍历队列，返回 (节点总数, idle 数, checking 数)。用于自检与自愈前的现场核对。
     * 挂在队列上的节点只有 idle（可取）与非 idle（滞留在校验中，取不到）两种。
     */
    private func countNodes(): (Int64, Int64, Int64) {
        var total = 0
        var idles = 0
        var checkings = 0
        var node: ?Node<T> = head.nextForCount()
        while(let Some(n: ValueNode<T>) <- node){
            total += 1
            if(n.idle){
                idles += 1
            }else if(n.checking){
                checkings += 1
            }
            node = n.nextForCount()
        }
        (total, idles, checkings)
    }
    public func insertHead(value: T): Unit {
        lastOp.store(0)
        synchronized(head.globalLock){
            head.insertNext(value)
            s.fetchAdd(1)
            nodes += 1
        }
        PoolDiagnostics.onItemAdded()
        selfCheck()
    }
    public func insertTail(value: T): Unit {
        lastOp.store(1)
        synchronized(head.globalLock){
            head.insertPrevTail(value)
            s.fetchAdd(1)
            nodes += 1
        }
        PoolDiagnostics.onItemAdded()
        selfCheck()
    }
    public func prepend(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Unit {
        lastOp.store(2)
        if(checkedBeforeReturn(value, checker, destroier)){
            synchronized(head.globalLock){
                head.insertNext(value)
                nodes += 1         // 归还：节点 +1、out −1（`s` 不变，见 §3 POOL-L4 的计数说明）
                markReturned()
                PoolDiagnostics.onItemReturned()
            }
        }
        selfCheck()
    }
    public func append(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Unit {
        lastOp.store(3)
        if(checkedBeforeReturn(value, checker, destroier)){
            synchronized(head.globalLock){
                head.insertPrevTail(value)
                nodes += 1         // 同上
                markReturned()
                PoolDiagnostics.onItemReturned()
            }
        }
        selfCheck()
    }
    /** 无校验版 prepend：`checkOnReturning = false` 热路径使用，语义等同 checker 恒真。 */
    public func prependNoCheck(value: T, destroier: (T) -> Unit): Unit {
        lastOp.store(2)
        synchronized(head.globalLock){
            head.insertNext(value)
            nodes += 1
            markReturned()
            PoolDiagnostics.onItemReturned()
        }
        selfCheck()
    }
    /** 无校验版 append：`checkOnReturning = false` 热路径使用，语义等同 checker 恒真。 */
    public func appendNoCheck(value: T, destroier: (T) -> Unit): Unit {
        lastOp.store(3)
        synchronized(head.globalLock){
            head.insertPrevTail(value)
            nodes += 1
            markReturned()
            PoolDiagnostics.onItemReturned()
        }
        selfCheck()
    }
    /**
     * 归还前的校验：`checker` 抛异常时**先按"校验不过"把这一项结清**（销毁 + 计数还原）再把异常抛出去。
     * 否则这一项既不算已归还、也没被销毁 ⇒ 永久挂在 `out` 上：池项凭空消失、池会越用越小（见 .autocode/bugs/bug-archived-on-20261004.md 7.12）。
     */
    private func checkedBeforeReturn(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Bool {
        var valid = false
        try {
            valid = checker(value)
        } catch (e: Exception) {
            discardItem(value, destroier)
            throw e
        }
        if(!valid){
            discardItem(value, destroier)
        }
        valid
    }
    /** 校验不过（或校验回调抛异常）：销毁该项并把「已借出」的计数还原，保证池项不会凭空消失。 */
    private func discardItem(value: T, destroier: (T) -> Unit): Unit {
        try {
            destroier(value)
        } catch (e: Exception) {
            // 销毁回调自己抛异常也不能影响记账：这里只记数，由上层日志体现（见 .autocode/bugs/bug-archived-on-20261004.md 7.12）
            PoolDiagnostics.onCallbackError()
        }
        PoolDiagnostics.onItemDestroyed()
        synchronized(head.globalLock){
            markReturned()
            s.fetchSub(1)
        }
    }
    public func remove(checker: (T) -> Bool, destroier: (T) -> Unit): ?T {
        lastOp.store(4)
        while(true){
            // 取节点与借出计数必须在同一临界区：否则并发下会出现「节点已摘掉、计数未加」
            // 的中间态，把合法并发误判成记账脱钩（自愈就会误伤）。
            var taken = None<T>
            synchronized(head.globalLock){
                if(let Some(x) <- head.nextForGet()){
                    nodes -= 1         // 取走一个节点（`s` 不变、`out` +1，见 §3 POOL-L4 的计数说明）
                    markBorrowed()
                    PoolDiagnostics.onItemBorrowed()
                    taken = Some(x)
                }
            }
            if(let Some(x) <- taken){
                var valid = false
                try {
                    valid = checker(x)
                } catch (e: Exception) {
                    // 借出后的校验回调抛异常：这一项既没被拿走、也不算归还 ⇒ 会永久挂在 out 上
                    // （池项凭空消失）。自愈：按"校验不过"结清后再把异常抛给调用方（见 .autocode/bugs/bug-archived-on-20261004.md 7.12）。
                    discardItem(x, destroier)
                    throw e
                }
                if(valid){
                    selfCheck()
                    return x
                }else{
                    discardItem(x, destroier)
                    selfCheck()
                }
            }else{
                break
            }
        }
        reconcileIfWedge()
        None
    }
    /** 无校验版 remove：`checkOnBorrowing = false` 热路径使用，语义等同 checker 恒真。 */
    public func removeNoCheck(): ?T {
        lastOp.store(4)
        while(true){
            var taken = None<T>
            synchronized(head.globalLock){
                if(let Some(x) <- head.nextForGet()){
                    nodes -= 1
                    markBorrowed()
                    PoolDiagnostics.onItemBorrowed()
                    taken = Some(x)
                }
            }
            if(let Some(x) <- taken){
                selfCheck()
                return x
            }else{
                break
            }
        }
        reconcileIfWedge()
        None
    }

    /**
     * 自愈：`remove()` 一个项都取不到时的兜底（见 .autocode/bugs/bug-archived-on-20261004.md 7.2）。**队列本身是权威**，两种形态都按它校正：
     *
     * 1. **滞留项**：节点还挂在队列上、却不是 idle —— 它既不会被 `nextForGet` 取走，
     *    也不会再被 `prevForChecking` 挑中去清理 ⇒ 等于池记着它却永远用不上。
     *    判据只看「有没有 `check()` 在飞」：链表只在 `head.globalLock` 内改动，
     *    `ValueNode.check` 与 `check()` 的 finally 保证「`checkers` 归零时不该有非 idle 节点」
     *    ⇒ 此刻还存在的非 idle 节点必然是滞留的（不依赖计数，`out > 0` 也照样能救）。
     * 2. **计数脱钩**：`s` 与实际节点数不符（历史形态：「`s` 记着 1024 已满、队列里 0 个节点、
     *    也没有借出项」）。只在**没有借出项**时判：借出项本来就该「不在队列里」，
     *    有借出在途时 `s != nodes` 是正常的。
     * 3. **节点计数对账**：`nodes`（锁内维护的 O(1) 计数，供 `selfCheck` 用）与本轮实走的 `total` 不符 ⇒
     *    以实走为准修正并记数（§3 `POOL-L4` 把全遍历降级成低频之后，这里就是那个 ground truth）。
     */
    private func reconcileIfWedge(): Int64 {
        lastOp.store(6)
        // 锁内只做自愈 + 拼消息，告警在锁外发（同 `selfCheck`，见 §3 `POOL-L1`）
        var healMsg: ?String = None
        let actions = synchronized(head.globalLock){
            if (checkers.load() != 0) {
                return 0                // 有 check 在飞：非 idle 节点是合法中间态，不动手
            }
            let (total, idles, checkings) = countNodes()
            let o = out
            let healed = StringGenerator()
            var actions = 0
            if (total > idles) {
                let revived = reviveNonIdle()
                PoolDiagnostics.onStrandedRevived(revived)
                actions += revived
                healed.append(" stranded: nodes=").append(total).append(" idle=").append(idles)
                    .append(" checking=").append(checkings).append(" revived=").append(revived)
            }
            if (o == 0 && s.load() != total) {
                healed.append(" bookkeeping: size=").append(s.load()).append(" -> ").append(total)
                s.store(total)
                PoolDiagnostics.onBookkeepingHealed()
                actions += 1
            }
            let seenNodes = nodes
            if (seenNodes != total) {
                // O(1) 计数与实走对不上 = 计数漂移：`POOL-L4` 之后全遍历只在这条低频路径上做，
                // 这里就是 ground truth ⇒ 报告 + 以实走为准修正
                healed.append(" nodeCount: ").append(seenNodes).append(" -> ").append(total)
                nodes = total
                PoolDiagnostics.onBookkeepingHealed()
                actions += 1
            }
            if (healed.size > 0) {
                healMsg = "WEDGE-HEAL]${healed}, out=${o}, lastOp=${DEQUE_OP_NAMES[lastOp.load()]}"
            }
            actions
        }
        if (let Some(m) <- healMsg) {
            PoolDiagnostics.warn(m)
        }
        actions
    }

    /**
     * **主动审计自愈**（巡检线程每轮调用，见 .autocode/bugs/bug-archived-on-20261004.md 7.12）：不必等"取不到项"才自愈，
     * 把滞留项与计数脱钩在空闲期就修掉，避免它们攒成"池记着满、却一个也取不出来"。
     * 返回本次校正的动作数（0 = 一切正常）。
     */
    public func audit(): Int64 {
        reconcileIfWedge()
    }

    /** 把仍挂在队列上、但不是 idle 的节点还原成 idle（滞留在 CHECKING 的池项，见 `reconcileIfWedge`）。 */
    private func reviveNonIdle(): Int64 {
        var revived = 0
        var node: ?Node<T> = head.nextForCount()
        while(let Some(n: ValueNode<T>) <- node){
            if(!n.idle){
                n.setIdle()
                revived++
            }
            node = n.nextForCount()
        }
        revived
    }
    public func check(running: () -> Bool, checker: (T) -> Bool, taskPusher: () -> Unit): Int64 {
        lastOp.store(5)
        var rm = 0
        checkers.fetchAdd(1)
        var pending: ?Node<T> = head.tail.prevForChecking()
        try {
            while(let Some(n: ValueNode<T>) <- pending){
                if(!running()){
                    break
                }
                pending = n.prevForChecking()
                // 摘节点与 s 递减必须在同一临界区（见 .autocode/bugs/bug-archived-on-20261004.md 7.4）：分属两处时会留下
                // 「节点已摘、s 未减」的中间态，被并发的不变量校验误判成记账脱钩。
                if(!n.check(checker, onRemoved: {=>
                    s.fetchSub(1)
                    nodes -= 1         // 校验不过 ⇒ 摘节点（与 s 递减同一临界区，见 §3 POOL-L4）
                })){
                    taskPusher()
                    rm++
                }
                sleep(Duration.Zero)
            }
        } finally {
            // 任何退出路径（`!running()`、checker 抛异常、taskPusher 抛异常）都必须把
            // 「已标记 CHECKING、还没被处理」的节点还原：停在 CHECKING 的节点既取不到、
            // 也不会再被 prevForChecking 挑中清理 = 永久丢一个池项（见 .autocode/bugs/bug-archived-on-20261004.md 7.2）。
            // 正在被 `n.check()` 处理的那个节点由 ValueNode.check 自己保证还原。
            if (let Some(n: ValueNode<T>) <- pending) {
                n.setIdle()
            }
            checkers.fetchSub(1)
        }
        rm
    }

    /**
     * 仅同包可见、**测试用**：把队首节点人为置于「滞留的 CHECKING」状态
     * （模拟 check 线程抛异常/被阻塞留下的现场），用于验证 `reconcileIfWedge()` 能把滞留项救回
     * （见 .autocode/bugs/bug-archived-on-20261004.md 7.2 与 SyncDeque_test.cj）。
     */
    func strandHeadForTest(): Bool {
        synchronized(head.globalLock){
            if (let Some(n: ValueNode<T>) <- head.nextForCount()) {
                n.setChecking()
                true
            } else {
                false
            }
        }
    }
    public prop size: Int64 {
        get(){
            s.load()
        }
    }
}
protected struct WeakSyncDeque<T> <: Deque<T> {
    private let q = SyncDeque<WeakRef<Object>>()
    private func ref(value: T): WeakRef<Object>{
        match(value){
            case x: Object => WeakRef<Object>(x, DEFERRED)
            case x => WeakRef<Object>(Box<T>(x), DEFERRED)
        }
    }
    public func insertHead(value: T): Unit {
        q.insertHead(ref(value))
    }
    public func insertTail(value: T): Unit {
        q.insertTail(ref(value))
    }
    private func refChecker(checker: (T) -> Bool){
        {ref: WeakRef<Object> => 
            match(ref.value){
                case Some(x: T) => x
                case Some(x: Box<T>) => x.value
                case _ => return false
            } |> checker
        }
    }
    private func refDestroier(destroier: (T) -> Unit){
        {ref: WeakRef<Object> => 
            match(ref.value){
                case Some(x: T) => x
                case Some(x: Box<T>) => x.value
                case _ => return 
            } |> destroier
        }
    }
    public func prepend(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Unit {
        q.prepend(ref(value), refChecker(checker), refDestroier(destroier))
    }
    public func append(value: T, checker: (T) -> Bool, destroier: (T) -> Unit): Unit {
        q.append(ref(value), refChecker(checker), refDestroier(destroier))
    }
    public func prependNoCheck(value: T, destroier: (T) -> Unit): Unit {
        q.prependNoCheck(ref(value), refDestroier(destroier))
    }
    public func appendNoCheck(value: T, destroier: (T) -> Unit): Unit {
        q.appendNoCheck(ref(value), refDestroier(destroier))
    }
    public func remove(checker: (T) -> Bool, destroier: (T) -> Unit): ?T {
        if (let Some(ref) <- q.remove(refChecker(checker), refDestroier(destroier))) {
            // 引用类型的池项包的就是对象本身（WeakRef<Object>），只有值类型才被 Box 包一层；
            // 原来这里只匹配 WeakRef<Box<T>> ⇒ 引用类型会「节点已摘掉、却返回 None」：池项凭空丢失
            // （与 .autocode/bugs/bug-archived-on-20261004.md 7.2 的 `ValueNode.nextForGet` 同一类问题，弱引用池这条路径当前无人使用）。
            match (ref.value) {
                case Some(x: T) => return x
                case Some(x: Box<T>) => return x.value
                case _ => return None
            }
        }
        None
    }
    public func removeNoCheck(): ?T {
        if (let Some(ref) <- q.removeNoCheck()) {
            match (ref.value) {
                case Some(x: T) => return x
                case Some(x: Box<T>) => return x.value
                case _ => return None
            }
        }
        None
    }
    public func check(running: () -> Bool, checker: (T) -> Bool, taskPusher: () -> Unit): Int64 {
        q.check(running, refChecker(checker), taskPusher)
    }
    public func audit(): Int64 {
        q.audit()
    }
    public prop size: Int64 {
        get(){
            q.size
        }
    }
}