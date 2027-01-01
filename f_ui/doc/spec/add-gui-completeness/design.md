# Design: add-gui-completeness

## 输入滚动与密码选区
- Node 新增 `inputScrollX/Y`；`buildInputLines(node,text,availW,pad,scrollX,scrollY)` 生成视口平移后的行盒；绘制前按内容区 pushClip；`textIndexAt`、`caretRectOf` 使用同一滚动偏移；`ensureInputCaretVisible(node)` 在编辑/移动/点击后把光标夹入视口（`inputScrollOf(path)` 可查）。
- 密码模式 `shown=starsOf(raw)` 保留换行；选区偏移经 `runeIndexAtByte` 映射到星号显示偏移，不再跳过密码选区绘制。

## Tooltip 目标包装、淡入与浮层栈
- 重载 `Tooltip(target: Widget, message, delayMs, key)`：`WidgetKind.Tooltip` 带 child，布局按目标测量；父级绘制内联目标并跳过 overlay 模式 Tooltip；hover 沿目标路径命中 Tooltip 节点触发；overlay 矩形为锚定目标下方的气泡并按视口翻转，气泡由浮层通道绘制。
- Node 增加 `tooltipBubbleW/H` 与淡入起始时间；可见后按 `theme.motion.fast` 淡入（`tooltipOpacity(path)` 可查，reduceMotion=1），tickTooltips 在淡入期间续帧。
- `ModifierOpKind.ZIndex`/`ResolvedStyle.zIndex`；`collectOpenOverlays` 按 zIndex 稳定排序，绘制/模态选择（findOpenModal 取最终最高 z）/外部点击统一；支持多个 Dialog/Menu/Tooltip 同开。

## 拖拽自动滚动横向/加速/惯性
- Node/ScrollController 增加横向偏移与 `scrollByX`；ScrollView 布局 `child.box.x = pl - offX`，`maxScrollOffsetX` 用子内容宽度；`scrollOffsetX(path)` 可查。
- `autoScrollAt` 同时检测上下 28vp 与左右 28vp 边缘区；进入边缘记录 `dragAutoStartNs`，速度倍率 `1 + elapsedMs/150`（clamp 1..4）；记录最近一步位移为速度；离开边缘/释放后在 `tickDragInertia` 以 0.82 衰减继续滚动至阈值以下。

## 圆角百分比/椭圆/逐角过渡
- `CornerRadii` 增加 `percent` 与椭圆分量；新增 `borderRadiusEachPercent`、`borderRadiusElliptical`。`ResolvedStyle` 增四角 X/Y 半径与百分比标志；绘制时按 rect 宽高解析（percent: rx=w*p, ry=h*p），路径 `roundedRectPathEachEllipse` 用椭圆 arcTo 并按 CSS 规则统一缩放。
- Node 增 `animRadiusTl/Tr/Br/Bl`；`startTransition` 对变化角创建 `radiusTL/TR/BR/BL` 轨道（统一半径仍走 `radius` 轨道以兼容既有测试）；`resolvedStyleFor`/tick/clear 同步。

## Animated 扩展
- Widget 增动画模式（float/color/transform/size）与对应 target/builder/spring 字段；Node 存当前/起止颜色、Transform、尺寸与弹簧速度。`AnimatedColor`/`AnimatedTransform`/`AnimatedSize` 工厂；`Animated(..., spring: Some(SpringSpec))` 用半隐式欧拉（子步长 4ms）推进到目标，位移与速度低于阈值收敛；`reduceMotion` 直达终值；新增 `ui-animated-frame-16ms` 基准。

## f_font 复杂整形/竖排
- `TrueTypeFont` 解析可选 `GSUB` lookupType 4（format 1）+ coverage format 1/2，建 `first:comp...` -> ligGlyph 表，`ligatureGlyph(...)` 查询；`BasicShaper` 在逐码点映射后尝试最长连字匹配，合并为单 glyph（cluster 为首 rune，advance 取连字 glyph）。
- `TextLayout` 对每行 glyph 按简化 Bidi（L/R/AL 与中性附着、基础方向取首个强字符）重排 visual glyph 顺序；RTL run 反转 glyph 顺序，RTL 段落反转 run 顺序。
- `WritingMode.Vertical`：`TextStyle`/`ParagraphLayout` 携带 writingMode；竖排按段分列、每字沿 y 堆叠、列从右向左；`TextRunBuilder` 按列计算每个 glyph 的 x/y；f_ui `TextStyleToken`/`ResolvedStyle` 支持 `Modifier.verticalText()`。

## CSS、RTL、宏、无障碍、GPU 编码
- `StyleSheet.parse(css)` 支持注释、规则集、逗号选择器、类型/类/ID/通配/后代/子组合器与 `:hover/:focus/:active/:disabled` 伪类、`--var`/`var()`、`!important`；`StyleSheet.modifierFor(tag,id,classes,flags)` 映射颜色/字体/边框/圆角/盒模型/透明度/transform/z-index 等到 `Modifier`。
- `LayoutDirection.Rtl` 加入 `UiEnv/UiOptions`：Row 主轴镜像、Column/Stack 水平对齐镜像、文本 Start/End 镜像；`ViewSession` 透传不变。
- `@Widget` 宏在 `fountain::f_ui.macros`：对无返回类型的函数声明注入 `: Widget` 并在单表达式函数体前插入 `return`。
- `PlatformAccessibility` 接口（`updateSemantics(nodes)`/`announce(text)`）加入 `f_view_core.platform`；`PlatformInfo.supportsAccessibility`；`ViewSession` 每帧把 `UiApp.semantics()` 同步给实现该接口的驱动；`FakePlatformDriver`、Android/HarmonyOS/Apple/Linux/Windows/wasm 驱动提供内存记录实现与能力位。
- `f_gfx` 新增 `GpuCommandEncoder`：将 `DrawScene` 的矩形/圆角/路径/图片/文本轮廓编码为 `GpuDrawBatch`（顶点/索引/纹理引用与统计），`CpuPainter` 继续使用 `CpuRasterizer`，`Painter` 接口保持多后端可扩展。
