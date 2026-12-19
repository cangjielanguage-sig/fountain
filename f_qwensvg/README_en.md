# f_qwensvg

**Qwen-SVG pure-code multimodal representation** for fountain: one SVG code document carries CodeImage, CodeVideo, CodeLanguage and CodeAudio. The module provides unified parsing, structured inspection, editing, CSS keyframe evaluation and C-DCT audio codec.

> Background, formulas and the code format specification: [`docs/Qwen-SVG技术文档.md`](docs/Qwen-SVG技术文档.md).
> Archived official Qwen documents (Chinese/English README, technical report PDF, official blog): [`docs/official/`](docs/official/); document index: [`docs/README.md`](docs/README.md).
> Module design: [`doc/f_qwensvg模块设计.md`](doc/f_qwensvg模块设计.md).

## Dependencies

```
f_qwensvg
├── f_svg      SVG document model, parser, writer, renderer and SMIL timeline
└── f_base     BaseException
```

## Install

The module ships with the fountain repository; its version tracks the repository (currently `1.3.2029`):

```toml
[dependencies]
  "fountain::f_qwensvg" = { path = "../fountain/f_qwensvg" }
```

## Quick start

### Unified parsing

```cangjie
import fountain::f_qwensvg.*

let scene = QwenSvgDocument.parse(svgText)
let summary = scene.summary()
println("shapes=${summary.shapes}, glyphs=${summary.glyphs}, cosines=${summary.cosineFrames}")
```

### CodeImage: inspect and edit

```cangjie
let image = scene.image()
image.setFill("petal", "#8e6bbf")
image.setOpacity("glass", 0.6)
let png = image.renderPng(800, 600)
```

### CodeVideo: sample SMIL + CSS @keyframes

```cangjie
import fountain::f_svg.SvgRenderOptions

let frame = scene.video().sample(0.4)
let png = scene.video().renderFramePng(0.4, options: SvgRenderOptions(width: 400, height: 300))
```

### CodeLanguage: typography and calligraphy strokes

```cangjie
let texts = scene.language().texts()
scene.language().setContent(0, "春眠不觉晓")
let glyph = scene.language().glyphByCharacter("春").getOrThrow()
let strokes = glyph.strokes()
```

### CodeAudio: C-DCT decode and WAV output

```cangjie
let audio = QwenSvgDocument.parse(audioSvg).audio().getOrThrow()
let samples = audio.decode()
let wav = audio.toWav()
```

### CodeAudio: encode PCM into an `<audio>` fragment

```cangjie
let code = CodeAudio.encode(samples, sampleRate: 16000)
let audioTag = code.toSvg()
```

### CodeAudio: pure-computation `<audio>` code (no input audio)

```cangjie
let code = AudioCodeBuilder(sampleRate: 16000, windowN: 512, samples: 24000)
    .addTone(frequency: 523.25, at: 0.0, duration: 0.3, gainDb: -6.0)
    .addChord(frequencies: [261.63, 329.63, 392.0], at: 0.4, duration: 0.6)
    .addBandNoise(index: 0, knots: [(0.0, -36.0), (1.0, -30.0)])
    .build()
let audioTag = code.toSvg()
let wav = code.toWav()
```

## Scope

| Family | Capabilities |
|---|---|
| CodeImage | Shape / group / gradient index, id-based fill and opacity edits, PNG rendering |
| CodeVideo | `<animateTransform>` via `f_svg::SvgTimeline`; CSS `@keyframes` parsing and sampling, `steps()` and easing, frame rendering |
| CodeLanguage | `<text>` typography extraction and rewrite; `data-glyph` glyphs, `ink` outlines, `median` strokes and a stroke guide SVG |
| CodeAudio | `<audio>` / `<cosine>` / `<band>` parsing, q9 weights, C-DCT overlap-add synthesis, deterministic band noise, peak limiting, WAV output, MDCT encoding and packing, `AudioCodeBuilder` for tones / chords / band noise without PCM |
