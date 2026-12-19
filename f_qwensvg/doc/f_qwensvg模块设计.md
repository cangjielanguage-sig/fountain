# f_qwensvg 模块设计

## 1. 目标

把 Qwen-SVG 的纯代码多模态表征做成可复用的仓颉/`fountain` 模块：

- 解析一份同时包含 CodeImage / CodeVideo / CodeLanguage / CodeAudio 的 SVG 文档；
- 以显式类型暴露四类代码的结构，支持定位、修改与序列化回写；
- 对 CSS `@keyframes` 与 SMIL 动画在任意时刻求值并渲染帧；
- 对 CodeAudio 的 `<cosine>` / `<band>` 做 C-DCT 重叠相加合成、WAV 输出与 MDCT 编码；
- 不依赖模型权重、网络、脚本执行或第三方库。

非目标：

- 不实现 Qwen-SVG 模型推理或训练；
- 不重写 SVG 解析、路径模型、光栅化、SMIL 引擎（全部复用 `f_svg`）；
- 不实现完整 W3C CSS 级联、`transform-origin`、颜色动画或心理声学编码；
- 不修改 `f_svg` / `f_base` 的公开 API。

## 2. 依赖与边界

```
fountain::f_qwensvg (QwenSvgDocument)
  ├── fountain::f_qwensvg.base ──> f_svg ──> f_xml
  ├── fountain::f_qwensvg.image ─┘        └> f_base
  ├── fountain::f_qwensvg.language
  ├── fountain::f_qwensvg.audio
  └── fountain::f_qwensvg.video
```

- 模块 `f_qwensvg` 为动态链接库（`output-type = "dynamic"`），编译选项与 `f_chart` 对齐（`--dy-std -O2`，不启用 local mode）。
- 包边界：
  - 根包 `fountain::f_qwensvg` 只承载统一入口 `QwenSvgDocument`，依赖四个视图子包与 `base`；
  - `fountain::f_qwensvg.base` 承载统一异常、错误类别、摘要与共享解析/格式化/DOM 工具，不依赖根包或视图子包；
  - `fountain::f_qwensvg.image` / `.language` / `.audio` / `.video` 各自拥有视图与实现，仅依赖 `base` 与 `f_svg` / `f_base` / 标准库，彼此不依赖。
- 外部依赖仍为 `f_svg` 与 `f_base`：`f_svg` 负责 XML/SVG 文档模型、解析、序列化、几何与渲染；`f_qwensvg` 只负责 Qwen-SVG 语义层。
- `f_svg` 的未知元素会原样保留，`<audio>` / `<cosine>` / `<band>` 与 `data-*` 属性可直接沿用该机制。

## 3. 目录结构

```
f_qwensvg/
├── cjpm.toml
├── README.md / README_en.md
├── docs/
│   └── Qwen-SVG技术文档.md        官方资料整理、公式、代码格式规范
├── doc/
│   ├── f_qwensvg模块设计.md
│   └── spec/<change-name>/        OpenSpec 四件套副本
└── src/
    ├── QwenSvgDocument.cj         根包：统一解析入口与摘要
    ├── QwenSvgDocument_test.cj
    ├── QwenSvgDocumentConcurrency_test.cj
    ├── QwenSvgPackages_test.cj    显式导入六个包的公开类型契约测试
    ├── QwenSvgTestSupport_test.cj 根包测试辅助
    ├── base/
    │   ├── QwenSvgException.cj    异常、错误类别与异常工厂
    │   ├── QwenSvgSummary.cj      计数摘要
    │   ├── QwenSvgUtil.cj         共享解析包装、数值/时间工具与资源上限
    │   └── QwenSvgException_test.cj
    ├── image/
    │   ├── CodeImage.cj           CodeImage 索引与编辑
    │   ├── CodeImage_test.cj
    │   └── QwenSvgTestSupport_test.cj
    ├── language/
    │   ├── CodeLanguage.cj        CodeLanguage 文本与书法
    │   ├── CodeLanguage_test.cj
    │   ├── CodeLanguageReview_test.cj
    │   └── QwenSvgTestSupport_test.cj
    ├── audio/
    │   ├── CodeAudio.cj           CodeAudio 解析、合成、WAV、编码
    │   ├── CodeAudioParser.cj     <audio> / <cosine> / <band> 解析与序列化
    │   ├── CodeAudioDct.cj        C-DCT 基函数、MDCT 分析、q9 量化
    │   ├── AudioCodeBuilder.cj    纯计算构造 <audio> 代码
    │   ├── *_test.cj
    │   └── QwenSvgTestSupport_test.cj
    └── video/
        ├── CodeVideo.cj           CodeVideo 采样（SMIL + CSS）
        ├── CssAnimation.cj        CSS @keyframes / animation 解析与求值
        ├── CssTransform.cj        CSS transform 解析与插值
        ├── *_test.cj
        └── QwenSvgTestSupport_test.cj
```

一个公开类型一个源文件。仅本包内使用的辅助实现保持 `internal` 或 `private`；跨子包共享但不对模块外公开的符号使用 `protected`（见 D10）。

## 4. 关键设计决策

### D1. 复用 `f_svg` 的文档模型与渲染

`QwenSvgDocument` 持有 `SvgDocument`，解析走 `SvgParser.parse`，写回走 `writeSvgString`，渲染走 `renderToPng`，SMIL 采样走 `SvgTimeline`。`CodeImage` / `CodeVideo` / `CodeLanguage` / `CodeAudio` 都是该文档的语义视图，不复制 DOM。

### D2. 语义分类基于元素与属性，而不是位置

- CodeImage：所有可绘制形状（`path` / `rect` / `circle` / `ellipse` / `line` / `polyline` / `polygon`）及 `<g>` / 渐变。
- CodeVideo：`<animate*>` / `<set>` 等 SMIL 元素 + `<style>` 中 `@keyframes` 规则与 `animation*` 声明。
- CodeLanguage：`<text>` 元素；含 `data-glyph` / `data-text` 的 `<g>`，其 `path.ink` 与 `path.median`（`data-order`）。
- CodeAudio：`<audio>` 元素下的 `<cosine>` / `<band>`（及承载 `gainDb` 的 `<g>` 组）。
- 同一元素可被多个视图观察到（如书法的 `path` 也是形状），各视图职责独立，不做互斥切分。

### D3. CSS 动画自行求值并叠加在 SMIL 之上

`f_svg::SvgTimeline` 不解释 CSS 动画。`CodeVideo.sample(t)` 先经 `SvgTimeline.sample(t)` 得到 SMIL 快照，再对快照应用 CSS `@keyframes` 插值结果（设置 `transform` / `opacity` 等属性），返回新的 `SvgDocument`，不修改原文档。解析错误分两类：结构性错误（无效时间、无效百分比）抛 `QwenSvgException(InvalidAnimation)`；未知属性 / 未知选择器忽略但记录到 `warnings`。

### D4. 选择器匹配保持最小但可组合

支持 `#id`、`.class`、`tag`、`tag.class`、`#id.class` 与逗号分隔列表；带组合符（空格 / `>` / `+` / `~`）时取最后一个简单选择器。足以覆盖官方示例中的 `.kf_*`、`#id` 用法。

### D5. C-DCT 严格按论文公式实现

- 窗口 `2N`、跳长 `N`；解析帧地址 `hopIndex = round(at·fs/N)`；帧起点 `(hopIndex-1)·N`。
- 基函数与窗、中心频率、q9 权重严格按技术报告公式 (1)–(3)。
- 背景成分：`<band>` 包络在 dB 域插值，确定性 LCG 噪声填充未被主成分覆盖的频点；频带默认按 `N` 均分 11 段，可用 `from` / `to` 覆盖。
- 编码：MDCT 分析 `a_k=(2/N) Σ x ψ_k`，16 帧一组选择整数 `gainDb` 与每帧 `gainOffsetDb`，q9 量化、`maxBins` 选峰、连续频点打包（每段最多 16 个系数）。
- 波形与 WAV 统一使用 `Array<Float64>`（[-1,1] 附近，限幅后不超过阈值），WAV 为 16-bit 单声道 PCM。

### D6. 代码格式兼容别名

官方未公开完整 `<audio>` 属性表与解码器，本模块以 `docs/Qwen-SVG技术文档.md` 第 6.3 节为规范，并对常见别名（如 `data-sr` / `sample-rate` / `sr`）做宽容解析；序列化一律写规范名。

### D7. 异常模型

`QwenSvgException` 继承 `f_base::BaseException`；`QwenSvgErrorKind`：`ParseError`、`InvalidAttribute`、`InvalidAudio`、`InvalidAnimation`、`InvalidLanguage`、`InvalidArgument`。`path` 保存出错定位（元素路径或属性路径），拼入消息。解析合法性和参数校验失败都抛该异常；不吞掉 `f_svg::SvgException`（包装为 `ParseError`）。

### D8. 测试布局

测试随所属包迁移：`base`、`image`、`language`、`audio`、`video` 各自在对应目录放置 `*_test.cj`，根包放置统一文档、并发与包契约测试。每个公开类配 `*_test.cj`，使用 `std.unittest` 的 `@Test` / `@TestCase` / `@Assert`；测试内嵌最小 SVG 字符串，不依赖外部文件或网络。视图单元测试直接经 `SvgParser.parse` 与受保护构造器（或 `CodeAudio.parse`）创建视图，不依赖根包以避免包循环；跨视图与统一入口行为由根包 `QwenSvgDocument_test` 覆盖。由于 `cjpm` 的库编译不会跨包导出 `_test.cj`，三个断言辅助函数（`qwenTestNear` / `qwenTestPNG` / `qwenTestExpectKind`）在各测试包内按需保留本地副本，不放入生产源码。

### D9. AudioCodeBuilder 直接解析投影

`AudioCodeBuilder` 不经过 PCM 输入：它在 `build()` 内对目标解析信号 `x(t)` 逐帧投影 `a_k = (2/N)·Σ x(t_r)·ψ(r,k)`，预计算 `2N × N` 基函数表，再复用 q9 量化与 16 帧分组增益。音调带 5 ms 线性淡入淡出；和弦通过多音调叠加；频带噪声用空帧 + `<band>` 包络表达；`samples = 0` 时按音调终点与包络最大时间的较大值推断采样点数。选择解析投影而非“先算 PCM 再 encode”是为了让代码生成路径不分配 PCM 缓冲、语义更直接，结果与 `encode` 走同一量化规则。

### D10. 子包拆分、依赖方向与可见性

- **职责归属**：根包只保留 `QwenSvgDocument`；四个视图各自成包；`QwenSvgException`、`QwenSvgErrorKind`、`QwenSvgSummary` 与共享解析/格式化/DOM 工具迁入 `base`。`QwenSvgDocument` 同时返回四类视图，留在根包以避免 `base` 与视图子包循环依赖。
- **无环依赖**：根包依赖 `base` 与四个视图子包；四个视图子包只依赖 `base`，彼此不依赖；`base` 不依赖根包或任何视图子包。`CodeAudio.parse(svgText)` 改调 `base` 的共享解析包装 `qwenParseSvgText`，不再经 `QwenSvgDocument.parse`，并保持 `SvgException -> QwenSvgException(ParseError, path: "document.parse")` 的既有语义。
- **可见性**：`internal` 只覆盖本包及其子包，不能让兄弟子包访问；`protected` 在同一模块的所有包可见且不向模块外暴露。`base` 中跨子包使用的常量、工具函数、异常工厂、`QwenSvgSummary` 构造器，以及 `CodeImage` / `CodeLanguage` / `CodeVideo` 的文档构造器改为 `protected`；只在本包内使用的解析、量化与插值 helper 保持 `internal`。公共 API 仍为既有 `public` 类型与方法。
- **不设兼容重导出**：根包不 `public import` 子包，调用方按 README 与本设计显式导入 `base` 与对应视图子包。`QwenSvgPackages_test` 在根包显式导入六个包并引用公开类型，回归导入路径与类型归属。

## 5. 公开 API 草案

```cangjie
// fountain::f_qwensvg.base：异常与错误类别
public enum QwenSvgErrorKind <: Equatable<QwenSvgErrorKind> & ToString { ParseError | InvalidAttribute | InvalidAudio | InvalidAnimation | InvalidLanguage | InvalidArgument }
public class QwenSvgException <: BaseException { public let kind: QwenSvgErrorKind; public let path: String }

// fountain::f_qwensvg：统一入口
public class QwenSvgDocument {
    public static func parse(text: String): QwenSvgDocument
    public static func parse(bytes: Array<Byte>): QwenSvgDocument
    public static func parse(path: Path): QwenSvgDocument
    public func svgDocument(): SvgDocument
    public func image(): CodeImage
    public func video(): CodeVideo
    public func language(): CodeLanguage
    public func audio(): ?CodeAudio
    public func audios(): ArrayList<CodeAudio>
    public func summary(): QwenSvgSummary
    public func toSvg(): String
    public func renderFramePng(time: Float64, options!: SvgRenderOptions = SvgRenderOptions()): Array<Byte>
}

// fountain::f_qwensvg.base：文档摘要
public class QwenSvgSummary {
    public let shapes, groups, gradients, animations, keyframeRules, texts, glyphs, audioElements, cosineFrames, bands: Int64
}

// fountain::f_qwensvg.image：CodeImage
public class CodeImageShape { public let id: ?String; public let tag: String; public let fill: ?String; public let stroke: ?String; public let opacity: ?Float64; public let usesGradient: Bool; public let element: SvgElement }
public class CodeImage {
    public func shapes(): ArrayList<CodeImageShape>
    public func groups(): ArrayList<SvgElement>
    public func gradients(): ArrayList<SvgElement>
    public func paths(): ArrayList<SvgElement>
    public func elementById(id: String): ?SvgElement
    public func setFill(id: String, paint: String): Bool
    public func setOpacity(id: String, value: Float64): Bool
    public func setTransform(id: String, transform: String): Bool
    public func renderPng(width: Int64, height: Int64, background!: ?SvgColor = None): Array<Byte>
}

// fountain::f_qwensvg.video：CodeVideo 与 CSS 动画
public class CssKeyframeStop { public let offset: Float64; public let declarations: HashMap<String, String> }
public class CssKeyframesRule { public let name: String; public let stops: ArrayList<CssKeyframeStop> }
public class CssAnimation { public let selector: String; public let name: String; public let duration: Float64; public let delay: Float64; public let iterationCount: Float64; public let timingFunction: String; public let fillMode: String; public let direction: String }
public class CodeVideo {
    public func keyframes(): ArrayList<CssKeyframesRule>
    public func animations(): ArrayList<CssAnimation>
    public func keyframeNames(): ArrayList<String>
    public func duration(): Float64
    public func sample(time: Float64): SvgDocument
    public func renderFramePng(time: Float64, options!: SvgRenderOptions = SvgRenderOptions()): Array<Byte>
    public func warnings(): ArrayList<String>
}

// fountain::f_qwensvg.language：CodeLanguage
public class CodeLanguageText { public let content: String; public let x: Float64; public let y: Float64; public let fontSize: Float64; public let fontFamily: ?String; public let letterSpacing: ?Float64; public let fill: ?String }
public class CodeLanguageStroke { public let order: Int64; public let path: String; public let width: ?Float64; public let region: ?String }
public class CodeLanguageGlyph { public let id: ?String; public let character: String; public let transform: ?String; public func inkPath(): ?String; public func strokes(): ArrayList<CodeLanguageStroke>; public func inkElementOrNone(): ?SvgElement }
public class CodeLanguage {
    public func texts(): ArrayList<CodeLanguageText>
    public func glyphs(): ArrayList<CodeLanguageGlyph>
    public func glyphByCharacter(ch: String): ?CodeLanguageGlyph
    public func glyphById(id: String): ?CodeLanguageGlyph
    public func setContent(index: Int64, content: String): Bool
    public func strokeGuideSvg(glyphId: String): ?String
}

// fountain::f_qwensvg.audio：CodeAudio
public class AudioBin { public let bin: Int64; public let q: Int64 }
public class CosineFrame { public let at: Float64; public let gainOffsetDb: Float64; public let baseGainDb: Float64; public func entries(): ArrayList<AudioBin>; public func weight(bin: Int64): Float64; public func binFrequency(bin: Int64): Float64 }
public class BandKnot { public let time: Float64; public let db: Float64 }
public class BandEnvelope { public let index: Int64; public func knots(): ArrayList<BandKnot>; public func dbAt(time: Float64): Float64 }
public struct AudioDecodeOptions { public let peakLimit: Bool; public let peakThreshold: Float64; public let noiseSeed: UInt64 }
public struct CodeAudioEncodeOptions { public let maxBins: Int64; public let windowN: Int64; public let groupSize: Int64 }
public class CodeAudio {
    public static func parse(svgText: String): ?CodeAudio  // 经 base 共享解析包装，不依赖根包
    public static func encode(samples: Array<Float64>, sampleRate!: Int64 = 16000, options!: CodeAudioEncodeOptions = CodeAudioEncodeOptions()): CodeAudio
    public static func fromDocument(document: SvgDocument): ArrayList<CodeAudio>
    public func sampleRate(): Int64
    public func windowN(): Int64
    public func declaredSamples(): Int64
    public func profile(): String
    public func baseGainDb(): Float64
    public func peakLimit(): Bool
    public func peakThreshold(): Float64
    public func noiseSeed(): UInt64
    public func frameCount(): Int64
    public func bandCount(): Int64
    public func frames(): ArrayList<CosineFrame>
    public func bands(): ArrayList<BandEnvelope>
    public func duration(): Float64
    public func decode(options!: ?AudioDecodeOptions = None): Array<Float64>
    public func toWav(options!: ?AudioDecodeOptions = None): Array<Byte>
    public func toSvg(): String
}

// fountain::f_qwensvg.audio：AudioCodeBuilder
public class AudioCodeBuilder {
    public init(sampleRate!: Int64 = 16000, windowN!: Int64 = 512, samples!: Int64 = 0, maxBins!: Int64 = 32, peakLimit!: Bool = true, peakThreshold!: Float64 = 0.98, noiseSeed!: UInt64 = 0)
    public func addTone(frequency!: Float64, at!: Float64, duration!: Float64, gainDb!: Float64 = 0.0, amplitude!: Float64 = 1.0): AudioCodeBuilder
    public func addChord(frequencies!: Array<Float64>, at!: Float64, duration!: Float64, gainDb!: Float64 = 0.0, amplitude!: Float64 = 1.0): AudioCodeBuilder
    public func addBandNoise(index!: Int64, knots!: Array<(Float64, Float64)>, fromBin!: ?Int64 = None, toBin!: ?Int64 = None): AudioCodeBuilder
    public func build(): CodeAudio
    public func toSvg(): String
}
```

## 5.1 资源与语义边界（审查修复后）

- 音频上限：`sampleRate <= 192000`、`windowN <= 2048`、采样数 `<= 8,000,000`；解析超限 `InvalidAudio`，构造/编码/解码参数超限 `InvalidArgument`。`AudioCodeBuilder` 与 `CodeAudio.encode` 共用 `CodeAudioDct.cj` 中的 `audioGroupGainDb` / `audioFrameGainDb` / `audioFrameOffsetDb` / `audioQuantizeFrame`。
- 数值往返：`noiseSeed` 按 `UInt64` 十进制无损序列化；极小非零 `peakThreshold`/时间/负增益偏移使用精确十进制格式，不被折叠为 `0`。
- CSS 动画：支持属性集合见技术文档 §4.2；`duration`/`delay` 绝对值 ≤ `1e9`、正时长 ≥ `1e-9`、`iteration-count` ≤ `1,000,000`、`sample(time)` 限于 `0..1e9`；`<style>` ≤ 1,000,000 字节、单块偏移 ≤ 1024、声明 ≤ 256；无限 SMIL 使 `duration()` 返回正无穷；`sample()` 每次构建独立 `SvgTimeline`，CSS 告警在构造期冻结去重。
- 并发：`QwenSvgDocument.image()` / `video()` / `language()` 的惰性缓存由 `Mutex` 保护；`CodeLanguage.strokeGuideSvg` 对所有属性值做 XML 属性转义。

## 6. 验收与测试点

- 解析：统一 SVG 摘要计数、异常包装、`parse → toSvg → parse` 后四类视图一致。
- CodeImage：形状/分组/渐变/渐变引用/透明度提取；`setFill` / `setOpacity` / `setTransform` 后序列化生效；`renderPng` 输出 PNG 魔数；无效 opacity 抛异常。
- CodeVideo：CSS `@keyframes` 解析；线性插值、`steps(1,end)` 离散切换、多关键帧、`iteration-count` / `delay` / `fill-mode`；`translate` / `rotate` / `scale` 插值；`sample` 不修改原文档并生成新文档；与 `animateTransform` 叠加；`duration` 计算；帧 PNG。
- CodeLanguage：多语种 `<text>` 提取与改写；`data-glyph` 字形、`ink`、`median` 按 `data-order` 排序；`glyphByCharacter`；笔顺指引 SVG 含有序路径。
- CodeAudio：`<audio>` / `<cosine>` / `<band>` 解析（含别名）；q9 权重公式；基函数中心频率；单帧合成与解析公式一致；两帧重叠相加；增益分组；包络 dB 插值；确定性噪声；峰值限幅；WAV RIFF 头与采样值；MDCT 编码往返误差；`bins` 连续频点打包与 16 个上限；序列化。
- AudioCodeBuilder：默认/空构建、构造与 add 参数校验；单音调频点与正弦相关度；和弦双频点；幅度/增益电平比例；重复构建与序列化确定；仅频带噪声的时长推断与确定性解码；频带 from/to 边界；音调+噪声序列化往返与显式 samples 优先。
- 包布局：`QwenSvgPackages_test` 显式导入根包与五个子包并引用公开类型；四个视图子包生产源码不引用根包，依赖方向为 `root -> views -> base`；全量 `cjpm test` 与 `cjpm build` 零失败，`f_qwensvg/src` 零 warning。

## 7. 发布与文档

- 根 `cjpm.toml` 增加 path 依赖；根 `.modules` `[include]` 登记 `f_qwensvg`；根 README 模块表补充简介（中英同步）。
- 四件套规格副本落盘 `f_qwensvg/doc/spec/<change-name>/`（propose 后与 archive 后各一次）；本轮拆包对应 `refactor-f-qwensvg-subpackages`。
- README（中英）、技术文档与模块设计的包布局、导入示例和公开类型归属随源码同步维护。
- 完成实现后按 `opsx:verify` 校验并归档；不自动创建发布 tag。
