# Verification: refactor-f-qwensvg-subpackages

校验日期：2026-12-19；工作树：`.worktrees/qwensvg`（分支 `feature/qwensvg`）。

## 1. 包拆分与可见性检查

源码包声明检查（`grep -RIn '^package ' f_qwensvg/src`）：

- 根包 `fountain::f_qwensvg`：`QwenSvgDocument.cj`、测试与包契约测试。
- `fountain::f_qwensvg.base`：`QwenSvgException.cj`、`QwenSvgSummary.cj`、`QwenSvgUtil.cj`、`QwenSvgException_test.cj`。
- `fountain::f_qwensvg.image`：`CodeImage.cj` 与测试。
- `fountain::f_qwensvg.language`：`CodeLanguage.cj` 与测试。
- `fountain::f_qwensvg.audio`：`CodeAudio.cj`、`CodeAudioParser.cj`、`CodeAudioDct.cj`、`AudioCodeBuilder.cj` 与测试。
- `fountain::f_qwensvg.video`：`CodeVideo.cj`、`CssAnimation.cj`、`CssTransform.cj` 与测试。

生产源码依赖检查：

- 四个视图子包的 `import` 只有 `fountain::f_qwensvg.base.*`、`f_svg` 与标准库；没有对根包或其他视图子包的导入。
- `base` 不导入根包或视图子包；根包导入 `base` 与四个视图子包。
- `CodeAudio.parse` 经 `qwenParseSvgText` 直接解析，不再引用 `QwenSvgDocument`。
- `QwenSvgUtil` 的跨包工具/常量、`QwenSvgException` 的异常工厂、`QwenSvgSummary` 构造器及 `CodeImage` / `CodeLanguage` / `CodeVideo` 的文档构造器均声明为 `protected`；仅包内使用的 helper 保持 `internal` / `private`。

## 2. OpenSpec 校验

- `openspec validate refactor-f-qwensvg-subpackages --strict`：`Change 'refactor-f-qwensvg-subpackages' is valid`。
- 变更归档后再次校验 `openspec validate --archived --strict` 与 `openspec validate --specs --strict`（结果见下方归档记录）。

## 3. 构建与测试（WSL）

环境：`source /mnt/d/docs/work/cangjie/cangjie.sh; cj env 1.3.0 1.3.0`，工作目录 `f_qwensvg`。

### 干净构建

命令：

```bash
cjpm clean && cjpm build
```

结果：`cjpm build success`；构建日志中 `f_qwensvg` 源码诊断 `(none)`（零 warning/error）。日志仅含依赖 `f_xml` / `f_svg` 的既有 warning，与本次拆包无关。

### 全量测试

命令：

```bash
cjpm test
```

结果：

```text
TEST_EXIT=0
---warnings/errors---
(none)
Summary: TOTAL: 82
    PASSED: 82, SKIPPED: 0, ERROR: 0
    FAILED: 0
cjpm test success
```

分测试包结果：

- `fountain::f_qwensvg`（根包）：9 项通过，含新增 `QwenSvgPackages_test.publicTypesResolveAcrossSubpackages`。
- `fountain::f_qwensvg.base`、`.image`、`.language`、`.audio`、`.video`：全部通过；总数由拆分前 81 项增至 82 项。

## 4. 文档与范围检查

- `README.md` / `README_en.md`：包布局表、显式导入与快速开始小节一一对应（7 个 `###` 能力小节）。
- `docs/Qwen-SVG技术文档.md`：新增 §2.1 包布局与导入，更新 §7 统一文档包位置。
- `doc/f_qwensvg模块设计.md`：更新依赖图、目录树、D8 测试布局、D10 子包与可见性决策及 API 分节包标注。
- `git diff --check`：无空白错误。
- `git diff --name-only -- f_svg f_base`：为空（未改动依赖模块）。

## 5. 归档记录

- `openspec archive refactor-f-qwensvg-subpackages -y --json` 成功，归档路径 `openspec/changes/archive/2026-12-19-refactor-f-qwensvg-subpackages`，主规格新增 5 条 Requirement。
- 归档生成的主规格 `openspec/specs/qwensvg-packages/spec.md` 的 Purpose 已补写；`openspec validate --specs --strict`：11 passed / 0 failed；`openspec validate --archived --strict`：10 passed / 0 failed。
- 模块内规格副本落盘 `f_qwensvg/doc/spec/refactor-f-qwensvg-subpackages/`（proposal / design / tasks / verification）。
