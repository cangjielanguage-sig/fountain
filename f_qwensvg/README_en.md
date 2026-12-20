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

Inside the module, the root package contains only the unified entry `QwenSvgDocument`, which depends on the four view subpackages and `base`. The `image` / `language` / `audio` / `video` subpackages depend only on `base` and never on one another.

## Install

The module ships with the fountain repository; its version tracks the repository (currently `1.3.2030`):

```toml
[dependencies]
  "fountain::f_qwensvg" = { path = "../fountain/f_qwensvg" }
```

## Package layout

The former single `fountain::f_qwensvg` package is split by responsibility, with no root re-exports; import the relevant subpackages explicitly:

| Package | Public types | Responsibility |
|---|---|---|
| `fountain::f_qwensvg` | `QwenSvgDocument` | Unified parsing entry that aggregates the four views and summary |
| `fountain::f_qwensvg.base` | `QwenSvgException`, `QwenSvgErrorKind`, `QwenSvgSummary` | Shared exception model, error kinds, summary and internal utilities |
| `fountain::f_qwensvg.image` | `CodeImage`, `CodeImageShape` | Shape / group / gradient index, id-based edits and PNG rendering |
| `fountain::f_qwensvg.language` | `CodeLanguage`, `CodeLanguageText`, `CodeLanguageStroke`, `CodeLanguageGlyph` | Typography text and calligraphy glyphs / strokes |
| `fountain::f_qwensvg.audio` | `CodeAudio`, `AudioCodeBuilder`, `AudioBin`, `BandKnot`, `BandEnvelope`, `CosineFrame`, `AudioDecodeOptions`, `CodeAudioEncodeOptions` | C-DCT decode, WAV output, MDCT encode and pure-computation builder |
| `fountain::f_qwensvg.video` | `CodeVideo`, `CssAnimation`, `CssKeyframesRule`, `CssKeyframeStop` | SMIL + CSS `@keyframes` sampling and frame rendering |

Helper functions, constants and view constructors shared across subpackages are `protected`: they are visible only inside the module, while external callers use the `public` types and methods listed above.

## Quick start

### Unified parsing

```cangjie
import fountain::f_qwensvg.QwenSvgDocument

let scene = QwenSvgDocument.parse(svgText)
let summary = scene.summary()
println("shapes=${summary.shapes}, glyphs=${summary.glyphs}, cosines=${summary.cosineFrames}")
```

### CodeImage: inspect and edit

```cangjie
import fountain::f_qwensvg.image.*

let image: CodeImage = scene.image()
image.setFill("petal", "#8e6bbf")
image.setOpacity("glass", 0.6)
let png = image.renderPng(800, 600)
```

### CodeVideo: sample SMIL + CSS @keyframes

```cangjie
import fountain::f_qwensvg.video.*
import fountain::f_svg.SvgRenderOptions

let video: CodeVideo = scene.video()
let frame = video.sample(0.4)
let png = video.renderFramePng(0.4, options: SvgRenderOptions(width: 400, height: 300))
```

### CodeLanguage: typography and calligraphy strokes

```cangjie
import fountain::f_qwensvg.language.*

let language: CodeLanguage = scene.language()
let texts = language.texts()
language.setContent(0, "春眠不觉晓")
let glyph = language.glyphByCharacter("春").getOrThrow()
let strokes = glyph.strokes()
```

### CodeAudio: C-DCT decode and WAV output

```cangjie
import fountain::f_qwensvg.audio.*

let audio = CodeAudio.parse(audioSvg).getOrThrow()
let samples = audio.decode()
let wav = audio.toWav()
```

### CodeAudio: encode PCM into an `<audio>` fragment

```cangjie
import fountain::f_qwensvg.audio.*

let code = CodeAudio.encode(samples, sampleRate: 16000)
let audioTag = code.toSvg()
```

### CodeAudio: pure-computation `<audio>` code (no input audio)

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

## Scope

| Family | Capabilities |
|---|---|
| CodeImage | Shape / group / gradient index, id-based fill and opacity edits, PNG rendering |
| CodeVideo | `<animateTransform>` via `f_svg::SvgTimeline`; CSS `@keyframes` parsing and sampling, `steps()` and easing, frame rendering |
| CodeLanguage | `<text>` typography extraction and rewrite; `data-glyph` glyphs, `ink` outlines, `median` strokes and a stroke guide SVG |
| CodeAudio | `<audio>` / `<cosine>` / `<band>` parsing, q9 weights, C-DCT overlap-add synthesis, deterministic band noise, peak limiting, WAV output, MDCT encoding and packing, `AudioCodeBuilder` for tones / chords / band noise without PCM |

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- `AudioBin`: `let bin: Int64`, `let q: Int64`
- `AudioDecodeOptions`: `let noiseSeed: UInt64`, `let peakLimit: Bool`, `let peakThreshold: Float64`
- `BandEnvelope`: `dbAt` (func)
- `BandKnot`: `let db: Float64`, `let time: Float64`
- `CodeAudio`: `bandCount` (func), `bands` (func), `baseGainDb` (func), `declaredSamples` (func), `frameCount` (func), `frames` (func), `noiseSeed` (func), `peakLimit` (func), `peakThreshold` (func), `profile` (func)
- `CodeAudioEncodeOptions`: `let groupSize: Int64`, `let maxBins: Int64`
- `CodeImage`: `elementById` (func), `gradients` (func), `groups` (func), `paths` (func), `setTransform` (func)
- `CodeImageShape`: `let element: SvgElement`, `let fill: ?String`, `let id: ?String`, `let opacity: ?Float64`, `let stroke: ?String`, `let tag: String`, `let usesGradient: Bool`
- `CodeLanguage`: `glyphById` (func), `strokeGuideSvg` (func)
- `CodeLanguageGlyph`: `let character: String`, `let id: ?String`, `inkElementOrNone` (func), `inkPath` (func), `let transform: ?String`
- `CodeLanguageStroke`: `let element: SvgElement`, `let order: Int64`, `let region: ?String`
- `CodeLanguageText`: `let content: String`, `let element: SvgElement`, `let fill: ?String`, `let fontFamily: ?String`, `let fontSize: Float64`, `let letterSpacing: ?Float64`, `let x: Float64`, `let y: Float64`
- `CodeVideo`: `animations` (func), `keyframeNames` (func), `warnings` (func)
- `CosineFrame`: `let baseGainDb: Float64`, `binFrequency` (func), `entries` (func), `let gainOffsetDb: Float64`, `weight` (func)
- `CssAnimation`: `let delay: Float64`, `let direction: String`, `let fillMode: String`, `let iterationCount: Float64`, `let name: String`, `let selector: String`, `let timingFunction: String`
- `CssKeyframeStop`: `let declarations: HashMap<String, String>`, `let offset: Float64`, `valueOf` (func)
- `CssKeyframesRule`: `let name: String`, `let stops: ArrayList<CssKeyframeStop>`
- `QwenSvgDocument`: `audios` (func), `svgDocument` (func)
- `QwenSvgException`: `let kind: QwenSvgErrorKind`
- `QwenSvgSummary`: `let animations: Int64`, `let audioElements: Int64`, `let bands: Int64`, `let gradients: Int64`, `let groups: Int64`, `let keyframeRules: Int64`
