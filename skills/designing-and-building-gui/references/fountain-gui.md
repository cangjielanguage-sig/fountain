# fountain 图形界面参考（f_gfx / f_font / f_ui / f_view_core 及后续模块）

适用：界面用 fountain 框架（仓颉）实现，而不是 Web / HTML。绘制内核是 `f_gfx`，字体与文本内核是 `f_font`，声明式 UI 内核是 `f_ui`，平台无关宿主核心是 `f_view_core`，界面层与平台层按里程碑分阶段落地；本文件说明当前能依赖什么、不能依赖什么，以及如何做设计与验证。

## 定位与里程碑

| 层 | 模块 | 状态 | 职责 |
| --- | --- | --- | --- |
| 渲染内核 | `f_gfx` | 已实现 | 几何/路径、2D/3D 图元与网格、`Canvas` + `DrawScene`、CPU 光栅器、液态玻璃原语、PNG |
| 字体与文本 | `f_font` | 已实现 | TrueType 解析（`glyf`、`cmap` 4/12、`hmtx`、`kern`）、注册与回退链、基础整形（`TextShaper` 可替换）、贪心断行与简化 CJK 禁则、解析覆盖率字形栅格化与字节上限缓存、组装 `TextRun` / `TextGlyph` |
| UI 内核 | `f_ui` | 已实现（阶段 2 内核） | 响应式 `Signal`/`Computed`/`Effect`、绑定、约束与 Flex/Stack/Grid 布局、主题 token 与 Modifier 样式、声明式控件与保留式协调、事件/焦点/命中、语义树与 `UiStats`；平台适配、文本编辑、浮层与动画在后续阶段 |
| 平台宿主核心 | `f_view_core` | 已实现（平台无关） | `PlatformDriver` 切口（度量/事件轮询/文本准备/呈现/唤醒/时钟）、平台事件归一化与指针移动合并队列、`ViewSession` 帧循环与按需呈现节流、`FakePlatformDriver` 测试替身；各大平台驱动实现在后续变更 |
| 视图与平台 | `f_view` / `f_view_core` / `f_view_wasm` | 后续 | 声明式视图树、身份/布局/事件、各平台宿主（iOS/macOS/watchOS/Android/鸿蒙/Linux/Windows/wasm） |

`f_ui` 已提供声明式控件、布局与事件内核（尚未含平台窗口 `f_view`、文本编辑/IME、浮层与动画）；设计产出仍按本技能 0–3 阶段完成（需求卡、设计系统 token、结构评审、交接规范），再把 token 映射到 `f_ui` 的 `Theme`/`Modifier` 与 `f_gfx` 绘参数、用 `f_font` 做文本度量/断行，即可通过 `UiApp` 的 headless 布局/语义/像素证据完成验收。

## 硬约束

- **性能第一优先**：热路径无逐像素对象分配；模糊用整数可分离盒式滤波；增量用 `renderDirty`；缓存有字节上限；基准在 `-O2` 单线程 headless 下断言预算（1024² 典型场景 ≤50 ms、hover 脏区 ≤2 ms、文本滚动 ≤16 ms、256² 磨砂玻璃 ≤8 ms、4k 三角 512² 3D ≤30 ms）。
- **仓颉原生、尽量不用 C/C++**：`f_gfx` 无 C/C++ 代码、无平台薄垫片，只依赖标准库。
- **职责边界**：`f_gfx` 不管窗口、事件循环、字体与布局；字体解析/整形/断行归 `f_font`；声明式控件、布局、主题、事件焦点与协调归 `f_ui`；平台窗口、IME 与上屏归 `f_view` / `f_view_wasm`。不要向 `f_gfx` 索要"打开窗口"或"字体解析"，向 `f_font` 索要"布局控件"，向 `f_ui` 索要"平台窗口"。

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

## 声明式界面与布局（f_ui）

- 入口：`UiApp(view: () -> Widget, options!: UiOptions)`；视图是普通仓颉函数返回不可变 `Widget`（`Column`/`Row`/`Stack`/`Grid`/`Text`/`Button`/`Spacer`/`AspectRatio`/`ThemeScope`/`Canvas`/`Listener`/`ForEach`/`Keyed`），条件用语言 `if`/`match`。本期没有 `@Widget` 尾随 lambda 语法糖；尺寸用 `Vp(…)` 构造（`.vp` 扩展按 `f_gfx` 导入规则使用）。
- 状态与帧：`Signal<T>`/`Computed<T>`/`Effect`/`Scope`；`batch` 合并通知；`UiApp.frame()` 按「事件 → flush 副作用 → 重建/对账 → 布局 → 绘制」执行，无工作返回 `NoWork`；视图读过的信号自动追踪，分支切换/节点删除自动退订。
- 布局：约束驱动（`Constraints`）、`Row`/`Column` 支持 gap/padding/justify/align 与 `Flex(weight, child)`、`Spacer()` 默认 flex 1；`Stack` 九宫格对齐；`Grid(columns, gap)` 等宽列；断点 `compact < 600vp` / `medium < 840vp` / `expanded`；安全区 `Insets` 由选项提供；`dpr`/`fontScale` 影响 vp/fp 像素换算。
- 自适应验收矩阵：宽度 320 / 768 / 1024 / 1440 vp × DPR 1.0 / 1.5 / 2.0 × 字号 100% / 150% / 200%（`fontScale`）；每个组合断言 `semantics()` / `nodeBounds(path)` 的几何无溢出、断点正确、文本按 `f_font` 规则换行、命中与绘制共用同一几何。
- 主题与样式：`Theme.light()`/`dark()` 提供语义色、字阶、间距、圆角、阴影与角色样式；`ThemeScope` 局部覆盖、`ThemeController` 切换亮暗（信号驱动重建）；`Modifier` 链按顺序生效并带 layout/paint/event 阶段标记，纯绘制修饰不触发布局；样式优先级为主题 token → 角色样式 → 局部 Modifier → 状态叠加（hover → press → focus → disabled，后者优先）。设计 token 须映射到主题/Modifier，不散落像素魔法值。
- 玻璃：`Modifier.glass()` 使用主题 `glassSurface`；`reduceTransparency = true`、`opaqueFallback` 或 `quality = Off` 时退化为不透明并在诊断中记录 `GlassFallback`；前景文本位于玻璃之后保持清晰。
- 交互态零重建：hover / press / focus 只增加 `paints`，不增加 `rebuilds`/`layouts`/`textMeasureCount`；设计验收需确认悬停/焦点帧不重排、不重测文本。
- 事件与焦点：`dispatchPointer(PointerEvent(...))`、`dispatchKey(KeyEvent(...))` 在下一帧处理；派发顺序捕获→目标→冒泡，处理器返回 `true` 消费；按钮在按下/抬起同一按钮时点击并消费（父级冒泡不再收到），禁用按钮不响应；`Tab`/`Shift+Tab` 循环焦点并跳过禁用，`Enter`/空格激活焦点按钮；重建保持焦点，删除焦点节点时转移或清空。
- 语义与诊断：`semantics()` 导出角色/标签/状态/包围盒（与布局/命中/绘制同一几何）；`UiStats` 给出 rebuilds/layouts/paints、节点创建/销毁、订阅数、文本测量次数、玻璃回退、诊断列表与阶段耗时；`diagnosticsEnabled = false` 时统计不更新且输出一致；`UiLimits` 限制节点数、树深、副作用重入与文本缓存条目。
- 性能预算（`-O2` 单线程 headless）：约 1000 节点增量更新 ≤4 ms、悬停绘制帧 ≤2 ms、约 1000 节点冷挂载 ≤20 ms（实测约 2 / 0.6 / 11 ms）；设计交互预算按此对齐，不得以功能为由接受无证据回归。
- 本期限制（交接规范须写明）：无 `TextField`/IME/选区/剪贴板（阶段 4）；无浮层/Modal、动画与过渡、滚动视口/虚拟化列表；无完整 CSS 样式表解析、RTL 与 `@Widget` 宏；无平台无障碍桥接（仅导出语义树）；自定义 `Canvas` 为只读绘制（禁止在回调中注册订阅或写状态）。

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

## 平台宿主接入（f_view_core）

- 定位：`f_view_core` 是原生平台（`f_view` 七端）与 wasm（`f_view_wasm`）共用的平台无关宿主核心；**具体窗口/输入/FFI 不在本模块**，平台层只实现 `PlatformDriver`。
- 驱动契约：`describe()`（平台名与能力位）、`initialMetrics()`/`metrics()`（`WindowMetrics`：物理宽高、dpr、fontScale、安全区、减少透明/动态效果，非法值抛 `InvalidArgument`）、`prepareText(engine)`（平台读字体字节并注册到 `f_font` 引擎，核心不读文件）、`pollEvents(timeoutMs)`（有界等待，不得永久阻塞）、`present(PresentFrame)`（完整位图，不得跨帧持有位图引用）、`wakeup()`、`nowMs()`（单调毫秒）、`dispose()`（幂等）。驱动、会话与 `UiApp` 都在 UI 主线程调用；后台/JS 线程只投递事件到自己的队列并 `wakeup`，核心不持锁。
- 事件归一化：平台只产 `PlatformEvent`（物理像素指针坐标、按钮、滚轮增量、键名/文本/修饰键、焦点/度量/重绘/关闭等控制事件）；`normalizePointer(event, dpr)` 换算为逻辑 vp，`normalizeKey` 把 `Space` 规范化为 `" "`、其余键名（Tab/Enter/Escape/Backspace/Arrow*）原样；`InputQueue` 保序、连续 `Move` 合并为最新位置、容量满优先丢弃最旧 `Move` 并统计合并/丢弃计数。
- 会话：`ViewSession(view, driver, options!)` 构造时 `prepareText` → 读初始度量 → 以 `widthPx/dpr`、`heightPx/dpr` 为逻辑视口创建 `UiApp`（透传主题/诊断/上限/文本引擎）。`frame(timeoutMs)` 执行「poll→归一化入队→控制事件→派发→`app.frame()`→仅首次/尺寸变化/度量变化/强制重绘/绘制计数增加时 `clear` 位图、渲染、`present`」；空闲帧返回 `Idle` 且不渲染不呈现；`CloseRequested`/`stop()` 关闭后不再访问驱动；`run(maxIterations!, timeoutMs!)` 负责循环与退出原因，`requestFrame()` 请求更新、`wake()` 仅唤醒驱动。
- 度量同步：收到 `MetricsChanged` 重新读 `metrics()`：dpr/fontScale/安全区/无障碍变化调 `UiApp.setEnvironment(...)`，逻辑视口变化调 `setViewport(...)`，物理尺寸变化重建位图；度量未变不做额外工作。`setEnvironment` 保持节点身份/焦点/语义 id，等值更新无工作。
- 无窗口验收：用 `FakePlatformDriver` 注入 `PlatformEvent`、编排 `WindowMetrics`、记录 `presented()`/`lastPresented()`/`wakeupCount()`/`wasTextPrepared()`；配合 `session.app().semantics()`/`nodeBounds()`/`stats()` 做事件回放、度量变化、呈现节流与 `SessionStats` 断言（正常帧满足 `frames == presentedFrames + skippedFrames`）。测试可不注册字体，依赖 `f_ui` 缺失字体占位回退。
- 平台薄层职责（后续）：`f_view` 用 `common`/`specific` + cjpm source-sets 组织七端，`present` 按平台格式拷贝/上屏（XShm、StretchDIBits、CGImage、ANativeWindow、OHNativeWindow、watchOS 薄桥），平台垫片优先 `foreign func` + `@C struct`，仅必要处保留 C/ObjC/Swift/JS 薄层；`f_view_wasm` 以 cjcj 编译，JS 胶水做 DOM 事件→`PlatformEvent`（按 rAF 合并）、Canvas `putImageData` 与随包字体注入；`f_view.sys` 剪贴板/文件对话框/显示器/通知/拖放/多窗口能力在后续变更经能力位与独立接口扩展。
- 性能预算（`-O2` 单线程 headless）：10,000 个指针移动事件归一化+合并 ≤2 ms（实测约 0.5 ms）；1,000 次空闲帧 ≤3 ms 且零呈现零重建（实测约 0.24 ms）；400×300 约 50 控件点击交互帧与悬停绘制帧各 ≤8 ms（实测约 0.6 ms）。
- 验收提示：无真实窗口时用 `FakePlatformDriver` + `ViewSession` 作为「平台冒烟替身」，交付说明中区分「会话/事件/呈现逻辑已验证」与「真实窗口交互未验证（属 `f_view` 端）」。

## 后续模块接入点

- `f_font`（已实现）：`TextEngine` 产出布局与 `TextRun` / `TextGlyph`；`f_ui` 用其 `ParagraphLayout` 驱动测量，`f_view` / `f_view_wasm` 负责注入字体字节。
- `f_ui`（阶段 2 内核已实现）：设计系统 token 映射到 `Theme`/`Modifier` 与 `f_gfx` 绘参数；可访问性回退映射到 `glassSurface` 的 `quality` / `opaqueFallback`；平台事件与上屏经 `f_view_core` 的 `ViewSession`/`PlatformDriver` 注入 `UiApp`。文本编辑、浮层/动画、滚动与虚拟化、完整 CSS/RTL 与 `@Widget` 宏在后续阶段。
- `f_view_core`（已实现）：`PlatformDriver` 切口、事件归一化/队列与 `ViewSession` 帧循环已就绪；下一步在 `f_view`（Linux X11 先行）与 `f_view_wasm` 中实现驱动与平台薄层，并用 `FakePlatformDriver` 做平台无关回归。
- `f_view` / `f_view_core` / `f_view_wasm`：视图树经布局产出 `Canvas` 指令再交给 `Painter`；增量更新走 `DrawScene.replaceCommand` 与 `renderDirty`。
- 阶段 5.2：GPU `Painter` 实现完整液态玻璃折射/动态高光，补齐 GPU 基准后再更新本文件。


## 控件与运行能力（add-f-ui-widgets）

- 控件（`f_ui`）：`TextField`/`TextArea`（掩码/只读/占位/maxLength/提交/Enter 换行/`charset`）、`Checkbox`、`Switch`、`Slider`、`Image`（Contain/Cover/Fill/NoFit）、`ScrollView`+`ScrollController`、`List`/`ListItem`、`TableView`、`Tabs`/`TabItem`、`Tree`/`TreeNode`、`Accordion`/`AccordionSection`、`BladeView`/`BladeItem`（`AutoCollapseCountThreshold`）、`Dialog`、`Menu`/`MenuItem`、`Tooltip`（受控 `show` 或 `hover=true` 自动探测）、`Draggable`/`DropTarget`（4vp 阈值、accepts 过滤、浮层预览、模态限制、Esc 取消、滚动容器边缘自动滚动）。
- 样式：`ColorCodec.parse`（#RGB/#RRGGBB/#RRGGBBAA/命名色，非法抛 `UiException`）；`Modifier.foreground/background/border/borderSide/backgroundGradient/backgroundImage/borderRadius/paddingEach/padding(Insets)/marginEach/margin/font/textAlign/textOverflow/clip/transition`；`StateStyle` 支持 background/foreground/border/borderWidth/radius/opacity/shadow；`Theme.motion`/`withMotion`；覆盖顺序 主题→角色→状态→局部 Modifier→动画瞬时值。
- 文本省略：`TextOverflow.Ellipsis` 单行探测（`wrap=false`）+ 逐 rune 回退到可行前缀 + "…" 后重测量；`Clip` 保持截断诊断；测试需注册测试字体，`UiApp.textResultOf(path)` 可检查。
- 动画运行时：`Modifier.transition(durationMs, easing)`（或 `TransitionSpec`）驱动节点 opacity/background/borderColor/radius 过渡，中途改目标从当前插值继续；活动动画期间才继续出帧，settled 后空闲帧不重绘；`reduceMotion` 直接完成且动态开启立即结束；Dialog/Menu/Tooltip 打开默认按 `theme.motion.fast` 淡入；`UiApp.setClockMs/advanceClockMs/isAnimating/resolvedStyleOf` 用于确定性验收，`UiStats.animationsStarted/Completed`。
- 编辑与字符集：`TextEditOps`（UTF-8 rune 边界/选区/替换/删除）；Ctrl/Cmd+A/C/X/V、Shift 扩选、Home/End、只读与 maxLength；`f_ui.text.TextCodec`（`cangjie_tpc::charset4cj` 1.0.5，默认 UTF-8，GBK/Shift_JIS 等往返，未支持 BOM）按控件 `charset` 编解码剪贴板字节。
- 服务接口：`f_ui.services.ClipboardService`/`ImeService`（经 `UiOptions.clipboard/ime` 注入）；`f_view_core` 提供 `PlatformClipboard`/`PlatformIme`、`PlatformEvent.imePreedit/imeCommit/imeCancel`、`UiInput.pushIme`、`ViewSession.clipboardService()/imeService()`、`FakePlatformDriver` 内存实现；无服务时复制/粘贴安全失败并累计 `clipboardUnavailable` 诊断。
- 平台矩阵：Linux（缓存剪贴板、不支持 IME，WSL 实跑 e2e）；Windows（真实剪贴板 + `WM_IME_*`/imm32，`-limm32`，本机实跑）；Android（缓存+IME 记录，nightly SDK/NDK 编译通过，设备未运行）；HarmonyOS（代码+用例，未编译）；wasm（宿主剪贴板 + IME 编解码 + JS composition 模板，原生测试 4/4、cjcj 编译通过，浏览器未跑）；macOS/iOS（NSPasteboard/UIPasteboard 薄桥 + 用例，目标机编译）；watchOS（`supportsClipboard/Ime=false`）。
- 验收与预算：`f_ui` 72/72、`f_view_core` 19/19、`f_view` Linux 9/9 与 Windows 8/8、`f_view_wasm` 4/4、`f_font` 24/24、`f_gfx` 47/47；`ui-transition-frame-16ms`（8ms 预算）与 `ui-style-color-toggle`（4ms 预算）通过，settled 后空闲帧 `paints` 不变；颜色切换不增加 `layouts`。交付说明必须区分「已实跑」「仅编译/测试编译」「仅代码+用例」。
- 本期限制：无鼠标点选/拖选与跨行选区；浮层为内联受控绘制（无 overlay 根/焦点陷阱）；无滚动条/滚轮接入/触控拖动/大规模虚拟化；无 CSS 变换、径向渐变、`Animated` 包装；Accordion/BladeView/Tabs/List/Table 默认内部过渡未做。


## 平台层与真机验收（f_view / f_view_wasm）

- 定位：`f_view`（普通单包 `fountain::f_view`，原生七端）与 `f_view_wasm`（独立普通包）实现 `f_view_core` 的 `PlatformDriver`，窗口/输入/呈现/字体注入/服务落在平台层；`f_view_core` 保持无平台 IO。
- 平台区分：仓颉条件编译 `@When[...]`（Linux `os=="Linux" && env=="gnu"`、Windows `os=="Windows"`、Android `Linux && android`、Harmony `Linux && ohos`、macOS `os=="macOS"`、iOS `os=="iOS" && fview_watchos=="0"`、watchOS `fview_watchos=="1"`；`src/cfg.toml` 默认 `fview_watchos="0"`，watchOS 用 `--cfg "fview_watchos = 1"`）。cjpm 实验性 source-sets 带 `organization` 时存在 common cjo 路径与自定义 feature 命名缺陷（最小复现 `study/cjpm-source-set-org-repro`），因此采用普通单包 + `@When`。
- 薄层边界：优先 `foreign func`/`@C struct`；仅 macOS/iOS/watchOS 保留 Objective-C/Swift 极薄垫片（`shim/*.m`、`WatchHost.swift`），只做窗口/位图/事件/剪贴板桥接，不放布局或事件归一化逻辑。
- 工具链：cjcj 0.0.9（WSL `/home/running/cjcj-0.0.9/{android,ohos,wasm,stdx-wasm}`；Windows `D:\docs\work\cangjie\cjcj-0.0.9\{windows-x64\cangjie,stdx-windows-x64}`，需 UCRT `libwinpthread-1.dll`；既有 Windows SDK 缺 `libgdi32.a`）。Android/OHOS 另需官方 nightly SDK/STDX（`1.3.0-alpha.20270101001009`）与 Android NDK r27d。
- 验证矩阵口径：Linux 与 Windows 必须实机 `cjpm test`（含真实窗口冒烟、基准与平台服务）；Android 在 WSL 用 nightly SDK/STDX/NDK 完成 `cjpm build` 与 `cjpm test --no-run`；wasm 原生内存宿主 `cjpm test` + cjcj `wasm32-js` 编译，浏览器验收由用户执行；Apple 仅代码+测试用例（目标机编译）；HarmonyOS 在 nightly OHOS SDK/STDX + DevEco Native sysroot 下 `cjpm build` 与 `cjpm test --no-run` 通过（见「HarmonyOS 交叉构建与 Native sysroot」节），实机运行未验证。
- 平台服务：`PlatformClipboard`/`PlatformIme` 可选接口，`ViewSession` 通过 `driver as PlatformClipboard/PlatformIme` 探测注入 `UiOptions`，`PlatformInfo` 同步能力位。Linux 实现 X11 CLIPBOARD 选择协议（`CLIPBOARD`/`UTF8_STRING`/`TARGETS`、SelectionRequest 应答、ConvertSelection/Notify 读取、SelectionClear 失效）且 `supportsIme=false`；Windows 使用 `FountainClipboard` 自定义格式与 `WM_IME_*` + imm32（`-limm32`）；wasm 经 `WasmHost` 剪贴板与 `WasmEventCodec.ime*`；Android/Harmony 进程内缓存与 IME 记录；macOS/iOS 经垫片 NSPasteboard/UIPasteboard；watchOS 能力位 false。
- 性能预算（`-O2`）：Windows/Linux `present` 400×300 ≤3ms、`pollEvents(0)`×1000 ≤10ms、端到端点击帧 ≤16ms；平台层只做拷贝/路径与事件泵。
- 交互与模态验收（`f_ui` 细化）：鼠标点击/拖选文本、`WheelEvent` 滚动与滚动条、10k List 滚动帧（6ms 预算）；Dialog 打开时全视口遮罩、背景指针拦截、Tab 焦点陷阱、关闭归还焦点、Esc 关闭；Menu 上下键高亮/Enter 选择/外部点击关闭；断言用语义边界/`resolvedStyleOf`/像素与状态计数，不依赖易碎坐标。
- 交付说明必须逐平台写清「已实跑」「仅交叉编译/测试编译」「仅代码+测试」以及未验证项（HarmonyOS 编译、Android/wasm/Apple 运行时、浏览器 CSP/字体）。


### 变换、跨行文本与浮层细化（add-f-gfx-transform）

- 变换：`f_gfx.Canvas.transformGroup(rect, Transform2D, children, opacity)` 将子命令绘制到局部离屏位图后用逆变换双线性采样合成（奇异矩阵跳过、离屏字节计入 `offscreenPeakBytes`）；`Modifier.transform(translateX, translateY, scale, rotateDeg)` 以节点中心为支点组合 `T(-c)→S→R→T(c+d)`；收尾细化后命中测试使用同一矩阵的逆变换（布局与 `nodeBounds` 仍为未变换几何）。
- 文本：TextArea 支持跨行选区、`ArrowUp/Down` 行间移动、`Shift+Up/Down` 跨行扩选、`Home/End` 行首尾、逐行选区高亮；收尾细化后字体已登记时按真实字形 advance/行高映射，缺字体回退 8vp/20vp。
- 浮层：`overlayRectOf` 统一 Menu/Tooltip 矩形——`Menu(anchorX, anchorY)` 右/下溢出向左/上翻转并夹在视口；`Tooltip(delayMs)` 按 UI 时钟延迟显示、任意指针 Down 立即隐藏；绘制/命中/外部点击共用该矩形。
- 验收：`f_gfx` 49/49、`f_ui` 82/82（该变更收尾时）；像素断言覆盖平移/缩放/旋转/组透明，语义与坐标断言覆盖跨行选区、菜单翻转、Tooltip 延迟/隐藏。


### 收尾细化（add-f-ui-final-polish）

- 变换后命中：`UiApp.hitTest`、指针派发、拖拽与 Tooltip hover 使用 `nodePaintTransform` 逆矩阵把指针映射回节点局部坐标；平移/缩放/旋转后的控件在视觉位置命中、原布局位置不命中。
- 字形精确文本：TextField/TextArea 行盒、累计 advance、行高、光标/选区矩形、鼠标索引、上下行落点、`imeCursorRect` 共用 `TextMeasurer` 度量，`UiApp.caretRectOf(path)` 可验收；缺字体回退 8vp/20vp；密码模式按 rune 映射 `*`。
- Tooltip hover：`Tooltip(show, message, delayMs, hover: Bool = false)` 悬停节点布局盒后按 `delayMs` 计时显示；移出立即取消/隐藏；按下隐藏且移出前不复现，移出再进入重新计时；触发区为 Tooltip 节点自身布局盒。
- 拖拽自动滚动：指针位于最近 `ScrollView`/`List`/`TableView` 上下 28vp 边缘区时，每次移动与每帧滚动 4~8vp（按深度线性）；事件处理前同步布局使 DropTarget 命中基于最新滚动位置；离开/释放停止。
- 每边圆角：`Modifier.borderRadiusEach(topLeft, topRight, bottomRight, bottomLeft)`、`ResolvedStyle.radius*Px`；背景/渐变/玻璃回退/描边/阴影/背景图裁剪/`clip()` 使用四角路径并按 CSS 规则 clamp；统一 `borderRadius`/状态/半径过渡仍同时写四角。
- `Animated` 包装：`Animated(target, builder, spec, key)` 以 `TransitionSpec`/`EasingKind` 与 UI 时钟插值并逐帧重建子控件；首帧取目标值，目标变化从当前显示值续接，`reduceMotion`/零时长直达终值，收敛停帧并计入 `isAnimating()`/`UiStats.animationsStarted/Completed`。
- 验收：`f_ui` 94/94；像素/坐标/时钟/计数断言覆盖上述六项，并保持既有 82 用例回归通过。剩余限制：浮层仍树序、每边圆角不参与 radius 过渡、`Animated` 仅标量插值、自动滚动无惯性、文本仅水平 LTR 逐码点整形。


### 完整性扩展（add-gui-completeness）

- 输入：TextField/TextArea 视口滚动（`UiApp.inputScrollOf(path)`，绘制裁剪+光标自动可见）；密码选区按星号布局映射并绘制高亮。
- 浮层：`Tooltip(target, message, delayMs, key)` 目标包装 + `tooltipOpacityOf(path)` 淡入；`Modifier.zIndex` 稳定排序浮层，多 Dialog/Menu/Tooltip 同开，Esc/模态取最高 z。
- 拖拽：拖拽自动滚动支持上下左右边缘，按住线性加速（上限 4x）与 0.82 指数惯性；`ScrollController.offsetX/scrollToX`、`UiApp.scrollOffsetX(path)`。
- 样式：`borderRadiusEachPercent`/`borderRadiusElliptical`（CSS 半径 clamp）与四角逐角过渡；`StyleSheet.parse` + `modifierFor(tag,id,classes,flags)`（选择器/伪类/`--var`/`!important`/常用属性）；`LayoutDirection.Rtl` 镜像 Row/Column/Stack 与文本对齐。
- 动画：`AnimatedColor`/`AnimatedTransform`/`AnimatedSize`、`Animated(..., spring: Some(SpringSpec))`、`ui-animated-frame-16ms` 基准；`@Widget` 宏（`fountain::f_ui.macros`）。
- 文本/平台：`Modifier.verticalText()` + `WritingMode.Vertical`；GSUB 连字、简化 Bidi；`PlatformAccessibility` 接口与 `ViewSession` 语义同步（各平台驱动内存实现）；`GpuCommandEncoder` 批次编码。
- 边界：无 `@media`/`calc()` 等完整 CSS；Bidi/竖排/GSUB 为简化子集；GPU 编码仅保守四边形批次，CPU 仍为唯一光栅后端；无障碍为内存记录接口未接原生 API；HarmonyOS 交叉编译与测试编译已通过（需 DevEco Native sysroot，见平台节），实机未验证。

### 原生补齐（add-gui-native-completion）

- CSS：`StyleSheet` 支持 `@media`（width/height/orientation/prefers-color-scheme/prefers-reduced-motion）、`@supports`、`@layer`、`calc()/min()/max()/clamp()`、属性选择器与 `+`/`~`、`:not/:nth-child/:is/:where`、`rgb()/rgba()/hsl()`、继承（color/font）、`parseColor` 与 `modifierFor(..., media, parent)`；已修复数学函数逗号切分、HSL 色相扇区 clamp 与选择器列表顶层逗号切分（`f_ui`）。
- 复杂文本（`f_font`）：GSUB Script/Feature/Lookup 解析与 `liga/rlig/calt/dlig/ccmp/clig` 过滤、type1 单替换 + type4 连字；UAX#9 显式嵌入/覆盖/隔离栈、隐式级别与 L2 重排；`vhea/vmtx` 纵向度量与竖排非 CJK 字形 90° 旋转。
- GPU：`f_gfx` 生成真实三角批次（圆角扇/路径耳切/描边四边）并带裁剪与透明度；`GpuBatchRasterizer` 为批次光栅后端；`EglGlesRenderer` 在 Linux/Android 经 `dlopen` 绑定 EGL + OpenGL ES 3，离屏 FBO 渲染并回读，WSL Mesa 与 CPU 像素一致；`SessionOptions.preferGpu` 可启用，其它平台回退 CPU 并标记 `degraded`；`WebGpuEncoder` 输出 WGSL + 交错顶点/uint32 索引，`f_view_wasm/js/webgpu_backend.js` 绑定 `navigator.gpu`（浏览器运行待验收）。
- 无障碍原生桥：`PlatformAccessibility.supportsNativeAnnounce()`；wasm 经 `WasmHost.updateAccessibility/announceAccessibility` + JS `createAccessibilityBridge()`（隐藏 ARIA 树/aria-live）；Windows `NotifyWinEvent`；Linux X11 `_FOUNTAIN_A11Y_TREE`/`_FOUNTAIN_A11Y_ANNOUNCE`；Apple 垫片 NSAccessibility/UIAccessibility（仅代码）；Android/Harmony 内存对齐。验证口径与边界见 `f_ui/doc/verify-add-gui-native-completion.md`。

### wasm 应用入口（add-f-view-wasm-entry）

- 构建：`f_view_wasm/build_wasm.sh` 临时把 `wasm_adapter/*.cj` 并入 `src/`（去同包 import）后执行 `cjpm build --target wasm32-js` 并清理；`[target.wasm32-js] link-option="--import-undefined"` 把 `foreign func fview_js_*` 变为 `env` wasm imports；原生 `cjpm test` 不受影响。
- 导出：`WasmEntry.cj` 的 `@C` 入口 `fview_init/fview_frame/fview_pointer/fview_wheel/fview_resize/fview_key/fview_ime_preedit/fview_ime_commit/fview_ime_cancel/fview_focus/fview_close/fview_shutdown`，整数 Int32、浮点 Float64、字符串 `(CPointer<Byte>, Int32)`；内置演示界面（红/绿色块、`Count N` 按钮、TextField）。
- 运行时：`js/fview_wasm_runtime.js` 的 `loadFViewWasm(urlOrBytes,{canvas})` 直接实例化 raw wasm，提供 WASI 预览 1 最小垫片与 `env` 回调、Cangjie wasm 运行时初始化序列、`malloc/free` UTF-8 字符串包装、`attachFViewWasm` 胶水与 Canvas 2D `putImageData`；自动自测 `js/selftest/browser_app.html` 14 项（init/首帧/画布像素/点击/ARIA/IME/键盘/resize/胶水事件/shutdown），WSL Chromium 与 Windows Chrome 均通过。
- 边界：未注入字体时文本字形不绘制；`fview_js_load_font`/`clip_read` 返回空；生成的 `.mjs` loader 只暴露 loader API（应用走 runtime）。

### wasm 字体加载与剪贴板读取（add-f-view-wasm-font-clipboard）

- 字体：`@C fview_register_font(familyPtr,familyLen,dataPtr,dataLen)` / `fview_font_count()`；`fview_init` 把全局字体表转 `WasmDriverOptions.fonts` 注入 `TextEngine`（须在 init 前注册）；JS `app.registerFont(family, bytes)`、`options.fonts`。
- 剪贴板：`JsWasmHost.readClipboardBytes()` 解析 `fview_js_clip_read()` 返回的 `[u32 小端长度][字节]`；JS `fview_js_clip_read` 复用宿主缓冲、`setClipboard/getClipboard/options.clipboard`，Ctrl+V 粘贴生效；`shutdown` 释放缓冲。
- 自测：`make_test_font.mjs` 合成 TTF（数字/Count/AB/中文你好）→ `browser_app` 17 项（字形像素 >10、Ctrl+V 得「你好aAB」），WSL Chromium 与 Windows Chrome 均 17/17；总 24/24 + 5/5 + 17/17。


### 规格边界与平台后端（add-gui-final-boundaries）

- CSS（`f_ui`）：`@keyframes`/`animation-*` 经 `StyleSheet.keyframes` 与 `sampleKeyframes`/`sampleAnimation` 采样为 `Modifier`（由应用时间驱动）；`:has()`（后代/`>`）、`:empty/:only-child/:nth-last-child()`、属性 `*=`/`|=`；`@font-face` 解析（`fontFaces()`）；`vw/vh/vmin/vmax/rem/em/%` 单位（`rem` 来自 `:root` 字号、`em` 来自元素计算字号）；`::before/::after` 经 `pseudoElement*` 返回 `CssPseudoElement`，不自动建节点。
- 文本（`f_font`）：GSUB 支持 ScriptList/语言系统选择（`TextStyle.scriptTag/languageTag`）与竖排 `vert/vrt2`；GPOS 支持 `kern/vkrn` 成对调整（lookupType 2 format 1/2、type 9 扩展）并写入 `ShapedGlyph.xOffset/yOffset`；UAX#9 覆盖显式嵌入/隔离、W1–W7、N0 括号配对、N1–N2、I1–I2、L1/L2。设计 Arabic/Indic 连写或 GPOS mark 定位时仍需上层降级说明。
- GPU（`f_gfx`）：Linux 用 EGL/GLES3，Windows 同 `EglGlesRenderer` 为 WGL/OpenGL（`backendName()=="opengl-wgl"`，隐藏窗口 + FBO + GLSL 130，路径 `@When[os=="Windows"]`）；其余目标返回 `degraded` 的 CPU 批次渲染。无 Vulkan/Metal/D3D。
- 无障碍（`f_view` Linux）：`AtspiBridge` 经 libdbus-1 动态绑定导出 `org.a11y.atspi.Accessible`/`Component`/`Properties` 对象与 `Announcement` 信号，`pump()` 需在事件循环中定期调用（`NativePlatformDriver.pollEvents` 已接入）；无总线时仍保留 X11 属性桥。
- wasm（`f_view_wasm`）：运行时 `cspHint`/`describeEnvironment`/`explainClipboardError` 给出 CSP（需要 `wasm-unsafe-eval`）、安全上下文与剪贴板失败的可读提示；`csp_blocked.html`/`csp_ok.html` 为自动检查页。

### HarmonyOS 交叉构建与 Native sysroot（2027-01-01）

- HarmonyOS sysroot 不在仓颉 ohos SDK 内，而来自 HarmonyOS/OpenHarmony Native SDK（DevEco Studio 的 `sdk/default/openharmony/native/sysroot` 或 OpenHarmony SDK 的 `native/sysroot`），含 `usr/lib/aarch64-linux-ohos/{Scrt1.o,crti.o,crtn.o,libc.so,libm.a,libdl.a,libnative_window.so,libnative_buffer.so}`。
- 构建环境：`CANGJIE_OHOS_SYSROOT=<sysroot>`、`DEVECO_OH_NATIVE_HOME=<native 目录>`、`DEVECO_CANGJIE_HOME=<ohos cangjie sdk>`（后两者供 `charset4cj` 依赖配置）；模块 `cjpm.toml` 的 `[target.aarch64-linux-ohos]` 写 `-B/-L "${CANGJIE_OHOS_SYSROOT}/usr/lib/aarch64-linux-ohos" --sysroot "${CANGJIE_OHOS_SYSROOT}"`——`-B` 必需，否则自带 `ld.lld` 不通过 `-L` 查找裸名 `Scrt1.o/crti.o/crtn.o`；`f_view` 另加 `link-option = "-lnative_window -lnative_buffer"`。
- 实测（WSL，nightly `1.3.0-alpha.20270101001009` + DevEco 5.0.0.71 API 12 sysroot）：`cjpm build --target aarch64-linux-ohos` 与 `cjpm test --target aarch64-linux-ohos --no-run` 均通过（产物 aarch64 ELF，interpreter `/lib/ld-musl-aarch64.so.1`）；实机运行未验证。

### 进度条与单选框（ProgressBar / Radio）

- `f_ui` 新增 `ProgressBar(progress, label, indeterminate)`（轨道+主色填充，label 上方显示标签与百分比，不定模式为固定中段示意块；`role=progressbar`、`value="50%"/"indeterminate"`，不可聚焦）与 `Radio(checked, label, onChange)`（圆形外圈+内点，点击/Space/Enter 仅选中不可取消；`role=radio`、`value="true"/"false"`）及 `RadioGroup(options, selectedKey, onSelect)` 受控工厂（生成独立 Radio 子节点，互斥由调用方信号更新）。
- 测试：`ProgressRadioTest` 3 项（进度条像素/夹取/语义、RadioGroup 点击+键盘选择、禁用不选）；`f_ui` 118/118。
