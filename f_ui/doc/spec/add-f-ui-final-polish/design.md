# Design: add-f-ui-final-polish

## 变换命中

- 抽取 `nodePaintTransform(ax, ay, w, h, t)`：`T(-cx,-cy) → scale → rotate → T(ax+cx+dx, ay+cy+dy)`，`paintNode` 与命中测试共用。
- `hitTestNode(node, pax, pay, px, py)`：先按原规则求节点基准绝对位置 `ax,ay`（Menu/Tooltip 打开时使用 `overlayRectOf`）；若节点有变换，用矩阵逆把 `(px,py)` 映射到节点局部坐标，未落在 `[0,w]×[0,h]` 则不命中，命中子节点时以局部坐标 `(0,0)` 为父原点递归；否则按原绝对矩形判定并以 `(ax,ay)` 递归。`nodeBounds`/布局/语义仍报告布局几何（绘制几何由变换决定）。

## 字形精确文本

- 在 `UiApp` 内新增输入控件行盒度量辅助：按文本行切分 `InputLineBox`，记录行字节起止、行宽、行高、`cumulative[runeIndex]` 字形 advance 与 y 偏移。每行用 `TextMeasurer.measure(line, bodyStyle, env, Some(availW), false)`；`ParagraphLayout` 可用时取 `layout.lineHeightPx` 与每 glyph 的 `xAdvance`（按 `cluster` 累加到 rune 边界）；字体缺失（`layout` 为 None）时回退 `8vp/行高 20vp`。
- 光标列 `xAtByte(lineBox, byteOffset)`：先把字节偏移换算为 rune 下标，再取累计 advance；鼠标 `x → 字节` 取最近 rune 边界（半字宽判定），clamp 到行范围。密码模式把显示文本按 rune 映射为 `*`（保留换行），偏移一一对应（每 rune 一字节）；预编辑文本沿用插入光标处规则。
- 绘制 TextField/TextArea 时按行盒绘制文本、选区高亮（跨行按行裁剪）与插入光标；`textIndexAt`、`moveCaretVertical`（按目标行最近 x 落点）、`imeCursorRect` 与 `UiApp.caretRectOf(path)` 共用同一度量。

## Tooltip hover

- `Control` 新增 `hoverTrigger: Bool`（`Tooltip(..., hover!: Bool = false)`）；`Node` 记录 `tooltipHovered` 与 `tooltipHidden`。可见来源 = 受控 `show` 或（hoverTrigger 且指针悬停触发区且未被按下隐藏）。
- `updateHover` 在路径中包含 hoverTrigger Tooltip 节点时置 `tooltipHovered=true`：未隐藏且未排期则设 `revealAt = now + delayMs`、`revealed = delayMs<=0`；离开该节点时清空 hover 状态、隐藏与排期（按下隐藏标记复位）。`dismissTooltipsOnPress` 同时隐藏两类来源；`tickTooltips` 遍历时按有效来源推进到期显示并返回 pending；`collectOpenOverlays` 纳入 hover 中的 Tooltip，绘制前仍由 `tooltipVisible` 过滤。hoverTooltip 关闭时不坍缩布局盒（作为触发区），受控关闭仍为 0。

## 拖拽自动滚动

- 新增 `autoScrollAt(px, py)`：`hitTestNode` 命中点向上找最近 `ScrollView`/`List`/`TableView` 且 `maxScrollOffset>0`；指针在其上下边缘 `28vp` 内时按距离比例（至少 `4vp`，最多 `8vp`/步）调用 `scrollBy`。`updateDrag` 每次移动后调用；`runFrame` 在拖拽中调用 `tickDragAutoScroll()`（每帧一步），使其持续滚动。
- `handlePointer`/`handleWheel` 等事件处理前若根布局脏则先同步执行一次布局（`layoutRootNow`），保证滚动后的子节点/DropTarget 位置与命中一致；自动滚动后 `needsPaint`/布局脏使下一帧重绘。

## 每边圆角

- `CornerRadii(topLeft, topRight, bottomRight, bottomLeft)`；`ModifierOpKind.BorderRadiusEach` + `Modifier.borderRadiusEach(...)`；`ResolvedStyle` 新增四角半径（统一 `borderRadius`/角色/状态/动画同时写四角并保留 `radiusPx`）。
- `UiApp` 提供 `cornerRadii(res)` 与 `roundedRectPathEach(rect, tl,tr,br,bl)`（按 CSS 规则 clamp：相邻边半径和超过边长时整体缩放），背景/渐变/径向/玻璃回退/描边/阴影/hover 线/裁剪在四角不全相等时使用该路径（`fillPath`/`strokePath`/`pushClipPath`），全等时继续走 `fillRoundedRect` 快路径。

## Animated 包装

- `WidgetKind.Animated`；`Widget` 增 `animatedTarget/animatedSpec/animatedBuilder`；工厂 `Animated(target: Float64, builder: (Float64) -> Widget, spec!: TransitionSpec = ..., key!: String = "")`。
- `Node` 记录 `animCurrent/animFrom/animTo/animStartNs/animDurNs/animEasing/animActive`。创建时 `animCurrent = target`；更新目标时从当前值按新 `spec` 启动（`reduceMotion`/`durationMs<=0` 直接置终值并停）。`tickAnimations` 推进 `animCurrent`（easing 后线性插值），值变化时以 builder 重建子控件并同步路径；结束置精确终值并停帧。`isAnimating()` 计入 Animated 活动节点；`disposeNode`/`clearNodeAnimations` 清理状态。

## 验证

- `f_ui` 新增测试：变换命中（平移/缩放/旋转点击与旧位置不命中）、字形精确选区（注册字体后按真实 advance 点击、拖选、上下行、密码、`caretRectOf`，缺字体回退用例）、Tooltip hover 自动显示/移出/按下、拖拽自动滚动 ScrollView 与 List 及放下命中、每边圆角像素与解析、Animated 确定性时钟/reduceMotion/停帧。
- 回归：`f_ui`、`f_gfx`、`f_font`、`f_view_core`、`f_view`（Linux/Windows）、`f_view_wasm`、Android 编译、wasm cjcj 编译。
