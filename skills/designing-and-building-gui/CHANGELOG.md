# designing-and-building-gui 版本历史

## v1.0.0（2027-01-01）

### 初始版本

- 合并并综合了以下界面相关技能的最佳实践：`frontend-design`（美学方向与反 AI 套路）、`ui-ux-pro-max`（设计系统先行、优先级规则与交付前清单）、`design-to-code-workflows`（Figma / 截图 / 自定义布局转代码与 MCP 工具降级）、`design-critique`（设计评审框架）、`design-handoff`（交接规范）、`design-system`（审计 / 文档 / 扩展）、`accessibility-review`（WCAG 2.1 AA 审计）、`ux-copy`（微文案）、`agent-browser` / `playwright-cli`（浏览器实测）、`data-visualization` / 交互式仪表盘构建（图表选型与仪表盘）以及 `mini-program-development`（小程序的平台规范衔接）。
- 定义 0–7 共八个阶段的工作流与每阶段门禁：需求与验收 → 方向与设计系统 → 结构与设计评审 → 交接规范 → 实现 → 审计 → 浏览器验证 → 交付。
- 随包 7 份参考文档、4 份产出物模板，以及零依赖的 WCAG 对比度检查脚本 `scripts/contrast_check.py`（单组检测、TSV 批量、`--suggest` 可达标颜色建议、`--json`）。
- 明确工具缺失时的降级路线：不依赖且不伪造设计转换 MCP 工具调用；无浏览器自动化时如实声明未实测。
