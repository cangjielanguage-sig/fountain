# 用仓颉实现 cjcj 编译器后端替代 LLVM 的代码量评估

## 摘要

结论先行：这是「重做一个覆盖现代化优化编译器大部分功能的 LLVM 子集」，不是写一个精简汇编器。按本项目（cjcj 及其固定版本 cjcj-llvm）实际用到的特性，分三档估算：**最小可自举原型（仅 x86_64 Linux、O0/少量优化、保留 GC/异常/ABI、无调试/LTO/PGO/清理器/向量化）约 6–10 万行仓颉代码；能支撑当前发布矩阵的可用子集（x86_64+AArch64、ELF/Mach-O/COFF、O2/O3 核心优化、仓颉专有 pass、GC/异常/栈图、调试信息，不含 LTO/PGO/清理器/向量化）约 17–25 万行；把本项目用到的 LLVM 特性都覆盖（含 ThinLTO/WPD、PGO、ASan/TSan/HWASan、覆盖率、循环/SLP 向量化和完整 O2/O3 优化）约 30–40 万行。**这些数字是工程估算，误差 ±30%–50%。更大的难点不是代码量，而是与 LLVM 的优化质量、ABI 细节和现有字节一致性门禁（bcgate）的兼容。

## 一、边界与口径

先明确「替代 LLVM」替换的是什么。cjcj 的编译器前端已经用仓颉实现：非测试代码共 **341,795 行**（`sema` 107,957、`chir` 61,621、`codegen` 37,709、`ast` 24,910、`parse` 18,378 等）。其中 `packages/codegen` 的 37,709 行负责 CHIR→LLVM IR 的降级，它通过 `runtime_shim/cjselfhost_llvmshim.cpp`（1,162 行 C++）和 `cjc_llvm_backend.cpp`（512 行 C++）调用约 700 个 LLVM API 符号；生成的 IR 再交给 `default<O0..O3/Os/Oz>` 优化管线与 LLVM 目标后端。因此本次估算的范围是：**新的 IR 基础设施 + 中端优化 + 目标指令选择/寄存器分配/帧与 ABI + 目标对象文件生成（ELF/Mach-O/COFF）**。默认保留系统/自带链接器（`ld.lld`、`ld`、`llvm-ar`）和现有运行时/标准库；不重复实现已有的前端解析、语义分析、CHIR 和前端 codegen 逻辑（但需要一个适配层把现有 codegen 从 LLVM C API 接到新 IR 上）。「代码量」指仓颉非测试源码行数（含注释和空行，与仓库现有统计口径一致）；若用去注释/空行的有效代码计，约为其 70%–80%。

## 二、本项目实际用到的 LLVM 特性盘点

从源码和固定依赖看，这不是一个小集合：

目标与平台方面，`README.md` 的发布矩阵是 5 个原生平台：Linux x64、Linux aarch64、macOS arm64、macOS x64、Windows x64；架构为 x86_64 与 AArch64 两种，对象格式为 ELF、Mach-O、COFF 三种；交叉编译变体还涉及 Android、OHOS、iOS 与 wasm（`packages/option/src/BackendConfig.cj` 已包含 wasm 选项与特性串）。优化等级完整支持 O0/O1/O2/O3/Os/Oz，默认管线为 `default<O2>`，并按需追加 `insert-gcov-profiling`、`asan-module`、`tsan`、`hwasan`（`BackendConfig.cj:50-103`、`ToolOptions.cj:47-54`）；驱动还实现了 `--lto=full/thin`、`--experimental-wpd`（Requires thin LTO）、`--pgo-instr-gen/use`、`--coverage`、`--sanitize=address/thread/hwaddress`（`packages/option/src/Option.cj:392-459,1412-1583`）。

IR、intrinsic 与元数据方面，`packages/codegen` 与 `packages/chir` 中出现的 `llvm.*` 名称归一化后约 **132 个**，其中约 **85 个是 `llvm.cj.*` 仓颉专有 intrinsic**（如 `llvm.cj.gcread.ref`、`llvm.cj.gcwrite.ref`、`llvm.cj.gcwrite.struct`、`llvm.cj.malloc.object`、`llvm.cj.malloc.local.object`、`llvm.cj.gc.statepoint`、`llvm.cj.gc.relocate.p1`、`llvm.cj.throw.exception`、`llvm.cj.get.vtable.func`、`llvm.cj.get.mtype.func` 等），其余约 40 余个为标准 LLVM intrinsic/元数据（`llvm.memcpy/memmove/memset`、`llvm.lifetime.*`、`llvm.sadd/ssub.with.overflow`、`llvm.ctpop/cttz`、`llvm.exp/log/pow/sin/cos/sqrt/fabs/floor/ceil/round`、`llvm.fptosi/fptoui.sat`、`llvm.ptr.annotation`、`llvm.public.type.test`、`llvm.assume`、`llvm.dbg.*`、`llvm.used`、`llvm.global_ctors`、`llvm.gcov` 等）；另有 `!AggType`、`!MallocType`、`!TrustedSize`、`!type`、`!vcall_visibility`、`!CJ.WPD`、`!cj.*` 等自定义元数据与 `gc "cangjie"`、`CangjieGC` 调用约定、sret/varargs/聚合体 ABI、异常 landingpad/invoke、精确 GC statepoint/stackmap 与自定义栈图段。

Cangjie 专有的 LLVM 中后端改造规模也可量化。`cjcj-llvm`（`build/pins.json` 固定为 `bbce006d...`）在 `llvm/lib/Transforms/Scalar` 有 22 个 `CJ*.cpp`（约 1.12 MB），`llvm/lib/Transforms/IPO` 有 `CJPartialEscapeAnalysis.cpp`（142 KB），`llvm/lib/CodeGen` 有 `CJBarrierLowering.cpp`、`CJStackPointerInserter.cpp`、`CJMetadata.cpp`（约 305 KB），`llvm/lib/IR` 有 `CJIntrinsics.cpp`、`CJStructTypeGCInfo.cpp`（约 31 KB），加头文件合计约 1.67 MB。抽测 `CJBarrierLowering.cpp` 为 191,074 字节 / 4,695 行（约 40.7 字节/行），折算约 **4.1 万行** C++ 专有代码；按仓颉表达力折算，重写这些行为约需 **4.5–6 万行**仓颉代码。这还未计入散布在 LLVM 上游文件中的修改（`PassBuilder.cpp` 的 `addCangjiePreOptPasses/addCangjiePostOptPasses`、`PlaceSafepoints`、`CJRewriteStatepoint`、`GlobalDCE` 的 VFE、WholeProgramDevirt、`EarlyCSE/MemorySSA/TBAA`、SelectionDAG/AsmPrinter 的 stackmap/状态检查、CangjieGC 调用约定等）。这些专有 pass 覆盖：屏障优化与拆分、statepoint 重写、GC 活跃分析、部分逃逸分析与栈分配、运行时 intrinsic 下降、元数据填充与校验、去虚化、范围分析、循环优化、对象复用、异常尾部外提、注解外提、TBAA 等。

## 三、分层代码量估算

下表按「MVP（最小可自举，x86_64 Linux）」与「全特性覆盖（本项目用到的 LLVM 特性，含全部平台与高级特性）」两列给出仓颉代码量，中间档（生产可用子集）可从两列之间按取舍推出。估算基准：QBE（支持 amd64/arm64/riscv64、SSA、简单寄存器分配、发射汇编，不含 C++ 异常、GC 栈图、调试信息、优化器与对象文件写入）实测仅 13,907 行 C/H；cjcj 现有前端 codegen 为 37,709 行仓颉；LLVM 本体是百万行级；cjcj-llvm 专有增量为 4.1 万行 C++。

| 模块 | MVP（x86_64 Linux） | 全特性覆盖 | 主要工作与依据 |
| --- | ---: | ---: | --- |
| 自有 IR 核心：类型/值/常量/指令/元数据/属性/调用约定/模块/校验器/打印与构建器 | 12k | 20–25k | codegen 使用约 705 个 LLVM API 符号、85 个 CJ intrinsic、自定义元数据与 DI；需提供等价 IR 与 builder |
| 现有 codegen 适配到新 IR（复用 37.7k 行前端 codegen，增量） | 5k | 10–15k | 把 LLVM C API 调用与 intrinsic 声明迁到新 IR API |
| 仓颉专有 pass 与下降（屏障、安全点/statepoint、栈图、PEA、去虚化、元数据、异常、运行时 lowering 等） | 20k | 45–55k | 对应 cjcj-llvm 约 4.1 万行 C++ 专有代码；即使不做优化，GC 屏障/statepoint/栈图/EH 也必需 |
| 通用中端优化与基础设施（SSA、SROA/InstCombine/SimplifyCFG/GVN/EarlyCSE/LICM/内联/SCCP/DSE/循环优化/向量化/SLP，以及 Dominator/LoopInfo/Alias/ScalarEvolution 等分析） | 3k（仅 mem2reg） | 50–90k | 默认 `default<O2>`；README 明确提到 PEA、去虚化、循环向量化；达到 LLVM 级输出质量需更高 |
| 目标无关代码生成框架（DAG/ISel 基础设施、类型合法化、指令调度、寄存器分配、溢出、帧布局、ABI 降级、varargs/sret） | 14k | 30–45k | QBE 全后端仅 13.9k 行但极简；含 EH/GC/ABI 后需数倍 |
| x86_64 后端（指令选择、编码、ABI、重定位、栈帧、prologue/epilogue） | 18k | 25–35k | 发布平台之一 |
| AArch64 后端 | 0 | 22–35k | 发布平台之一；另一套 ISA 编码/ABI |
| 对象文件与平台层（ELF/Mach-O/COFF 写出、重定位、符号/段/COMDAT、unwind/CFI、SEH、DWARF/CodeView 调试信息） | 6k（仅 ELF，最小 unwind） | 20–35k | 发布矩阵覆盖 Linux/macOS/Windows；codegen 用 `DIBuilder` 生成调试信息 |
| LTO / ThinLTO / WPD（IR 序列化、模块摘要、跨模块导入与内联、whole-program devirt） | 0 | 20–35k | 驱动支持 `--lto=full/thin`、`--experimental-wpd`，`doc/design/thinlto_wpd_devirtualization.md` 有完整设计 |
| PGO + 清理器 + 覆盖率（instr-gen/use、ASan/TSan/HWASan、gcov/insert-gcov-profiling） | 0 | 15–30k | 驱动均有实际开关与 pass 组合 |
| 其他平台/交叉变体与长尾（iOS/Android/OHOS、arm32 目标、wasm 选项、对象/链接器细节、code model/frame pointer 等） | 0 | 10–20k | README 发布矩阵含多平台与交叉变体 |
| **合计（中值）** | **约 78k（区间 60–100k）** | **约 340k（区间 280–400k）** | 不含测试、文档、构建脚本 |

## 四、三档结论与工作量

**第一档：最小可自举原型——约 6–10 万行仓颉代码。** 条件：只支持 x86_64 Linux、O0/O1、ELF、无调试信息、无 LTO/PGO/清理器/向量化、无 AArch64/macOS/Windows；但仍必须完整支持仓颉运行时的 GC 读写屏障、精确 statepoint/栈图、异常展开（invoke/landingpad/EH 表/CFI）、对象/TypeInfo/聚合体 ABI 和 `gc "cangjie"` 调用约定。它足以在本机把 cjcj 编译器自身编译出来（技术上自举），但生成代码性能会明显低于 LLVM，且只能覆盖单一平台。粗估 1–2 人年（2–4 名资深编译器工程师 6–12 个月，视团队经验浮动）。

**第二档：生产可用子集——约 17–25 万行仓颉代码。** 在 MVP 基础上补齐：AArch64 后端、Mach-O/COFF 与 Windows SEH/macOS unwind、DWARF/CodeView 调试信息、O2/O3 所需的较完整通用优化与仓颉专有 pass、Runtime 的异常与栈图完备支持，但暂不做 ThinLTO/WPD、PGO、ASan/TSan/HWASan、覆盖率与循环/SLP 向量化（或只做局部简化版）。这足以在不启用高级特性的情况下支撑 5 平台发布，但优化质量、边界用例和性能需要持续打磨。粗估 4–8 人年。

**第三档：覆盖本项目用到的全部 LLVM 特性——约 30–40 万行仓颉代码（区间 26–42 万）。** 再加上 LTO/ThinLTO/WPD、PGO、三代清理器、覆盖率、循环与 SLP 向量化、完整的 O2/O3 优化管线，以及各交叉平台变体。即使达到这个体量，也只能保证「功能覆盖 + 可用性能」，很难同时保证 LLVM 级别的峰值优化质量和边界行为一致；粗估 8–15 人年以上，且性能追平 LLVM 可能需要额外数年调优。

## 五、关键风险与前置约束

最大的风险不是行数，而是既有门禁：`docs/ROADMAP.md` 明确要求默认模式保持 bcgate 共享函数 **2490/2490 字节一致**（与官方 C++ 编译器经 LLVM 生成的输出逐字节一致），以及 `difftest 114/114` 等差分门禁。换用自研后端后，IR/目标码字节不可能与 LLVM 一致（除非逐条复刻 LLVM 的优化决策与代码布局，成本远高于 40 万行），必须先重新定义「语义/行为等价」门禁，把 bcgate 改为可选或替换为运行结果/ABI 差分。其次是隐藏契约：GC statepoint/stackmap 格式、异常表、`CJ_MCC_*` 运行时调用约定、聚合体/`gc "cangjie"` ABI、`!AggType` 等元数据必须精确匹配现有 runtime（`runtime` 的 `CMakeLists`/胶水代码、`cjselfhost_llvmshim.cpp` 都依赖这些细节）；第三是性能与长尾：LLVM 的 InstCombine/GVN/SROA/内联/向量化是几十年的调优积累，自研后端初期通常慢 1.5–3 倍，代码量之外还需要长期性能工程；最后是验证面：调试信息（DWARF/CodeView/PDB）、sanitizer 运行时、LTO 摘要与 WPD 都是易漏测的深水区。

## 结论

按 cjcj 实际用到的 LLVM 特性，替代 LLVM 的仓颉后端不是 1–2 万行能解决的事：**最小可自举原型约 6–10 万行；生产可用子集约 17–25 万行；覆盖全部已用特性（LTO/WPD、PGO、sanitizer、覆盖率、向量化、多平台）约 30–40 万行仓颉代码**。如果目标只是验证「仓颉能否自举编译器和产出可运行可执行文件」，可先做 6–10 万行的单平台 O0 后端并舍弃 bcgate 字节一致性门禁；如果要替代当前 LLVM 工具链，需要按 20–40 万行、多年期的编译器工程来立项。

## 局限

本报告是源码盘点加工程估算，未实际实现原型，分层行数基于 cjcj/cjcj-llvm 现有代码规模、QBE 量级与本项目特性清单外推，误差 ±30%–50%；不同团队复用策略（例如部分复用 CHIR 中端优化、采用更简单的指令选择/寄存器分配、放弃部分优化或平台）会显著改变结果。cjcj-llvm 的统计基于 GitHub 文件大小与单文件字节/行比折算，未逐文件精确计数；`llvmPatch` 类散布改动未精确量化。工作量（人年）为粗略量级，非承诺。

## References

1. [cjcj 项目仓库（README/ROADMAP/STATUS 与源码）](https://github.com/cjcj-dev/cjcj)
2. [cjcj-llvm 固定版本 `bbce006d`](https://github.com/cjcj-dev/cjcj-llvm/tree/bbce006d3c6a3d9a1b556b1bea4358e6e4b6b671)
3. [OpenJDK / LLVM 项目主页（LLVM 作为规模参照）](https://llvm.org/)
4. [QBE compiler backend（约 13.9k 行 C/H 的最小后端参照）](https://c9x.me/compile/)
5. [cjcj `docs/WASM_PORTING.md`（含 backend feasibility 与工作量口径）](https://github.com/cjcj-dev/cjcj/blob/master/docs/WASM_PORTING.md)
6. [cjcj `docs/design/thinlto_wpd_devirtualization.md`（LTO/WPD 特性证据）](https://github.com/cjcj-dev/cjcj/blob/master/docs/design/thinlto_wpd_devirtualization.md)
7. [cjcj-llvm `PassBuilder.cpp`（`--cangjie-pipeline` 接入点）](https://github.com/cjcj-dev/cjcj-llvm/blob/bbce006d3c6a3d9a1b556b1bea4358e6e4b6b671/llvm/lib/Passes/PassBuilder.cpp)
