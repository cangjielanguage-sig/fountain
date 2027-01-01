# Design: 新增声明式 UI 内核模块 `f_ui`

## Context

- 总纲：`docs/图形界面库设计.md` §3（模块边界：`f_ui → f_gfx / f_font`）、§6（UI 内核：声明式 + 保留式协调、单一几何真相、样式主题、事件焦点、自适应）、§7（响应式与绑定）、§11 阶段 2。
- 上游已落地：`f_gfx`（`Canvas` / `DrawScene`、`Brush` / `GlassStyle`、`CpuRasterizer`、`Bitmap`、`Pointer` 无关的单位 `Px/Vp/Fp/Deg`、`Color`、`Rect`、`TextRun` / `TextGlyph`）；`f_font`（`TextEngine.register/layout/buildRuns`、`TextStyle`、`ParagraphLayout`、`FontRegistry`、`FontLimits`）。
- 本模块只做「状态 → 声明式控件描述 → 保留节点树 → 布局/命中/语义/绘制指令」，不做窗口、输入设备读取、平台循环与 IME；平台层在后续 `f_view` / `f_view_wasm`。

## Goals / Non-Goals

**Goals**

1. 细粒度响应式内核：`Readable` / `Signal` / `Computed` / `Effect` / `Scope`、自动依赖收集、`batch` / `untracked`、判等策略与 `modify` 强制通知、可靠释放。
2. 绑定：读写绑定、投影、校验、方向（默认 OneWay）、写回时机、失败保留输入不覆盖模型。
3. 布局：约束、`vp`/`px`/`fp` 换算、`Row`/`Column`（Flex）、`Stack`、`Grid`、`AspectRatio`、`Spacer`、断点与安全区、两级缓存、文本测量接入 `f_font`、溢出诊断。
4. 主题与样式：token、亮暗主题与 `ThemeScope`、语义角色样式、交互状态叠加、Modifier 链与阶段标记、样式优先级、`glassSurface` 映射 `f_gfx` 玻璃与回退。
5. 声明式控件与保留式协调：`Text` / `Button` / `Row` / `Column` / `Stack` / `Grid` / `Spacer` / `AspectRatio` / `ThemeScope` / `Canvas` / `Keyed` / `ForEach`；键身份复用、局部状态/焦点保持、离树释放。
6. 运行时：build/layout/paint 脏标记、帧生命周期、事件捕获/目标/冒泡、命中测试、焦点环与键盘导航、`f_gfx` 绘制输出（含文本）、语义树导出、诊断与上限。
7. 性能：交互态仅 paint；增量更新 ≤4 ms、交互帧 ≤2 ms、千节点冷挂载 ≤20 ms（`-O2` 单线程 headless）；基准与回归门禁。

**Non-Goals（本期明确不做）**

- `@Widget` 注解宏与尾随 lambda 语法糖（`Column { ... }`）：本期视图函数是普通仓颉函数，容器用命名参数 `children: [...]` 构造；宏语法后续单独变更，不改变控件值模型。
- 平台窗口/事件循环/输入法/剪贴板/IME 文本编辑（`f_view`、阶段 4）；`TextField` / 选区 / 光标不在本期。
- 滚动视口 `ScrollView` / 虚拟化列表 `Lazy*`、浮层 `Overlay` / `Portal` / `Modal`、动画/过渡、拖放。
- 完整 CSS 样式表解析、RTL、编译期样式 hash、密度自定义（密度 token 预留）。
- 平台无障碍树桥接（阶段 5；本期只导出语义树供测试与后续桥接）；命令式 UI 事务/ref/query；不透明外部子树。
- GPU `Painter`（5.2）；复杂整形与 Bidi（`f_font` 5.4）。

## 模块结构

```text
f_ui/
  cjpm.toml                 # cjc-version 1.3.0, version 1.3.2036, dynamic, --dy-std -O2；依赖 f_gfx、f_font
  README.md / README_en.md
  doc/spec/add-f-ui/
  src/
    f_ui.cj                 # 门面：public import 子包
    reactive/               # Readable/Signal/Computed/Effect/Scope/batch/untracked/EqualityPolicy
    binding/                # Binding<T>、BindingMode、BindingWriteBack、BindingError、投影
    theme/                  # Theme/ThemeTokens（颜色/字阶/间距/圆角/阴影/glassSurface）、ThemeController、ThemeScope
    style/                  # Modifier、ModifierPhase、控件角色样式、状态叠加与样式解析
    layout/                 # Constraints、Alignment、布局引擎、TextMeasurer、断点、安全区、溢出诊断
    widgets/                # Widget 值类型与构造器（核心控件集、Keyed/ForEach）
    events/                 # 输入事件、事件阶段、FocusManager、命中与派发
    runtime/                # Reconciler/Node、UiApp、Frame、Painter 输出、Semantics、UiStats、UiLimits、UiException
```

依赖方向（无环）：

```text
f_gfx / f_font ← theme ← style ← layout ← widgets ← runtime
                  ↑        ↑       ↑        ↑
                reactive / binding ←──────┘（runtime 负责把节点作用域接到 Scope）
```

- `reactive` 与 `binding` 只依赖 std；`theme` 依赖 `f_gfx.geom.Color` 与 `f_font` 的 `TextStyle` 概念；`layout` 依赖 `theme` / `f_gfx.geom`（`Vp/Px/Fp`、`Rect`）与 `f_font`（`TextEngine`）；`widgets` 依赖前四者；`runtime` 依赖全部 + `f_gfx.raster`/`base`。
- `f_ui/cjpm.toml` 参照 `f_gfx/cjpm.toml`（`cjc-version = "1.3.0"`，`--dy-std -O2`，目标段一致）；`[dependencies]` 仅 `"fountain::f_gfx" = { path = "../f_gfx" }`、`"fountain::f_font" = { path = "../f_font" }`。
- `.modules` 在 `f_font` 后追加 `f_ui`；根 `cjpm.toml` 聚合依赖不动。

## Decisions

### D1. 响应式内核（`reactive`）
- `public interface Readable<T> { prop value: T { get } }`；`public class Signal<T> <: Readable<T> & Writable<T>`；内部 `version: Int64`、`subscribers: ArrayList<Observer>`。读取 `value` 时若存在活跃 tracker，则把 `(source, id)` 记入当前追踪上下文（按 source id 去重）；写入：按策略判等（默认结构相等 `==`？——`T` 无 `Equatable` 约束时使用可选的 `EqualityPolicy<T>` 比较器，默认 `compare: Option<(T, T) -> Bool> = None` 视为“不等”并在写入时总是通知；`EqualityPolicy.Structural` 需显式比较器；`Never` 忽略比较器）。为兼顾通用性：`Signal<T>` 构造参数 `compare!: Option<(T, T) -> Bool> = None`（默认每次写入都通知）与 `modify(fn)` 强制通知；`ValueEquality.toSignal` 提供值类型判等辅助。文档写明默认策略“每次写入都通知”，结构写回由绑定/`batch` 去重；调用方可传比较器获得相等抑制。**修订**：`Signal` 默认采用 `compare` 缺省时“同值不通知”仅对 `Equatable`？仓颉泛型无运行时 `Equatable` 约束，故缺省为“总是通知”；提供 `Signal.withComparator(...)` 与静态构造 `Signal.of(value, compare)`；绑定写回前做比较（D3），控件只在需要时写入。
- `Computed<T>`：懒求值，持有 `value: Option<T>`、`dirty: Bool`、依赖列表 `deps: ArrayList<DepEntry>`、版本戳 `version`；读取时若 dirty 则清空旧 deps 后重新求值（求值期间作为活跃 tracker 收集依赖，并记录上游版本）；写上游只把依赖它的 Computed/Effect 标脏并传播（深度优先去重），不递归求值，保证同批多上游只重算一次（glitch-free）。
- `Effect`：实现 `Observer`，依赖变更置 `dirty`，在 `flush` 中执行；执行期间记录活跃 tracker；若执行中写入了自身依赖，则本次结束后置 `pending` 再执行一次（上限见 `UiLimits.maxEffectReentry`，默认 100；超限抛出/记录诊断 `UiException` 与统计）；`batch(fn)` 维护深度计数与 `pendingObservers` 去重集合，最外层退出或异常时统一 flush；`untracked(fn)` 临时清空活跃 tracker 并在 finally/异常后恢复。
- `Scope`：持有 `resources: ArrayList<Disposable>`（订阅、Effect、子 Scope），`createEffect`/`createComputed`? （Computed 不自动订阅源：订阅发生在下游依赖读取时；Scope 负责注册 `Observer` 的订阅与 `Effect` 的清理），`dispose()` 逆序释放并标记；订阅接口 `subscribe(observer) -> Int64` / `unsubscribe(id)`。运行时每个节点持有一个 `Scope`，节点卸载即 `dispose()`。
- 线程：单 UI 线程模型（不依赖 `std.sync` 锁）；不假定多线程。

### D2. 绑定（`binding`）
- `public class Binding<T>`：`read: () -> T`、`write: Option<(T) -> Unit>`、`mode: BindingMode`、可选项 `convert/validate`。工厂：`Binding.of(signal: Signal<T>)`（默认 `OneWay`，显式 `mode: TwoWay` 才带写入）、`Binding.readonly(...)`、`Binding.map<U>(forward: (T) -> U, backward: (U) -> Option<T>)`。
- 写回入口：`set(raw: U) -> BindingResult`（转换 → 校验 → 判等 → 写回）；`BindingResult` 为枚举/类（`Ok` / `Invalid(message)` / `ReadOnly`）；失败不改源、设置 `errorState: Option<String>`，下一次成功后清除；写回前用与源相同的比较器或其他值判等，相同值不调用 `write`。
- `BindingWriteBack`：`Immediate`（立即校验写回）与 `OnCommit`（暂存 `pending` 候选，`commit()` 校验写回、`cancel()` 丢弃）；`OnBlur`/`OnEnter` 留待文本控件阶段 4。
- 投影：`ProjectedBinding<T>` 持有父对象引用与字段 getter/setter，写入在 `batch` 内更新父对象并合并通知（父对象为 `Signal` 时通过 `modify` 强制通知一次；父对象普通实例时调用单次变更回调）。
- 防回声：读取本身不触发写入；外部源变化后映射的读取返回新值，标量缓存与上次写回值比较仅在显式调用 `set` 时发生。

### D3. 布局（`layout`）
- 单位：复用 `f_gfx.geom` 的 `Vp`/`Px`/`Fp`；`UiEnv{dpr: Float64, fontScale: Float64, viewportWidthVp/HeightVp, safeAreaInsets(top/right/bottom/left), breakpoint?, reduceTransparency: Bool, reduceMotion: Bool}`；`vpToPx(v) = round(v * dpr * 100)/100`；`fpToPx(fp) = fp * fontScale * dpr`（布局以物理像素为内部单位）。`Constraints{minWidth,maxWidth,minHeight,maxHeight}`（像素），构造校验并规范化（`min>max` 抛 `UiException(InvalidArgument)`）。
- 布局算法与 `widgets` 对应：
  - `Row`/`Column`（`Flex`）：先按子项首选尺寸与 `gap` 计算总尺寸；找出 `flex > 0` 子项，把剩余主轴空间（`max(0, avail - fixed - gaps)`）按权重分配；逐项子约束（弹性项给固定主轴、非弹性项给 `maxWidth` 松/紧按规则）；交叉轴按 `align`（Start/Center/End/Stretch）；`justify` 分配剩余主轴余量（Start/Center/End/SpaceBetween/SpaceAround）。超出可用空间时父约束截断并在 `UiStats.overflow` 记录。
  - `Stack`：对子项递归以父约束测量，尺寸取子项最大宽高（或父紧约束），按 `Alignment`（9 宫格）定位。
  - `Grid`：`columns >= 1`（否则 `InvalidArgument`），列宽 = `(可用宽 - gap*(columns-1)) / columns`；子项按行放置、行高取该行最高子项；`wrap: true` 时自动换行（行数由子项数与 columns 决定）；`wrap: false` 时超出行数按同样规则继续（本期统一按列数自动换行，`wrap` 作为是否限制列数？简化：始终按 `columns` 折行，`wrap` 预留字段默认 true）。
  - `Spacer`：有 `flex: 1` 默认值的空节点；`AspectRatio`：按宽高比在给定/父约束下确定尺寸，遵守 min/max 约束。
  - `Text`：由 `TextMeasurer` 测量；`wrap: true` 使用 `TextLayout.layout(maxWidth: Some(availPx))`；`wrap: false` 用不限宽布局但布局框宽取 `min(measured, maxWidth)`，记录截断诊断并按框裁剪绘制。
- 文本测量：`TextMeasurer` 包装 `f_font::TextEngine` 与主题字阶；`measure(text, style, maxWidthPx, wrap) -> TextMeasureResult{width, height, lineCount, layout: Option<ParagraphLayout>, missingFont: Bool}`；未登记字体族捕获 `FontException(InvalidArgument)` → 返回 `width=0, height=fontSizePx*lineHeight*1`（常规行数无法确定，按 1 行占位）并记录 `diagnostics.missingFont`；按内容+约束+样式签名做缓存（`HashMap<String, TextMeasureResult>`，键含字体族/字号/字重/字距/行高/文本哈希/最大宽/wrap；文本按整串作键可接受）。
- 两级缓存：节点级布局缓存键 `(约束签名, 样式版本, 内容版本)`；`layout` 仅当节点 layout 脏或约束/内容变化时重新执行；文本测量另按内容签名缓存并在子树复用时直接复用上次 `TextLine`/字形缓存（后端由 `f_font` `TextEngine` 缓存）。
- 断点与安全区：`Breakpoint.fromWidth(widthVp)`：`<600 compact`、`600..<840 medium`、`>=840 expanded`；根布局先把视口减去 `safeAreaInsets`；`UiApp.breakpoint()` 与语义可用给测试。`fontScale` 影响 `fp` 像素与文本实际字号，200% 时文本换行随 `f_font` 规则变化。
- 溢出诊断：`LayoutDiagnostic{nodeId, kind(Overflow/TextTruncated/MissingFont), axis, desired, available}` 收集于 `UiStats.diagnostics`；不回退崩溃。节点数/深度超过 `UiLimits` 抛 `UiException(LimitExceeded)`。

### D4. 主题与样式（`theme` / `style`）
- `Theme` 不可变数据：`colors: ThemeColors`（`background`, `surface`, `surfaceAlt`, `text`, `textMuted`, `border`, `primary`, `onPrimary`, `accent`, `success`, `warning`, `danger`, `info`）、`typography: Typography`（`body`/`label`/`title` 等 `TextToken{family, fontSizeFp, weight, lineHeight, letterSpacing}`）、`spacing: SpacingTokens`（`xs/sm/md/lg/xl` 为 Vp 或 Float64）、`radii: RadiusTokens`（`sm/md/lg/full`）、`shadows: ShadowTokens`（`sm/md/lg` 为 `ShadowSpec`）、`glass: GlassTokens`（`blurRadius, tint, vibrancy, refraction, highlight, quality, opaqueFallback`）、`roles: RoleStyles`（`text`, `label`, `button`, `surface` 的 `RoleStyle`：背景色/前景色/圆角/内边距/字体 token/边框/阴影/状态覆盖 `hover/press/focus/disabled`）。`Theme.light()` / `Theme.dark()` 默认值；`Theme.withGlass(...)` 等返回新主题。
- `ThemeScope` 控件把 `theme` 放入 `UiContext` 供子树解析；`ThemeController` 持有 `Signal<Theme>` 供亮暗切换（写入即触发重建相关节点）。
- `Modifier`：值对象，保存有序操作列表 `ArrayList<ModifierOp>`；每项含 `phase: ModifierPhase`（`Layout` / `Paint` / `Event`，可组合）与参数；支持 `padding(vp)`, `background(color)`, `border(width, color)`, `borderRadius(vp)`, `width(vp)`, `height(vp)`, `size(w, h)`, `align(Alignment)`, `opacity(f)`, `glass()`, `then(other)`、`id(key)`；`then` 连接两个链（顺序保持），相同属性后写覆盖前写（在解析时合并）。
- 样式解析顺序：主题 role 默认 → 控件 `modifier` 链逐项覆盖 → 交互状态覆盖（`disabled` > `press` > `focus` > `hover`，状态样式只覆盖其声明属性）；解析结果 `ResolvedStyle`（背景刷、边框、圆角、字体、文字色、内边距、透明度、阴影、玻璃参数）。Modifier 只含 Paint/Event 阶段变更时节点只标 paint 脏，不触发 layout。
- 玻璃：`ResolvedStyle.glass: Option<GlassSpec>`；paint 时映射 `f_gfx.GlassStyle` 并调用 `Canvas.drawGlass`；`reduceTransparency == true` 或 quality==Off/opaqueFallback 时改用不透明回退色（`f_gfx` 侧也按 `opaqueFallback` 处理），记录 `glassFallback` 统计；文本在玻璃之后绘制（不参与模糊）。
- 状态样式对比度由主题作者保证，测试用 `f_ui` 自带对比度计算或与技能 `contrast_check.py` 一致公式校验主题默认色对的 AA 对比度（正文 ≥4.5:1）。

### D5. 控件值与控件集（`widgets`）
- `Widget` 为不可变值（`class`/`struct`），由 `kind: WidgetKind`（枚举）与属性字段组成；提供构造器函数（类名即函数形式）：`Text(text: String, modifier!: Modifier = ..., style!, wrap!: Bool = true, key!: String = "")`、`Button(label: String, modifier!, onClick!: Option<() -> Unit> = None, enabled!: Bool = true, key!: String = ...)`、`Row(gap!: Vp = 0.vp, padding!: Padding = ..., justify!: Justify = Start, align!: CrossAlign = Start, modifier!, children: Array<Widget>, key!)`、`Column(...)` 同 Row 主轴相反、`Stack(alignment!: Alignment = TopStart, modifier!, children: Array<Widget>, key!)`、`Grid(columns: Int64, gap!: Vp = 0.vp, modifier!, children: Array<Widget>, key!)`、`Spacer(modifier!, key!)`、`AspectRatio(ratio: Float64, modifier!, child: Widget, key!)`、`ThemeScope(theme: Theme, child: Widget, key!)`、`Canvas(onDraw: (DrawContext) -> Unit, modifier!, key!)`、`Keyed(key: String, child: Widget)`、`ForEach<T>(items: Array<T>, key: (T) -> String, builder: (T) -> Widget)`（或构造为返回 `Widget` 列表的 `KeyedChildren` 代理节点）。
- 局部状态与钩子：为保留节点提供 `UiScope`/`NodeHooks` 上的 `onMount / onDispose`；本期控件内无内置状态（文本编辑在阶段 4），局部状态由外部 `Signal` 持有；`Keyed` 复用节点身份与节点上的作用域资源（Canvas 等），`onMount/onDispose` 用于子树副作用。
- `Canvas` 回调签名 `(DrawContext) -> Unit`，`DrawContext` 暴露 `canvas: f_gfx.raster.Canvas`、`size: Rect`（像素）、`theme: Theme`、`env: UiEnv`；只读约定（文档与评审约束），不在绘制期注册依赖/写状态。
- 所有控件可带 `key`（默认按位置自动生成路径键）；文档禁止用数组下标当业务身份。

### D6. 保留节点与协调（`runtime`）
- `Node`：`id: Int64`（创建单调递增）、`key: String`、`kind: WidgetKind`、`path: String`（由父路径 + key/类型段派生，稳定 ID 形如 `n:<path>`）、`widget: Widget`（最新描述）、`children: Array<Node>`、`parent`、`scope: Scope`、`layout: LayoutBox{x,y,width,height}`、`paintRect`/裁剪、`interactive: InteractionState{hovered, pressed, focused}`、`flags: {buildDirty, layoutDirty, paintDirty, measureDirty}`、`textLayout: Option<ParagraphLayout>`、`textMeasureCount`、`hooks`、`semanticRole` 等；节点可能有 `uid` 与 `id`（同路径复用或替换时 uid 变化用于捕获对账）。
- 协调：`reconcile(parent, oldChildren, widgets)` 按 `key`（显式 key 或位置键）匹配：同 key 且同类型 → 复用更新 `widget` 并递归协调子项；类型或 key 变化 → 旧节点 `dispose()`（释放 scope、移除订阅），新建节点。`ForEach` 键集合变化仅处理增删移；`Keyed` 同 key 同类型复用。首帧或 `buildDirty` 节点先执行视图函数（节点持有 `build: () -> Widget` 或运行时通过 `view` 回调重建整树/子树）；**重建策略**：视图函数 `() -> Widget` 是单棵树，运行时在帧开始调用一次 `view()` 获得新 `Widget` 根，然后对保留树做结构对账（不重建未变节点）；若某子树依赖的信号变化仅要求最小更新，运行时收集“哪些节点依赖了变化信号”→ 只重建包含这些节点的子树？简化并保持正确：每帧调用一次 `view()`（纯函数，成本 O(树)）并对账；通过节点级 `buildDirty` 与 `Computed`/`Effect` 标记“需重建”仍然执行视图函数一次？性能预算 1000 节点增量 ≤4ms 依赖不重建整树，因此需细粒度：不调用整棵 `view()`，而是节点函数对应子树。设计：运行时把根视图函数按树位置拆成“节点重建函数”：初始 `view()` 产出的控件树中的每个动态节点不做独立闭包；仓颉普通函数无法自动切分。**折衷方案**：视图函数整体求值一次（只构造不可变 `Widget` 值，不做布局/绘制/文本测量，1000 个短生命对象成本低），协调器按 key 复用保留节点且只对内容/类型变化的节点置 layout/paint 脏；`UiStats` 的“重建次数”按发生变化的节点计（协调器实际替换/更新的节点数）而非整树。性能预算按“一帧总耗时”断言 ≤4ms（含视图函数求值），并断言未变节点 `layout`/`measure` 不重跑。这样符合声明式模型 `view = f(state)` 且实现简单可靠；文档说明 `view()` 每帧求值是纯值构造，热路径是协调与脏标记。
- 脏标记传播：节点更新时比较新旧 widget 属性：影响尺寸/文本内容的属性变化 → `layoutDirty` 且 `paintDirty`；仅影响绘制（背景色/交互状态）→ `paintDirty`；`Scope` 释放时从待处理队列移除；父 `layoutDirty` 时子节点在父布局时被重新测量（使用缓存）。事件导致的 `hover/press/focus` 只标 `paintDirty` 并更新交互状态（不改变 widget 值/不执行 view）。
- 帧：`UiApp.frame()`：① 处理事件队列（派发后交互态变化标 paint）；② flush 响应式 effects（可能写状态，写状态本身置 `needsFrame`）；③ 若 `needsFrame`：调用 `view()` 并对账；④ 若存在 layoutDirty：执行布局（根约束 = 视口 − 安全区）；⑤ 若 paintDirty：重建受影响的绘制指令并产出 `DrawScene`/`Bitmap`；⑥ 更新语义树与统计。无任何脏时不调用 view/布局/绘制（返回 `NoWork`）。
- 首帧：`UiApp` 构造后首次 `frame()` 做完整 build/layout/paint；`mount()` 可在构造时触发一次或懒执行（设计：首次 `frame()` 隐式完成；提供 `app.render(bitmap?)` 便捷执行一帧并返回场景/位图）。

### D7. 事件与焦点（`events`）
- 事件类型：`PointerEvent{kind: PointerKind(Move/Enter/Leave/Down/Up), position: Point2(vp), button, timestamp?}`、`KeyEvent{kind: Down/Up, key: KeyCode(字符/命名键：Tab/Enter/Escape/Space/ArrowUp/Down/Left/Right/Backspace/Char(rune)?), modifiers: Modifiers{shift, ctrl, alt, meta}}`、`FocusEvent{...}`（作为内部回调结果）。事件入队 `app.dispatch(event)` 并标记待处理；`frame()`/`processEvents()` 时派发。
- 命中：从根按绘制顺序反向遍历，用节点布局矩形（物理像素）与当前裁剪交集判断包含；选择最上层可命中节点（命中自身或子节点仅在子矩形内）；`Canvas` 子树视为叶子（其绘制区命中给自身）；返回 `HitResult{node, localPoint}`；禁用节点不参与可激活点击但可命中用于父级 hover/冒泡。
- 派发三阶段：构建路径 root→target 捕获（父到子）→ target → 冒泡（子到父）；处理器为 `EventResult.NotHandled/Handled`；任一阶段消费停止；`Button` 在 `Click`/回车激活时调用 `onClick` 并消费；父节点在冒泡阶段可处理未消费事件。`PointerEvent` 的 Move/Enter/Leave 驱动 `hovered` 标记，Down/Up 驱动 `pressed` 与 click 判定（抬起与按下的目标一致才触发 click）。
- 焦点：`FocusManager` 持有 `focusedNodeId` 与可聚焦节点顺序（按树遍历）；`handleKey` 在焦点节点或其祖先间处理 Tab/Shift+Tab/Enter/Space；焦点变化更新旧/新节点 `focused`、触发 `onFocus/onBlur` 回调（如果控件提供）并标 paint；重建节点被删除时若为焦点则移到下一个可聚焦节点或清空；节点复用保持焦点。
- 回调：`onClick`、`onFocus`、`onBlur` 为 `Option<() -> Unit>`/`Option<(Bool) -> Unit>` 等闭包；严禁在 build/paint 内调用。

### D8. 绘制（`runtime` paint）
- 每个节点根据 `ResolvedStyle` 输出绘制命令到 `f_gfx.raster.Canvas`（局部坐标平移由 `Canvas` 无变换？`f_gfx` `Canvas` 接受绝对坐标，`paintNode(canvas, node)` 用布局绝对像素坐标生成命令）：
  - 背景：`fillRoundedRect(rect, radius, Brush.solid(bg))`；边框：`strokePath(roundedRectPath...)` 或 `drawRoundedRect`/路径描边；阴影：`drawShadow(Shadow(...), rect: Some(rect))`；玻璃：`drawGlass(rect, radius, glassStyle)`；透明度/裁剪：`pushLayer` / `pushClipRect` / `popClip`。
  - 文本节点：使用 `TextMeasurer` 缓存的 `ParagraphLayout` + `f_font` `TextRunBuilder.build(layout, originX, originY, color)` 得到 `Array<TextRun>`，逐个 `canvas.drawText(run)`；布局原点取节点的内容框（含 padding）+ 文本基线偏移。若测量因字体缺失被回退，则不绘制文本并已记录诊断。
  - 绘制顺序：先背景/边框/阴影/玻璃，再子节点（按 `children` 顺序，`Stack` 后绘制在上），最后自身前景/文本；`Canvas` 控件回调在自身背景之后、子节点之前调用（`Canvas` 无子节点）。
  - 裁剪：节点 `clip` 修饰器/父裁剪以 `pushClipRect`/`popClip` 处理；本期无滚动偏移。
- 输出：`UiApp.paint() -> DrawScene`（含全部指令，确定性）；`UiApp.render(bitmap: Bitmap) -> RenderStats` 调用 `CpuRasterizer().render(scene, bitmap)`；`UiApp.renderToBitmap() -> Bitmap` 创建 `Bitmap(pxW, pxH)` 并渲染。`DrawScene` 每次有 paint 脏时重建；悬停只重建绘制场景但不重建节点/布局/文本。

### D9. 语义树与诊断（`runtime`）
- `SemanticsNode{id: String, role: SemanticsRole(Group/Text/Button/Canvas), label: String, value: String, enabled: Bool, focused: Bool, bounds: Rect(px)}`；`UiApp.semantics() -> Array<SemanticsNode>` 遍历当前树生成（跳过无角色 `Group` 仅在有子/语义时保留？保留所有节点角色映射：Text→Text，Button→Button，Canvas→Canvas，容器→Group）；`id` 由节点路径派生，重建稳定；文本 label 取当前文本内容；按钮 label 取文字，enabled/focused 取自节点状态；bounds 直接取布局绝对矩形（与命中/绘制同一几何）。
- `UiStats`：`frameIndex`、`rebuilds`（widget 值变更导致更新的节点数）、`layouts`（执行布局的节点数/次数）、`paints`（paint 次数）、`nodesCreated`、`nodesReused`、`nodesDisposed`、`activeSubscriptions`、`textMeasureCount`、`glassFallbacks`、`diagnostics: ArrayList<LayoutDiagnostic>`、`frameNs`、`buildNs`、`layoutNs`、`paintNs`；`diagnosticsEnabled` 关闭时统计字段不更新。
- `UiLimits`：`maxNodes = 10000`、`maxTreeDepth = 64`、`maxEffectReentry = 100`、`maxTextCacheEntries = 4096`；超限抛 `UiException(Kind.LimitExceeded)` 或重入终止并记诊断。`UiErrorKind{InvalidArgument, InvalidTree, LimitExceeded, NotFound}`。

### D10. 应用门面 `UiApp`
- `UiApp(view: () -> Widget, options!: UiOptions = UiOptions())`；`UiOptions`：`theme: Theme = Theme.light()`、`dpr: Float64 = 1.0`、`fontScale: Float64 = 1.0`、`viewportWidthVp: Int64 = 1024`、`viewportHeightVp: Int64 = 768`、`safeArea: Insets = Insets.zero()`、`reduceTransparency: Bool = false`、`diagnosticsEnabled: Bool = true`、`textEngine: Option<TextEngine> = None`（无则内部创建空引擎；测试/应用注册字体）、`limits: UiLimits = UiLimits()`。
- 方法：`frame(): FrameResult`（`NoWork/Updated`）、`dispatch(event: InputEvent)`、`requestFrame()`、`setViewport(widthVp, heightVp)`（标 layoutDirty）、`setTheme(theme)`、`breakpoint(): Breakpoint`、`paintScene(): DrawScene`、`render(bitmap: Bitmap): RenderStats`、`renderToBitmap(): Bitmap`、`hitTest(xPx, yPx): Option<String>`（节点路径/id）、`focusId(): Option<String>`、`requestFocus(id: String)`、`semantics(): Array<SemanticsNode>`、`stats(): UiStats`、`textEngine(): TextEngine`（供注册字体）、`dispose()`。
- 状态写入触发：运行时不自建全局观察者；视图函数中的 `Signal` 在 `frame()` 调 `view()` 时被读取，但普通 `Signal` 不会主动告诉运行时“需要新帧”——用户需在事件/回调后调用 `app.requestFrame()` 或由控件事件（onClick 等）后运行时自动 `needsFrame = true`。为支持“改状态自动刷新”，`UiApp` 可在 `options` 中提供 `stateSignals` 或运行时在构建期间 track 所有读取的源并订阅一个内部 `Effect` 把它们置 `needsFrame`：**设计采用**：帧开始时用内部追踪器收集 `view()`/布局/绘制期间读到的所有 `Signal`（写入该帧结束时注册的 `Effect` 监听），任何被读源变化置 `needsFrame = true` 并标记相应范围脏（至少触发下一帧对账）；同时 `frame()` 开头检查 `needsFrame` 并清标志。细粒度节点级：记录“源 → 依赖节点集合”在视图构建期间按节点作用域收集（每节点一个追踪上下文），源变化只标记对应节点 `buildDirty`/`paintDirty`；但实现上视图函数整体重新求值，标记节点用于统计与布局/paint 范围判定（且可跳过整帧构建当无变化）。简化落地：全局 `needsFrame` + 比较新旧 Widget 树属性决定 layout/paint 脏范围；`UiStats.rebuilds` 计变化的节点。悬停/焦点事件不经 view、只标 paint。
- 生命周期：`dispose()` 释放整棵节点树 Scope 与文本引擎缓存？不释放外部注入的 engine；清理内部缓存与诊断。

### D11. 测试策略（TDD，headless）
- 合成字体：`f_ui` 测试维护精简合成 TrueType 构造器（复刻 `f_font` 测试用构造器的最小版本，或放测试辅助文件 `*_test.cj`），映射若干拉丁/ CJK 字形；不提交外部字体二进制。
- 测试层次：`ReactiveTest`（信号/比较策略/Computed 懒求值与 glitch-free/动态依赖/batch/untracked/Effect 合并与重入/Scope 释放/modify）、`BindingTest`（方向、转换、校验、投影、写回时机、合并）、`LayoutTest`（约束、单位换算、Flex/Stack/Grid/AspectRatio、断点、安全区、文本测量与缓存、溢出、200% fontScale）、`ThemeStyleTest`（token、主题作用域、角色、状态优先级、Modifier 顺序/阶段、玻璃映射与回退、对比度）、`WidgetsRuntimeTest`（视图与键复用、ForEach 重排、焦点保持、删除释放订阅、脏帧、事件三阶段、命中/裁剪、禁用、Tab/Enter、Canvas、语义树、诊断、上限、确定性）、`UiBench_test`（预算）。
- 快照断言以几何/语义/指令列表为主，像素快照用合成字体与确定性输出（必要时容差）。

### D12. 性能预算与基准
- 预算（`-O2` 单线程 headless，固定合成树与字体，`runUiBench` 记中位数/P95，≥5 次采样、1 次预热）：
  - `ui-incremental-1000`：约 1000 节点树，修改一个文本信号 → `frame()`（含 view 值构造、对账、受影响布局与绘制场景生成）中位数 ≤ 4 ms；并断言未变节点文本测量次数不增加。
  - `ui-hover-paint-1000`：约 1000 节点树，按钮悬停状态变化 → 绘制帧（不经 view/布局）中位数 ≤ 2 ms；断言 `rebuilds==0`、`layouts==0`、`textMeasureCount` 不增。
  - `ui-cold-mount-1000`：首次构建 1000 节点树（view+对账+布局+文本测量+绘制场景）中位数 ≤ 20 ms；每个文本节点单帧测量 ≤ 1 次。
- 实现策略（满足预算）：Widget 值对象轻量（字符串/数组引用）；节点属性比较按字段快速比较，未变字段不标脏；布局缓存键复用于未变子树；文本测量缓存；paint 场景按节点缓存子绘制指令（可选：节点保留自己的 `Array<DrawCommand>` 片段，父级仅拼装？`f_gfx` Canvas 无片段拼接 API，可通过将不变子树缓存为 `Canvas`/命令列表？`f_gfx` `DrawScene` 可含子指令组 via `effectGroup`? 若每帧重建全部绘制指令，1000 节点场景生成应 <2ms 可通过简单循环实现；悬停仅需重绘受影响按钮及上层合成——但 `f_gfx` 无局部重放？有 `renderDirty` 但场景级需要布局不变时仅更新该按钮绘制命令：可用 `DrawScene.replaceCommand(id, cmd)`（f_gfx 提供按 id 替换且 CoW 保留旧场景）。设计：为每个节点提供稳定 `commandId`（`n:<path>`），绘制场景由节点命令构成；悬停等仅 paint 变化时用 `replaceCommand` 替换受影响节点的背景/边框指令，不重建整场景。若节点无自身绘制指令（如纯容器）则替换其子指令？`DrawScene.replaceCommand` 只替换顶层命令；可让每个节点对应一个组合指令？`f_gfx` 无 group 原语除 `effectGroup`。可改为整场景重建但 1000 节点生成应仍 <2ms；设计基准以实测为准，若超预算先用稳定 `commandId` 缓存 + 局部重建优化（`UiApp` 保留上次 `DrawScene`，仅替换受影响节点的指令，子节点指令 id 含父路径）。设计采用：paint 为每个节点生成稳定 id 的命令，维护 `commandIds` 映射并在仅 paint 变化时通过 `DrawScene.replaceCommand` 更新受影响节点命令集合（若数量变化则退回重建）；保证 2ms 内。
- 其它：`textMeasureCount` 只在文本布局真正重算时增加（缓存命中不计）；`UiStats` 在 diagnosticsEnabled=false 时不计时/不计数。

### D13. 文档与技能
- `f_ui/README.md` / `README_en.md` 成对（职责、子包、依赖、声明式示例、布局/主题/事件/语义/诊断、性能实测、非目标与后续接入）。
- 根 `README.md` / `README_en.md` 场景表与模块小节登记 `f_ui`；`.modules` 追加 `f_ui`。
- 技能 `designing-and-building-gui` 升至 1.3.0：`references/fountain-gui.md` 里程碑表把 `f_ui` 标为已实现，增加「声明式界面与布局（f_ui）」章节（视图函数、控件集、主题/Modifier/状态、断点与安全区、事件与焦点、语义树、诊断、验收矩阵 320/768/1024/1440 × DPR × 字号）；`SKILL.md` 资源与适用说明同步；`VERSION.txt` 与 `CHANGELOG.md` 记录 RED/GREEN；跑 `quick_validate.py` 与 `release_engine.py`。

### D14. 被否决的替代方案
- 立即模式 UI（每帧全量重建并直接绘制）：否决——焦点/IME/动画/无障碍需要稳定身份与保留状态，且违背设计硬约束。
- 每帧全量重排重绘：否决——不满足交互态零布局/增量预算；采用三级脏标记与缓存。
- 视图函数切分为节点闭包实现细粒度重建：否决——普通仓颉函数无法自动切分，改为「每帧纯值 `view()` + 按 key 对账 + 属性比较确定脏范围」，以基准约束总成本；`rebuilds` 统计实际变更节点。
- 内置平台事件循环/线程：否决——归 `f_view`；`f_ui` 单线程 headless 可测。
- 直接实现 CSS 样式表与 RTL：否决——本期只做 Modifier + 主题角色 + 状态优先级，覆盖设计 §6.3 的优先级链；选择器级联列入后续。

## Risks / Trade-offs

- [每帧调用 `view()` 在大树上成本] → 基准 `ui-incremental-1000` ≤4ms；如超预算先优化 Widget 轻量化/对账比较，必要时评估节点级视图切片（需宏/接口变更，回评审）。
- [悬停 2ms 绘制预算] → 采用稳定 `commandId` + `DrawScene.replaceCommand` 局部更新；超预算先实测并记录，再优化或调整预算（需证据）。
- [文本测量与字体缺失] → 合成字体测试 + 回退诊断；真实字体由 `f_env`/应用注入 `TextEngine`。
- [Theme 默认色对比度不达标] → 默认亮/暗主题做对比度测试；文档给 token 指引，技能验收复用 `contrast_check.py`。
- [焦点/键身份边界] → 列表重排、分支切换、删除焦点节点专项测试；世界用路径 key。
- [诊断/统计关闭后行为一致性] → 测试开启/关闭诊断输出一致。
- [wasm 兼容] → 不依赖 `std.fs` / 线程 / `std.reflect`；`MonoTime` 风险同 `f_font`（记录并保留可选关闭诊断）。

## 实现偏差与落地记录

- **语言约束与 API 形态**：`Signal<T>` 与 `Binding<T>` 要求 `T <: Equatable<T>`（默认判等使用 `==`，保留 `compare!` 自定义比较器与 `EqualityPolicy.Never`）；`projectBinding` 额外要求 `Root <: Equatable<Root>`，根模型测试类实现 `Equatable`。`Readable<T>` 以 `get()` 暴露只读能力（仓颉中 `mut prop` 不能实现只读 `prop` 接口）。泛型静态工厂受限于类型推断，提供顶层 `bindingOf(signal, mode!, writeBack!, compare!)`（`Binding.of` 保留但文档与测试使用 `bindingOf`）。
- **对象标识与缓存键**：`Theme`、`TextStyleToken`、`UiEnv` 各带单调 `id`，用于主题切换判定与 `TextMeasurer` 缓存键（`text|style.id|env.id|wrap|maxWidth`）；同一对象重复测量命中缓存。`TextMeasurer` 仍按内容不可变对象语义工作。
- **子包与依赖**：新增无 `core` 包；`UiException`/`UiErrorKind`/`UiLimits` 与 `Constraints`/`UiEnv`/`TextMeasurer` 在 `layout`，`DiagnosticKind`/`LayoutDiagnostic` 在 `theme`（避免 `layout ↔ theme` 循环依赖）；`DiagnosticKind` 经根门面重导出。Flex/Stack/Grid 的实际布局算法在 `runtime/UiApp.cj`（`layout` 子包提供约束、环境、文本测量与几何类型），避免 `layout → widgets` 循环。
- **控件扩展**：为事件冒泡/捕获测试与控制流补充 `Listener(child, onPointer!, onKey!)` 与内部 `Fragment`（`ForEach` 返回 Fragment，协调器展平其子项并保留 key）；`Spacer` 默认 `flex: 1`；`Flex(weight, child)` 作为子项 flex 包装函数（Widget 值不变）。`Grid(children, columns, ...)` 的 `columns` 为位置参数；`Row`/`Column` 的 `gap`/`padding` 以 `Vp` 值传入（测试用 `Vp(8.0)` 构造；`f_gfx` 的 `.vp` 扩展在跨包测试中未直接可用，文档与用例统一 `Vp(...)`）。
- **Text/Button 绘制与缓存**：布局阶段节点保存 `TextMeasureResult`（含 `ParagraphLayout`）；paint 时为 Text/Button 以 `(绝对文本原点, 前景色)` 缓存 `Array<TextRun>`，悬停/焦点仅颜色变化时只重建受影响按钮的 runs，文本测量与布局不重跑。默认 Button 文本左对齐内边距（不做居中排版）。
- **布局与脏帧实现**：每帧在 `needsFrame` 时求值 `view()`（依赖通过 `collectDependencies` 收集并由 `FrameWatcher` 订阅），协调器按 key/同位置同类型复用节点，比较控件几何字段 + Modifier 的 layout/paint 操作决定 layout/paint 脏；节点缓存 `measure`（纯测量）与 `layout`（约束+相对几何）结果，未变子树在父级重排/折叠时直接命中；`paint` 对全树重建单个 `DrawScene`（悬停实测 0.6 ms，无需局部 `replaceCommand`）。
- **事件细节**：`Listener.onPointer`/`onKey` 在捕获与冒泡阶段均可触发（同一处理器可能在 Down 的捕获+冒泡各触发一次；Up 被按钮点击消费后不再冒泡）；`Button` 点击要求按下与抬起落在同一按钮且启用，点击在目标/冒泡到达该按钮时触发并消费；`dispatchPointer/Key` 入队、下一帧 `frame()` 开始处理。`onBlur` 在焦点节点被销毁时也会调用；焦点删除后用删除前索引选择新的可聚焦节点（无则清空）。
- **语义与统计**：语义树对每个节点输出（文本/按钮/Canvas 之外的容器为 `group`）；`UiStats.rebuilds` 统计被复用的控件属性发生变化（几何或绘制）的节点数，新建/销毁分别计入 `nodesCreated`/`nodesDisposed`；`layouts` 统计实际执行布局的节点数；`textMeasureCount` 为文本测量缓存未命中数（初始帧 1100 节点仅 3 次：A/B 文本与按钮标签样式）；`paints` 按需绘制帧计数；`frameIndex` 仅在诊断开启时递增；`diagnosticsEnabled=false` 时全部统计保持 0 且输出逐字节一致。`UiStats.rebuilds/layouts/paints` 及诊断开关行为与规格一致。
- **诊断**：实测诊断类型包括 `MissingFont`（占位高度）、`TextTruncated`、`Overflow`（Flex 子项总尺寸超过可用主轴）、`GlassFallback`、`MissingToken`；诊断每帧在重新收集依赖时清空（非重建帧保留当帧结果），测试按当前帧断言。
- **测试与基准**：34 个用例全部通过（响应式 6、绑定 4、布局 7、主题样式 6、运行时/事件 7、基准 4 + 测试辅助/对比度工具）。性能实测（WSL Ubuntu-24.04，cjc 1.3.0-alpha，`-O2` 单线程 headless，约 1100 节点合成树，中位数/P95）：`ui-incremental-1000` 1.71/2.56 ms（≤4；首版 18.3 ms，经 measure/layout 缓存与字段直比优化）、`ui-hover-paint-1000` 0.42/0.55 ms（≤2）、`ui-cold-mount-1000` 11.52/12.16 ms（≤20；首版 22.6 ms，经缓存键与约束一致化优化）。测试中对增量帧的断言为 rebuilds≤每帧 1、layouts≤每帧 3、文本测量零新增（A/B 已缓存）。
- **技能**：`skills/designing-and-building-gui` 升至 1.3.0（`references/fountain-gui.md` 新增「声明式界面与布局（f_ui）」章节、里程碑表与后续接入更新），`quick_validate.py` 通过、`release_engine.py` 8/8 通过。

## Migration Plan

无既有 API/数据迁移。新增 `f_ui/` 目录、`.modules` 登记、根 README 与技能更新；`f_gfx` / `f_font` 公开 API 不改。回滚：删除 `f_ui/` 与 `.modules` 中 `f_ui` 行、撤回 README/技能改动。

## Open Questions

- `@Widget` 尾随 lambda 宏语法与 `Modifier` 更多内置项留待后续变更（不阻塞本期）。
- 滚动视口/虚拟化列表与浮层归阶段 3/4 的哪个变更待定；接口上 `Node` 已保留裁剪与偏移扩展点。
- 字体加载与平台字体发现由 `f_view` 注入 `TextEngine`；本期测试用合成字体。
