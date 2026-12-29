# 无 GC 仓颉全栈自举路线图：编译器后端、编译器特性与运行时/GC 重写

> 状态：方案设计（未立项执行）。基线（2026-12-24 更新）：cjcj `master` HEAD `43fd593bc`（v0.0.4，编译器自举闭环已达成）、`cjcj-llvm` 固定提交 `4399077f05`（LLVM 23）、`cjcj-cangjie-runtime` 提交 `e76fd7f`（本文件运行时分析快照；cjcj v0.0.4 的 `build/pins.json` 已将运行时 pin 推进到 `0e8a152e67`，性能基线冻结时按最新 pin 重测）、`cjcj_runtime` 受限方言局部重写。**第一要求：改造结果（默认路径）的性能不得劣于当前 cjcj + 仿 ZGC 运行时基线；详见第 2A 节。** 本文给出从编译器特性改造、后端自举到无 GC 仓颉重写运行时与 ZGC 的分阶段步骤、门禁与路线图；第 7.4 节为 v0.0.4/LLVM 23 重扫增补。

## 1. 目标、范围与总原则

目标有三层：第一，把 cjcj 编译器后端从 LLVM 替换为仓颉自举实现（覆盖项目实际使用的 LLVM 特性，而非 LLVM 全功能）；第二，让编译器具备一套可验证的「无 GC 仓颉受限方言」（No-GC Cangjie），能编译出运行时/GC 热路径所需的零托管分配、零写屏障、零托管 safepoint、零隐式异常边界的代码；第三，用该方言把 `cjcj-cangjie-runtime` 的运行时 C++ 主体与 ZGC 移植实现重写为仓颉。**第一要求（最高优先级，所有决策的否决项）：改造结果在默认路径上的性能不得劣于当前 cjcj（LLVM 后端）+ 仿 ZGC 运行时（`cjcj-cangjie-runtime`）基线；编译器本身的编译性能、生成代码性能，以及运行时/GC 的停顿、吞吐、内存占用都受此约束。** 在此前提下追求仓颉化覆盖比例；若某热点无法达标，保留 C++/汇编 Layer0 或改为编译器内建，而不是为「纯仓颉」牺牲性能。

总原则：零，**性能不劣化优先于一切**：任何默认路径合并/切换前必须通过第 2A 节的基线对比门禁；慢于基线的实现只能存在于默认关闭的实验开关中，不得替代基线路径；一，**先立契约再换实现**：先把注解、检查器、内建原语、ABI 与门禁定义清楚，再大规模翻译代码；二，**不搞大爆炸切换**：LLVM 后端、C++ 运行时、官方 `rt0` Layer0 长期作为 oracle，通过开关、混合链接、差分测试逐模块替换，任何阶段可回退；三，**门禁先于优化**：无托管边的静态检查与符号/IR 检查、行为对拍、GC 压力测试必须是硬门禁，性能门禁按热点分项设定；四，**接受不可消除的汇编层**：入口、上下文切换、safepoint/栈增长/异常恢复 stub、信号 trampoline、最少量的原子/寄存器原语保留为 C/汇编 Layer0（Go 也保留约 193 个 `.s` 文件）；五，**每步可测量**：代码量、性能、正确性都以固定工具链、固定负载、固定门禁记录基线。

范围边界：编译器前端（词法/AST/语义/CHIR，约 34.2 万行仓颉非测试代码）已经自举，不在重写范围；`packages/codegen`（37,709 行，CHIR→IR）保留并适配新 IR；标准库 `stdlib/` 已经是仓颉实现，不是本路线对象，但其 native 支撑部分随运行时接口同步迁移；链接器（`ld.lld`/`ld`/`llvm-ar`）暂时保留；`runtime/src` 平台 Layer0 汇编/平台桩保留。

## 2. 现状基线（依据与数字）

编译器侧：cjcj 非测试仓颉代码 341,795 行（`sema` 107,957、`chir` 61,621、`codegen` 37,709、`ast` 24,910、`parse` 18,378、`modules` 15,215、`basic` 13,690、`macro` 12,905、`driver` 8,630 等）。后端目前经 `runtime_shim/cjselfhost_llvmshim.cpp`（1,162 行 C++）与 `cjcj_llvm_backend.cpp`（512 行 C++）调用约 705 个 LLVM API 符号；codegen/CHIR 中归一化 `llvm.*` 名称约 132 个，其中约 85 个为 `llvm.cj.*` 专有 intrinsic；默认管线 `default<O2>`，支持 O0/O1/O2/O3/Os/Oz、`--lto=full|thin`、`--experimental-wpd`、`--pgo-instr-gen/use`、`--sanitize=address|thread|hwaddress`、`--coverage`、debug info；发布目标为 Linux x64/aarch64、macOS arm64/x64、Windows x64（另含 iOS/Android/OHOS/wasm 交叉变体）。`cjcj-llvm` 中仓颉专有 C++ 文件（`CJ*.cpp`、`CJPartialEscapeAnalysis.cpp`、`CJBarrierLowering.cpp`、`CJStackPointerInserter.cpp`、`CJMetadata.cpp`、`CJIntrinsics.cpp`、`CJStructTypeGCInfo.cpp` 及头文件）合计约 1.67 MB、按 40.7 字节/行折算约 **4.1 万行 C++**，尚未计入 `PassBuilder`、`PlaceSafepoints`、`CJRewriteStatepoint`、`GlobalDCE/VFE`、WPD、`EarlyCSE/MemorySSA/TBAA`、AsmPrinter stackmap 等散布修改。既有门禁 `bcgate` 要求共享函数 2490/2490 与官方 C++ 编译器经 LLVM 输出逐字节一致，差分测试 114/114。

运行时侧：`cjcj-cangjie-runtime/runtime/src` 约 157,896 行（C/C++/头文件 137,648 行、`.S` 汇编 20,248 行）；主要模块：`Heap` 43,584 行（其中 ZGC `Heap/z` 41,241 行）、`CJThread` 27,668 行、`arch` 18,890 行、`ObjectModel` 8,072 行、`Base` 6,401 行、`Mutator` 5,605 行、`Common` 4,317 行、`Loader` 3,942 行、`Inspector` 3,015 行、`UnwindStack` 3,002 行、`StackMap` 2,261 行、`Exception` 1,575 行、`Sync` 1,314 行、`Signal` 895 行。ZGC 已包含 `zHeap`、`zGeneration`（young/old、minor/major）、`zMark`、`zRelocate`、`zBarrier`、`zPageAllocator`、`zRememberedSet`、`zStoreBarrierBuffer`、`zStackWatermark`、`zReferenceProcessor`、`zDirector`、`zDriver`、`zUncommitter`、`zStat`、`zVerify` 等完整移植。

已有仓颉化基础：`cjcj_runtime/src` 有 14,057 行仓颉代码（`CPointer` 2,367 处、`unsafe` 902 处、`@NoHeapAlloc` 150 处、`@C` 121 处、`CFunc` 16 处、`foreign func` 11 处），覆盖 `rt.demangle`（3,502 行）、`rt.heap.allocator`（4,067 行）、`rt.sched`（1,096 行）、`rt.common`（1,718 行）、`rt.exception`（435 行）、`rt.stackmap`（713 行）、`rt.objectmodel`（725 行）、`rt.gc`（737 行）+`rt.gc.forwarddata`（445 行）、`rt.runtime`（88 行）、`rt.abi`（75 行）、`rt.base`（427 行）、`rt.sync`（29 行）；`rt0/` 逐字节 vendor 官方 Layer0（提交 `f56e60b`），仍有 30 个 `CJRT_*` C++ bridge。门禁：`test/gate.sh` 用 `nm -u` 检查 `CJ_MCC_(New|Write|Throw)` 未定义符号必须为零（`managed_edges=0`）；`run_pagepool_probe.sh` 等检查 IR/重定位不得出现 `MCC_New`、`RawArrayAllocate`、`std.core.String/Array`、`ArrayList`、`HashMap`、`closur`、`ThrowException`；`@FastNative` 官方约束为短小、非阻塞、不得调用仓颉方法。

cjcj 编译器已具备的受限方言设施：`@NoHeapAlloc`（`packages/parse/src/Parser.cj`、`packages/sema/src/FFI/CFFICheck.cj`、`packages/chir/src/ArenaRuntimeChecks.cj` 的 `ArenaNoHeapAllocChecker`、`packages/codegen/src/IRBuilder.cj:187` 的 `CheckNoHeapAlloc`）、`@NoWriteBarrier`/`@NoWriteBarrierRec`、`@C`、`@FastNative`、`@When`、`--int-overflow wrapping`。缺口集中在：无托管原子 CAS/内存序/fence 内建、读 SP/FP/寄存器与上下文切换内建、无 safepoint/无栈检查/无托管 ABI 过渡的整函数模式、跨包/LTO 递归闭包检查、无 std 依赖的 freestanding 静态库编译与链接约定、跨语言内联/LTO。

参考基线：Go 1.4 把运行时大部分从 C 翻译成 Go，Go 1.5 起「compiler and runtime are now written entirely in Go (with a little assembler). C is no longer involved in the implementation」；当前 Go `src/runtime` 有 611 个 `.go`、193 个 `.s`、无 `.c/.cpp`，原子原语在 `src/internal/runtime/atomic` 以每架构汇编实现，C/C++ 只留在 cgo/race/sanitizer。Go 是「运行时与 GC 去 C/C++」的存在性证明，但其 GC 是非移动并发标记-清除（无染色指针/读屏障/并发搬移），ZGC 型 GC 的并发转发与屏障协议复杂度更高。

## 2A. 第一要求：性能不劣于当前 cjcj + 仿 ZGC 运行时基线（详细方案）

### 2A.1 基线的定义、冻结与测量口径

基线栈固定为：当前 `cjcj` 编译器发布线（HEAD `43fd593bc` / v0.0.4，含 `cjcj-llvm` 提交 `4399077f05`（LLVM 23）与 cjcj 自举前端，默认 `-O2`/发布编译选项与 PGO 配置）+ `cjcj-cangjie-runtime` 提交 `e76fd7f` 的运行时（即仿 ZGC 运行时，含 `Heap/z` 与当前 C++/汇编实现；cjcj v0.0.4 的 `build/pins.json` 运行时 pin 已推进到 `0e8a152e67`，正式冻结基线时需在同一 pin 上重测并记录）。基线冻结内容：两个仓库 SHA、工具链版本、CMake/编译选项、目标 triple、CPU 型号与特性、内核/OS、THP/透明大页与 governor 设置、cgroup/绑核、环境变量与 runtime 默认参数；同时保存基线二进制与日志，任何比较必须同硬件、同内核、同编译参数、同负载、同 runtime 配置。

基线负载分三类。第一类，**运行时/GC 端到端**：现有 cjcj 性能套件（README 中的 HLT 319 项、25 项综合与社区负载、`splay-latency` 等）、`runtime/tests/gc_unit` 与 GC 压力场景（分配速率、存活集大小、跨代晋升、大对象、弱引用/finalizer、并发线程、OOM/分配失败、THP/uncommit），指标包括 STW pause 的 P50/P90/P99/max、Allocation Stall、每周期 STW 次数、GC cycle 时间、mutator 吞吐、GC 工作线程 CPU、RSS/commit peak/steady、uncommit 回收量、启动时间。第二类，**编译器/后端自身**：25 项编译负载与全仓自举的编译耗时、编译器峰值 RSS、生成产物体积（二进制/元数据）、生成程序的运行性能（上述套件）。第三类，**热点微基准**：分配快路径与慢路径、load/store barrier 快慢路径（含 `CJ_MCC_*`/`zBarrier` 慢路径）、CAS/fence/内存序、TLAB/region/page 分配与释放、mark/relocate/forward、remembered set/store barrier buffer 刷写、safepoint 挂起与恢复、futex/mutex、栈遍历/异常展开、CJThread 调度、加载器/栈图解码等，逐项固定输入与次数。

统计口径：每个基线/候选在隔离机器上绑核运行，预热后采用 ABBA 交替（baseline-A、candidate-B、candidate-B、baseline-A）消除时钟/温度漂移；每项 N≥10 次；报告中位数、95% 置信区间与尾部（p99、max），GPU/CPU 频率与 governor 固定，记录 perf 硬件计数（IPC、cache miss、page fault、context switch）。噪声带仅由基线自身重复运行实测确定（CPU 微基准通常 <1–2%；尾部/停顿对调度敏感，采用同负载多轮实测分布的上界比较；不接受用「噪声」解释系统性变慢：候选任何 p99/max 高于基线重复样本的对应上界、或中位数出现显著偏差，即视为回退）。基线数据与基线二进制版本化存档，进入 CI 作为性能门禁的唯一对照。

### 2A.2 硬性规则（优先级高于「纯仓颉」）

1. **默认路径零回退**：任何将进入默认行为的改动，其所有性能指标不得劣于基线；默认切换（某模块从 C++ 切到仓颉、某后端从 LLVM 切到自举后端、某平台启用新运行时）必须同时满足第 2A.4 节的全部门禁。任何统计显著的性能退化都是阻塞项（blocker），不接受「先合入再优化」；慢于基线的原型只能存在于默认关闭的 feature flag 后，且不得替换基线路径代码。
2. **性能优先于语言比例**：仓颉重写是有条件的默认路径替换，不是必须达成的代码行数 KPI。若某热点在完成规定的优化迭代（至少两轮：算法/布局对齐 → 内建/内联/汇编检查 → LTO/PGO/手工调优）后仍无法不劣于基线，则保留其 C++ 实现或 Layer0 汇编，或把原语下沉为编译器内建；在豁免清单（waiver ledger）记录函数/模块、profile 证据、汇编对照、责任人与复审里程碑。成功标准是「默认路径不劣化 + 最大可持续的仓颉覆盖」，不是 100% 仓颉行数。
3. **热路径结构不变式**：改写必须保持原 C++ 的算法、数据结构、内存布局、对齐/缓存行填充、字段顺序、内存序（acquire/release/seq_cst/relaxed）、锁与无锁协议、线程数与绑核策略、GC pacing/堆增长/触发阈值、STW 点集合与时机、系统调用序列（`mmap/mremap/memfd/madvise/prctl/futex` 等）。不得新增热点上的全局锁、额外 CAS 链、每对象分配、间接调用、复制/搬运、FFI 跨越（C2N/N2C）、托管 safepoint/stackmap、写屏障、边界/空/溢出/类型检查或异常路径；必须与基线使用同级优化（`-O2`/`-O3`、相同 target CPU/features，必要时相同 PGO 训练）。
4. **代码生成等价性验证**：每个新增内建（原子/CAS、fence、寄存器读取等）和每个 `@NoHeapAlloc`/`@NoWriteBarrier(Rec)`/`@NoSafepoint`/`@NoStackCheck` 代码生成模式，必须提供「反汇编快照 + 微基准」双重证明：关键路径汇编不得比 C++ 等价物多出函数调用、栈帧保存、检查分支或多余屏障（例如 CAS 必须是 `LOCK CMPXCHG`/`LDXR+STLXR` 级别，fence 是 `MFENCE`/`DMB ISH` 级别，快速屏障是一 tag 检查一分支，分配快路径保持 bump-pointer）；编译器的任何改动不得改变托管程序已有的快路径代码质量（以基线 bcgate/性能对比校验）。
5. **逐模块 A/B 与 fail-closed**：运行时按模块、ZGC 按子模块、编译器后端按能力逐项切换；每项都有微基准 + 端到端 + 尾部停顿三重对比。任一指标超出噪声带变差即 fail-closed：保持原实现为默认、候选实现仅留在 flag 后；修复/重测通过前不进入默认路径。
6. **双轨同受约束**：编译器后端自举不仅要保证生成程序性能不劣于 LLVM 基线，还要保证编译器自身编译速度、峰值内存不劣化；运行时/GC 重写保证 pause/吞吐/RSS 不劣化；编译器特性改造不得让非 noheap 托管代码变慢或体积膨胀。

### 2A.3 按阶段落实性能第一要求的详细做法

- **P0（阶段 0 内先做）**：在任何重写前建立性能基线工装：基线二进制/日志归档；微基准与端到端负载脚本；ABBA 对比执行器与统计报告；汇编 diff/快照工具（反汇编关键函数并对比指令序列）；perf/火焰图与硬件计数采集；CI 性能作业（每晚全量、每个 PR 做受影响子集）；性能签名按模块存档（例如 `rt.demangle`、`rt.heap.allocator`、`zPageAllocator`、`zBarrier` 各一份）。没有基线数据不启动任何性能相关代码修改。
- **P1（阶段 1/2 编译器特性）**：每新增一个注解/检查器/内建，随代码提交正反正确性测试、生成汇编快照、微基准与 C++/LLVM 等价物对比；未达到「同级指令序列且不劣于基线」不允许合入默认代码生成路径。`@NoHeapAlloc`/`@NoWriteBarrier` 等属性的实现必须做到「零额外开销」：既不给 noheap 函数增加检查/栈帧/状态点，也不给普通托管函数增加新检查；每项在 `cjcj_runtime` 现有 gate（`managed_edges=0`、禁用 IR 模式）与微基准上验证。原子/CAS 内建验收标准：与 C++ `std::atomic` 在相同测试（单线程循环 CAS、多线程竞争、fence 延迟）下吞吐/延迟不劣于基线（目标持平，允许噪声内差异），且无 out-of-line helper 调用。
- **P2（阶段 4 运行时非 GC 模块）**：模块改写顺序按「冷→热」：先 `rt.demangle`、`rt.base`、`rt.common` 的纯计算/配置/页池、`rt.objectmodel`、`rt.stackmap`、`rt.exception` 表解析、`Loader` 元数据、`Inspector`；再 `rt.heap.allocator`、`rt.sched`、`rt.sync`、`rt.runtime`/`rt.abi` 的入口与热路径。每个模块按第 8.2 节 SOP 完成后，在混合链接镜像里同时对 C++ oracle 与仓颉实现跑微基准、端到端负载和尾部停顿；默认替换前必须由性能门禁签字；若某函数（如 `AllocBuffer` CAS、`PagePoolMutex`、`ScopedEnterSaferegion`）在仓颉实现上慢于基线，先按 P1 补内建/内联/布局，仍不行则保留其 C++/Layer0 实现并在清单中登记，不强行替换。分配器/调度器/同步原语在原子/寄存器内建完成前不进入默认路径。
- **P3（阶段 5 ZGC 子模块）**：每个 ZGC 子模块独立 A/B。顺序与性能关注点：地址/颜色（纯计算，验证无额外位运算）、`zStat`/`zVerify`（低开销统计；不得让统计代码变重）、`zPageAllocator`/物理内存/NUMA/大页/uncommitter（syscall 次数与路径必须一致；RSS/commit/uncommit 指标对齐）、`zBarrier`/`zRememberedSet`/`zStoreBarrierBuffer`/`zStackWatermark`（慢路径 ns/op、内存序与汇编对照；快路径仍由编译后的应用代码承担，不得因其改动退化）、`zMark`/弱引用/`zReferenceProcessor`（标记吞吐 MB/s、并行扩展性、work-stealing 行为）、`zGeneration`/`zRelocate`/`zForwarding`/`zRelocationSet`（搬移吞吐、转发锁竞争、GC cycle 时间、Allocation Stall）、`zDirector`/`zDriver`/`zWorkers`/`TaskQueue`（pacing/并发 worker 数/唤醒延迟、停顿点不变）。重点检查：不新增 STW、不新增全局锁、不改变 THP/NUMA/大页策略；GC pause P50/P99/max、cycle time、吞吐、RSS 任一项劣于基线即阻塞该子模块默认切换。
- **P4（阶段 3 编译器后端）**：后端开发一律在 `--backend=cangjie` 开关后，默认始终是 LLVM 基线，直到全部性能门禁通过。分三层验证：① 生成代码层：应用代码的分配快路径、读写屏障快路径（染色指针 tag 检查+分支）、statepoint/栈图/异常代码必须与 LLVM 后端生成质量同级（反汇编对照关键模式，基准不劣化）；② 编译器自身：编译 25 项负载与自举编译时间、峰值 RSS 不劣于当前 cjcj+LLVM 基线；③ 产物层：生成二进制大小与生成程序性能（HLT/社区/GC 负载）不劣于基线。功能覆盖（LTO/WPD/PGO/sanitizer/vectorization/debug）逐项完成后才有资格进入默认切换；若某优化能力暂缺导致生成代码更慢，保持 LLVM 默认并继续实现，不降低基线路径质量。`bcgate` 字节一致不再作为新后端硬门禁（改用语义/行为 + 上述性能门禁）；旧后端 `--backend=llvm` 作为 oracle 与回退至少保留一个大版本。
- **P5（阶段 6 联合切换）**：按平台（先 Linux x86_64 → aarch64 → macOS → Windows → 交叉目标）与负载分批灰度；每个平台先跑基线对比（同机同负载），全指标不劣于基线后才把默认链接/后端从 oracle 切到新实现；保留运行时/后端开关用于回退。上线后持续采集性能守护指标（GC pause 分位、吞吐、RSS、编译时间、生成程序基准），异常即回退并复盘。

### 2A.4 性能门禁表（默认切换/发布必须全部满足）

| 领域 | 指标 | 基线口径 | 硬门禁 |
| --- | --- | --- | --- |
| GC 停顿 | STW pause P50/P99/max、Allocation Stall、每周期 STW 次数 | 同机同负载同配置 N≥10 | 各分位与最大值均不得劣于基线（p99/max 严格 ≤ 基线，噪声内差异需重复确认）；STW 次数不得增加 |
| GC 吞吐与容量 | GC cycle 时间、mark/relocate 吞吐、mutator 吞吐、RSS/commit peak/steady、uncommit 量、启动时间 | 同上 | 吞吐 ≥ 基线；cycle 时间、RSS/启动时间 ≤ 基线；uncommit 行为一致 |
| 运行时热路径 | 分配快/慢路径、TLAB/page/region、barrier 慢路径、CAS/fence、safepoint/挂起恢复、futex/锁、调度、栈遍历/异常展开 | 微基准 + 端到端 | ops/s 或 ns/op 不劣于基线（噪声内视为持平）；汇编不得出现额外调用/检查/屏障 |
| 编译器后端（产物） | 生成程序运行性能（HLT/社区/GC 负载）、生成二进制/元数据体积 | 当前 cjcj+LLVM | 生成程序性能 ≥ 基线；产物体积不劣化（超出噪声即阻塞） |
| 编译器后端（自身） | 25 项编译负载与自举编译耗时、编译器峰值 RSS、编译期吞吐 | 当前 cjcj+LLVM | 编译时间与 RSS ≤ 基线；不得以增加编译时间换生成性能 |
| 编译器特性 | 托管代码 bcgate/行为、noheap 微基准、新内建指令序列 | 现有门禁 + C++ 等价物 | 现有托管代码无退化；无托管边；新内建汇编与 C++ 等价且微基准不劣化 |

统计门禁：候选相对基线的中位数不得更差；对吞吐/延迟使用 95% 置信区间，若候选的置信下界低于基线中位数减噪声带则判为回退；对 p99/max 停顿使用同负载重复测试，不得出现统计显著升高或长尾恶化；基准方差显著增大也需排查。所有门禁由 CI 自动生成报告并阻断合入/默认切换。

### 2A.5 例外、豁免与决策点

**豁免清单（waiver ledger）**：只允许豁免「某模块/函数仍用 C++/汇编/编译器内建实现」，不允许豁免「默认路径性能劣于基线」。条目须含：模块/符号、当前实现语言、性能数据（profile/汇编/基准）、保留原因、责任人、复审里程碑。每次里程碑评审必须复核；当编译器/内建能力补齐后可重新尝试仓颉化并重新过门禁。

**决策点**：① 某运行时/GC 模块经两轮优化仍劣于基线 → 立即冻结其 C++/Layer0 实现为默认，仓颉版本留在 flag 后，记录豁免；② 新后端在 M6 未满足生成程序/编译速度/体积任一门禁 → 保持 LLVM 为默认，不切默认；③ 某平台迁移动机不足或回归 → 该平台保持 oracle 实现，其他平台继续；④ 任何为达标而改基线配置（如换编译器选项、放宽 runtime 参数、改基准负载）的做法视为违规，必须基线/候选同配置重测。

## 3. 总体架构与三条工作线

目标架构分四层：**Layer0（保留）**：官方 `rt0` 的汇编与平台 C/C++（启动、`Cjstart.S`、`C2NStub`/`N2CStub`、协程上下文切换、`ExclusiveScope`、`StackGrowStub`、`HandleSafepointStub`、`RestoreContextForEH`、信号 trampoline、Futex/原子极薄封装），约 2 万行 `.S`，冻结并版本化；**Layer1（无 GC 仓颉运行时）**：`rt.*` 包，全部在受限方言中编译，禁止托管分配/写屏障/抛出边/隐式 safepoint，含 ZGC；**Layer2（编译器契约与内建）**：cjcj 编译器的 noheap 方言检查、原子/内存序/寄存器内建、freestanding 编译、`@C` ABI 与内联策略；**Layer3（自举后端与工具链）**：仓颉自举后端、IR/优化/指令选择/对象输出，覆盖 cjcj 用到的 LLVM 特性；标准库与编译器前端继续运行在其上。

三条工作线并行推进、在末端汇合：

- **轨道 B：编译器特性改造**（no-GC 受限方言 + 低层内建 + ABI/代码生成）——是所有运行时重写的前置条件，也能在现有 LLVM 后端上先落地验证。
- **轨道 C：无 GC 仓颉重写运行时与 ZGC**——依赖轨道 B 的内建与检查器；先用现有 LLVM 后端构建，验证混合链接与对拍；ZGC 最后替换。
- **轨道 A：仓颉编译器后端自举（替代 LLVM）**——覆盖 cjcj 用到的 LLVM 特性，优先保证无 GC 运行时代码能正确编译/生成对象与栈图、异常、状态点；再逐步补齐优化与多平台；与轨道 C 并行，最终完成「新后端编译新运行时、新运行时运行新编译器」的自举闭环。

汇合关系：阶段 0–2 由 B 主导；阶段 3 起 C 与 A 并行；阶段 6 后进入联合自举与切换；任何阶段保留 LLVM 后端与官方 C++ 运行时作为回退 oracle。

## 4. 阶段 0：基线与契约冻结（2–4 周）

步骤：0.1 冻结三份基线快照（cjcj、cjcj-llvm、cjcj-cangjie-runtime）及工具链版本，记录代码量、门禁通过率、当前性能基线（编译速度、运行时/GC 的 pause/P50/P99/吞吐/RSS，按现有基准）。0.2 按第 2A.1 节建立并冻结**性能第一基线**：归档基线二进制/日志，搭建三类负载（运行时/GC 端到端、编译器/后端自身、热点微基准）与 ABBA 统计执行器、反汇编快照工具、CI 性能作业，产出各模块性能签名与噪声带；此后任何改造以此对照。0.3 输出接口契约清单：运行时公开 ABI（`Cangjie.h`、`RuntimeConfig.h`、`ObjectModel` 布局、`CJ_MCC_*` 符号、`.cjmetadata`/`.cjfuncmap`/`.cjsm` 段）、仓颉代码可调用的编译器内建清单、Layer0 保留边界（哪些文件永远不改写）。0.4 建立门禁框架：无托管边检查（`nm -u` 与 IR/对象模式）、ABI 布局检查（`static_assert`/offsets 比对）、行为差分（difftest、runtime parity）、GC 压力与性能门禁（第 2A.4 节硬门禁 + 豁免清单机制）；明确替代 `bcgate` 的策略（新后端不做 LLVM 字节一致，改用语义/行为/ABI 等价 + 性能基线）。0.5 定义术语与代码审查规则：任何运行时仓颉文件必须带 noheap 契约标签；禁止在无 GC 代码中使用托管类型；PR 模板强制附性能对比结论。0.6 建立 ADR 清单与回退开关（`--backend=llvm|cangjie`、`--runtime=official|cj`、`--dialect=managed|noheap`）以及性能豁免清单（waiver ledger）模板。

交付物：基线报告、性能基线与噪声带报告、性能门禁脚本、接口契约清单、门禁脚本初版、ADR 与回退开关设计、性能豁免清单模板。退出条件：当前所有官方门禁（bcgate 2490/2490、difftest 114/114、cjcj_runtime 现有 gate）可一键复现；基线二进制/日志、三类性能负载与 CI 性能作业可一键复跑并产出可比较报告。

## 5. 阶段 1：编译器特性改造（一）——无 GC 受限方言与静态检查

### 5.1 方言语义定义

「无 GC 仓颉」是编译期可判定的受限子集：函数/模块声明为 noheap 后，其传递调用闭包内禁止：托管堆分配（`class`、闭包、装箱、动态数组/字符串/集合、异常对象）、写屏障落点（对托管对象的字段写）、疑似抛出/栈展开路径（除显式终止）、依赖 `std.core`/`std.collection` 等托管库、运行时才执行的包初始化器。允许：`CPointer<T>` 与指针算术、`@C struct`/`@C func`、`foreign`/`@FastNative`、`VArray<T, $N>` 静态数组、原始 `unsafe` 内存访问、已批准的无 GC 内建/外部符号、显式内存管理（自管 arena/页分配器/`malloc`/`free`）。注解/模式（部分已有，部分建议新增）：已有 `@NoHeapAlloc`、`@NoWriteBarrier`、`@NoWriteBarrierRec`、`@C`、`@FastNative`、`@When`；建议补充并在设计中定名：`@NoStackCheck`（类似 Go `//go:nosplit`，禁用栈增长检查）、`@NoSafepoint`（禁止插入 safepoint/statepoint/轮询，供 GC 线程/信号/RT 入口）、`@NoThrow`（禁止隐式抛出边）、模块级 `noheap` 编译模式或包属性。所有新增注解先以 internal/实验开关引入，语义与误用诊断需像 `CheckAnnoFastNative` 一样在 saem 阶段检查合法性。

### 5.2 具体改造步骤

- **B1.1 注解与语法落地**：在 `packages/parse/src/Parser.cj`、`packages/ast/src/Node.cj`（`AnnotationKind`）、`packages/sema/src/FFI/CFFICheck.cj` 添加新注解的解析与合法性检查（仅函数/模块可用、参数数目检查、作用域检查）；序列化（`ASTHasher`、CJO/CHIR 序列化）与增量编译缓存字段同步；保证 `@Frozen`/宏展开/泛型实例化保留注解。
- **B1.2 语义与闭包分析**：扩展 `ArenaRuntimeChecks.cj` 的静态调用约束，从包内递归闭包扩展到跨包（CJO 导入签名）、泛型实例化、接口/虚派发不可判定处一律报错；检查所有可能引入托管边的操作：`llvm.cj.alloca.generic`、`CJ_MCC_New/Write/Throw`、托管异常、string/array 内建、闭包构造、隐式 `String` 拼接、`for-in`/模式匹配隐式分配、类型转换分配等；对 `foreign`/`@FastNative` 白名单只允许批准的 C 符号（`mmap`/`futex`/`memcpy` 等）。
- **B1.3 管初始化约束**：无 GC 包的包级变量/初始化器必须为编译期常量或纯值构造，静态初始化不得调用依赖运行时的代码；编译器拒绝在 noheap 模块产生依赖 `MCC_New` 的静态初始化边（`cjcj_runtime` demangler 已要求 accessors 保持纯值构造，需从约定升级为检查）。
- **B1.4 代码生成契约**：被 noheap 标记的函数在 CHIR/LLVM 层不得带托管写屏障、不得被 `PlaceSafepoints`/`Statepoint` 插入轮询或栈图状态点（除非显式声明需要）；`@NoWriteBarrierRec` 需传播到内联/递归调用图；`--int-overflow wrapping` 与 `unsafe`/CPointer 下不生成边界/空/类型检查；若误生成 `llvm.cj.gc*`/`gc.statepoint`/`gc.relocate` 等，在 IR 校验阶段报错（fail-closed）。
- **B1.5 noheap 构建模式**：新增与托管构建分离的编译/链接模式（例如 `--dialect=noheap` 或包级属性），产出不依赖 `std.core`/`std.collection` 的静态库；允许只链接 `rt0`/libc/批准的 C helper；对内联函数、宏、`@When` 分支全部在语义期展开后检查（防止平台分支引入托管边）；统一 `--int-overflow wrapping`、`-O2` 等默认参数。
- **B1.6 门禁扩展**：把 `cjcj_runtime` 现有的 `nm -u`/IR 模式检查前移为编译器内置检查 + 构建门禁：对每个 noheap 包输出无 `CJ_MCC_(New|Write|Throw)`、无 `llvm.cj.alloca.generic`、无 `std.core.String/Array`、无 `.eh_frame` 托管异常边（或白名单）证明；把禁用模式扩展到全部运行时模块，错误必须 fail-closed。
- **B1.7 测试与文档**：正/负测试（故意触发隐式分配、闭包、异常、String 拼接、静态初始化依赖）；与 `cjcj_runtime` 的 `managed_edges=0` 对拍；在 `docs/` 记录注解语义、白名单、诊断码。每项注解/检查器改动必须验证：不改变现有托管代码的生成代码与性能（bcgate/性能对比不退化），新增诊断只在明确契约处触发。
- **B1.8 性能不劣化验收**：按第 2A.3 节 P1，对受影响的既有模块做 A/B 编译产物/微基准对比；`@NoHeapAlloc`/`@NoWriteBarrier(Rec)` 等必须不增加函数序言/检查/栈图开销；违反性能门禁的改动不得合入。

退出条件：`cjcj_runtime` 现有全部模块（至少 demangle/rt.abi/allocator/common/sched/stackmap/objectmodel）在 noheap 模式下通过检查；新增的负例全部被编译器或门禁拦截；不依赖官方 C++ bridge 的托管边检查通过率 100%；托管代码 bcgate 与性能基线无回归。

## 6. 阶段 2：编译器特性改造（二）——低层内建、ABI 与 freestanding

### 6.1 需要的低层能力

| 能力 | 用途（运行时/GC 场景） | 实现选项 | 验证 |
| --- | --- | --- | --- |
| 原子 load/store/CAS/XCHG/XADD/bitwise + acquire/release/relaxed/seq_cst、fence、compiler barrier、pause/等待提示 | ZGC 屏障协议、转发锁、页表/记忆集、标记栈、分配器 CAS、futex 状态字 | 编译器内建→LLVM 原子/arch 指令；或每架构 `.s`/C 内联 helper（类似 Go `internal/runtime/atomic`） | 与 C++ 实现同地址/同内存序微基准；lock-free 压力测试；生成汇编检查 `LOCK`/`DMB` |
| 读 SP/FP/PC、读取/恢复 callee-saved 寄存器、栈保存/切换、栈保护/对齐查询 | 栈扫描/栈水位、对象根与 derived pointer 修正、栈增长/切换、信号上下文 | 编译器内建或 Layer0 汇编辅助（`asm`/`@C` 导出） | 与现有 C++ 栈图/根扫描对拍；stack growth/safepoint 回归 |
| 信号上下文读取/改写（ucontext）、trap/segfault 恢复、mprotect 保护页 | safepoint 保护页、SIGSEGV 处理、异常/崩溃栈 | Layer0 汇编/C 保留，Cangjie 侧处理 Go 式 `sigctxt` 访问器 | 现有 `gc_unit`/信号测试；跨平台 ABI 验证 |
| volatile/原始内存顺序访问、prefetch、cache-line/align 控制 | 内存映射、页元数据、并发队列 | 编译器内建/属性（`@align`、volatile 修饰或 raw intrinsic） | 汇编检查未被优化掉/错误合并 |
| 直接 C ABI 导出/导入，无 C2N/N2C 过渡，`@FastNative` 可控使用 | 运行时 `CJ_MCC_*` 符号、GC 回调、C++ oracle 对拍 | `@C` 导出 + 调用约定检查；`@FastNative` 只允许短非阻塞；阻塞 FFI 用普通 `foreign` | `nm` 符号清单/调用约定测试；`objdump` 检查无托管 thunk |
| TLS 访问、线程局部存储布局、栈帧布局/`ThreadLocalData` 偏移 | Mutator、GC worker、CJThread、safepoint word | 编译器按 ABI 固定偏移/内建；Layer0 stub | 与现有 `ThreadLocalData` 偏移 `static_assert` 对拍 |
| 无栈分裂检查、无隐式异常、无 safepoint、无边界/溢出/空检查 | 运行时热路径/信号/GC 线程 | 扩展注解/B1 检查 + 代码生成；`--int-overflow wrapping`、unsafe/CPointer | IR/汇编检查无 prologue 栈检查、无 statepoint、无 trap 路径 |

### 6.2 具体改造步骤

- **B2.1 原子/内存序内建**：在 CHIR/Codegen 增加 atomic intrinsic 族（或内建函数命名空间），在 LLVM 后端 lower 成 `atomicrmw/cmpxchg/fence`（精确内存序、对齐、指针类型），在新后端则直接生成目标指令/调用层0 helper。先在编译器内以 `@Intrinsic` 或 `std.runtime` 风格内部 API 暴露，禁止通过 `std.sync`（托管库）间接调用；对 x86_64/AArch64 生成正确指令并做 lock-free 测试。同步替换 `cjcj_runtime` 的 `CJRT_AllocBufferPreparedCompareExchangeRelease`、`CJRT_AllocBufferPreparedLoadRelaxed`、`CJRT_PagePoolMutex*` 等 bridge（先在 LLVM 后端验证，再迁新后端）。
- **B2.2 栈/寄存器内建**：提供读取当前 SP/FP/返回地址/寄存器集合、保存/恢复上下文、获取 TLS/线程指针的原语；用于把 `StackMap`/栈扫描/根枚举/转发修正中纯寄存器的部分从 C++/asm 移入仓颉（保留最小 asm stub）。为信号处理提供读/写 `ucontext` 的受控 API（不能依赖完整 libc 头语义）。
- **B2.3 ABI 与调用边界**：完善 `@C`（导出符号命名、参数/返回/聚合体 ABI、可变参、结构体传参、`@When` 条件、符号可见性/白名单）；引入 noheap/`@C` 函数调用不经过 C2N/N2C 托管过渡的验证；明确 `@FastNative` 只对短、非阻塞、不回调仓颉的 foreign 函数启用，阻塞/长调用用普通 `foreign`；为运行时函数生成与现有 `CJ_MCC_*`/`MRT_*` 一致的 ABI 版本脚本。
- **B2.4 无检查/无状态点代码生成**：实现 `@NoStackCheck`/`@NoSafepoint`/`@NoThrow`/`@NoHeapAlloc`/`@NoWriteBarrier(Rec)` 的代码生成行为（优先在现有 LLVM 后端落地：`no-split` 去掉栈分裂调用，no-safepoint 让 `PlaceSafepoints`/`CJRewriteStatepoint` 跳过、no-barrier 让 `CJBarrierLowering`/`CJBarrierOpt` 不插屏障）；对必须保留的栈图仅按托管边界生成；为 GC worker/信号入口提供无检查栈帧。
- **B2.5 freestanding 编译与链接**：支持只依赖 `rt0`/libc/批准 C helper 的 noheap 静态库目标；不触发托管 `std` 初始化；明确入口/段放置（`.cjmetadata`、`.cjfuncmap`、`.cjsm`、`.text`/`.data` 段）、TLS 模型、栈保护页、重定位模式（PIC/大 code model）；混合链接器支持符号 allowlist、版本脚本、collision 保留策略（`cjcj_runtime/build/link_hybrid.py` 已有原型，需产品化并支持跨平台对象格式）。
- **B2.6 跨语言内联/LTO**：支持仓颉 noheap 函数与极小 C/asm helper 的跨边界优化（LTO 或强制内联/常量传播），避免 CAS/futex/内存屏障每次跨语言的调用开销；至少支持 `@FastNative` 直接调用与内联可见性；在 LLVM 后端先做验证，再在自举后端实现等价 IR 级 inline/LTO 能力。
- **B2.7 编译器内建/ABI 测试与基准**：为每项内建建立微基准（CAS 循环、屏障协议、栈扫描、futex 唤醒、异常展开），与现有 C++ 实现对照；生成汇编检查关键指令；把「noheap 包零托管边」从 `nm` 外部门禁前移到编译器 IR 校验。按第 2A.4 节硬门禁验收：关键路径汇编不得比 C++ 等价物多出函数调用/保存/检查/多余屏障；原子/CAS 必须是一级指令级别（`LOCK CMPXCHG`/`LDXR+STLXR` 等）、fence 为 `MFENCE`/`DMB` 级别；微基准不得劣于基线（p50/p99 与吞吐均以基线为准，噪声内视为持平），不得用「≤5–10% 退化」作为默许目标。

退出条件：用现有 LLVM 后端可编译出无托管边、带原子/寄存器/`@C` ABI 的 noheap 测试程序（如并发 CAS 队列、最小栈扫描、最小 GC 屏障协议）并通过微基准；`cjcj_runtime` 现有 30 个 `CJRT_*` bridge 中与原子/互斥/栈相关者可替换为内建实现且性能**不劣于基线**（实测达到第 2A.4 节门禁；不达标则走豁免清单保留 C++/Layer0 实现，不降低基线路径质量）。

## 7. 阶段 3：轨道 A——编译器后端自举（替代 LLVM）

### 7.1 范围与代码量

只覆盖 cjcj 用到的 LLVM 特性：IR + 中端优化 + 目标无关代码生成 + x86_64/AArch64 后端 + ELF/Mach-O/COFF 对象输出 + GC statepoint/stackmap/异常/调试信息/调用约定 + 仓颉专有 pass（cjcj-llvm 约 4.1 万行 C++ 专有代码的行为）+ 项目使用的 LTO/WPD/PGO/sanitizer/覆盖率/向量化。代码量分档（仓颉 LOC）：MVP（仅 x86_64 Linux、O0/少量优化、保留 GC/EH/ABI，无调试/LTO/PGO/sanitizer/向量化）约 6–10 万行；生产可用子集（x86_64+AArch64、ELF/Mach-O/COFF、O2/O3 核心优化、仓颉专有 pass、调试信息，不含 LTO/PGO/sanitizer/向量化）约 17–25 万行；覆盖全部已用 LLVM 特性约 30–40 万行（区间 26–42 万）。分层估算：自有 IR/构建器/校验器 12k(MVP)/20–25k(全)；现有 codegen 适配 +5k/+10–15k；仓颉专有 pass 与下降 20k/45–55k；通用中端优化 3k/50–90k；目标无关代码生成框架 14k/30–45k；x86_64 后端 18k/25–35k；AArch64 0/22–35k；对象/平台/异常/调试 6k/20–35k；LTO/ThinLTO/WPD 0/20–35k；PGO/清理器/覆盖率 0/15–30k；交叉平台/长尾 0/10–20k。另有编译器侧新特性（阶段 1–2）约数千至一万余行。**第一要求适用**：新后端仅在生成程序性能、编译器自身编译速度/内存、产物体积全部不劣于当前 cjcj+LLVM 基线（第 2A.4 节）后才可成为默认后端；在此之前只能作为 `--backend=cangjie` 实验路径，LLVM 继续是默认与 oracle。

### 7.2 后端架构与实现顺序

- **A0 IR 与构建器（与 B 并行启动）**：设计可作为 codegen 目标的 IR（类型/值/常量/指令/元数据/属性/调用约定/模块/全局），提供与现有 `packages/codegen` 调用形态兼容的构建器适配（现有 codegen 使用约 705 个 LLVM API 符号、85 个 `llvm.cj.*` intrinsic，需提供等价 IR API 或重写调用点）；实现 IR 校验器、打印/解析（供测试与调试）、数据布局（DataLayout/ABI 对齐）、类型系统与常量折叠；预留自定义元数据与状态点/栈图节点。交付：能够从现有 codegen 生成合法 IR，并用解释/校验与 LLVM IR 往返对拍。
- **A1 降级与 x86_64 Linux MVP**：实现 CHIR→IR 适配所需的 Cangjie ABI/布局/聚合体/异常（invoke/landingpad/EH 表/CFI）、GC 屏障与 statepoint/栈图/自定义段（`.cjmetadata`/`.cjfuncmap`/`.cjsm`）、CangjieGC 调用约定与 safepoint 轮询；实现 x86_64 指令选择（ISel/legalize）、寄存器分配、栈帧/调用约定/varargs/sret、重定位、ELF 对象写出；保留 `ld.lld` 链接。先用 `-O0`/`-O1`，产出可运行可执行文件；run 单元测试与 runtime ABI 对拍。退出条件：新后端能编译一组最小 Cangjie 程序+无 GC 运行时组件，运行结果与 LLVM 后端一致，并能走通自举链的 stage1→stage2（先在 Linux x64 的受限测试集上）。
- **A2 编译器自举闭环**：让新后端编译 cjcj 编译器自身（先用现有 `--backend=llvm` 编译器作为 stage0，生成 `--backend=cangjie` 的 stage1，再用 stage1 编译 stage2），验证 stage2 能编译自身与标准库/测试负载；保留 LLVM 后端为可切换 oracle。此阶段需要后端至少覆盖编译器自身用到的 IR/优化/ABI/调试子集（可先用较低优化级别，不要求 bcgate）。**此阶段仍仅为实验开关，默认后端保持 LLVM；任何性能未达标不得改变默认。** 退出条件：stage2 自编译成功并在测试集通过；新后端产物的运行时行为、异常、GC 正确性通过；生成代码性能/编译速度已建立与 LLVM 基线的正式对照报告（即使尚未全部达标）。
- **A3 核心优化与仓颉专有 pass**：实现默认 O2 需要的通用优化子集（mem2reg/SROA、InstCombine、SimplifyCFG、GVN/EarlyCSE、LICM、内联、SCCP、DSE、尾调用、循环简化/展开、必要的分析：DomTree/LoopInfo/Alias/TBAA/ValueTracking）与仓颉专有 pass 行为（屏障拆分/优化、statepoint/栈图重写、PEA+栈分配、去虚化、元数据填充、异常尾部外提、范围分析等），并按 7.4.4 增补：核实/接入 `CJAliasAnalysis` 到默认 AA pipeline、实现 GC-slot-aware stack zeroing elimination、把自举后端基础机器级 pass（shrink-wrapping、MachineBlockPlacement/tail duplication、if-conversion/predication、栈槽着色/rematerialization、branch relaxation、post-RA 调度）与 GVNHoist/GVNSink/IROutliner/LoopVersioningLICM 的评估纳入 A3（按收益决定是否默认）；建立与 LLVM 后端的性能对照（先以行为/性能目标而非字节一致）。**第一要求：不达标不得默认切换**——A3 阶段允许在 `--backend=cangjie` 下逐步逼近基线，但只有全部基准（生成程序性能、编译速度、产物大小）不劣于基线后，才允许作为默认后端；内部阶段目标只能用于实验路径排序，不能作为默认路径的降级借口。退出条件：O2 生成代码通过全部 difftest、GC/exception/并发压力测试；核心基准与编译速度达到基线（无回退）。
- **A4 多平台与调试信息**：实现 AArch64 后端、Mach-O/COFF 对象输出、Windows SEH、macOS/iOS compact unwind、DWARF/CodeView 调试信息、`@C`/varargs/聚合体 ABI 多平台；覆盖 5 个发布平台及交叉目标；建立每平台 SDK 构建与冒烟门禁。退出条件：5 平台 SDK 用新后端构建成功，runtime/stdlib 测试通过；每个平台生成程序性能/编译速度/体积不劣于同平台基线。
- **A5 高级特性**：实现 LTO/ThinLTO（IR 序列化、模块摘要、跨模块导入/内联）、WPD（`!type`/`llvm.public.type.test`、WholeProgramDevirt 或等价）、PGO gen/use、ASan/TSan/HWASan 插桩、gcov/覆盖率、循环/SLP 向量化、`-O3`/`Os`/`Oz` 完整管线与性能调优；等价实现现有 `--cangjie-pipeline` 与安全点/栈图生成顺序；并按 7.4.4 增补 A5 项：Attributor、LoopFusion、outer-loop 向量化、循环数据预取、SVE/SVE2 目标专项、IPRA、AutoFDO/SamplePGO、CSSPGO、MemProf、BOLT/Propeller、MLGO、`synchronized` 锁消除/粗化原型、字符串拼接/插值链融合（先以默认关闭开关实现，按基准收益与第 2A 节门禁决定是否默认）。退出条件：所有 cjcj 公开特性在对应平台上与基线对照通过；生成程序性能、编译速度、产物体积均不劣于基线（第 2A.4 节门禁）。
- **A6 后端切换与 bcgate 处置**：新后端不追求与 LLVM 字节一致的 bitcode/机器码；将 `bcgate` 从默认硬门禁改为旧后端历史对照/可选校验，新增「语义+ABI+行为+性能」门禁；保留 `--backend=llvm` 至少一个大版本作为回退。**默认切到仓颉后端的前提是第 2A.4 节全部性能门禁通过（含 25 项编译负载/自举编译耗时、生成程序运行性能、产物体积）；任一项未通过则继续保持 LLVM 默认，仅保留 `--backend=cangjie`。**

### 7.3 编译优化清单：当前 O2 覆盖什么、还缺什么、新后端怎么排期

用户要求把尾递归、指令重排、向量化、循环展开、死代码消除、小函数内联等优化都纳入路线；以下先盘点 cjcj 当前 `-O2` 真实管线，再列出新后端必须补齐的优化及落点（A3/A5）。需要注意：cjcj 当前 O2 的优化由三层叠加——cjcj 自有 CHIR 优化、cjcj codegen 的 O2 特化、以及 LLVM `default<O2>` 与仓内/`cjcj-llvm` 专有 pass；自举后端必须逐项重新实现或等价实现，不能假设这些优化自动存在。本小节最初按 LLVM 15/`cjcj-llvm bbce006d` 盘点；**2026-12-24 重扫（cjcj v0.0.4 + LLVM 23 pin `4399077f05` + 仓内 `llvm_passes/`）的更新与新增缺口见 7.4，本小节被 7.4 覆盖的旧表述以 7.4 为准。**

**A. 当前 cjcj O2（`IsCHIROptimizationLevelOverO2`，即 `>=O2`）实际包含的优化**

1. CHIR 层（`packages/option/src/Option.cj:843-862` 选中 `CONST_PROPAGATION/LETC_FOLDING/REF_FOLDING/REF_TO_LETC/REDUNDANT_RETURNS/REDUNDANT_FUTURE/FUNC_INLINING/DEVIRTUALIZATION/ARRAY_LAMBDA_OPT/SROA_OPT/SWITCH_OPT/VALUE_RANGE_ANALYSIS/REDUNDANT_LOAD`；调度见 `packages/frontend/src/CodeGenBridge.cj:392-478`、`packages/chir/src/opt/ChirPassManager.cj:51-120`）：常量传播与常量折叠（`ArenaConstAnalysis`/`ArenaConstEval`）；不可达块/无用函数清理、块合并（`ArenaSmallOpts.RunRemoveUnreachableBlocks/RunMergeBlocks/RunUselessFuncElimination/RunDeadCodeElimination`）；`Unit→Void`/Unit 统一、Nothing 表达式消除、match 元数据清理；数组/ArrayList 常量起点特化（`RunArrayListOpt`）、Array lambda 特化、`RunGetRefToArrayElem`、`RunBoxOpt`、`RunRedundantFutureOpt`、冗余 return 去除、无用分配消除（`ArenaUselessAllocateElimination`）、冗余 load 消除（`ArenaRedundantLoadElimination`）、冗余 `GetOrThrow` 消除（`ArenaRedundantGetOrThrowElimination`）；值域分析与范围传播（`ArenaRangeAnalysis`/`ArenaRangePropagation`，证明溢出/VArray/Array 下标不越界后删除检查，并生成越界诊断）；函数内联（`ArenaFunctionInline`，O2 fuel=4096、允许传递内联，Os/Oz 走尺寸策略；`ArenaInlineFuel.cj:81-89`）；闭包转换 + O2 早期 lambda 内联（`ArenaClosureConversion.InlineEarly`）；去虚化（`ArenaDevirtualization`，内联前后各一次，`closedWorld` 仅可执行文件为真）；标量替换/SROA（`ArenaScalarReplacement` + `ArenaEscapeAnalysis`，受 `SROA_OPT` 控制）；**尾递归转循环**（`ArenaTailRecursion`，仅覆盖窄子集：直接自递归、单返回槽/单 group、无 handler/嵌套 group/checked 算术、仅 ADD/MUL wrapping/BITAND/BITOR/BITXOR 累加模式）；`ArenaPruneUnusedStdInits`、`ArenaReplaceSrcCodeImportedVal`、`ArenaCFFIFuncWrapper` 等收尾。
2. Codegen 层 O2 特化（`packages/codegen`）：Linux x86_64 在 O2/O3 默认预特化 TypeInfo（`EmitPackageIR.cj:148` `EmitPrespecializedTypeInfos`）；`Option<Ref>` Niche 压缩、数组/Tuple/溢出/Rune 快速路径、sret 复用（tail-position sret 存储复用）；`EraseUselessIRs`（不可达块、无用 load/alloca、未用全局/函数/声明清理，`EraseUselessIRs.cj:25`）；`ColdRaiseOutliner`（O2+ 冷异常 raise 外提）；`LICMOptimizer`（O2+ 把循环内虚调用 `GetMethodOuterTI` 缓存提到 preheader，`LICMOptimizer.cj:19`）；O2/O3 前端循环 hint（`HintSingleUseStructReturns`、`HintColdExitDispatchers`，`EmitPackageIR.cj:321-324`）；`CHIRSplitter`（O2+ 大包切分并行）；`CallerLocalityFunctionOrder`（O2/O3 函数布局顺序）；`CGModule.Opt()` 调用 `EraseReplaceableAlloca`/不可达块删除/结构体引用字段 zero-init。
3. LLVM 23 `default<O2>` 标准管线 + 仓内 `llvm_passes/` / `cjcj-llvm` 专有 pass（v0.0.4 起仓颉 pass 主要在 `cjcj/llvm_passes/` 注册；下列保留原盘点清单，LLVM 23 新增/默认变化见 7.4；`PTO.LoopVectorization` 与 `PTO.SLPVectorization` 在优化级别 >1 开启）：标准 IPO/中端：AlwaysInliner、CGSCC/Module Inliner、FunctionAttrs、IPSCCP、CalledValuePropagation、GlobalOpt、GlobalDCE、DeadArgumentElimination、DeadStoreElimination、SROA/Promote、EarlyCSE+MemorySSA、SimplifyCFG、InstCombine/AggressiveInstCombine、Reassociate、GVN（或可选 NewGVN）、ADCE/DCE、CorrelatedValuePropagation、LICM/MemorySSA、LoopRotate、LoopDeletion、LoopIdiomRecognize、IndVarSimplify、LoopFullUnroll、LoopUnroll（partial/runtime）、LoopLoadElimination、SimpleLoopUnswitch、LoopDistribute（仅带 `llvm.loop.distribute` 元数据）、VectorCombine、**LoopVectorize**、**SLPVectorizer**、TailCallElim（自递归尾调用消除）、LoopSink、InstSimplify、DivRemPairs、SimplifyCFG、HotColdSplitting（若启用）等。Llvm 机器层：SelectionDAG 指令选择/合法化/DAG combine、`CodeGenLevelDefault(2)` 的 MachineScheduler 指令调度与重排、MachineLICM/MachineCSE/MachineSink/peephole/MachineCombiner（目标相关）、Greedy 寄存器分配、栈帧/ABI/重定位/对象输出。cjcj 专有 O2 pass：frontend `CJAllocationSizeCheck`、PromotePass、`CJIRVerifier`、`InsertCJTBAA`、`CJFillMetadata`、`CJTypeInfoContext`；pre-opt `CJRuntimeLowering`（O2 延迟 vtable func 到 post）、`CJStringLiteralOptPass`、`CJSimpleOpt`（及可选的 `CJBarrierSplit`）；O2 管线内 `CJDevirtualOpt`、`CJPartialEscapeAnalysisPass`（挂在 CGSCC/Module inliner/LTO 路径，前面插 SimplifyCFG/InstCombine/SCCP）、`CJAfterInlineSimpleOpt`、`CJFrontendLoopOptPass`、`CJLoopFloatOpt`，以及 7.4 列出的 `CJObjectReuseOpt`/`CJGenericIntrinsicOpt`/`CJSimpleRangeAnalysis`/`CJRSSCE`/`CJScalarizeGCPtrVectors`/`CJMergeKeyPass` 等；post-opt `CJExceptionTailOutline`、ManagedABIGateVerifier、`CJSpecificOpt`、`CJAnnotationOutline`、`CJInsertRemoveLocalFinalizer`、`PlaceSafepoints`、`CJBarrierOpt`、`CJRewriteStatepoint`；后端 `CJBarrierLowering`、`CJStackPointerInserter`、CJMetadata/stackmap 等。

**B. 当前没有做（或只在非默认/受限条件下做）的优化，以及新后端要求**

| 优化项 | 当前 cjcj O2 状态 | 缺口/限制 | 新后端落点 |
| --- | --- | --- | --- |
| 死代码消除 | 已有：CHIR DCE/无用函数/不可达块 + LLVM ADCE/DCE/GlobalDCE/SimplifyCFG + codegen EraseUselessIRs | 跨模块 DCE 需 LTO（默认无 LTO）；新后端需完整实现各层 | A3 基础（局部/CFG/ADCE），A5 全局 DCE/LTO |
| 小函数内联 | 已有：CHIR `ArenaFunctionInline`（O2 fuel 4096）+ LLVM CGSCC/Module Inliner + AlwaysInliner；支持部分 `available_externally` 导入函数；v0.0.4 另新增 CHIR `ArenaRecursiveBaseCase`（递归分治 base case 窄部分内联） | 无默认跨模块内联（依赖 LTO）；LLVM `PartialInliner` 仅 PGO/`-enable-partial-inlining` 触发；`ArenaFunctionInline` 受 fuel/模型限制；PGO 驱动内联未启用（默认 O2 无 profile） | A3 内联框架（阈值/递归/内联代价/属性/noinline/alwaysinline），A5 PGO+LTO 内联/partial inlining |
| 尾递归/尾调用 | 部分：CHIR `ArenaTailRecursion` 窄子集 + LLVM `TailCallElim`（自递归） | 无通用/跨函数尾调用消除，无互递归 TCO，无 `tail/musttail` 显式标记或保证（sret/EH/GC/异常边界下更保守）；`CodeGenBridge` 仅在 sret 复用场景识别 tail-position | A3 通用尾调用/尾递归框架（自递归→循环、已知尾调用→jmp/sibling call、ABI/EH/GC 安全判定、musttail/tail 属性支持），A5 PGO 热度/跨模块 |
| 循环展开 | 已有：LLVM `LoopFullUnroll`（函数简化/循环管线）+ `LoopUnroll`（partial/runtime，O2/O3 且 `PTO.LoopUnrolling`）；`LoopUnrollAndJam` 仅 `EnableUnrollAndJam`（默认关闭）；**v0.0.4 的 LLVM 23 已把 `LoopInterchange` 的 `EnableLoopInterchange` 默认设为 `true`（O2 默认运行；原 LLVM 15 盘点“默认关闭”已过时）** | 无 CHIR 层展开；unroll-and-jam 默认未启用；受 GC safepoint/屏障/边界检查影响；无基于 PGO 的展开决策 | A3 LoopInfo/SCEV/LoopUnroll（full/partial/runtime）+ LoopInterchange 复核；A5 可调 unroll-and-jam/PGO 展开决策 |
| 向量化 | 已有：LLVM `LoopVectorize` + `SLPVectorizer` + `VectorCombine`；`CJArrayFusionPass` 在向量化前运行（O2/O3，非 Oz） | 受 Cangjie 边界检查、GC statepoint/读屏障、别名信息、非连续访问限制；无面向数组的循环版本化/检查提升；无 Polly/多项式优化；无自动并行化 | A3/A5 必须实现 SCEV/LoopInfo/Alias/成本模型、LoopVectorize/SLP/VectorCombine、目标向量 lowering；A5 数组融合/版本化/边界检查消除联动；向量化基准门禁 |
| 指令重排/指令调度 | 完全依赖 LLVM：SelectionDAG 调度 + `CodeGenLevelDefault(2)` MachineScheduler + MachineLICM/CSE/Sink/Combiner/peephole | cjcj 自身无指令级调度、寄存器分配、ISel、peephole；LLVM 23 的默认调度策略/成本模型无法直接沿用（需重建并调优）；无 post-RA 定制调度论证 | A1 基础 ISel/RegAlloc/Frame/ELF；A2-A3 MachineScheduler + DAG 调度 + 基本 peephole/MachineCombiner/寄存器分配；A5 调度模型调优与基准对比 |
| 边界检查/溢出检查消除 | 部分：CHIR 值域分析/范围传播可证明 VArray/Array 越界及溢出不发生时删除检查（`ArenaRangePropagation`） | 不是通用 BCE：无循环版本化、无跨过程范围/别名证明、无针对向量化的 check hoisting/versioning；保守场景仍保留检查 | A3 保留范围传播 + 增加通用 BCE/检查外提接口（与 LoopInfo/SCEV 联动）；A5 循环版本化/向量化协同 |
| 逃逸分析/PEA/栈分配/标量替换 | 已有：CHIR `ArenaEscapeAnalysis`+`ArenaScalarReplacement`（SROA_OPT）+ LLVM `CJPartialEscapeAnalysisPass`（CGSCC/LTO）+ SROA/Promote | 按 `docs/UPSTREAM_LOCAL_MODE_AND_OPT_AUDIT.md:66-68`：缺少跨轮次 PEA（upstream `c942f652`）、缺少 finalizable 对象安全提升；CHIR 标量替换不拆宽记录；无完整过程间逃逸分析 | A3 基础 SROA/PEA/ScalarReplacement；A5 完整 PEA（含跨轮次、finalizable 守卫）、更完整过程间逃逸与栈/对象复用 |
| 去虚化/间接调用 | 部分：CHIR `ArenaDevirtualization`（O2，closed-world 主要覆盖可执行文件）+ LLVM `CJDevirtualOpt`（O2，模块内）；ICP 仅在 PGO 流程 | 开放世界/共享库/DSO 去虚化受限；WPD 仅 `--lto=thin --experimental-wpd`，且 `docs/design/thinlto_wpd_devirtualization.md:215-245` 记录驱动尚未传 whole-program visibility，端到端 WPD 未打通，full-LTO WPD 延后；无默认 PGO ICP | A3 模块内/CHIR 去虚化；A5 ThinLTO WPD（`!type`/`llvm.public.type.test`/visibility 贯通）+ PGO ICP + 完整 LTO/WPD |
| LTO/ThinLTO | 可选（`--lto=full/thin`），非默认；cjcj-llvm 已有 LTO 管线与 CJ pass 挂接 | 默认 O2 无跨模块内联/去虚化/全局 DCE；标准库/运行时默认非 LTO；新后端需自建 IR 序列化/摘要/导入/跨模块内联 | A5 ThinLTO/FullLTO、模块摘要、跨模块内联、WPD |
| PGO | 仅 `--pgo-instr-gen/use` 显式启用；cjcj 发版构建的 stage3 PGO 只用于编译器本身 | 用户程序默认 O2 无 PGO 内联/ICP/块布局/partial inlining；新后端需完整插桩/读取/使用 | A5 PGO gen/use + profile-driven inlining/ICP/layout 等 |
| 其他高级优化 | 无/依赖 LLVM：无 Polly/多面体优化、无自动并行化、无跨语言（Cangjie/C++/runtime）LTO、无自定义指令调度模型；`LoopFlatten`/`SimpleLoopUnswitch(non-trivial)` 仅 O3/选项；v0.0.4 已在 O2 `addO2Extras` 默认启用 `CJObjectReuseOpt`/`CJGenericIntrinsicOpt`/`CJSimpleRangeAnalysis`/`CJRSSCE`/`CJLoopFloatOpt`/`CJFrontendLoopOptPass`；另有 7.4 列出的新缺口 | 新后端按项目实际需要与性能门禁分阶段决定（Polly、并行化、跨语言 LTO 不在首批默认路径内）；7.4 增补项按 A3/A5/后续评估排期 | A5 评估并按性能门禁决定；不得降低基线 |

**C. 新后端优化交付顺序（与 A1–A5 对齐）与门禁**

- **A3（核心优化）必须首批落地**：SROA/Promote、InstCombine（含 Aggressive）、SimplifyCFG、EarlyCSE/GVN、Reassociate、SCCP/IPSCCP、ADCE/DCE、GlobalDCE（模块内）、DSE、LICM、LoopInfo/DomTree/LCAA、LoopRotate/Simplify/LoopDeletion、IndVarSimplify、LoopFullUnroll/partial LoopUnroll、LoopVectorize（基础版本）、SLPVectorizer/VectorCombine、Inliner（SoA CGSCC/Module 等价）、TailCallElim + CHIR 尾递归对齐、基础 MachineScheduler/RegAlloc/peephole、CHIR/LLVM 等价的 Cangjie 专有 pass（屏障/PEA/去虚化/元数据/异常/statepoint）。每一项必须有 IR/汇编测试与基准，并在 `--backend=cangjie` 下与 LLVM 对照；不达标不得成为默认。
- **A5（高级优化）**：ThinLTO/FullLTO + WPD、PGO + 间接调用提升/partial inlining、LoopUnrollAndJam/LoopInterchange（按收益开启）、更强的 BCE/循环版本化与向量化协同、完整 PEA（跨轮次、finalizable）、更多 Cangjie 专有优化（对象复用、范围分析、数组特化、循环浮点/前端循环优化等）；每项必须证明对生成的基准无回退（第 2A 节）。
- **优化质量的最低门槛**：至少必须提供可关闭/可调开关与统计（失败向量化/未内联原因报告），在相同 O2/O3 基准上达到当前 cjcj+LLVM 性能不劣化；若某优化首版不能达标，保留 LLVM 默认或降级退出，不以「功能已实现」替代性能门禁。

### 7.4 增补（2026-12-24 重扫）：cjcj v0.0.4 / LLVM 23 的变化与尚未覆盖的现代优化

#### 7.4.1 基线更新与已落地优化（以下不应再计为缺口）

当前扫描基线：cjcj HEAD `43fd593bc`（v0.0.4，2026-12-24），`cjcj-llvm` 固定提交 `4399077f05`（LLVM 23），`build/pins.json` 中运行时 pin 为 `0e8a152e67`（本文件运行时行数/分析基于 `e76fd7f` 快照）；仓颉专有 LLVM pass 已从 LLVM 源码树迁入仓内 `llvm_passes/`（约 4.9 万行，含 `CJAliasAnalysis`、`CJFunctionVarLifeTime`、`CJSimpleGraphColoring`、`CJObjectReuseOpt`、`CJGenericIntrinsicOpt`、`CJSimpleRangeAnalysis`、`CJRSSCE`、`CJLoopFloatOpt`、`CJFrontendLoopOpt`/`CJStringLiteralOptPass`、`CJPartialEscapeAnalysis`、`CJScalarizeGCPtrVectors`、`CJThreadSanitizer`、`CJBarrierOpt`、`CJBarrierSplit`、`CJRuntimeLowering`、`CJRewriteStatepoint`、`PlaceSafepoints` 等）。较 7.3 原盘点的变化：

- LLVM 23 `default<O2>` 默认开关变化：`LoopInterchange`（`EnableLoopInterchange=true`）、`DFAJumpThreading`、`ConstraintElimination` 默认开启；`LoopUnrollAndJam`、`LoopFusion`、`Attributor`、`GVNHoist`、`GVNSink`、`NewGVN`、`RunPartialInlining`、`IROutliner`、`UseLoopVersioningLICM`、`EnableHotColdSplit` 仍默认关闭（`LoopFlatten`/`NewGVN`/`HotColdSplitting` 已在 7.3 提过）。`LoopInterchange` 因此不再是缺口；7.3 中“默认关闭”的旧表述已按上文修正。
- cjcj 新落地：`CJScalarizeGCPtrVectors`（在向量化之后、statepoint 之前拆散被 SLP 打包的托管引用，保证 GC 根可见）；`CJMergeKeyPass`/`CJMergeKeyCleanupPass` + `CJNATIVEBackend.cj` 对 `cangjie-os`/`cangjie-oz` 传 `-enable-merge-functions` 实现 Os/Oz 函数合并（`MergeFunctions` 在 O2 仍关闭）；O2 `addO2Extras` 默认运行 `CJObjectReuseOpt`/`CJGenericIntrinsicOpt`/`CJSimpleRangeAnalysis`/`CJRSSCE`/`CJLoopFloatOpt`/`CJFrontendLoopOptPass`；新增 `PromoteCJFieldDerefPass`、`StripCJGCLoadMetadataPass`、`CJStringLiteralOptPass`（字符串字面量 CSE/去重）；CHIR 新增强化 `ArenaRecursiveBaseCase`（递归分治 base case 的窄部分内联）与 `ArenaPrivateFields`。
- WPD 更新：`--lto=thin --experimental-wpd` 已有 `HasClosedWPDInputs` 输入可见性检查并在 `ld.lld` 加载 pass plugin，但 `docs/design/thinlto_wpd_devirtualization.md` 仍记录开放项：自定义 `cangjie-lto-postlink` 仍需 ThinLTO import summary（跨模块调用可能仍为间接），full-LTO WPD 延后，外部共享库存在时不请求 whole-program visibility。
- 需要核实的接线：`CJAliasAnalysis` 已注册为 `cj-alias-analysis`，但当前 driver/`CJPipeline.cpp` 未见将其注入默认 `-aa-pipeline` 的路径，需确认是否只在手工 opt 参数下生效（列入 A3 检查项）。
- 旧文修正：`HotColdSplitting` 在 7.3 已提到但当前 LLVM 23 默认关闭且 driver 未传 `-hot-cold-split`（属于“提到但未启用”）；`partial inlining` 已有 CHIR `ArenaRecursiveBaseCase` 窄实现（LLVM `PartialInliner` 仍仅在 PGO/显式开关下）；`MergeFunctions`/`CJMergeKey` 已在 Os/Oz 实现；7.3 中的 `LLVM 15`、`bbce006d`、`CJArrayFusionPass`/`CJAfterInlineSimpleOpt` 等旧引用以 7.4.1 的当前结构为准（`CJArrayFusionPass` 本轮在仓内 `llvm_passes` 未检出，替换为 `CJScalarizeGCPtrVectors` 等新 pass）。

#### 7.4.2 既没有在 cjcj 实现/启用、7.3 及全文也没有提到的现代优化（本次增补清单）

| 类别 | 优化项 | 现状与说明 | 路线图落点（增补） |
| --- | --- | --- | --- |
| PGO / 后链接 / 学习型 | **AutoFDO / SamplePGO** | 基于硬件采样 profile（LLVM `SampleProfileLoader`）驱动内联/布局，无需插桩；cjcj 驱动仅 `--pgo-instr-gen/use`（插桩式），未提供 sample profile 路径；路线图只写 PGO gen/use | A5（PGO 增补） |
| PGO / 后链接 / 学习型 | **CSSPGO（context-sensitive PGO）** | LLVM 的 pseudo-probe/上下文敏感 profile（`-use-ctx-profile`）；cjcj 未实现未暴露 | A5 评估 |
| PGO / 后链接 / 学习型 | **MemProf（memory profile guided optimization）** | 内存分配热点引导的预取/布局/冷热拆分；LLVM 构建脚本虽列 `MEMPROF` 构建项，但 cjcj 驱动/管线未启用 | A5 评估 |
| PGO / 后链接 / 学习型 | **BOLT / Propeller** | 链接后按 profile 做函数/基本块重排、冷热拆分、代码对齐/大页布局；cjcj PGO 只作用于编译阶段，无 post-link 布局优化；路线图只提编译期 PGO 块布局 | 后续专项（后链接工具链） |
| PGO / 后链接 / 学习型 | **MLGO（机器学习引导优化）** | 用学习模型驱动内联、寄存器分配、指令调度（LLVM MLGO 框架）；cjcj/路线图未涉及 | 后续评估（需模型基础设施） |
| 循环/向量/内存层次 | **通用循环融合（LoopFusion / `LoopFusePass`）** | LLVM 23 有 `PTO.LoopFusion`（默认 false），cjcj 未启用；路线图只有 `CJArrayFusionPass`/数组融合，没有一般相邻循环融合（Polly/多面体已提，不计入） | A5 按基准评估 |
| 循环/向量/内存层次 | **软件流水 / 模调度（Software Pipelining / Modulo Scheduling）** | LLVM `MachinePipeliner` 一类跨迭代重叠；cjcj 未启用、路线图未提 | A5/后端调度研究 |
| 循环/向量/内存层次 | **外层循环 / 循环嵌套向量化** | LLVM VPlan outer-loop 向量化路径默认关闭，cjcj 未开启；目前只有内层 LoopVectorize/SLP；路线图未提 | A5 评估 |
| 循环/向量/内存层次 | **循环数据预取（LoopDataPrefetch / 软件预取策略）** | LLVM 23 默认 O2 管线与 cjcj 均未启用；路线图 6.1 的 raw `prefetch` 内建不是循环数据预取优化 | A5 按目标评估 |
| 循环/向量/内存层次 | **SVE/SVE2 可伸缩向量专项优化（边界项）** | LLVM 后端在 `--target-cpu=a64fx/neoverse-v1` 等目标上具备 SVE 代码生成，cjcj 没有 SVE/SVE2 向量化成本模型、测试与路线图条目 | A5/目标矩阵（可选） |
| 过程间/分析 | **Attributor** | LLVM 过程间属性与内存效应推理（noalias/nonnull/dereferenceable/returned/willreturn 等），LLVM 23 `attributor-enable` 默认 none，cjcj 未开启；路线图只提常规 FunctionAttrs/IPSCCP/PEA | A5 评估 |
| 过程间/分析 | **IPRA（过程间寄存器分配）** | LLVM 有实验性 IPRA 框架；cjcj 未启用、路线图只提一般寄存器分配 | A5/后端 RA 扩展 |
| 过程间/分析 | **GVNHoist / GVNSink / IROutliner / LoopVersioningLICM** | LLVM 23 默认关闭的可选高阶优化，cjcj 未启用、路线图未提（收益需逐项评估） | A5 按基准评估 |
| 机器级（自举后端） | **shrink-wrapping、MachineBlockPlacement/tail duplication、if-conversion/predication、栈槽着色/rematerialization、machine outliner、branch relaxation、post-RA scheduling、目标 peephole（x86 macro-fusion/寻址折叠、AArch64 ldp/stp 配对等）** | 当前由 LLVM 提供（不是今天的线上性能缺口），但 cjcj 无自有实现，且 7.2 的 A3/A5 计划未列；换成自举后端后会立即暴露 | 自举后端 A1–A3 基础，A5 质量调优 |
| Cangjie 语言/运行时特有 | **`synchronized` 锁消除 / 锁粗化 / 逃逸锁消除** | Cangjie 有 `synchronized(lock)` 表达式（`std.sync.Lock` 接口），cjcj 未做基于逃逸分析/内联证明的锁消除/粗化；路线图全文未提；需保守处理异常解锁、可重入、跨线程发布 | A5 原型 + 基准（保守开关） |
| Cangjie 语言/运行时特有 | **字符串拼接/插值链融合、StringBuilder 逃逸/标量替换、静态折叠** | 当前只有 `CJStringLiteralOptPass` 做字符串字面量 CSE/去重，未见拼接/插值链融合、StringBuilder 逃逸消除或静态拼接 pass；路线图未提（仅零拷贝库快路径与本文字面量优化） | A5 评估（先审计 sema/desugar 已有行为） |
| Cangjie 语言/运行时特有 | **GC 栈槽精确清零消除（GC-slot-aware stack zeroing elimination）** | `docs/UPSTREAM_LOCAL_MODE_AND_OPT_AUDIT.md:71` 指出 `CJGCLiveAnalysis.cpp` 仍用整 alloca/后支配判断，缺 upstream `c942f652` 的按槽覆盖检查后删除初始化；7.3 只提跨轮次 PEA/finalizable，未提此项 | A3（与 PEA/statepoint 联动） |

#### 7.4.3 不计入“未提”清单的项（避免重复）

Polly/多面体循环优化（含 tiling/skewing 等交换/分块变换）、自动并行化、跨语言（Cangjie/C++/runtime）LTO、`LoopUnrollAndJam`、`LoopFlatten`、`SimpleLoopUnswitch(non-trivial)`、`NewGVN`、`HotColdSplitting`、partial inlining、`LoopInterchange`、`MergeFunctions`（Os/Oz 已实现）等已在 7.3 或 7.4.1 提及；其中 `HotColdSplitting` 提到但当前默认未启用，属于“提了但未做”，不在本清单重复。软件循环预取只算“循环数据预取”，不要与 6.1 的 raw `prefetch` 内建混淆。

#### 7.4.4 增量排期与验收（并入 A3/A5/后续）

- **A3 增补（M6 前，必须与核心优化同批对齐）**：① 核实并把 `CJAliasAnalysis` 接入默认 AA pipeline（若带来可测收益）；② 实现 GC-slot-aware stack zeroing elimination（补上 audit 所指 upstream 缺口，并用 statepoint/GC 压力与堆遍历验证）；③ 把 7.4.2 中“机器级（自举后端）”清单纳入 A3 基础 pass（先 shrink-wrapping、MachineBlockPlacement/tail duplication、if-conversion/predication、栈槽着色/rematerialization、branch relaxation、post-RA 调度；machine outliner 与目标 peephole 放 A5）；④ 评估 GVNHoist/GVNSink/IROutliner/LoopVersioningLICM，按基准收益决定是否加入默认 O2（每项必须有独立开关与无回退证明）。
- **A5 增补（M7/后续）**：Attributor、LoopFusion、outer-loop 向量化、循环数据预取、SVE/SVE2 目标专项（按目标矩阵）、IPRA、AutoFDO/SamplePGO、CSSPGO、MemProf、BOLT/Propeller（post-link 工具链）、MLGO（模型基础设施）、`synchronized` 锁消除原型、字符串拼接/插值链融合。各项先以默认关闭开关实现，按第 2A 节性能不劣化门禁（吞吐、延迟、停顿、编译时间、RSS、产物体积）与基准收益决定是否进入默认；BOLT/Propeller、MLGO、SVE、outer-loop 向量化等长周期项标记为后续评估，不影响核心自举交付。
- **统一验收**：每项必须有正确性/负向测试、IR 或反汇编对照、微基准 + 端到端基准、内存/编译时间影响评估；不得以“功能已实现”替代性能门禁，不达标保留 LLVM/旧路径或放弃该优化进入默认。上述清单可直接映射到 M6（A3–A4）与 M7（A5–A6）验收项，不改变第 2A 节第一要求。

## 8. 阶段 4：轨道 C——无 GC 仓颉重写运行时（非 GC 部分）

### 8.1 边界与规模

保留：`runtime/src/arch`/`rt0`/平台 `os`/`Signal` 的汇编与启动桩、极少量原子/寄存器/futex 内联 helper（约 2 万行 `.S` 与 Layer0 平台 C/C++，冻结）。重写：C++/头文件主体约 13.76 万行（不含 ZGC 4.12 万行约 9.6 万行），按无 GC 仓颉手写容器/内存管理系数 0.9–1.3× 估算，全部运行时 C++ 逻辑对应约 **12–18 万行仓颉**（含已有 `cjcj_runtime` 1.4 万行，新增约 11–17 万），其中 ZGC 约 5–7 万行；Layer0 约 2 万行 `.S` 保留。**这些行数只是工作量估算与目标上限，不是验收 KPI**：按第 2A.2 节，若某模块仓颉实现无法达到不劣于基线，保留其 C++/Layer0 实现（登记豁免），默认切换范围相应缩小；不以凑够仓颉行数牺牲性能。

### 8.2 通用改写 SOP（每个模块重复执行）

1. **清点 oracle**：列出 C++ 源文件/函数/全局/类型、导出符号、依赖的 ABI 与线程/信号上下文，写进模块清单；同步把该模块的热点函数/路径加入微基准与性能签名。2. **冻结 ABI**：为模块的 `@C struct`/函数声明写出布局与调用约定（`static_assert` 偏移、`@C`、`@When` 平台条件），与官方头文件逐字段对齐（现有 `rt.runtime` 的 `HeapParam` 等是范例）。3. **实现 noheap 包**：只使用 `CPointer`/`VArray<UInt8, $N>`/`@C`/`foreign`/内建；手写 intrusive list/queue/位图/页表；字符串/日志用静态字节数组；无托管分配、无闭包、无 `ThrowException`；数据结构/字段顺序/对齐保持与 oracle 相同。4. **编译**：`--dialect=noheap -O2 --int-overflow wrapping`（新模式下为默认参数）；检查 `nm -u` 仅有允许符号，IR/对象中无 `CJ_MCC_New/Write/Throw`、`llvm.cj.alloca.generic`、`std.core.String/Array`、`ArrayList/HashMap/closure`；检查汇编无额外函数调用/检查/栈帧/状态点。5. **混合链接**：用 `build/link_hybrid.py` 或新链接器白名单替换官方对应对象，运行 `symcheck` 符号集一致；无冲突前先在测试夹具中 `--inject`。6. **对拍 + 性能门禁**：调用 C++ oracle 与仓颉实现同输入对比（字节级/返回值/副作用/并发压力），接入现有 parity 套件与 114 例差分；同时按第 2A.3 节 P2/第 2A.4 节做微基准 + 端到端 + 尾部停顿 A/B，只有当所有受影响指标不劣于基线（噪声内）才允许把该模块设为默认；任一指标回退则该模块仍走 oracle/桥接，仓颉版本留 flag 并进入优化或豁免流程。7. **退桥**：删除或替换对应 `CJRT_*` bridge；每次只迁一个模块，保留 feature flag 回退；性能未过门禁前不得删除 C++ 路径。

### 8.3 分模块顺序

- **R1 基础与数据模型**：`rt.base`（日志/panic/路径/原子薄封装）、`rt.common`（`TypeDef`、`StateWord`、`ThreadLocal`、`StackType`、`Register`、`MemCommon`、`PagePool` 等；`cjcj_runtime` 已有 1,718 行与 noheap 探针）、`rt.objectmodel`（`BaseObject`、`Field`、`RefField`、`GCTib`）、`rt.stackmap`（栈图解码；先解除对 C++ `CJRT_StackMapDecode` 依赖）、`rt.exception`（EH 表解析，实际栈展开/恢复仍走 Layer0 asm）、`rt.demangle`（已有 3.5k 行）、`Inspector`（堆快照/统计，可用仓颉写但需与堆遍历接口对齐）、`Loader` 元数据解析（ELF/Mach-O/COFF 解析可仓颉化，动态加载/重定位保留 OS 层）。
- **R2 并发与运行机制**：`rt.heap.allocator`（移交分配器/页池/region 元数据，原子操作改用新内建；当前 `AllocBuffer` 依赖 5 个 `CJRT_AllocBuffer*` bridge 需正被替换）、`rt.sync`（Futex/mutex/原子原语薄层，实际 futex 仍可走 Layer0 asm/C，但必须是内联友好接口）、`rt.sched`（`CJThread` 调度器数据结构、Processor/Schmon/Timer/List/Semaphore 用仓颉，上下文切换/栈增长/抢占 stub 仍为 Layer0 `.S`）、`rt.exception` 运行时辅助、`rt.runtime`/`rt.abi`（参数结构、导出的 `MRT_*`/`CJ_MRT_*`/C 入口，保留兼容别名）、`Interpreter` 辅助与 `Concurrency` 模型薄层（若保留）。
- **R3 `rt.sync`/锁/线程原语的性能闭环**：把 `CJRT_PagePoolMutex*`、CAS、futex 路径改成编译器原子内建或可内联 asm；提供与 C++ `std::atomic`/`pthread_mutex` 的微基准对比；这是运行时热路径能否同性能的关键检查点。
- **R4 全量对拍与切换**：按平台逐级启用（先 Linux x86_64，再 Linux aarch64，再 macOS arm64/x64、Windows x64，最后 iOS/Android/OHOS 等交叉目标；`rt0` 已是 8 变体平台层）。每平台执行：现有 114 差分、runtime 单测、GC unit、并发/弱引用/finalizer/异常/加载器压力、编译自举烟测，以及**同平台性能基线对比（第 2A.4 节全部门禁；任何指标回退则不得切换该平台/该模块，保持官方 runtime 为默认）**。全量通过后把默认链接从官方 runtime 切到 `cjcj-cangjie-runtime`（仓颉实现），保留官方 runtime 作为 `--runtime=official` 回退。

## 9. 阶段 5：轨道 C（续）——用无 GC 仓颉重写 ZGC 算法

ZGC 是最大单块（C++ 41,241 行，预计仓颉 5–7 万行）。改写顺序按依赖与风险从「纯算法/数据」到「线程/屏障/根处理」：

- **Z0 地址与颜色**：`zAddress`/`zAddress.inline`（指针染色、metadata bits、good/bad mask、`zpointer` 映射），与对象模型 `RefField`/`TypeDef` 对齐；建立与 C++ 版本逐位对拍的单元测试（纯计算，最易先完成）。
- **Z1 基础内存与统计**：`zStat`（无锁/低开销统计，注意不能引入分配）、`zVerify` 部分校验、`zUtils`/`zCPU`/`zErrno`/`zGlobals`；验证编译产物无托管边。
- **Z2 页与内存管理**：`zPageAllocator`、`zPage`、`zPageTable`、`zPhysicalMemoryBacking_*`/`zPhysicalMemoryManager`、`zVirtualMemoryManager`、`zMapper_*`、`zLargePages`、`zNUMA`、`zUncommitter`、`zMappedCache`；大量 `mmap/mremap/memfd/madvise/prctl` 通过 `foreign`，原子/映射表用新内建；此块直接决定 RSS/提交延迟，需要性能基准对拍。
- **Z3 屏障与访问**：`zBarrier`（load/mark/store good/bad 路径、自愈 CAS）、`zBarrierSet`、`accessBarrierSupport`、`zUncoloredRoot`、`zStoreBarrierBuffer`、`zRememberedSet`、`zRemembered`、`zStackWatermark` 与 `zThreadLocalData`；注意屏障快路径在应用代码里由 LLVM 降级生成，运行时侧重写的是慢路径与协议；需保证内存序与 C++ 逐条一致（用 TSAN/lock-free 模型与并发压力验证）。
- **Z4 标记与引用**：`zMark`、`zMarkStack`、`zMarkingSMR`、`zMarkCache`、`zMarkPartialArray`、`zGCLiveAnalysis` 相关的辅助结构、`zWeakRootsProcessor`、`zReferenceProcessor`（注意当前 `SOFT/PHANTOM` 未支持，保持现状并明确矩阵）、`zResurrection`；与运行时栈扫描/根枚举接口联调（栈扫描通过 `zStackWatermark`、`zRootsIterator` 与 Cangjie `StackMap`）。
- **Z5 分代与搬移**：`zGeneration`（Young/Old、minor/major、SATB/store barrier/remembered set 翻转）、`zRelocate`、`zForwarding`/`zForwardingTable`/`zForwardingAllocator`、`zRelocationSet`/`zRelocationSetSelector`、`zPageAge`；并发搬移/转发的原子与锁（对象转发锁、自旋）必须有与 C++ 相同的内存序与退让策略。
- **Z6 驱动与收集器**：`zDirector`（分配速率/pacing/soft max/THP 等启发式）、`zDriver`/`zDriverPort`、`zHeuristics`、`zGCIdPrinter`、`zAbort`/`zBreakpoint`、`zThread`/`workers`/`concurrentGCThread`/`zWorkers`/`zTaskQueue`/`zTaskTerminator`/`zRuntimeWorkers`、`zHeap`/`zCollectedHeap`/`zObjectAllocator`/`zObjArrayAllocator`/`zAllocationFlags`/`zThreadLocalAllocBuffer`/`zTLABUsage`；把 VM_ZOperation 的停顿点（Mark Start/Mark End/Relocate Start）对接运行时 `VMThread`/`MutatorManager` 的 `StopTheWorld`（现有 C++ 版实现可直接对照，保留其停顿模型）。
- **Z7 GC 测试与性能**：接入 `runtime/tests/gc_unit`（含 `ZGC_TEST_TRIAGE.md` 场景、弱引用、finalizer、并发标记/搬移、OOM/分配失败、分代晋升、THP/内存返回、多平台）、现有 `tests` 差分、`check_gc_phase_names.py` 等；性能指标：GC 停顿分布（P50/P99/max）、Mutator 吞吐、RSS/commit/uncommit、分配快路径延迟、启动时间；**第一要求适用：所有 ZGC 子模块默认切换前必须在同机同负载下不劣于 C++ ZGC 基线——STW pause 的 P50/P99/max 与 Allocation Stall 不得更高、STW 次数不得增加、mark/relocate 吞吐与 mutator 吞吐不得更低、RSS/commit/启动时间不得更高（按第 2A.4 节统计门禁）；不接受「先退化、后优化」进默认路径。** 持续做 `perf`/flamegraph 与反汇编对照；先以 A/B 方式在每个 ZGC 子模块上验证。若某小块（如信号/栈切换/极热原子、转发锁）证明仓颉实现无法达标，按第 2A.2 节保留其 C/asm/Layer0 或内建实现并登记豁免，但默认路径性能不得低于基线。

退出条件：ZGC 全部可仓颉化的子模块在默认关闭的 flag 后完成并逐一通过功能/并发压力/性能门禁；在 Linux x86_64 先通过全部 gc/runtime/difftest/并发压力测试；`nm` 无托管边；**默认切换前全部 ZGC 性能指标不劣于 C++ ZGC 基线（第 2A.4 节）**；保留的 asm/Layer0/helper 已登记并复核；再复制到其余平台（各平台分别以同平台基线验收）。

## 10. 阶段 6：联合自举、切换与发布

依赖汇合顺序：阶段 1–2（B）→ 阶段 4/5（C）可在现有 LLVM 后端上先完成；阶段 3（A）与 C 并行；最终形成以下自举闭环：

1. **Stage 0（oracle）**：官方/现有 `cjcj`（LLVM 后端 + 官方 C++ 运行时）构建新运行时（仓颉 noheap）与新编译器。基线二进制/日志与性能签名冻结。
2. **Stage 1**：现有编译器（`--backend=llvm`）编译 `--backend=cangjie` 的编译器，链接仓颉运行时（仍有 Layer0 与官方 oracle 可切换）；在 Linux x86_64 跑全套测试与基线性能对比（此阶段 `--backend=cangjie` 仍非默认，性能不达标不得切默认）。3. **Stage 2**：Stage 1（仓颉后端）编译 Stage 2 编译器，链接仓颉运行时；Stage 2 编译标准库/自身；对比 Stage 1/2 产物与行为并通过全部功能门禁，同时做编译器编译速度/内存/产物体积对比（不达标则保持 LLVM 默认或仅实验开关）。4. **Stage 3**：仅当第 2A.4 节全部性能门禁（运行时/GC 停顿、吞吐、RSS；编译器编译速度、生成程序性能、产物体积）在对应平台同机对比通过后，才用 Stage 2 编译最终 SDK（5 平台矩阵）、把默认链接/默认后端切到仓颉实现并删除默认 C++ 运行时 bridge（保留 Layer0）；任一平台/指标未通过则该平台/模块保持 oracle（`--backend=llvm`/`--runtime=official` 仅作可选对照与回退）。5. **发布门禁重定义**：`bcgate` 改为历史/可选；新增 `managed_edges=0`（全部运行时包）、ABI symbol/offset 检查、difftest 语义差分、runtime/gc 压力、**第 2A.4 节性能不劣化门禁（硬性，任何默认路径回退即阻断发布）**、平台矩阵冒烟；发布元数据记录编译器/runtime/LLVM 来源 SHA 与基线性能报告。

## 11. 总路线图与里程碑

| 阶段 | 轨道 | 主要交付 | 大致周期* | 退出/验收标准（含第一要求性能门禁） |
| --- | --- | --- | --- | --- |
| M0 | B 基础 | 基线报告、**性能基线/噪声带与三类负载**、ABI 契约、门禁框架、回退开关、豁免清单模板 | 2–4 周 | 现有门禁可复现；接口清单冻结；基线二进制/日志与性能签名入库，CI 性能作业可用 |
| M1 | B1 | noheap 受限方言、注解/检查器、noheap 编译模式、静态初始化约束 | 2–4 个月 | `cjcj_runtime` 现有模块全部通过 noheap 检查；负例全拦截；托管代码 bcgate/性能无回归 |
| M2 | B2 | 原子/内存序/fence、栈/寄存器内建、`@C`/ABI、no-stack-check/no-safepoint/no-barrier 代码生成、freestanding、跨语言内联 | 3–5 个月 | 原子/栈扫描/屏障汇编快照与微基准不劣于 C++ 基线；30 个 `CJRT_*` bridge 中低层项可替换且不退化 |
| M3 | A1–A2 | 自有 IR+构建器、x86_64 Linux 后端、GC statepoint/stackmap/EH/ABI；stage2 自编译 | 6–12 个月 | 新后端编译的 stage2 自编译成功，行为/difftest/GC 测试通过；**仅为 `--backend=cangjie` 实验路径，默认仍 LLVM；已产出性能对照报告** |
| M4 | C R1–R2 | 非 GC 运行时主体（common/base/objectmodel/stackmap/exception/demangle/allocator/sched/loader）仓颉化，混合链接逐模块替换 | 6–12 个月 | 各模块 parity/差分通过；**每个默认替换模块通过第 2A.4 节微基准/端到端/尾部停顿门禁（不劣于基线）**；Linux x86_64 可切仓颉运行时（ZGC 除外），未达标模块保留 oracle/豁免 |
| M5 | C Z0–Z6 | ZGC 全量仓颉化（地址/屏障/页/标记/分代/搬移/驱动/统计） | 6–12 个月 | GC 全测试与压力测试通过；**GC pause P50/P99/max、Allocation Stall、cycle、吞吐、RSS/启动时间均不劣于基线（第 2A.4 节）**；保留项登记豁免 |
| M6 | A3–A4 | 核心优化+仓颉专有 pass（含 7.4.4 A3 增补：CJAliasAnalysis 接线、GC-slot-aware zeroing、自举后端机器级基础 pass 等）；AArch64/Mach-O/COFF/调试信息；5 平台 SDK | 6–12 个月 | 5 平台 SDK 由仓颉后端构建；测试通过；**生成程序性能、编译速度、产物体积不劣于同平台 cjcj+LLVM 基线后方可改默认后端** |
| M7 | A5–A6 + B/C 收敛 | LTO/WPD/PGO/sanitizer/覆盖率/向量化；7.4.4 A5 增补项（Attributor/LoopFusion/outer-loop 向量化/AutoFDO/SamplePGO/CSSPGO/MemProf/IPRA/BOLT/Propeller/MLGO 等，按收益门禁决定）；联合自举 stage3；移除默认 C++/LLVM 依赖 | 6–12 个月+ | 无 LLVM 后端/无 C++ 运行时（Layer0 除外）自举；**发布前全量性能门禁通过（见第 2A.4 节），任何默认路径回退即阻断** |

\* 周期为并行工作线下的粗略量级（以有经验的编译器/运行时团队计，含验证；不含长期性能调优）。代码量参考：编译器后端 MVP 6–10 万行、生产子集 17–25 万行、全特性 30–40 万行仓颉；运行时 C++ 主体仓颉化 12–18 万行（其中 ZGC 5–7 万行）；汇编 Layer0 约 2 万行保留；编译器特性改造数千至一万余行。**代码量为估算上限，非验收 KPI；第 2A 节性能不劣化是第一要求，若某模块/后端无法达标则保留 oracle/Layer0 或延期该能力默认启用，绝不降低基线路径性能。** 三条轨道可并行：B 先行为 A/C 铺路；A 与 C 互不阻塞（C 先在 LLVM 后端上完成验证）；M3 之后 A 可独立推进优化与多平台。

## 12. 风险、回退与度量

风险零（最高优先级）：**默认路径性能回退**（任何编译器/运行时/GC 改动使基线指标变差，或让托管代码/运行时热路径出现额外检查、调用、锁、状态点、FFI 开销）。缓解：第 2A 节基线冻结 + 每 PR/每模块 A/B 性能门禁 + 汇编快照对比 + ABBA 统计 + 默认关闭 flag；任何回退立即保持 oracle 实现并记录豁免，绝不允许进入默认路径。风险一：编译器契约漏检（隐式分配/写屏障/异常边/托管 safepoint 泄漏到运行时）。缓解：多层检查（语法/语义/CHIR 闭包/LLVM IR/对象符号/链接后符号），fail-closed，门禁纳入 CI；每个模块有正反测试。风险二：性能回退（尤其 CAS/内存序/FFI 调用、屏障慢路径、栈扫描）。缓解：先测微基准再改模块；热点白名单与内建化；保留 C/asm helper 的权利；性能门禁按模块/负载记录；每步 profile。风险三：ZGC 并发正确性（内存序、转发锁、弱引用/finalizer、分代 remembered set、停顿模型）。缓解：与 C++ oracle 同输入对拍、TSAN/HWASAN、gc_unit/压力、锁序/内存序文档化；先在非生产开关下运行。风险四：后端自举长尾（优化质量、调试信息、sanitizer/LTO、ABI 细节）。缓解：分档交付（MVP→生产→全特性），保留 LLVM 后端开关作为 oracle/回退，不把 bcgate 字节一致作为新后端硬门禁，改用语义/行为/性能门禁。风险五：Layer0 多平台汇编维护（8 变体）。缓解：冻结官方 `rt0` 版本、只通过极窄接口与仓颉层交互，变更需平台矩阵验证。风险六：自举鸡生蛋导致的工具链锁死。缓解：stage0/1/2/3 分级构建、固定官方 SDK 作为 bootstrap、发布可追溯 SHA。

度量与门禁清单（建议）：**第 2A.4 节性能不劣化门禁（默认路径的硬性否决项）**；`managed_edges=0`（全部运行时 noheap 模块，`nm -u` 无 `CJ_MCC_New/Write/Throw`）；IR/对象无 `llvm.cj.alloca.generic`、`RawArrayAllocate`、`std.core.String/Array`、`ArrayList`、`HashMap`、闭包、`ThrowException`（禁用模式表）；ABI 布局/符号集合（`symcheck` 2692/2695 口径或等价）一致；行为差分（114 例 + 结构化语料 + runtime/gc parity）；GC 压力测试（gc_unit、弱引用、finalizer、并发/分代/OOM/THP）；性能基线（编译速度、编译器 RSS、生成程序性能、产物体积、运行时吞吐、GC P50/P99/max pause、Allocation Stall、cycle 时间、RSS/commit/uncommit、启动时间）；多平台 SDK 构建与冒烟；每次切换可一键回退。

## 13. 结论

路线可概括为「**以性能不劣于当前 cjcj + 仿 ZGC 运行时基线为第一要求，先改编译器契约与内建，再并行做后端自举与运行时/GC 仓颉化，最后联合自举切换**」。第 2A 节定义了基线冻结、ABBA 统计、噪声带、硬门禁与豁免规则：默认路径只有「不劣于基线（吞吐/停顿/内存/编译速度/产物体积逐项通过）」才能切换；慢于基线的实现只能留在默认关闭的实验开关或放弃仓颉化（保留 C++/asm/Layer0/编译器内建）。编译器侧必须从「只服务托管程序」升级为「同时服务托管程序与无 GC 受限方言的运行时」，提供可判定的 noheap/无屏障/无 safepoint/无检查契约、原子与内存序内建、寄存器/栈内建、`@C` ABI 与 freestanding 编译环境；这是运行时（尤其 ZGC 的屏障、标记、搬移、页管理）脱离 C++ 的前置条件。后端自举按 tier 交付（6–10 万→17–25 万→30–40 万行仓颉），运行时主体按 12–18 万行仓颉（ZGC 5–7 万行）+ 约 2 万行冻结汇编 Layer0 估算；这些代码量是上限目标而非验收 KPI，最终以性能门禁与正确性门禁决定默认切换范围。Go 1.4→1.5 已证明「运行时与 GC 不用 C/C++、只保留少量汇编」可行；cjcj_runtime 已证明受限方言 + 混合链接可增量落地；ZGC 的并发搬移比 Go 的并发标记-清除更复杂，但只要坚持契约门禁、oracle 对拍与「性能不劣化」第一要求，技术上具备可行性，工程上必须按上述阶段分步推进、随时可回退。
