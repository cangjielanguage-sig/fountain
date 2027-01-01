# Proposal: add-f-ui-refinement

## Why

`add-f-ui-widgets` 已归档，但交付说明中列出了若干延后项：文本编辑鼠标选区、滚动条/滚轮与 List 大规模虚拟化、独立浮层基础设施（模态遮罩/焦点陷阱/焦点归还/菜单键盘与外部点击）、径向渐变、控件默认内部过渡、Linux X11 跨应用 CLIPBOARD 选择协议。本变更补齐这些未完成项，并同步收尾 `add-f-view` 的平台层文档、技能与验证记录。

## What Changes

- **交互细化（`f_ui`）**：
  - TextField/TextArea 鼠标点击定位光标、按住拖动扩选（近似 8vp 等宽映射，与现有光标/选区绘制一致）。
  - 新增 `WheelEvent` 与 `UiApp.dispatchWheel`；`ViewSession` 将平台 `Wheel` 事件转发至 `UiApp`（`SessionStats.wheelEventsDispatched`）；滚轮沿命中祖先滚动 `ScrollView`/`List`/`TableView`；无 `ScrollController` 的 ScrollView 也能键盘与滚轮滚动；滚动条绘制。
  - 浮层基础设施：Dialog/Menu/Tooltip 从普通树遍历移出到 overlay 绘制通道；打开 Dialog 时绘制全视口模态遮罩、拦截背景指针、焦点陷阱限制在对话框内容内、关闭后归还先前焦点；`Dialog` 新增 `content: Option<Widget>`；Menu 方向键切换高亮、Enter 选择、Esc 与外部点击关闭；Esc 全局关闭最上层模态对话框。
  - `Modifier.radialGradient(colors, radius)` 径向渐变。
  - 控件状态（选中/展开/勾选/值）变化时默认 opacity 微过渡（0.86→1，`theme.motion.fast`），遵守 `reduceMotion`。
- **平台服务（`f_view` Linux）**：实现 X11 CLIPBOARD 选择协议（`CLIPBOARD`/`UTF8_STRING`/`TARGETS`、`XSetSelectionOwner`、响应 `SelectionRequest`、`XConvertSelection` + `SelectionNotify`/`XGetWindowProperty` 读取、`SelectionClear` 失效），保留进程内快速路径；双驱动跨窗口剪贴板往返测试。
- **平台层收尾（`add-f-view`）**：安装官方 nightly OHOS SDK/STDX 并记录编译阻塞（缺 OHOS sysroot `crtn.o`/libc）；补全 `f_view`/`f_view_wasm` README、根 README 登记、技能 1.6.0 平台层章节、verify 报告与归档。

## Impact

- 代码：`f_ui/src/{events/Events.cj, runtime/UiApp.cj, runtime/Types.cj, style/Style.cj, widgets/Navigation.cj, Interaction2_test.cj}`、`f_view/src/{PlatformLinux.cj, Linux_test.cj}`。
- 文档：`f_ui`/`f_view`/`f_view_wasm`/根 README、技能 `designing-and-building-gui`、`f_ui/doc/verify-add-f-ui-refinement.md`、`f_view/doc/verify-add-f-view.md`。
- 兼容性：既有 78 个 `f_ui` 测试除 2 处按新模态语义调整（OverlayBasicTest 菜单坐标、总览测试对话框默认关闭）外全部保持；`SessionStats.wheelEventsIgnored` 不再递增，新增 `wheelEventsDispatched`。
