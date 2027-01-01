# Tasks: add-f-ui-final-polish

## 1. 变换命中与每边圆角
- [x] 1.1 抽取 `nodePaintTransform`，`hitTestNode` 依据逆变换映射指针与子树（绘制/命中一致）。
- [x] 1.2 变换命中测试：平移/缩放/旋转后的点击生效、原布局位置不再命中。
- [x] 1.3 `CornerRadii`/`Modifier.borderRadiusEach`/`ModifierOpKind.BorderRadiusEach`/`ResolvedStyle` 四角半径与解析/相等性比较。
- [x] 1.4 四角圆角路径绘制（背景、渐变、玻璃回退、描边、阴影、裁剪）与像素/解析测试（含 CSS 半径 clamp）。

## 2. 字形精确文本选区
- [x] 2.1 `InputLineBox` 与字形 advance/行高度量（`TextMeasurer`，缺字体回退 8vp/20vp）。
- [x] 2.2 绘制 TextField/TextArea 文本、跨行选区与光标改用字形度量；`textIndexAt`、`moveCaretVertical`、`imeCursorRect`、`UiApp.caretRectOf(path)` 同源。
- [x] 2.3 字形选区测试（注册字体后按真实 advance 点击/拖选/上下行/密码/光标矩形；既有近似测试仍通过）。

## 3. Tooltip hover 自动探测
- [x] 3.1 `Tooltip(..., hover!: Bool)` 与 `Control.hoverTrigger`、Node hover 状态。
- [x] 3.2 `updateHover`/`clearHover`/`tickTooltips`/`dismissTooltipsOnPress`/`collectOpenOverlays` 支持 hover 触发、延迟、移出取消、按下隐藏且移出前不复现。
- [x] 3.3 hover 测试（进入计时、提前移出、延迟后显示、移出隐藏、按下隐藏后移出再进入可重现；受控模式回归）。

## 4. 拖拽与自动滚动协同
- [x] 4.1 `autoScrollAt`/`tickDragAutoScroll` 与事件前同步布局；拖拽移动与每帧步进滚动。
- [x] 4.2 测试：拖拽贴近 ScrollView/List 上下边缘自动滚动、DropTarget 按滚动后位置命中、释放后停止。

## 5. Animated 包装
- [x] 5.1 `WidgetKind.Animated`/Widget 字段/`Animated(...)` 工厂/布局与语义分支。
- [x] 5.2 Node 动画状态、目标变更启动/重排、`tickAnimations` 推进子控件重建、`isAnimating`/reduceMotion/清理。
- [x] 5.3 确定性时钟测试（中途插值、结束停帧、reduceMotion 直达终值、连续改目标从当前值续接）。

## 6. 文档、验证与归档
- [x] 6.1 更新 `f_ui/README.md`/`README_en.md`（能力、用例数、限制）。
- [x] 6.2 更新技能 `designing-and-building-gui` 至 1.7.0（VERSION/SKILL/CHANGELOG/references）并通过校验。
- [x] 6.3 写 `f_ui/doc/verify-add-f-ui-final-polish.md`；跑回归与交叉编译复验。
- [x] 6.4 提交推送，`openspec archive` 并同步 `f_ui/doc/spec/add-f-ui-final-polish/` 副本。
