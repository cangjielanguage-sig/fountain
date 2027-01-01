# Tasks

> 严格 TDD：每个行为任务先写失败测试并确认 Red（断言失败/功能缺失，不是编译错误），再最小实现转 Green 后勾选。纯仓颉、零三方依赖；新增 `.cj` 带 Apache-2.0 头（年份 2027，放 `package` 前）；Linux 测试在 WSL（`source /mnt/d/docs/work/cangjie/cangjie.sh`）运行；Windows 用 cjcj 0.0.9 工具链（见 `f_view/doc/toolchain-0.0.9.md`）；Android 用官方 nightly SDK/STDX + NDK r27d（见 `f_view/doc/toolchain-nightly-android.md`）；wasm 原生测试 + WSL cjcj `wasm32-js` 编译；Apple 三端仅代码+用例。性能基准用 `-O2`。

## 1. 核心模型与基础工具

- [ ] 1.1 扩展 `WidgetKind` 与 `Widget` 字段（输入/图片/滚动/集合/导航/浮层/拖拽/动画包装），提供对应工厂函数；写 Widget 构造/字段默认值/key 与既有控件回归测试。验证：`f_ui` 既有 + 新增基础测试通过。
- [x] 1.2 新增 `f_ui.text.TextEdit` 工具：rune 边界偏移、选区规范化、插入/删除/替换、行首尾/词移动辅助；写纯函数测试（ASCII、中文、emoji、空串/越界）。验证：纯函数测试全绿。
- [x] 1.3 扩展 `f_ui.events.KeyEvent` 增加 `text: String`（默认空），`normalizeKey` 透传 `PlatformEvent.text`；`KeyKind` 保持兼容；写 `f_view_core` + `f_ui` 归一化测试。验证：既有事件测试 + 新测试通过。
- [x] 1.4 新增 `f_ui.animation.Anim`：`Easing`（含 CubicBezier 求解）、`SpringSpec`、`TransitionSpec`、`MotionTokens`、插值函数（Float64/Color/Insets/数值属性）；写缓动单调/边界/非法参数/弹簧收敛测试。验证：测试通过。
- [ ] 1.5 `f_ui.style` 增加 `opacity` 过渡来源/`transition` 字段与 `ResolvedStyle` 过渡规格解析；`Theme` 新增色彩/新角色/`MotionTokens` 默认值（light/dark）；写主题与 Modifier 解析测试。验证：通过。

- [x] 1.6 接入 `charset4cj`（`f_ui/cjpm.toml` 增加中心仓依赖 `charset4cj = "1.0.5"`），编写 `f_ui.text.TextCodec`（默认 `Charsets.UTF8`、`charsetForName`、encode/decode 错误包装）与 UTF-8/GBK/GB18030/BIG5/Shift_JIS 等往返、非法字节、未知字符集测试；验证 cjc 1.3.0 Linux/Windows 编译；记录版本与限制（BOM 未支持）。

## 2. 输入控件

- [ ] 2.1 `TextField` 编辑内核：Node 保存编辑状态（value/caret/anchor/preedit），字符输入、Backspace/Delete、方向/Home/End、Shift 扩选、Ctrl/Cmd+A、`maxLength`、`onChange` 去重；写运行时测试（输入/删除/扩选/受控值重渲染光标准确）。验证：测试通过。
- [ ] 2.2 `TextField` 鼠标交互：点击定位最近字符边界、拖动选区、失焦清选区/保持值；写几何测量测试（含中文/比例 dpr）。验证：测试通过。
- [ ] 2.3 `TextArea`：多行布局/绘制、Enter 换行、`rows` 高度/自动换行、提交快捷键、选区跨行；写多行编辑/选区/换行测试。验证：测试通过。
- [ ] 2.4 `Checkbox` / `Switch`：绘制（主题 token）、点击与 Space/Enter 切换、disabled 不回调、语义节点 role/checked；写交互与语义测试。验证：通过。
- [ ] 2.5 `Slider`：轨道/滑块绘制、点击定位、拖动（捕获）、键盘步进、范围钳制/step 对齐、disabled；写拖动/步进/边界测试。验证：通过。
- [ ] 2.6 `TextField.password/readOnly/placeholder/onSubmit` 与焦点切换行为、Tab 焦点链回归；写测试。验证：通过。

## 3. 图片与滚动/虚拟化集合

- [ ] 3.1 `Image`：`ImageFit` 四模式几何/裁剪绘制、空位图占位、语义 alt；写像素级测试（Contain/Cover/Fill/None）。验证：通过。
- [ ] 3.2 `ScrollView`：滚动偏移/裁剪/滚动条绘制、滚轮/键盘（PageUp/PageDown/Home/End）与触控拖动、`ScrollController.scrollTo/offset/maxOffset`；写滚动/裁剪/控制器测试。验证：通过。
- [ ] 3.3 `List` 虚拟化：固定 estimated height + 实测缓存、可见区 + overscan 只构建/布局/绘制可见项、稳定 key 复用、选择回调、`scrollToIndex`；写 10,000 项物化计数/滚动/选择测试。验证：通过。
- [ ] 3.4 `TableView`：列宽解析（固定/弹性）、固定表头、行虚拟化、行绘制/选择/键盘上下；写列布局/虚拟化/选择测试。验证：通过。
- [ ] 3.5 List/Table 滚动/虚拟化性能基准（10k 项布局/绘制/滚动帧、scrollToIndex），预算以既有 `f_view_core` 帧预算口径并记录；超预算优化。验证：达标或记录证据。

## 4. 导航与折叠控件

- [ ] 4.1 `Tabs`：tab bar 布局/绘制、选中内容切换、点击与方向键切换、语义 role=tab；写测试。验证：通过。
- [ ] 4.2 `Tree`：节点展开/折叠、visible 行投影、选择、键盘导航（上下/左右/Enter/Space）、虚拟化复用；写展开/折叠/选择/键盘/万节点可见行测试。验证：通过。
- [ ] 4.3 `Accordion`：标题栏渲染、单/多展开、动画高度可选、onToggle/onExpand；写单展开互斥/多展开/键盘测试。验证：通过。
- [ ] 4.4 `BladeView`（Windows Community Toolkit 语义）：`BladeItem` 水平排布/宽度与水平滚动、点击标题逐层展开、`AutoCollapseCountThreshold` 超过阈值自动折叠最早打开面板、展开/折叠/关闭回调、键盘左右/Enter/Esc 与焦点；写水平布局/逐层打开/阈值自动折叠（阈值 1/2、<=0 不折叠）/折叠关闭/滚动测试。验证：测试通过。
- [ ] 4.5 导航控件语义与焦点回归（Tab 顺序、方向键不越界、disabled）。

## 5. 浮层

- [ ] 5.1 Overlay 基础设施：`UiApp` overlay 根、z 序、独立裁剪/命中、父级布局不因浮层改变；写 overlay 绘制/命中/裁剪测试。验证：通过。
- [ ] 5.2 `Dialog`：模态遮罩、背景事件拦截、焦点陷阱（Tab/Shift+Tab 循环）、Esc/关闭回调、归还 opener 焦点、内容滚动；写焦点陷阱/归还/拦截测试。验证：通过。
- [ ] 5.3 `Menu`：锚定 trigger、项渲染（enabled/快捷键文本）、Up/Down/Home/End/Enter/Esc、外部点击关闭、视口边缘翻转、onSelect/onOpenChange；写键盘/外部关闭/翻转测试。验证：通过。
- [ ] 5.4 `Tooltip`：hover/focus 延迟显示（帧时钟）、移出/失焦/按下立即隐藏、边缘避让；写延迟/隐藏/避让测试。验证：通过。

## 6. 动画与过渡

- [ ] 6.1 Node 动画状态与时钟：在 `UiApp` 内推进属性过渡（opacity/背景/边框/圆角/glass/尺寸偏移），支持中途改目标与收敛；注入测试时钟；写插值/中途改向/收敛测试。验证：通过。
- [ ] 6.2 按需帧调度：活动动画 requestFrame、settled 后停帧、`dispose`/节点移除取消动画；写 paints 不增长/取消清理测试。验证：通过。
- [ ] 6.3 `reduceMotion`：环境开关下跳过/立即完成过渡并保持最终状态；写测试。验证：通过。
- [ ] 6.4 控件默认过渡：Dialog/Menu/Tooltip 淡入滑动、Accordion/BladeView 展开、Tabs 指示条、List/Table 选择；写默认过渡与 reduceMotion 测试。验证：通过。
- [ ] 6.5 动画与滚动/输入帧性能基准（200ms 过渡 60fps 等效推进、空闲 0 重绘），记录结果。

## 7. 拖拽

- [ ] 7.1 `Draggable`/`DropTarget` 控件与 `DragState`：阈值（4vp 可配）、捕获、悬停目标、accepts 过滤、释放 onDrop/onDragEnd、Esc 取消、清理；写阈值/放置/拒绝/取消测试。验证：通过。
- [ ] 7.2 拖拽浮层与预览：overlay 层绘制默认/自定义预览、不参与布局、模态限制与命中排除；写 overlay 坐标/模态/点击抑制测试。验证：通过。
- [ ] 7.3 拖拽与 ScrollView/List 协同（长按或拖拽把手启动、滚动抑制规则）与性能小基准；写协同测试。验证：通过。

## 8. 文本编辑: IME 与系统剪贴板

- [ ] 8.1 `f_view_core` 新增 `PlatformClipboard`/`PlatformIme` 接口、`PlatformEventKind.ImePreedit/ImeCommit/ImeCancel` 与工厂/字段、`ViewSession` 探测访问器、`FakePlatformDriver` 内存剪贴板与 IME 记录；写兼容/事件归一化/服务探测测试。验证：`f_view_core` 既有+新测试通过。
- [ ] 8.2 `f_ui` 编辑控件接入剪贴板：Ctrl/Cmd+C/X/V、只读/密码策略、无服务回退与诊断计数、按控件 `charset`（默认 UTF-8，经 `TextCodec`）编解码字节剪贴板；写复制/剪切/粘贴/只读/GBK 字符集往返测试（假驱动）。验证：通过。
- [ ] 8.3 `f_ui` IME：`KeyEvent.text` 输入、预编辑显示与测量、提交写回/取消、焦点切换 start/update/stop 回调与光标矩形上报；写预编辑/提交/取消/焦点迁移测试。验证：通过。
- [ ] 8.4 平台服务实现（Linux X11）：`PlatformLinux.cj` 实现 `PlatformClipboard`（CLIPBOARD/UTF8_STRING + 缓存/事件处理）与 `supportsClipboard=true`；IME 按能力基础实现或能力位降级；写 WSL 真实剪贴板往返测试 + 编辑控件冒烟。验证：Linux 测试通过并记录。
- [ ] 8.5 平台服务实现（Windows）：`PlatformWindows.cj` 实现剪贴板 API 与 `WM_CHAR`/`WM_IME_*`（imm32 或动态加载）与 IME 事件；写本机剪贴板往返/IME 映射测试；验证：Windows 测试通过或如实记录链接阻塞。
- [ ] 8.6 wasm 服务扩展：`WasmHost`/`MemoryWasmHost` 增加剪贴板读写；`WasmDriver`/`WasmBridge` 支持 IME 事件入口；`js/f_view_wasm.js` 增加隐藏输入 composition 与 Clipboard API/回退；写内存宿主与编码测试、cjcj wasm32-js 编译。验证：原生测试与编译通过。
- [ ] 8.7 Apple 三端服务：`shim/MacosAppKit.m`（NSPasteboard）、`IosUIKit.m`（UIPasteboard）、`WatchHost.swift`（无剪贴板能力位）与平台驱动 `PlatformMacOS/IOS/WatchOS.cj` 实现服务接口；写纯映射/能力位测试。验证：代码与用例齐全（目标机编译）。
- [ ] 8.8 Android/HarmonyOS 服务桥：`PlatformAndroid.cj`/`PlatformHarmony.cj` 留出剪贴板/IME 宿主桥接导出与能力位、测试用例；Android 用 nightly SDK/STDX/NDK 交叉编译驱动与测试（`--no-run`）。验证：编译记录成功；设备运行留用户。

## 9. 集成验证与性能

- [ ] 9.1 新增控件总览冒烟视图测试（同时渲染使用全部新控件的示例，快照/几何/语义检查）。
- [ ] 9.2 全量回归：WSL `f_ui`/`f_view_core`/`f_view`/`f_view_wasm` 测试；Windows `f_ui`/`f_view_core`/`f_view`；Android 交叉编译；wasm 原生测试+cjcj 编译；记录结果。
- [ ] 9.3 性能基准汇总：List/Table 10k 虚拟化、滚动帧、动画帧、文本输入/IME、拖拽帧；预算达标或记录优化证据。

## 10. 文档、技能与 OpenSpec 收尾

- [ ] 10.1 更新 `f_ui/README.md`/`README_en.md`（控件清单、API 示例、交互/IME/剪贴板/动画/拖拽/限制）；`f_view_core`/`f_view`/`f_view_wasm` README 中英补充服务接口与平台能力矩阵；根 README 中英控件能力说明。
- [ ] 10.2 技能 `designing-and-building-gui` 升至 1.6.0：控件目录/交互/IME/动画/拖拽/平台服务章节，更新 `SKILL.md`、`VERSION.txt`、`CHANGELOG.md`，通过 `quick_validate.py` 与 `release_engine.py`。
- [ ] 10.3 同步 `f_ui/doc/spec/add-f-ui-widgets/` 副本；`openspec validate add-f-ui-widgets --strict` 通过。
- [ ] 10.4 按仓库交付流程提交、推送；执行 `opsx:verify` 写 `f_ui/doc/verify-add-f-ui-widgets.md`，再 `openspec archive add-f-ui-widgets --yes --json` 并用最终版覆盖规格副本。

## 11. 样式与主题扩展（任意颜色/字体、CSS 级表现力）

- [ ] 11.1 `Color.parse`（#RGB/#RRGGBB/#RRGGBBAA、命名色）与 `Modifier.foreground/background/border/shadow` 任意颜色覆盖；写解析与各控件绘制测试。
- [ ] 11.2 `Modifier.font(family,sizeFp,weight,italic,lineHeight,letterSpacing)` 任意字体样式覆盖，影响测量/断行/绘制与 MissingFont 诊断；写测试。
- [ ] 11.3 CSS 级能力：每边 margin/padding/border、渐变背景、背景图、变换（平移/缩放/旋转）、裁剪/溢出、textAlign/省略、状态样式；写渲染/布局测试。
- [ ] 11.4 `Theme` 扩展颜色/字体/间距/圆角/阴影/动效 token 与覆盖优先级测试（主题→角色→状态→局部→过渡）。
- [ ] 11.5 样式性能基准（颜色/状态切换不触发重建/重排，标签缓存与 paintSignature 正确）；记录结果。

## Workflow follow-up

- 用户评审 proposal/design/specs/tasks 并确认（尤其 `BladeView` 口径与文本范围单位）后才进入 apply。
- 各阶段完成后更新任务勾选并汇报测试证据；遇到设计偏差先停下更新文档询问用户。
