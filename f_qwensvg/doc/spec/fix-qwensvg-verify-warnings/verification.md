# Verification: fix-qwensvg-verify-warnings

校验日期：2026-12-19。范围：修复上轮 `f_qwensvg` 模块级 verify 报告中的 3 个 WARNING。

## 1. Completeness（完整性）

- **Task Completion**：11 项任务全部完成（见 `tasks.md`）。
- **规格校验**：
  - `openspec validate fix-qwensvg-verify-warnings --strict`：valid。
  - `openspec validate --specs --strict`：10 passed / 0 failed（5 份 Qwen-SVG 主规格 Purpose 已写实，不再有占位告警）。
  - `openspec validate --archived --strict`：归档前 7/7；本变更归档后 8/8。
- **测试补齐与 Red→Green 证据**：
  - 新增 `AudioCodeBuilder_test.maxBinsTruncatesEntries` 与 `groupGainOffsetNonPositive`。
  - 为满足严格 RED：临时将 `quantizeBuilderFrame` 的 `maxBins` 截断条件改为不可达、并令 `offsetDb` 增加 `+1.0`，运行全量 `cjpm test` 得到 `TOTAL: 66, PASSED: 64, FAILED: 2`（仅两个新用例失败，旧 64 个通过）。
  - `git checkout -- f_qwensvg/src/AudioCodeBuilder.cj` 恢复实现（`git diff -- f_qwensvg/src/AudioCodeBuilder.cj` 为空）后重跑：`TOTAL: 66, PASSED: 66, SKIPPED: 0, ERROR: 0, FAILED: 0`，`f_qwensvg/src` warning 0。
- **验证命令**：WSL Ubuntu-24.04（Cangjie 1.3.0）`cjpm test`、`cjpm build` 均成功。

## 2. Correctness（正确性）

- **WARNING-1（Purpose 占位）已消除**：5 份主规格 `## Purpose` 写入实际能力描述，并落盘到 `f_qwensvg/doc/spec/capability-purposes.md` 随代码入库。
- **WARNING-2（AudioCodeBuilder 测试缺口）已消除**：
  - `maxBins = 1` 时每帧 `entries().size <= 1`，且 `maxBins = 0` 同输入存在多频点帧，证明截断生效；
  - 400 帧（0.4 s，`N=16`）的 `baseGainDb` 均为整数上取整、每帧 `gainOffsetDb <= 0`，同 16 帧分组共享 `baseGainDb`。
- **WARNING-3（设计文档 API 草案漂移）已消除**：按源码公开声明校准 `f_qwensvg/doc/f_qwensvg模块设计.md` 第 5 节：`AudioDecodeOptions` / `CodeAudioEncodeOptions` 改为 `struct` 并列出实际字段（`maxBins` / `windowN` / `groupSize`）；移除 `CosineFrame.audio` 假字段；`BandEnvelope.knots()`；`CodeLanguage.strokeGuideSvg(glyphId): ?String`；补 `CodeAudio` 的 `baseGainDb()` / `peakLimit()` / `peakThreshold()` / `noiseSeed()` 与 `CodeLanguageGlyph.inkElementOrNone()`。
- 未改动 `AudioCodeBuilder` / `CodeAudio` 生产行为；`f_svg` / `f_base` 未修改。

## 3. Coherence（一致性）

- 增量规格 `specs/code-audio/spec.md` 仅修改「解析投影生成音调」需求并追加 2 个场景，与新增测试一一对应；需求正文未改变既有契约。
- 历史归档副本（`doc/spec/add-f-qwensvg/`、`doc/spec/add-audio-code-builder/`）保持不动；本次修复产物落盘 `doc/spec/fix-qwensvg-verify-warnings/`。
- 文件格式：新增/修改 Markdown 与 `.cj` 均为 LF；测试文件保留 Apache-2.0 头；`git status` 仅包含预期变更。

## 4. 发现项

- CRITICAL：0
- WARNING：0
- SUGGESTION：0
