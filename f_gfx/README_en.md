# f_gfx

The **rendering kernel** of the GUI library: geometry and paths, 2D/3D primitives and meshes, copy-on-write draw scenes, a pure-Cangjie CPU rasterizer, Liquid Glass primitives and PNG codec. Everything is implemented in Cangjie without C/C++ code, without depending on `f_svg` / `f_font`, and currently depends only on the Cangjie standard library.

> Overall design and module boundaries: [`docs/图形界面库设计.md`](../docs/图形界面库设计.md); module spec: [`doc/spec/add-f-gfx/`](doc/spec/add-f-gfx/).

## Constraints

- **Performance first**: hot paths avoid per-pixel object allocation and repeated large-array allocation; blur uses an integer separable box filter; the rasterizer has dirty-rect incremental rendering and a content cache; every benchmark asserts its budget under `-O2`, single-threaded, headless.
- **Cangjie native**: no C/C++ bindings, no platform shim, runs anywhere Cangjie runs.
- **Zero third-party dependencies**: standard library only (`std.collection`, `std.math`, `std.time`, ...); no `f_base` / `f_svg` / `f_font`.
- **Boundaries**: no windowing, event loop, font rasterization or text shaping (owned by `f_font` / `f_ui` / `f_view`); no GPU backend (phase 5.2); no 3D OIT.

## Dependency and installation

`f_gfx` depends only on the Cangjie standard library, uses `output-type = "dynamic"` and compiles with `--dy-std -O2`, and shares the fountain repository version (`1.3.2036`).

```toml
[dependencies]
  "fountain::f_gfx" = { path = "../fountain/f_gfx" }
```

`f_gfx` is registered in the repository `.modules` file.

## Subpackages

| Subpackage | Responsibility | Main entry points |
| --- | --- | --- |
| `fountain::f_gfx.base` | Errors, resource accounting, bitmaps, safety limits | `GfxException` / `GfxErrorKind`, `GfxLimits` / `GFX_DEFAULT_LIMITS`, `GfxResource` / `GfxResourceStats`, `Bitmap` / `Rgba8` / `quantize` |
| `fountain::f_gfx.geom` | Strongly typed units, 2D/3D math, color, paths | `Vp` / `Px` / `Fp` / `Deg` / `Rad` with `.vp` `.px` `.fp` `.deg` `.rad`, `Point2` / `Vec2` / `Rect` / `Transform2D`, `Point3` / `Vec3` / `Mat4` / `Quaternion` / `Euler` / `Plane` / `Ray` / `BoundingBox` / `Sphere` / `Frustum`, `Color`, `Path` / `PathBuilder` |
| `fountain::f_gfx.shapes` | 2D primitives and curves, 3D solids and surfaces, meshes and entities | `line` / `polyline` / `rect` / `roundedRect` / `circle` / `ellipse` / `arc` / `arcFromEndpoints` / `arcThroughPoints` / `triangle` / `polygon`, `sineWave` / `squareWave` / `parabola` / `hyperbola` / `bezier*` / `parametric` / `dataPolyline` / `scatter` / `stepLine`, `plane` / `box` / `prism` / `pyramid` / `regularPolyhedron` / `sphere` / `ellipsoid` / `cylinder` / `cone` / `paraboloid` / `hyperboloid` / `torus` / `surface` / `heightField`, `Geometry` / `Material` / `Mesh` / `MeshCache` / `Points` / `Line` / `Sprite` |
| `fountain::f_gfx.raster` | Draw scenes, brushes, CPU raster, glass, cache and diagnostics | `Canvas`, `DrawScene` / `DrawCommand` / `CommandKind`, `Brush` / `GradientStop` / `Shadow` / `TextRun` / `TextGlyph` / `LinearMask` / `EffectGroupSpec` / `BlendMode`, `Painter` / `CpuRasterizer` / `RenderStats`, `ContentCache`, `GlassStyle` / `GlassQuality` |
| `fountain::f_gfx.scene3d` | Camera, object tree, 3D rendering | `Camera`, `Object3D`, `Scene3D`, `Canvas.draw(scene)` |
| `fountain::f_gfx.png` | PNG encoding and decoding | `PngEncoder`, `PngDecoder`, `DecodeBudget` |
| `fountain::f_gfx.bench` | Performance benchmarks (test package only) | `BenchResult`, `runBench`, `measureMs` |

The root package `fountain::f_gfx` re-exports all subpackages above.

## Quick start

### 2D: scene -> raster -> PNG

```cangjie
import fountain::f_gfx.*

let canvas = Canvas()
canvas.fillRect(Rect(0.0, 0.0, 320.0, 120.0), Brush.solid(Color(0.95, 0.95, 0.97)))
canvas.fillRoundedRect(Rect(24.0, 32.0, 160.0, 40.0), 10.0,
    Brush.linear(Point2(24.0, 32.0), Point2(184.0, 72.0), [
        GradientStop(0.0, Color(0.2, 0.45, 0.95)),
        GradientStop(1.0, Color(0.55, 0.35, 0.95))
    ]))
canvas.drawShadow(Shadow(offsetX: 0.0, offsetY: 4.0, blurRadius: 8.0, color: Color(0.0, 0.0, 0.0, alpha: 0.25)),
    rect: Some(Rect(24.0, 32.0, 160.0, 40.0)))
let scene = canvas.build()

let target = Bitmap(320, 120)
let stats = CpuRasterizer().render(scene, target)
let png = PngEncoder.encode(target)
```

### Incremental rendering

```cangjie
let stats = CpuRasterizer().renderDirty(scene, target, Rect(24.0, 32.0, 160.0, 40.0))
```

`renderDirty` only touches the dirty rect; its byte-for-byte result matches a full `render`, and pixels outside the dirty rect are left unchanged.

### 3D: mesh -> offscreen bitmap

```cangjie
let camera = Camera.perspective(45.0.deg.toRad().value, 1.0, 0.5, 20.0)
    .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
let scene3d = Scene3D(camera: camera, viewportWidth: 512, viewportHeight: 512)
scene3d.add(sphere(Point3(0.0, 0.0, 0.0), 1.0, segmentsU: 64, segmentsV: 33)
    .withMaterial(Material(color: Color(0.75, 0.8, 0.85), lighting: true)))
let image = scene3d.renderToBitmap()
```

`Mesh` and `Material` are separate: `mesh.withMaterial(...)` reuses the same `Geometry`; `wireframe: true` draws edges only; `lighting: false` yields flat color. A `Scene3D` can also be embedded into a 2D scene through `canvas.draw(scene3d)`, sharing the clip stack and respecting the dirty rect.

### Liquid Glass

```cangjie
let glass = GlassStyle(
    blurRadius: 12.0,
    tint: Color(0.5, 0.65, 0.9, alpha: 0.35),
    vibrancy: 0.2,
    highlight: 0.6,
    quality: GlassQuality.Low
)
canvas.drawGlass(Rect(40.0, 40.0, 200.0, 120.0), 16.0, glass)
```

### PNG decoding

```cangjie
let bitmap = PngDecoder.decode(png, limits: GFX_DEFAULT_LIMITS)
```

## Draw scene and CPU raster

- **Copy-on-write scene**: `Canvas` is the mutable builder; `build()` produces an immutable `DrawScene`. `scene.replaceCommand(id, cmd)` / `withCommand(cmd)` return a new scene leaving the old one untouched, increment `revision`, and set `rootDirty` to the root-level change range; no change means an empty dirty rect.
- **Brushes**: `Brush.solid`, `Brush.linear(start, end, stops)`, `Brush.radial(center, radius, stops)`; gradients interpolate stops and clamp outside.
- **Strokes**: `LineCap` (`ButtCap` / `RoundCap` / `SquareCap`) and `LineJoin` (`MiterJoin` / `RoundJoin` / `BevelJoin`).
- **Clipping and layers**: `pushClipRect` / `pushClipPath` / `popClip` intersect; `pushLayer(opacity)` / `popLayer()` composite offscreen; nesting is bounded by `GfxLimits`.
- **Effect groups**: `effectGroup(rect, children, mode, mask, backdropBlur)` supports `BlendMode.Normal` / `Multiply`, linear alpha masks and backdrop blur; exceeding offscreen bytes or nesting depth degrades and flags `RenderStats`.
- **Affine transform group**: `transformGroup(rect, transform: Transform2D, children, opacity)` renders children into an offscreen bitmap in local coordinates and composites via inverse-transform bilinear sampling (translate/scale/rotate/group opacity; singular matrices are skipped; offscreen bytes counted in `offscreenPeakBytes`).
- **Text**: `TextRun` consumes pre-rasterized `TextGlyph` bitmaps (x/y/advance); missing glyphs (`bitmap: None`) are skipped and counted in `skippedGlyphs`; no font dependency.
- **Images and nine-slice**: `drawImage(image, dstRect, srcRect, nineSlice)`; nine-slice stretches only edges and center, never corners.
- **Pixel format**: `Bitmap` is row-major RGBA8, **non-premultiplied**; blending is `source-over`.
- **Cache**: `CpuRasterizer(cache: ..., glassCache: ...)` accepts `ContentCache(maxBytes)` with byte-bounded eviction; `ContentCache` exposes `hits` / `misses` / `usedBytes`.

### Diagnostics (`RenderStats`)

`commands`, `pixelsDrawn`, `dirtyArea`, `fillNs` / `strokeNs` / `shadowNs` / `compositeNs` / `glassNs` / `tessellationNs`, `cacheHits` / `cacheMisses`, `glassCacheHits` / `glassCacheMisses`, `offscreenPeakBytes`, `degraded` / `glassDegraded` and `degradedReasons`, `skippedGlyphs`.

Setting `CpuRasterizer().diagnosticsEnabled = false` disables phase timing and stats so the hot path pays zero measurement cost.

## Liquid Glass

Primitives are `GlassStyle` (`blurRadius`, `tint`, `vibrancy`, `refraction`, `highlight`, `quality`, `opaqueFallback`) and `Canvas.drawGlass(rect, radius, style)`; negative parameters or refraction/highlight outside `0–1` throw `GfxException(InvalidArgument)`.

**CPU frosted subset (current phase)**: capture the backdrop in the glass region -> integer separable box blur -> `tint` / `vibrancy` coloring -> rounded-rect clipping and compositing -> 1.5 px edge gradient highlight. No refraction or dynamic specular highlight; output is deterministic (same input, byte-identical).

**Quality and degradation**:

- `High` quality or `refraction > 0` degrades to the frosted subset on CPU and sets `degraded = true`, `glassDegraded = true`, reason `glass_cpu_degrade_to_frosted`.
- `Off` or `opaqueFallback = true` emits the opaque fallback color (`tint` with alpha forced to 1), without capturing or blurring the backdrop.
- `blurRadius` above `GfxLimits.maxBlurRadius` (default 64) is clamped and flagged `glass_blur_radius_limit`.
- Nesting depth beyond `maxGlassNestingDepth` (default 1) falls back to opaque and flags `glass_nesting_depth`.
- The cache key includes region, blur radius, `tint` / `vibrancy` / `highlight` and a hash of the backdrop pixels; any parameter or backdrop change invalidates it.

**Readability contract**: glass only blurs the backdrop **behind** it; foreground text (`TextRun` / images) is drawn after it (or in a separate layer) and stays crisp. `tint.alpha` and `vibrancy` come from the upper theme (`f_ui`'s `glassSurface`) to guarantee contrast; when "reduce transparency" is requested, use `Off` or `opaqueFallback`.

**Full GPU effect**: refraction and dynamic highlight interfaces are reserved; the full implementation belongs to phase 5.2. For now the CPU backend guarantees the frosted semantics and degradation contract.

## 3D pipeline and degradation

- `Camera`: `perspective` / `orthographic` / `lookAt` / `orbit`, right-handed; invalid `near`/`far` rejected.
- `Scene3D`: `add(mesh)` / `addPoints` / `addLine` / `addSprite` / `addNode`, `setLightDirection`, `renderToBitmap(limits, clipRect)`; `Material` defaults to double-sided with lighting, `lighting: false` for flat color, `wireframe: true` for edges only.
- `Object3D`: transform inheritance, `visible`, `layerMask`, group clipping via `clipPlanes`.
- Translucency sorted far-to-near (no OIT); `Points` / `Line` batched; `Sprite` always faces the camera.
- Degradation: mesh tolerance -> resolution -> wireframe, flagged by `lastDegraded`; `lastTriangleCount` reports the actual triangle count.
- Limits: exceeding `maxOffscreenBytes` degrades; offscreen layers and depth buffers are accounted in `GfxResourceStats`.

## PNG

- **Encoding**: `PngEncoder.encode` (RGBA8), `encodeRgb8`, `encodeGray`, `encodeGrayAlpha`; fixed layout, byte-identical across runs.
- **Decoding**: `PngDecoder.decode` / `decodeWithBudget` supports color types 0/2/3/4/6, filters 0–4, `PLTE` + `tRNS`, producing an RGBA8 bitmap.
- **Validation and errors**: bad signature, CRC mismatch, truncation, unknown critical chunks, 16-bit, interlaced and non-PNG data map to `GfxException` (`DecodeFailed` / `Unsupported` / `SizeLimit`) without crashing.
- **Safety limits**: checked before allocation via `GfxLimits` (`maxBitmapPixels`, `maxPngStreamBytes`, `maxDecodePixelsPerImage`, `decodePixelBudget`) and `DecodeBudget`; over-limit input is rejected without large allocations.

## Safety limits and resources

`GfxLimits` defaults: `maxBitmapPixels = 16M`, `maxOffscreenBytes = 64 MiB`, `maxCacheBytes = 32 MiB`, `maxPngStreamBytes = 64 MiB`, `maxDecodePixelsPerImage = 16M`, `decodePixelBudget = 64M`, `maxGlassNestingDepth = 1`, `maxBlurRadius = 64`.

`GfxResource` is a reference-counted handle; `GfxResourceStats.liveCount` / `liveBytes` track live objects and bytes. Offscreen layers, cache eviction and image resources all go through the same accounting and return to baseline at scope end.

## Performance budgets and measurements

Environment: WSL Ubuntu-24.04, `cjc 1.3.0-alpha.20261231001009`, `-O2`, single-threaded headless, 1–2 warmup runs, median of 5–20 samples; `cjpm.toml` fixes `-O2`.

| Benchmark | Scenario | Budget | Measured median | Measured P95 |
| --- | --- | --- | --- | --- |
| `2d-typical-1024` | 1024×1024 typical widget scene (rounded rects, gradients, background) | <= 50 ms | 8.33 ms | 8.62 ms |
| `2d-hover-dirty` | button hover dirty rect (120×36) | <= 2 ms | 0.13 ms | 1.62 ms |
| `2d-text-scroll-line` | single text line scroll per frame (1024×24) | <= 16 ms | 0.09 ms | 0.10 ms |
| `glass-frosted-256` | 256×256 frosted glass, blur radius 12 | <= 8 ms | 3.26 ms | 3.51 ms |
| `3d-sphere-4k-512` | 64×32 sphere (~4k triangles), 512×512 | <= 30 ms | 15.08 ms | 15.32 ms |

How to run:

```bash
source /path/to/cangjie.sh
cd f_gfx
cjpm test --filter "GfxBenchTest" --show-all-output
```

## Non-goals and boundaries

- No window system, input events, focus or layout (`f_view` and platform modules).
- No font loading/rasterization or text shaping (`f_font`).
- No SVG parsing (`f_svg`). The GPU path covers OpenGL ES 3 via EGL on Linux/Android and WebGPU/WGSL encoding for wasm; Windows uses a WGL/OpenGL implementation of the same class (see below); macOS/iOS/watchOS still use the CPU fallback, and there is no native Vulkan/Metal/D3D backend.
- No 3D OIT, shadow maps or ray tracing; translucency uses sorted approximation.
- CPU glass has no refraction or dynamic highlight, only the interface and degradation contract.

## Downstream integration

- `f_font`: feeds glyph bitmaps and shaping results into `TextRun` / `TextGlyph`.
- `f_ui`: theme tokens, `glassSurface` declaration and readability / reduce-transparency fallback (mapped to `GlassStyle.quality` / `opaqueFallback`).
- `f_view` / `f_view_core` / `f_view_wasm`: express the tree as `Canvas` + `DrawScene` and hand it to a `Painter` (CPU backend first; a GPU `Painter` implements the same interface later).
- Phase 5.2: a GPU `Painter` implements full refraction / dynamic highlight and passes GPU benchmarks.

## Tests

```bash
source /path/to/cangjie.sh
cd f_gfx
cjpm test
```

52 test cases: `base` 7, `geom` 8, `shapes` 6, `raster` 11, `scene3d` 6, `png` 6, `bench` 4, GPU (WebGPU encoding and Linux EGL/Windows WGL hardware backend) 2. Includes `GpuCommandEncoder` true triangulation (fan/ear-clipping/stroke quads) with clipping/opacity and recursion, `GpuBatchRasterizer`, `EglGlesRenderer` real EGL + OpenGL ES 3 rendering (WSL Mesa verified against CPU), and `WebGpuEncoder` WGSL/buffer output.


### Windows WGL/OpenGL backend (add-gui-final-boundaries)

- `EglGlesRenderer` on Windows (`@When[os == "Windows"]`) is a native WGL/OpenGL implementation: it dynamically loads `kernel32.dll`/`user32.dll`/`gdi32.dll`/`opengl32.dll`, creates a hidden `STATIC` window, sets a `PIXELFORMATDESCRIPTOR` and a WGL compatibility context; GL 2.0+ entry points are resolved via `wglGetProcAddress` (falling back to `GetProcAddress`); GLSL 1.30 shaders are compiled with `glBindAttribLocation`; rendering uses an RGBA8 texture + FBO, `glReadPixels` readback with vertical flip and un-premultiplication, and scissor clipping.
- `backendName()` returns `"opengl-wgl"` on Windows (still `"opengl-es-3"` on Linux); `isAvailable()` checks `opengl32.dll`; window/context failures, drivers below OpenGL 3.0 or incomplete FBOs fall back to `GpuBatchRasterizer` with `markDegraded`; `close()` releases context, DC, window and DLLs.
- Verified on the Windows host with cjcj 0.0.9 and an Intel Arc GPU: `f_gfx` passes 52/52, with `EglGlesBackendTest.eglHardwareRenderMatchesCpu` rendering solid color, 2x2 texture, transparent pixels, scissor clipping and repeated frames through `opengl-wgl` without degradation and matching the CPU rasterizer.
- Other non-Linux/Windows targets (Android/HarmonyOS/Apple/wasm) keep the placeholder fallback to CPU batch rendering with `degraded`; there is no native Vulkan/Metal/D3D backend.
