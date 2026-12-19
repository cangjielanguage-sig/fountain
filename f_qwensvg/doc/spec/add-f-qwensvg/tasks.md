# Tasks: add-f-qwensvg

## 1. 模块骨架与登记

- [x] 1.1 建立 `f_qwensvg/cjpm.toml`（dynamic、依赖 `f_base` / `f_svg`）、`src/`、`docs/`、`doc/` 与中英文 README；在根 `cjpm.toml` 添加 path 依赖、根 `.modules` `[include]` 登记 `f_qwensvg`；验证：`grep` 确认登记项存在，`openspec validate add-f-qwensvg --strict` 通过。
- [x] 1.2 添加异常模块 `QwenSvgException.cj` 与测试 `QwenSvgException_test.cj`（kind、path 前缀、默认值）；验证：WSL `cjpm test` 中异常用例通过。

## 2. 统一文档与摘要

- [x] 2.1 先写 `QwenSvgSummary_test.cj` 与 `QwenSvgDocument_test.cj`（混合四类代码的摘要计数、非法 XML 包装为 `ParseError`、`toSvg()` 往返保留 `<audio>` / `<cosine>` / `data-glyph`），运行确认 Red。
- [x] 2.2 实现 `QwenSvgSummary`、`QwenSvgDocument`（parse text/bytes/Path、视图访问、summary、toSvg、renderFramePng）；验证：上述测试转绿。
- [x] 2.3 补测无 `<audio>` 时 `audio()` 为 `None`、帧渲染 PNG 魔数；验证：测试通过。

## 3. CodeImage

- [x] 3.1 先写 `CodeImage_test.cj`（形状 / 分组 / 渐变 / 渐变引用 / opacity 提取、`setFill` / `setOpacity` / `setTransform` 命中与未命中、越界抛 `InvalidAttribute`、序列化生效、`renderPng` 魔数与确定性），确认 Red。
- [x] 3.2 实现 `CodeImage.cj`（索引、按 id 编辑、renderPng）；验证：测试转绿。

## 4. CSS 动画与 CodeVideo

- [x] 4.1 先写 `CssAnimation_test.cj`（`@keyframes` `from`/`to`/多百分比、`animation` 简写与长写、`infinite`、延迟、`steps(1,end)`、缓动、非法偏移 / 时间抛 `InvalidAnimation`、未知属性记 warnings），确认 Red。
- [x] 4.2 实现 `CssAnimation.cj` 与 `CssTransform.cj`（关键帧 / 动画解析、选择器匹配、变换与数值插值、缓动与阶跃）；验证：测试转绿。
- [x] 4.3 先写 `CodeVideo_test.cj`（采样不修改原文档、`translate` 线性插值、`steps` 离散切换、迭代 / delay / fill-mode / reverse / alternate、与 `<animateTransform>` 叠加、`duration()` 有限与无限、`renderFramePng` 魔数），确认 Red。
- [x] 4.4 实现 `CodeVideo.cj`（组合 `f_svg::SvgTimeline` 与 CSS 求值、duration、帧渲染）；验证：测试转绿。

## 5. CodeLanguage

- [x] 5.1 先写 `CodeLanguage_test.cj`（多语种 `<text>` 提取、缺省属性为 `None` / 0、`setContent` 命中 / 越界、`data-glyph` / `data-text` 字形、`ink` 路径、`median` 按 `data-order` 排序、缺失 order 排后、按字符 / id 查找、`strokeGuideSvg` 顺序与缺失返回 `None`），确认 Red。
- [x] 5.2 实现 `CodeLanguage.cj`（文本与字形视图、setContent、strokeGuideSvg）；验证：测试转绿。

## 6. CodeAudio 解析与解码

- [x] 6.1 先写 `CodeAudioParser_test.cj`（规范属性与别名、默认值、`bins` 多段 / 系数范围 / 16 上限 / 频点范围校验、`<g gainDb>` 继承、`<band>` 包络插值与端点外推、非法配置抛 `InvalidAudio`），确认 Red。
- [x] 6.2 实现 `CodeAudioParser.cj` 与数据类（`AudioBin` / `CosineFrame` / `BandKnot` / `BandEnvelope` / `CodeAudio` 基础 API）；验证：解析测试转绿。
- [x] 6.3 先写 `CodeAudioDct_test.cj`（单帧基函数与公式逐点一致、两帧重叠相加、q9 权重与增益分组、频点中心频率、确定性背景噪声、峰值限幅开 / 关、WAV 头与采样编码、`duration()`），确认 Red。
- [x] 6.4 实现 `CodeAudioDct.cj` 与 `CodeAudio.cj` 的 `decode` / `toWav` / 背景噪声 / 限幅；验证：测试转绿。

## 7. CodeAudio 编码与序列化

- [x] 7.1 先写 `CodeAudioEncode_test.cj`（MDCT 分析系数正确性、`encode → decode` 频率与幅度往返误差 < 0.12、16 帧分组 gainDb / gainOffsetDb、`maxBins` 截断、连续频点打包每段 ≤ 16、`toSvg()` 可被 `QwenSvgDocument.parse` 重新解析且帧数 / 采样率 / 声明长度一致），确认 Red。
- [x] 7.2 实现 `CodeAudio.encode`、`CodeAudioEncodeOptions`、`CodeAudio.toSvg()` 与打包逻辑；验证：测试转绿。

## 8. 文档与集成

- [x] 8.1 更新 `f_qwensvg/README.md` / `README_en.md` 与 `docs/Qwen-SVG技术文档.md`，令示例与最终 API 一致；更新根 `README.md` / `README_en.md` 模块表；验证：中英文示例 API 均能在 `src/` 找到公开声明。
- [x] 8.2 在 `f_qwensvg/doc/spec/add-f-qwensvg/` 落盘 `proposal.md`、`specs/*/spec.md`、`design.md`、`tasks.md` 副本；验证：文件齐全且与 `openspec/changes/add-f-qwensvg/` 一致。
- [x] 8.3 全量回归：WSL 下 `cjpm clean && cjpm build && cjpm test`（`f_qwensvg`）全绿；对 `f_svg` 运行 `cjpm test` 确认无回归；运行 `openspec validate add-f-qwensvg --strict`；验证：所有命令退出码 0。
- [x] 8.4 执行 `opsx:verify` 三对齐（Completeness / Correctness / Coherence），CRITICAL 清零；验证：verify 报告无 CRITICAL。

## Workflow follow-up

- `openspec archive add-f-qwensvg` 合并规格并归档，随后用最终版覆盖更新 `f_qwensvg/doc/spec/add-f-qwensvg/`。
- 清理临时探针 / 未使用导入，提交到 `feature/qwensvg` 分支（不自动创建发布 tag）。
