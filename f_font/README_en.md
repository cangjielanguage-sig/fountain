# f_font

The **font and text kernel** of the GUI library: parses TrueType fonts from in-memory bytes (`glyf`, `cmap` 4/12, `hmtx`, `kern`), maintains a font registry and fallback chains, performs basic horizontal shaping (replaceable `TextShaper`), greedy line breaking with simplified CJK kinsoku, analytic-coverage glyph rasterization with a byte-bounded cache, and assembles `f_gfx` `TextRun` / `TextGlyph` objects.

Pure Cangjie, no C/C++; depends only on the Cangjie standard library and `f_gfx` (path dependency). No dependency on `f_base` / `f_svg` / `f_cache`; no filesystem access.

> Overall design: [`docs/图形界面库设计.md`](../docs/图形界面库设计.md) §5; module spec: [`doc/spec/add-f-font/`](doc/spec/add-f-font/).

## Constraints and boundaries

- **Performance first**: tables are parsed lazily, outlines and bitmaps are cached under byte limits; rasterization uses analytic coverage anti-aliasing; all benchmarks assert budgets under `-O2`, single-threaded, headless.
- **Cangjie native**: no C/C++ bindings, no platform branches; the platform layer injects font bytes (`std.fs` is not used by this module).
- **Supported in this phase**: TrueType `glyf` simple/composite glyphs, `cmap` formats 4 and 12, `hmtx`, `hhea`/`head`/`maxp`, optional `kern` (format 0), optional `OS/2`; per-codepoint mapping, same-font `kern` adjustments, `letterSpacing`, `lineHeight`; Latin/CJK greedy line breaking with simplified kinsoku; analytic-coverage glyph rasterization (8 vertical sub-scanlines averaged per pixel row so sub-pixel horizontal strokes between row centres are not lost, non-zero winding, 1/4 px size quantization); `f_gfx` text-run assembly.
- **Not supported**: CFF/CFF2/OTF, `.ttc`, WOFF/WOFF2, variable fonts, hinting, bitmap/color glyphs; full complex script shaping (Arabic/Indic joining), GPOS mark positioning, multi-line paragraph bidi, combining-mark normalization; alignment, ellipsis truncation, inline rich text (`f_ui`); automatic family-name parsing from the `name` table (callers supply metadata); font discovery and system font scanning (`f_view` / application). GSUB ScriptList/language-system selection and type 1/4, GPOS pair adjustments (type 2/9), `vert` vertical substitution, UAX#9 (W1-W7/N0/N1-N2/I1-I2/L1/L2) and `vhea/vmtx` vertical layout are supported; see the complex-text boundaries section for limits.

## Dependency and installation

```toml
[dependencies]
  "fountain::f_font" = { path = "../fountain/f_font" }
```

Version `1.3.2036`, `output-type = "dynamic"`, `cjc-version = "1.3.0"`, compile flags `--dy-std -O2`; registered in the repository `.modules` file.

## Subpackages and API

| Subpackage | Responsibility | Main entry points |
| --- | --- | --- |
| `fountain::f_font.ttf` | Byte parsing, glyph outlines, metrics, kerning, errors and limits | `TrueTypeFont.parse(bytes, limits)`, `glyphIndex(cp)`, `glyphOutline(glyphId)`, `advanceWidth(glyphId)`, `kern(left, right)`, `metrics()`, `GlyphOutline` / `OutlinePoint` / `FontMetrics`, `FontException` / `FontErrorKind`, `FontLimits` / `FONT_DEFAULT_LIMITS` |
| `fountain::f_font.font` | Font metadata, registry, selection and fallback chains | `FontFace`, `FontSlant`, `FontRegistry` (`register` / `registerBytes` / `resolve` / `resolveChain` / `setDefaultFallback` / `setFamilyFallback`) |
| `fountain::f_font.shape` | Text style, shaped output, replaceable shaper | `TextStyle`, `ShapedGlyph`, `ShapedText`, `TextShaper` interface, `BasicShaper` |
| `fountain::f_font.layout` | Line breaking and paragraph layout | `TextLayout.layout(text, style, registry, maxWidth!)`, `ParagraphLayout`, `TextLine` |
| `fountain::f_font.glyph` | Glyph rasterization, cache, text-run assembly | `GlyphRasterizer`, `GlyphCache`, `TextRunBuilder`, `quantizeSizePx` |
| `fountain::f_font.engine` | Unified facade and diagnostics | `TextEngine`, `FontStats` |

The root package `fountain::f_font` re-exports all subpackages above.

## Quick start

### Parse, shape, lay out and draw with `f_gfx`

```cangjie
import std.fs.{File, Path}
import fountain::f_gfx.*
import fountain::f_font.*

let engine = TextEngine()
let face = engine.register(File.readFrom(Path("MyFont.ttf")), "My Sans", weight: 400)
let style = TextStyle("My Sans", 16.0, lineHeight: 1.4)
let layout = engine.layout("Hello 世界", style, maxWidth: Some(320.0))
let runs = engine.buildRuns(layout, 16.0, 16.0, Color(0.1, 0.1, 0.1))

let canvas = Canvas()
canvas.drawText(runs[0])
let scene = canvas.build()
let target = Bitmap(360, 120)
let stats = CpuRasterizer().render(scene, target)
```

### Fallback chain and missing glyphs

```cangjie
let engine = TextEngine()
engine.register(latinBytes, "Latin")
engine.register(cjkBytes, "CJK")
engine.setDefaultFallback(["CJK"])
let layout = engine.layout("A中文B", TextStyle("Latin", 16.0))
```

Codepoints missing from the primary font are looked up through the fallback chain; if all fonts lack the glyph, the primary `.notdef` (glyph 0) is used and marked `missing = true`. `TextRunBuilder` emits `bitmap = None` for missing glyphs while keeping the advance; `f_gfx` counts them in `skippedGlyphs` when drawing.

### Low-level subpackages

```cangjie
let font = TrueTypeFont.parse(bytes, limits: FONT_DEFAULT_LIMITS)
let outline = font.glyphOutline(1)          // Option<GlyphOutline> (font units, y up)
let bitmap = GlyphRasterizer().rasterize(font, 1, 16.0)  // Option<Bitmap>, alpha is coverage
let registry = FontRegistry()
registry.register(font, "My Sans", weight: 400)
let shaped = BasicShaper().shape("Hi", TextStyle("My Sans", 16.0), registry)
```

## Font parsing (`ttf`)

- **From bytes**: `TrueTypeFont.parse(bytes, limits)`, no filesystem access; magic must be TrueType (`0x00010000` / `true`); `.ttc`, WOFF/WOFF2 and CFF/OTF throw `FontException(Unsupported)`; missing required tables, truncation and out-of-range offsets throw `FontException(InvalidFont)`.
- **Required tables**: `head`, `hhea`, `maxp`, `hmtx`, `loca`, `glyf`, `cmap`; optional `kern`, `OS/2`. Both short and long `loca` are supported; trailing `hmtx` glyphs reuse the last advance width; `xHeight` / `capHeight` are `None` when `OS/2` is absent.
- **Character mapping**: `cmap` format 4 (segment lookup with `idRangeOffset` and glyph array) and format 12 (binary search over groups, including supplementary-plane codepoints). Unicode subtables are preferred (platform 3 encoding 10/1 or platform 0) when several exist; no usable subtable throws `Unsupported`. Unmapped codepoints yield `None` from `glyphIndex`.
- **Outlines**: `glyphOutline(glyphId) -> Option<GlyphOutline>` returns per-contour points (`x` / `y` / `onCurve`, font units, y up) and pixel-independent `bounds`. Simple glyphs support line points, quadratic off-curve points and implied midpoints; composite glyphs support XY offsets, uniform scale, X/Y scale and 2x2 transforms; exceeding `maxCompositeDepth` or cyclic references throw `InvalidFont`. Empty glyphs return an empty outline (`Some`, `bounds = None`); malformed single-glyph data returns `None`; out-of-range `glyphId` throws `InvalidFont`.
- **Metrics and kerning**: `metrics()` returns `unitsPerEm`, positive `ascent` / `descent`, `lineGap`, `xHeight` / `capHeight`; `advanceWidth` returns horizontal advance in font units; `kern(left, right)` returns signed `kern` format-0 adjustments (0 when no table/pair).
- **Limits (`FontLimits`)**: defaults `maxFontBytes = 32 MiB`, `maxGlyphs = 65536`, `maxPointsPerGlyph = 10000`, `maxCompositeDepth = 8`, `maxCmapSegments = 4096`, `maxKernPairs = 65536`, `maxGlyphCacheBytes = 8 MiB`; exceeding a limit throws `FontException(SizeLimit)`, and every read is bounds-checked.

## Registry and fallback (`font`)

`FontRegistry.register(font, family, weight!, slant!)` assigns each font an increasing, stable `FontId`; an empty family or weight < 1 throws `InvalidArgument`.

- Selection: within the family pick the smallest weight difference (ties prefer the heavier weight); italic requests fall back to the family's upright face; unknown families return `None`.
- Fallback chain: `resolveChain(family, weight!, slant!)` returns the primary face followed by family-level fallbacks (`setFamilyFallback`) and global fallbacks (`setDefaultFallback`), deduplicated by `FontId` in order.

## Basic shaping (`shape`)

`TextStyle(family, fontSizePx, weight!, slant!, letterSpacing!, lineHeight!)`: non-positive font size, negative `letterSpacing`, non-positive `lineHeight` or weight < 1 throw `FontException(InvalidArgument)`.

`TextShaper` interface: `shape(text, style, registry) -> ShapedText`. Default `BasicShaper`:

- Maps Unicode scalars one-to-one (`cluster` is the codepoint index); no ligatures, composition or bidi; each codepoint yields exactly one `ShapedGlyph`.
- Resolves glyphs through the fallback chain; advance = `hmtx.advance * fontSizePx / unitsPerEm + letterSpacing`; adjacent glyphs from the same font apply `kern` (added to the previous glyph's advance); `xOffset` / `yOffset` are 0.
- Output `ShapedGlyph{fontId, glyphId, codePoint, cluster, xAdvance, xOffset, yOffset, missing}` and `ShapedText{glyphs, width, ascent, descent, missingCount}`; `ascent` / `descent` are positive pixel metrics from the primary face.
- An unregistered family (empty chain) throws `FontException(InvalidArgument)`.
- Complex shaping (phase 5.4) plugs into `TextLayout` / `TextEngine` through the same `TextShaper` interface without changing layout or `f_ui`.

## Line breaking and paragraph layout (`layout`)

`TextLayout(shaper!).layout(text, style, registry, maxWidth!) -> ParagraphLayout`:

- Break opportunities: after spaces, after hyphens `-`, and between adjacent CJK ideographs; no breaks inside letter/digit runs; without `maxWidth` there is no automatic wrapping; non-positive `maxWidth` throws `InvalidArgument`.
- Simplified CJK kinsoku: closing punctuation (`，。、；：？！）］｝」』】〕》〉”’…—～` etc.) must not start a line; opening punctuation (`（［｛「『【〔《〈“'` etc.) must not end a line. Kinsoku overrides break opportunities, carrying the previous character to the next line (or pulling the next character onto the current line) and always terminating.
- Greedy wrapping: when the next fragment would exceed `maxWidth`, break at the nearest legal break point; an unbreakable fragment wider than the line is hard-broken at character boundaries with `overflow = true`; leading/trailing spaces are excluded from line width.
- Explicit newlines: `\n`, `\r\n`, `\r` force a line break; blank lines keep line height; `\t` is treated as a single space; an empty string yields 0 lines with zero size.
- Output: `ParagraphLayout{lines, width, height, overflow, missingGlyphs, fontSizePx, lineHeightPx, ascent, descent}`; `TextLine{glyphs, startCluster, endCluster, width, baselineY, hardBreak, missingCount}`; `baselineY = lineIndex * lineHeightPx + ascent`; `height = lineCount * lineHeightPx`.

## Glyph rasterization, cache and text runs (`glyph`)

- **Rasterization**: `GlyphRasterizer.rasterize(font, glyphId, sizePx) -> Option<Bitmap>`. Sizes are quantized to 1/4 px (`quantizeSizePx`); outlines are scaled into pixel space with y flipped; quadratic Beziers are flattened adaptively (flatness ~0.2 px); scanline analytic coverage uses the non-zero winding rule (holes preserved); bitmap width/height round up the outline bounds, alpha holds coverage, RGB is 255. Empty glyphs return `None`; non-positive sizes throw `InvalidArgument`; bitmaps beyond 4M pixels throw `SizeLimit`.
- **Cache**: `GlyphCache(maxBytes)` reuses `f_gfx.raster.ContentCache` keyed by `"fontId:glyphId:sizeQ"`; entries are evicted when over the byte limit; a single oversized bitmap is returned without caching; exposes `hits()` / `misses()` / `usedBytes()` / `rasterizedCount` / `clear()`. Default limit is `FontLimits.maxGlyphCacheBytes` (8 MiB).
- **Run assembly**: `TextRunBuilder(registry, cache!, rasterizer!).build(layout, originX, originY, color) -> Array<TextRun>` (one run per line, empty lines yield empty runs):
  - A glyph bitmap's top-left is `x = round(originX + cumulative advance) + floor(bounds.x * scale)` and `y = round(originY + line.baselineY) + floor(-(bounds.y + bounds.height) * scale)`; `scale` uses the quantized size; `TextGlyph.advance` is the glyph advance.
  - Missing glyphs emit `bitmap = None` while keeping the advance; the color is passed through to `TextRun`.
  - `TextGlyph.x/y` are bitmap top-left pixel coordinates in the target bitmap, matching `f_gfx` `drawText`.
- **Determinism**: given the same font, text, style and origin, repeated rasterization and assembly produce byte-identical bitmaps and identical glyph coordinates.

## Engine facade and diagnostics (`engine`)

`TextEngine(limits!, shaper!)` owns `FontRegistry`, `GlyphCache`, `GlyphRasterizer`, `TextRunBuilder` and `TextLayout`:

- `register(bytes, family, weight!, slant!)`, `registerFont`, `setDefaultFallback`, `setFamilyFallback`
- `shape(text, style)`, `layout(text, style, maxWidth!)`, `buildRuns(layout, originX, originY, color)`, `rasterize(fontId, glyphId, sizePx)`, `clearCache()`
- `FontStats`: `parseNs`, `shapeNs`, `layoutNs`, `rasterNs`, `rasterizedGlyphs`, `cacheHits`, `cacheMisses`, `missingGlyphs`, `cacheBytes`; with `engine.diagnosticsEnabled = false` statistics are not updated (zero measurement cost) and outputs are unchanged.

## Performance budgets and measurements

Environment: WSL Ubuntu-24.04, `cjc 1.3.0-alpha`, `-O2`, single-threaded headless, fixed synthetic fonts; `cjpm.toml` fixes `-O2`.

| Benchmark | Scenario | Budget | Measured median | Measured P95 |
| --- | --- | --- | --- | --- |
| `glyph-raster-32` | 32px complex 40-point glyph (with off-curve points) rasterization | <= 0.5 ms | 0.025 ms | 0.035 ms |
| `shape-layout-1000cjk` | 1000 CJK chars shaped + greedy 800px wrap (no rasterization) | <= 8 ms | 0.223 ms | 0.288 ms |
| `shape-layout-1000cjk-repeat` | same, repeated calls | <= 8 ms | 0.199 ms | 0.262 ms |
| `glyph-cache-lookup-1000` | 1000 cache lookups for a cached glyph (no rasterization) | <= 1 ms | 0.012 ms | 0.012 ms |

How to run:

```bash
source /path/to/cangjie.sh
cd f_font
cjpm test --filter "FontBenchTest" --show-all-output
```

## Tests

```bash
source /path/to/cangjie.sh
cd f_font
cjpm test
```

36 test cases (`fountain::f_font`): parse and error mapping, `cmap` 4/12 and subtable priority, metrics/`hmtx` tail reuse/`kern`/`OS/2`, simple and composite outlines, limits, registry weight/slant selection, fallback chains and missing glyphs, shaping and kerning, style validation, break opportunities, CJK kinsoku, greedy wrap and hard breaks, explicit newlines and whitespace, geometry and determinism, replaceable shaper, coverage and holes, cache limits and eviction, run assembly, `f_gfx` integration rendering, engine stats and diagnostics toggle, benchmarks, GSUB feature filtering and type-1 single substitution, UAX#9 explicit-embedding/override Bidi, `vhea/vmtx` vertical metrics with glyph rotation, GSUB ScriptList language-system selection, vertical `vert` substitution, GPOS format 1/2 and extension lookups, and UAX#9 weak types/NSM/bracket pairing/isolates.

Tests use an in-tree synthetic TrueType builder (`src/FontBuilder_test.cj`); no external font binaries and no network.

## Downstream integration

- `f_ui`: measure and lay out text with `TextEngine`, drive control sizes from layout results, reuse cached glyph bitmaps; a GPU atlas can extend the same cache keys.
- `f_view` / `f_view_wasm`: read font bytes and inject them via `TextEngine.register`; under wasm fonts ship with the bundle or load on demand.
- Phase 5.4: complex script shaping and bidi implement the same `TextShaper` interface; phase 5.2: GPU glyph atlas builds on `GlyphCache` keys.

### Complex text and layout boundaries (add-gui-final-boundaries)

- GSUB: parses ScriptList (DefaultLangSys and LangSysRecord) and FeatureList; `TextStyle.scriptTag`/`languageTag` select script and language system (empty script falls back `DFLT` -> `latn` -> first script; empty language uses the default language system); `TrueTypeFont.resolvedGsub(script, language, vertical)` and `gsubFeatureTags(script, language)` are public; horizontal enables `liga/rlig/calt/dlig/ccmp/clig`, vertical (`WritingMode.Vertical`) adds `vert/vrt2`; lookup type 1 (format 1 delta and format 2 array) and type 4 ligatures; `BasicShaper` applies single substitutions and longest-match ligatures from the resolved table.
- GPOS: parses ScriptList/FeatureList/LookupList, enables `kern`/`vkrn`; supports lookup type 2 (PairAdjustment format 1 exact pairs and format 2 class matrices) and type 9 extension unwrapping; `TrueTypeFont.gposAdjust(left, right, script, langSys)` returns `GposAdjustment` (x/y placement and advance for both glyphs); the shaper prefers GPOS and records xOffset/yOffset and advance deltas on `ShapedGlyph`, falling back to the `kern` table when no pair matches.
- UAX#9 rewrite: full character type classification and standard bracket-pair table; X1-X8 explicit embeddings/overrides/isolates (including FSI direction scan, overflow counters and PDI/PDF stack handling); W1-W7 weak types; N0 bracket pairing (stack matching, sorting by opening position, N0b/N0c context); N1-N2; I1-I2; L1 reset; L2 reversal.
- Vertical: `vert` substitutions apply only in vertical styles; vertical metrics still come from `vhea/vmtx`.
- Limits: Arabic/Indic joining and combining clusters, GPOS mark/kerning positioning, `GPOS` lookup types 3/4/5/6, GSUB contextual forms, multi-line paragraph bidi and combining-mark normalization are unsupported.
