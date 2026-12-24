# 研究计划：用仓颉重写 cjcj-cangjie-runtime（含 ZGC）的可行性与性能评估

## 问题拆解
1. `cjcj-cangjie-runtime` 的真实规模与构成：C++/C/头文件、汇编、ZGC 占比；哪些是运行时核心，哪些是 Layer0 平台桩/共享 ABI 头。
2. 用仓颉（CPointer/CFunc/@C/foreign/@NoHeapAlloc/@NoWriteBarrier 等）消除运行时与 GC 自身的 GC 分配：能否 bootstrap、是否已有可行证据、还缺哪些编译器/语言能力。
3. 哪些部分能纯仓颉重写，哪些必须保留 C/汇编/编译器内建（入口、上下文切换、safepoint/栈增长/异常恢复 stub、信号处理、原子/内存序原语、寄存器/栈帧读取、ABI 头）。
4. 性能能否与现有 C++ 实现持平：GC/分配快路径与慢路径分别在何处；原子/CAS/futex/FFI 内联、noheap/no-barrier 属性、safepoint/stackmap 消除的影响；给出有条件持平判断与风险。
5. 代码量与工作量估算、分阶段建议。

## 信息检索策略
- 本地 `cjcj-cangjie-runtime`：统计 `runtime/src` C/C++/asm 行数分布、ZGC `Heap/z` 规模、CMake 集成。
- 本地 `cjcj_runtime`：查看已有仓颉重写模块（14,057 行）、受限方言门禁（`managed_edges=0`、`@NoHeapAlloc`、`@C`/`CPointer`/`foreign`）、30 个 `CJRT_*` C++ bridge、rt0 冻结 Layer0。
- 本地 `cjcj` 编译器：确认 `@NoHeapAlloc`/`@NoWriteBarrier`/`@FastNative` 支持与检查器；确认 codegen 屏障/安全点机制。
- 官方仓颉文档：`@FastNative` 约束（非阻塞、短、不调用仓颉方法）。

## 交付物
- 研究计划：`research_plan_cangjie_runtime_rewrite.md`
- 最终报告：`research_report_cangjie_runtime_rewrite.md`
