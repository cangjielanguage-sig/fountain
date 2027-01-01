# f_gfx

图形界面库的**渲染内核**：几何与路径、2D/3D 图元与网格、带写时复制的绘制场景、纯仓颉 CPU 光栅器、液态玻璃（Liquid Glass）原语与 PNG 编解码。全部用仓颉实现，不依赖 C/C++ 代码，不依赖 `f_svg` / `f_font`，当前只依赖仓颉标准库。

> 总体设计与模块边界见 [`docs/图形界面库设计.md`](../docs/图形界面库设计.md)；本模块规格见 [`doc/spec/add-f-gfx/`](doc/spec/add-f-gfx/)。

## 约束

- **性能第一优先**：热路径避免逐像素对象分配、避免大数组重复分配；模糊用整数可分离盒式滤波；光栅器有脏区增量与内容缓存；所有基准在 `-O2` 单线程 headless 下断言预算。
- **仓颉原生**：不写 C/C++ 绑定；无平台薄垫片，可在任何支持仓颉的平台运行。
- **零第三方依赖**：仅标准库（`std.collection`、`std.math`、`std.time` 等），不引入 `f_base` / `f_svg` / `f_font`。
- **职责边界**：不提供窗口、事件循环、字体光栅化与文本排版（由后续 `f_font` / `f_ui` / `f_view` 负责）；不实现 GPU 后端（阶段 5.2）；3D 不做 OIT。

## 依赖与安装

`f_gfx` 仅依赖仓颉标准库，`output-type = "dynamic"`，编译选项含 `--dy-std -O2`，版本随 fountain 仓库（`1.3.2036`）。

```toml
[dependencies]
  "fountain::f_gfx" = { path = "../fountain/f_gfx" }
```

仓库根 `.modules` 已登记 `f_gfx`。

## 子包与能力

| 子包 | 职责 | 主要入口 |
| --- | --- | --- |
| `fountain::f_gfx.base` | 错误类型、资源计数、位图、安全上限 | `GfxException` / `GfxErrorKind`、`GfxLimits` / `GFX_DEFAULT_LIMITS`、`GfxResource` / `GfxResourceStats`、`Bitmap` / `Rgba8` / `quantize` |
| `fountain::f_gfx.geom` | 强类型单位、2D/3D 数学、颜色、路径 | `Vp` / `Px` / `Fp` / `Deg` / `Rad` 与 `.vp` `.px` `.fp` `.deg` `.rad`、`Point2` / `Vec2` / `Rect` / `Transform2D`、`Point3` / `Vec3` / `Mat4` / `Quaternion` / `Euler` / `Plane` / `Ray` / `BoundingBox` / `Sphere` / `Frustum`、`Color`、`Path` / `PathBuilder` |
| `fountain::f_gfx.shapes` | 2D 图元与曲线、3D 多面体与曲面、网格与实体 | `line` / `polyline` / `rect` / `roundedRect` / `circle` / `ellipse` / `arc` / `arcFromEndpoints` / `arcThroughPoints` / `triangle` / `polygon`、`sineWave` / `squareWave` / `parabola` / `hyperbola` / `bezier*` / `parametric` / `dataPolyline` / `scatter` / `stepLine`、`plane` / `box` / `prism` / `pyramid` / `regularPolyhedron` / `sphere` / `ellipsoid` / `cylinder` / `cone` / `paraboloid` / `hyperboloid` / `torus` / `surface` / `heightField`、`Geometry` / `Material` / `Mesh` / `MeshCache` / `Points` / `Line` / `Sprite` |
| `fountain::f_gfx.raster` | 绘制场景、画刷、CPU 光栅、玻璃、缓存与诊断 | `Canvas`、`DrawScene` / `DrawCommand` / `CommandKind`、`Brush` / `GradientStop` / `Shadow` / `TextRun` / `TextGlyph` / `LinearMask` / `EffectGroupSpec` / `BlendMode`、`Painter` / `CpuRasterizer` / `RenderStats`、`ContentCache`、`GlassStyle` / `GlassQuality` |
| `fountain::f_gfx.scene3d` | 相机、对象树、3D 渲染 | `Camera`、`Object3D`、`Scene3D`、`Canvas.draw(scene)` |
| `fountain::f_gfx.png` | PNG 编解码 | `PngEncoder`、`PngDecoder`、`DecodeBudget` |
| `fountain::f_gfx.bench` | 性能基准（仅测试包） | `BenchResult`、`runBench`、`measureMs` |

根包 `fountain::f_gfx` 重新导出上述全部子包。

## 快速开始

### 2D：场景 → 光栅 → PNG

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

### 增量渲染

```cangjie
let stats = CpuRasterizer().renderDirty(scene, target, Rect(24.0, 32.0, 160.0, 40.0))
```

`renderDirty` 只处理脏区，逐像素结果与全量 `render` 一致；脏区外像素不变。

### 3D：网格 → 离屏位图

```cangjie
let camera = Camera.perspective(45.0.deg.toRad().value, 1.0, 0.5, 20.0)
    .lookAt(Point3(0.0, 0.0, 5.0), Point3(0.0, 0.0, 0.0), Vec3(0.0, 1.0, 0.0))
let scene3d = Scene3D(camera: camera, viewportWidth: 512, viewportHeight: 512)
scene3d.add(sphere(Point3(0.0, 0.0, 0.0), 1.0, segmentsU: 64, segmentsV: 33)
    .withMaterial(Material(color: Color(0.75, 0.8, 0.85), lighting: true)))
let image = scene3d.renderToBitmap()
```

`Mesh` 与 `Material` 分离：`mesh.withMaterial(...)` 复用同一 `Geometry`；`wireframe: true` 只画边；`lighting: false` 输出纯色。也可在 2D 场景里通过 `canvas.draw(scene3d)` 与 2D 指令共处（共享裁剪栈，3D 受脏区约束）。

### 液态玻璃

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

### PNG 解码

```cangjie
let bitmap = PngDecoder.decode(png, limits: GFX_DEFAULT_LIMITS)
```

## 绘制场景与 CPU 光栅

- **写时复制场景**：`Canvas` 持可变构建状态，`build()` 产出不可变 `DrawScene`；`scene.replaceCommand(id, cmd)` / `withCommand(cmd)` 返回新场景，旧场景不变，`revision` 递增，`rootDirty` 描述根级变更范围；无变化时为空脏区。
- **画刷**：`Brush.solid`、`Brush.linear(start, end, stops)`、`Brush.radial(center, radius, stops)`，渐变端点与中心/边缘按 stop 插值并 clamp。
- **描边**：`LineCap`（`ButtCap` / `RoundCap` / `SquareCap`）与 `LineJoin`（`MiterJoin` / `RoundJoin` / `BevelJoin`）。
- **裁剪与图层**：`pushClipRect` / `pushClipPath` / `popClip` 取交集，`pushLayer(opacity)` / `popLayer()` 离屏合成，嵌套受 `GfxLimits` 约束。
- **效果组**：`effectGroup(rect, children, mode, mask, backdropBlur)` 支持 `BlendMode.Normal` / `Multiply`、线性 Alpha 遮罩、backdrop blur；离屏字节或嵌套深度超限时降级并在 `RenderStats` 标记。
- **仿射变换组**：`transformGroup(rect, transform: Transform2D, children, opacity)` 将子命令按局部坐标绘制到离屏位图，再用逆变换双线性采样合成（平移/缩放/旋转/组透明；奇异矩阵安全跳过，离屏字节计入 `offscreenPeakBytes`）。
- **文本**：`TextRun` 消费 `TextGlyph`（已光栅化的字形位图 + x/y/advance），缺失字形（`bitmap: None`）跳过并计数 `skippedGlyphs`；不依赖字体模块。
- **图片与九宫格**：`drawImage(image, dstRect, srcRect, nineSlice)`，九宫格只拉伸中心与边，角不拉伸。
- **像素格式**：`Bitmap` 为行优先 RGBA8、**非预乘**；混合为 `source-over`。
- **缓存**：`CpuRasterizer(cache: ..., glassCache: ...)` 接受 `ContentCache(maxBytes)`，按字节上限淘汰；`ContentCache` 暴露 `hits` / `misses` / `usedBytes`。

### 诊断（`RenderStats`）

`commands`、`pixelsDrawn`、`dirtyArea`、`fillNs` / `strokeNs` / `shadowNs` / `compositeNs` / `glassNs` / `tessellationNs`、`cacheHits` / `cacheMisses`、`glassCacheHits` / `glassCacheMisses`、`offscreenPeakBytes`、`degraded` / `glassDegraded` 与 `degradedReasons`、`skippedGlyphs`。

`CpuRasterizer().diagnosticsEnabled = false` 时关闭阶段计时与统计，热路径零测量开销。

## 液态玻璃（Liquid Glass）

原语 `GlassStyle`（`blurRadius`、`tint`、`vibrancy`、`refraction`、`highlight`、`quality`、`opaqueFallback`）与 `Canvas.drawGlass(rect, radius, style)`；参数为负或折射/高光超出 `0–1` 抛 `GfxException(InvalidArgument)`。

**CPU 磨砂子集（当前阶段）**：抓取玻璃区域背景 → 整数可分离盒式模糊 → `tint` / `vibrancy` 着色 → 圆角裁剪合成 → 1.5 px 边缘渐变高光。不折射、不做动态高光；结果确定（同输入逐字节一致）。

**质量与降级**：

- `High` 档或 `refraction > 0` 在 CPU 下自动降级为磨砂子集，并标记 `degraded = true`、`glassDegraded = true`、原因 `glass_cpu_degrade_to_frosted`。
- `Off` 或 `opaqueFallback = true` 输出不透明回退色（`tint` 的 alpha 置 1），不抓背景、不模糊。
- `blurRadius` 超过 `GfxLimits.maxBlurRadius`（默认 64）被截断并标记 `glass_blur_radius_limit`。
- 嵌套抓取深度超过 `maxGlassNestingDepth`（默认 1）走不透明回退并标记 `glass_nesting_depth`。
- 缓存键含区域、模糊半径与 `tint` / `vibrancy` / `highlight` 及背景像素哈希；背景或参数变化即失效。

**可读性约定**：玻璃只模糊其**后方**背景；前景文本（`TextRun` / 图像）应作为其后（或独立图层）绘制，保持清晰。`tint.alpha` 与 `vibrancy` 由上层主题（`f_ui` 的 `glassSurface`）提供以保证对比度；需要"减少透明效果"时用 `Off` 或 `opaqueFallback`。

**GPU 完整效果**：折射与动态高光接口已保留，完整实现属阶段 5.2，CPU 后端此阶段只保证磨砂语义与降级契约。

## 3D 管线与降级

- `Camera`：`perspective` / `orthographic` / `lookAt` / `orbit`，右手系，`near`/`far` 非法拒绝。
- `Scene3D`：`add(mesh)` / `addPoints` / `addLine` / `addSprite` / `addNode`、`setLightDirection`、`renderToBitmap(limits, clipRect)`；`Material` 支持默认双面与光照、`lighting: false` 纯色、`wireframe: true` 只画边。
- `Object3D`：变换继承、`visible`、`layerMask`、组裁剪 `clipPlanes`。
- 半透明按远→近排序（不做 OIT）；`Points` / `Line` 批处理；`Sprite` 始终朝向相机。
- 降级：网格容差 → 分辨率 → 线框，结果在 `lastDegraded` 标记，`lastTriangleCount` 记录实际三角形数。
- 实体与上限：`maxOffscreenBytes` 超限降级；离屏层与深度缓冲释放计入 `GfxResourceStats`。

## PNG

- **编码**：`PngEncoder.encode`（RGBA8）、`encodeRgb8`、`encodeGray`、`encodeGrayAlpha`；固定写法、两次编码逐字节一致。
- **解码**：`PngDecoder.decode` / `decodeWithBudget`，支持 color type 0/2/3/4/6、filter 0–4、`PLTE` + `tRNS`，输出 RGBA8 位图。
- **校验与错误**：坏签名、CRC 错、截断、未知关键块、16 位、隔行、非 PNG 数据映射为 `GfxException`（`DecodeFailed` / `Unsupported` / `SizeLimit`），不崩溃。
- **安全上限**：解码前按 `GfxLimits`（`maxBitmapPixels`、`maxPngStreamBytes`、`maxDecodePixelsPerImage`、`decodePixelBudget`）与 `DecodeBudget` 检查，超限拒绝且不分配大内存。

## 安全上限与资源

`GfxLimits` 默认值：`maxBitmapPixels = 16M`、`maxOffscreenBytes = 64 MiB`、`maxCacheBytes = 32 MiB`、`maxPngStreamBytes = 64 MiB`、`maxDecodePixelsPerImage = 16M`、`decodePixelBudget = 64M`、`maxGlassNestingDepth = 1`、`maxBlurRadius = 64`。

`GfxResource` 为引用计数资源句柄，`GfxResourceStats.liveCount` / `liveBytes` 记录存活数与字节数；离屏层、缓存淘汰与图像资源都走同一计数，作用域结束回基线。

## 性能预算与实测

环境：WSL Ubuntu-24.04，`cjc 1.3.0-alpha.20261231001009`，`-O2` 单线程 headless，预热 1–2 次、取 5–20 次样本的中位数；`cjpm.toml` 已固定 `-O2`。

| 基准 | 场景 | 预算 | 实测中位数 | 实测 P95 |
| --- | --- | --- | --- | --- |
| `2d-typical-1024` | 1024×1024 典型控件场景（圆角、渐变、背景） | ≤ 50 ms | 8.33 ms | 8.62 ms |
| `2d-hover-dirty` | 按钮 hover 脏区（120×36） | ≤ 2 ms | 0.13 ms | 1.62 ms |
| `2d-text-scroll-line` | 单行文本滚动逐帧（1024×24） | ≤ 16 ms | 0.09 ms | 0.10 ms |
| `glass-frosted-256` | 256×256 磨砂玻璃，模糊半径 12 | ≤ 8 ms | 3.26 ms | 3.51 ms |
| `3d-sphere-4k-512` | 64×32 球面约 4k 三角形，512×512 | ≤ 30 ms | 15.08 ms | 15.32 ms |

运行方式：

```bash
source /path/to/cangjie.sh
cd f_gfx
cjpm test --filter "GfxBenchTest" --show-all-output
```

## 非目标与边界

- 不做窗口系统、输入事件、焦点与布局（`f_view` 及平台模块）。
- 不做字体加载/光栅化与文本排版（`f_font`）。
- 不做 SVG 解析（`f_svg`）与 GPU 后端（阶段 5.2）。
- 3D 不实现 OIT、阴影贴图与光线追踪；半透明用排序近似。
- CPU 玻璃不实现折射与动态高光，仅提供接口与降级契约。

## 后续接入

- `f_font`：提供字形位图与排版结果，喂给 `TextRun` / `TextGlyph`。
- `f_ui`：主题 token、`glassSurface` 声明与可读性/减弱透明回退（映射到 `GlassStyle.quality` / `opaqueFallback`）。
- `f_view` / `f_view_core` / `f_view_wasm`：用 `Canvas` + `DrawScene` 表达树，交给 `Painter`（CPU 先行为准，后续 GPU `Painter` 实现同一接口）。
- 阶段 5.2：GPU `Painter` 实现完整折射/动态高光并验收 GPU 基准。

## 测试

```bash
source /path/to/cangjie.sh
cd f_gfx
cjpm test
```

共 52 个用例：`base` 7、`geom` 8、`shapes` 6、`raster` 11、`scene3d` 6、`png` 6、`bench` 4、GPU（WebGPU 编码与 Linux EGL/Windows WGL 硬件后端）2。


## GPU 批次编码（add-gui-completeness）

- `GpuCommandEncoder.encode(scene)` 将 `DrawScene` 转为 `GpuEncodedScene`：矩形/圆角（16 段扇形）/填充路径（耳切三角化）/描边（逐段四边形）/图片/文本四边形生成真实三角批次，携带裁剪与透明度，递归处理 `DrawEffectGroup`/`TransformGroup`，空场景返回 0 批。
- 后端：`CpuRasterizer` 为默认 CPU 后端；`GpuBatchRasterizer` 消费三角批次（裁剪/纹理/透明度）；`EglGlesRenderer`（Linux/Android，可经 `SessionOptions.preferGpu` 启用）用 `dlopen` 绑定 `libEGL` + `libGLESv2`，创建离屏 EGL 上下文与 FBO、编译 GLSL ES 300 着色器、上传 VBO/EBO/纹理、绘制并回读 RGBA（WSL Mesa 实测与 CPU 像素一致）；Windows 上同一类为 WGL/OpenGL 实现（见下节）；其余目标保留同名 API 并回退 CPU 批次渲染且标记 `degraded`；无 Vulkan/Metal/D3D 原生后端。
- WebGPU：`WebGpuEncoder.encode(scene)` 输出 `WebGpuFrame`（WGSL 顶点/片元着色器 + 每批次 `WebGpuUpload`：交错 Float32 顶点/uint32 索引/纹理/裁剪/包围盒），配合 `f_view_wasm/js/webgpu_backend.js` 绑定浏览器 `navigator.gpu` 管线（未在浏览器实测）。


### Windows WGL/OpenGL 后端（add-gui-final-boundaries）

- `EglGlesRenderer` 在 Windows（`@When[os == "Windows"]`）为原生 WGL/OpenGL 实现：动态加载 `kernel32.dll`/`user32.dll`/`gdi32.dll`/`opengl32.dll`，创建隐藏 `STATIC` 窗口、设置 `PIXELFORMATDESCRIPTOR` 并建立 WGL 兼容上下文；GL 2.0+ 函数经 `wglGetProcAddress`（回退 `GetProcAddress`）解析；编译 GLSL 1.30 着色器并用 `glBindAttribLocation` 绑定属性；离屏 RGBA8 纹理 + FBO 绘制，`glReadPixels` 回读、翻转并反预乘，裁剪仍用 scissor。
- `backendName()` 在 Windows 返回 `"opengl-wgl"`（Linux 仍为 `"opengl-es-3"`）；`isAvailable()` 检查 `opengl32.dll`；无法创建窗口/上下文、驱动低于 OpenGL 3.0 或 FBO 不完整时回退 `GpuBatchRasterizer` 并 `markDegraded` 原因；`close()` 释放上下文、DC、窗口与 DLL。
- 实测（Windows 本机 cjcj 0.0.9 + Intel Arc 显卡）：`f_gfx` 52/52 通过，其中 `EglGlesBackendTest.eglHardwareRenderMatchesCpu` 以 `opengl-wgl` 非降级渲染纯色、2×2 纹理、透明区域、scissor 裁剪与重复渲染并与 CPU 光栅像素一致。
- 其余非 Linux/Windows 目标（Android/HarmonyOS/Apple/wasm）仍由占位实现回退 CPU 批次渲染并标记 `degraded`；无 Vulkan/Metal/D3D 原生后端。
