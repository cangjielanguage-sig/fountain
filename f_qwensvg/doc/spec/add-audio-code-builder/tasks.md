# Tasks: add-audio-code-builder

## 1. 提案与骨架

- [x] 1.1 产出 `openspec/changes/add-audio-code-builder/` 四件套并落盘 `f_qwensvg/doc/spec/add-audio-code-builder/`；验证：`openspec validate add-audio-code-builder --strict` 通过。
- [x] 1.2 创建 `AudioCodeBuilder.cj` 公开 API 骨架（方法抛出未实现异常）并编写 `AudioCodeBuilder_test.cj`（默认/空构建、非法参数、单音调频点与相关度、和弦多频点、增益与幅度比例、重复构建确定、仅频带噪声与推断时长、显式 samples、频带 from/to、`toSvg()` 往返）；验证：`cjpm test` 中新增用例因未实现/断言不满足而 Red（编译通过）。

## 2. 解析投影与量化

- [x] 2.1 实现构造参数校验、事件收集、时长推断与 q9 量化/选峰/16 帧增益分组；验证：默认/空构建、非法参数、重复构建确定用例转绿。
- [x] 2.2 实现基函数表预计算、目标解析信号求值（5 ms 线性淡入淡出）、逐帧 MDCT 投影与 `addTone`；验证：单音调频点与相关度、增益与幅度比例用例转绿。
- [x] 2.3 实现 `addChord` 多频点叠加与频点验证；验证：和弦频点与相关度用例转绿。

## 3. 频带噪声与序列化

- [x] 3.1 实现 `addBandNoise`（包络排序、`fromBin` / `toBin` 校验）与空帧覆盖；验证：仅频带噪声、显式边界用例转绿。
- [x] 3.2 实现 `build()` 返回 `CodeAudio` 与 `toSvg()` 序列化；验证：`toSvg()` 往返解析用例与全量 `AudioCodeBuilder_test` 转绿。

## 4. 文档与验收

- [x] 4.1 更新 `f_qwensvg/docs/Qwen-SVG技术文档.md`（新增 AudioCodeBuilder 章节与限制）、`README.md` / `README_en.md` 快速开始示例、`doc/f_qwensvg模块设计.md` API 草案；验证：文档中出现的公开符号均能在 `src/` 找到声明。
- [x] 4.2 运行 `f_qwensvg` 全量 `cjpm test` 与 `cjpm build`；验证：构建成功、全部测试通过且新增文件无 warning。
- [x] 4.3 执行 `openspec validate add-audio-code-builder --strict` 与三对齐校验，刷新 `doc/spec/add-audio-code-builder/` 与 `verification.md`，CRITICAL 清零。
- [x] 4.4 确认 `f_svg` 未修改并复用 `add-f-qwensvg` 已验证的 1242/1242 回归结果；验证：`git diff -- f_svg` 为空且 `f_qwensvg` 全量测试通过。

## Workflow follow-up

- 提交到 `feature/qwensvg` 分支后执行 `openspec archive add-audio-code-builder`，并用最终版覆盖更新 `f_qwensvg/doc/spec/add-audio-code-builder/`。
