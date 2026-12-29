# f_qwensvg

**Qwen-SVG 纯代码多模态表征**模块：用一份 SVG 代码文档承载 CodeImage、CodeVideo、CodeLanguage、CodeAudio 四类表征，提供统一解析、结构化检查、编辑、CSS 关键帧求值与 C-DCT 音频编解码。

> 技术背景、公式与代码格式规范见 [`docs/Qwen-SVG技术文档.md`](docs/Qwen-SVG技术文档.md)。
> 千问官方技术文档存档（中英文 README、技术报告 PDF、官方博客）见 [`docs/official/`](docs/official/)，文档索引见 [`docs/README.md`](docs/README.md)。
> 模块设计见 [`doc/f_qwensvg模块设计.md`](doc/f_qwensvg模块设计.md)。

## 依赖

```
f_qwensvg
├── f_svg      SVG 文档模型、解析、序列化、渲染与 SMIL 时间线
└── f_base     BaseException
```

模块内部：根包只放置统一入口 `QwenSvgDocument`，它依赖四个视图子包与 `base`；`image` / `language` / `audio` / `video` 只依赖 `base`，互不依赖。

## 安装

模块随 fountain 仓库发布，版本与仓库一致（当前 `1.3.2030`）：

```toml
[dependencies]
  "fountain::f_qwensvg" = { path = "../fountain/f_qwensvg" }
```

## 包布局

原单一的 `fountain::f_qwensvg` 包已按职责拆分，不保留根包重导出；请按所需能力显式导入对应子包：

| 包 | 公开类型 | 职责 |
|---|---|---|
| `fountain::f_qwensvg` | `QwenSvgDocument` | 统一解析入口，聚合四类视图与摘要 |
| `fountain::f_qwensvg.base` | `QwenSvgException`、`QwenSvgErrorKind`、`QwenSvgSummary` | 统一异常、错误类别、文档摘要与共享内部工具 |
| `fountain::f_qwensvg.image` | `CodeImage`、`CodeImageShape` | 形状 / 分组 / 渐变索引、按 id 编辑与 PNG 渲染 |
| `fountain::f_qwensvg.language` | `CodeLanguage`、`CodeLanguageText`、`CodeLanguageStroke`、`CodeLanguageGlyph` | 排版文本与书法字形 / 笔顺 |
| `fountain::f_qwensvg.audio` | `CodeAudio`、`AudioCodeBuilder`、`AudioBin`、`BandKnot`、`BandEnvelope`、`CosineFrame`、`AudioDecodeOptions`、`CodeAudioEncodeOptions` | C-DCT 解码、WAV 输出、MDCT 编码与纯计算构造 |
| `fountain::f_qwensvg.video` | `CodeVideo`、`CssAnimation`、`CssKeyframesRule`、`CssKeyframeStop` | SMIL + CSS `@keyframes` 采样与帧渲染 |

跨子包共享但仅限模块内部使用的函数、常量与视图构造器声明为 `protected`，模块外部只能使用上表的 `public` 类型与方法。

## 快速开始

### 统一解析一份 SVG

```cangjie
import fountain::f_qwensvg.QwenSvgDocument

let scene = QwenSvgDocument.parse(svgText)
let summary = scene.summary()
println("shapes=${summary.shapes}, glyphs=${summary.glyphs}, cosines=${summary.cosineFrames}")
```

### CodeImage：查找与编辑

```cangjie
import fountain::f_qwensvg.image.*

let image: CodeImage = scene.image()
image.setFill("petal", "#8e6bbf")
image.setOpacity("glass", 0.6)
let png = image.renderPng(800, 600)
```

### CodeVideo：按时刻采样（SMIL + CSS @keyframes）

```cangjie
import fountain::f_qwensvg.video.*
import fountain::f_svg.SvgRenderOptions

let video: CodeVideo = scene.video()
let frame = video.sample(0.4)
let png = video.renderFramePng(0.4, options: SvgRenderOptions(width: 400, height: 300))
```

### CodeLanguage：排版文本与书法笔顺

```cangjie
import fountain::f_qwensvg.language.*

let language: CodeLanguage = scene.language()
let texts = language.texts()
language.setContent(0, "春眠不觉晓")
let glyph = language.glyphByCharacter("春").getOrThrow()
let strokes = glyph.strokes()
```

### CodeAudio：C-DCT 解码与 WAV 输出

```cangjie
import fountain::f_qwensvg.audio.*

let audio = CodeAudio.parse(audioSvg).getOrThrow()
let samples = audio.decode()
let wav = audio.toWav()
```

### CodeAudio：从 PCM 编码为 `<audio>` 片段

```cangjie
import fountain::f_qwensvg.audio.*

let code = CodeAudio.encode(samples, sampleRate: 16000)
let audioTag = code.toSvg()
```

### CodeAudio：纯计算生成 `<audio>` 代码（无需先有音频）

```cangjie
import fountain::f_qwensvg.audio.*

let code = AudioCodeBuilder(sampleRate: 16000, windowN: 512, samples: 24000)
    .addTone(frequency: 523.25, at: 0.0, duration: 0.3, gainDb: -6.0)
    .addChord(frequencies: [261.63, 329.63, 392.0], at: 0.4, duration: 0.6)
    .addBandNoise(index: 0, knots: [(0.0, -36.0), (1.0, -30.0)])
    .build()
let audioTag = code.toSvg()
let wav = code.toWav()
```

## 能力范围

| 类别 | 能力 |
|---|---|
| CodeImage | 形状 / 分组 / 渐变索引、按 id 修改填充与透明度、PNG 渲染 |
| CodeVideo | `<animateTransform>` 经 `f_svg::SvgTimeline`；CSS `@keyframes` 解析与采样、`steps()` / 缓动、帧渲染 |
| CodeLanguage | `<text>` 排版提取与改写；`data-glyph` 字形、`ink` 轮廓、`median` 笔顺提取与笔顺指引 SVG |
| CodeAudio | `<audio>` / `<cosine>` / `<band>` 解析、q9 权重、C-DCT 重叠相加合成、确定性噪声包络、峰值限幅、WAV 输出、MDCT 编码与打包、`AudioCodeBuilder` 纯计算构造音调 / 和弦 / 频带噪声 |

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- `AudioBin`：`let bin: Int64`、`let q: Int64`
- `AudioDecodeOptions`：`let noiseSeed: UInt64`、`let peakLimit: Bool`、`let peakThreshold: Float64`
- `BandEnvelope`：`dbAt`（func）
- `BandKnot`：`let db: Float64`、`let time: Float64`
- `CodeAudio`：`bandCount`（func）、`bands`（func）、`baseGainDb`（func）、`declaredSamples`（func）、`frameCount`（func）、`frames`（func）、`noiseSeed`（func）、`peakLimit`（func）、`peakThreshold`（func）、`profile`（func）
- `CodeAudioEncodeOptions`：`let groupSize: Int64`、`let maxBins: Int64`
- `CodeImage`：`elementById`（func）、`gradients`（func）、`groups`（func）、`paths`（func）、`setTransform`（func）
- `CodeImageShape`：`let element: SvgElement`、`let fill: ?String`、`let id: ?String`、`let opacity: ?Float64`、`let stroke: ?String`、`let tag: String`、`let usesGradient: Bool`
- `CodeLanguage`：`glyphById`（func）、`strokeGuideSvg`（func）
- `CodeLanguageGlyph`：`let character: String`、`let id: ?String`、`inkElementOrNone`（func）、`inkPath`（func）、`let transform: ?String`
- `CodeLanguageStroke`：`let element: SvgElement`、`let order: Int64`、`let region: ?String`
- `CodeLanguageText`：`let content: String`、`let element: SvgElement`、`let fill: ?String`、`let fontFamily: ?String`、`let fontSize: Float64`、`let letterSpacing: ?Float64`、`let x: Float64`、`let y: Float64`
- `CodeVideo`：`animations`（func）、`keyframeNames`（func）、`warnings`（func）
- `CosineFrame`：`let baseGainDb: Float64`、`binFrequency`（func）、`entries`（func）、`let gainOffsetDb: Float64`、`weight`（func）
- `CssAnimation`：`let delay: Float64`、`let direction: String`、`let fillMode: String`、`let iterationCount: Float64`、`let name: String`、`let selector: String`、`let timingFunction: String`
- `CssKeyframeStop`：`let declarations: HashMap<String, String>`、`let offset: Float64`、`valueOf`（func）
- `CssKeyframesRule`：`let name: String`、`let stops: ArrayList<CssKeyframeStop>`
- `QwenSvgDocument`：`audios`（func）、`svgDocument`（func）
- `QwenSvgException`：`let kind: QwenSvgErrorKind`
- `QwenSvgSummary`：`let animations: Int64`、`let audioElements: Int64`、`let bands: Int64`、`let gradients: Int64`、`let groups: Int64`、`let keyframeRules: Int64`
