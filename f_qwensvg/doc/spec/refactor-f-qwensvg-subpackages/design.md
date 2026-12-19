# Design: refactor-f-qwensvg-subpackages

## Context

`f_qwensvg` 当前是单一包 `fountain::f_qwensvg`，所有公开视图、统一文档、内部解析器与工具函数混在同一目录。目标是在不改变现有公开类型与方法语义的前提下拆分源码包，让四类代码各自独立，共享依赖单向汇入 `base`，并明确哪些跨包符号只在模块内部可用。

## Goals / Non-Goals

**Goals**

1. 建立 `fountain::f_qwensvg.base`、`.image`、`.language`、`.audio`、`.video` 五个明确子包，根包 `fountain::f_qwensvg` 只承载统一入口 `QwenSvgDocument`。
2. 保持四类视图及统一文档的全部既有行为与公开方法签名不变，完整测试回归通过。
3. 模块内部跨包共享的 API 使用 `protected`，模块外部只看到既有 `public` API。
4. 消除子包对根包的反向依赖，保证包依赖无环。
5. 同步中英文 README、技术文档与模块设计。

**Non-Goals**

- 不改 `f_qwensvg` 公开类型名、方法签名、异常类别或数值/解析语义。
- 不修改 `f_svg`、`f_base` 或其他模块。
- 不引入第三方依赖。
- 不保留根包兼容重导出层（改造类变更按新包路径一次性迁移）。

## Decisions

### D1：包布局与类型归属

| 包 | 源文件目录 | 公开类型 | 内部实现 |
|---|---|---|---|
| `fountain::f_qwensvg` | `src/` 根 | `QwenSvgDocument` | 根包测试 |
| `fountain::f_qwensvg.base` | `src/base/` | `QwenSvgException`、`QwenSvgErrorKind`、`QwenSvgSummary` | `QwenSvgUtil` 共享工具与常量、异常工厂 |
| `fountain::f_qwensvg.image` | `src/image/` | `CodeImage`、`CodeImageShape` | — |
| `fountain::f_qwensvg.language` | `src/language/` | `CodeLanguage`、`CodeLanguageText`、`CodeLanguageStroke`、`CodeLanguageGlyph` | 笔顺稳定排序等 |
| `fountain::f_qwensvg.audio` | `src/audio/` | `CodeAudio`、`AudioBin`、`BandKnot`、`BandEnvelope`、`CosineFrame`、`AudioDecodeOptions`、`CodeAudioEncodeOptions`、`AudioCodeBuilder` | `CodeAudioParser`、`CodeAudioDct` |
| `fountain::f_qwensvg.video` | `src/video/` | `CodeVideo`、`CssAnimation`、`CssKeyframesRule`、`CssKeyframeStop` | `CssTransform`、CSS 内部解析结构 |

`QwenSvgDocument` 同时持有/返回四类视图，必须依赖四个子包，因此留在根包；若放入 `base` 会造成 `base` 与视图子包循环依赖。`QwenSvgSummary` 不依赖任何视图，属于共享模型，放 `base`。

### D2：依赖方向

```
fountain::f_qwensvg (QwenSvgDocument)
  ├── base
  ├── image ────┐
  ├── language ─┼──> base ──> f_svg ──> f_xml
  ├── audio ────┤             └──────> f_base
  └── video ────┘
```

- 四个视图子包只依赖 `base` 与标准库/`f_svg`，彼此不依赖，也不依赖根包。
- `base` 不依赖任何视图子包或根包。
- 为避免 `CodeAudio.parse(svgText)` 通过 `QwenSvgDocument.parse` 反向依赖根包，把「`SvgParser.parse` 失败包装为 `QwenSvgException(ParseError, path: "document.parse")`」抽到 `base` 的 `protected` 解析包装（文本/字节/路径三个重载）；`QwenSvgDocument` 与 `CodeAudio.parse` 共用，异常消息与 `path` 保持原样。

### D3：跨子包内部 API 使用 `protected`

`internal` 仅在定义包及其子包内可见，无法让 `base` 或视图包之间共享内部实现；`protected` 在同一模块的所有包中可见且不会暴露给模块外部。以下声明改为 `protected`：

- `QwenSvgUtil.cj` 中所有跨包使用的常量与函数（数值/时间解析、格式化、XML 转义、DOM 遍历、类名匹配、SVG 解析包装）；仅文件内部使用的私有 helper 保持 `private`。
- `QwenSvgException.cj` 中的 `qwenInvalidArgument` / `qwenInvalidAttribute` / `qwenInvalidAudio` / `qwenInvalidAnimation`。
- `QwenSvgSummary` 的构造器（仅由根包 `QwenSvgDocument.summary()` 调用）。
- `CodeImage`、`CodeLanguage`、`CodeVideo` 的 `init(document: SvgDocument)`（由根包 `QwenSvgDocument` 构造，测试也可直接构造）。
- 仍只在本包内使用的解析器函数（如 `parseBinsText`、`packBinsText`、`codeAudioBasis`、`normalizeTimingFunction`、`applyTimingFunction`、`parseCssTransform` 等）保持 `internal`，不扩大可见性。

### D4：公开 API 与导入路径

不保留 `import fountain::f_qwensvg.*` 的兼容重导出；文档与示例统一使用精确包路径：

```cangjie
import fountain::f_qwensvg.QwenSvgDocument
import fountain::f_qwensvg.base.*       // 异常、错误类别、摘要
import fountain::f_qwensvg.image.*      // CodeImage 等
import fountain::f_qwensvg.language.*
import fountain::f_qwensvg.audio.*
import fountain::f_qwensvg.video.*
```

模块外部只能访问 `public` 声明；`protected` 工具/构造器不出现在外部 API 文档中。

### D5：测试布局

测试随所属包迁移：`base`、`image`、`language`、`audio`、`video` 各自的 `*_test.cj` 放在对应子目录，统一文档并发/集成测试留在根目录。由于 `cjpm` 的库编译不会导出其他包的 `_test.cj` 符号，测试辅助（`qwenTestNear` / `qwenTestPNG` / `qwenTestExpectKind`）在各测试包内按需保留本地副本，不放进生产源码。

各视图单元测试直接经 `SvgParser.parse` 与 `protected` 构造器创建被测试图（或 `CodeAudio.parse`），不依赖根包 `QwenSvgDocument`，避免测试引入包循环；跨视图/统一入口行为由根包 `QwenSvgDocument_test` 覆盖。新增 `QwenSvgPackages_test.cj` 在根包显式导入全部子包并引用公开类型，验证外部导入路径与类型归属。

### D6：文档同步

- `README.md` / `README_en.md`：新增「包布局」章节，列出各包职责与公开类型；快速开始按能力补充对应 `import`；说明 `protected` 不是对外 API。
- `docs/Qwen-SVG技术文档.md`：新增包布局与导入约定说明，并保持 §7 统一文档描述一致。
- `doc/f_qwensvg模块设计.md`：更新目录结构、依赖图、包可见性决策、公开 API 分节标注与测试验收点。

## Risks / Trade-offs

- **包路径破坏性变更** → 按要求拆包且不留兼容壳；在 README 与设计文档显著说明新导入路径，一次性更新仓库内文档与测试。
- **`protected` 范围过宽可能暴露内部工具给同模块其他代码** → 只给确实跨子包使用的符号加 `protected`；仅本包使用的解析/量化 helper 保持 `internal`，不因测试方便而扩大。
- **测试辅助复制带来少量重复** → 仅三个短断言 helper，且 `_test.cj` 无法跨包导出；放在各测试包内，无生产代码影响。
- **`CodeAudio.parse` 改经 base 解析包装** → 复用与 `QwenSvgDocument.parse` 相同的 `SvgException` 包装逻辑与 `path`，由既有音频解析测试与统一文档测试回归覆盖。

## Migration Plan

1. 先移动 `base` 文件并调整共享声明为 `protected`，再移动四个视图子包与内部实现。
2. 根包 `QwenSvgDocument` 改为导入 `base` 与四个子包，`parse` 改用共享解析包装；`CodeAudio.parse` 不再引用根包。
3. 测试随包迁移，视图测试改为直接构造；新增显式导入公开类型的测试。
4. 同步文档与 OpenSpec 产物，WSL 下执行 `cjpm clean && cjpm build && cjpm test` 与 `openspec validate`。

## Open Questions

无。
