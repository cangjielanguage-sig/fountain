# 浏览器验证与证据留存

阶段 6 使用。代码能编译不等于界面可用；必须用真实浏览器在目标视口下看、点、读 console。

## 1. 工具选择

| 需求 | 推荐工具 |
| --- | --- |
| 静态 HTML / 纯文本抓取 | WebFetch / curl（不要启动浏览器） |
| 需要 JS 渲染、点击、填表、截图、多步流程 | 浏览器自动化 CLI：优先 `agent-browser`，环境有 `playwright-cli` 时也可 |
| 项目已有端到端测试框架 | 直接用项目现有方案（Playwright / Cypress / Vitest+Testing Library） |

启动前先看项目脚本（如 `package.json` 的 `dev` / `start` / `build` 与 README），按工程既有方式启动；端口被占用时先确认是否已在运行，不重复拉起实例。

## 2. agent-browser 使用要点

- 第一步：`agent-browser open <url>`；需要时 `wait --load networkidle`（SPA 可能永不空闲，卡住就降级为 `wait --load load` 或直接 snapshot）。
- 交互前先 `snapshot`（或 `snapshot -i` 取可交互元素引用），按引用点击 / 输入，不瞎猜 CSS 选择器。
- 一个任务只用一个守护进程会话：中途不 `close`，最后**无论成败都在 finally 里 `close`**，避免僵尸 daemon 与残留 Chromium。
- 截图：`agent-browser screenshot <path>`（需要时加元素 / 全页选项，按 `--help` 为准）。
- 环境报错（daemon / Chromium / Node 崩溃）先跑 `node -e "console.log('ok')"` 验证 Node 可用，不要反复重试同一命令。安装用 agent-browser 自带通道，不与 `npx playwright install` 并行。

`playwright-cli` 或项目自带框架存在时同理：先 snapshot / 定位，再交互，截图，关闭。

## 3. 验证矩阵（必须覆盖）

| 维度 | 要求 |
| --- | --- |
| 视口 | 375、768、1024、1440 四个宽度逐一截图 |
| 主题 | 设计系统定义了亮 / 暗两套时，两套都要截图 |
| 状态 | hover、focus、active、disabled、loading、error、empty；有下拉 / 模态框 / 折叠面板的逐个展开 |
| 键盘 | Tab 顺序走完主流程，焦点可见；Enter / Space 触发按钮；Esc 关闭弹层；不出现焦点陷阱 |
| 表单 | 空提交、格式错误、成功提交三种路径；错误提示可见且与字段关联 |
| 缩放 | 浏览器 200% 缩放或 320px 窄屏无内容丢失、无横向滚动（复杂表格例外） |
| 动效 | 开启 `prefers-reduced-motion` 时关键动画不干扰；悬停不引发布局位移 |
| 控制台 / 网络 | 无未捕获异常、无 4xx/5xx 资源或接口错误（有意保留的说明原因） |
| 视觉一致性 | 对照 `design-system/MASTER.md` 与 `handoff-spec`：token、间距、圆角、字体、文案均一致 |

## 4. 证据留存

- 截图建议放 `artifacts/ui-verify/<page>-<width>-<theme>.png`，状态交互放 `<page>-<state>.png`（按项目惯例调整）。
- 交付摘要写明：覆盖了哪些视口 / 主题 / 状态、用什么工具跑的、截图路径、console 结论。
- 发现问题 → 修复 → **重跑截图确认**，不要只改代码不复查。

## 5. 无浏览器自动化时的降级

按顺序尽力而为，并**如实写明限制**：

1. 启动服务并用 `curl` / `Invoke-WebRequest` 检查关键路由 HTTP 200 与页面关键 HTML / 文本。
2. 静态检查：对照 `references/accessibility.md` 做代码级审计，用 `scripts/contrast_check.py` 全量测对比度。
3. 交付说明中明确：「未做浏览器实测」，并列出待验证清单（视口、交互、读屏等），请用户在具备条件时验证。

不得在未实测时写「已验证」「效果良好」。

## 6. 性能与稳定性快速检查（实现后顺带）

- 图片：现代格式、合理尺寸、懒加载；首屏关键图不懒加载。
- 异步内容预留高度（骨架 / 最小高度），不引起页面跳动。
- 字体加载不阻塞文本渲染到不可读状态；有回退字体。
- 列表数据量大时使用分页 / 虚拟化；图表与筛选事件做防抖。
- 交互反馈及时：点击有态、请求中禁用并显示进行中。

## 7. 验证记录模板

```markdown
## UI Verification: [页面 / 功能]
- 启动命令与地址：[命令] / [URL]
- 工具：[agent-browser x.y / playwright / 项目框架]
- 视口覆盖：375 ✅ 768 ✅ 1024 ✅ 1440 ✅
- 主题覆盖：light ✅ dark ✅ / 不适用
- 状态覆盖：hover ✅ focus ✅ disabled ✅ loading ✅ error ✅ empty ✅
- 键盘：主流程通过 / 问题：[...]
- Console / 网络：无错误 / 已知问题：[...]
- 截图：
  - artifacts/ui-verify/home-375-light.png
  - ...
- 结论与未覆盖项：[...]
```
