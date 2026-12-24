# 研究计划：仓颉官方编译器/运行时的 GC 是否真的无 STW

## 问题拆解
用户给出路径 `/mnt/d/docs/work/cangjie/projects/cangjie_compiler`（Windows 对应 `d:/docs/work/cangjie/projects/cangjie_compiler`），称其为仓颉官方编译器，询问「它实现的垃圾回收算法是不是真的不会 STW」。

关键待验证点：
1. 该路径本身是否实现 GC？编译器与运行时（GC 实现）的职责边界是什么？
2. 同机 `cangjie_runtime` 中的实际 GC 算法架构、并发阶段与所有需要暂停/同步 mutator 的阶段。
3. 编译器/LLVM 侧为 GC 提供了哪些支持（读写屏障、safepoint、分配路径、GC 选项），这些支持暗示了怎样的停顿模型。
4. 官方白皮书/文档/公众号等公开表述中「无 STW / 低停顿 / 并发 GC」的具体措辞，与源码实现是否一致。
5. 区分「无 STW（完全不停顿）」与「并发 GC 但存在极短暂停（initial mark / remark / evacuation / 线程同步点）」。

## 查询类型
Depth-first（单一核心问题，需要源码实证、编译链视角、公开表述三个视角交叉印证），辅以 breadth-first 的子任务切分。

## 信息检索策略
- 主要证据：本地源码 `cangjie_runtime/runtime/src/Heap/**`、`cangjie_compiler/src/CodeGen/**`、`cangjie_compiler/include/cangjie/Option/Options.inc`、本地文档 `d:/docs/work/cangjie/cangjie-doc`、`cangjie-spec`。
- 公开表述：WebSearch / WebFetch 官方仓颉文档与白皮书；必须使用 `wechat-article-search` 技能检索微信公众号文章，关键词「仓颉 GC STW」「仓颉 垃圾回收 并发」「仓颉语言 低停顿」，时间范围限定近 2 年（2024-01 至 2026-12），并明确附加时间参数。
- 综合方法：以源码为最高优先级证据，公开表述用于核对「是否宣传无 STW」；若宣传与源码冲突，以源码为准并指出差异；结合具体阶段与同步原语给出「严格无 STW」与「低停顿」的判定。

## 子任务分配（3 个并行 subagent）
1. `runtime-gc`：精读 `cangjie_runtime` 的 Heap/WCollector/GenerationalGC/Barrier/Collector/GcThreadPool 与线程管理，找出所有 STW/线程挂起/同步点与并发阶段，给出 file:line 证据。
2. `compiler-llvm`：核查 `cangjie_compiler` 与本地 LLVM 中与 GC 相关的代码生成、intrinsic、safepoint、编译选项，界定编译器与运行时边界。
3. `docs-wechat`：加载 `wechat-article-search` 技能（带时间参数）并检索官方文档/白皮书/公众号/网页对仓颉 GC 停顿的表述，汇总原文与出处。

## 交付物
- 研究计划：`research_plan_cangjie_gc_stw.md`
- 最终报告：`research_report_cangjie_gc_stw.md`（写入当前工作目录，含可点击 References 链接，回答「是不是真的不会 STW」并说明依据与边界）
