# Proposal: add-f-gfx-transform

## Why

补齐上一轮列出的未完成项：`f_gfx` 缺少仿射变换能力导致 CSS `translate/scale/rotate` 无法实现；文本控件缺少跨行选区与按行导航；Menu 缺少锚定与视口边缘翻转；Tooltip 缺少显示延迟与按下隐藏。

## What Changes

- **f_gfx 仿射变换命令**：新增 `CommandKind.TransformGroup`、`TransformGroupSpec(rect, transform: Transform2D, children, opacity)` 与 `Canvas.transformGroup(...)`；光栅器 `CpuRasterizer` 将子命令渲染到局部离屏位图，再用逆变换做双线性采样合成（opacity、奇异矩阵安全跳过、离屏字节峰值统计与降级标记）。复用既有 `Transform2D`。
- **f_ui CSS 变换**：`Modifier.transform(translateX, translateY, scale, rotateDeg)`（vp/度，scale<=0 抛 `UiException`）、`TransformSpec`、`ResolvedStyle.transform`；`paintNode` 对带变换节点将子树绘制到离屏 canvas 再以节点中心为支点发出 `transformGroup` 命令。命中测试仍使用未变换几何（文档注明）。
- **跨行文本选区与按行导航**：TextArea 支持鼠标按行映射索引、跨行拖动选区高亮；`ArrowUp/ArrowDown` 按行移动、`Shift+Up/Down` 扩选、`Home/End` 定位到当前行首尾；`textLineStarts`/`textLineAt`/`moveCaretVertical` 辅助。
- **Menu 锚定翻转**：`Menu` 新增 `anchorX/anchorY`（vp）；`overlayRectOf` 对 Menu/Tooltip 在右/下溢出时向左/上翻转并夹在视口内；绘制、命中、点击行计算与外部点击判断统一使用该矩形。
- **Tooltip 延迟与按下隐藏**：`Tooltip(show, message, delayMs!)` 打开后按 UiApp 时钟延迟显示（`tooltipRevealAtNs`/`tickTooltips`），任意指针按下立即隐藏，Tooltip 边缘避让，`UiApp.tooltipShown(path)` 提供检查入口。

## Impact

- 代码：`f_gfx/src/raster/{Scene.cj,Rasterizer.cj}`、`f_gfx/src/Transform_test.cj`；`f_ui/src/{style/Style.cj, runtime/UiApp.cj, runtime/Types.cj, widgets/Controls.cj, widgets/Navigation.cj, Interaction2_test.cj}`。
- 兼容性：既有测试全部保持通过；`f_gfx` 49/49、`f_ui` 82/82。
