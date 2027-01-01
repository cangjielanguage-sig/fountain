# add-f-ui-widgets 实施进度

## 已完成（2027-01-01）

- 1.2 `f_ui/src/text/TextEdit.cj`：UTF-8 rune 边界、选区规范化、替换/前后删除（中文/emoji 边界测试）。
- 1.3 `KeyEvent.text` 与 `f_view_core.normalizeKey` 透传。
- 1.4 `f_ui/src/animation/Anim.cj`：EasingKind（含 CubicBezier 求解）、TransitionSpec、SpringSpec、MotionTokens、applyEasing/lerpFloat。
- 1.6 `charset4cj`（`"cangjie_tpc::charset4cj" = "1.0.5"`）依赖与 `f_ui/src/text/TextCodec.cj`（默认 UTF-8、GBK/Shift_JIS 往返、非法字节/未知字符集测试）。

## 进行中（已部分实现但任务未勾选）

- 1.1 `WidgetKind` 已增加 TextField/TextArea/Checkbox/Switch/Slider 与 `Widget.control`；其余控件（Image/ScrollView/List/TableView/Tabs/Tree/Accordion/BladeView/Dialog/Menu/Tooltip/Draggable/DropTarget/Animated）待加。
- 2.1–2.6 输入控件初版：`widgets/Controls.cj` 工厂 + `UiApp` 命中/焦点/键盘/绘制/语义；支持 TextField/TextArea 输入、Backspace/Delete、左右/Home/End、Enter 提交/换行、密码掩码、只读、maxLength；Checkbox/Switch 点击与 Space/Enter；Slider 点击/拖动/方向键/Home/End；已有 `Inputs_test.cj` 4 个测试。未完成 Shift 扩选/鼠标选区/IME/剪贴板/多行布局完整实现。
- `f_ui` 全量 `cjpm test`：42/42 通过。

## 未开始

- 任务 1.5、3.x、4.x、5.x、6.x 运行时、7.x、8.x 平台服务、9.x 基准/回归、10.x 文档技能与收尾。当前改动未提交。

## 2027-01-01 继续（导航/图片初版）

- 新增 `f_ui/src/widgets/Navigation.cj`：`Image`/`ImageFit`（`None` 因与 `Option.None` 解析冲突改名 `NoFit`）、`Tabs`/`TabItem`、`Accordion`/`AccordionSection`、`BladeView`/`BladeItem`。
- UiApp 接入：测量/绘制/焦点/语义/点击与方向键；Tabs 点击与左右键切换；Accordion 点击展开/折叠回调；BladeView 水平 BladeItem、点击打开/关闭、`autoCollapseCountThreshold` 超阈值自动折叠最早打开面板；Image 绘制（contain/cover/fill）。
- `Navigation_test.cj` 覆盖 Tabs/Accordion/BladeView 阈值与 Image；`f_ui` 全量测试 46/46 通过。

## 2027-01-01 继续（Tree 初版）

- 新增 `TreeNode`/`Tree` 工厂与 `Control.itemParents`；UiApp 接入展平可见行、绘制、展开/折叠/选择点击与 `tree` 语义；`Navigation_test` 增加 `TreeTest`，`f_ui` 全量 47/47 通过。

## 2027-01-01 继续（ScrollView 初版）

- 新增 `ScrollController`/`ScrollView`（`Collections.cj`），UiApp 接入子内容偏移布局、裁剪绘制、控制器滚动与 PageUp/PageDown/Home/End 键盘处理（键盘路径待进一步排查测试）；`f_ui` 全量测试通过。

## 2027-01-01 继续（List/TableView 初版）

- 新增 `ListItem`/`List`/`TableView` 工厂与 `Control.cells`；UiApp 接入虚拟可见行绘制、选择点击、上下/PageUp/PageDown、list/table 语义；`ListTableTest` 通过，`f_ui` 全量 49/49 通过。

## 2027-01-01 继续（浮层初版）

- 新增 `Dialog`/`MenuItem`/`Menu`/`Tooltip` 工厂、`Control.isOpen`/`onDismiss`；UiApp 接入受控测量/绘制/点击/Esc-Enter 关闭与语义；`OverlayBasicTest` 通过，`f_ui` 全量 50/50 通过。当前为内联受控绘制，独立 overlay 层/模态遮罩/焦点陷阱待后续。

## 2027-01-01 拖拽初版

- 新增 `DragEvent`/`Draggable`/`DropTarget`（`widgets/DragDrop.cj`）与 `Control` 拖拽字段（payload、阈值 4vp、onDragStart/onDragEnd/accepts/onDrop）。
- UiApp 接入：Down 记录候选、Move 超阈值开始拖拽（清除按压抑制点击）、经过可接受 DropTarget 悬停高亮、Up 放置并回调（onDrop 收到 DragEvent、onDragEnd(placed)）、Esc 取消；`Draggable`/`DropTarget` 单子布局与语义。
- `DragDropTest` 覆盖阈值内不拖拽与超阈值放置；`f_ui` 全量 51/51 通过。未完成：拖拽浮层预览、模态层穿透限制、ScrollView/List 协同与拖拽基准。

## 2027-01-01 拖拽预览与模态限制

- UiApp 增加拖拽浮层预览（paintDragPreview，半透明圆角 payload 标签，不参与布局）与模态限制（存在打开的 Dialog 时禁止拖拽候选与 DropTarget 命中）；f_ui 全量 51/51 通过。
- OpenSpec 新增 `f-ui/style` 规格（任意颜色/字体、CSS 级表现力、覆盖优先级）与任务 11.1–11.5。

## 2027-01-01 样式与主题扩展（11.1/11.2 初版）

- `Theme.TextStyleToken` 增加 `italic` 字段（并纳入 UiApp 样式比较/签名）。
- `Style.cj`：`ModifierOpKind` 增加 `Foreground`/`Font`；`Modifier.foreground(color)`、`Modifier.font(family,size,weight,italic,lineHeight,letterSpacing)`；`ModifierOp` 增加字体字段；`resolveStyle` 覆盖顺序改为主题→角色→状态→局部 Modifier（局部背景/前景/字体覆盖状态，修复状态边框宽度保留）；新增 `ColorCodec.parse`（#RGB/#RRGGBB/#RRGGBBAA/命名色，非法抛 `UiException`）。
- 新增 `StyleColorFontTest` 覆盖十六进制/命名色解析、foreground/font 解析；更新旧样式优先级测试；`f_ui` 全量 52/52 通过。
- 未完成：任意颜色在各控件/布局实际绘制路径的全面接入（输入控件仍部分使用主题色）、CSS 级表现（渐变/变换/裁剪/文本省略/状态样式扩展等 11.3/11.4/11.5）。

## 2027-01-01 继续（渐变背景）

- `Modifier.backgroundGradient(colors)` 多色横向线性渐变（少于 2 色抛错）；`ResolvedStyle.gradient`，局部纯色 background 清除渐变；UiApp 以 Brush.linear/GradientStop 绘制；`GradientStyleTest` 通过，f_ui 全量 53/53 通过。
- 输入控件绘制路径接入 `res.foreground` 局部前景色覆盖。

## 2027-01-01 继续（背景图/裁剪）

- `Modifier.backgroundImage(bitmap)` 与 `Modifier.clip()`：背景图绘制与子节点裁剪；`BoxStyleTest` 通过，f_ui 全量 54/54 通过。

## 2027-01-01 继续（主题动效 token）

- `Theme.motion: MotionTokens` 与 `withMotion`；animation 改用 `AnimationException` 解除 layout→theme→animation 循环依赖；`ThemeMotionTest` 通过，f_ui 全量 55/55 通过。

## 2027-01-01 继续（文本对齐）

- `TextAlign`（Start/Center/End）与 `Modifier.textAlign`；UiApp 文本/按钮按内容宽度偏移；`TextAlignStyleTest` 通过，f_ui 全量 56/56 通过。

## 2027-01-01 状态样式扩展

- `StateStyle` 增加 radius/opacity/shadow 并在 applyState 生效；`StateStyleExtTest` 通过，f_ui 全量 57/57 通过。


## 2027-01-01 收尾（盒模型/省略/动画运行时/服务/文档）

- 每边盒模型：`Modifier.paddingEach`/`padding(Insets)`/`marginEach`/`margin`/`borderSide`；`ModifierLayout` 增加四边 padding/margin 字段；UiApp 布局与文本绘制按四边偏移、Row/Column 计入子项 margin、单边边框按边绘制；`BoxModelTest` 4 例通过。
- 文本省略：`TextOverflow.Ellipsis` 单行探测 + 逐 rune 回退 + "…" 重测量；`UiApp.textResultOf(path)` 检查接口；测试用真实测试字体覆盖。
- 动画运行时：`AnimTrack`、`UiApp.setClockMs/advanceClockMs/isAnimating/resolvedStyleOf`、`Modifier.transition`、节点属性过渡与中途改向、Dialog/Menu/Tooltip 打开淡入、`reduceMotion`、空闲停帧、销毁清理；`AnimRuntimeTest` 5 例通过。
- 服务：`f_ui.services.ClipboardService/ImeService`、`ClipboardText` 静态编解码便捷方法；`UiOptions.clipboard/ime`；`ImeEvent` 与 `UiApp.dispatchIme`；编辑控件选区/剪贴板/Ctrl+C/X/V/字符集/IME；`Services_test` 4 例通过；`UiApp` 测试合计 72/72。
- `f_view_core`：`PlatformClipboard`/`PlatformIme`、IME 事件与队列、`ViewSession` 探测注入、`FakePlatformDriver` 服务；`Services_test` 3 例，合计 19/19。
- 平台：Linux 剪贴板缓存 + e2e；Windows 剪贴板 + WM_IME_* + imm32，e2e 通过；wasm 宿主剪贴板/IME + cjcj `wasm32-js` 编译通过；Android/Harmony 服务缓存与 IME 记录（Android nightly 编译/测试编译通过）；Apple 垫片剪贴板桥 + 测试用例（目标机编译）；watchOS 能力位 false。
- 基准/总览：`OverviewAndServicesBenchTest`（全控件总览 + `ui-transition-frame-16ms` 8ms 预算 + `ui-style-color-toggle` 4ms 预算 + 空闲零重绘断言）通过。
- 回归：WSL `f_ui` 72、`f_view_core` 19、`f_view` 9、`f_view_wasm` 4、`f_font` 24、`f_gfx` 47 全通过；Windows `f_view` 8/8；Android build + test --no-run 成功；wasm cjcj 编译成功。


## 2027-01-01 续（add-f-ui-refinement）

- 鼠标选区：TextField/TextArea 点击定位 + 拖动选区；`handlePointer` Move 调用 `dispatchControlPointer`。
- 滚轮/滚动条：`WheelEvent`/`dispatchWheel`、Session 转发、`arrangeScrollView` 接入布局、无控制器滚动、滚动条绘制、`ui-list-10k-scroll-frame` 基准。
- 浮层：overlay 绘制通道、Dialog 模态遮罩/背景拦截/焦点陷阱/焦点归还/`content` 子控件、Menu 键盘与外部点击关闭、Esc 关闭模态；既有 2 个测试按模态语义调整。
- 样式/动画：`Modifier.radialGradient`；控件状态变化触发重排与默认 opacity 微过渡（reduceMotion 跳过）。
- 测试：`f_ui` 78/78。文档见 `doc/verify-add-f-ui-refinement.md`、规格副本 `doc/spec/add-f-ui-refinement/`。
