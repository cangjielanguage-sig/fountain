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
package fountain::f_pool

import std.collection.ArrayList
import std.collection.concurrent.ArrayBlockingQueue
import std.sync.{AtomicBool, AtomicInt64, Mutex, Condition}
import std.ref.{CleanupPolicy, WeakRef}
import fountain::f_base.ExitCallbacks
import fountain::f_pool.diagnostics.PoolDiagnostics
import fountain::f_pool.exception.{ClearFailedException, PoolException}

/**
 * 「创建任务」队列的容量上限：它只是给创建线程传「给某键建一个池项」的纸条，槽位数**不必**等于池容量 ——
 * `ArrayBlockingQueue.init(capacity)` 会**立即**按容量分配数组与状态位（std 源码 `array_blocking_queue.cj:68-78`），
 * 拿池容量当容量时：`maxSize = Int64.Max`（`ArrayPool`/`ArrayListPool` 的默认值）直接 OOM、
 * 5e6 时白付 80MB 堆。队列满时 `tryAddTask` 返回 false、等待者下一轮再试，不影响正确性
 * （见 .autocode/bugs/bug-pool.md §2.3 `POOL-8`）。
 */
private const CREATE_TASK_QUEUE_CAP: Int64 = 1024

/** 池容量 → 任务队列容量：夹在 `[1, CREATE_TASK_QUEUE_CAP]`（`ArrayBlockingQueue` 的容量必须为正）。 */
private func createTaskQueueCapacity(total: Int64): Int64 {
    if (total < 1) {
        1
    } else if (total > CREATE_TASK_QUEUE_CAP) {
        CREATE_TASK_QUEUE_CAP
    } else {
        total
    }
}
public interface KeyedObjectManager<K, V> {
    func create(key: K): V
    func check(key: K, value: V): Bool
    func destroy(key: K, value: V): Unit
    func clear(key: K, value: V): Unit {}
}
public class KeyPoolBuilder<K, V> where K <: Hashable & Equatable<K> {
    private var mode: Mode = Mode.Fifo
    private var initKeys: () -> ?K = {=> None}
    private var minSize: Int64 = 0
    private var maxSize: Int64 = 10
    private var totalSize: Int64 = maxSize
    private var idleTimeout: Duration = Duration.hour
    private var checkOnCreation: Bool = false
    private var checkOnBorrowing: Bool = true
    private var checkOnReturning: Bool = true
    private var clearOnReturning: Bool = false
    private var checkInterval: Duration = Duration.minute
    /** 池耗尽时 `get(timeout: Duration.Max)` 的等待上限；`Duration.Max` = 真无限等待（每轮仍让出 CPU）。 */
    private var maxWaiting: Duration = Duration.second * 30
    private var creator: ?(K) -> V = None
    private var checker: ?(K, V) -> Bool = None
    private var destroier: ?(K, V) -> Unit = None
    private var clear: (K, V) -> Unit = {_, _ =>}

    init(){}
    public func setMode(mode: Mode): This {
        this.mode = mode
        this
    }
    public func setInitKeys(initKeys: () -> ?K): This {
        this.initKeys = initKeys
        this
    }
    public func setinitKeys(initKeys: Iterable<K>): This{
        setInitKeys(initKeys.iterator().next)
    }
    public func setInitKeys(keys: Iterable<K>, initSizePerKey!: Int64 = 1){
        let idx = Box<Int64>(0)
        let key = Box<?K>(None)
        let itr = keys.iterator()
        setInitKeys{
            while(true){
                if (let Some(k) <- key.value && idx.value < initSizePerKey) {
                    idx.value++
                    return k
                } else if (let Some(k) <- itr.next()) {
                    idx.value = 0
                    key.value = k
                } else {
                    return None
                }
            }
            None
        }
    }
    public func setMinSize(minSize: Int64): This {
        this.minSize = minSize
        this
    }
    public func setMaxSize(maxSize: Int64): This {
        this.maxSize = maxSize
        this
    }
    public func setTotalSize(totalSize: Int64): This {
        this.totalSize = totalSize
        this
    }
    public func setIdleTimeout(idleTimeout: Duration): This {
        this.idleTimeout = idleTimeout
        this
    }
    public func setCheckOnCreation(checkOnCreation: Bool): This {
        this.checkOnCreation = checkOnCreation
        this
    }
    public func setCheckOnBorrowing(checkOnBorrowing: Bool): This {
        this.checkOnBorrowing = checkOnBorrowing
        this
    }
    public func setCheckOnReturning(checkOnReturning: Bool): This {
        this.checkOnReturning = checkOnReturning
        this
    }
    public func setClearOnReturning(clearOnReturning: Bool): This {
        this.clearOnReturning = clearOnReturning
        this
    }
    /**
     * 巡检周期：`minSize` 补足、空闲回收（`idleTimeout`）、`audit()` 自愈都挂在它上面。
     * `<= Duration.Zero`（含 `Duration.Zero`）或 `Duration.Max` 表示**不启用巡检** —— 不起巡检线程，
     * 池也就不会做这些维护（见 `.autocode/bugs/bug-pool.md` §3 `POOL-L2`）。
     */
    public func setCheckInterval(checkInterval: Duration): This {
        this.checkInterval = checkInterval
        this
    }
    /**
     * 池耗尽时 `get(timeout: Duration.Max)` 的等待上限：超过就 WARN 并返回 None（由调用方决定重试/失败）。
     * 传 `Duration.Max` 表示真无限等待 —— 实现每轮仍让出 CPU，不会是忙等。
     */
    public func setMaxWaiting(maxWaiting: Duration): This {
        this.maxWaiting = maxWaiting
        this
    }
    public func setCreator(creator: (K) -> V): This {
        this.creator = creator
        this
    }
    public func setChecker(checker: (K, V) -> Bool): This {
        this.checker = checker
        this
    }
    public func setDestroier(destroier: (K, V) -> Unit): This {
        this.destroier = destroier
        this
    }
    public func setClear(clear: (K, V) -> Unit): This {
        this.clear = clear
        this
    }
    public func setManager(manager: KeyedObjectManager<K, V>): This {
        setCreator(manager.create)
        setChecker(manager.check)
        setDestroier(manager.destroy)
        setClear(manager.clear)
        this
    }
    public func build(): KeyPool<K, V> {
        func toThrow(){
            throw PoolException('creator, checker and destroier must be set.')
        }
        KeyPool<K, V>(
            mode: mode,
            initKeys: initKeys,
            minSize: minSize,
            maxSize: maxSize,
            totalSize: totalSize,
            idleTimeout: idleTimeout,
            checkOnCreation: checkOnCreation,
            checkOnBorrowing: checkOnBorrowing,
            checkOnReturning: checkOnReturning,
            clearOnReturning: clearOnReturning,
            checkInterval: checkInterval,
            maxWaiting: maxWaiting,
            creator: creator ?? toThrow(),
            checker: checker ?? toThrow(),
            destroier: destroier ?? toThrow(),
            clear: clear)
    }
}
public class KeyPool<K, V> <: Resource where K <: Hashable & Equatable<K> {
    private let pool: IKeyPool<K, Ref<V>>
    /** 「给某键建一个池项」的任务队列（元素就是键，历史实现里元素是每等待者一个的 `PoolTask`）。 */
    private let tasks: ArrayBlockingQueue<K>
    private let running = AtomicBool(true)
    /**
     * 内部维护线程的句柄：`close()` 用 `cancel()` 向它们发取消请求（协作式，不强制停线程）。
     * Each loop checks cancellation and running. Queue waits are notified by enqueue/close;
     * cancellation is only a request, while awaitTermination observes actual task completion.
     */
    private var creationThread: ?Future<Unit> = None
    private var checkingThread: ?Future<Unit> = None
    // Serialize the admission decision with close; no creation/check/destruction callback is held here.
    private let admission = Mutex()
    private let creationMutex = Mutex()
    private let creationReady = synchronized(creationMutex){ creationMutex.condition() }
    /**
     * 「等待池项」的通道：池耗尽时 `get` park 在这里，由**创建完成 / 归还 / 关停**三处唤醒 ——
     * 不再有 1ms 轮询（见 .autocode/bugs/bug-pool.md §1.2 `POOL-2`、§2.1 `POOL-6`）。
     * `available` 是「池状态可能变好」的纪元号：`wakeWaiters()` 先加它再通知，
     * 等待者登记后若发现纪元变了就不 park（关掉 notify 早于 park 的丢唤醒窗口）；
     * `waiters` 只用于省掉无人等待时的空通知。
     */
    private let waitMutex = Mutex()
    private let waitCond = synchronized(waitMutex){ waitMutex.condition() }
    private let available = AtomicInt64(0)
    private let waiters = AtomicInt64(0)
    /**
     * 巡检线程「睡到下一轮」的条件变量：原来它是 `sleep(checkInterval)` —— 关池后**叫不醒**：
     * 默认 `Duration.minute` 要 park 满 1 分钟、`Duration.Max` 时**永不退出**（先例见 §3 POOL-L2）。
     * 现在 `close()` 会 `notifyAll` 它，关池后立刻醒来退出（与 `POOL-2` 把「等池项」从轮询改通知同一个思路）。
     */
    private let checkMutex = Mutex()
    private let checkCond = synchronized(checkMutex){ checkMutex.condition() }
    /**
     * 构造完成标志：后台维护线程在构造函数返回前**不许碰 `this`**。
     * 归档报告 7.12（`.autocode/bugs/bug-archived-on-20261004.md`）那次 SIGSEGV 的栈顶是 `UnitKeyPool.size`（运行时泛型 MTable 空指针），
     * 一种可能是后台线程在对象尚未构造完（类型信息未就绪）时就开始使用它 ⇒ 这里加一道栅栏兜住这类风险。
     */
    private let constructed = AtomicBool(false)
    private let barrierMutex = Mutex()
    private let barrier = synchronized(barrierMutex){ barrierMutex.condition() }
    /**
     * `get`/`giveBack` 的校验转接器**方法值缓存**（见 .autocode/bugs/bug-pool.md §3 `POOL-L5`）。
     * `checkOnBorrow`/`checkOnReturn` 是实例成员函数；直接写成 `pool.get(key, checkOnBorrow, …)`
     * 会**每次调用**现取一次方法值（闭包形态微基准 `closureshape`：现场取 39 ns + 45 B vs 复用 15 ns + 0 B），
     * 这里构造期取一次、之后复用。
     *
     * 先给哑值、再在构造体里赋值：仓颉不允许在「还有成员未初始化」时访问 `this`（含取方法值）。
     */
    private var checkOnBorrowFn: (K, Ref<V>) -> Bool = {_, _ => false}
    private var checkOnReturnFn: (K, Ref<V>) -> Bool = {_, _ => false}
    /** `keyedDestroy` 方法值缓存，避免每次 get/giveBack 现建方法值。 */
    private var destroyRefFn: (K, Ref<V>) -> Unit = {_, _ =>}
    /** 单键池的 `BasePool` 直通引用（多键池为 `None`）。 */
    private var directPool: ?BasePool<Ref<V>> = None
    /** 单键池的固定销毁闭包缓存（避免每次 giveBack 新建 Ref 销毁闭包）。 */
    private var unitDestroyFn: ?(V) -> Unit = None
    private var unitDestroyRefFn: ?(Ref<V>) -> Unit = None

    public KeyPool(
        mode!: Mode = Mode.Fifo,
        initKeys!: () -> ?K,
        private let minSize!: Int64 = 0,
        private let maxSize!: Int64 = 10,
        private let totalSize!: Int64 = maxSize,
        private let idleTimeout!: Duration = Duration.hour,
        private let checkOnCreation!: Bool = false,
        private let checkOnBorrowing!: Bool = true,
        private let checkOnReturning!: Bool = true,
        private let clearOnReturning!: Bool = false,
        /**
         * 巡检周期：`minSize` 补足、空闲回收（`idleTimeout`）、`audit()` 自愈都挂在它上面。
         * `<= Duration.Zero`（含 `Duration.Zero`）或 `Duration.Max` = **不启用巡检**（不起巡检线程，
         * 池也就不做这些维护）—— `Duration.Max` 与「永不巡检」等价，但不再白养一个线程（见 §3 POOL-L2）。
         */
        private let checkInterval!: Duration = Duration.minute,
        /**
         * 池耗尽且 `get(timeout: Duration.Max)` 时的等待上限：超过它记 WARN 并返回 None；
         * 传 `Duration.Max` 表示真无限等待（实现仍每轮让出 CPU）。
         */
        private let maxWaiting!: Duration = Duration.second * 30,
        private let creator!: (K) -> V,
        private let checker!: (K, V) -> Bool,
        private let destroier!: (K, V) -> Unit,
        private let clear!: (K, V) -> Unit = {_, _ =>}
    ){
        this.pool = match(None<K>){
            case _: ?Unit => UnitKeyPool<K, Ref<V>>(mode, maxSize)
            case _ => BaseKeyPool<K, Ref<V>>(mode, maxSize, running)
        }
        // 任务队列容量与池容量解耦（夹在 [1, 1024]）：见 createTaskQueueCapacity 的说明（§2.3 POOL-8）
        tasks = ArrayBlockingQueue<K>(createTaskQueueCapacity(totalSize))
        // 所有成员已有值 ⇒ 这里才允许取方法值（`POOL-L5` 的方法值缓存）
        checkOnBorrowFn = checkOnBorrow
        checkOnReturnFn = checkOnReturn
        destroyRefFn = keyedDestroy
        if (let Some(u) <- (this.pool as UnitKeyPool<K, Ref<V>>)) {
            directPool = Some(u.basePool())
            let uk = (() as K).getOrThrow()
            unitDestroyFn = Some({obj => this.doDestroy(uk, obj, destroier)})
            unitDestroyRefFn = Some({r => this.keyedDestroy(uk, r)})
        }
        PoolDiagnostics.onPoolCreated()
        // 把池内的常规告警接到 f_log（幂等：应用若已用 redirectWarningsTo 接管，这里不会覆盖）
        PoolDiagnostics.installDefaultHooks(
            {message => logger.warn(message)},
            {message => logger.error(message)})
        // 进程退出时若发生过异常，落一条统计（健康时静默）——SIGSEGV 现场拿不到，这是可用的替代（见 .autocode/bugs/bug-archived-on-20261004.md 7.12）
        PoolDiagnostics.installShutdownReport()
        if (PoolDiagnostics.CRASH_DUMP_ON_FATAL) {
            // 首次建池装一次致命信号取证（幂等）：下次真出 SIGSEGV，至少能拿到池的运行统计（见 .autocode/bugs/bug-archived-on-20261004.md 7.12）
            PoolDiagnostics.installCrashHandler()
        }
        startCheckingSchedule()
        startCreationSchedule()
        while(let Some(k) <- initKeys()){
            tryAddTask(k)
        }
        // 退出回调**只持有弱引用**（`EAGER`）：池被 `close()`（两个维护线程退出）且调用方不再引用它之后，
        // 就不会再被 `atExit` 的注册表钉在内存里 —— 否则每建一个池就多一条永不注销的回调，
        // 已关闭的池对象一直活到进程退出（见 .autocode/bugs/bug-pool.md §2.8 `POOL-13`）。
        // 未 `close()` 的池仍被它自己的维护线程强引用 ⇒ 退出时这里照样能拿到它并 `close()`，语义不变；
        // 而 `close()` 是幂等的（§2.6 `POOL-11`），所以「应用已关过、这里又关一次」也没有副作用。
        let weakSelf = WeakRef<KeyPool<K, V>>(this, CleanupPolicy.EAGER)
        ExitCallbacks.atExit(254){=>
            if (let Some(p) <- weakSelf.value) {
                p.close()
            }
        }
        // 必须是构造函数的最后一步：放行两个后台线程（见 constructed 的说明）
        synchronized(barrierMutex){
            constructed.store(true)
            barrier.notifyAll()
        }
    }
    /** 后台线程等"构造完成"再动 `this`；构造一完成即被唤醒，无固定延迟（见 `constructed` 的说明）。 */
    private func waitConstructed(): Unit {
        if (constructed.load()) {
            return
        }
        synchronized(barrierMutex){
            if (!constructed.load()) {
                barrier.wait()
            }
        }
    }
    public init(
        mode!: Mode = Mode.Fifo,
        initKeys!: () -> ?K,
        minSize!: Int64 = 0,
        maxSize!: Int64 = 10,
        totalSize!: Int64 = maxSize,
        idleTimeout!: Duration = Duration.hour,
        checkOnCreation!: Bool = false,
        checkOnBorrowing!: Bool = true,
        checkOnReturning!: Bool = true,
        clearOnReturning!: Bool = false,
        /** 巡检周期：`<= Duration.Zero` 或 `Duration.Max` = 不启用巡检（不起巡检线程，见 §3 POOL-L2）。 */
        checkInterval!: Duration = Duration.minute,
        maxWaiting!: Duration = Duration.second * 30,
        manager!: KeyedObjectManager<K, V>
    ){
        this(
            mode: mode,
            initKeys: initKeys,
            minSize: minSize,
            maxSize: maxSize,
            totalSize: totalSize,
            idleTimeout: idleTimeout,
            checkOnCreation: checkOnCreation,
            checkOnBorrowing: checkOnBorrowing,
            checkOnReturning: checkOnReturning,
            clearOnReturning: clearOnReturning,
            checkInterval: checkInterval,
            maxWaiting: maxWaiting,
            creator: manager.create,
            checker: manager.check,
            destroier: manager.destroy,
            clear: manager.clear
        )
    }
    public static func builder(): KeyPoolBuilder<K, V> {
        KeyPoolBuilder<K, V>()
    }
    private func doCheck(k: K, v: V, checker: (K, V) -> Bool): Bool {
        try{
            checker(k, v)
        }catch(e: Exception){
            logger.warn('error on checking', e)
            false
        }
    }
    private func startCheckingSchedule() {
        // `Duration.Zero`（含负数）= 不巡检；`Duration.Max` 同样是「不启用巡检」——
        // 它今天的实际效果就是「永不巡检」（`sleep(Duration.Max)` 实测不抛异常、也永不醒来），
        // 代价却是一个永久 park 且关池叫不醒的线程（`BytesListOutputStream.builder` 的默认值就是它）。
        // 明确成同义词之后这类池不再占线程（见 .autocode/bugs/bug-pool.md §3 POOL-L2）。
        if(checkInterval <= Duration.Zero || checkInterval == Duration.Max){
            return
        }
        checkingThread = spawn {
            waitConstructed()
            // 看护循环：巡检线程**不允许**静默退出 —— 一旦退出，空闲回收、minSize 补足、审计自愈
            // 都会永久停摆（见 .autocode/bugs/bug-archived-on-20261004.md 7.12）。异常或意外退出都记 WARN 并重开。
            // 每轮判「取消请求 + running」：`close()` 之后静默退出，而不是被当成异常重开（见 §2.2 POOL-7）。
            while(!Thread.currentThread.hasPendingCancellation && running.load()){
                try{
                    checkingLoop()
                }catch(e: Exception){
                    if (Thread.currentThread.hasPendingCancellation || !running.load()) {
                        break
                    }
                    logger.warn('error on pool checking schedule', e)
                }
                if(!Thread.currentThread.hasPendingCancellation && running.load()){
                    PoolDiagnostics.onScheduleRestart()
                    logger.warn('pool checking schedule exited unexpectedly, restarting it')
                    sleep(Duration.second)
                }
            }
        }
    }
    /**
     * 睡到下一轮巡检：**可被 `close()` 叫醒**（`POOL-L2`）。返回 `false` = 该退出了。
     *
     * 按 `MonoTime` 算剩余时间（同 `POOL-L6` 的写法，`checkInterval - 已经过去的时间` 不会溢出），
     * 所以即使被虚假唤醒也不会把巡检周期拖长；`checkInterval == Duration.Max` 的池根本不会起这条线程
     * （`startCheckingSchedule` 已经挡掉），这里不必单独处理。
     */
    private func waitNextRound(): Bool {
        let start = MonoTime.now()
        var remain = checkInterval
        while (remain > Duration.Zero) {
            synchronized(checkMutex){
                if (Thread.currentThread.hasPendingCancellation || !running.load()) {
                    return false
                }
                checkCond.wait(timeout: remain)
            }
            if (Thread.currentThread.hasPendingCancellation || !running.load()) {
                return false
            }
            remain = checkInterval - (MonoTime.now() - start)
        }
        true
    }
    /** 巡检的一轮循环（拆出来便于看护重开）。 */
    private func checkingLoop(): Unit {
        while(!Thread.currentThread.hasPendingCancellation && running.load()){
            if (!waitNextRound()) {
                return
            }
            pool.check({=> running.load()}, {k, r => 
                var valid = running.load() && !r.isIdleTimeout() && if(let Some(v) <- r.get()){
                    doCheck(k, v, checker)
                }else{
                    false
                }
                valid = valid && running.load()
                if(!valid){
                    // take()：显式销毁过的池项其 Ref 已空，终结器不会再销毁第二次（见 .autocode/bugs/bug-pool.md §1.1）
                    if(let Some(v) <- r.take()){
                        doDestroy(k, v, destroier)
                    }
                }
                valid
            }){k => tryAddTask(k)}
            if (!running.load()) { return }
            for ((k, s) in pool.entries() where s < minSize) {
                sleep(Duration.Zero)
                tryAddTask(k)
            }
            // 巡检顺带审计自愈（见 .autocode/bugs/bug-archived-on-20261004.md 7.2 / 7.12）：滞留项与计数脱钩在空闲期就修掉，
            // 不必等某个 get 取不到项才暴露。
            // 这里统一打一条 WARN（含 size 校正前后的值），底层各层只负责"修 + 返回动作数"，不重复打日志。
            let sizeBefore = pool.size
            let healed = pool.audit()
            PoolDiagnostics.onAuditRound()
            if(healed > 0){
                logger.warn('pool audit healed ${healed} anomaly(ies): size ${sizeBefore} -> ${pool.size}, ${PoolDiagnostics.snapshot()}')
            }
            // 异常计数一旦有变化就落一条统计（健康时静默）：崩溃前"最后已知状态"靠这条留在日志里（见 .autocode/bugs/bug-archived-on-20261004.md 7.12）
            PoolDiagnostics.reportIfChanged('pool audit')
            // 本轮可能销毁了失效项（腾出额度）⇒ 唤醒等待者去重试「建一个」（见 §1.2 POOL-2）
            wakeWaiters()
        }
    }
    /**
     * 唤醒所有等池项的 `get`：先推进 `available` 纪元（等待者据此避免「通知早于 park」的丢唤醒），
     * 再在有人等待时通知。创建完成、归还、关停、巡检腾额度四处都会调它。
     */
    private func wakeWaiters(): Unit {
        available.fetchAdd(1)
        if(waiters.load() <= 0){
            return
        }
        synchronized(waitMutex){
            waitCond.notifyAll()
        }
    }
    /** 把「给某键建一个池项」的任务入队；队列满/已关停返回 false（调用方下一轮再试）。 */
    private func tryAddTask(key: K): Bool {
        synchronized(creationMutex){
            if (!running.load()) { return false }
            if (!tasks.tryAdd(key)) { return false }
            creationReady.notifyAll()
            true
        }
    }
    private func takeCreationTask(): ?K {
        synchronized(creationMutex){
            while (running.load() && !Thread.currentThread.hasPendingCancellation) {
                if (let Some(key) <- tasks.tryRemove()) { return key }
                creationReady.wait()
            }
            None
        }
    }
    private func startCreationSchedule() {
        creationThread = spawn {
            waitConstructed()
            // 看护循环：创建线程一旦退出，池就再也补不回池项（`get` 只会等到 maxWaiting 超时），
            // 所以同样不许静默退出（见 .autocode/bugs/bug-archived-on-20261004.md 7.12）。
            // 每轮判「取消请求 + running」：`close()` 之后静默退出（见 §2.2 POOL-7）。
            while(!Thread.currentThread.hasPendingCancellation && running.load()){
                try{
                    creationLoop()
                }catch(e: Exception){
                    if (Thread.currentThread.hasPendingCancellation || !running.load()) {
                        break
                    }
                    logger.warn('error on pool creation schedule', e)
                }
                if(!Thread.currentThread.hasPendingCancellation && running.load()){
                    PoolDiagnostics.onScheduleRestart()
                    logger.warn('pool creation schedule exited unexpectedly, restarting it')
                    sleep(Duration.second)
                }
            }
        }
    }
    // A failed creation waits independently of borrowers' deadlines. Enqueue notifications
    // may wake this condition, but only close/cancellation may shorten the delay.
    private func waitCreationRetry(delay: Duration): Bool {
        let started = MonoTime.now()
        var remain = delay
        while (remain > Duration.Zero) {
            synchronized(creationMutex){
                if (!running.load() || Thread.currentThread.hasPendingCancellation) { return false }
                creationReady.wait(timeout: remain)
            }
            if (!running.load() || Thread.currentThread.hasPendingCancellation) { return false }
            remain = delay - (MonoTime.now() - started)
        }
        running.load() && !Thread.currentThread.hasPendingCancellation
    }
    /** 创建线程的一轮循环（拆出来便于看护重开）。 */
    private func creationLoop(): Unit {
        // The empty queue waits on enqueue/close notifications, not a periodic timeout.
        var retryDelay = Duration.millisecond * 100
        while(!Thread.currentThread.hasPendingCancellation && running.load()){
            if (let Some(k) <- takeCreationTask()) {
                while(!Thread.currentThread.hasPendingCancellation && running.load() && pool.size < totalSize && pool.keyedSize(k) < maxSize){
                    try {
                        let object = creator(k)
                        if (!running.load()) {
                            // 关停窗口（`close()` 与 `creator` 返回之间）：别把刚建出来的池项塞进已关停的池。
                            // `BaseKeyPool.add` 也会挡一道，但在这里销毁才是确定的（见 §2.6 POOL-11）。
                            doDestroy(k, object, destroier)
                            break
                        }
                        if (checkOnCreation && !doCheck(k, object, checker)){
                            doDestroy(k, object, destroier)
                        } else {
                            let resource = ref(k, object)
                            let accepted = synchronized(admission){
                                running.load() && pool.add(k, resource)
                            }
                            if (!accepted) {
                                keyedDestroy(k, resource)
                            } else {
                                retryDelay = Duration.millisecond * 100
                            }
                            break
                        }
                    }catch(e: Exception){
                        PoolDiagnostics.onCallbackError()
                        logger.warn('error on creating', e)
                    }
                    if (!waitCreationRetry(retryDelay)) { return }
                    let increased = retryDelay * 2
                    retryDelay = if (increased > Duration.second) { Duration.second } else { increased }
                }
                // 处理完一条任务就唤醒等待者：建成了他要立刻来取，没建成（额度满）他也要复查一次（见 §1.2 POOL-2）
                wakeWaiters()
            }
        }
    }
    private func effectiveIdleTimeout(): Duration {
        if (checkInterval <= Duration.Zero || checkInterval == Duration.Max) {
            Duration.Zero
        } else {
            idleTimeout
        }
    }
    private func ref(key: K, object: V): Ref<V> {
        if (let Some(destroyFn) <- unitDestroyFn) {
            Ref<V>(object, effectiveIdleTimeout(), destroyFn)
        } else {
            Ref<V>(object, effectiveIdleTimeout()){object => destroier(key, object)}
        }
    }
    public func isClosed(): Bool {
        !running.load()
    }
    /**
     * 键表里当前的键数（诊断 / 测试用）：`POOL-11` 的观测点 —— 键的基数该由应用用 `remove(key)`
     * 控制，`close()` 之后必须回到 0。
     */
    func keyCount(): Int64 {
        pool.keyCount()
    }
    /**
     * 关闭并**销毁全部键的池**，然后清空键表（`POOL-11`）。**幂等**：重复调用直接返回。
     *
     * 顺序：先置 `running=false`（此后 `BaseKeyPool` 不再按需建池、`BasePool` 不再收项），
     * 再取消两个内部维护线程、唤醒等待者、清掉待建任务，最后逐个键「关闭 + 销毁 + 摘键」。
     * 关停之后 `get` 返回 `None`、`giveBack` 直接销毁、键表保持空 —— 不会再有键从 close 之后长回来。
     */
    public func close(): Unit {
        let closing = synchronized(admission){ running.compareAndSwap(true, false) }
        if (!closing) {
            return               // 已经关过了（键表已清空、池项已销毁）
        }
        // Cancellation is cooperative; wake both internal waits and join only through awaitTermination.
        if (let Some(t) <- creationThread) {
            t.cancel()
        }
        if (let Some(t) <- checkingThread) {
            t.cancel()
        }
        // 等待者必须立刻看到 running=false 并返回 None，不能让他们 park 到预算耗尽（见 §2.1 POOL-6）
        wakeWaiters()
        // 巡检线程可能正睡在 `checkInterval` 上（默认 1 分钟）：敲一下让它立刻醒来退出
        // —— 不再 park 满一个巡检周期（见 §3 POOL-L2）
        synchronized(checkMutex){
            checkCond.notifyAll()
        }
        synchronized(creationMutex){
            while(let Some(_) <- tasks.tryRemove()){}
            creationReady.notifyAll()
        }
        // 销毁所有键的池并清空键表（见 §2.6 POOL-11）：`BaseKeyPool.close` 内部逐个键
        // 「先关闭 + 销毁池项 + 摘键」，最后把全局计数清零。
        pool.close{k, r => 
            // take()：显式销毁过的池项其 Ref 已空，终结器不会再销毁第二次（见 .autocode/bugs/bug-pool.md §1.1）
            if(let Some(v) <- r.take()){
                doDestroy(k, v, destroier)
            }
        }
        PoolDiagnostics.onPoolClosed()
    }
    public func awaitTermination(timeout!: Duration): Bool {
        if (timeout <= Duration.Zero || timeout == Duration.Max) {
            throw PoolException('termination timeout must be finite and positive.')
        }
        if (running.load()) {
            throw PoolException('pool must be closed before awaiting termination.')
        }
        let start = MonoTime.now()
        let creationFinished = awaitTask(creationThread, start, timeout)
        let checkingFinished = awaitTask(checkingThread, start, timeout)
        creationFinished && checkingFinished
    }
    private func awaitTask(task: ?Future<Unit>, start: MonoTime, timeout: Duration): Bool {
        if (let Some(future) <- task) {
            if (future.tryGet().isSome()) { return true }
            let elapsed = MonoTime.now() - start
            if (elapsed >= timeout) { return false }
            try {
                future.get(timeout - elapsed)
                true
            } catch (e: TimeoutException) {
                // A task may itself throw TimeoutException; tryGet preserves that failure.
                future.tryGet().isSome()
            }
        } else { true }
    }
    /**
     * 摘掉 `key` 对应的池：**先关闭并销毁**它的池项（池内空闲项逐个交给 `destroier`），再把键从键表里删掉。
     *
     * 用途：键的基数由应用控制时（用户 / 会话 / 文件 …）主动回收 —— 不回收的话，键表、空池条目
     * 与巡检每轮 O(#keys) 的遍历都是**永久**成本（见 .autocode/bugs/bug-pool.md §2.6 `POOL-11`）。
     *
     * 注意：调用前请确认这个键的池项都已归还 —— 摘掉之后 `giveBack(key, …)` 会因为「这个键没有池」
     * 抛 `UnknownKeyException`（见 §2.5 `POOL-10`），仍在借用方手里的对象需要应用层自己销毁。
     * 键不存在、或池已关停（`close()` 清空键表之后）时都是**空操作**。
     */
    public func remove(key: K): Unit {
        try {
            pool.remove(key, {_, r =>
                if(let Some(v) <- r.take()){
                    doDestroy(key, v, destroier)
                }
            })
        } finally {
            wakeWaiters()
        }
    }
    private func doDestroy(k: K, v: V, destroier: (K, V) -> Unit){
        try{
            destroier(k, v)
        }catch(e: Exception){
            logger.warn('error on destroying', e)
        }
    }
    private func keyedDestroy(key: K, ref: Ref<V>): Unit {
        // take()：借出/归还校验不过而销毁时也把 Ref 取空，避免终结器二次销毁（见 .autocode/bugs/bug-pool.md §1.1）
        if(let Some(v) <- ref.take()){
            doDestroy(key, v, destroier)
        }
    }
    private func keyedCheck(toCheck: Bool, key: K, ref: Ref<V>){
        if(toCheck){
            if(let Some(v) <- ref.get()){
                doCheck(key, v, checker)
            }else{
                false
            }
        }else{
            true
        }
    }
    /**
     * park 等「池项可借 / 池已关停」的通知（**不轮询**，见 .autocode/bugs/bug-pool.md §1.2 `POOL-2`）。
     *
     * 调用前调用方已把自己要的池项任务入队；创建完成、`giveBack`、`close`、巡检腾出额度四处都会 `wakeWaiters`。
     * 被唤醒不代表一定有事发生（可能归还的项被别人抢走）—— 调用方醒来后必须自己复查池与 `running`。
     *
     * The caller captures the generation before checking the pool. A notification between
     * that check and this wait changes the generation, so it cannot be lost.
     */
    private func waitItem(remain: Duration, seen: Int64): Unit {
        waiters.fetchAdd(1)
        try {
            if (!running.load() || available.load() != seen) {
                return
            }
            synchronized(waitMutex){
                // 同一把锁下再确认一次：纪元推进是无锁的，但通知必须拿这把锁
                // ⇒ 只要纪元没变，park 之后的那个通知一定能拿到锁把我们叫醒。
                if (!running.load() || available.load() != seen) {
                    return
                }
                if (remain == Duration.Max) {
                    waitCond.wait()                  // 真无限等待：只靠通知（close 也会通知）
                } else {
                    waitCond.wait(timeout: remain)
                }
            }
        } finally {
            waiters.fetchSub(1)
        }
    }
    /**
     * `get` 的借用校验转接器。原来是 `get` 里的**局部函数** `keyedCheck` —— 每次借用都现场建一个
     * 捕获闭包（借用/归还是热路径，见 .autocode/bugs/bug-pool.md §3 `POOL-L5`）；改成实例成员函数后
     * 每轮循环只取一次方法值。
     *
     * 开关 `checkOnBorrowing` 在**调用时**读取（不是建方法值时固化）⇒ 与原来的语义完全一致。
     */
    private func checkOnBorrow(key: K, ref: Ref<V>): Bool {
        this.keyedCheck(checkOnBorrowing, key, ref)
    }
    /** `giveBack` 的归还校验转接器（原来是 `giveBack` 里的局部函数 `keyedCheck`，同 `checkOnBorrow`）。 */
    private func checkOnReturn(key: K, ref: Ref<V>): Bool {
        this.keyedCheck(checkOnReturning, key, ref)
    }
    private func takeFromPool(key: K): ?Ref<V> {
        if (!checkOnBorrowing) {
            if (let Some(dp) <- directPool) {
                return dp.getNoCheck()
            }
        }
        pool.get(key, checkOnBorrowFn, destroyRefFn)
    }
    public func get(key: K, timeout!: Duration = Duration.Max): ?V {
        if(timeout <= Duration.Zero){
            // 借出从 Ref 里 take()：借出即把值取空，终结器就不会在借用方手里销毁这一项
            // （见 .autocode/bugs/bug-pool.md §1.1）。
            if(running.load() && let Some(r) <- takeFromPool(key) && let Some(v) <- r.take()){
                return v
            }
        }else{
            /**
             * 两条等待路径合成一条：
             * - `timeout == Duration.Max`（默认）：等待上限是池参数 `maxWaiting`（它传 `Duration.Max` = 真无限）；
             * - 有限 `timeout`：等待上限就是它。
             * 两条都在**通知上 park**：不再 1ms 轮询（`POOL-2`），也不会因为「分片超时」提前放弃（`POOL-5`）。
             */
            let waitStart = MonoTime.now()
            let limit = if (timeout == Duration.Max) { maxWaiting } else { timeout }
            let infinite = limit == Duration.Max
            while(running.load()) {
                let seen = available.load()
                if (let Some(r) <- takeFromPool(key) && let Some(v) <- r.take()) {
                    return v
                }
                // 还有额度就把「建一个」入队；建好由创建线程 wakeWaiters 唤醒（被别的键/线程唤醒也会重试）
                if (pool.size < totalSize && pool.keyedSize(key) < maxSize) {
                    tryAddTask(key)
                }
                let remain = if (infinite) { Duration.Max } else { limit - (MonoTime.now() - waitStart) }
                if (remain != Duration.Max && remain <= Duration.Zero) {
                    break
                }
                waitItem(remain, seen)
            }
            if (running.load() && !infinite && timeout == Duration.Max) {
                // 只有「Duration.Max + 有限 maxWaiting」档告警放弃（与原实现/README 口径一致）
                logger.warn(
                    'key pool exhausted but no idle element: size=${pool.size}/${totalSize}, keyedSize=${pool.keyedSize(key)}/${maxSize}, waited ${maxWaiting}, give up')
            }
        }
        None
    }
    public func getMany(key: K, count: Int64, timeout!: Duration = Duration.Zero): ArrayList<V> {
        let result = ArrayList<V>()
        if (count <= 0) {
            return result
        }
        if (let Some(dp) <- directPool) {
            if (!checkOnBorrowing && running.load()) {
                let refs = dp.getManyNoCheck(count)
                for (r in refs) {
                    if (let Some(v) <- r.take()) {
                        result.add(v)
                    }
                }
                if (result.size > 0 || timeout <= Duration.Zero) {
                    return result
                }
            }
        }
        if (let Some(v) <- get(key, timeout: timeout)) {
            result.add(v)
        } else {
            return result
        }
        while (result.size < count) {
            if (let Some(v) <- get(key, timeout: Duration.Zero)) {
                result.add(v)
            } else {
                break
            }
        }
        result
    }
    public func giveBackMany(key: K, objects: ArrayList<V>): Unit {
        if (objects.size == 0) {
            return
        }
        if (let Some(dp) <- directPool) {
            if (!checkOnReturning && !clearOnReturning && running.load()) {
                let refs = ArrayList<Ref<V>>()
                for (obj in objects) {
                    refs.add(ref(key, obj))
                }
                dp.giveBackManyNoCheck(refs, unitDestroyRefFn.getOrThrow())
                wakeWaiters()
                return
            }
        }
        for (obj in objects) {
            giveBack(key, obj)
        }
    }
    public func giveBack(key: K, object: V): Unit {
        if(!running.load()){
            return doDestroy(key, object, destroier)
        }
        if(clearOnReturning){
            try {
                clear(key, object)
            } catch (e: Exception) {
                // `clear` 抛异常 = 应用层回调的 BUG：**这次归还没有发生** —— 不销毁、不结清记账、不进池，
                // 池项状态与调用 giveBack 之前完全一样，对象所有权仍在调用方手里（可以修好之后重试 giveBack）。
                // 抛 `ClearFailedException`（`f_base.BaseException` 子类）并把被顶掉的回调异常挂到 suppressed 上
                // （见 .autocode/bugs/bug-pool.md §2.7 POOL-12）。
                PoolDiagnostics.onCallbackError()
                let failure = ClearFailedException(key)
                failure.addSuppressed(e)
                throw failure
            }
        }
        if (let Some(dp) <- directPool) {
            if (!checkOnReturning && !clearOnReturning) {
                dp.giveBackNoCheck(ref(key, object), unitDestroyRefFn.getOrThrow())
                wakeWaiters()
                return
            }
        }
        pool.giveBack(key, ref(key, object), checkOnReturnFn, destroyRefFn)
        // 与 close() / remove(key) 交错的情形现在由底层兜住：
        // - `BaseKeyPool.giveBack` 在关停（`!running`）或键已被摘掉时直接销毁；
        // - `BasePool` 的关闭标志让「晚于清空才入队」的那一项当场销毁（见 §2.6 POOL-11）。
        // 原来在这里「取回来再销毁」的兜底必须调 `pool.get(key, …)`，而它会在键表被清空后**又建一个池**，
        // 把 close() 的「清空键表」重新破坏掉，所以删掉。
        // 唤醒等池项的 get（见 §1.2 POOL-2）
        wakeWaiters()
    }
    prop size: Int64{
        get(){
            pool.size
        }
    }
    func checkSize(): Bool {
        var s = 0
        for((_, ps) in pool.entries()){
            s += ps
        }
        s == size
    }
}
