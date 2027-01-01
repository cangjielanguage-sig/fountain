# Design: add-f-gfx-transform

## f_gfx 仿射变换组

- `Transform2D`（`f_gfx.geom`）已有矩阵组合（`then`/`apply`/`inverse`）；复用为变换矩阵。
- 新增 `TransformGroupSpec(rect, transform, children, opacity)` 与 `CommandKind.TransformGroup`；`DrawCommand.groupTransform` 保存规格，`bounds()` 返回 `transform.apply(rect)` 便于脏区计算。
- 光栅器 `transformGroup`：按 `rect` 尺寸创建离屏 `Bitmap`，用子 `RenderSession` 绘制 `children`（局部坐标），再由 `transform.inverse()` 对目标包围盒逐像素反算局部坐标，双线性采样离屏位图（预乘 alpha）并以 `writePixel` 合成（受当前裁剪/图层影响）；奇异矩阵直接返回；累计 `offscreenPeakBytes`，超 `maxOffscreenBytes` 标记降级。
- `f_ui`：`Modifier.transform(translateX, translateY, scale, rotateDeg)` 写入 `TransformSpec`（scale<=0 抛错）；`paintNode` 检测到 `res.transform` 时，将节点以局部原点（`(-box.x, -box.y)`）绘制到子 `GfxCanvas`，按 节点中心支点 组合 `T(-cx,-cy)→S→R→T(ax+cx+dx, ay+cy+dy)` 调用 `canvas.transformGroup`。命中测试与布局仍用未变换几何（文档注明）。

## 跨行文本与浮层

- TextArea：`textLineStarts`（按 `\n` 记录行首字节偏移）、`textLineAt`（行号/行首/行尾）、`moveCaretVertical`（保持行内字节列并回退到 rune 边界）；`textIndexAt` 对 TextArea 用 `(y-pad)/20vp` 定位行、`(x-pad)/8vp` 定位列；`ArrowUp/Down` 与 `Shift+Up/Down` 接入编辑按键；绘制按行绘制选区高亮与光标（行高 20vp）。同时修复 `textIndexAt` 在文本末尾访问 `text[size]` 的越界。
- Menu/Tooltip：`overlayRectOf(node)` 统一浮层矩形：Menu 支持 `anchorX/anchorY`（vp），右/下溢出时翻转为 `anchor - size` 并夹在 `[0, viewport]`；绘制（`paintOverlays`）、模态拦截、Menu 外部点击、Menu 行点击、`hitTestNode` 均使用该矩形。
- Tooltip：Control 新增 `delayMs`；Node 记录 `tooltipRevealAtNs/tooltipHidden/tooltipRevealed`；打开时按 `nowNs + delayMs` 排期，`tickTooltips` 在到期帧触发重绘并把 pending 纳入 `runFrame` 提前返回条件；`dismissTooltipsOnPress` 在任意指针 Down 时立即隐藏；`paintOverlays` 跳过不可见 Tooltip；`UiApp.tooltipShown(path)` 供测试检查。

## 验证

- `f_gfx/src/Transform_test.cj`：平移/缩放/旋转 90°/组透明度/奇异矩阵/`Transform2D` 组合期望；`f_gfx` 49/49。
- `f_ui/src/Interaction2_test.cj` 新增 `TransformStyleTest`、`TextAreaLineTest`、`OverlayAnchorTest`；`f_ui` 82/82。
