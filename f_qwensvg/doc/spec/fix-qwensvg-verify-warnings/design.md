# Design: fix-qwensvg-verify-warnings

## Context

`f_qwensvg` 的模块级 verify 报告 3 个 WARNING：主规格 Purpose 占位、`AudioCodeBuilder` 测试缺口、设计文档 API 草案漂移。本变更只做规格元数据、测试覆盖与文档一致性修复；动机与范围见 `proposal.md`，行为增量见 `specs/code-audio/spec.md`。

## Goals / Non-Goals

**Goals**

1. 5 份主规格的 `## Purpose` 写实并随代码留存一份可回溯文本。
2. `AudioCodeBuilder` 的 `maxBins` 截断与 16 帧分组增益不变量有直接测试（严格 Red → Green）。
3. 设计文档 API 草案与 `src/` 公开声明逐项一致。
4. 全部 OpenSpec 校验与模块测试通过。

**Non-Goals**

- 不改变 `AudioCodeBuilder` / `CodeAudio` 既有行为契约与默认值。
- 不新增公开 API、不改 `f_svg` / `f_base`。
- 不重新归档历史变更目录，只追加本次修复变更的产物。

## Decisions

### D1. Purpose 直接写主规格 + 入库副本

OpenSpec 的 `## Purpose` 属于主规格（`openspec/specs/<capability>/spec.md`），delta 中的 Purpose 只在首次创建能力时采用；`openspec/` 在 fountain 被 gitignore，因此同时新增 `f_qwensvg/doc/spec/capability-purposes.md` 保存五段 Purpose 并作为入库事实源。

### D2. 测试缺口按“先 Red 后 Green”补齐

在 `AudioCodeBuilder_test.cj` 新增 `maxBinsTruncatesEntries` 与 `groupGainOffsetNonPositive` 两个用例。为满足严格 RED 取证：先让实现暂时去掉 `maxBins` 截断并令 `gainOffsetDb` 偏移 `+1`（模拟未实现），运行确认两个新用例失败；随后恢复实现，再跑全量测试转绿并保留证据记录在 `verification.md`。若测试暴露真实缺陷则按 TDD 修复实现。

### D3. 设计文档以源码签名逐项校准

按 `grep` 公开声明核对并修正第 5 节 API 草案：`AudioDecodeOptions` / `CodeAudioEncodeOptions` 改为 `struct` 且列出实际字段；移除 `CosineFrame.audio`；`CodeLanguage.strokeGuideSvg(glyphId: String): ?String` 去掉不存在的 `options`；补 `CodeAudio` 的 `baseGainDb()` / `peakLimit()` / `peakThreshold()` / `noiseSeed()` 与 `CodeLanguageGlyph.inkElementOrNone()`。新测试若需补文档则一并同步。

### D4. 变更不触碰既有归档副本

`f_qwensvg/doc/spec/add-f-qwensvg/` 与 `f_qwensvg/doc/spec/add-audio-code-builder/` 是历史变更的最终副本，不随本次修复改动；本次修复产出独立的 `doc/spec/fix-qwensvg-verify-warnings/`。

## Risks / Trade-offs

- **[临时 Red 取证修改生产代码后未恢复]** → 用最小 diff（两处局部改动）并在同一流程内立即恢复，恢复后以 `git diff` 确认 `AudioCodeBuilder.cj` 实现与修复前一致，再跑全量测试。
- **[Purpose 修改与主规格其他内容不一致]** → 仅替换 `TBD` 段落，逐份跑 `openspec validate --specs --strict` 验证 10/10。
- **[测试对浮点分组增益敏感]** → 断言 `gainOffsetDb <= 1e-9` 与 `baseGainDb == ceil(baseGainDb)`，并只要求跨 16 帧边界后分组独立，不断言具体 dB 值。

## Migration Plan

纯文档与测试修复，无迁移。

## Open Questions

无。
