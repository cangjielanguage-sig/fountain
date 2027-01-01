# Design: 控件与交互补全（add-f-ui-widgets）

## Context

- 总纲：`docs/图形界面库设计.md` §6.2（布局/虚拟化）、§6.4（事件/焦点）、§6.5（文本编辑与 IME）、§6.6（浮层与动画）、§7（控件与绑定）、§8.5（f_view.sys 系统能力）、§11 阶段 4。
- 现状：`f_ui` 仅有 Text/Button/基础布局/Canvas/Listener、主题与 Modifier、保留式协调器和焦点/语义树；`f_view_core` 有 `PlatformDriver`（无剪贴板/IME 接口）、`PlatformEvent`（无 IME 事件）；`f_view` 已实现 Linux/Windows 真实驱动、Android 编译、Apple 代码+用例；`f_view_wasm` 已有驱动与 JS 胶水模板。
- 约束：纯仓颉（零三方依赖）；不破坏既有 `PlatformDriver`/既有控件/既有测试；保持 wasm 可编译子集；每个行为 TDD（先 RED 再实现）；新增 `.cj` 带 Apache-2.0 头；性能优先（虚拟化、按需帧、复用缓冲）。

## Goals / Non-Goals

**Goals**

1. 补齐用户清单控件：TextField/TextArea、Checkbox、Switch、Slider、ScrollView、List、TableView、Image、Dialog、Menu、Tooltip、Tabs、Tree、Accordion、BladeView。
2. 文本编辑内核：光标/选区/键盘编辑/鼠标选区/IME 预编辑/剪贴板复制剪切粘贴。
3. 动画与过渡：Easing/Spring/Transition、属性插值、按需帧、reduceMotion。
4. 拖拽：Draggable/DropTarget、阈值、捕获、目标命中与浮层反馈。
5. 平台服务：可选 `PlatformClipboard`/`PlatformIme` 接口、IME 事件、各平台实现/降级与 wasm JS 胶水扩展。
6. 测试与基准：所有新能力单测/联调/实机冒烟；List 10k 虚拟化、滚动/动画/输入帧预算；既有模块不回归；文档与技能更新。

**Non-Goals（本期）**

- 富文本编辑（样式跨度、内联图片、表格）、多光标、撤销/重做栈（列后续，接口预留 command 入口）。
- 系统跨窗文件拖放（f_view.sys，阶段 5）；仅做控件级拖拽。
- 完整 Unicode 复杂文字整形（沿用 f_font 的 BasicShaper 与简化 CJK 禁则）；不引入 HarfBuzz。
- 动画片段/多轨道混合/关键帧轨道（阶段 5.6）；仅基础过渡与弹簧。
- 完整无障碍桥接（仅语义节点与焦点/键盘可达性）。
- 原生系统菜单/托盘/多窗口。

## 样式与主题扩展（HTML+CSS+JS 级表现力）

- 任意颜色：`Modifier.foreground(Color)` / `Modifier.background(Color)` / `Modifier.border(width, Color)` / `Modifier.shadow(...)` 对所有控件和布局生效；新增 `Color.parse("#RRGGBB"|"#RRGGBBAA")` 与命名色表；`ResolvedStyle` 增加前景/背景/边框/阴影/字体/渐变/变换/裁剪字段；局部指定优先于状态样式与主题。
- 任意字体：`Modifier.font(family, sizeFp, weight, italic, lineHeight, letterSpacing)` 生成/覆盖 `TextStyleToken`；影响测量、断行、绘制；未指定回退主题排版；缺失族按现有回退链并记 `MissingFont` 诊断。
- CSS 级表现：扩展 `Modifier` 与方法：`margin`、`padding` 每边、`backgroundGradient(linear/radial)`、`borderEach`、`transform(translate/scale/rotate)`、`clip`、`overflow`、`textAlign`、`textOverflow`、`backgroundImage`、`stroke`、`boxShadow`、状态样式（hover/press/focus/disabled）；`Theme` 增加颜色方案/自定义 token/`MotionTokens`；`Canvas` 保留完整 2D 编程能力。
- 覆盖顺序：主题 token → 角色 → 状态 → 局部 Modifier → 动画瞬时值（唯一）。
- 性能：局部颜色/字体变化只重绘相关节点（paintSignature/layoutSignature 纳入关键字段），字体变化才重测文本；基准验证不回归。

## 字符集（charset4cj）

- 依赖：`f_ui/cjpm.toml` 的 `[dependencies]` 增加 `charset4cj = "1.0.5"`（中心仓，仓库 `Cangjie-TPC/charset4cj`，最新标签 `v1.0.5`；本地参考源 `/d/docs/work/cangjie/projects/charset4cj`）。接入前先跑最小用例确认与 cjc 1.3.0 在 Linux/Windows/Android/wasm 目标兼容。
- 封装：`f_ui.text.TextCodec`：`encodeText(text: String, charset!: Charset = Charsets.UTF8): Array<Byte>`、`decodeText(bytes: Array<Byte>, charset!: Charset = Charsets.UTF8): String`、`charsetForName(name: String): Option<Charset>`；复用 `charset.newEncoder().encode` / `charset.newDecoder().decode`，失败包装为 `UiException(InvalidArgument/DecodeFailed)`；`Charsets.forName` 查表支持 `UTF-8`、`UTF-16`/`UTF-16BE`/`UTF-16LE`、`UTF-32*`、`GBK`、`GB18030`、`BIG5`、`EUC-KR`、`EUC-JP`、`Shift_JIS`、`ISO-2022-JP`、单字节字符集；**BOM 自动识别/写入不在 charset4cj 能力内**，默认按原样读写，应用可自行处理 BOM。
- 集成：`TextField`/`TextArea` 可选 `charset!: Charset = Charsets.UTF8`，用于剪贴板字节与外部字节负载的编解码；`PlatformClipboard` 提供字节接口（`readBytes`/`writeBytes`）并由 `f_ui` 按控件 charset 解码；平台文本默认 UTF-8（Windows 剪贴板 Unicode 文本按 UTF-16 转换后以 UTF-8 暴露为 bytes 或经 `TextCodec` 约定）；wasm JS 胶水输入/输出统一 UTF-8 字节，剪贴板/组合输入文本按 UTF-8 传输。

## 架构与目录

```text
f_ui/src/
  widgets/Widgets.cj        # 既有 Widget/WidgetKind，扩展新 kind
  widgets/Inputs.cj         # TextField/TextArea/Checkbox/Switch/Slider 工厂与数据结构
  widgets/Collections.cj    # ScrollView/List/TableView/Image
  widgets/Navigation.cj     # Tabs/Tree/Accordion/BladeView（BladeItem 水平刀片、阈值自动折叠）
  widgets/Overlays.cj       # Dialog/Menu/Tooltip 描述与结果
  widgets/DragDrop.cj       # Draggable/DropTarget/DragEvent
  animation/Anim.cj         # Easing/SpringSpec/TransitionSpec/AnimationState
  text/TextEdit.cj          # 编辑状态（光标/选区/预编辑）、按键/鼠标/IME/剪贴板命令
  text/TextCodec.cj         # charset4cj 编解码封装（默认 UTF-8）
  runtime/UiApp.cj          # 协调、布局/虚拟化、绘制、命中、焦点陷阱、浮层、动画帧、拖拽
  style/Style.cj            # opacity/transform/transition 字段与解析
  theme/Theme.cj            # 新角色样式（input/checkbox/switch/slider/tab/tree/table/dialog/menu/tooltip）与 MotionTokens
f_view_core/src/
  events/Events.cj          # PlatformEventKind + ImePreedit/ImeCommit/ImeCancel
  platform/Platform.cj      # PlatformClipboard/PlatformIme 可选接口；FakePlatformDriver 内存替身
  session/Session.cj        # 暴露 services 探测；IME 事件派发
f_view/src/Platform*.cj     # 各平台实现 PlatformClipboard/PlatformIme（按能力）
f_view_wasm/src/WasmDriver.cj, WasmBridge.cj, js/f_view_wasm.js  # wasm 服务与 composition
```

- 不改 `f_ui` 对外导入路径：新控件从 `fountain::f_ui.widgets.*` 导出（与现有 `Text/Button` 同包），动画/编辑类型从对应子包导出并在 `f_ui.cj` 门面重导出（如现有门面风格）。
- 控件仍是不可变声明式值（`Widget(kind, key, modifier, ...)`）；交互态/滚动/编辑/动画状态保留在 `Node` 或独立控制器（`ScrollController`），不提供 `widget.setText` 命令式路径。
- `UiApp` 管线顺序：事件 → 焦点/编辑/拖拽/激活 → 重建（仅结构变化）→ 布局（含滚动/虚拟化/浮层测量）→ 绘制（含过渡插值/浮层/拖拽层）→ 帧调度。

## 决策

### D1. 控件 API 与语义
- `TextField(value, onChange, onSubmit, placeholder, readOnly, maxLength, password, charset, modifier, key)`：单行；`charset` 默认 `Charsets.UTF8`（经 `charset4cj`）；`onChange` 最大值（提交按键与失焦不重复触发相同值）；`TextArea(value, onChange, placeholder, rows, readOnly, maxLength, submitShortcut, modifier, key)`：多行，Enter 插入 `\n`，默认 Ctrl/Cmd+Enter 触发 `onSubmit`。
- `Checkbox(checked, label, onChange, enabled, modifier, key)`、`Switch(checked, onChange, enabled, label, modifier, key)`、`Slider(value, min, max, step, onChange, enabled, label, modifier, key)`。`step=0` 表示连续；拖动按像素到值线性映射；键盘 ←/→（或 ↑/↓）按 step（默认 (max-min)/10）步进。
- `Image(bitmap, fit, alt, modifier, key)`；`ImageFit` 四值；空位图/空 bitmap 占位并暴露 alt 语义。
- `ScrollView(axis, controller, child, onScroll, modifier, key)`：`ScrollAxis.Vertical/Horizontal/Both`；`ScrollController` 暴露 `offset()`、`scrollTo(offset)`、`scrollToIndex(index)`、`maxOffset()`；视口裁剪子内容与滚动条。
- `List<T>(items, key, itemBuilder, estimatedItemHeight, selectedKey, onSelect, controller, modifier)`：垂直虚拟化，菜单/列表统一视口裁剪与可见项物化；变高首版按估计高 + 实测缓存，支持稳定 key 保滚动位置。
- `TableView(columns, rows, rowHeight, selectedKey, onSelect, controller, modifier)`：`TableColumn(key, title, widthVp, align)`、`TableRow(key, cells: Array<Widget>)`；表头固定、行虚拟化、行选择，列宽支持固定/弹性（最后列填满）。
- `Tabs(items, selectedKey, onSelect, orientation, modifier, key)`：`TabItem(key, title, content: Widget)`；只布局/绘制选中内容；方向键切换。
- `TreeNode(key, label, children, icon?, expanded?)` 树由 `Tree(nodes, expandedKeys, selectedKey, onToggle, onSelect, controller)` 驱动；可见行 = 展开节点的前序展开序列，虚拟化复用 List 内核。
- `Accordion(sections, expandedKeys, onToggle, allowMultiple, modifier, key)`；`AccordionSection(key, title, content)`。
- `BladeView`（对齐微软 Windows Community Toolkit BladeView，灵感来自 Azure 门户）：`BladeItem(key, header, content, isOpen, widthVp?)` 为水平排列的刀片面板；`BladeView(items, autoCollapseCountThreshold, onOpen, onClose, onActiveChange, modifier, key)` 管理打开/关闭与激活；点击刀片标题展开该刀片（逐层深入），可同时展开多个并在水平方向滚动；当打开数超过 `autoCollapseCountThreshold`（>0）时自动折叠最早打开的刀片（onClose 通知）直至不超过阈值；阈值 `<=0` 表示不自动折叠；刀片标题栏支持展开/折叠/关闭图标或点击区域，键盘左右可在刀片标题间移动、Enter/Space 切换，Esc 可关闭当前刀片（可选）。与 `Accordion` 的差异：水平排布、层级导航与阈值自动折叠。
- 浮层使用受控状态：`Dialog(open, title, content, actions, onClose)`、`Menu(open, trigger, items, onSelect, onOpenChange)`、`Tooltip(message, child, delayMs, placement)`。浮层由 `UiApp` 的 overlay 根维护，独立 z 序、裁剪与命中；`Dialog` 模态拦截背景事件并焦点陷阱；关闭归还焦点给打开前节点（由 `UiApp` 记录 opener）。
- `Menu` 项：`MenuItem(key, label, enabled, shortcutText)`；键盘 Up/Down/Home/End/Enter/Esc；菜单锚定 trigger 边界，自动左右/上下翻转避免越界。
- `Tooltip` 内部计时由帧时钟驱动（不 sleep），hover/focus 进入延迟，移出/失焦/按下立即隐藏；贴近视口边缘翻转/钳制。

### D2. 文本编辑内核（`f_ui.text.TextEdit`）与字符集（`charset4cj`）
- 状态：`value: String`（受控于 Widget 传值，Node 保存 `localDraft` 与 `composing`/`preedit`）、`anchor`/`caret`（UTF-8 字节偏移，落在 rune 边界）、`preedit: Option<Preedit>`。
- 工具函数：`prevRuneBoundary(text,offset)`/`nextRuneBoundary`（跳过 continuation 字节与 UTF-8 多字节）、`selectionRange`、`replaceRange`、`moveCaret(ctrl: Bool)`（Ctrl+←/→ 按词边界可选简化：空白分组）。
- 输入：字符输入来自平台 KeyDown text 字段（已有 KeyEvent 无 text？`PlatformEvent` 有 text，`f_ui.events.KeyEvent` 目前没有 text；扩展 `KeyEvent` 增加 `text: String` 或把 IME/字符提交经 `UiInput` 文本事件送入；设计选定：扩展 `KeyEvent` 增加 `text` 字段（默认空，保持旧调用兼容），`normalizeKey` 透传 `PlatformEvent.text`）。
- 键处理：Backspace/Delete 删除选区或 rune；Enter 在 TextArea 插入 `\n`（提交快捷键交事件分发）；Tab 在单行字段按 Ctrl? 默认让焦点链移动，可配置 `captureTab: Bool`；Home/End；Ctrl/Cmd+A/C/X/V；Shift+移动扩选；鼠标点击经文本测量（`TextMeasurer`/`TextRunBuilder`）计算最近字节边界；拖动扩选，点击外部清选区。
- IME：`ImePreedit(text,cursorLen)` 仅当焦点在可编辑控件时保存并于光标处绘制（预编辑期间布局按「原文本前缀 + 预编辑 + 后缀」测量，不写值）；`ImeCommit` 用 text 替换选区/插入并 push `onChange`；`ImeCancel` 清预编辑。焦点变化/失焦时调用 `PlatformIme.stopIme()`，光标移动或布局后调用 `updateImeCursor`（物理像素矩形，来自单一布局真相）。
- 剪贴板：复制按控件 `charset` 编码选区文本后 `PlatformClipboard.writeBytes(bytes)`（默认 UTF-8）或回退内存剪贴板；粘贴 `readBytes()` 经 `TextCodec.decodeText(bytes, charset)`；密码控件复制按原文（备注：后续可改受保护策略）；只读允许复制不允许剪切/粘贴。
- 撤销/重做：本期不做栈；所有编辑通过单一 `TextEdit.apply(cmd)` 命令入口，为后续 undo 预留。

### D3. 动画/过渡
- `Easing` 枚举 + `CubicBezier` 求解（牛顿迭代 + 二分，clamp）；`SpringSpec(stiffness, damping)` 半隐式积分，收敛阈值进入 settled。
- `TransitionSpec(durationMs, easing)` + `Modifier.transition(spec)`；`Theme.motion: MotionTokens(fast 120ms / normal 200ms / slow 320ms, easing)`；`UiEnv.reduceMotion` 强制 duration=0/直接目标。
- Node 保存 `anim: NodeAnimation`（每属性 from/to/startMs/spec）；值变化时若属性在迁移列表则起新过渡（从当前插值值出发，支持中途改目标）；`UiApp.frame()` 用单调时钟（可注入测试 `Clock`/`env.nowMs`）推进所有活动动画；有活动动画时 `requestFrame`；全部收敛后停帧；布局依赖属性（宽高/偏移）过渡时标布局脏并按需重排，否则仅绘制脏。
- 控件默认过渡：Dialog/Menu/Tooltip 淡入 + 轻位移；Accordion/Tree 展开高度/箭头；Tabs 指示条；BladeView 侧滑/折叠；不满足 reduceMotion 时禁用。空/短过渡不阻塞首帧呈现。

### D4. 拖拽
- `DragState`：idle/pending/dragging/cancelled；按下记录起点，移动距离 ≥ `dragThresholdVp`（默认 4vp，Modifier/参数可配）进入 dragging；进入后捕获指针；移动坐标每次更新悬停目标（命中测试排除拖拽预览本身、受模态层限制）；释放：目标接受则 `DropTarget.onDrop(DragEvent(payload, x, y, targetKey))` + `onDragEnd(placed: true)`，否则 `onDragEnd(false)`；Esc/pointer cancel 取消。
- 拖拽预览：默认半透明绘制源控件位图（若无位图用色块/标签占位），或用户 `preview` 钨件；预览在 overlay 层绘制，不参与布局；拖拽期间抑制点击/长按/滚动冲突；`ScrollView` 内默认长按或从 `dragHandle` 开始（可选参数）。
- 事件顺序：Draggable 捕获 pointer，冒泡阶段 DropTarget 不重复触发；拖拽结束清 capture/hover。

### D5. 滚动与虚拟化内核
- 统一 `Viewport` 概念：`ScrollView`、`List`、`TableView`、`Tree`、`Dialog` 内容复用滚动偏移/裁剪/滚动条；`List`/`Table`/`Tree` 只构建视口内 + overscan 行（默认 2 行缓存），按 key 复用节点；滚动由滚轮/触控拖动/键盘 PageUp/PageDown/Home/End（聚焦时）与 `ScrollController` 命令驱动。
- 滚动偏移 clamp 到 `[0, max(0, content - viewport)]`；内容/尺寸变化后 clamp；`onScroll` 仅在偏移变化时回调。
- 首版变高行：按估计高布局可见项，实测后缓存高度并修正后续偏移/总高（避免整表重排）；固定行高路径 O(1) 定位，10k 列表构建/绘制仅可见项。

### D6. 平台服务扩展（向后兼容；字节文本经 charset4cj 默认 UTF-8 转换）
- `f_view_core`：
  - `public interface PlatformClipboard { func readBytes(): Option<Array<Byte>>; func writeBytes(bytes: Array<Byte>): Bool }`；`f_ui`/`f_view_core` 提供默认 UTF-8 的 `readText/writeText` 便捷封装。
  - `public interface PlatformIme { func startIme(cursorRect: Rect): Unit; func updateImeCursor(cursorRect: Rect): Unit; func stopIme(): Unit }`
  - `PlatformEventKind` 增加 `ImePreedit/ImeCommit/ImeCancel`；`PlatformEvent` 增加 `text` 复用 / `cursorLen` 字段与工厂 `imePreedit(text, cursorLen)`、`imeCommit(text)`、`imeCancel()`。
  - `ViewSession` 提供 `clipboard(): Option<PlatformClipboard>`、`ime(): Option<PlatformIme>`（探测 `driver as PlatformClipboard`/`as PlatformIme` 等价机制；Cangjie 用接口显式转换/模式匹配; 若当前语言不支持 `as` 接口探测，则用 `PlatformDriver` 的可选 getter 默认实现——实现时实测确定，接口默认方法若不支持则改抽象基类/扩展函数封装）；`FakePlatformDriver` 实现内存剪贴板与记录 IME 启停。
  - `PlatformInfo` 的 `supportsClipboard`/`supportsIme` 作为降级依据。
- 平台实现要点：
  - Linux X11：剪贴板用 CLIPBOARD + UTF8_STRING 的 `XConvertSelection`/`SelectionRequest` 事件处理与本地缓存；无请求方时写缓存；IME 若 XIM 可行做基础 forwarding（否则仅 key text，能力位 false 标降级）；测试用真实 X display 剪贴板往返冒烟 + 纯编码测试。
  - Windows：`OpenClipboard/EmptyClipboard/SetClipboardData(CF_UNICODETEXT)/GetClipboardData/CloseClipboard`；`WM_IME_STARTCOMPOSITION/COMPOSITION/ENDCOMPOSITION` + `ImmGetContext/ImmGetCompositionStringW`（winmm/imm32 链接，注意既有 `libgdi32` 与 cjcj 0.0.9 mingw 库有 imm32.lib? 需确认，若缺则动态加载或降级）；`WM_CHAR` 文本进 keyDown.text。
  - wasm：JS 胶水监听隐藏 `<input>/<textarea>` 的 `compositionstart/update/end`（或在 Canvas 上 focus 输入元素）并将 `ImePreedit/Commit` 经导出入口送入 `WasmBridge`；剪贴板用 `navigator.clipboard` async 结果缓存 + `document.execCommand('copy')` 回退，`WasmHost` 扩展 `clipboardRead/Write` 方法（MemoryWasmHost 内存实现）。
  - Apple：shim 增加 `fv_*_clipboard_read/write`（NSPasteboard/UIPasteboard）与 IME 宿主回调；watchOS `supportsClipboard=false`。
  - Android/HarmonyOS：通过宿主桥/JNI/NAPI 导出剪贴板与 IME 文本入口/事件（设备运行由用户，代码+编译用例）。
- 兼容性：既有驱动无需修改即可继续编译；未实现服务的驱动自动降级并计数诊断。

### D7. 主题与默认外观
- `Theme` 增加 `colors` 语义色（inputBg、inputBorder、inputFocus、placeholder、selection、overlayScrim、menuBg、dialogBg、tooltipBg、track、thumb 等）、`MotionTokens` 与 `RoleStyles` 新角色；保持 `Theme.light()/dark()` 默认值并允许 `withExtra` 扩展；所有新控件样式走 `Modifier` + 状态覆盖。
- 中英 README 记录控件 API 与示例；技能 `designing-and-building-gui` 升至 1.6.0 更新控件清单、交互与测试矩阵。

### D8. 被否决替代方案
- 在 `UiApp` 直接硬编码控件绘制分支散落各处：否决——统一 `Node` 状态/测量/绘制辅助与按 `WidgetKind` 派发，布局/编辑/虚拟化核心独立可测。
- 每个新控件一个文件/包：否决——按输入/集合/导航/浮层/拖拽/动画分组，控制文件数且便于共享状态类型；实际子包划分可微调但保持导出路径稳定。
- 把剪贴板/IME 做成 `PlatformDriver` 必选方法：否决——破坏所有已实现驱动与外部兼容；用可选接口+能力位。
- 通过外部依赖实现编辑/动画：否决——纯仓颉与 wasm 约束。

## 风险 / 权衡

- [范围大] → 按任务组分阶段 TDD，先核心状态/控件（输入/集合/导航）再浮层/动画/拖拽/IME/剪贴板/平台；每阶段测试保持绿。
- [IME 平台差异] → 核心事件与编辑语义统一测试；平台实现按可用度分级并如实标注（Linux XIM/Android/HarmonyOS/Apple 仅代码或用例，Windows/wasm 实测）。
- [虚拟化与变高列表性能] → 固定行高 O(1) 路径 + 实测缓存；10k 项基准；超预算先优化（二分前缀和/缓存）。
- [动画与布局抖动] → 仅绘制属性跑过渡；布局属性过渡需节流/标脏策略，默认控件过渡以绘制属性为主。
- [焦点陷阱/浮层交互复杂] → 统一 overlay 栈与焦点链测试（Tab 循环、Esc、点击外部、归还 opener）。
- [Windows imm32/剪贴板链接库] → 先验证 cjcj 0.0.9 mingw 是否提供 imm32/相关导入库；若缺则动态加载 `LoadLibraryW/GetProcAddress` 或降级纯文本输入并记录。
- [现有测试回归] → 每任务后跑 `f_ui`/`f_view_core`/`f_view` Linux+Windows 全量；性能预算以 `-O2` 实测。

## 迁移计划

无既有公开 API 破坏；新增控件/接口/字段并为 `KeyEvent` 与 `PlatformEvent` 增加可选字段（有默认值）。回滚按任务组提交点回退；文档与技能回退同步。

## 开放问题

- ~~`BladeView` 口径~~：已按用户确认对齐 Windows Community Toolkit BladeView（水平 BladeItem、逐层展开、`AutoCollapseCountThreshold` 自动折叠较早面板、水平滚动）。
- 文本范围单位：沿用设计总纲「窗口选区 UTF-16、正文范围 UTF-8」；本设计编辑内核统一内部用 UTF-8 字节偏移并在光标/选区与平台/UI 层转换时遵守总纲，是否需要在首版暴露 UTF-16 选区 API 待确认。
- `charset4cj` 依赖接入（中心仓 1.0.5）在 cjc 1.3.0 各目标（Linux/Windows/Android/wasm）的可用性需在任务 1.6 首次验证；若中心仓/目标不兼容则先停下报告证据。
- Linux X11 的 IME 范围（XIM 基础 vs 仅 key text 降级）、Android/HarmonyOS 设备侧桥接是否本期做到可安装示例。


## 后续与延后项（本次交付边界）

本次 `add-f-ui-widgets` 已交付并实测（`f_ui` 72/72、`f_view_core` 19/19、`f_view` Linux 9/9 与 Windows 8/8、`f_view_wasm` 4/4；Android 交叉编译与 wasm cjcj 编译通过）：

- 控件：TextField/TextArea/Checkbox/Switch/Slider/Image/Tabs/Tree/Accordion/BladeView（含 `AutoCollapseCountThreshold`）/ScrollView/List/TableView/Dialog/Menu/Tooltip/Draggable/DropTarget。
- 样式与主题：`ColorCodec.parse`、前景/背景/渐变/背景图/裁剪/文本对齐/文本省略/字体覆盖/每边 padding、margin、单边 border、状态样式扩展（radius/opacity/shadow）、`Modifier.transition`、`Theme.motion`。
- 动画运行时：节点 opacity/background/borderColor/radius 过渡、确定性时钟、Dialog/Menu/Tooltip 淡入、`reduceMotion`、空闲停帧与销毁清理。
- 服务：`ClipboardService`/`ImeService` 接口、IME 事件与输入队列、编辑控件剪贴板（Ctrl/Cmd+A/C/X/V、选区、maxLength、charset4cj 字节编解码与 GBK 往返）、IME 预编辑/提交/取消与焦点生命周期、Linux/Windows/wasm/Android/Harmony/Apple 平台实现或降级。

未纳入本次交付（后续工作）：

- 文本编辑的鼠标点选/拖选、跨行选区、TextArea 多行光标几何、TextArea 校验与 `rows` 自动扩高。
- 浮层独立 overlay 根/z 序/焦点陷阱：Dialog/Menu/Tooltip 仍为受控内联绘制与模态拖拽限制。
- 滚动条绘制、滚轮滚动接入 `UiApp`、触控拖动与 List/TableView 真正 10k 项虚拟化与滚动基准。
- Accordion/BladeView/Tabs/List/Table 的默认内部过渡（当前用 `Modifier.transition` 或瞬时切换）。
- CSS 变换（translate/scale/rotate）、径向渐变、每边边框圆角与 `Animated` 控件包装。
- Linux X11 跨应用 CLIPBOARD 选择协议、HarmonyOS 官方 SDK/STDX 编译验证（缺工具链）、Android/wasm/Apple 设备或浏览器运行。
