# add-f-qwensvg

## Why

Qwen-SVG 用一份 SVG 代码统一承载视觉、语言与音频（CodeImage / CodeVideo / CodeLanguage / CodeAudio），但官方只发布了技术报告与展示样例，没有开箱即用的解析、动画求值与音频解码实现。fountain 已有 `f_svg` 的 SVG 文档模型、渲染与 SMIL 时间线，缺的是 Qwen-SVG 语义层：结构化索引四类代码、求值 CSS `@keyframes`、解析书法字形与笔顺、按 C-DCT 公式合成与编码音频。

新增 `f_qwensvg` 模块把上述能力做成可复用、可测试、无模型权重依赖的动态库模块，供文档工具、生成后处理与多模态演示复用。

## What Changes

- 新增模块 `f_qwensvg`（包名 `fountain::f_qwensvg`，`output-type = "dynamic"`），仅依赖 `f_base` 与 `f_svg`。
- 新增统一入口 `QwenSvgDocument`：解析同一份 SVG 中的四类代码，提供 `CodeImage` / `CodeVideo` / `CodeLanguage` / `CodeAudio` 视图、计数摘要、序列化与帧渲染；统一异常 `QwenSvgException`（含 `QwenSvgErrorKind`）。
- 新增 CodeImage 能力：形状 / 分组 / 渐变索引，按 `id` 修改填充、透明度、变换，PNG 渲染。
- 新增 CodeVideo 能力：解析 CSS `@keyframes` 与 `animation*` 规则，支持常用选择器、缓动与 `steps()`、`transform` / 数值属性插值、迭代与延迟、fill-mode；`sample(time)` 合并 SMIL 与 CSS 动画并返回新文档；帧 PNG 渲染。
- 新增 CodeLanguage 能力：`<text>` 多语种排版提取与改写；`data-glyph` 字形、`ink` 轮廓、`median` 笔顺（按 `data-order` 排序）提取；按字符 / id 查找；笔顺指引 SVG。
- 新增 CodeAudio 能力：解析 `<audio>` / `<cosine>` / `<band>`（含属性别名），按技术报告公式 (1)–(3) 实现 q9 权重、C-DCT 加窗余弦合成、重叠相加、频带包络噪声、峰值限幅、16-bit PCM WAV 输出；实现 MDCT 分析、16 帧分组增益、q9 量化、选峰与频点打包、`<audio>` SVG 片段输出。
- 新增模块文档：`f_qwensvg/docs/Qwen-SVG技术文档.md`（官方资料整理、公式、规范格式与限制）、`README.md` / `README_en.md`、`doc/f_qwensvg模块设计.md`、`doc/spec/add-f-qwensvg/` 规格副本。
- 修改根 `cjpm.toml`（增加 `f_qwensvg` path 依赖）、根 `.modules`（`[include]` 登记 `f_qwensvg`）、根 README 模块表（中英同步）。

不修改 `f_svg` / `f_base` 的公开 API；不改动聚合根 shim；不引入第三方依赖。

## Capabilities

### New Capabilities

- `qwensvg-document`：统一文档解析、摘要、序列化、帧渲染与错误模型。
- `code-image`：CodeImage 的形状 / 分组 / 渐变索引与编辑、PNG 渲染。
- `code-video`：CodeVideo 的 CSS `@keyframes` 与 SMIL 动画采样和帧渲染。
- `code-language`：CodeLanguage 的排版文本与书法字形 / 笔顺提取和编辑。
- `code-audio`：CodeAudio 的 C-DCT 解码、WAV 输出与 MDCT 编码。

### Modified Capabilities

无。

## Impact

- 新增目录 `f_qwensvg/`（`cjpm.toml`、`src/`、`docs/`、`doc/`、中英文 README）。
- 修改根 `cjpm.toml` 与 `.modules`、根 `README.md` / `README_en.md`。
- 兼容性：纯新增，不影响既有模块与调用方；音频规范格式对未在官方公开的字段采用别名兼容，详见技术文档 6.3 节。
- 验收：受影响模块 `cjpm build` 与全量 `cjpm test` 通过；`openspec validate add-f-qwensvg --strict` 通过。
