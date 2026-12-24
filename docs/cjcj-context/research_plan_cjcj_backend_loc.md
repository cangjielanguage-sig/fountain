# 研究计划：仓颉实现 cjcj 编译器后端自举（替代 LLVM）代码量评估

## 问题拆解
用户问：如果用仓颉实现 cjcj 的编译器后端自举、替代 LLVM，只覆盖本项目用到的 LLVM 特性，需要多少代码量？
关键点：
1. 明确「后端」边界：cjcj 已有 parse/sema/CHIR/codegen（CHIR→LLVM IR）；替代 LLVM 指 IR 基础设施 + 中端优化 + 机器码生成 + 目标对象输出（lld/ld 链接器假设保留）。
2. 盘点本项目实际使用的 LLVM 特性（cjcj 本体 + 固定版本的 cjcj-llvm 仓库）：目标平台/ISA、优化等级与标准 pass、Cangjie 专有 pass、intrinsic/metadata/attribute、GC/statepoint/stackmap、异常、调试信息、LTO/WPD、PGO、sanitizer、覆盖率等。
3. 用现有代码量做锚点：cjcj 非测试 Cangjie 代码 341,795 行；codegen 37,709 行；cjcj-llvm 中 Cangjie 专有源码约 1.67 MB / ~41k 行（按样本 40.7 字节/行折算）；QBE 13,907 行作为极简后端下限参考。
4. 分层自底向上估算 LOC，给出 MVP / 生产可用 / 全特性覆盖三档区间与工作量、风险。

## 查询类型
Breadth-first + 自底向上工程估算。核心证据来自仓库源码、cjcj-llvm GitHub 文件树与文件大小、cjcj 文档（README/STATUS/ROADMAP/WASM_PORTING）。

## 信息检索策略
- 本地 cjcj 代码：`packages/codegen`、`packages/option`、`packages/driver`、`runtime_shim`、`docs/`、`build/`。
- 远程 cjcj-llvm：GitHub API 列出 Cangjie 专有 pass 文件与大小；抽取 `CJBarrierLowering.cpp` 校准字节/行比；读取 `PassBuilder.cpp` 看 `--cangjie-pipeline` 接入点。
- 参考量级：QBE 源码（codeload 下载，统计 C/H 行数）。
- 微信检索：本问题为代码规模估算，无时效性要求，不调用公众号检索。

## 交付物
- 研究计划：`research_plan_cjcj_backend_loc.md`
- 最终报告：`research_report_cjcj_backend_loc.md`
