# Tasks: add-f-gfx-transform

## 1. f_gfx 仿射变换
- [x] 1.1 新增 `TransformGroupSpec`、`CommandKind.TransformGroup`、`DrawCommand.groupTransform` 与 `Canvas.transformGroup`。
- [x] 1.2 `CpuRasterizer.transformGroup`：离屏渲染子命令 + 逆变换双线性采样合成、opacity、奇异矩阵跳过、离屏字节统计。
- [x] 1.3 `Transform_test.cj`：平移/缩放/旋转、组透明度、奇异矩阵、`Transform2D` 运算测试；`f_gfx` 49/49。

## 2. f_ui CSS 变换与交互补齐
- [x] 2.1 `TransformSpec` 与 `Modifier.transform(translateX, translateY, scale, rotateDeg)`、`ResolvedStyle.transform`；非法 scale 抛 `UiException`。
- [x] 2.2 `paintNode` 对变换节点离屏绘制子树并以中心支点发 `transformGroup`；像素级测试通过。
- [x] 2.3 TextArea 跨行文本索引、跨行拖选高亮、`ArrowUp/Down` 行间移动、`Shift+Up/Down` 扩选、行首尾 Home/End；修复行尾越界。
- [x] 2.4 Menu `anchorX/anchorY` 锚定与右/下溢出翻转（绘制/命中/点击统一 `overlayRectOf`）。
- [x] 2.5 Tooltip `delayMs` 延迟显示（UiApp 时钟）、按下立即隐藏、边缘翻转、`tooltipShown(path)` 检查。
- [x] 2.6 测试：`TransformStyleTest`、`TextAreaLineTest`、`OverlayAnchorTest`；`f_ui` 82/82。

## 3. 文档、验证与归档
- [x] 3.1 更新 `f_gfx`/`f_ui` README 中英（变换组、交互细化、测试数与限制）。
- [x] 3.2 更新技能 `designing-and-building-gui`（1.6.1）说明变换/文本选区/浮层行为并通过校验。
- [x] 3.3 运行回归（f_ui/f_gfx/f_view_core/f_view Linux/f_view_wasm/wasm-cjcj 编译/Android 编译），写 `f_ui/doc/verify-add-f-gfx-transform.md`。
- [x] 3.4 同步规格副本，提交推送，归档 `add-f-gfx-transform` 并覆盖副本。

## 未纳入（延后）
- 变换后的命中测试（当前命中/布局使用未变换几何）。
- 跨行选区的精确按字形测量（当前为等宽 8vp / 行高 20vp 近似）。
- Tooltip hover 自动探测触发（当前由受控 `show` + `delayMs` 触发，指针按下立即隐藏）。
- 拖拽与 ScrollView/List 自动滚动协同、每边边框圆角、`Animated` 包装、HarmonyOS 编译（缺 sysroot）。
