# designing-and-building-gui 版本历史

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
