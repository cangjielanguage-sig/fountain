# Proposal: add-f-ui-final-polish

## Why

收尾上一轮 `add-f-gfx-transform` 明确延后的六项体验缺口：变换节点仍按未变换几何命中；TextField/TextArea 的选区与光标按 8vp/20vp 近似而非字形度量；Tooltip 只能受控 `show` 不能自动 hover 探测；拖拽到可滚动容器边缘不会自动滚动；`border-radius` 只能四角统一；缺少把目标值平滑插值的 `Animated` 声明式包装。

## What Changes

- **变换后的命中测试**：`hitTest`、指针派发、点击/拖拽/Tooltip hover 统一用节点绘制变换（中心支点 `T(-c)→S→R→T(c+d)`）的逆矩阵把指针映射回局部坐标，再判定节点矩形与子节点；绘制与命中共用同一矩阵构造。
- **按字形精确的文本选区**：TextField/TextArea 的行盒、字符 advance、行高、光标与选区矩形改用 `TextMeasurer`/`ParagraphLayout` 的真实字形度量（含字体缩放与字号）；未登记字体时回退 8vp/20vp 保持向后兼容；`textIndexAt`、上下行移动、`imeCursorRect`、绘制光标/选区统一走同一套度量，并新增 `UiApp.caretRectOf(path)` 查询入口。
- **Tooltip hover 自动探测**：`Tooltip(..., hover!: Bool = false)` 打开后悬停触发区开始按 `delayMs` 计时，移出立即取消/隐藏，按下隐藏且移出前不复现；受控 `show` + `delayMs` 行为保留；`tooltipShown(path)` 对两种来源一致。
- **拖拽与 ScrollView/List/TableView 自动滚动**：拖拽过程中指针位于可滚动容器上下边缘区时，每次指针移动与每帧推进滚动（逐帧步进），滚动后重新布局使 DropTarget 命中基于最新滚动位置；README/验证文档注明零延迟自动滚动步长。
- **每边边框圆角**：新增 `Modifier.borderRadiusEach(topLeft, topRight, bottomRight, bottomLeft)` 与 `ResolvedStyle` 四角半径；背景/渐变/描边/裁剪/阴影按四角半径路径绘制并按 CSS 规则在相邻边超限时等比缩放。
- **Animated 包装**：新增 `Animated(target, builder, spec)` 与 `WidgetKind.Animated`，以 `TransitionSpec`/`EasingKind` 和 UI 时钟把当前值插值到新目标并重建子控件；首帧直接取目标值，`reduceMotion` 或零时长直达终值，动画结束停止帧调度并计入 `isAnimating()`/统计。

## Impact

- 代码：`f_ui/src/{widgets/Widgets.cj, widgets/Controls.cj, widgets/Navigation.cj, style/Style.cj, runtime/Types.cj, runtime/UiApp.cj, animation/Animated.cj（或 widgets/Animated.cj）}` 及新增测试。
- 兼容性：不破坏既有 API；既有 `Tooltip(show, ...)`、`borderRadius(vp)`、无字体文本测试保持通过，`f_ui` 用例数增加。
- 文档/技能：`f_ui/README.md`、`f_ui/README_en.md`、`skills/designing-and-building-gui` 升至 1.7.0、`f_ui/doc/verify-add-f-ui-final-polish.md`、规格副本同步。
