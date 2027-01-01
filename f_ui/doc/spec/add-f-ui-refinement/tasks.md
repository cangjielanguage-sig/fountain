# Tasks: add-f-ui-refinement

## 1. 交互细化（f_ui）
- [x] 1.1 TextField/TextArea 鼠标点击定位光标与拖选（`textIndexAt`、`textDragNodeId`、Move 调用 `dispatchControlPointer`）。
- [x] 1.2 `WheelEvent` 与 `UiApp.dispatchWheel`、滚轮沿祖先滚动、`ViewSession` 转发并统计 `wheelEventsDispatched`。
- [x] 1.3 ScrollView 无控制器内部偏移、键盘与滚轮滚动、`arrangeScrollView` 接入布局、滚动条绘制。
- [x] 1.4 List/TableView 滚轮与 10k 项滚动帧基准（`ui-list-10k-scroll-frame` 6ms 预算）。
- [x] 1.5 浮层绘制通道、Dialog 模态遮罩/背景指针拦截/焦点陷阱/焦点归还/`content` 子控件。
- [x] 1.6 Menu 方向键高亮、Enter 选择、Esc 与外部点击关闭；Esc 关闭最上层模态 Dialog。
- [x] 1.7 控件状态变化触发重排与默认 opacity 微过渡（`reduceMotion` 跳过）。
- [x] 1.8 `Modifier.radialGradient` 与 `Brush.radial` 绘制。
- [x] 1.9 交互测试（`Interaction2_test.cj`：鼠标选区、滚动/键盘/滚动条、滚轮+10k 基准、径向渐变、控件微过渡、模态焦点陷阱/归还、菜单键盘/外部关闭）。

## 2. 平台服务（f_view Linux）
- [x] 2.1 X11 CLIPBOARD 选择协议（属主、SelectionRequest 应答、ConvertSelection/SelectionNotify 读取、SelectionClear）。
- [x] 2.2 双驱动跨窗口剪贴板往返测试（WSL `:0` 实测通过）。

## 3. 平台层收尾（add-f-view 剩余项）
- [x] 3.1 官方 nightly OHOS SDK/STDX 安装与编译尝试；记录链接缺 OHOS sysroot（`crtn.o`/`libc`）阻塞。
- [x] 3.2 `f_view`/`f_view_wasm` README（中英）补全工具链、命令、平台服务、验证矩阵与限制。
- [x] 3.3 根 `README.md`/`README_en.md` 登记 `f_view` 与 `f_view_wasm`。
- [x] 3.4 技能 `designing-and-building-gui` 升至 1.6.0：平台层章节与 CHANGELOG/VERSION/SKILL.md，校验通过。
- [x] 3.5 `add-f-view` tasks 状态、verify 报告与归档（HarmonyOS 编译列入阻塞/延后）。
- [x] 3.6 提交、推送与规格副本同步。

## 未纳入本次（阻塞/延后）
- HarmonyOS 官方 SDK 编译：已装 SDK/STDX，但缺少 HarmonyOS NDK sysroot（`crtn.o`、`crti.o`、`libc.so`、`libm`），`ld.lld` 链接失败；需下载 2.6GB OpenHarmony 公共 SDK 或单独 NDK 后再编。
- CSS 变换（translate/scale/rotate）：`f_gfx` 场景/光栅器尚无仿射变换命令，需单独的渲染内核变更。
- Tooltip hover/focus 延迟显示：当前为受控 `show` 显示，延迟调度留待后续。
