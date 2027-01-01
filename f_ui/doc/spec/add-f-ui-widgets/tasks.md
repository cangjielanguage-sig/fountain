# Tasks: add-f-ui-widgets

## 1. 基础与内核扩展
- [x] 1.2 `f_ui.text.TextEdit`：UTF-8 rune 边界、选区规范化、替换/前后删除；纯函数测试。
- [x] 1.3 `KeyEvent.text` 字段与 `f_view_core.normalizeKey` 透传。
- [x] 1.4 `f_ui.animation.Anim`：`EasingKind`（含 CubicBezier 求解）、`TransitionSpec`、`SpringSpec`、`MotionTokens`、`applyEasing`/`lerpFloat`。
- [x] 1.5 样式/主题扩展：`Modifier.transition`、`Theme.motion`/`withMotion`、`StateStyle` radius/opacity/shadow、`TextStyleToken.italic`；覆盖顺序 主题→角色→状态→局部→动画。
- [x] 1.6 接入 `charset4cj`（`"cangjie_tpc::charset4cj" = "1.0.5"`）与 `f_ui.text.TextCodec`（默认 UTF-8、GBK/Shift_JIS 往返、非法字节/未知字符集）。
- [x] 1.7 `WidgetKind`/`Control` 扩展：输入/图片/滚动/集合/导航/浮层/拖拽控件种类与字段（`Animated` 包装未实现，见延后项）。

## 2. 输入控件与文本编辑
- [x] 2.1 TextField 编辑内核：value/caret/anchor/preedit、字符输入、Backspace/Delete、方向/Home/End、Shift 扩选、Ctrl/Cmd+A 全选、maxLength、onChange 仅变更触发。
- [x] 2.3 TextArea：多行绘制、Enter 换行、rows 高度。
- [x] 2.4 Checkbox/Switch：绘制、点击与 Space/Enter 切换、disabled 不回调、语义 checked。
- [x] 2.5 Slider：轨道/滑块绘制、点击定位、拖动、键盘步进、范围钳制/step、disabled。
- [x] 2.6 TextField password/readOnly/placeholder/onSubmit 与 Tab 焦点链。
- [x] 2.7 剪贴板：Ctrl/Cmd+A/C/X/V、只读策略、无服务降级计数与诊断、按控件 `charset` 编解码字节往返（UTF-8/GBK）。
- [x] 2.8 IME：预编辑显示与测量、提交写回、取消、焦点切换 startIme/stopIme/updateImeCursor。

## 3. 图片与滚动集合
- [x] 3.1 Image：Contain/Cover/Fill/NoFit 绘制、空位图占位、alt 语义。
- [x] 3.2 ScrollView：ScrollController、偏移钳制、裁剪绘制、键盘 PageUp/PageDown/Home/End。
- [x] 3.3 List：可见行切片绘制、选择、上下/PageUp/PageDown、scrollController。
- [x] 3.4 TableView：表头、列宽均分、可见行绘制、选择、list/table 语义。

## 4. 导航控件
- [x] 4.1 Tabs：tab bar、选中指示与内容、点击与左右键切换。
- [x] 4.2 Tree：展开/折叠、可见行展开、选择、方向键导航、tree 语义。
- [x] 4.3 Accordion：标题栏、展开/折叠回调、内容绘制。
- [x] 4.4 BladeView：BladeItem 水平排布、点击打开/关闭、`AutoCollapseCountThreshold` 超阈值自动折叠最早面板（<=0 不折叠）。
- [x] 4.5 导航控件焦点链回归。

## 5. 浮层控件
- [x] 5.2 Dialog：受控打开、标题/消息绘制、点击/Esc/Enter 关闭、模态禁止拖拽、dialog 语义。
- [x] 5.3 Menu：受控打开、菜单项绘制、点击选择、Esc/Enter 关闭、menu 语义。
- [x] 5.4 Tooltip：受控显示提示文本与 tooltip 语义。

## 6. 动画运行时
- [x] 6.1 节点属性过渡（opacity/background/borderColor/radius），中途改目标从当前插值继续，收敛后清除覆盖。
- [x] 6.2 按需帧调度：活动动画推进，收敛后停帧（空闲不重绘），`dispose`/节点移除清理动画。
- [x] 6.3 `reduceMotion`：跳过过渡直接到达最终状态，动态开启立即结束进行中的动画。
- [x] 6.4 控件默认过渡：Dialog/Menu/Tooltip 打开淡入（theme.motion.fast）；其他控件经 `Modifier.transition`。
- [x] 6.5 动画帧与空闲停帧基准（`ui-transition-frame-16ms` 预算 8ms、settled 后 paints 不增长）。

## 7. 拖拽
- [x] 7.1 Draggable/DropTarget：阈值（默认 4vp）、悬停目标高亮、accepts 过滤、释放 onDrop/onDragEnd、Esc 取消。
- [x] 7.2 拖拽浮层预览（半透明 payload 标签，不参与布局）与模态层限制。
- [x] 7.3 拖拽与平铺容器基础协同（浮层坐标/点击抑制/模态拦截）；ScrollView/List 拖拽协同归入延后项。

## 8. 平台服务
- [x] 8.1 `f_view_core`：`PlatformClipboard`/`PlatformIme`、IME 事件种类与工厂、`UiInput.pushIme`、`ViewSession` 服务探测与注入、`FakePlatformDriver` 内存剪贴板/IME 记录；19/19 测试通过。
- [x] 8.2 `f_ui` 编辑控件接入剪贴板（含字符集与无服务降级）。
- [x] 8.3 `f_ui` IME 接入（预编辑/提交/取消/焦点生命周期）。
- [x] 8.4 Linux：`PlatformClipboard` 进程内缓存与 `supportsClipboard=true`；`supportsIme=false`（无 PlatformIme）；WSL 实跑剪贴板往返与编辑控件冒烟。
- [x] 8.5 Windows：剪贴板（`FountainClipboard` 自定义格式）与 `WM_IME_*` + imm32 组合串（`-limm32`）；本机实跑剪贴板往返、能力位与 `win32ImeKind` 映射测试。
- [x] 8.6 wasm：`WasmHost.readClipboardBytes/writeClipboardBytes`、`MemoryWasmHost` 剪贴板、`WasmPlatformDriver` 实现 `PlatformClipboard`/`PlatformIme`、`WasmEventCodec.ime*`、JS 胶水 composition/Clipboard 模板；原生测试与 cjcj `wasm32-js` 编译通过。
- [x] 8.7 Apple：macOS/iOS 经 `fv_macos_clipboard_*`/`fv_ios_clipboard_*` 薄桥实现剪贴板与 `PlatformIme` 记录；watchOS 能力位 false 且不实现服务；测试用例齐全（目标机编译）。
- [x] 8.8 Android/Harmony：`NativePlatformDriver` 实现 `PlatformClipboard`/`PlatformIme`（缓存 + 光标记录 + 能力位），测试用例齐全；Android 官方 nightly SDK/STDX/NDK 编译与 `--no-run` 测试编译通过；HarmonyOS 编译仍缺官方 SDK/STDX（延后）。

## 9. 集成验证与基准
- [x] 9.1 总览冒烟测试：同时渲染全部新控件 + Canvas/渐变/省略文本（`OverviewAndServicesBenchTest`）。
- [x] 9.2 回归：WSL `f_ui` 72/72、`f_view_core` 19/19、`f_view` 9/9、`f_view_wasm` 4/4、`f_font` 24/24、`f_gfx` 47/47；Windows `f_view` 8/8；Android `cjpm build` 与 `cjpm test --no-run` 成功；wasm 原生测试 + cjcj 编译成功。
- [x] 9.3 基准：`ui-transition-frame-16ms`（预算 8ms）与 `ui-style-color-toggle`（预算 4ms）通过；既有 `UiBenchTest` 通过；settled 后空闲帧零重绘、颜色切换不触发重排（layouts 不变）。
- [x] 9.4 `openspec validate add-f-ui-widgets --strict` 与 verify 报告（`f_ui/doc/verify-add-f-ui-widgets.md`）。
- [x] 9.5 提交、推送、`openspec archive add-f-ui-widgets` 与规格副本更新（`f_ui/doc/spec/add-f-ui-widgets/`）。

## 10. 文档与技能
- [x] 10.1 更新 `f_ui`/`f_view`/`f_view_wasm` 与根 README（中英）：控件清单、样式/动画/服务 API、验证矩阵与限制。
- [x] 10.2 技能 `designing-and-building-gui` 升至 1.5.0（`SKILL.md`、`VERSION.txt`、`CHANGELOG.md`、`references/fountain-gui.md`），通过 `quick_validate.py` 与 `release_engine.py`。
- [x] 10.3 同步 `f_ui/doc/spec/add-f-ui-widgets/` 副本；`openspec validate add-f-ui-widgets --strict` 通过。
- [x] 10.4 按仓库交付流程提交、推送；`opsx:verify` 写 `f_ui/doc/verify-add-f-ui-widgets.md`；归档并覆盖规格副本。

## 11. 样式与主题扩展
- [x] 11.1 `ColorCodec.parse`（#RGB/#RRGGBB/#RRGGBBAA/命名色）与 `Modifier.foreground/background/border` 任意颜色覆盖；各控件文本前景色接入。
- [x] 11.2 `Modifier.font(...)` 字体样式覆盖与 `TextStyleToken.italic`，参与测量/绘制/样式比较。
- [x] 11.3 每边盒模型（`paddingEach`/`padding(Insets)`/`marginEach`/`margin`/`borderSide`）、渐变、背景图、裁剪、`textAlign`、`textOverflow`（Ellipsis 单行省略）；测试覆盖布局/像素/测量。
- [x] 11.4 `Theme.motion`/`withMotion`、`StateStyle` 扩展与覆盖优先级测试。
- [x] 11.5 样式基准（颜色切换不触发重排、重建计数符合预期）与空闲零重绘记录。

## 后续工作（不在本次交付，供后续变更承接）
- 文本编辑鼠标点选/拖选、跨行选区、TextArea 多行光标几何与 rows 自动扩高。
- 独立 overlay 根/z 序/焦点陷阱、Menu 锚定与视口翻转、Tooltip 延迟显示。
- 滚动条绘制、滚轮接入、触控拖动、ListView 真正 10k 项虚拟化与滚动基准。
- Accordion/BladeView/Tabs/List/Table 默认内部过渡动画。
- CSS 变换（translate/scale/rotate）、径向渐变、每边边框圆角、`Animated` 包装。
- Linux X11 跨应用 CLIPBOARD 选择协议、HarmonyOS 官方 SDK/STDX 编译验证、Android/wasm/Apple 设备与浏览器运行验收。
