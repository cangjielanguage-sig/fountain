# fountain 图形界面参考（f_gfx / f_font 及后续模块）

适用：界面用 fountain 框架（仓颉）实现，而不是 Web / HTML。绘制内核是 `f_gfx`，字体与文本内核是 `f_font`，界面层与平台层按里程碑分阶段落地；本文件说明当前能依赖什么、不能依赖什么，以及如何做设计与验证。

## 定位与里程碑

| 层 | 模块 | 状态 | 职责 |
| --- | --- | --- | --- |
| 渲染内核 | `f_gfx` | 已实现 | 几何/路径、2D/3D 图元与网格、`Canvas` + `DrawScene`、CPU 光栅器、液态玻璃原语、PNG |
| 字体与文本 | `f_font` | 已实现 | TrueType 解析（`glyf`、`cmap` 4/12、`hmtx`、`kern`）、注册与回退链、基础整形（`TextShaper` 可替换）、贪心断行与简化 CJK 禁则、解析覆盖率字形栅格化与字节上限缓存、组装 `TextRun` / `TextGlyph` |
| 主题与组件 | `f_ui` | 后续 | 设计 token、控件、`glassSurface` 主题声明、可读性/减弱透明回退 |
| 视图与平台 | `f_view` / `f_view_core` / `f_view_wasm` | 后续 | 声明式视图树、身份/布局/事件、各平台宿主（iOS/macOS/watchOS/Android/鸿蒙/Linux/Windows/wasm） |

在 `f_ui` / `f_view` 落地前，设计产出仍按本技能 0–3 阶段完成（需求卡、设计系统 token、结构评审、交接规范），把 token 映射为 `Color` / `Rect` / `GlassStyle` 等 `f_gfx` 参数、用 `f_font` 做文本度量/断行并组装文本行，即可直接驱动渲染与像素验收。

## 硬约束

- **性能第一优先**：热路径无逐像素对象分配；模糊用整数可分离盒式滤波；增量用 `renderDirty`；缓存有字节上限；基准在 `-O2` 单线程 headless 下断言预算（1024² 典型场景 ≤50 ms、hover 脏区 ≤2 ms、文本滚动 ≤16 ms、256² 磨砂玻璃 ≤8 ms、4k 三角 512² 3D ≤30 ms）。
- **仓颉原生、尽量不用 C/C++**：`f_gfx` 无 C/C++ 代码、无平台薄垫片，只依赖标准库。
- **职责边界**：`f_gfx` 不管窗口、事件循环、字体与布局；字体解析/整形/断行归 `f_font`；窗口、布局与控件归 `f_ui` / `f_view`。不要向 `f_gfx` 索要"打开窗口"或"字体解析"，向 `f_font` 索要"打开窗口"或"布局控件"。

## `f_gfx` 能力速查（设计到 API 的映射）

- 尺寸与单位：`vp` / `px` / `fp` / `deg` / `rad`（`.vp` / `.px` / `.fp` / `.deg` / `.rad` 字面量扩展）；设计 token 里的圆角、间距、字号先统一单位再换算。
- 颜色：`Color(r, g, b, alpha: a)`（0–1 浮点），`toRgba8()` 量化；对比度校验仍用 `scripts/contrast_check.py` 对 sRGB 十六进制值计算。
- 场景：`Canvas` 收集指令（`fillRect`、`fillRoundedRect`、`fillPath`、`strokePath`、`circle`、`line`、`drawImage`（含九宫格 `nineSlice`）、`drawText`、`drawShadow`、`effectGroup`、`drawGlass`、`pushClipRect`/`pushClipPath`/`popClip`、`pushLayer`/`popLayer`），`build()` 得到不可变 `DrawScene`；更新用 `scene.replaceCommand(id, cmd)`，旧场景不变。
- 画刷：`Brush.solid` / `Brush.linear` / `Brush.radial`（`GradientStop(offset, color)`）；阴影 `Shadow(offsetX, offsetY, blurRadius, color)`。
- 图元：`line`、`rect`、`roundedRect`、`circle`、`ellipse`、`arc`、`triangle`、`polygon`、贝塞尔、正弦/方波、阶梯线、散点；3D 有 `box` / `sphere` / `cylinder` / `torus` / `surface` / `heightField` 等，`Mesh` 与 `Material` 分离（`withMaterial` 复用几何，`wireframe` 只画边，`lighting: false` 纯色）。
- 光栅：`CpuRasterizer().render(scene, bitmap)` 或 `renderDirty(scene, bitmap, dirtyRect)`；位图为 RGBA8 行优先、非预乘、source-over 混合。`Painter` 是抽象接口，CPU 先行为准，后续 GPU 后端实现同一接口。
- 诊断：`RenderStats` 给出阶段耗时、缓存命中、脏区面积、降级标志与原因；`diagnosticsEnabled = false` 时零测量开销。
- 3D：`Camera.perspective` / `orthographic` / `lookAt` / `orbit`，`Scene3D.renderToBitmap()`；`canvas.draw(scene3d)` 可把 3D 嵌入 2D 场景；半透明按远→近排序（无 OIT）；网格超限自动降级到分辨率或线框（`lastDegraded`）。
- PNG：`PngEncoder.encode` / `encodeRgb8` / `encodeGray` / `encodeGrayAlpha`；`PngDecoder.decode` / `decodeWithBudget`；错误映射为 `GfxException`，超限拒绝不崩溃。
- 安全上限：`GfxLimits`（位图像素数、离屏字节、缓存字节、PNG 流与解码预算、玻璃嵌套深度、模糊半径）与 `GfxResourceStats`（`liveCount` / `liveBytes`）。

## 文字与字体（f_font）

- 入口：`TextEngine`（持有注册表、整形器、布局器、字形缓存与 `FontStats`）。平台/应用读字体字节后 `engine.register(bytes, family, weight!, slant!)`；`f_font` 自身不读文件系统。
- 样式：`TextStyle(family, fontSizePx, weight!, slant!, letterSpacing!, lineHeight!)`；设计 token 的 `fp` 先按 `fontScale` 换算成 `fontSizePx` 再传入（换算归 `f_ui`）。字号/字母间距/行高非法会抛 `FontException(InvalidArgument)`。
- 文本长度/高度：用 `engine.layout(text, style, maxWidth: Some(width))` 的 `ParagraphLayout{width, height, lines, overflow, missingGlyphs}` 驱动控件尺寸；每行 `TextLine{width, baselineY}` 可用于对齐与绘制定位。不要用估算字数代替实测。
- 断行：拉丁按单词（空格后、连字符后可断），CJK 字间可断并带简化禁则（`，。、；：？！）】》」』` 等闭标点不居行首，`（【《「『` 等开标点不居行尾）；超长单词字符级硬断并置 `overflow = true`。设计稿标注换行时按此规则验收。
- 回退与缺失：主字体缺字按 `setDefaultFallback` / `setFamilyFallback` 顺序回退；全部缺失使用 `.notdef` 并标 `missing`，`TextRunBuilder` 输出 `bitmap = None` 但保留前进量（`f_gfx` 计入 `skippedGlyphs`）。交付时标注不支持的字形并准备 TTF 回退字体。
- 字体限制（须在交接规范写明）：仅 TrueType `glyf`（CFF/OTF、`.ttc`、WOFF/WOFF2、变量字体不支持）；仅水平 LTR、逐码点一形、同字体 `kern`，无连字/复杂整形/Bidi/竖排；不解析 `name` 表，族名/字重/斜体由注册时显式提供。
- 绘制：`engine.buildRuns(layout, originX, originY, color)` 得到每行一个 `f_gfx` `TextRun`，再交给 `canvas.drawText(run)`；`TextGlyph.x/y` 是位图左上角目标像素坐标，多行按 `baselineY` 递增。
- 性能与诊断：32px 复杂字形栅格 ≤0.5 ms、1000 字 CJK 整形+800px 断行 ≤8 ms、1000 次缓存查找 ≤1 ms（`-O2` 单线程 headless）；`engine.stats` 给出解析/整形/布局/栅格耗时、缓存命中/字节、缺失字形数，关闭 `diagnosticsEnabled` 时不更新统计。
- 验收：文本快照用确定性几何断言（行数、每行范围 `startCluster/endCluster`、宽度、基线）加固定合成字体的像素断言；跨平台不比较原生字体渲染像素，只断言覆盖率/存在性与尺寸容差。

## 液态玻璃（Liquid Glass）设计约定

- 原语：`GlassStyle(blurRadius, tint, vibrancy, refraction, highlight, quality, opaqueFallback)` + `canvas.drawGlass(rect, radius, style)`；参数越界抛 `GfxException(InvalidArgument)`。
- **CPU 当前只提供磨砂子集**：抓背景 → 整数可分离盒式模糊 → `tint` / `vibrancy` → 圆角裁剪 → 1.5 px 边缘高光；不折射、无动态高光。`High` 或 `refraction > 0` 在 CPU 下自动降级并标记 `glassDegraded`。
- **可读性**：玻璃只模糊后方背景，前景文本与关键图标画在玻璃之后（或单独图层）保持清晰；`tint.alpha` 与 `vibrancy` 由 `f_ui` 的 `glassSurface` 主题 token 统一提供，配对比度实测（正文 ≥4.5:1）。
- **回退**：用户要求"减少透明效果"或对比度不达标时用 `quality: Off` 或 `opaqueFallback: true`（不抓背景、输出不透明回退色）；不要把必要信息只放在玻璃效果上。
- **上限**：`blurRadius` 超过 `GfxLimits.maxBlurRadius`（默认 64）会截断并标记；玻璃嵌套深度默认 1，超限走不透明回退。
- 完整折射与动态高光属阶段 5.2（GPU 后端），设计与验收时按"磨砂子集"承诺，不按 Apple 级折射验收。

## 验证方式（替代浏览器实测的 headless 路径）

`f_gfx` 阶段没有浏览器与窗口，阶段 6 的"实测证据"改为 headless 像素证据：

1. 用 `Canvas` 搭出目标页面/组件状态的场景，固定 `Bitmap` 尺寸（如 375×812、768×1024、1440×900 对应逻辑像素）逐状态渲染：default / hover / active / focus / disabled / loading / error / empty。
2. 用 `PngEncoder.encode` 保存截图，作为可复现证据附件；同时写出场景构造代码（文本表格与用例一一对应）。
3. 断言像素与对比度：关键区域像素颜色、聚焦环可见、裁剪与状态差异；对比度仍跑 `scripts/contrast_check.py`；确定性要求同输入两次编码逐字节一致。
4. 性能：`CpuRasterizer` 返回的 `RenderStats` 检查 `degraded` / `glassDegraded` / 阶段耗时；用 `bench` 包的 `runBench` 方式在 `-O2` 下单线程测中位数与 P95，并对照预算表。
5. 证据写进交付摘要（PNG 路径、命令、实测数值、已知降级），没有实测就明确说明，不得写"已完成"。

## 后续模块接入点

- `f_font`（已实现）：`TextEngine` 产出布局与 `TextRun` / `TextGlyph`；`f_ui` 用其 `ParagraphLayout` 驱动测量，`f_view` / `f_view_wasm` 负责注入字体字节。
- `f_ui`：设计系统 token（配色、圆角、间距、阴影、玻璃主题）直接映射到 `Brush` / `Shadow` / `GlassStyle`；可访问性回退映射到 `quality` / `opaqueFallback`。
- `f_view` / `f_view_core` / `f_view_wasm`：视图树经布局产出 `Canvas` 指令再交给 `Painter`；增量更新走 `DrawScene.replaceCommand` 与 `renderDirty`。
- 阶段 5.2：GPU `Painter` 实现完整液态玻璃折射/动态高光，补齐 GPU 基准后再更新本文件。
