# f_qrcode

A pure Cangjie implementation of the **QR Code family plus styled/artistic rendering**:

| Capability | Entry | Notes |
|---|---|---|
| QR Code Model 2 | `QrEncoder.encode` + `QrFamily.QrModel2` | ISO/IEC 18004, versions 1–40, L/M/Q/H, Numeric / Alphanumeric / Byte / Kanji / Hanzi / ECI / FNC1 / Structured Append |
| Micro QR Code | `QrFamily.MicroQr` | M1–M4, all valid mode/error-correction combinations |
| rMQR Code | `QrFamily.Rmqr` | ISO/IEC 23941:2022, all 32 sizes, M/H, single mask |
| Styled rendering | `QrStyle` / `QrRenderOptions` | module shapes, finder styles, gradients, shaped backgrounds, logo, frame, shadow/glow, presets |
| Radial sun-code style | `QrStyle.sunCode()` + `QrLayout.Circular` | WeChat Mini Program Code look: circular canvas/background/clip, 72 radial rays (alternating long/short), three circular bullseye locators (top-left/top-right/bottom-left) + bottom-right auxiliary locator, center logo |
| Output | `QrCode.toSvg` / `saveSvg` / `toPng` / `savePng` | SVG through `f_svg` typed DOM + `SvgWriter`; PNG through `f_svg::SvgRenderer` + `SvgPngEncoder` |

> Requirements, design and milestones: [`docs/需求文档.md`](docs/需求文档.md), [`docs/技术文档.md`](docs/技术文档.md), and [`doc/spec/add-f-qrcode/`](doc/spec/add-f-qrcode/).

## Dependencies

```
f_qrcode
├── f_base          BaseException, string/byte helpers
├── f_svg           SVG DOM / SvgBuilder / SvgWriter / SvgRenderer / SvgPngEncoder
│   ├── f_xml
│   └── f_base
└── charset4cj      Shift_JIS / GB2312 charset conversion for Kanji / Hanzi (already used by the repo)
```

Use it from the fountain repo with a path dependency:

```toml
[dependencies]
  "fountain::f_qrcode" = { path = "../fountain/f_qrcode" }
```

`f_qrcode/cjpm.toml` declares `f_base`, `f_svg` and `cangjie_tpc::charset4cj = "1.0.5"`; the module version matches the repository (`1.3.2030`).

## Standard coverage

| Standard / symbology | Versions / sizes | Error correction | Modes |
|---|---|---|---|
| QR Code Model 2 (ISO/IEC 18004 / JIS X 0510) | 1–40 (21×21–177×177) | L / M / Q / H | Numeric, Alphanumeric, Byte, Kanji, Hanzi (GB/T 18284), ECI, FNC1 (first/second position), Structured Append |
| Micro QR Code (ISO/IEC 18004) | M1–M4 (11×11–17×17) | none (M1); L/M (M2/M3); L/M/Q (M4) | Numeric (M1–M4), Alphanumeric (M2+), Byte/Kanji (M3+) |
| rMQR Code (ISO/IEC 23941:2022) | 32 valid sizes (height 7/9/11/13/15/17 × width 27/43/59/77/99/139) | M / H | Numeric, Alphanumeric, Byte, Kanji |

Not covered: QR Model 1, proprietary formats (iQR / FrameQR / SQRC / LogoQ), the **official WeChat Mini Program Code (wxacode) protocol**, non-QR 2D symbologies (Data Matrix / Aztec / PDF417 / Han Xin) and bitmap decoding.

> **About the circular "WeChat Mini Program Code" look**: the official wxacode bit layout is proprietary and can only be produced by WeChat's server APIs. `f_qrcode` does not fake that protocol; it provides a **radial sun-code style** (`QrStyle.sunCode()` / `QrLayout.Circular`): circular canvas/background/clip; 72 radial rays spaced by 5° (even rays long, odd rays short, length ratio about `1 : 0.62`) carry the bit sequence from the non-finder area of the standard QR matrix, drawing dark bits as round-capped radial dashes; three circular bullseye locators sit at top-left/top-right/bottom-left (forming an isosceles right triangle, ring thickness ratio `0.8 : 1.2 : 1 : 1.2 : 0.8`) with an auxiliary locator at bottom-right; the center is reserved for a logo. This is a stylized visual layout that changes the standard square grid, so it is **not guaranteed to be readable by generic QR scanners or WeChat**.

## Quick start

```cangjie
import fountain::f_qrcode.*

let options = QrEncodeOptions()
options.version = Some(QrVersion.Model2(4))
options.ecc = QrEccLevel.M
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/getting-started", options: options)

let renderOptions = QrRenderOptions()
code.saveSvg("classic.svg", options: renderOptions)
code.savePng("classic.png", options: renderOptions)
```

Main entry points:

```cangjie
QrEncoder.encode(content: String, options!: QrEncodeOptions = QrEncodeOptions()): QrCode
QrEncoder.encodeBytes(data: Array<Byte>, options!: QrEncodeOptions = QrEncodeOptions()): QrCode
QrEncoder.encodeSegments(segments: Array<QrSegment>, options!: QrEncodeOptions = QrEncodeOptions()): QrCode
QrEncoder.encodeStructured(content: String, options!: QrEncodeOptions = QrEncodeOptions()): Array<QrCode>
QrEncoder.capacityBits(version: QrVersion, ecc: ?QrEccLevel): Int64
QrEncoder.supportedModes(version: QrVersion, ecc: ?QrEccLevel): Array<QrMode>
```

`QrCode`: `family()` / `version()` / `ecc()` / `mask()` / `width()` / `height()` / `quietZone()` / `moduleAt(x, y)` / `isFunctionModule(x, y)` / `matrix()` / `segments()` / `eci()` / `structuredAppend()` / `warnings()` / `toSvg` / `saveSvg` / `toPng` / `savePng`.

### Encoding options `QrEncodeOptions`

| Field | Type | Default | Notes |
|---|---|---|---|
| `family` | `QrFamily` | `QrModel2` | `QrModel2` / `MicroQr` / `Rmqr` |
| `version` | `?QrVersion` | `None` | Auto-select the smallest feasible version when omitted; helpers `QrVersion.v(n)`, `m(n)`, `rmqr(h, w)` |
| `ecc` | `QrEccLevel` | `M` | Model 2: L/M/Q/H; Micro: L/M/Q (`H` throws `Unsupported`, M1 ignores it); rMQR: M/H |
| `mask` | `?Int64` | `None` | `None` scores automatically; Model 2 accepts 0–7, Micro 0–3 |
| `mode` | `?QrMode` | `None` | Force one segment mode (Numeric / Alphanumeric / Byte / Kanji / Hanzi); `None` uses auto segmentation/heuristics |
| `encoding` | `QrTextEncoding` | `Utf8` | `Utf8` / `Iso8859_1` / `ShiftJis` / `Gb2312` |
| `eci` | `?Int64` | `None` | Write an ECI header (0..999999, encoded in 8/16/24 bits) |
| `gs1` | `Bool` | `false` | Inserts the FNC1 first-position indicator; does not auto-escape `%` |
| `structuredAppend` | `?QrStructuredAppendInfo` | `None` | Single-symbol SA info (`index` / `total` / `parity` are read-only); `encodeStructured` splits automatically |
| `optimizeSegments` | `Bool` | `true` | Auto mixed segmentation for Model 2 when `mode = None` |
| `boostEcc` | `Bool` | `false` | Boost error correction as high as the fixed version allows (L→M→Q→H) |

### Segments `QrSegment`

- Fields: `mode: QrMode`, `charCount: Int64`, `bitLength: Int64` (**data bits only**, excluding mode indicator, character count and Hanzi subset header).
- Factories: `QrSegment.numeric(text)`, `alphanumeric(text)`, `bytes(data)`, `text(text, encoding!)`, `kanji(text)`, `hanzi(text)`, `eci(assignment)`, `fnc1FirstPosition()`, `fnc1SecondPosition(applicationIndicator)`.

### Other public types and helpers

- `QrMatrix(width, height)`: width/height restricted to `1..177` (otherwise `InvalidArgument`); `width()`, `height()`, `get(x, y)`, `set(x, y, dark)`, `withQuietZone(modules)` (returns a new matrix), `toLines()` (`#` dark / `.` light).
- `QrStructuredAppendInfo(index!, total!, parity!)`: all fields are read-only `let` and safe to share.
- `QrTextEncoding`: `Utf8`, `Iso8859_1`, `ShiftJis`, `Gb2312`.
- `QrStyleValidator.contrastRatio(foreground, background)`: returns WCAG contrast; invalid colors throw `InvalidArgument`.
- `QrStyle.circular` (equivalent to `QrLayout.Circular`, enables the radial sun-code layout) and `moduleInset` (default 0.0, recommended `< 0.45`; `Connected` suggests `<= 0.25`).

### Behavior boundaries and breaking changes

- **Padding and golden vectors**: Model 2 / Micro M2/M4 no longer append 8 extra `0` bits when the data bitstream is already byte-aligned (padding length `(8 - len % 8) % 8`), so matrices for aligned inputs change compared with earlier builds; golden vectors are generated by `f_qrcode/tools/gen_golden_vectors.py` (which patches `segno` for ISO padding and records reference versions and an input-manifest SHA-256 in the file header).
- **GS1/FNC1**: `gs1 = true` only writes the FNC1 first-position indicator and does not rewrite `%`; callers must escape per ISO/IEC 18004 (for example an Alphanumeric literal `%` is written as `%%`).
- **`QrCode.warnings()` contract**: returns a defensive copy of encoding/construction warnings only (currently always empty); style warnings come exclusively from `QrStyleValidator.validate(code, options)`, and `strict = true` makes `toSvg`/`toPng` throw `StyleUnsafe`. `segments()` / `warnings()` return defensive copies and `QrStructuredAppendInfo` fields are read-only (BREAKING).
- **Logo safety**: when the centered logo clear/image box overlaps function patterns, validation reports `LogoOverlapsFunctionPattern`; rendering deterministically shrinks it to avoid function patterns (or skips the logo when it cannot fit), and `strict = true` throws `StyleUnsafe`; `logo.ratio <= 0` emits no logo-related warnings. The circular sun-code layout skips this overlap check.
- **Input limits**: `encode` accepts at most 11812 UTF-8 bytes / 7089 characters per symbol (tighter per explicit mode: Numeric 7089, Alphanumeric 4296, Byte UTF-8 2953 / others 5906 bytes, Kanji/Hanzi 5451 bytes); `encodeBytes` accepts at most 2953 bytes; `encodeStructured` accepts at most 113424 UTF-8 bytes (16 symbols); exceeding limits throws `DataTooLong` before large allocations.
- **`QrStyleWarningKind`**: new member `LogoOverlapsFunctionPattern`; exhaustive downstream matches must add a branch (BREAKING).

## Styling

| Feature | Entry |
|---|---|
| Module shapes | `QrModuleShape`: `Square`, `RoundedSquare(radius)`, `Circle`, `Diamond`, `Triangle`, `Hexagon`, `Star`, `Leaf`, `Connected`, `CustomPath(template)` |
| Finder patterns | `QrFinderShape`: `Square`, `Rounded(radius)`, `Circle`, `Leaf`, `CustomPath(template)`; independent outer/inner colors |
| Alignment / timing | overridable via `alignmentShape` / `timingShape`; `alignmentColor` / `timingColor` |
| Colors & gradients | solid foreground/background or `linearGradient` / `radialGradient` (multiple stops, offsets, opacity), per-region colors |
| Background shapes | `QrBackgroundShape`: `Rect`, `Rounded(radius)`, `Circle`, `Capsule`, `Hexagon`, `CustomPath` (0..100 box), `NoBackground` |
| Center logo | `QrLogo`: `data:image/png;base64,...` or `QrLogo.fromPng(bytes)`; `ratio`, `clearModules`, `padding`, `background`, `rounding` |
| Frame / text | `QrFrame` (field `frameStyle`): `shape`, `text`, `textPosition`, `padding`, `borderWidth`, `borderColor`, `background`, `foreground` |
| Effects | `shadow` (`feDropShadow`), `glow` |
| Presets | `QrStyle.classic()`, `rounded(...)`, `dots()`, `liquid()`, `gradient(start, end)`, `neon(color)`, `image(logo)`, `frame(frame)`, `sunCode(logo?)` |
| Scanability checks | `QrStyleValidator.validate(code, options)` with kinds `SmallQuietZone`, `LowContrast`, `LargeLogo`, `LowEccForLogo`, `LogoOverlapsFunctionPattern`, `NonStandardModuleCoverage`, `InvalidColor`, `InvalidLogo`, `UnsupportedShape`; `QrRenderOptions.strict = true` turns warnings into `QrException(kind: StyleUnsafe)` |

`QrRenderOptions` fields: `moduleSize` (default 8.0), `outputSize`, `margin` (default standard quiet zone: Model 2 = 4, Micro/rMQR = 2), `foreground`, `background`, `style`, `layout` (`QrLayout.Square` / `Circular`), `title` (SVG `<title>`), `strict`, `pngWidth`, `pngHeight`.

`QrStyle` fields: `dataShape`, `alignmentShape`, `timingShape`, `finderShape`, `foreground`, `foregroundGradient`, `background`, `backgroundGradient`, `finderOuterColor`, `finderInnerColor`, `alignmentColor`, `timingColor`, `moduleInset`, `backgroundShape`, `logo`, `frameStyle`, `shadow`, `glow`, `circular` (`true` is equivalent to `QrLayout.Circular`).

## Showcase

All samples below are produced by `fountain::f_qrcode` and stored under [`docs/samples/`](docs/samples/) (both `.svg` and `.png` for every sample). They share this preparation block; logo-based samples use a 48×48 PNG icon drawn with `f_svg`:

```cangjie
import fountain::f_qrcode.*
import fountain::f_svg.{SvgBitmap, SvgColor}

// Build the logo PNG bytes (48×48, blue background with a yellow circle)
let logoBitmap = SvgBitmap(48, 48)
logoBitmap.fill(SvgColor.parse("#0d47a1"))
for (y in 10..38) {
    for (x in 10..38) {
        if ((x - 24) * (x - 24) + (y - 24) * (y - 24) <= 144) {
            logoBitmap.setPixel(x, y, SvgColor.parse("#ffb300"))
        }
    }
}
let logo = QrLogo.fromPng(logoBitmap.toPngBytes(), ratio: 0.22)

// Model 2 encode options
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(4))
options.ecc = QrEccLevel.M
```

### 1. Classic

- **Input text**: `https://fountain-framework.example/qrcode/getting-started`
- **Code**:

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/getting-started", options: options)
code.saveSvg("classic.svg")
code.savePng("classic.png")
```

- **Result**: ![classic](docs/samples/classic.png) ([SVG](docs/samples/classic.svg))

### 2. Rounded

- **Input text**: `https://fountain-framework.example/qrcode/rounded`
- **Code**:

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/rounded", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.rounded()
code.saveSvg("rounded.svg", options: renderOptions)
code.savePng("rounded.png", options: renderOptions)
```

- **Result**: ![rounded](docs/samples/rounded.png) ([SVG](docs/samples/rounded.svg))

### 3. Dots

- **Input text**: `https://fountain-framework.example/qrcode/dots`
- **Code**:

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/dots", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.dots()
code.saveSvg("dots.svg", options: renderOptions)
code.savePng("dots.png", options: renderOptions)
```

- **Result**: ![dots](docs/samples/dots.png) ([SVG](docs/samples/dots.svg))

### 4. Liquid (connected)

- **Input text**: `https://fountain-framework.example/qrcode/liquid`
- **Code**:

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/liquid", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.liquid()
code.saveSvg("liquid.svg", options: renderOptions)
code.savePng("liquid.png", options: renderOptions)
```

- **Result**: ![liquid](docs/samples/liquid.png) ([SVG](docs/samples/liquid.svg))

### 5. Gradient

- **Input text**: `https://fountain-framework.example/qrcode/gradient`
- **Code**:

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/gradient", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.gradient(start: "#0d47a1", end: "#00c853")
code.saveSvg("gradient.svg", options: renderOptions)
code.savePng("gradient.png", options: renderOptions)
```

- **Result**: ![gradient](docs/samples/gradient.png) ([SVG](docs/samples/gradient.svg))

### 6. Center logo

- **Input text**: `https://fountain-framework.example/qrcode/logo`
- **Code** (uses `logo` from above):

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(5))
options.ecc = QrEccLevel.Q
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/logo", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.image(logo: logo)
code.saveSvg("logo.svg", options: renderOptions)
code.savePng("logo.png", options: renderOptions)
```

- **Result**: ![logo](docs/samples/logo.png) ([SVG](docs/samples/logo.svg))

### 7. Frame

- **Input text**: `https://fountain-framework.example/qrcode/frame`
- **Code**:

```cangjie
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/frame", options: options)
let frame = QrFrame()
let renderOptions = QrRenderOptions()
renderOptions.style.frameStyle = Some(frame)
code.saveSvg("frame.svg", options: renderOptions)
code.savePng("frame.png", options: renderOptions)
```

- **Result**: ![frame](docs/samples/frame.png) ([SVG](docs/samples/frame.svg))

### 8. Radial sun-code style

- **Input text**: `https://fountain-framework.example/qrcode/suncode`
- **Code** (uses `logo` from above):

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(5))
options.ecc = QrEccLevel.Q
let code = QrEncoder.encode("https://fountain-framework.example/qrcode/suncode", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.sunCode(logo: Some(logo))
code.saveSvg("suncode.svg", options: renderOptions)
code.savePng("suncode.png", options: renderOptions)
```

- **Result**: ![suncode](docs/samples/suncode.png) ([SVG](docs/samples/suncode.svg))

### 9. Micro QR (M4-L)

- **Input text**: `12345`
- **Code**:

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.MicroQr
options.version = Some(QrVersion.Micro(4))
options.ecc = QrEccLevel.L
let code = QrEncoder.encode("12345", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.rounded()
code.saveSvg("micro-12345.svg", options: renderOptions)
code.savePng("micro-12345.png", options: renderOptions)
```

- **Result**: ![micro-12345](docs/samples/micro-12345.png) ([SVG](docs/samples/micro-12345.svg))

### 10. rMQR (R11x77 M)

- **Input text**: `FOUNTAIN-RMQR-2026`
- **Code**:

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.Rmqr
options.version = Some(QrVersion.Rmqr(11, 77))
options.ecc = QrEccLevel.M
let code = QrEncoder.encode("FOUNTAIN-RMQR-2026", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.dots()
code.saveSvg("rmqr-fountain.svg", options: renderOptions)
code.savePng("rmqr-fountain.png", options: renderOptions)
```

- **Result**: ![rmqr-fountain](docs/samples/rmqr-fountain.png) ([SVG](docs/samples/rmqr-fountain.svg))

### 11. Hanzi mode (GB2312)

- **Input text**: `书读百遍其义自现`
- **Code**:

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(1))
options.ecc = QrEccLevel.M
options.mode = Some(QrMode.Hanzi)
let code = QrEncoder.encode("书读百遍其义自现", options: options)
let renderOptions = QrRenderOptions()
renderOptions.style = QrStyle.gradient(start: "#b71c1c", end: "#ff6f00")
code.saveSvg("hanzi-shudu.svg", options: renderOptions)
code.savePng("hanzi-shudu.png", options: renderOptions)
```

- **Result**: ![hanzi-shudu](docs/samples/hanzi-shudu.png) ([SVG](docs/samples/hanzi-shudu.svg))

### 12. Structured Append (3 symbols)

- **Input text**: `STRUCTURED-APPEND-TEST-0123456789-ABCDEFGHIJK`
- **Code**:

```cangjie
let options = QrEncodeOptions()
options.family = QrFamily.QrModel2
options.version = Some(QrVersion.Model2(1))
options.ecc = QrEccLevel.L
options.mode = Some(QrMode.Byte)
let codes = QrEncoder.encodeStructured("STRUCTURED-APPEND-TEST-0123456789-ABCDEFGHIJK", options: options)
for (i in 0..codes.size) {
    codes[i].saveSvg("sa-${i + 1}.svg")
    codes[i].savePng("sa-${i + 1}.png")
}
```

- **Result**: ![sa-1](docs/samples/sa-1.png) ![sa-2](docs/samples/sa-2.png) ![sa-3](docs/samples/sa-3.png) ([sa-1.svg](docs/samples/sa-1.svg), [sa-2.svg](docs/samples/sa-2.svg), [sa-3.svg](docs/samples/sa-3.svg))

## Errors and warnings

- Invalid inputs throw `QrException <: BaseException` with `QrErrorKind`: `InvalidArgument`, `DataTooLong`, `InvalidCharacter`, `Unsupported`, `InvalidVersion`, `InvalidMask`, `EncodingError`, `RenderError`, `StyleUnsafe`.
- Style warnings come from `QrStyleValidator.validate(code, options)`; `QrCode.warnings()` returns only encoding/construction warnings (currently always empty, defensive copy); `strict = true` makes `toSvg` / `toPng` throw `StyleUnsafe`.
- Deterministic output: the same `QrCode` + `QrRenderOptions` yields byte-identical `toSvg()`; the SVG can be parsed by `f_svg::SvgParser.parse`.

## Tests

```bash
cd f_qrcode
cjpm test
```

Coverage: GF(256)/Reed-Solomon, BCH format/version info, Model 2 versions 1–40 × L/M/Q/H, aligned-padding boundaries and white-box codewords, mask scoring/forced masks, auto segmentation/ECC boosting, ECI/FNC1/Structured Append (including symbol count and parity), Kanji/Hanzi, Micro QR M1–M4, rMQR 32 versions × M/H, input limits, classic & styled SVG, radial sun-code style (radial rays, bullseye/auxiliary locators, circular clip), logo overlap shrink/skip, frame, PNG output, style validation and strict mode (321 golden matrix vectors + 5 full-matrix cases + rendering/validation cases; 44 test cases). Golden vectors are generated by `f_qrcode/tools/gen_golden_vectors.py` (reference `segno` 1.6.6 with the ISO padding patch + `rmqrcode` 0.3.2).

## More docs

- Requirements: [`docs/需求文档.md`](docs/需求文档.md)
- Technical design: [`docs/技术文档.md`](docs/技术文档.md)
- OpenSpec spec copy: [`doc/spec/add-f-qrcode/`](doc/spec/add-f-qrcode/)
- Sample outputs: [`docs/samples/`](docs/samples/)

---

## Other public API

The declarations below are not expanded above; they are grouped by module level and by type (members declared in `extend` blocks are listed under the extended type). See the corresponding files under `src/` for the full semantics.

- Module level: `QrFrameTextPosition` (enum), `QrGradient` (class), `QrGradientKind` (enum), `QrGradientStop` (class), `QrStyleWarning` (struct)
- `QrGradient`: `var cx: Float64 = 0.5`, `var cy: Float64 = 0.5`, `linear` (func), `radial` (func), `var stops: Array<QrGradientStop>`, `var x1: Float64 = 0.0`, `var x2: Float64 = 1.0`, `var y1: Float64 = 0.0`, `var y2: Float64 = 0.0`
- `QrGradientStop`: `var offset: Float64`, `var opacity: Float64`
- `QrLogo`: `var href: String`
- `QrStyleWarning`: `let message: String`
