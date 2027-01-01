# designing-and-building-gui 版本历史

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
