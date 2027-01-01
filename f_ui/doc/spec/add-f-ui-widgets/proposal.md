# Proposal: 控件与交互补全（输入、集合、浮层、导航、动画、拖拽、IME/剪贴板）

## Why

`f_ui` 目前只有文本、按钮、基础布局、Canvas 与 Listener，缺少实际应用必需的输入控件、滚动/虚拟化集合、图片、浮层与导航控件，也缺少动画、拖拽、文本编辑（光标/选区/IME）和系统剪贴板。`f_view` / `f_view_wasm` 的 `PlatformInfo` 已预留 `supportsIme`、`supportsClipboard`、`supportsTouch` 等能力位，但尚无对应平台服务接口。

本期按用户清单补齐：`TextField` / `TextArea`、`Checkbox`、`Switch`、`Slider`、`ScrollView` / `List` / `TableView`、`Image`、`Dialog` / `Menu` / `Tooltip`、动画与过渡、拖拽、IME 与系统剪贴板，以及 `Tabs`（TAB）、`Tree`（TREE）、`Accordion`、`BladeView`。`BladeView` 按微软 Windows Community Toolkit 的刀片视图语义实现：水平排列的 `BladeItem` 面板用于逐层深入探索（灵感来自 Azure 门户），支持 `AutoCollapseCountThreshold` 在打开面板数超过阈值时自动折叠较早的面板；与 `Accordion` 的差异在于水平排布、层级导航与阈值自动折叠。文本编码统一使用 `charset4cj` 支持多种字符集，默认 UTF-8。

## What Changes

- **控件（`f_ui`）**：
  - 输入：`TextField`、`TextArea`、`Checkbox`、`Switch`、`Slider`。支持焦点、禁用、hover/press、键盘操作（方向键/空格/Enter/Home/End）、受控值回调与（可选）双向绑定。
  - 媒体：`Image(bitmap, fit: Cover/Contain/Fill/None, alt)`。
  - 集合/滚动：`ScrollView`（纵/横轴 + `ScrollController`）、`List`（垂直虚拟化、稳定 key、选择、`ScrollController`）、`TableView`（列定义、行虚拟化、表头/行选择）。
  - 导航与折叠：`Tabs`（tab bar + 内容切换）、`Tree`（层级节点、展开/折叠、选择、键盘导航、可见行虚拟化）、`Accordion`（多节折叠面板、单/多展开）、`BladeView`（水平 `BladeItem` 面板、逐层展开、`AutoCollapseCountThreshold` 自动折叠旧面板、点击标题/展开状态/水平滚动导航）。
  - 浮层：`Dialog`（模态遮罩、焦点陷阱、关闭还焦点、Esc 关闭、内容/动作区）、`Menu`（锚定弹出、项选择、键盘上下/Enter/Esc、点击外部关闭）、`Tooltip`（hover/focus 延迟显示、定位与避让）。
- **字符集支持（`charset4cj`）**：新增 `f_ui` 文本编解码封装（`TextCodec`），以 `charset4cj.charset.Charsets.UTF8` 为默认字符集，支持 UTF-8/UTF-16/UTF-32、GBK、GB18030、BIG5、EUC-KR、Shift_JIS、EUC-JP、ISO-2022-JP 与单字节字符集；`TextField`/`TextArea` 与剪贴板/字节交互按所选字符集编解码（默认 UTF-8）；`f_ui` 新增中心仓依赖 `charset4cj = "1.0.5"`（接入前验证与 cjc 1.3.0、Linux/Windows/Android/wasm 兼容；已知 BOM 未支持需应用侧处理）。
- **文本编辑 / IME / 剪贴板（`f_ui` + `f_view_core` + 平台层）**：
  - 文本编辑内核：光标/选区（UTF-8 字节偏移 + 字素/rune 边界移动）、鼠标点击/拖选、键盘编辑（Backspace/Delete/方向/Home/End、Shift 扩选、Ctrl/Cmd+A/C/X/V）、`TextArea` 换行、只读/最大长度/密码掩码。
  - IME：`PlatformEvent` 新增 `ImePreedit(text, cursorLen)`、`ImeCommit(text)`、`ImeCancel`；预编辑文本不进入绑定值，提交才写回；编辑控件上报光标矩形供候选窗定位。
  - 剪贴板：`f_view_core` 新增可选平台服务接口 `PlatformClipboard`（读/写文本、能力位）与 `PlatformIme`（启动/停止/设置光标矩形）；驱动可选实现；`f_ui` 编辑控件经服务访问系统剪贴板；无服务时使用进程内回退或安全忽略并计数。
  - 平台实现：Linux X11（CLIPBOARD 选择读写；XIM 可选/基础）、Windows（`OpenClipboard`/`GetClipboardData`/`SetClipboardData`、`WM_IME_STARTCOMPOSITION/COMPOSITION/ENDCOMPOSITION`）、macOS/iOS（NSPasteboard/UIPasteboard 薄垫片）、watchOS（无剪贴板降级）、Android/HarmonyOS（宿主桥占位 + 能力位）、wasm（隐藏输入/textarea composition 事件、JS Clipboard API 或胶水回退）。
- **样式与主题扩展（`f_ui`）**：任意控件与布局可局部指定前景色/字体颜色/背景色/边框色等颜色，支持十六进制/命名色解析；支持任意字体族/字号/字重/斜体/行高/字距；扩展 CSS 级表现（渐变、阴影、变换、裁剪、状态样式、背景图、盒模型、主题变量、过渡）；覆盖顺序统一为主题→角色→状态→局部 Modifier→动画瞬时值；保留 Canvas 可编程绘制。
- **动画与过渡（`f_ui` + `f_view_core`）**：`Easing`（Linear/EaseIn/EaseOut/EaseInOut/CubicBezier）、`SpringSpec`、`TransitionSpec`、`Modifier.transition(...)`、`Animated` 包装；节点状态变化（opacity/background/border/glass/尺寸/位移）按时间插值；`reduceMotion` 禁用或缩短过渡；按需帧调度，动画结束后停止重绘；确定性测试时钟。
- **拖拽（`f_ui`）**：`Draggable(payload, child, onDragStart/onDragEnd)`、`DropTarget(onDrop, accepts, child)`、`DragEvent`（phase、payload、坐标、目标）；超过阈值开始拖拽、指针捕获、命中目标高亮、释放丢弃/接受；不依赖系统跨窗拖放。
- **性能与回归**：List/Table/Tree 只物化可见区与缓冲行；滚动/动画帧预算；`f_view_core`/`f_ui`/`f_view`/`f_view_wasm` 既有测试不回归。
- **文档与技能**：`f_ui`、`f_view_core`、`f_view`、`f_view_wasm` README 中英更新；根 README 登记；技能 `designing-and-building-gui` 升至 1.6.0；`f_ui/doc/spec/add-f-ui-widgets/` 规格副本。

## Capabilities

### New Capabilities

- `f-ui/style`: 任意颜色/字体覆盖、CSS 级样式能力与主题覆盖优先级
- `f-ui/widgets`: 输入/媒体/集合/导航/浮层控件的声明式 API、状态与交互契约（含 Tabs/Tree/Accordion/BladeView）
- `f-ui/text-input`: 文本编辑、选区、IME 预编辑/提交与剪贴板交互契约
- `f-ui/animation`: 缓动/弹簧、过渡规格、帧调度、reduceMotion 与按需重绘
- `f-ui/drag-drop`: 控件拖拽源/目标、阈值、捕获、掉落事件契约
- `f-view/services`: 平台剪贴板与 IME 服务接口及 Linux/Windows/Apple/Android/HarmonyOS/wasm 实现与降级契约

### Modified Capabilities

- 无既有已归档规格被修改；通过新增可选接口扩展 `f_view_core`/平台驱动，不破坏既有 `PlatformDriver` 实现。

## Impact

- 新增 `f_ui/src/inputs/`、`f_ui/src/collections/`、`f_ui/src/overlays/`、`f_ui/src/navigation/`、`f_ui/src/animation/`、`f_ui/src/dnd/`、`f_ui/src/text/`（或等价包名，最终以 design 为准）；扩展 `f_ui/src/widgets`、`style`、`theme`、`runtime`、`events`。
- `f_view_core`：`PlatformEvent` 新增 IME 事件种类与工厂；新增可选 `PlatformClipboard`/`PlatformIme` 接口与 `ViewSession` 访问器；`FakePlatformDriver` 增加内存剪贴板/IME 替身。
- 平台层：`f_view` 各 `Platform*.cj` 实现剪贴板/IME（按平台能力降级）；`f_view_wasm` JS 胶水增加 composition/剪贴板事件与文本输入。
- 不引入新的仓颉模块（仍在 `f_ui`/`f_view_core`/`f_view`/`f_view_wasm` 内）；新增外部依赖仅 `charset4cj`（中心仓 `1.0.5`，用于字符集编解码）；不修改根 `cjpm.toml` 聚合依赖。
