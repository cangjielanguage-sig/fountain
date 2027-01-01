# 设计到代码：路线、工具与框架

阶段 4 实现时查阅。把设计系统 / 设计稿 / 截图变成可运行、可维护的组件代码。

## 1. 先选路线

| 输入 | 首选路线 | 降级路线（工具不可用时） |
| --- | --- | --- |
| 已有项目与组件库 | 沿用现有组件、样式方案、目录结构与请求封装，只增量新增 | —— |
| Figma 设计 | MCP 工具 `parse_figma` → `generate_component` 生成骨架，再对齐到项目组件与 token | 按 Figma 的图层结构与样式人工映射为项目组件，不依赖工具 |
| 截图 / 设计稿图片 | MCP 工具 `analyze_screenshot` → `generate_component` | 目测提取结构、层级、颜色、间距，用设计 token 重建 |
| 无设计稿 | 先完成阶段 1–3（设计系统 + 结构 + 交接规范），再编码 | —— |

**工具红线**：本技能的流程不绑定 MCP 工具。当前会话的工具列表里有对应工具才调用；没有就明确按降级路线做，**绝不编造工具调用或伪造解析结果**。环境里同时存在 `ui-ux-pro-max` 插件的检索能力时可以借用其风格 / 配色 / 字体思路，但产物仍要落成当前项目的 `design-system/MASTER.md`。

## 2. MCP 工具（可用时）

以下工具由 `design-converter` MCP 服务器提供；属性和返回以当前会话的实际工具 schema 为准。

### 2.1 `parse_figma`

输入 Figma「Copy as JSON」导出的 JSON 与目标 `framework`（`react` | `svelte` | `vue`，默认 `react`）。返回：`framework`、`components`（名称 / 类型 / 尺寸）、`colors`、`typography`（family / size / weight）。用于提取结构与设计变量，**颜色和字体提取是简化的**，需人工补全为 token。

### 2.2 `analyze_screenshot`

输入截图路径 `imagePath` 与 `framework`。返回 `framework` 与 `layout`（容器 / 子元素结构）。截图分析精度不如 Figma JSON，结果只当骨架。

### 2.3 `generate_component`

输入 `layout`（`type`、`children`、可选 `styles`）、`framework`、`includeA11y`（默认 `true`）。返回 `code`、`framework`、`a11yCompliant`。生成的代码是起点，必须补充业务逻辑、状态、真实样式与测试。

## 3. Figma 导出建议（让转换可用的前提）

推荐：图层 / Frame 命名清晰；使用 Auto Layout；定义颜色与文本样式；组件化（避免整个页面扁平化）；一个组件或一个页面一段导出。

避免：过度嵌套图层；未命名元素；全用绝对定位（不利于响应式）；把文字栅格化为位图。

故障排查：解析失败先确认是从 Figma「Copy as JSON」复制的完整 JSON、不是 Figma API 响应或截图；太大了就按组件拆分导出。截图不准则提高分辨率（建议 1920×1080 以上）、只截一个组件或页面、补清晰边界。

## 4. 框架选择与约定

| 框架 | 适用场景 | 落地注意 |
| --- | --- | --- |
| React | 企业级应用、生态依赖多、团队熟悉 JSX、需要 TypeScript | 函数式组件 + Hooks；样式用 CSS Modules / Tailwind / CSS-in-JS 其中之一并保持项目现状；注意 memo / lazy 与 waterfall |
| Vue | 渐进式接入、团队熟悉模板语法、需要官方路由与状态管理 | Composition API + `<script setup>`；单文件组件三段分离 |
| Svelte | 性能敏感、想减小包体、中小型项目 | 单文件组件、响应式声明、runes（新版）或 stores |
| 原生 HTML/CSS/JS | 单页营销页、静态文档、零构建交付 | 语义化 HTML + CSS 变量；脚本保持无依赖或极少依赖 |

- 已有项目一律跟随工程现状，不混入第二套样式体系。
- TypeScript 优先于 JS（如项目支持）；生成代码后补全类型。
- 状态管理、请求封装、路由等复用项目已有方案，不为一个页面新造一套。

## 5. 生成后的必做优化

1. **样式对齐 token**：将生成代码里的色值 / 间距 / 圆角替换为设计系统 token；补亮 / 暗主题。
2. **补齐交互**：hover / focus / active / disabled / loading / error / empty 状态、表单校验、异步按钮禁用、键盘交互。
3. **响应式**：用 flex / grid 重写绝对定位；`grid-template-columns: repeat(auto-fit, minmax(250px, 1fr))` 等自适应模式；在 375 / 768 / 1024 / 1440 验证无溢出。
4. **无障碍**：语义标签（`button`、`nav`、`main`、`label`）、ARIA、键盘可达、可见 focus、对比度达标。
5. **性能**：图片用现代格式并懒加载；预留异步内容高度避免跳动；列表大量数据时分页 / 虚拟化；避免不必要的重渲染。
6. **健壮性**：错误与空数据处理、加载态、长文本截断与换行规则。
7. **验证**：按 `references/verification.md` 实测；必要时补组件测试。

## 6. 设计令牌提取与整理

从 Figma 解析结果或现有样式里提取 `colors` 与 `typography` 后，按语义归类写入 `design-system/MASTER.md`（如 `primary`、`surface`、`text-muted`），不要直接罗列原始色值列表。重复出现 3 次以上的取值才值得升为 token；一次性特例用局部样式并注明原因。

## 7. 常见问题

| 症状 | 原因与处理 |
| --- | --- |
| 生成的代码样式不可维护 | 生成器只给基础结构；按第 5 节转成项目组件与 token |
| 布局在移动端塌掉 | 生成了绝对定位或固定宽度；改为 flow / grid 布局 |
| 转换后无障碍不达标 | 生成结果是基础级别；按 `references/accessibility.md` 逐项补全 |
| 截图分析结果与实际差异大 | 截图分辨率低 / 元素过多；单组件重截或改用 Figma JSON |
| 无法解析 Figma | 不是 Figma「Copy as JSON」的导出格式；从 Figma 重新复制，按组件拆分 |
| 工具不存在 | 走第 1 节降级路线，并如实注明未使用自动转换 |
