# 仓颉「全并发 GC」是否真的不会 STW：基于官方编译器与运行时源码的实证分析

## 摘要

先纠正一个前提：路径 `/mnt/d/docs/work/cangjie/projects/cangjie_compiler`（本机对应 `d:/docs/work/cangjie/projects/cangjie_compiler`）是仓颉官方编译器仓，它**并不实现垃圾回收算法**，只负责生成 GC 读写屏障 intrinsic、分配调用、safepoint 与栈图元数据；真正的 GC 实现位于同机 `d:/docs/work/cangjie/projects/cangjie_runtime`。官方运行时 README 明确宣称「全并发垃圾回收：消除全局暂停（Stop-The-World, STW）」，而源码表明正常 GC 主循环确实注释掉了整轮 `ScopedStopTheWorld`，采用指针标记（tagged pointer）+ 按 GC 阶段热切换的读写屏障 + statepoint 的并发标记与并发对象搬移。但严格意义上的「完全不会 STW」并不成立：每轮 GC 仍包含多次覆盖**全部 mutator 线程**（即所有已注册的仓颉托管执行线程，含通过 FFI 进入运行时的 foreign 线程）的全局 safepoint 阶段同步窗口，其中 `Preforward` 阶段通过 `ScopedLightSync` 用 futex 挂起所有 mutator 并要求各线程自行修正栈上引用；SATB 再标记超时（超过 10 轮且超过 100 ms）时还会触发真正的 `ScopedStopTheWorld`，堆转储、堆校验等诊断路径同样使用完整 STW。关于暂停范围：**不是「只暂停受影响的线程」，也没有按区域/按线程的选择性暂停；但也不等于字面意义上「暂停进程内每一个 OS 线程」**——GC 工作线程、纯 native 未接入运行时的线程不在挂起列表内。准确结论是：**消除了整轮 GC 冻结式的长 STW，把停顿压缩到全局阶段同步级别的极短窗口，但并非零停顿、零 STW。**

## 背景与核查范围

本次为远程更新后的重新核查，基于本机两份官方仓库的最新快照：`cangjie_compiler` HEAD `2691d380e26f7900fcbe8319a88818745e9e4732`（2026-12-22）及其同期 `third_party/llvmPatch.diff`；`cangjie_runtime` HEAD `fd1ae40f99db11098bba03b7dcaf42854dda765d`（2026-12-22）。与上一轮相比，运行时从 `3e78fa9`（2026-11-11）前进约 40 天，编译器从 `5455496`（2026-10-12）前进约 70 天。同机另有一份 `llvm-project` 快照（HEAD `7a7044bfcad48be8145f86953cb9a6fb1e29cad8`，2025-08-07），仅用于交叉印证 LLVM 侧 safepoint/barrier lowering 语义，同期权威依据以编译器仓内的 `llvmPatch.diff` 为准。下文所有源码路径均相对各自仓库根目录，行号以最新 HEAD 为准。

## 一、前提澄清：编译器仓只生成 GC 协作代码，不实现 GC

`cangjie_compiler/README_zh.md:7,17,35-37` 说明该仓包含编译器前端与 LLVM 开源修改部分，前端负责到 LLVM IR 的代码生成，LLVM 负责优化与机器码生成，运行时库通过 `-lcangjie-runtime`（`src/Driver/Toolchains/BackendOptions.inc:15`）外部链接；`README_zh.md:83,187` 明确列出 LLVM patch 与独立的 `cangjie_runtime` 仓。全仓不存在 `Heap`/`Collector`/`MarkSweep` 等收集器实现，`include/cangjie/Option/Options.inc:767-772` 中唯一的 `--gc-sections` 只是链接器死代码消除，**没有任何 cjc 层级的 GC 算法或并发模式开关**。

编译器对 GC 的贡献集中在三处。第一，读写屏障 intrinsic 家族：`src/CodeGen/CJNative/CJNativeIRBuilder.cpp:533-661` 生成 `llvm.cj.gcread_ref`、`llvm.cj.gcread_weakref`、`llvm.cj.gcread_struct`、`llvm.cj.gcwrite_ref`、`llvm.cj.gcwrite_struct`、`llvm.cj.gcwrite_static_ref` 等；`CreateStore`（`:935-967`）与 `CreateLoad`（`:992-1106`）按 `addrspace(1)` 托管堆指针插入写屏障和读屏障；泛型读写见 `CJNativeIntrinsicsCall.cpp:1254-1276`。第二，分配调用指向运行时：`llvm.cj.malloc_object` / `cj_malloc_array` 最终 lowering 到 `CJ_MCC_NewObject` / `CJ_MCC_NewArray`（`third_party/llvmPatch.diff:84588-84590,85303-85315`）。第三，safepoint 与栈根元数据由修改版 LLVM 生成：`third_party/llvmPatch.diff:55246-55312` 的 `--cangjie-pipeline` 依次运行 `PlaceSafepoints()`、`CJBarrierOpt()`、`CJRewriteStatepoint()`，`:52440-52471` 注册 `CangjieGC` 策略（`UseStatepoints = true`，托管指针为 `addrspace(1)`）；后端 `CJBarrierLowering` 把读写屏障 intrinsic 转为运行时调用（映射表见 `third_party/llvmPatch.diff:44460-44481`，同机 `llvm-project/llvm/lib/CodeGen/CJBarrierLowering.cpp:62-83`），其中读屏障先检查引用高 16 位 tag，非零则走 `CJ_MCC_ReadRefField` 慢路径，写屏障按 `GetGCPhase()` 决定走普通 store 还是 `CJ_MCC_WriteRefField` 慢路径。

这套设计本身就说明编译器配合的是一个**与 mutator 并发执行、会搬移对象并需要 safepoint 重定位指针**的收集器，而不是一个无需停顿的收集器。

## 二、实际 GC 算法：默认 WGC 的并发标记与并发整理

运行时 `runtime/src/Heap/Heap.cpp:39-66` 通过环境变量 `cjEnableGC` 决定 GC 模式：未设置或非法值默认 `GCMode::WGC`，`'0'` 禁用，`'1'` 为 WGC，`'2'` 为分代 `GCMode::GENERATIONAL`。`CollectorProxy.cpp:11-23,34-61` 在默认模式下始终派发 `wCollector`（`WCollector`，`CollectorType::SMOOTH_COLLECTOR`）；分代模式按 GC 原因在 `YoungCollector` 与 `MixedCollector` 间切换。

默认 WGC 的一轮收集由 `WCollector::DoGarbageCollection`（`WCollector.cpp:556-573`）与 `CopyCollector::RunGarbageCollection`（`CopyCollector.cpp:38-71`）驱动，阶段状态机定义在 `Collector.h:23-44`：`ENUM`（根枚举）→ `TRACE`（并发标记/SATB 再标记）→ `CLEAR_SATB_BUFFER` → `POST_TRACE`（弱引用/SATB 清理、转发表准备）→ `PREFORWARD`（栈根与特殊根转发准备）→ `FORWARD`（并发区域复制/压缩）→ `IDLE` → `RECLAIM_SATB_NODE`。`Heap.cpp:222-251` 为每个阶段安装不同的 Barrier 子类（`Idle/Enum/Trace/PostTrace/Preforward/ForwardBarrier`），实现按阶段切换的屏障语义。

并发搬移对象时的读一致性不是 Brooks forwarding pointer，而是「指针高 16 位 tagID + 读屏障 + 转发版本路由表 + 对象级锁」。枚举与标记阶段 `EnumBarrier::ReadReference` / `TraceBarrier::ReadReference`（`WCollector/EnumBarrier.cpp:19-42`、`TraceBarrier.cpp:19-41`）不改字段，遇旧指针用 `FindToVersion(fromVersion)` 路由到新版本；`PreforwardBarrier` / `ForwardBarrier` 的读屏障在读取时按需 CAS 转发引用字段（`WCollector/PreforwardBarrier.cpp:21-44`、`ForwardBarrier.cpp:21-42`）；`WCollector::ForwardObjectImpl`（`WCollector.cpp:625-653`）用 `TryLockObject` 加对象级锁，复制对象后以 release fence 解锁为 `FORWARDED`，其他线程自旋等待。分代模式另有无锁写屏障 `RSetUpdateBarrier::WriteReference` 在 mutator 本地记录老到young 引用（`GenerationalGC/RSetUpdateBarrier.cpp:13-24`）。

## 三、「不会 STW」的源码反证

### 3.0 暂停范围：不是「只暂停受影响的线程」，而是「全部 mutator 线程」

用户追问的关键点是暂停粒度。源码中的挂起对象是 **mutator（仓颉托管执行线程）**，而不是「正在分配或访问受影响区域的线程」，也不是进程内所有 OS 线程的机械集合：

挂起广播的遍历入口是 `MutatorManager::DemandSuspensionForSync()`（`MutatorManager.h:119-125`）与 `TransitionAllMutatorsToGCPhase()`（`MutatorManager.cpp:504-508`），二者都调用 `VisitAllMutators`（`MutatorManager.cpp:245-252`）。`VisitAllMutators` 通过 `ScheduleAllCJThreadVisitMutator(VisitMuatorHelper, &func)` 遍历调度器全局链表 `g_scheduleManager.allCJThreadList`，条件是 `cjthread->state != CJTHREAD_IDLE && mutator != nullptr`（`CJThread/src/runtime/schedule/src/schedule.cpp:1612-1639,1700-1703`），再额外访问 finalizer 线程的 mutator。也就是说，**凡是在运行时注册且非 IDLE 的仓颉线程（CJThread）都会收到挂起标志和 safepoint 激活信号**，包括：调度器工作线程上的所有用户态 CJThread；已 park 在 saferegion 中的 CJThread（本身就处于安全区，由 GC 线程代为完成阶段切换，`MutatorManager.cpp:477`）；以及通过 FFI 从外部 pthread 进入仓颉运行时、经 `MRT_NewForeignCJThread()` 绑定了 CJThread 与 mutator 的 foreign 线程（`CjScheduler.cpp:406-434`、`Mutator.h:493-511`）。`GetMutatorCount()` 就是从这个集合计数，`SetSuspensionMutatorCount(mutatorCount)` 按同一个数量等待（`MutatorManager.cpp:284-293`）。

为什么不能只暂停「受影响线程」：阶段切换会全局安装新的读写屏障（`Heap.cpp:222-251` 的 `InstallBarrier`），而编译器不会对栈槽中的对象引用应用读屏障，因此 ENUM 阶段每个 mutator 必须扫描自身栈根（`Mutator.cpp:617-655`），PREFORWARD 阶段每个 mutator 必须遍历转发自身栈上的引用与 derived pointer（`Mutator.cpp:681-739`）。任何持有仓颉堆引用的线程若不参与这个全局握手，就会读到过期指针或破坏并发搬移。源码中不存在按 region、按分配线程或部分线程的选择性暂停机制。

新提交还专门补上了外部线程加入时的竞态处理：`MRT_NewForeignCJThread()` 在绑定 mutator 后检查 `MutatorManager::Instance().SyncTriggered()`，若 GC 已广播挂起请求，则立即 `SetSuspensionFlag(SUSPENSION_FOR_SYNC)` 并 `EnterSaferegion(false)`（`CjScheduler.cpp:443-448`），防止新加入的 foreign 线程漏掉本轮 STW。

哪些线程**不在**挂起列表内：GC 工作线程本身（MainGC / PoolGC，它们正是执行挂起与标记/复制的一方，见 `ScopedEnterSaferegion(true)` 对 `FP_THREAD`/`GC_THREAD` 的排除，`Common/ScopedObjectAccess.h:18-28`）；未接入仓颉运行时、也不访问仓颉堆的纯 native OS 线程；以及 IDLE 状态的 CJThread。运行时服务线程在需要操作堆时通过 `ScopedEnterSaferegion` 主动进入安全区配合（`Common/ScopedObjectAccess.h:15-40`、`Mutator.inline.h:14-32`）。因此「暂停进程的全部线程」如果指的是进程内每一个 OS 线程，并不精确；如果指的是「所有能执行仓颉代码、持有仓颉堆引用的线程」，则基本准确。触发方式是**协作式 safepoint 轮询**而非信号强杀：编译器在调用/循环回边插入 `gc.safepoint_poll`，从 TLS `safepointState` 读激活位，命中后跳 `CJ_MCC_HandleSafepoint` 汇编桩进入 `HandleSafepoint`（`MutatorManager.cpp:43-51`）；正在执行 native C 代码或阻塞在锁上的线程不会立刻被中断，而是回到托管代码或进入安全区时才响应（这也是 `WaitUntilAllMutatorStopped` 需要忙等并带超时诊断的原因，`MutatorManager.cpp:419-462`）。新版本在 `exclusiveScope` 的 C 代码执行段移除了基于栈保护页的 safepoint 桩，改为 `exclusiveScopeCnt` pin 住 CJThread 并在切到 OS 栈时 `ProtectAddrSet(0)`、返回时恢复（`cjthread.cpp:1924-1962`），属于 safepoint 覆盖的实现重构，不改变全局握手的必要性。

### 3.1 完整的 STW 基础设施客观存在

`runtime/src/Mutator/MutatorManager.cpp:259-331` 实现了完整的 `StopTheWorld(bool syncGCPhase, GCPhase phase)` 与 `StartTheWorld()`：先 `syncMutex.lock()` 防并发 STW，再 `AcquireMutatorManagementWLock()`，随后 `SetSuspensionMutatorCount(mutatorCount)`、`DemandSuspensionForSync()` 给每个 mutator 设置 `SUSPENSION_FOR_SYNC` 与 `SetSafepointActive(true)`，然后 `WaitUntilAllMutatorStopped()`（`:419-462`）忙轮询每个 mutator 的 `InSaferegion()` 并 `sched_yield()`，直到全部进入安全区才置 `worldStopped = true`；`StartTheWorld()` 通过 `Futex(FUTEX_WAKE, INT_MAX)`（Linux）或条件变量 `WakeAllMutators()`（Windows/macOS）唤醒全部线程。mutator 侧 `Mutator::SuspendForSync()`（`Mutator.cpp:246-263`）在 `FUTEX_WAIT` 上阻塞，注释明写 `// wait until StartTheWorld`。`ScopedStopTheWorld`（`MutatorManager.h:273-293`）构造时停世界、析构时打印 `"%s stw time %zu us"` 并恢复世界。safepoint 轮询链从 `ThreadLocalData::safepointState`（`ThreadLocal.cpp:80-81` 的 `static_assert` 明确要求与 LLVM 约定同步）经汇编桩 `CJ_MCC_HandleSafepoint`（`arch/x86_64_linux/HandleSafepointStub.S:17-19,86-88`）到 `HandleSafepoint`（`MutatorManager.cpp:43-51`），并且 `Loader/BinaryFile/CjFile/CjFile.cpp:166-169` 强制校验字节码必须含 `withSafepoint == 1 && withBarrier == 1`。

### 3.2 每轮正常 GC 都有多次全 mutator 的全局 safepoint 同步窗口

`TracingCollector::TransitionToGCPhase`（`TracingCollector.h:302-305`）调用 `MutatorManager::TransitionAllMutatorsToGCPhase`（`MutatorManager.cpp:486-513`）：在管理写锁下安装新阶段 barrier，向所有 mutator 广播 `SUSPENSION_FOR_GC_PHASE` 与 `SetSafepointActive(true)`，然后 `EnsurePhaseTransition`（`:464-484`）忙等直至每个 mutator 完成 `TransitionGCPhase`（`Mutator.inline.h:44-80` 的 CAS 状态机）。一轮 WGC 在 `WCollector.cpp:406,413,421,424,502,565` 等处反复调用它，即 **ENUM、TRACE、CLEAR_SATB_BUFFER、POST_TRACE、FORWARD、IDLE、RECLAIM_SATB_NODE 等阶段切换均要求全 mutator 到达 safepoint**。其中 `GC_PHASE_ENUM` 时每个 mutator 必须亲自扫描自身栈、异常帧与本地分配缓冲区的根（`Mutator.cpp:617-655`），`GC_PHASE_PREFORWARD` 时每个 mutator 必须亲自遍历并转发/修正栈上所有引用与 derived pointer（`Mutator.cpp:681-739`）。这正是编译器不保证对栈槽应用读屏障、必须在全局同步点处理栈根的直接后果。虽然已 park 在安全区的线程可由 GC 线程代为完成阶段切换（`MutatorManager.cpp:477`），但正在跑托管代码的线程必须执行到下一个 safepoint 才能继续，停顿时长随线程数、栈深度和最慢线程的调度延迟增长。

### 3.3 `Preforward` 的 `ScopedLightSync` 实际是 futex 全量挂起

`WCollector::Preforward`（`WCollector.cpp:438-459`）与 `YoungCollector::Preforward`（`GenerationalGC/YoungCollector.cpp:50-56`）都使用 `ScopedLightSync scopedLightSync("Preforward", true, GCPhase::GC_PHASE_PREFORWARD)`（新 HEAD 中 `WCollector.cpp:443`）。名字叫 "light sync"，但 `StartLightSync`（`MutatorManager.cpp:333-384`）实际执行与 `StopTheWorld` 相同的前半段：`syncMutex.lock()` → `AcquireMutatorManagementWLock()` → `SetSuspensionMutatorCount` → `DemandSuspensionForSync()` → `WaitUntilAllMutatorStopped()` → `worldStopped = true`；`StopLightSync`（`:386-417`）才 `Futex(FUTEX_WAKE)` 唤醒并 `EnsurePhaseTransition`。`MutatorManager.h:246-250` 的注释解释了它与 STW 的唯一差别：STW 等到所有 mutator 完成阶段切换才恢复世界，light sync 在其停止后立即恢复世界、不等待阶段切换完成。换言之，它是**短暂但全量的全局挂起**，而不是无停顿。

### 3.4 条件触发的真 STW 与诊断路径 STW

`TracingCollector::MarkSatbBuffer`（新 HEAD `TracingCollector.cpp:486-540`）用饱和迭代收敛 SATB 缓冲区；若迭代超过 `maxIterationLoopNum = 10` 且耗时超过 `maxIterationTime = 100 ms`（`:491-492,520`），则执行 `ScopedStopTheWorld stw("MarkSatbBuffer timeout", true, GCPhase::GC_PHASE_CLEAR_SATB_BUFFER)`（`:522`）完成最终再标记。这是写在正常 GC 主路径中的显式 STW 兜底。此外，堆转储（`Inspector/CjHeapData.cpp:158,208`、`HeapSnapshotJsonSerializer.cpp:24`）、全线程栈转储（`CangjieRuntime.cpp:83`、`CompilerCalls.cpp:932`）、本地对象大小统计（`CompilerCalls.cpp:539`）、调试态 GC 前后 dump（`TracingCollector.h:210,222`）与 `ForEachObjSafe`（`RegionManager.cpp:710`）都直接使用 `ScopedStopTheWorld`。

新 HEAD 还新增了可选的堆校验器 `HeapVerifier`（`HeapVerifier.cpp`，由环境变量 `cjEnableHeapVerify` 开启，默认 `DISABLED`，`:38-58`）。它在 `PreGarbageCollection` / `PostGarbageCollection` 检查点调用 `VerifyAt`（`TracingCollector.cpp:691-695,733-735`），若当时未处于 STW 则主动执行 `ScopedStopTheWorld stw("heap verify")`（`HeapVerifier.cpp:244-253`），并明确注释「ScopedSTWLock alone does not stop mutators」。这是新代码再次确认 STW 机制仍是全局一致性基础的有力证据。

### 3.5 为什么官方仍能说「消除 STW」

关键在于 `CopyCollector::RunGarbageCollection`（`CopyCollector.cpp:38-44`）：GC 主循环持有 `ScopedSTWLock stwLock;`（仅锁 `syncMutex`，阻止其他线程发起 STW，不挂起 mutator），紧接着一行是**被注释掉的 `// ScopedStopTheWorld stw;`**，注释写着「prevent other threads stop-the-world during GC. this may be removed in the future」。这说明官方确实在架构上移除了「整轮 GC 全程冻结业务线程」的传统 STW 模型：标记、清理、对象复制与空间回收主要由 GC 线程池与 mutator 并发完成（`GcThreadPool.cpp`、`TracingImpl`、并发 `ForwardFromSpace`）；并借助 tagged-pointer 读屏障保证并发搬移正确性。因此「全并发收集器、无整轮 STW」在工程语义上成立，但「任何时刻都不会暂停所有业务线程」在源码层面不成立。

此外还有单线程阻塞而非全局停顿的退化路径：分配重试达到阈值时，当前分配线程要么进入 saferegion 等待正在进行的 GC 结束，要么同步触发 `GC_REASON_HEU` / `GC_REASON_OOM`（`RegionSpace.cpp:32-63`、`CollectorResources.cpp:139-169`、`GcRequest.cpp:56-66`）；OOM 回收时额外调用 `ReclaimGarbageMemory(true)` 把垃圾页归还 OS（`CopyCollector.cpp:56-58`）。这些不会冻结全部 mutator，但会使该分配线程明显卡顿。

远程更新后的代码变化进一步印证了这一模型且未改变结论：`MutatorManager.{h,cpp}` 与 `CopyCollector.cpp:43-44`、`TracingCollector.cpp:522` 的关键 STW 代码均未改动；新增 `MRT_ENABLE_GENERATIONAL_GC` 编译开关，未开启时 `cjEnableGC=2` 会回退到 WGC（`Heap.cpp:57-66`、`CollectorProxy.cpp:11-30`）；`WCollector::PostTrace` 把 `CollectLargeGarbage()` 从 `Preforward` 的 light-sync 窗口移到握手之后并发执行，注释明确写着「without extending the existing light-sync pause」（`WCollector.cpp:421-450`），说明优化方向是缩短全 mutator 暂停窗口，而非取消它；编译器侧 `Options.inc` 新增的选项是 `--compat-version`、`--enable-local-mode`、`--cj-pct`，与 GC 无关，`llvmPatch.diff` 主要是 `CangjieGC` 调用约定（`CSR_CangjieGC_NoIP`）与 statepoint/barrier 正确性修复，safepoint 插入模型未变。

### 3.6 对照表

| 维度 | 官方表述 | 源码实际 |
| --- | --- | --- |
| 整轮 GC 全程 STW | 消除 STW | `CopyCollector.cpp:44` 已注释 `// ScopedStopTheWorld stw;`；主循环靠 `ScopedSTWLock` 与并发阶段运行，成立 |
| 暂停范围 | 未提及 | 全部已注册且非 IDLE 的 mutator（含 FFI foreign 线程 + finalizer mutator），非「受影响线程」，也非字面意义的进程所有 OS 线程；GC 线程与未 attach 的 native 线程不在列表内 |
| 阶段切换的全局停顿 | 未提及 | 每轮 6~7 次 `TransitionAllMutatorsToGCPhase` + 1 次 `ScopedLightSync`（futex 全量挂起）；ENUM 栈根枚举、PREFORWARD 栈根转发由各 mutator 同步完成 |
| 显式 STW 兜底 | 未提及 | `TracingCollector.cpp:522` SATB 再标记 >10 轮且 >100 ms 时 `ScopedStopTheWorld`；`HeapVerifier.cpp:251` 堆校验；诊断/堆转储路径大量使用 |
| 并发搬移正确性 | 指针标记 | 指针高 16 位 tagID + 按阶段 barrier + `FindToVersion` 路由表 + 对象级锁，读屏障慢路径 CAS 自愈 |
| GC 模式选择 | 全并发 | 运行时 `cjEnableGC` 控制：`1`=WGC（默认），`2`=分代 Young/Mixed（受 `MRT_ENABLE_GENERATIONAL_GC` 约束），`0`=禁用；编译器无 GC 开关 |

## 四、公开宣称与源码的落差

官方 `cangjie_runtime/README_zh.md:34-35`（及 `README.md:34-37`）的表述为「自动内存管理使用了低时延的全并发内存整理算法……全并发垃圾回收：消除全局暂停（Stop-The-World, STW），优化执行时延」，官网首页称「终端场景首款全并发 GC，使应用线程更流畅，响应更快」。部分第三方解读文章进一步给出「平均暂停小于百微秒、典型数十微秒」等数据（如 CSDN 对白皮书的分析、博客园对 HarmonyOS 全并发 GC 的剖析），但这类数字没有对应的官方实测报告与本仓库基准可核对，应视为二手资料。微信公众号检索（`wechat-article-search`，时间范围 2024-01-01 至 2026-12-23，关键词「仓颉 GC STW」「仓颉 全并发GC」）在指定时间范围内无命中，故公开表述部分以官网、官方 README 与网页资料为准。

落差主要来自「STW」一词的口径差异：传统语境中 STW 指「回收期间长时间冻结所有应用线程」，仓颉确实消除了这种长暂停；但从实现上看，它仍依赖全局 safepoint 完成阶段切换、栈根枚举与栈根转发，并在极端情况下退化为完整 STW。把「无长 STW / 全并发」说成「绝对零停顿」是不准确的。

## 结论

回答原问题：**不是真的「完全不会 STW」，而且暂停的不是「受影响的线程」，而是全部 mutator 线程。** 更准确地说，你给出的 `cangjie_compiler` 路径本身并不实现 GC，它生成读写屏障与 safepoint 配合同机 `cangjie_runtime` 中的 WGC（默认）或分代 GC。该 GC 属于低停顿的全并发标记-整理/复制收集器，正常回收周期没有整轮冻结堆的传统 STW，这是官方 README「消除全局暂停（STW）」所表达的实质；但每次阶段切换都要让所有已注册 mutator（所有仓颉线程 + 通过 FFI 进入运行时的 foreign 线程 + finalizer 线程）在 safepoint 上握手，`Preforward` 更以 futex 全量挂起并让各线程同步修正栈根，SATB 再标记超时、堆校验、堆转储/线程转储还会触发真 `ScopedStopTheWorld`。暂停范围上，它既不是按区域/按线程的选择性暂停，也不是字面意义的「进程全部 OS 线程」（GC 工作线程和未接入运行时的纯 native 线程不在挂起集合内）。远程更新到 2026-12-22 的三个关键 STW 锚点均未改变，且新增的 `HeapVerifier` 与 `WCollector::PostTrace` 优化分别从「补充 STW 校验」与「缩短 light-sync 窗口」两个方向印证了同一结论。因此「显著减少乃至消除长 STW 停顿」成立，「任何情况下都不停顿」不成立。若需定量评估某业务场景的实际停顿，应使用 `MRT_REPORT` GC 日志中的 `stw time` / `light sync time` 字段（见 `MutatorManager.h:284,307`）和 `cj_get_gc_time_us` 运行时接口做实机测量；本次为纯源码判定，未做停顿计时。

## 局限

结论基于本机两份仓库 2026-12-22 的提交快照（`cangjie_runtime` `fd1ae40`、`cangjie_compiler` `2691d380`），未编译运行或压测；停顿时长只能从同步机制推断，不能给出精确微秒数。同机 `llvm-project` 快照早于编译器仓约 16 个月，LLVM 侧细节以 `cangjie_compiler/third_party/llvmPatch.diff` 为准。微信公众号检索在限定时间范围内未返回文章，公开资料仅覆盖官网、官方 README 与网页解读。

## References

1. [仓颉编程语言官网](https://cangjie-lang.cn)
2. [仓颉编程语言文档中心](https://cangjie-lang.cn/docs/)
3. [cangjie_runtime 官方仓库（含全并发 GC 架构说明）](https://gitcode.com/Cangjie/cangjie_runtime)
4. [cangjie_compiler 官方仓库](https://gitcode.com/openharmony-sig/third_party_cangjie_compiler)
5. [华为仓颉编程语言全量开发首个示例，力扣 App 鸿蒙原生版亮相（提及全并发 GC 减少 STW 停顿）](https://baijiahao.baidu.com/s?id=1802660367155792862&wfr=spider&for=pc)
6. [仓颉白皮书——仓颉语言的全并发 GC 与轻量化运行时（第三方解读，含暂停时间数字）](https://blog.csdn.net/jukuya/article/details/148131652)
7. [HarmonyOS Next 全并发 GC 深度剖析——告别 STW 时代（第三方技术分析）](https://www.cnblogs.com/samexxx/p/18859866)
