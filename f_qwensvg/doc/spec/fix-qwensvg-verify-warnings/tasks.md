# Tasks: fix-qwensvg-verify-warnings

## 1. 提案与测试（Red）

- [x] 1.1 产出 `openspec/changes/fix-qwensvg-verify-warnings/` 四件套并落盘 `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/`；验证：`openspec validate fix-qwensvg-verify-warnings --strict` 通过（无 warning）。
- [x] 1.2 在 `AudioCodeBuilder_test.cj` 新增 `maxBinsTruncatesEntries` 与 `groupGainOffsetNonPositive` 用例；先临时移除 `quantizeBuilderFrame` 的 `maxBins` 截断并让 `offsetDb` 偏移 `+1`，运行 `cjpm test` 确认两个新用例失败而旧用例不受影响；验证：日志显示新用例 Red。
- [x] 1.3 恢复 `AudioCodeBuilder.cj` 实现（`git diff -- f_qwensvg/src/AudioCodeBuilder.cj` 为空），运行全量 `cjpm test`；验证：新用例转绿、全量 66/66 通过、`f_qwensvg/src` 无 warning。

## 2. 规格 Purpose 与设计文档

- [x] 2.1 为 `openspec/specs/{qwensvg-document,code-image,code-video,code-language,code-audio}/spec.md` 写入 `## Purpose` 并新增 `f_qwensvg/doc/spec/capability-purposes.md` 保存同样文本；验证：`openspec validate --specs --strict` 10/10 通过。
- [x] 2.2 按源码公开声明修正 `f_qwensvg/doc/f_qwensvg模块设计.md` 第 5 节 API 草案（`AudioDecodeOptions` / `CodeAudioEncodeOptions` 为 struct 及真实字段、移除 `CosineFrame.audio`、修正 `strokeGuideSvg` 签名、补 `CodeAudio` 访问器与 `inkElementOrNone`）；验证：逐项核对 `grep "public "` 输出，文档中不再出现旧占位文本。
- [x] 2.3 同步 `openspec/changes/fix-qwensvg-verify-warnings/` 产物到 `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/`（含规格 delta 与 `verification.md`）；验证：副本与变更目录内容一致。

## 3. 全量验证与归档

- [x] 3.1 运行 WSL `cjpm build` 与全量 `cjpm test`；验证：构建成功、`f_qwensvg/src` 无 warning、测试全绿（66/66）。
- [x] 3.2 执行三对齐校验并写 `verification.md`（记录 Red→Green 证据、`openspec validate --specs --strict`、设计文档校准结果）；验证：CRITICAL/WARNING 清零。
- [x] 3.3 提交 `fix-qwensvg-verify-warnings` 到 `feature/qwensvg` 并按流程归档，归档后用最终版覆盖更新 `f_qwensvg/doc/spec/fix-qwensvg-verify-warnings/`；验证：`openspec validate --archived --strict` 通过、`git status` 干净。
