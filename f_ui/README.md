# f_ui

图形界面库的**声明式 UI 内核**：细粒度响应式、绑定、布局、主题与样式、不可变控件描述与保留式协调、事件/焦点/命中、语义树与诊断。`UiApp` 把保留树绘制为 `f_gfx` 的 `DrawScene`，可直接 headless 渲染为位图，不依赖窗口或平台代码。

只依赖 `f_gfx`（绘制/几何）与 `f_font`（文本测量与字形），纯仓颉实现；不依赖 `f_base` / `f_svg`、不读文件系统、不假设多线程。

> 设计总纲见 [`docs/图形界面库设计.md`](../docs/图形界面库设计.md) §3、§6、§7；本模块规格见 [`doc/spec/add-f-ui/`](doc/spec/add-f-ui/)。

## 范围与边界

- **本期实现**：`Signal` / `Readable` / `Computed` / `Effect` / `Scope`、`batch` / `untracked` / `modify`、绑定与投影、`Constraints` / `UiEnv`（dpr / fontScale / 安全区 / 断点）、`Row` / `Column`（Flex）、`Stack`、`Grid`、`Spacer`、`AspectRatio`、主题 token 与 `ThemeScope`、`Modifier` 链与状态叠加、`glass` 玻璃材质、控件 `Text` / `Button` / `Canvas` / `ThemeScope` / `Listener`、`Keyed` / `ForEach`、保留式协调与键复用、build/layout/paint 脏帧、事件捕获→目标→冒泡、命中、焦点环与 Tab/Enter、语义树导出、`UiStats` / `UiLimits` / 诊断、headless `renderToBitmap`。
- **首期之外的后续已补齐**：平台窗口/事件循环/IME/文本编辑与选区/剪贴板（`f_view`/`f_view_wasm`）、浮层与多浮层 zIndex、动画/过渡/Animated 多类型与弹簧、滚动视口与虚拟化列表、CSS 样式表解析与 RTL、`@Widget` 宏、GPU 批次编码/EGL+GLES3 硬件后端/WebGPU 编码、平台无障碍原生桥（CSS 仍为常用子集，Bidi/GSUB/竖排仍非完整规范，详见下方限制）。

## 依赖与安装

```toml
[dependencies]
  "fountain::f_gfx" = { path = "../fountain/f_gfx" }
  "fountain::f_font" = { path = "../fountain/f_font" }
```

模块版本 `1.3.2036`、`cjc-version = "1.3.0"`、`output-type = "dynamic"`、编译选项 `--dy-std -O2`；仓库根 `.modules` 已登记 `f_ui`。

## 子包与 API 摘要

| 子包 | 职责 | 主要入口 |
| --- | --- | --- |
| `fountain::f_ui.reactive` | 细粒度响应式 | `Readable<T>`（`get()`）、`Signal<T>`（`value` 读写、`version`、`modify`、`observerCount`）、`Computed<T>`、`Effect`、`Scope`（`effect` / `computed` / `child` / `dispose`）、`batch`、`untracked`、`flushEffects`、`neverEqualSignal`、`EqualityPolicy`、`ReactiveException` |
| `fountain::f_ui.binding` | 绑定与投影 | `Binding<T>`（`get` / `set` / `lastError` / `pendingValue` / `commit` / `cancel` / `withValidator` / `map`）、`bindingOf(signal, mode!, writeBack!)`、`projectBinding(...)`、`BindingMode`、`BindingWriteBack`、`BindingResult` |
| `fountain::f_ui.layout` | 约束、环境、文本测量与异常上限 | `Constraints`、`UiEnv`、`Insets`、`Alignment`、`Breakpoint`、`LayoutBox`、`TextMeasurer`、`TextMeasureResult`、`UiException` / `UiErrorKind`、`UiLimits` |
| `fountain::f_ui.theme` | 主题 token 与角色、诊断类型 | `Theme`（`light` / `dark` / `withFontFamily` / `withGlass` / `withExtra` / `customToken`）、`ThemeController`、`TextStyleToken`、`ThemeColors`、`TypographyTokens`、`SpacingTokens`、`RadiusTokens`、`ShadowSpec` / `ShadowTokens`、`GlassTokens`、`RoleStyle` / `RoleStyles`、`StateStyle`、`DiagnosticKind`、`LayoutDiagnostic` |
| `fountain::f_ui.style` | 修饰器与样式解析 | `Modifier`（`padding` / `background` / `border` / `borderRadius` / `width` / `height` / `size` / `align` / `opacity` / `glass` / `id` / `then`）、`ModifierPhase`、`InteractionFlags`、`ResolvedStyle`、`resolveStyle`、`modifierLayout` |
| `fountain::f_ui.widgets` | 不可变控件与构造器 | `Widget` / `WidgetKind`、`Text`、`Button`、`Row`、`Column`、`Stack`、`Grid`、`Spacer`、`AspectRatio`、`ThemeScope`、`Canvas`、`Listener`、`Keyed`、`ForEach`、`Flex`、`Justify`、`CrossAlign`、`DrawContext` |
| `fountain::f_ui.events` | 输入事件 | `PointerEvent` / `PointerKind`、`KeyEvent` / `KeyKind` |
| `fountain::f_ui.runtime` | 协调、布局、绘制、事件与查询 | `UiApp`、`UiOptions`、`FrameResult`、`SemanticsNode`、`UiStats` |

根包 `fountain::f_ui` 重新导出全部子包。单位 `Vp` / `Px` 来自 `f_gfx.geom`，尺寸参数用 `Vp(8.0)` 构造（`.vp` 扩展需按 `f_gfx` 导入规则使用）。

## 快速开始

```cangjie
import fountain::f_gfx.geom.*
import fountain::f_font.engine.TextEngine
import fountain::f_ui.*

let engine = TextEngine()
engine.register(fontBytes, "Sans")
let count = Signal<Int64>(0)

let app = UiApp({ =>
    Column([
        Text("计数：" + count.value.toString()),
        Button("+1", onClick: { => count.value = count.value + 1 },
            modifier: Modifier.empty().size(Vp(120.0), Vp(40.0))),
        Row([
            Text("A"),
            Spacer(),
            Text("B")
        ], gap: Vp(8.0))
    ], gap: Vp(8.0), padding: Vp(16.0))
}, options: UiOptions(
    theme: Theme.light().withFontFamily("Sans"),
    viewportWidthVp: 400.0,
    viewportHeightVp: 300.0,
    textEngine: Some(engine)
))

let bitmap = app.renderToBitmap()          // 首个 frame + 绘制
app.dispatchPointer(PointerEvent(PointerKind.Move, 70.0, 70.0))
app.frame()                               // 悬停：仅 paint，不重建/不重排
let stats = app.stats()
let sems = app.semantics()
```

## 响应式内核（`reactive`）

- `Signal<T>`（`T <: Equatable<T>`）：`value` 读写；默认按 `==` 判等（等值不递增版本、不通知），可用 `compare!` 自定义比较器或 `EqualityPolicy.Never`；`modify(fn)` 原地修改后绕过判等强制通知（回调抛异常不通知）；`Readable<T>` 只暴露 `get()`。
- `Computed<T>`：懒求值 + 缓存；依赖变化只标脏并向下游传播，读取时清空旧依赖再重算，避免 glitch；动态依赖/条件分支切换后旧依赖自动解除。
- `Effect`：脏了才执行，由 `flushEffects()` 在帧开始统一刷新；同批多次写入只执行一次；执行中写自身依赖会再执行一次（`maxReentry` 默认 100，超限抛 `ReactiveException`）。
- `batch(fn)`：最外层结束时统一通知并去重观察者；异常后仍结束批次。`untracked(fn)`：读取不建立依赖。
- `Scope`：`effect` / `computed` / `child` 统一管理，`dispose()` 逆序释放订阅与副作用，重复释放安全。

## 绑定（`binding`）

- `bindingOf(signal, mode!: OneWay|TwoWay|OneShot, writeBack!: Immediate|OnCommit, compare!)`：默认 `OneWay`；`TwoWay` 才可写回；写回前判等，等值不写；`set` 返回 `BindingResult{ok, status, error}`。
- 校验：`withValidator(predicate, message)`；校验失败或校验器抛异常不覆盖源模型并保留 `lastError()`，后续成功后清除。
- 投影：`projectBinding(rootSignal, getField, setField, mode!)`，同批多个投影写回合并通知；根模型需实现 `Equatable`。
- 写回时机：`OnCommit` 下 `set` 仅暂存候选（`pendingValue()`），`commit()` 时校验写回、`cancel()` 丢弃。
- `map<U>(toView, fromView)` 做类型转换；转换失败返回 invalid 且不覆盖源。

## 布局（`layout` 与运行时布局）

- `Constraints(minWidth, maxWidth, minHeight, maxHeight)`：`loose` / `tight` / `unbounded`；非法（负值或 min>max）抛 `UiException(InvalidArgument)`。
- `UiEnv`：`dpr`、`fontScale`、视口、安全区 `Insets`、`reduceTransparency`、`reduceMotion`；`vpToPx(v) = v*dpr`、`fpToPx(fp) = fp*fontScale*dpr`；`breakpointVp()`：`compact < 600vp`、`medium < 840vp`、其余 `expanded`。
- 容器：`Row` / `Column`（`gap`、`padding`、`justify`、`align`、`Flex(weight, child)`、`Spacer()` 默认 flex 1）；`Stack`（九宫格 `Alignment`）；`Grid(columns, gap)` 等宽列与行高取行内最高子项；`AspectRatio(ratio, child)`。
- 文本测量：`TextMeasurer(engine, maxEntries!)` 经 `f_font` `TextEngine.layout` 测量并缓存（同一内容/样式/约束不重复测量）；未登记字体族回退为零宽、按 `字号 × 行高` 的占位高度并记录 `MissingFont` 诊断；`Text(wrap: false)` 超宽按可用宽截断并记录 `TextTruncated`。
- 两级缓存：节点布局缓存按约束复用，未变子树不重新布局；文本测量另有独立缓存。
- 溢出：子项超出可用主轴时记录 `Overflow` 诊断（节点路径、轴、期望/可用尺寸）。节点数超过 `UiLimits.maxNodes` 或树深超过 `maxTreeDepth` 抛 `UiException(LimitExceeded)`。

## 主题与样式（`theme` / `style`）

- `Theme.light()` / `Theme.dark()` 提供完整默认 token（语义色、字阶、间距、圆角、阴影、`glassSurface` 与 `text` / `label` / `button` / `surface` 角色样式），默认文本与按钮色对通过 AA 对比度（≥ 4.5:1）；`withFontFamily` / `withGlass` / `withExtra` 返回新主题。
- `ThemeScope(theme, child)` 局部覆盖主题；`ThemeController` 持有 `Signal<Theme>` 可切换亮暗并触发重建；缺失扩展 token 用 `customToken(key, diagnostics!, nodePath!)` 回退默认值并记录 `MissingToken`。
- `Modifier`：不可变链，后写覆盖前写，`then` 顺序拼接；按阶段打标（Layout / Paint / Event），纯绘制修饰不触发布局；`modifierLayout(modifier)` 提取 `padding` / `width` / `height` / `align`。
- 样式优先级：主题 token → 角色样式 → 局部 `Modifier` → 交互状态叠加（顺序 hover → press → focus → disabled，后者优先）。`resolveStyle(role, modifier, flags, theme, env)` 输出 `ResolvedStyle`。
- 玻璃：`Modifier.glass()` 从主题取 `GlassTokens`，绘制为 `f_gfx` 玻璃指令；`UiOptions.reduceTransparency = true`、`opaqueFallback` 或 `quality = Off` 时改为不透明回退、统计 `glassFallbacks` 并记录 `GlassFallback` 诊断；文本始终在玻璃之后绘制，不参与模糊。

## 控件与运行时（`widgets` / `events` / `runtime`）

### 控件与协调

- 视图是返回不可变 `Widget` 的普通函数 `() -> Widget`；条件与列表用语言 `if` / `match`、`ForEach(items, key, builder)`（内部按 key 包装 `Keyed`）。`Listener` 用于挂载父级指针/键盘处理器；`Canvas(onDraw: (DrawContext) -> Unit, modifier!)` 提供只读自定义绘制（`DrawContext{canvas, x, y, width, height, theme, env}`）。
- 路径：根 `root`，子节点为 `root/<key>`（有 key）或 `root/<Kind>[index]`（无 key），重建后稳定，供 `nodeBounds(path)`、`requestFocus(path)`、`hitTest`、语义 id 与诊断使用。
- 协调：同 key（或同位置同类型且无 key）且同类型复用节点身份与焦点；key/类型变化重建并释放旧节点；对比控件字段与 Modifier 阶段判断 layout / paint 变化，仅变更节点计入 `UiStats.rebuilds`。
- 帧 `UiApp.frame()`：处理事件 → `flushEffects()` → 若需更新则执行 `view()`（依赖收集后订阅）并对账 → 仅对 layout 脏树重排 → 仅需绘制时重建 `DrawScene`。无工作帧返回 `FrameResult.NoWork`，不重建/不布局/不绘制。
- 订阅：视图读取的信号由 `UiApp` 追踪并在下一帧重新收集；分支切换、节点删除或 `dispose()` 时自动退订（`Signal.observerCount()` 可验证）。

### 事件、命中与焦点

- 事件：`app.dispatchPointer(PointerEvent(kind, xVp, yVp))`、`app.dispatchKey(KeyEvent(kind, key, shift!, ctrl!, alt!, meta!))`；在下一帧开始时处理。`PointerKind.Move/Enter/Leave/Down/Up`；键名如 `"Tab"`、`"Enter"`、`" "` 等。
- 命中：按布局几何与绘制顺序反向取最深节点；`app.hitTest(px, py)`；盒子外无命中。
- 派发：捕获（根→父）→ 目标 → 冒泡（父→根）；`onPointer` / `onKey` 返回 `true` 消费并停止；`Button` 在抬起落在同一按钮时触发 `onClick` 并消费事件（父级冒泡不再收到）；禁用 `Button` 不触发点击但事件可继续冒泡。指针 `Move` 更新 hover 链，`Down`/`Up` 维护 press，状态变化只标 paint。
- 焦点：`Tab` 在可聚焦 `Button` 间循环并跳过禁用，`Shift+Tab` 反向；`Enter` / 空格激活焦点按钮；`onFocus` / `onBlur` 回调；重建保持同一节点焦点；焦点节点被删除时移动到剩余可聚焦节点（无则清空）；键盘事件沿焦点节点到根冒泡。
- 语义树：`app.semantics()` 导出 `SemanticsNode{id, role, label, value, enabled, focused, bounds}`；角色为 `text` / `button` / `canvas` / `group`，`bounds` 与命中、绘制共用同一布局几何。

### 查询与渲染

`UiApp` 公开方法：`frame()`、`requestFrame()`、`dispatchPointer` / `dispatchKey`、`setViewport(widthVp, heightVp)`、`setTheme(theme)`、`environment(): UiEnv`、`setEnvironment(dpr!, fontScale!, safeArea!, reduceTransparency!, reduceMotion!)`（运行期更新环境，保持节点身份/焦点/语义 id，等值无额外工作；非法值抛 `InvalidArgument`）、`breakpoint()`、`paintScene(): DrawScene`、`renderToBitmap(): Bitmap`、`render(bitmap): RenderStats`、`hitTest(px, py): Option<String>`、`nodeBounds(path): Option<Rect>`、`focusId(): Option<String>`、`requestFocus(path): Bool`、`semantics()`、`stats(): UiStats`、`textEngine()`、`dispose()`。

`UiOptions`：`theme`、`dpr`、`fontScale`、`viewportWidthVp` / `viewportHeightVp`、`safeArea`、`reduceTransparency`、`reduceMotion`、`diagnosticsEnabled`、`textEngine`、`limits`。

`UiStats`：`frameIndex`、`rebuilds`、`layouts`、`paints`、`nodesCreated`、`nodesReused`、`nodesDisposed`、`activeSubscriptions`、`textMeasureCount`、`glassFallbacks`、`diagnostics: ArrayList<LayoutDiagnostic>`、`frameNs` / `buildNs` / `layoutNs` / `paintNs`。`diagnosticsEnabled = false` 时统计不更新、输出不变。

`UiLimits`：`maxNodes = 10000`、`maxTreeDepth = 64`、`maxEffectReentry = 100`、`maxTextCacheEntries = 4096`。

## 性能预算与实测

环境：WSL Ubuntu-24.04，`cjc 1.3.0-alpha`，`-O2` 单线程 headless，固定合成字体与约 1100 节点界面树（100 行 × 10 子项 + 根），`runUiBench` 预热 1 次、采样 5 次取中位数；`cjpm.toml` 固定 `-O2`。

| 基准 | 场景 | 预算 | 实测中位数 | 实测 P95 |
| --- | --- | --- | --- | --- |
| `ui-incremental-1000` | 修改一个文本信号 → 一帧（视图求值+对账+受影响布局+绘制场景） | ≤ 4 ms | 1.71 ms | 2.56 ms |
| `ui-hover-paint-1000` | 指针悬停切换 → 交互态绘制帧（不重建/不布局/不重测文本） | ≤ 2 ms | 0.42 ms | 0.55 ms |
| `ui-cold-mount-1000` | 约 1100 节点首次构建+对账+布局+文本测量+绘制场景 | ≤ 20 ms | 11.52 ms | 12.16 ms |

运行方式：

```bash
source /path/to/cangjie.sh
cd f_ui
cjpm test --filter "UiBenchTest" --show-all-output
```

## 测试

```bash
source /path/to/cangjie.sh
cd f_ui
cjpm test
```

共 118 个用例（`fountain::f_ui`）：响应式 6、绑定 4、布局 7、主题样式/颜色字体/渐变/背景图/文本对齐/状态样式/动效 token 15、输入与导航/浮层/拖拽控件 15、盒模型与文本省略 4、动画运行时 4、服务与编辑 4、运行时/事件/焦点/语义/诊断 8、性能基准/总览 5、收尾细化 12、完整性扩展（输入滚动/浮层栈/直观拖拽/百分比椭圆圆角/Animated 多类型与弹簧/CSS/RTL/宏）12、高级 CSS（@media/@supports/@layer/calc/选择器列表/HSL/继承）3、CSS 边界（@keyframes/动画采样/:has/@font-face/新单位/伪元素/扩展选择器）6、进度条与单选框（ProgressBar/Radio/RadioGroup）3；全部通过。测试内使用精简合成 TrueType 构造器（`src/FontFixtures_test.cj`），不提交外部字体二进制。

## 与后续模块的衔接

- `f_view_core` / `f_view` / `f_view_wasm`：将平台事件转换为 `PointerEvent` / `KeyEvent` 交给 `UiApp.dispatchPointer/dispatchKey`，按需调用 `frame()` 并把 `paintScene()` 或 `renderToBitmap()` 上屏；字体字节在平台端读取后注入 `TextEngine`。
- 阶段 4：文本编辑/IME/选区、浮层 `Overlay`/`Modal`、动画与过渡、滚动/虚拟化列表、`@Widget` 宏语法糖将基于本模块的控件与帧模型扩展。
- 阶段 5：无障碍树桥接基于 `semantics()`；完整 CSS 样式表/RTL、命令式 UI 事务与 GPU `Painter` 另行立项。


## 控件与运行能力（add-f-ui-widgets）

### 控件清单

- 输入：`TextField`（单行、`password`/`readOnly`/`placeholder`/`maxLength`/`onSubmit`/`charset`）、`TextArea`（多行/`rows`/Enter 换行）、`Checkbox`、`Switch`、`Slider`（点击/拖动/方向键/Home/End/step）。
- 展示：`Image`（`ImageFit.Contain/Cover/Fill/NoFit`、alt 语义）。
- 滚动与集合：`ScrollView` + `ScrollController`（偏移、裁剪、PageUp/PageDown/Home/End）、`List`（`ListItem`）、`TableView`（表头/行列/选择）。
- 导航：`Tabs`/`TabItem`、`Tree`/`TreeNode`（展开/折叠/选择/方向键；有子节点前显示 `+`（折叠）/`-`（展开），叶子节点留空对齐）、`Accordion`/`AccordionSection`、`BladeView`/`BladeItem`（Windows Community Toolkit 语义：水平刀片排列、逐层打开、`AutoCollapseCountThreshold` 超阈值自动折叠最早打开的面板）。
- 浮层：`Dialog`、`Menu`/`MenuItem`、`Tooltip`（受控 `show` 或 `hover=true` 自动探测，按 `delayMs` 延迟显示，已接入独立 overlay 通道、模态拦截与焦点陷阱）。
- 拖拽：`Draggable`/`DropTarget`（阈值默认 4vp、`accepts` 过滤、`onDrop(DragEvent)`/`onDragEnd(placed)`、Esc 取消、浮层 preview 与模态限制）。

### 样式与主题扩展

- 任意颜色：`Modifier.foreground/background/border/borderSide/backgroundGradient/backgroundImage/borderRadius`；`ColorCodec.parse` 支持 `#RGB`/`#RRGGBB`/`#RRGGBBAA` 与命名色，非法抛 `UiException`。
- 任意字体：`Modifier.font(family, size, weight, italic, lineHeight, letterSpacing)`，`TextStyleToken.italic` 参与测量/比较/签名。
- 盒模型与 CSS 级能力：`paddingEach`/`padding(Insets)`/`marginEach`/`margin`、单边 `borderSide`、`textAlign(Start/Center/End)`、`textOverflow(Clip/Ellipsis)`（单行省略用可行前缀 + "…" 重新测量）、`clip()`、背景图、横向线性渐变；状态样式 `StateStyle` 支持 background/foreground/borderColor/borderWidth/radius/opacity/shadow；`Theme.motion: MotionTokens` 与 `withMotion`。
- 覆盖顺序：主题 token → 角色样式 → 状态样式 → 局部 `Modifier` → 动画瞬时值。

### 动画运行时

- `Modifier.transition(durationMs, easing)` 或 `transition(TransitionSpec)`：节点属性变化在 opacity/background/borderColor/radius 上生成过渡，支持中途改目标从当前插值继续。
- 帧调度：仅在存在活动过渡时产生动画帧，收敛后停帧（`paints` 不增长）；`dispose`/节点移除取消动画；`reduceMotion` 跳过过渡并在动态开启时立即结束进行中的动画。
- 控件默认过渡：`Dialog`/`Menu`/`Tooltip` 打开时按 `theme.motion.fast` 淡入（0→1 透明度）。
- 确定性测试入口：`UiApp.setClockMs/advanceClockMs/clearClockOverride/isAnimating`，`UiStats.animationsStarted/animationsCompleted`，`resolvedStyleOf(path)`。

### 文本编辑、IME 与剪贴板

- 编辑内核：`TextEditOps`（UTF-8 rune 边界/选区规范化/替换/删除）；TextField/TextArea 支持方向/Home/End、Shift 扩选、Ctrl/Cmd+A 全选、Ctrl/Cmd+C/X/V、`maxLength`、`readOnly`、密码掩码。
- 字符集：`f_ui.text.TextCodec`（`cangjie_tpc::charset4cj` 1.0.5，默认 UTF-8，GBK/Shift_JIS/GB18030/BIG5/EUC-* 等往返）；剪贴板以字节读写并按控件 `charset` 编解码；limit：未支持 BOM。
- 服务接口：`f_ui.services.ClipboardService`/`ImeService` 经 `UiOptions.clipboard/ime` 注入（`f_view_core`/`f_view`/`f_view_wasm` 探测平台驱动并提供）。无剪贴板服务时复制/粘贴安全失败并累计 `UiStats.clipboardUnavailable` + 诊断。
- IME：`ImeEvent(Preedit/Commit/Cancel)` 经 `UiApp.dispatchIme` 或平台 `PlatformEvent.imePreedit/imeCommit/imeCancel` 进入；预编辑仅显示不写模型，提交写回并触发 `onChange`，取消清空；焦点进入/离开编辑控件时调用 `ImeService.startIme/stopIme`，光标移动/输入时调用 `updateImeCursor`。

### CSS 变换与文本/浮层细化（add-f-gfx-transform）

- 变换：`Modifier.transform(translateX, translateY, scale, rotateDeg)`（scale<=0 抛 `UiException`），绘制时以节点中心为支点离屏合成（`f_gfx` `transformGroup`）；命中测试使用同一矩阵的逆变换映射指针（布局/`nodeBounds` 仍为未变换几何）。
- 跨行文本：TextArea 跨行拖选与逐行选区高亮、`ArrowUp/Down` 行间移动、`Shift+Up/Down` 扩选、`Home/End` 到当前行首尾。
- 浮层锚定与延迟：`Menu(anchorX, anchorY)` 锚定与右/下溢出翻转；`Tooltip(show, message, delayMs)` 延迟显示（UI 时钟）、指针按下立即隐藏、边缘避让，`UiApp.tooltipShown(path)` 可查询。

### 交互细化（add-f-ui-refinement）

- 文本选区：TextField/TextArea 支持鼠标点击定位光标与按住拖动扩选；字体已登记时按 `TextMeasurer`/`ParagraphLayout` 真实字形 advance 与行高映射，缺字体回退 8vp/rune 与 20vp 行高。
- 滚动：`WheelEvent`/`UiApp.dispatchWheel`（`ViewSession` 转发平台滚轮），沿祖先滚动 `ScrollView`/`List`/`TableView`；无控制器 ScrollView 也支持键盘与滚轮；滚动条轨道/滑块绘制；`ui-list-10k-scroll-frame` 基准（6ms 预算）通过。
- 浮层基础设施：Dialog/Menu/Tooltip 独立 overlay 绘制通道；打开 Dialog 绘制全视口遮罩、拦截背景指针、焦点陷阱仅限对话框内容、关闭归还焦点；`Dialog(content: Some(widget))` 支持内容子控件；Menu 方向键高亮 + Enter 选择 + Esc/外部点击关闭；Esc 关闭最上层模态对话框。
- 径向渐变：`Modifier.radialGradient(colors, radius)`（`Brush.radial`）。
- 控件状态变化默认 opacity 微过渡（0.86→1，`theme.motion.fast`，`reduceMotion` 跳过）。

### 收尾细化（add-f-ui-final-polish）

- 变换命中：`UiApp.hitTest`、指针点击/拖拽、Tooltip hover 与控件指针派发统一按 `nodePaintTransform` 的逆矩阵把指针映射回局部坐标；平移/缩放/旋转后的控件在视觉位置命中、原布局位置不命中（`nodeBounds`/布局仍为未变换几何）。
- 字形精确文本：TextField/TextArea 的行盒、累计 advance、行高、光标与选区矩形、鼠标索引、上下行移动落点、`imeCursorRect` 与 `UiApp.caretRectOf(path)` 共用 `TextMeasurer` 度量；缺字体时保持 8vp/20vp 回退；密码模式按 rune 映射为 `*` 并保留换行偏移。
- Tooltip hover：`Tooltip(show, message, delayMs, hover: Bool = false)` 在 `hover=true` 时悬停触发区（节点布局盒）开始按 `delayMs` 计时，移出立即取消并隐藏，按下立即隐藏且移出前不复现，移出再进入重新计时；受控 `show` 行为保持不变。
- 拖拽自动滚动：拖拽中指针位于最近 `ScrollView`/`List`/`TableView` 上下边缘 28vp 内时，每次指针移动与每帧推进滚动 4~8vp（按进入深度线性）；事件处理前同步布局，DropTarget 命中基于最新滚动位置；离开边缘/容器或释放后停止。
- 每边圆角：`Modifier.borderRadiusEach(topLeft, topRight, bottomRight, bottomLeft)` 与 `ResolvedStyle.radius*Px` 四角半径；背景、渐变、径向渐变、玻璃回退、描边、阴影、背景图裁剪与 `clip()` 使用四角路径，相邻半径和超过边长时按 CSS 规则等比缩放；`borderRadius(vp)`/角色/状态/半径过渡仍同时写四角。
- `Animated` 包装：`Animated(target, builder, spec, key)` + `WidgetKind.Animated`，以 `TransitionSpec`/`EasingKind` 和 UI 时钟插值，目标变化从当前显示值续接，逐帧以插值重建子控件；首帧直接取目标值，`reduceMotion`/零时长直达终值，收敛后停帧并计入 `isAnimating()`/`UiStats.animationsStarted/Completed`。

### 完整性扩展（add-gui-completeness）

- 输入视口：TextField 横向滚动、TextArea 横纵滚动；绘制裁剪到内容区，光标由 `ensureInputCaretVisible` 自动保持在视口内；`UiApp.inputScrollOf(path)` 查询 (x,y)。密码模式选区按星号布局映射并绘制高亮。
- Tooltip 目标包装与淡入：`Tooltip(target: Widget, message, delayMs, key)` 将目标布局盒作为 hover 触发区并由 overlay 锚定气泡；显示按 `theme.motion.fast` 淡入（`UiApp.tooltipOpacityOf(path)`，reduceMotion=1）；`Modifier.zIndex` 让浮层稳定排序并支持多个 Dialog/Menu/Tooltip 同开，Esc 关闭最高 zIndex 对话框。
- 拖拽滚动增强：`ScrollView` 支持 `ScrollController.offsetX/scrollToX` 与 `UiApp.scrollOffsetX(path)`；拖拽自动滚动覆盖上下左右边缘，按住边缘线性加速至 4 倍，离开/释放后以 0.82 衰减惯性继续滚动。
- 圆角扩展：`Modifier.borderRadiusEachPercent`（按宽高百分比椭圆解析）与 `Modifier.borderRadiusElliptical`（每角 x/y 半径），按 CSS 规则统一 clamp；`Modifier.transition` 对非统一四角半径逐角插值。
- Animated 扩展：`AnimatedColor`、`AnimatedTransform`、`AnimatedSize` 与 `Animated(..., spring: Some(SpringSpec))`（半隐式欧拉 4ms 子步进）；新增 `ui-animated-frame-16ms` 基准。
- CSS 与 RTL：`StyleSheet.parse(css)` 支持注释、规则集、逗号选择器、类型/类/ID/通配/后代与子组合器、`:hover/:focus/:active/:disabled`、`--var`/`var()`、`!important`，`modifierFor(tag,id,classes,flags)` 输出颜色/字体/边框/圆角/盒模型/尺寸/透明度/transform/z-index/transition 等 Modifier；`UiOptions.layoutDirection = LayoutDirection.Rtl` 镜像 Row 主轴、Column/Stack 水平对齐与文本 Start/End 对齐。
- `@Widget` 宏：`fountain::f_ui.macros` 中 `@Widget` 为省略返回类型的函数注入 `: Widget` 与单表达式 `return`。
- 竖排与复杂文本：`Modifier.verticalText()` 接入 `WritingMode.Vertical`（`f_font` 布局、`vhea/vmtx` 纵向度量与 TextRunBuilder 非 CJK 字形旋转）；GSUB 特性过滤/type1 单替换/type4 连字、UAX#9 显式嵌入与覆盖见 `f_font` README。
- 高级 CSS：`@media`（width/height/orientation/prefers-color-scheme/prefers-reduced-motion）、`@supports`、`@layer` 层叠层、`calc()/min()/max()/clamp()`、属性选择器（含 `~= ^= $=`）、相邻/通用兄弟组合器（`+`/`~`）、`:not/:nth-child/:is/:where`、`rgb()/rgba()/hsl()`、`linear-gradient()`、`color`/`font` 继承、`StyleSheet.parseColor()` 与 `modifierFor(..., media: CssMedia, parent: Option<ResolvedStyle>)`；解析器修正了数学函数逗号切分、HSL 色相扇区 clamp 与 `:is()/逗号选择器` 顶层切分。


### CSS 边界扩展（add-gui-final-boundaries）

- `@keyframes`：解析 `from`/`to`/百分比帧为 `CssKeyframes`（`StyleSheet.keyframes(name)`）；`animation` 简写与 `animation-name/-duration/-delay/-timing-function/-iteration-count/-direction` 解析为 `CssAnimation`（`animationFor`/`animationForElement`，支持 `cubic-bezier` 与 `infinite`/`alternate` 等）；`sampleKeyframes(name, t, media)` 与 `sampleAnimation(anim, timeMs, media)` 按缓动/方向/迭代/延迟采样为 `Modifier`，可插值 opacity、color/background-color/border-color、transform、border-radius、width/height。
- `@font-face`：解析 `font-family`/`src`（首个 `url()`）/`format()`/`font-weight`/`font-style` 为 `CssFontFace`（`fontFaces()`、`fontFaceFor(family)`）；字体字节加载仍由平台/运行时负责。
- `:has(selector)`（后代与 `> ` 直接子元素，特异性计入参数）、`:empty`、`:only-child`、`:nth-last-child()`、属性 `*=`/`|=`、`:is/:where/:not` 逗号列表顶层切分。
- 单位：`vw/vh/vmin/vmax` 依 `CssMedia` 视口宽高，`rem` 依 `:root`/`html` 的 `font-size`（默认 16），`em` 依元素自身计算字号（继承父级 `parent` 或 16），`%` 依属性基准（width/padding/margin/border-radius/transform 用视口宽、height 用视口高、font-size 用父级字号）；同样作用于 `calc()/min()/max()/clamp()` 内部。
- 伪元素：`:name::before`/`::after` 规则不并入元素自身样式；`StyleSheet.pseudoElement(el, which)` / `pseudoElementForElement` 返回 `CssPseudoElement(content, modifier)`（`content` 去引号，其余声明映射为 Modifier）。


### 进度条与单选框（ProgressBar / Radio）

- `ProgressBar(progress, label!, indeterminate!, modifier!, enabled!, key!)`：进度夹取到 0..1，绘制轨道 + 主色填充条；`label` 非空时在条上方显示“标签 百分比%”；`indeterminate=true` 绘制固定中段示意块（不依赖时钟动画）；语义为 `role="progressbar"`、`value="50%"` 或 `"indeterminate"`，不参与焦点。
- `Radio(checked, label!, onChange!, modifier!, enabled!, key!)`：圆形外圈 + 选中内点；点击或 Space/Enter 仅在未选中时回调 `onChange(true)`（不可点击取消）；语义 `role="radio"`、`value="true"/"false"`，可聚焦、Tab 可达。
- `RadioGroup(options: Array<RadioOption>, selectedKey!, onSelect!, modifier!, enabled!, gap!, key!)`：便利工厂，生成受控 Column 中的独立 `Radio` 节点（子 key 为 `<key>.<option>` 或 `radio-<option>`），调用方用信号更新 `selectedKey` 实现互斥；每个选项仍是独立 radio 语义节点。
- 限制：不定进度为静态示意块（非连续动画）；`Radio` 不内置方向键在组内移动（Tab 切换焦点，Space/Enter 选中）。

### 已知限制与后续工作

- 浮层按 zIndex 稳定排序（无任意嵌套 z 上下文）；Tooltip 目标包装仅管理目标自身布局盒（内部子控件 hover 也经祖先路径触发）；CSS 解析覆盖上述常用子集与 `@keyframes`/`animation-*`（采样由调用方按时间驱动）、`:has()`、`@font-face`（仅解析声明）、`vw/vh/vmin/vmax/rem/em/%`、`::before/::after`（返回 content 与 Modifier，不自动插入节点）、`:empty/:only-child/:nth-last-child()`、属性 `*=`/`|=`；不含完整 CSS3 布局、命令式样式注入与选择器 `:has` 复杂相对选择器。
- 文本整形由 `f_font` 提供：GSUB 支持 ScriptList/语言系统选择（`TextStyle.scriptTag/languageTag`）与 lookupType 1/4、竖排 `vert/vrt2`；GPOS 支持 `kern/vkrn` 成对调整（lookupType 2 format 1/2 与 type 9 扩展）；UAX#9 覆盖显式嵌入/覆盖/隔离、W1–W7、N0 括号配对、N1–N2、I1–I2 与 L1/L2；仍不支持阿拉伯/印度连写、GPOS mark 定位与多行段落级 Bidi；竖排读取 `vhea/vmtx` 并旋转非 CJK 字形，`vert` 仅应用 GSUB 单替换；拖拽自动滚动为线性加速+指数惯性，仅 ScrollView 支持横向滚动。
- `Animated` 多类型只支持 `Float64`/`Color`/`TransformSpec`/双尺寸；弹簧仅支持标量模式，逐帧重建子控件。GPU 已提供真实三角剖分编码、`GpuBatchRasterizer` 与 Linux/Android 的 EGL+OpenGL ES 3 硬件后端（`EglGlesRenderer`，WSL Mesa 实测）；非 Linux 目标回退 CPU 批次渲染并标记 `degraded`。平台无障碍原生桥已接 wasm DOM ARIA、Windows `NotifyWinEvent`、Linux X11 属性与 Apple 垫片（NSAccessibility/UIAccessibility，仅代码）；Android/Harmony 仍为内存对齐。
- 平台服务验证边界见 `f_view`/`f_view_wasm` README：Linux 剪贴板为 X11 CLIPBOARD 选择协议；Windows 已实跑剪贴板与 IME 映射；wasm 仅原生测试 + cjcj 编译；Android 仅交叉编译与测试编译；Apple 仅代码与用例；HarmonyOS 未编过（缺 sysroot）。
