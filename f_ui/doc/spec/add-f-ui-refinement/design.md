# Design: add-f-ui-refinement

## 交互细化

- 鼠标选区：`UiApp.textIndexAt(node, text, px, py)` 按 `(px - absX - max(8*dpr, paddingLeft)) / (8*dpr)` 取整并回退到 UTF-8 rune 边界；`dispatchControlPointer` 在 Down 时设置 caret/anchor 与 `textDragNodeId`，Move 时更新 caret（保留 anchor 形成选区），Up 清除 `textDragNodeId`。`handlePointer` 的 Move/Enter 分支新增调用 `dispatchControlPointer`，使滑块拖动与文本拖选共用路径。
- 滚轮：`f_ui.events.WheelEvent(x, y, deltaX, deltaY)`（vp 与行/格单位）；`UiApp.pendingWheels` 在 `processEvents` 中先于按键处理；`handleWheel` 沿命中节点父链寻找 `ScrollView`/`List`/`TableView` 并 `scrollBy(-?deltaY)`（正 deltaY 向下 → 偏移增加 `deltaY*40*dpr`）。无控制器时使用 `Node.scrollOffset`；`setScrollOffset` 统一钳制与脏标记；`maxScrollOffset` 按控件类型计算。滚动条在 `paintScrollbar` 绘制（轨道 `border` 35% + 滑块 `textMuted`，宽 4dp）。
- ScrollView 布局修正：`computeAndArrange` 接入 `arrangeScrollView`（原实现未调用），使内容高度与滚动偏移真实生效。
- 浮层：打开的 Dialog/Menu/Tooltip 从普通子节点绘制中跳过，在 `paintOverlays` 中统一绘制（先全视口黑色 35% 遮罩，再按树序绘制各浮层节点，位置取 `absBoxFull`）。打开 Dialog 时 `handlePointer` 拦截对话框矩形之外的指针事件；`focusables()` 仅收集最上层打开 Dialog 子树；`modalPrevFocus` 在 Dialog false→true 时记录当前焦点、true→false 时归还；Esc 在 `handleKey` 起始处关闭最上层模态对话框；Menu 支持 `menuActiveIndex` 的上下键切换与 Enter 选择、外部点击触发 `onDismiss`。
- 控件状态变化触发布局：`updateExisting` 在 `isOpen`/`expandedKeys`/`itemKeys`/`checked`/`valueFloat` 变化时置 `layoutChanged`，解决 Dialog/Accordion 打开或展开后尺寸未重算的问题。
- 径向渐变：`Modifier.radialGradient(colors, radius)` → `ModifierOpKind.RadialGradient`；`ResolvedStyle.radialGradient/radialRadiusPx`，`background`/`backgroundGradient`/动画背景覆盖时清除；绘制使用 `Brush.radial`。
- 控件微过渡：`controlStateChanged` 比较选中/展开/勾选/值；变化时 `startControlFlash` 创建 opacity 0.86→1 的 `AnimTrack`（`theme.motion.fast`），`reduceMotion` 下跳过。

## Linux X11 CLIPBOARD

X11 ABI（WSL gcc offsetof 实测）：`XSelectionRequestEvent` requestor=40/selection=48/target=56/property=64/time=72；`XSelectionClearEvent` selection=40；`XSelectionNotifyEvent` property=56；事件大小 192，类型 SelectionRequest=30、SelectionNotify=31、SelectionClear=29。新增 FFI：`XSetSelectionOwner`、`XConvertSelection`、`XChangeProperty`、`XGetWindowProperty`、`XDeleteProperty`、`XFree`、`XSendEvent`。`writeBytes` 设属主；`decodeEvent` 分发选择事件；`respondSelectionRequest` 以 UTF8_STRING/TARGETS 应答并构造 SelectionNotify 回发；`readBytes` 属主直接返回缓存，否则 `XConvertSelection` 并以 5ms `poll` 驱动事件循环等待 `SelectionNotify`（300ms 超时），成功后 `XGetWindowProperty` 取 `format=8` 字节并删除属性。

## 风险与验证

- X11 选择协议依赖真实 X 显示与双驱动事件泵，测试用 `spawn` 后台轮询驱动 A、主线程驱动 B 读取，WSL `:0` 实测通过。
- 模态浮层改造调整了 2 个既有测试（菜单坐标随对话框关闭而上移、总览冒烟中 Dialog 默认关闭以免阻塞焦点）；其余测试不变。
- 回归：`f_ui` 78/78、`f_view_core` 19/19、`f_view` Linux 10/10 与 Windows 8/8、`f_view_wasm` 4/4、`f_font` 24/24、`f_gfx` 47/47；Android `cjpm build`/`cjpm test --no-run` 与 wasm cjcj 编译通过。
