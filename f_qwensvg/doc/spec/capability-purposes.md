# f_qwensvg 能力规格 Purpose

本文件与 `openspec/specs/<capability>/spec.md` 的 `## Purpose` 保持一致，随代码入库以便回溯（`openspec/` 目录不纳入 Git）。

## qwensvg-document

统一解析 Qwen-SVG 代码文档，提供 CodeImage / CodeVideo / CodeLanguage / CodeAudio 四类视图、摘要、序列化、帧渲染入口与统一异常模型。

## qwensvg-packages

规定 f_qwensvg 的子包拆分与类型归属、无环依赖方向、模块内跨包符号的 protected 可见性约束，以及显式导入契约。

## code-image

以 f_svg 文档为底，索引与编辑 CodeImage 的 SVG 形状、分组与渐变，并按需渲染为 PNG。

## code-video

解析并求值 Qwen-SVG 中的 CSS @keyframes 与 SMIL 动画，提供按时刻采样、时长计算与帧渲染。

## code-language

提取与改写 CodeLanguage 的排版文本，提取书法字形的 ink 轮廓与 median 笔顺并生成笔顺指引。

## code-audio

解析与生成 Qwen-SVG 的 CodeAudio：C-DCT 合成、q9 权重与增益、频带噪声、峰值限幅、WAV 输出、MDCT 编码、AudioCodeBuilder 纯计算构造与 <audio> 序列化。
