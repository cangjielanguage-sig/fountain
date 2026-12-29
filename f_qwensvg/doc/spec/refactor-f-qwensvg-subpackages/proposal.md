# refactor-f-qwensvg-subpackages

## Why

`f_qwensvg` 当前把 `CodeImage`、`CodeLanguage`、`CodeAudio`、`CodeVideo`、统一文档入口与共享工具全部放在单一包 `fountain::f_qwensvg` 中，调用方无法按代码类型只导入所需能力，模块内部也缺少清晰的依赖边界。需要按职责拆成 `f_qwensvg.image`、`f_qwensvg.language`、`f_qwensvg.audio`、`f_qwensvg.video` 四个子包，并把异常、摘要与通用解析/格式化工具集中到 `f_qwensvg.base`。

## What Changes

- 新增 `fountain::f_qwensvg.base`：包含 `QwenSvgException`、`QwenSvgErrorKind`、`QwenSvgSummary`，以及跨子包共享的 SVG 解析包装、数值/时间解析与格式化、XML 转义、DOM 遍历、资源上限常量。
- 新增 `fountain::f_qwensvg.image`：包含 `CodeImage`、`CodeImageShape` 及其测试。
- 新增 `fountain::f_qwensvg.language`：包含 `CodeLanguage`、`CodeLanguageText`、`CodeLanguageStroke`、`CodeLanguageGlyph` 及其测试。
- 新增 `fountain::f_qwensvg.audio`：包含 `CodeAudio`、`AudioBin`、`BandKnot`、`BandEnvelope`、`CosineFrame`、`AudioDecodeOptions`、`CodeAudioEncodeOptions`、`AudioCodeBuilder` 及 `CodeAudioParser`、`CodeAudioDct` 内部实现与测试。
- 新增 `fountain::f_qwensvg.video`：包含 `CodeVideo`、`CssAnimation`、`CssKeyframesRule`、`CssKeyframeStop` 及 `CssTransform` 内部实现与测试。
- 根包 `fountain::f_qwensvg` 只保留统一入口 `QwenSvgDocument`（及其测试）；它依赖 `base` 与四个子包，四个子包不反向依赖根包或彼此。
- 跨子包但仅限模块内部使用的声明（共享工具函数与常量、异常工厂、视图受保护构造器、`QwenSvgSummary` 构造器）统一改为 `protected`，不向模块外公开；公共 API 仍为 `public`。
- 移除根包兼容重导出：调用方改为显式导入 `fountain::f_qwensvg.base` 与对应的 `image` / `language` / `audio` / `video` 子包；同步更新 README、英文 README、技术文档与模块设计。

## Capabilities

### New Capabilities

- `qwensvg-packages`：规定 `f_qwensvg` 的子包划分、类型归属、依赖方向、`protected` 模块内跨包可见性约束与显式导入契约。

### Modified Capabilities

无（四类视图与统一文档的既有行为契约不变，仅包路径与模块内部可见性调整）。

## Impact

- 源码：`f_qwensvg/src/` 下 24 个源码/测试文件按 `base`、`image`、`language`、`audio`、`video` 子目录与根目录重排，`package` 声明与 `import` 相应调整；`QwenSvgUtil.cj` 增加共享 SVG 解析包装，`CodeAudio.parse` 改为直接经共享解析包装构造，避免对根包的循环依赖。
- 文档：`f_qwensvg/README.md`、`f_qwensvg/README_en.md`、`f_qwensvg/docs/Qwen-SVG技术文档.md`、`f_qwensvg/doc/f_qwensvg模块设计.md`。
- 兼容性：包导入路径发生破坏性调整，不保留根包重导出壳；公开类型名、方法签名与行为保持不变。
- 依赖：不修改 `f_svg` / `f_base`，不引入第三方依赖。
- 验收：`openspec validate refactor-f-qwensvg-subpackages --strict` 通过；WSL 下 `f_qwensvg` `cjpm clean && cjpm build && cjpm test` 成功且 `f_qwensvg/src` 无编译 warning。
