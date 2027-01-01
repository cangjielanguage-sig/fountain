# designing-and-building-gui 版本历史

## v1.10.2（2027-01-01）

### 进度条与单选框控件

- `f_ui` 新增 `ProgressBar`（确定/不定模式、标签与百分比、`role=progressbar`）、`Radio`（`role=radio`，点击与 Space/Enter 选中且不可取消）与 `RadioGroup`/`RadioOption` 受控单选组；控件总览界面 `f_gui_showcase` 同步展示。
- 测试 115→118：新增 `ProgressRadioTest`（进度条像素/夹取/语义/不可聚焦、RadioGroup 点击与键盘选择、禁用态）。
## v1.10.1（2027-01-01）

### HarmonyOS aarch64 交叉构建接入 DevEco Native sysroot

- 各 GUI 模块 `cjpm.toml` 的 `[target.aarch64-linux-ohos]` 增加 `-B/-L "${CANGJIE_OHOS_SYSROOT}/usr/lib/aarch64-linux-ohos" --sysroot "${CANGJIE_OHOS_SYSROOT}"`；`f_view` 新增 ohos 目标并链 `-lnative_window -lnative_buffer`。
- 环境变量 `CANGJIE_OHOS_SYSROOT`、`DEVECO_OH_NATIVE_HOME`、`DEVECO_CANGJIE_HOME`；WSL 实测 `cjpm build --target aarch64-linux-ohos` 与 `cjpm test --target aarch64-linux-ohos --no-run` 通过（aarch64 ELF）；设备运行未验证。

## v1.10.0（2027-01-01）

### 规格边界与平台后端：CSS 补齐、GPOS/UAX#9、Windows WGL、Linux AT-SPI、wasm CSP

- `f_ui`：`@keyframes`/`animation-*` 解析与 `sampleKeyframes`/`sampleAnimation`、`:has()`、`@font-face`、`vw/vh/vmin/vmax/rem/em/%`、`::before/::after`、`:empty/:only-child/:nth-last-child()`、属性 `*=`/`|=`（109→115 用例）。
- `f_font`：GSUB ScriptList 语言系统选择与竖排 `vert`、GPOS `kern`（type 2 format 1/2 与 type 9 扩展）、UAX#9 弱类型/NSM/括号配对/隔离（30→36 用例）。
- `f_gfx`：Windows WGL/OpenGL 版 `EglGlesRenderer`（`opengl-wgl`），Windows cjcj 52/52（含硬件像素对照）。
- `f_view`：Linux `AtspiBridge`（libdbus-1 动态绑定，Properties/Accessible/Component/Ping/Introspect/Announcement）与 `NativePlatformDriver` 接入（11→13 用例，`dbus-run-session`）。
- `f_view_wasm`：`cspHint`/`describeEnvironment`/`explainClipboardError`、`csp_server.py`/`csp_blocked.html`/`csp_ok.html`/`csp_verify.py`；WSL/Windows 自测 24/24+5/5+36/36+截图 10/10+CSP 6/6。
- 跨端回归：Android `cjpm build`/`cjpm test --no-run` 通过、wasm cjcj 构建通过；WSL f_ui 115、f_font 36、f_gfx 52、f_view_core 21、f_view 13、f_view_wasm 5。

## v1.9.3（2027-01-01）

### wasm 产品化：热字体/剪贴板双向/DOM IME/快照回归与基准

- 运行期字体 `loadFontBytes`（`fview_js_load_font`+`ViewSession.registerFont`+`UiApp.refreshTextLayout`）、navigator 剪贴板双向异步桥与拒绝回退、`demo/index.html` 可见演示页、`browser_app` 34 项（DOM IME/滚轮列表/RGBA 快照 SHA-256/首帧与点击帧基准）；`f_ui` 109/109、`f_view_core` 21/21、WSL/Windows Chrome 34/34。

## v1.9.2（2027-01-01）

### wasm 字体加载与剪贴板读取入口

- `references/fountain-gui.md`：「wasm 应用入口」补充 `fview_register_font/fview_font_count`（`app.registerFont`/`options.fonts`，init 前注册）、`fview_js_clip_read` 长度前缀缓冲（`app.setClipboard/getClipboard`、Ctrl+V 粘贴）；`browser_app` 增至 17 项（字形像素与粘贴断言）。
- `SKILL.md`：版本号同步 1.9.2。
- 验证：WSL/Windows Chrome 自测 24/24 + 5/5 + 17/17；`quick_validate.py`/`release_engine.py` 通过。


## v1.9.1（2027-01-01）

### wasm 应用入口与浏览器运行时

- `references/fountain-gui.md`：新增「wasm 应用入口（add-f-view-wasm-entry）」：`build_wasm.sh` 临时并入 `wasm_adapter`、`[target.wasm32-js] link-option="--import-undefined"`、`WasmEntry.cj` `@C` 导出 `fview_init/frame/pointer/wheel/resize/key/ime*/focus/close/shutdown`、`js/fview_wasm_runtime.js` WASI 垫片 + env 回调 + 胶水/Canvas 对接；无头 Chromium 自测新增 `browser_app`（WSL/Windows 均 14/14），总计 24/24 + 5/5 + 14/14。
- `SKILL.md`：版本号同步 1.9.1。
- 验证：WSL cjcj 构建成功、原生 `f_view_wasm` 5/5、浏览器自测 24/24 + 5/5 + 14/14；`quick_validate.py`/`release_engine.py` 通过。


## v1.9.0（2027-01-01）

### 原生补齐：CSS 引擎扩展、复杂文本、EGL/GLES3 与 WebGPU、平台无障碍原生桥

- `references/fountain-gui.md`：新增「原生补齐（add-gui-native-completion）」章节：CSS `@media/@supports/@layer/calc/选择器列表/HSL/继承` 与三处解析器修复；f_font GSUB FeatureList/type1+type4、UAX#9 显式嵌入/覆盖 Bidi、`vhea/vmtx` 与竖排旋转；f_gfx 真实三角化批次、`GpuBatchRasterizer`、`EglGlesRenderer`（EGL+GLES3，WSL Mesa 实测）与 `WebGpuEncoder`/WebGPU JS 绑定；平台无障碍原生桥（wasm DOM ARIA、Windows `NotifyWinEvent`、Linux X11 属性、Apple 垫片）；`SessionOptions.preferGpu`；测试增至 f_ui 109、f_font 30、f_gfx 52、f_view_core 21、f_view Linux 11/Windows 9、f_view_wasm 5。保留边界：CSS 非全集、Bidi/GSUB 非完整规范、无 Vulkan/Metal/D3D、Linux 为 X11 属性而非 AT-SPI、Apple 仅代码、HarmonyOS 缺 sysroot。
- `SKILL.md`：版本号同步 1.9.0。
- 验证：WSL 本机 `f_ui` 109/109、`f_font` 30/30、`f_gfx` 52/52、`f_view_core` 21/21、`f_view` Linux 11/11；Windows 9/9；`f_view_wasm` 5/5；Android 构建与测试编译通过、wasm cjcj 构建成功；`quick_validate.py`/`release_engine.py` 通过。


## v1.8.0（2027-01-01）

### 完整性扩展：输入视口、浮层栈、拖拽惯性、圆角、多类型 Animated、复杂文本、CSS/RTL/宏/无障碍/GPU 编码

- `references/fountain-gui.md`：新增「完整性扩展（add-gui-completeness）」章节：TextField/TextArea 视口滚动与密码选区、`Tooltip(target,...)` 包装 + 淡入 + `Modifier.zIndex` 多浮层栈、拖拽四边自动滚动/加速/惯性与 ScrollView 横向滚动、百分比/椭圆圆角与逐角过渡、`AnimatedColor/Transform/Size`+弹簧+`ui-animated-frame-16ms`、StyleSheet 解析器/RTL/`@Widget` 宏、f_font GSUB 连字/简化 Bidi/竖排、`PlatformAccessibility` 会话同步与各驱动对齐、`GpuCommandEncoder` 批编码；同时列明剩余边界（CSS 子集、简化 Bidi/竖排、CPU 渲染后端、内存无障碍实现、HarmonyOS 未编译）。
- `SKILL.md`：版本号同步 1.8.0。
- 验证：`f_ui` 106/106、`f_font` 27/27、`f_gfx` 50/50、`f_view_core` 20/20、`f_view` Linux 10/10/Windows 8/8、`f_view_wasm` 4/4、Android 构建与测试编译、wasm cjcj 构建；`quick_validate.py` 与 `release_engine.py` 通过。


## v1.7.0（2027-01-01）

### 收尾细化：变换命中、字形文本、Tooltip hover、自动滚动、每边圆角与 Animated

- `references/fountain-gui.md`：修正旧“命中仍用未变换几何/8vp 近似”描述，新增「收尾细化（add-f-ui-final-polish）」章节：逆矩阵命中、基于 `TextMeasurer` 的字形行盒/光标/选区与 `caretRectOf`、`Tooltip(hover=true)` 自动探测状态机、拖拽边缘 4~8vp/步自动滚动与事件前同步布局、`Modifier.borderRadiusEach` 四角路径与 CSS clamp、`Animated` 标量插值/续接/`reduceMotion`/停帧；列出剩余限制。
- `SKILL.md`：版本号同步 1.7.0；控件清单补充 Tooltip hover 与滚动自动滚动。
- 验证：`f_ui` 94/94、`f_gfx` 49/49、`f_font` 24/24、`f_view_core` 19/19、`f_view` Linux/Windows、`f_view_wasm` 4/4 及 Android/wasm 编译复验（见 `f_ui/doc/verify-add-f-ui-final-polish.md`）；`quick_validate.py` 与 `release_engine.py` 通过。


## v1.6.1（2027-01-01）

### 变换组、跨行文本与浮层细化

- `references/fountain-gui.md`：补充 `f_gfx` 仿射变换组 `transformGroup`（离屏+逆变换双线性合成）、`Modifier.transform`（中心支点 translate/scale/rotate，命中仍用原几何）、TextArea 跨行选区/上下键行导航、Menu 锚定与溢出翻转、Tooltip 延迟显示与按下隐藏。
- `SKILL.md`：版本号同步 1.6.1。
- 验证：`f_gfx` 49/49、`f_ui` 82/82 及回归通过（见 `f_ui/doc/verify-add-f-gfx-transform.md`）。


## v1.6.0（2027-01-01）

### 适配平台层 f_view / f_view_wasm 与交互细化

- `references/fountain-gui.md`：新增「平台层与真机验收（f_view / f_view_wasm）」章节：条件编译 `@When[...]` 映射与 `cfg.toml`/`--cfg`（watchOS）、cjpm source-sets 带 `organization` 的上游缺陷与最小复现、FFI 与薄垫片边界（X11/Win32/ANativeWindow/OHNativeWindow/AppKit/UIKit/WatchKit）、cjcj 0.0.9 工具链（WSL 三 Linux 包 + stdx wasm、Windows 两 zip + UCRT `libwinpthread` 与 `libgdi32.a`）、Linux/Windows 实窗口实测（10/10、8/8 含 X11 跨应用 CLIPBOARD 协议与 Win32 剪贴板/WM_IME）、Android nightly SDK/NDK 编译与 `--no-run` 测试编译、wasm 原生测试 4/4 与 cjcj `wasm32-js` 编译、HarmonyOS 缺 sysroot 阻塞记录、Apple 仅代码+测试口径、平台性能预算、已验证/未验证声明；补充交互细化（鼠标选区、滚轮/滚动条/10k List 基准、overlay 模态遮罩/焦点陷阱/归还、Menu 键盘与外部点击、径向渐变、控件微过渡、X11 CLIPBOARD 选择协议）。
- `SKILL.md`：资源清单补充平台层与模态验收；版本号同步 1.6.0。
- 验证：`quick_validate.py` 与 `release_engine.py` 通过；平台与交互细化测试（`f_ui` 78/78、`f_view_core` 19/19、`f_view` Linux 10/10 与 Windows 8/8、`f_view_wasm` 4/4）与交叉编译记录见 `f_ui/doc/verify-add-f-ui-refinement.md`、`f_view/doc/verify-add-f-view.md`。


## v1.5.0（2027-01-01）

### 适配 f_ui 控件与运行能力（add-f-ui-widgets）

- `references/fountain-gui.md`：新增「控件与运行能力（add-f-ui-widgets）」章节，覆盖输入/图片/滚动集合/导航/浮层/拖拽控件清单与交互、样式与主题扩展（`ColorCodec`、任意颜色/字体、每边盒模型、渐变/背景图/裁剪/文本对齐与省略、状态样式、`Theme.motion`、覆盖顺序）、动画运行时（节点过渡、按需帧调度、`reduceMotion`、确定性时钟与 `resolvedStyleOf`）、文本编辑与字符集（`charset4cj`/`TextCodec`，Ctrl/Cmd+A/C/X/V）、IME 与剪贴板服务接口（`ClipboardService`/`ImeService`、`PlatformEvent.ime*`、`ViewSession` 探测注入）、平台实现矩阵（Linux 缓存/Windows 真实剪贴板+imm32/Android 编译/wasm 宿主/Apple 薄桥/watchOS 降级）、测试与基准口径（72/19/9/8/4 等）、以及未交付项清单（鼠标选区、独立 overlay、滚动条/滚轮、变换/径向渐变等）。
- `SKILL.md`：资源清单补充控件与运行能力；版本号同步 1.5.0。
- 验证：`quick_validate.py` 与 `release_engine.py` 通过；实现以 `f_ui` 72/72、`f_view_core` 19/19、`f_view` Linux 9/9 与 Windows 8/8、`f_view_wasm` 4/4、Android 交叉编译/测试编译、wasm cjcj 编译为证据，未实测项（Apple 目标机、HarmonyOS 编译、设备/浏览器运行）明确标注。


## v1.4.0（2027-01-01）

### 适配 f_view_core 平台无关宿主核心

- `references/fountain-gui.md`：里程碑表新增「平台宿主核心 `f_view_core`（已实现）」；新增「平台宿主接入（f_view_core）」章节：`PlatformDriver` 契约与线程/主线程/位图所有权约束、`PlatformEvent` 与指针 DPR/键名归一化、`InputQueue` 合并与容量、`ViewSession` 帧流程与按需呈现/度量同步/`UiApp.setEnvironment`、`FakePlatformDriver` 无窗口事件回放与 `SessionStats` 验收、后续 `f_view` 七端/source-set/薄层与 `f_view_wasm` 驱动职责、`f_view.sys` 能力扩展点、性能预算与「真实窗口未验证」的交付口径；后续接入点补充 `f_view_core` 状态。
- `SKILL.md`：阶段 4 fountain 路线与资源清单加入 `f_view_core` 的 `ViewSession`/`FakePlatformDriver` 宿主循环验证；版本号同步 1.4.0。
- RED 基线（改造前）：技能中无 `f_view_core` 任何内容，无法指导平台驱动切口、事件归一化/队列、会话帧循环、度量同步与假平台验收；GREEN：新增章节后 `f_view_core` 在里程碑表、能力速查、平台宿主接入与验收/限制均有落点，`quick_validate.py` 与 `release_engine.py` 校验通过。

## v1.3.0（2027-01-01）

### 适配 f_ui 声明式 UI 内核

- `references/fountain-gui.md`：里程碑表把 `f_ui` 标为「已实现（阶段 2 内核）」并列出响应式/绑定/布局/主题样式/协调/事件焦点/语义树/诊断；新增「声明式界面与布局（f_ui）」章节：视图函数与控件集（含本期没有 `@Widget` 宏与 `Vp(...)` 构造说明）、状态与帧生命周期、约束与 Flex/Stack/Grid、断点与安全区、自适应验收矩阵（320/768/1024/1440 × DPR × 字号）、主题与 Modifier/状态优先级、玻璃映射与 `reduceTransparency` 回退、交互态零重建验收、事件派发与焦点/键盘、语义树与 `UiStats` 诊断、性能预算（增量/悬停/冷挂载）以及本期限制（无文本编辑/IME、浮层/动画、滚动/虚拟化、CSS/RTL、平台无障碍桥接）。
- `SKILL.md`：阶段 4 fountain 路线与资源清单加入 `f_ui` 的 `UiApp`/`Widget`/`Theme`/`Modifier`/信号与语义树验收；版本号同步 1.3.0。
- RED 基线（改造前）：`references/fountain-gui.md` 仅将 `f_ui` 列为"后续"占位并只在接入点一句话提及，没有任何声明式控件、布局/断点、主题/Modifier、事件焦点、语义树或性能/验收指导；GREEN：新增章节后 `f_ui` 在里程碑表、职责边界、能力速查、验收矩阵与后续接入均有落点，`quick_validate.py` 与 `release_engine.py` 校验通过。

## v1.2.0（2027-01-01）

### 适配 f_font 字体与文本内核

- `references/fountain-gui.md`：里程碑表把 `f_font` 标为已实现并列出能力（TrueType `glyf`/`cmap` 4·12/`hmtx`/`kern`、注册与回退、基础整形、贪心断行与简化 CJK 禁则、解析覆盖率栅格化与缓存、`TextRun` 组装）；新增「文字与字体（f_font）」章节：`TextEngine` 入口、`TextStyle` 与 `fp` 换算、`ParagraphLayout` 驱动尺寸、断行与禁则、回退与缺失字形、字体限制（仅 `glyf`、无 CFF/OTF/TTC/WOFF、无复杂整形/Bidi/竖排、`name` 表不解析）、性能预算与诊断、文本快照验收方法；更新职责边界与后续接入说明。
- `SKILL.md`：阶段 4 fountain 路线与资源清单加入 `f_font` 文本度量/断行/组装；版本号同步 1.2.0。
- RED 基线（改造前）：`references/fountain-gui.md` 中 `f_font` 仅列为"后续"占位，无任何 API、文本度量/断行/CJK 禁则、缺失字形或验收指导；GREEN：新增章节后 `f_font` 在里程碑表、职责边界、能力速查与验收路径均有落点，`quick_validate.py` 与 `release_engine.py` 校验通过。

## v1.1.0（2027-01-01）

### 适配 fountain（仓颉）GUI 与 f_gfx 渲染内核

- 新增 `references/fountain-gui.md`：fountain 图形模块分层与里程碑（`f_gfx` → `f_font` → `f_ui` → `f_view` / `f_view_wasm`）；性能第一优先、仓颉原生、尽量不用 C/C++ 的硬约束；`f_gfx` 能力到设计 token 的映射（单位、颜色、画刷、阴影、九宫格、3D、PNG）；液态玻璃 CPU 磨砂子集、降级标记、`Off` / `opaqueFallback` 回退与可读性约定；用 headless 像素截图 + 对比度 + `RenderStats` + `-O2` 基准替代浏览器实测的验证路径；后续 `f_ui` / `f_view` 接入点。
- `SKILL.md`：适用场景与「何时使用」加入 fountain（仓颉 / `f_gfx`）界面；阶段 4 增加 fountain 项目路线；阶段 6 补充无浏览器时的 headless 像素证据要求；随包资源登记新参考文档。
- RED 基线（改造前）：技能内除安装说明外没有任何 `fountain` / `f_gfx` / 仓颉 GUI 内容，无法指导 f_gfx 能力使用、玻璃降级与像素验收；GREEN：新增参考后 SKILL.md 在适用场景、实现、验证与资源清单四处引用，`quick_validate.py` 与 `release_engine.py` 校验通过。

## v1.0.0（2027-01-01）

### 初始版本

- 合并并综合了以下界面相关技能的最佳实践：`frontend-design`（美学方向与反 AI 套路）、`ui-ux-pro-max`（设计系统先行、优先级规则与交付前清单）、`design-to-code-workflows`（Figma / 截图 / 自定义布局转代码与 MCP 工具降级）、`design-critique`（设计评审框架）、`design-handoff`（交接规范）、`design-system`（审计 / 文档 / 扩展）、`accessibility-review`（WCAG 2.1 AA 审计）、`ux-copy`（微文案）、`agent-browser` / `playwright-cli`（浏览器实测）、`data-visualization` / 交互式仪表盘构建（图表选型与仪表盘）以及 `mini-program-development`（小程序的平台规范衔接）。
- 定义 0–7 共八个阶段的工作流与每阶段门禁：需求与验收 → 方向与设计系统 → 结构与设计评审 → 交接规范 → 实现 → 审计 → 浏览器验证 → 交付。
- 随包 7 份参考文档、4 份产出物模板，以及零依赖的 WCAG 对比度检查脚本 `scripts/contrast_check.py`（单组检测、TSV 批量、`--suggest` 可达标颜色建议、`--json`）。
- 明确工具缺失时的降级路线：不依赖且不伪造设计转换 MCP 工具调用；无浏览器自动化时如实声明未实测。
