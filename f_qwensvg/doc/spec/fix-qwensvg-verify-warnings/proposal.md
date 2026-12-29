# fix-qwensvg-verify-warnings

## Why

对 `f_qwensvg` 的模块级 verify 发现 3 个 WARNING：5 份主规格的 `## Purpose` 仍是归档占位文本；`AudioCodeBuilder` 的 `maxBins` 截断与 16 帧分组增益 / `gainOffsetDb <= 0` 缺少构建器侧测试；`doc/f_qwensvg模块设计.md` 的公开 API 草案与实现漂移。本次变更在不改变既有行为契约的前提下消除这三项告警。

## What Changes

- 补全 5 份主规格的 `## Purpose`（`openspec/specs/{qwensvg-document,code-image,code-video,code-language,code-audio}/spec.md`），并把同样的 Purpose 文本落盘到 `f_qwensvg/doc/spec/capability-purposes.md` 随代码入库。
- 在 `code-audio` 规格增量中为「解析投影生成音调」补充两个场景：`maxBins` 截断与分组增益 `gainOffsetDb <= 0`；在 `AudioCodeBuilder_test.cj` 中新增对应用例（严格 RED 取证后转绿）。
- 修正 `f_qwensvg/doc/f_qwensvg模块设计.md` 第 5 节 API 草案：`AudioDecodeOptions` / `CodeAudioEncodeOptions` 为 `struct` 且字段与实际一致；移除 `CosineFrame.audio` 假字段；修正 `CodeLanguage.strokeGuideSvg` 签名；补全 `CodeAudio` 访问器与 `CodeLanguageGlyph.inkElementOrNone`。
- 同步 `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/` 规格副本与 `verification.md`。

不修改 `AudioCodeBuilder` / `CodeAudio` 的生产行为（除非新增测试暴露缺陷）；不修改 `f_svg` / `f_base`；不引入依赖。

## Capabilities

### New Capabilities

无。

### Modified Capabilities

- `code-audio`：为「解析投影生成音调」补充 `maxBins` 截断和分组增益不变量两个场景（需求正文不变）。

## Impact

- 修改 `openspec/specs/*/spec.md` 的 `## Purpose`（本地 OpenSpec 根；不入库）并新增 `f_qwensvg/doc/spec/capability-purposes.md`（入库）。
- 修改 `f_qwensvg/src/AudioCodeBuilder_test.cj`（新增测试）、`f_qwensvg/doc/f_qwensvg模块设计.md`（API 草案校准）。
- 验收：`openspec validate --specs --strict` 10/10 通过；`openspec validate fix-qwensvg-verify-warnings --strict` 通过；`f_qwensvg` 全量 `cjpm test` 通过且 `cjpm build` 无 `f_qwensvg/src` warning。
