# f_ui

图形界面库的**声明式 UI 内核**：细粒度响应式、绑定、布局、主题与样式、不可变控件描述与保留式协调、事件/焦点/命中、语义树与诊断。`UiApp` 把保留树绘制为 `f_gfx` 的 `DrawScene`，可直接 headless 渲染为位图，不依赖窗口或平台代码。

只依赖 `f_gfx`（绘制/几何）与 `f_font`（文本测量与字形），纯仓颉实现；不依赖 `f_base` / `f_svg`、不读文件系统、不假设多线程。

> 设计总纲见 [`docs/图形界面库设计.md`](../docs/图形界面库设计.md) §3、§6、§7；本模块规格见 [`doc/spec/add-f-ui/`](doc/spec/add-f-ui/)。

## 范围与边界

- **本期实现**：`Signal` / `Readable` / `Computed` / `Effect` / `Scope`、`batch` / `untracked` / `modify`、绑定与投影、`Constraints` / `UiEnv`（dpr / fontScale / 安全区 / 断点）、`Row` / `Column`（Flex）、`Stack`、`Grid`、`Spacer`、`AspectRatio`、主题 token 与 `ThemeScope`、`Modifier` 链与状态叠加、`glass` 玻璃材质、控件 `Text` / `Button` / `Canvas` / `ThemeScope` / `Listener`、`Keyed` / `ForEach`、保留式协调与键复用、build/layout/paint 脏帧、事件捕获→目标→冒泡、命中、焦点环与 Tab/Enter、语义树导出、`UiStats` / `UiLimits` / 诊断、headless `renderToBitmap`。
- **本期不做**：平台窗口/事件循环/IME/文本编辑与选区/剪贴板（`f_view` 与阶段 4）、浮层 `Overlay` / `Modal`、动画与过渡、滚动视口与虚拟化列表、完整 CSS 样式表解析与 RTL、`@Widget` 宏与尾随 lambda 语法糖、平台无障碍桥接（只导出语义树）、命令式 UI 事务 / ref / query、不透明外部子树、GPU `Painter`（阶段 5.2）。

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

共 34 个用例（`fountain::f_ui`）：响应式 6、绑定 4、布局 7、主题样式 6、运行时/事件/焦点/语义/诊断 7、性能基准 4。测试内使用精简合成 TrueType 构造器（`src/FontFixtures_test.cj`），不提交外部字体二进制。

## 与后续模块的衔接

- `f_view_core` / `f_view` / `f_view_wasm`：将平台事件转换为 `PointerEvent` / `KeyEvent` 交给 `UiApp.dispatchPointer/dispatchKey`，按需调用 `frame()` 并把 `paintScene()` 或 `renderToBitmap()` 上屏；字体字节在平台端读取后注入 `TextEngine`。
- 阶段 4：文本编辑/IME/选区、浮层 `Overlay`/`Modal`、动画与过渡、滚动/虚拟化列表、`@Widget` 宏语法糖将基于本模块的控件与帧模型扩展。
- 阶段 5：无障碍树桥接基于 `semantics()`；完整 CSS 样式表/RTL、命令式 UI 事务与 GPU `Painter` 另行立项。
