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

## 安装

模块随 fountain 仓库发布，版本与仓库一致（当前 `1.3.2029`）：

```toml
[dependencies]
  "fountain::f_qwensvg" = { path = "../fountain/f_qwensvg" }
```

## 快速开始

### 统一解析一份 SVG

```cangjie
import fountain::f_qwensvg.*

let scene = QwenSvgDocument.parse(svgText)
let summary = scene.summary()
println("shapes=${summary.shapes}, glyphs=${summary.glyphs}, cosines=${summary.cosineFrames}")
```

### CodeImage：查找与编辑

```cangjie
let image = scene.image()
image.setFill("petal", "#8e6bbf")
image.setOpacity("glass", 0.6)
let png = image.renderPng(800, 600)
```

### CodeVideo：按时刻采样（SMIL + CSS @keyframes）

```cangjie
import fountain::f_svg.SvgRenderOptions

let frame = scene.video().sample(0.4)
let png = scene.video().renderFramePng(0.4, options: SvgRenderOptions(width: 400, height: 300))
```

### CodeLanguage：排版文本与书法笔顺

```cangjie
let texts = scene.language().texts()
scene.language().setContent(0, "春眠不觉晓")
let glyph = scene.language().glyphByCharacter("春").getOrThrow()
let strokes = glyph.strokes()
```

### CodeAudio：C-DCT 解码与 WAV 输出

```cangjie
let audio = QwenSvgDocument.parse(audioSvg).audio().getOrThrow()
let samples = audio.decode()
let wav = audio.toWav()
```

### CodeAudio：从 PCM 编码为 `<audio>` 片段

```cangjie
let code = CodeAudio.encode(samples, sampleRate: 16000)
let audioTag = code.toSvg()
```

### CodeAudio：纯计算生成 `<audio>` 代码（无需先有音频）

```cangjie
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
