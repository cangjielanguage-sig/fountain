# 用仓颉重写 cjcj-cangjie-runtime（含 ZGC）的可行性与同性能评估

## 摘要

技术上有可行性，但正确的问题是「哪些部分用仓颉、哪些部分必须保留 C/汇编与编译器内建」。`cjcj-cangjie-runtime` 的 `runtime/src` 约 15.8 万行（C/C++/头文件约 13.76 万行 + 汇编约 2.02 万行），其中 ZGC 主体约 4.12 万行；用「无 GC 受限仓颉」（`CPointer`、`CFunc`/`foreign`、`@C`、`@NoHeapAlloc`、`@NoWriteBarrier`、手工分配、原始 syscall）重写 GC 与运行时的 C++ 主体是可行的，现有 `cjcj_runtime` 已用约 1.4 万行仓颉代码、`managed_edges=0` 门禁和混合链接证明了这条路径能跑通；预计完整重写需要约 **12–18 万行仓颉代码**（ZGC 部分约 5–7 万行），并保留约 2 万行汇编/入口/上下文切换/safepoint/信号桩等 Layer0 代码以及少量原子/寄存器原语。性能上「有条件可行」：GC 的分配快路径与读/写屏障快路径由编译器内联生成，不受运行时语言影响；GC 线程、屏障慢路径、页/对象分配器等 C++ 主体若满足无 GC 方言、无安全检查开销、原子/内存序可内联、@C 直接 ABI、无托管 safepoint/stackmap，则有望达到同量级性能；若沿用当前 `cjcj_runtime` 把 CAS、互斥、屏障等热点逐次桥接到 C++ 的做法，则达不到同性能。

## 一、被重写对象的真实规模与结构

`cjcj-cangjie-runtime`（源码 HEAD `e76fd7f18`）的 `runtime/src` 统计（排除 tests，含头文件与注释）约 **157,896 行**：C/C++/头文件 137,648 行，`.S` 汇编 20,248 行。主要子系统：`Heap` 43,584 行（其中 `Heap/z` ZGC 41,241 行）、`CJThread` 27,668 行、`arch` 18,890 行（多为启动/上下文切换/异常恢复/栈增长/safepoint/信号汇编桩）、`ObjectModel` 8,072 行、`Base` 6,401 行、`Mutator` 5,605 行、`Common` 4,317 行、`Loader` 3,942 行、`Inspector` 3,015 行、`UnwindStack` 3,002 行、`StackMap` 2,261 行、`Exception` 1,575 行、`Sync` 1,314 行、`Signal` 895 行，另有根目录文件约 1.3 万行。ZGC 是完整移植：`zHeap`、`zGeneration`（Young/Old、minor/major）、`zMark`、`zRelocate`、`zBarrier`、`zBarrierSet`、`zPageAllocator`、`zRememberedSet`、`zStoreBarrierBuffer`、`zStackWatermark`、`zReferenceProcessor`、`zDirector`、`zDriver`、`zStat`、`zVerify`、`zUncommitter` 等。

现有仓颉侧进展是 `cjcj_runtime`：`src` 下 14,057 行仓颉代码（`.cj` 共约 1.97 万行含测试），覆盖 `rt.demangle`、`rt.heap.allocator`、`rt.sched`、`rt.common`、`rt.exception`、`rt.stackmap`、`rt.objectmodel`、`rt.gc`/`rt.gc.forwarddata`、`rt.runtime`、`rt.abi`、`rt.base`、`rt.sync` 等模块，演示了用 `CPointer`（出现 2,367 次）、`unsafe`（902 次）、`@NoHeapAlloc`（150 次）、`@C`（121 次）、`CFunc`（16 次）、`foreign func`（11 处）实现无托管 GC 的运行时子系统；其 `rt0/` 的 Layer0 平台代码是从官方运行时逐字节 vendor 的，混合链接脚本 `build/link_hybrid.py` 把仓颉模块注入官方 `libcangjie-runtime.so`，`test/gate.sh` 用 `nm -u` 检查编译产物不得出现 `CJ_MCC_(New|Write|Throw)` 托管边（`managed_edges=0`），并用 `run_pagepool_probe.sh` 等检查 IR/重定位不允许 `MCC_New`、`RawArrayAllocate`、`std.core.String/Array`、`ArrayList`、`HashMap`、`closur`、`ThrowException` 等。这说明工具链侧已经存在可执行的「无 GC 仓颉」契约。

但当前 `cjcj_runtime` 只覆盖了少量模块，且仍依赖 30 个 `CJRT_*` C++ bridge（`AllocBuffer` 的 `std::atomic` CAS、`PagePoolMutex`、`ScopedEnterSaferegion`、`StackMapDecode`、`MemMapCommitMemory` 等）；`rt.gc` 只有屏障协议声明、标记工作栈与位图，没有 ZGC 语义。ZGC 与 `CJThread` 等大块仍完全是 C++。

## 二、哪些能用仓颉重写，哪些必须保留 C/汇编

**可用无 GC 仓颉重写（占 C++ 主体绝大多数）**：ZGC 的标记、重定位、并发工作线程任务队列、页与区域管理、转发/重映射、记忆集/存储屏障缓冲、弱引用处理、GC 统计与 pacing（`Heap/z` 大部分）；对象模型/字段布局、堆分配器、句柄/根表、栈图解码、异常表解码、加载器元数据解析、demangler、运行时配置/ABI 导出、日志、检查器等。这些主要是指针/整数/数组/状态机逻辑，`CPointer` 算术 + 手写容器 + `foreign` 调 `mmap/mremap/madvise/memfd/futex/clock_gettime` 等即可；Cangjie 的 `VArray<UInt8, $N>` 静态字节数组也能替代 C 字符串与常量表（`cjcj_runtime` 已这样做）。

**必须保留 C/汇编或编译器内建**：约 2 万行 `.S` 是不可绕过的——`Cjstart.S` 启动、`C2NStub`/`N2CStub` 托管/原生边界、`Cjthread_context` 协程上下文切换、`ExclusiveScope`、`StackGrowStub`、`HandleSafepointStub`、`RestoreContextForEH`、信号栈与信号处理 trampoline 等，需要精确寄存器/栈切换，仓颉没有内联汇编与任意寄存器/栈指针操作能力；此外 `CJThread` 调度若用 Cangjie 重写，仍需这些 asm 桩。`rt0/` 被官方定义为冻结的 Layer0 平台面（8 个架构/OS 变体：x86_64/aarch64/arm 的 Linux/macOS/Windows/iOS），`cjcj_runtime` 直接原样 vendor，建议继续保留。还有一类是原子、内存序、futex、栈指针/帧指针读取、trap/segfault 恢复、CPU 特性检测等低层原语：仓颉目前没有内联汇编与原子内联原语，现有 `cjcj_runtime` 仍把 `std::atomic` CAS 和互斥桥接给 C++（`CJRT_AllocBufferPreparedCompareExchangeRelease`、`CJRT_PagePoolMutex*`、`rt.sync` 的 `Futex`）；若要保持性能，需要给编译器补原子/内存屏障/寄存器读取内建，或把这些极小原语保留为内联友好的 C/asm 辅助函数。

**还有一个不可忽略的边界**：运行时的 ABI 头/结构布局（`Cangjie.h`、`RuntimeConfig.h`、`ObjectModel` 布局、栈图格式、`CJ_MCC_*` 符号）同时被编译器、标准库、GC 与调试器共享，必须保持二进制兼容；可以用仓颉 `@C` struct 表达布局，但修改/迁移时不能破坏 ABI。重写 GC 时尤其要保证 `gc "cangjie"` 调用约定、statepoint/stackmap 与 `CJ_MCC_*` 屏障协议完全一致。

## 三、Bootstrap 与「用 CPointer/CFunc 消除 GC」的可行性

**原理上可行且已有证据**。`cjcj_runtime` 的 `rt.demangle`、`rt.abi` 等在 `-O2 --int-overflow wrapping` 下通过了「无 `CJ_MCC_New/Write/Throw` 未定义符号」门禁；`rt.heap.allocator` 的 `NoHeap` 闭包检查确认其可达定义中没有 `MCC_New`、`RawArrayAllocate`、`std.core.String/Array`、`ArrayList`、`HashMap`、闭包或 `ThrowException`，并能独立链接执行通过。工具链已经有 `@NoHeapAlloc`（cjcj 在 `packages/parse`、`packages/sema/FFI/CFFICheck.cj`、`packages/chir` 的 `ArenaNoHeapAllocChecker` 与 `IRBuilder.NoHeapAlloc` 检查器中实现）、`@NoWriteBarrier`/`@NoWriteBarrierRec`、`@C`、`CFunc`/`foreign` 等支持，`@FastNative` 也可用于短小、非阻塞、不回调仓颉函数的 `foreign` 调用（官方文档明确约束）。这些都是重写 GC 的安全带：GC/运行时对象全部以原始内存（`CPointer<UInt8>`/`CPointer<Unit>` 管理）表达，自己用 `malloc`/页分配器/侵入式链表管理，不经过托管堆，从而避免「GC 实现依赖 GC」的递归与停顿干扰。

**但有两个硬前提必须补齐**：
1. **启动顺序/限制子集**：仓颉入口本身需要运行时（`CJ_MCC`、异常展开、栈图、静态初始化、类型信息）才能运行。因此运行时核心不能使用托管 `class`、`String`、`Array`、`ArrayList`、闭包、异常、`for-in` 等可能触发分配或运行时服务的构造；包级初始化器在混合镜像可调用前不能依赖运行时（`cjcj_runtime` 的 demangler 注释明确要求 `RtString`/accessors 保持纯值构造）。最底层仍需要极小的 C/asm 启动 + 官方 `rt0` Layer0 来创建第一套栈/线程/信号环境并调用仓颉入口，然后逐模块接管。Cangjie 编译器需要继续完善受限方言检查（禁止隐式分配/隐式异常/隐式托管调用），否则一个大模块中很容易混入 `std.core` 依赖导致 bootstrap 失败。
2. **低层原语**：GC 的并发屏障、转发、标记栈、页分配器需要原子 CAS、acquire/release/seq_cst 内存序、fence、pause、以及读取 SP/FP/寄存器以扫描栈和转发槽。仓颉没有内联汇编/原生原子内建（目前靠 `@C`/FFI 调 C++ 辅助函数），这不仅是能力问题也是性能问题；建议在 cjcj 编译器中加入「无 GC 原子/内存屏障/栈指针获取」内建或允许小段 C inline helper，并把信号/safepoint/栈切换保持 asm。`@FastNative` 只适合短且非阻塞的 C helper，不能用于 `futex` 等待、`mmap` 大页、`prctl` 等阻塞/长调用，这些应走普通 `foreign`。

**关于 `CPointer/CFunc` 消除 GC 的结论**：可行，且是正确路线——但「消除 GC」只消除了运行时自身的托管堆分配，不改变应用线程的 GC；同时它要求运行时代码全程在「无 GC 受限子集」中编译（包括 `--int-overflow wrapping`、无托管写屏障、无隐式 `String/Array` 分配），并自己实现容器、字符串、异常/日志、栈帧元数据访问。如果只是把原来的 C++ 类逐行翻成 Cangjie 的 `class`/`String`/`Array`，那会在 GC 尚未初始化时崩溃或循环依赖；如果成功保持无托管边，GC 与运行时可像 C++ 一样直接操作内存。

## 四、性能能否达到与 C++ 实现相同

需要分开看三层：

**1）应用线程上的 GC 快路径不在运行时 C++ 里。** ZGC 的分配 bump-pointer 快路径、读屏障/写屏障快路径、safepoint 轮询都由编译器经 LLVM 降级直接内联进用户代码（`CJBarrierLowering`、`CJBarrierOpt`、`zBarrier` 的内联快路径、`gc "cangjie"` 等）；重写运行时语言并不会改变这些生成代码。因此分配与屏障快路径的性能主要由编译器/LLVM 决定，不受「GC 用仓颉还是 C++ 写」影响（除非重写时改变了 `CJ_MCC_*` 符号接口或迫使编译器改降级策略）。

**2）GC 慢路径与并发线程（ZGC mark/relocate/page allocator/转发/记忆集、GC worker 线程池、统计与 pacing）**是 C++ 主体，也是仓颉重写的性能关键。用无 GC 仓颉 + CPointer + 手写数据结构 + `-O2/-O3` 时，编译器（LLVM 15 后端）生成的机器码可以与 C++ 处于同一量级；前提是：
- 热点函数不生成托管 safepoint/stackmap/写屏障检查，也不带边界检查、空检查、溢出检查（`--int-overflow wrapping`、`unsafe`/CPointer）；`@NoHeapAlloc`/`@NoWriteBarrier(Rec)` 与无托管边检查能保证这一点。
- 原子 CAS、futex、内存屏障、membarrier 等以原生指令内联，而不是每次调用 C++ bridge 或普通 `foreign` 产生调用开销。当前 `cjcj_runtime` 的 `CJRT_AllocBufferPreparedCompareExchangeRelease`、`CJRT_PagePoolMutex*` 等桥接如果逐次走函数调用，在分配/并发热路径上会明显慢于 C++ 内联 `std::atomic`；必须由编译器内建或可内联的 Layer0 asm helper 解决。
- 运行时函数以 `@C` 导出，避免 C2N/N2C 托管转换；从 C/汇编调用仓颉函数不经过托管 ABI 的额外栈帧；仓颉的 `@C` 结构/值语义与 `CPointer` 布局和 C++ 完全一致（现有 cjcj_runtime 已用 `@C struct` 表达 `HeapParam` 等 ABI 布局）。
- GC 工作线程的线程创建、futex 等待、定时器、CPU 亲和性直接走 OS syscall/pthread FFI，不依赖正在重写的仓颉调度器（否则循环依赖）；`CJThread` 调度器本身重写时要特别小心共享状态、抢占与 safepoint 的同步。

**3）`CJThread`/异常/栈图/加载器等运行时周边**：调度器数据结构与调度算法可重写，但上下文切换、signal trampoline、栈增长、异常恢复、safepoint 命中 stub 必须保留汇编；这部分执行频率高，但本来就不是 C++，保留即可，性能不因语言改变。栈图/异常表解码、加载器解析等可以重写，性能不是瓶颈。

综合判断：**达到「同样性能」是有条件可行的，不是自动成立**。合理目标是在上述内建与无 GC 契约到位后，GC 线程/慢路径与 C++ 大致同量级（个位数百分比差距，需要微基准验证），整体应用层吞吐/停顿主要由编译器生成快路径和算法决定；若照搬现有 hybrid bridge 方式（热点原子/互斥/屏障逐次过 C++ 函数、FFI 无内联、普通托管函数带 safepoint/写屏障），会出现明显性能回退。另需接受：完全零差异不现实，且性能验证必须覆盖停顿时间、吞吐、内存占用、Linux/Windows/macOS 不同 ABI 与并发压力。

## 五、代码量与分阶段建议

按 `runtime/src` 约 13.76 万行 C/C++/头文件估算：用仓颉重写其中 C++ 逻辑，考虑无 GC 方言下手写容器/字符串/任务队列/统计且需显式内存管理，代码量约为 C++ 的 0.9–1.3 倍，即总量约 **12–18 万行仓颉**（含已有 `cjcj_runtime` 约 1.4 万行，新增约 11–17 万行）；其中 **ZGC（4.12 万行 C++）预计 5–7 万行仓颉**。约 2 万行 `.S` 汇编与 Layer0 保留；另需在 cjcj 编译器中补 noheap/原子/内存序/寄存器读取等能力，估计几千到一万余行。工作量粗略 4–8 人年（不含长期性能调优与全平台验证）。

建议分阶段：第一阶段把编译器契约补完整（`@NoHeapAlloc` 闭包检查扩展到全部运行时模块、`@NoWriteBarrier(Rec)`、无托管边符号检查、原子/屏障/寄存器读取内建、`@FastNative` 边界与 `@C` ABI 稳定），并保留官方 `rt0` Layer0；第二阶段用仓颉无 GC 子集重写非 GC 核心（`Common/Base`、`ObjectModel`、`StackMap`、`Exception` 表、`Loader` 元数据、`Demangler`、`Inspector`），以 `cjcj_runtime` 方式逐模块混合链接、做字节/行为对拍；第三阶段重写 `Heap/z` ZGC（先屏障协议/标记/统计，再页分配器、重定位、并发线程池），热点原子/锁保留可内联原语；第四阶段做性能对拍与跨平台，确认无 GC 边、无托管 safepoint 泄漏到 runtime 热路径，必要时保留少量 C++ 热点。结论是：**架构上可重写、包括 ZGC 算法；性能上在严格无 GC 受限仓颉 + 编译器/低层原语配合下可争取同量级，但不能仅靠「用 CPointer/CFunc 去掉 GC」就承诺与 C++ 完全同性能。**

## 补充：Go 的做法（本问题的关键参照）

Go 是「运行时与 GC 不用 C/C++」的最强存在性证明。Go 1.4 release notes 说明此前 runtime（GC、并发、接口、map/slice/string 等）大部分用 C 写，1.4 为精确栈扫描把大量代码翻译成 Go；Go 1.5 release notes 更明确：「The compiler and runtime are now written entirely in Go (with a little assembler). C is no longer involved in the implementation... The only C source left in the tree is related to testing or to cgo.」当前 `src/runtime` 目录统计为 611 个 `.go`、193 个 `.s`、8 个 `.h`、0 个 `.c/.cpp`。C/C++ 仅保留在 `runtime/cgo`、`runtime/race`、`runtime/asan`/`msan` 等可选桥接里，核心运行时、GC、调度器、syscall 封装都不依赖 libc/C++（Linux 用原始 syscall 汇编，如 `src/runtime/sys_linux_amd64.s`、`clone`/`futex`/`mmap`）。

Go 对上面列出的低层部分分别这样处理：入口与启动是 `rt0_linux_amd64.s` 等汇编，随后进入 Go 写的 `schedinit`/`mstart`；协程上下文切换、栈增长与系统栈切换是 `asm_amd64.s` 中的 `gogo`/`mcall`/`morestack`/`lessstack`；写屏障由编译器在写指针处插入，快路径调用汇编 `gcWriteBarrier`，并用 `//go:nowritebarrier(rec)` 在编译期禁止运行时函数省略屏障；栈分裂检查由编译器插入，运行时热路径函数用 `//go:nosplit` 关闭；信号处理与异步抢占用 Go 的信号结构 + `sigreturn`/`asyncPreempt` 汇编桩；原子 CAS/内存序/fence 放在 `src/internal/runtime/atomic`（每个架构一份 `.s`/`.go`，如 `atomic_amd64.s` 的 `LOCK CMPXCHG`/`XCHG`/`XADD`/`MFENCE`，arm64 的 `LDXR/STLXR/DMB`），再由 `sync/atomic` 暴露；GC 本体（标记/清扫/分配器/mspan/mheap/scavenger）全部是 Go 代码（`runtime/mgc*.go`、`malloc.go` 等），用 `//go:notinheap`/手工内存与精确栈图避开自身 GC 递归。Go 的编译器是 Go 写的（1.5 起），带自己的汇编器/链接器；因此 Go 的自举并不需要 C 编译器。

Go 与仓颉场景的关键差异：Go GC 是并发的非移动三色标记-清除（混合写屏障），不需要 ZGC 的染色指针、读屏障和并发搬移/转发；而 Go 的编译器和运行时是一等公民协同设计的（`//go:nosplit`/`//go:nowritebarrier`/原子内建/查栈指针原语/runtime 专用编译模式）。cjcj 已有类似的 `@NoHeapAlloc`/`@NoWriteBarrier(Rec)`/`@FastNative`/`@C` 与 `--int-overflow wrapping`，缺的主要是等价的原子/内存序/寄存器读取内建以及把无 GC 方言扩展到运行时热路径；这说明重写路线本身没有被语言性质否定，但必须补齐这些编译器能力，才能像 Go 一样不靠 C/C++ 核心实现。

## 局限

本报告为源码盘点与工程可行性分析，未实际编译/运行重写原型或做性能基准；性能结论为基于生成机制与外推的判断，必须通过实机 profiling 验证。`runtime/src` 行数包含头文件/注释/多平台平台代码，不同口径（纯实现代码或去注释）会显著变化；代码量与工作量区间为粗略估算。部分低层能力（Cangjie 是否已有可直接使用的原子 intrinsics/栈指针内建）应以当前 cjcj 编译器实际支持为准，本报告依据 `cjcj_runtime` 源码与 cjcj 前端检查器/文档推断。

## References

1. [cjcj-dev/cangjie-runtime 固定提交 e76fd7f](https://github.com/cjcj-dev/cangjie-runtime/tree/e76fd7f18b8ae844f907e874c76e2406742c61b3)
2. [cjcj 项目仓库](https://github.com/cjcj-dev/cjcj)
3. [cjcj_runtime 仓库（gitcode 镜像来源）](https://gitcode.com/cangjie-fountain/cjcj_runtime)
4. [仓颉编程语言开发指南：@FastNative 等内建编译标记](https://cangjie-lang.cn/docs?url=%2F1.0.0%2Fuser_manual%2Fsource_zh_cn%2FMacro%2Fbuiltin_compilation_flags.html)
5. [秦可欣等：Cangjie runtime README（全并发 GC 与运行时架构）](https://gitcode.com/Cangjie/cangjie_runtime)
6. [Go 1.4 Release Notes（runtime 从 C 翻译为 Go、精确栈扫描与写屏障）](https://go.dev/doc/go1.4)
7. [Go 1.5 Release Notes（编译器与 runtime 全部用 Go + 汇编、C 退出实现）](https://go.dev/doc/go1.5)
8. [Go 源码：src/runtime](https://github.com/golang/go/tree/master/src/runtime)
9. [Go 源码：src/internal/runtime/atomic](https://github.com/golang/go/tree/master/src/internal/runtime/atomic)
