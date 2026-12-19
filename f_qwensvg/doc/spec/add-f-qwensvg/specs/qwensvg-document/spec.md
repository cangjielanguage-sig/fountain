# qwensvg-document Specification

## ADDED Requirements

### Requirement: 统一解析与四类代码视图

`f_qwensvg` MUST 提供统一文档入口，从一段 SVG 文本、字节数组或文件路径解析出包含 CodeImage、CodeVideo、CodeLanguage、CodeAudio 四类代码的文档，并分别暴露对应视图。解析 MUST 复用 `f_svg` 的安全过滤与未知元素保留行为；对非法 XML 或 SVG 语法错误 MUST 抛出 `QwenSvgErrorKind.ParseError` 的 `QwenSvgException`，不得以空文档静默成功。

#### Scenario: 一次解析四类代码

- **WHEN** 输入 SVG 同时包含 `<path>` / 渐变、`<style>` 中的 `@keyframes`、`data-glyph` 字形、`<text>` 与 `<audio>` 内的 `<cosine>`
- **THEN** `image()` / `video()` / `language()` / `audio()` 均可访问对应内容
- **AND** `audio()` 在存在 `<audio>` 时返回该对象，在不存在时返回 `None`

#### Scenario: 非法输入

- **WHEN** 输入不是良构 XML 或缺少 `<svg>` 根元素
- **THEN** 解析抛出 `QwenSvgException` 且 `kind == QwenSvgErrorKind.ParseError`

### Requirement: 文档摘要

统一文档 MUST 提供摘要计数，至少覆盖：可绘制形状数、`<g>` 分组数、渐变色数、SMIL 动画数、CSS 关键帧规则数、`<text>` 数、书法字形数、`<audio>` 元素数、`<cosine>` 帧数、`<band>` 数。计数 MUST 与文档实际元素一致，且对四类代码混合的文档逐项正确。

#### Scenario: 混合文档计数

- **WHEN** 文档含 1 个图像 `<g>`（内部 1 条 `path` + 1 个 `rect`）、1 个含 1 条 `ink` + 2 条 `median` 的 `data-glyph` 分组、1 个线性渐变、1 个 `<animateTransform>`、1 条 `@keyframes` 规则、1 个 `<text>`、1 个 `<audio>`（2 个 `<cosine>` + 1 个 `<band>`）
- **THEN** 摘要对应字段返回：可绘制形状 5（2 个图像形状 + 3 条字形路径）、分组 2、渐变 1、SMIL 动画 1、关键帧规则 1、文本 1、字形 1、音频元素 1、余弦帧 2、频带 1

### Requirement: 序列化往返

统一文档 MUST 支持序列化为 SVG 文本；对同一合法文档执行「解析 → 序列化 → 再解析」后，四类代码视图的摘要与关键属性 MUST 保持一致。序列化 MUST 保留 `<audio>` / `<cosine>` / `<band>` 等未知 SVG 元素与其属性。

#### Scenario: 往返保持四类代码

- **WHEN** 对包含四类代码的文档执行 `toSvg()` 后重新解析
- **THEN** 两次解析得到的摘要完全相等
- **AND** 音频帧的 `at` / `bins` 与字形 `data-glyph` 内容保持原值

### Requirement: 帧渲染入口

统一文档 MUST 提供按时刻渲染帧为 PNG 字节的入口，输出 MUST 以 PNG 魔数 `89 50 4E 47` 开头；渲染失败（超限、非法尺寸）MUST 以异常报告而非返回空字节。

#### Scenario: 渲染第 0 秒

- **WHEN** 对含 CSS 动画的合法文档以 `time = 0.0`、宽 64、高 64 调用帧渲染
- **THEN** 返回非空字节数组且前四字节为 PNG 魔数

### Requirement: 统一异常模型

模块 MUST 使用 `QwenSvgException`（继承 `f_base::BaseException`），携带 `kind: QwenSvgErrorKind` 与 `path: String`；`kind` 至少包含 `ParseError`、`InvalidAttribute`、`InvalidAudio`、`InvalidAnimation`、`InvalidLanguage`、`InvalidArgument`。`path` 非空时 MUST 拼入异常消息以便定位。

#### Scenario: 错误带类别与路径

- **WHEN** 构造 `QwenSvgException("不合法", kind: InvalidAudio, path: "audio.cosine[0].bins")`
- **THEN** `kind == InvalidAudio`、`path == "audio.cosine[0].bins"` 且 `message` 同时包含路径与描述
