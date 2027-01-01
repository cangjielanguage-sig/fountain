---
name: designing-and-building-gui
description: Use when 用户要设计、开发、评审或改造图形界面（网页、应用、仪表盘、小程序等 UI）——提到页面、组件、落地页、后台、设计稿、Figma、截图转代码、配色、字体、设计系统、响应式、交互状态、UX 文案、无障碍 / WCAG / 对比度、视觉验收，或抱怨界面不好看、像 AI 生成、移动端错乱时使用；用 fountain 框架（仓颉）与 `f_gfx` 渲染内核设计与实现界面时同样适用；需要从设计方向一路做到可运行代码、交接规范或审计报告时同样适用。
---

# designing-and-building-gui — GUI 设计到开发流程

从需求到可运行界面的单一路径：先定方向与设计系统，再写交接规范，再编码，最后用无障碍审计和浏览器实测收口。界面质量不靠事后美化，靠每一步的门禁。

## 核心原则

1. **方向先于像素。** 写第一行 UI 代码前先确定一个明确的美学方向，并产出一份 token 化的设计系统；没有方向的界面必然落成通用 AI 模板。
2. **先读现有界面。** 已有项目、组件库、设计系统优先沿用并增量修改，不另起风格。
3. **默认达标，而非事后补救。** 语义化 HTML、键盘可达、对比度、焦点样式、加载/空/错误态在第一次实现里就有；审计阶段只做发现与收口。
4. **用证据交付。** 交付前必须有浏览器实测（逐视口截图、交互、控制台）或明确声明未实测；不能只写「已完成」。

**REQUIRED BACKGROUND:** 不熟悉 WCAG 2.1 AA 基本概念时，先读 `references/accessibility.md`。

## 何时使用

- 新建或重做页面、组件、落地页、后台、仪表盘、应用界面
- 给定 Figma JSON、设计稿或截图，要转成代码
- 对现有界面做设计评审、无障碍审计、设计系统审计 / 扩展、UX 文案撰写或审查
- 用户抱怨界面「难看」「像 AI 生成的」「移动端乱了」「无障碍不过」
- 用 fountain 框架（仓颉 / `f_gfx`）设计与实现界面：性能第一优先、仓颉原生、液态玻璃（CPU 磨砂子集）与 headless 像素验收，先读 `references/fountain-gui.md`

**不适用**：纯后端 / API / CLI（无界面）；纯数据探索画图（用 `data-visualization`）。微信小程序工程同时加载 `mini-program-development`（本技能管设计到开发流程，它管小程序工程规范与预览命令）。

## 工作流总览

| 阶段 | 产出 | 门禁（不过不进入下一阶段） |
| --- | --- | --- |
| 0 需求与验收 | 需求卡：产品类型、用户、语气、平台 / 技术栈、约束、验收口径 | 目标、平台、技术栈、内容来源明确；缺关键项先问 |
| 1 方向与设计系统 | `design-system/MASTER.md`（用 `assets/design-system.template.md`） | 1 个明确方向 + 差异化记忆点；配色、字体、间距、圆角、阴影、动效全部 token 化 |
| 2 结构与设计评审 | 页面结构与阅读顺序、状态清单、评审报告（`assets/critique.template.md`） | 所有交互状态已设计；无未处理的 Critical / Major 评审发现 |
| 3 交接规范 | `docs/design/handoff-<page>.md`（`assets/handoff-spec.template.md`） | 布局、token、组件 props、状态、响应式、边界情况、文案、动效、无障碍说明齐全 |
| 4 实现 | 可运行代码 | 用 token 不用散落魔法值；真实文案与数据；每种状态、每个断点已实现 |
| 5 审计 | 无障碍报告（`assets/a11y-audit.template.md`）+ 对比度实测记录 | 对比度脚本全部通过；键盘 / 焦点 / 标签 / ARIA / 触控尺寸问题清零或有明确修复结论 |
| 6 浏览器验证 | 截图与验证记录（`references/verification.md`） | 375/768/1024/1440 视口、必要主题、交互与状态、控制台无错误，均有证据 |
| 7 交付 | 交付摘要 | 写明改动、设计依据、证据路径、已知限制与下一步 |

小任务可以合并阶段，但 **阶段 1（方向 + 设计系统）、5（审计）、6（浏览器实测）不可省**；只改文案或颜色时至少跑对应对比度与关键截图。

### 阶段 0：需求与验收

问清以下各项（能从上下文或代码库推断的不要问）：产品类型与页面目标；目标用户与使用场景；平台与形态（Web / 移动 Web / 小程序 / 桌面）及响应式要求；技术栈（框架、样式方案、组件库、TypeScript，已有项目以工程现状为准）；既有资产（设计系统、品牌色 / 字体、设计稿、类似页面）；真实文案与数据来源、是否允许占位；约束（无障碍等级默认 WCAG 2.1 AA、性能、浏览器支持）；**验收口径**——用什么可观察的方式证明合格。

用户没给设计方向时不要反复追问「想要什么风格」：直接给出 2–3 个差异化方向建议，推荐一个，让用户选或确认。

### 阶段 1：方向与设计系统

1. 读现有代码、页面与样式，确认已有 token、组件和约定；有就沿用，新 token 追加并说明。
2. 按 `references/design-principles.md` 定方向：目的、语气（选一个极端并执行到底，不做四平八稳的折中）、约束、差异化记忆点（用户会记住的那一个元素）。
3. 复制 `assets/design-system.template.md` 到 `<项目>/design-system/MASTER.md`（多页项目可加 `pages/<page>.md` 覆盖，页面文件优先于 MASTER），填全 token 与规则。
4. 配色定义语义角色（bg / surface / text / muted / border / primary / on-primary / accent / success / warning / danger / info），明确单主题或亮暗双主题；每一组文本 / 背景、按钮文字 / 底色、边框 / 底色都用 `scripts/contrast_check.py` 预先验证（阶段 5 还会全量复测）。

**门禁**：没有 master 设计系统文件，或存在未验证的配色对 → 不进入设计 / 编码。

### 阶段 2：结构与设计评审

- 顺序：信息架构与阅读顺序（首屏回答「这是什么 / 给谁 / 下一步做什么」）→ 布局与组件拆分 → 视觉细节。
- 逐个组件列状态：default、hover、active、focus、disabled、loading、error、empty（有表单或数据的地方都要有）；响应式行为此时写清。
- 文案按 `references/ux-copy.md`：CTA 动词开头且指向结果；错误 = 发生了什么 + 为什么 + 怎么修；空态 = 这是什么 + 为什么空 + 怎么开始；确认弹窗按钮写具体动作（「删除 3 个文件」/「保留文件」，不用「确定 / 取消」）。
- 用 `assets/critique.template.md` 跑评审：第一印象、可用性、视觉层级、一致性、无障碍；每条发现给严重级与可执行建议。
- 有设计稿 / 截图时先看真实图；没有就先用结构化描述与线框定结构，不要跳过结构直接堆视觉。

**门禁**：Critical / Major 发现未处理，或状态未列全 → 不进入实现。

### 阶段 3：交接规范

复制 `assets/handoff-spec.template.md` 生成交接文档，至少包含：布局与栅格 / 断点；使用的 token 表；组件与 props；状态与交互；响应式变化表（桌面 >1024 / 平板 768–1024 / 手机 <768）；边界情况（空、长文本、加载、错误、超长列表）；动效（触发 / 时长 / 缓动）；无障碍说明（焦点顺序、ARIA、键盘交互）；文案表。缺什么补什么，不留给实现阶段猜。

### 阶段 4：实现

按输入选路线（细节见 `references/design-to-code.md`）：

| 输入 | 做法 |
| --- | --- |
| 已有项目与组件体系 | 沿用现有组件、样式方案与目录；只新增必需文件，复用既有请求封装与工具 |
| Figma JSON 导出 | 有 `parse_figma` / `generate_component` 工具时先解析再生成骨架，再手工对齐到项目组件；没有工具时按规范人工映射，不伪造工具调用 |
| 截图 / 设计稿图片 | 有 `analyze_screenshot` 时先分析布局再生成骨架并人工核对；没有就提取布局、层级与颜色，用设计 token 重建 |
| 无设计稿 | 必须先完成阶段 1–3 的设计系统与结构，再编码；不允许边写边想风格 |
| fountain（仓颉）项目 | 先读 `references/fountain-gui.md`；用 `Canvas` / `DrawScene` / `CpuRasterizer` 表达界面，用 `f_font` 的 `TextEngine` 度量/断行/组装文本行，用 `f_ui` 的 `UiApp` + `Widget` 组织界面与布局（`Theme`/`Modifier`/`Signal`，断点与安全区、事件/焦点、语义树验收），用 `f_view_core` 的 `ViewSession` + `FakePlatformDriver` 验证事件到呈现的宿主循环，token 映射到主题与 `f_gfx` 参数，玻璃按 CPU 磨砂子集承诺并提供 `Off` / `opaqueFallback` 回退 |

实现硬性要求：

- 用 token（CSS 变量或设计系统常量）；组件里不散落重复 hex / px 魔法值。
- 语义化 HTML：`button` 不用 `div onclick`；表单 `label` 关联；标题层级不跳级；图片有 `alt`；图标按钮有 `aria-label`。
- 所有加载 / 空 / 错误 / 禁用 / 焦点 / 悬停状态真的实现，不只是写个 CSS 类而无数据流。
- 图标用同一套 SVG（如 Lucide / Heroicons），**不用 emoji 当图标**；不编造品牌 logo，用官方 SVG。
- 响应式在 375 / 768 / 1024 / 1440 四个宽度可用，无横向滚动；移动端正文 ≥16px，触控目标 ≥44×44px。
- 动效默认 CSS transition，150–300ms，只动 `transform` / `opacity`，必须尊重 `prefers-reduced-motion`。
- 用真实文案与合理示例数据，不用 lorem ipsum；文案取自阶段 3 文案表。
- 图表与数据展示按 `references/data-display.md` 选型。

### 阶段 5：审计

1. **对比度实测**：把设计 token 的文本 / 背景、按钮文字 / 底色、边框 / 底色成对交给脚本，全部满足 AA 才放行：

   ```bash
   python <skill-root>/scripts/contrast_check.py "#0F172A" "#FFFFFF"
   python <skill-root>/scripts/contrast_check.py --file pairs.tsv   # 每行：fg<TAB>bg<TAB>用途
   ```

   不达标就改 token 或配色（`--suggest` 给出可达标的最接近前景色），不要只在单个组件上打补丁。
2. **无障碍审计**（`references/accessibility.md`）：语义与 ARIA、键盘可达与焦点可见、模态框焦点陷阱与 Esc、表单报错与错误描述、`prefers-reduced-motion`、200% 缩放不破版；按 POUR 四类写审计报告，标注 WCAG 条目与严重级。
3. **一致性审计**（`references/design-system.md`）：命名一致、无硬编码值、组件状态与文档齐全；同时按 `references/ux-copy.md` 检查文案。

**门禁**：存在未修复的 Critical / Major 无障碍问题，或对比度未全通过 → 不得交付。

### 阶段 6：浏览器验证

按 `references/verification.md` 启动应用并用浏览器自动化实测，证据（截图路径、命令输出）写进交付说明：

- 至少 4 个视口（375 / 768 / 1024 / 1440）× 必要主题（亮 / 暗）
- 逐项验证 hover / focus / active / disabled / loading / error / empty
- 键盘走一遍主流程（Tab 顺序、Enter/Space、Esc）
- 控制台与网络无报错；修复后重跑截图确认

没有浏览器自动化工具时退化为：起服务 curl 冒烟 + 静态检查 + 明确告知「未做浏览器实测」并给出待验证清单，不得假装已实测。

fountain（仓颉 / `f_gfx`）项目没有浏览器：按 `references/fountain-gui.md` 用 headless 像素证据代替——各状态渲染为 `Bitmap` 并保存 PNG、断言关键像素与对比度、`RenderStats` 检查降级、`-O2` 单线程基准对照预算；同样如实标注未覆盖项。

### 阶段 7：交付

交付摘要：改动 / 新增文件清单；设计方向与关键决策（一句话）；对比度与无障碍结论（含未解决项）；验证证据路径与视口覆盖；已知限制与下一步建议。没实测的写没实测。

## 速查表

| 主题 | 规则 |
| --- | --- |
| 对比度 | 正文 ≥4.5:1；大字（≥24px 常规或 ≥18.67px 粗体）与 UI 图形 / 边框 ≥3:1 |
| 触控 | 触控目标 ≥44×44px；可点击元素有 `cursor-pointer` 与可见 hover / focus |
| 字体 | 正文 16px 起；行高 1.5–1.75；行宽 65–75 字符；显示字体 + 正文字体配对，不用默认 Arial / Inter / Roboto 敷衍 |
| 色彩 | 主色 + 强强调色，语义角色全覆盖；避开紫白渐变这类通用 AI 配色 |
| 动效 | 微交互 150–300ms；只动 transform / opacity；入场错峰；尊重 reduced-motion |
| 布局 | 断点 375 / 768 / 1024 / 1440；统一容器最大宽度；z-index 分层（10 / 20 / 30 / 50）；无横向滚动 |
| 图标 | 单一 SVG 图标集，24×24 viewBox；不用 emoji；品牌 logo 用官方 SVG |
| 图表 | 按数据关系选型；不用 3D / 误导性双轴；提供数据表替代；色盲友好配色 |

## 常见错误（出现即返工）

| 错误 | 正确做法 |
| --- | --- |
| 没有设计系统与方向就直接写组件 | 回阶段 1，先产出 `design-system/MASTER.md` |
| 只实现 happy path | 把 loading / empty / error / disabled / focus 一并做完 |
| 颜色、圆角、间距散落硬编码 | 全部 token 化，组件只引用 token |
| 只跑自动扫描就宣称无障碍通过 | 自动扫描只覆盖约 30%，还要键盘、焦点、读屏语义与 200% 缩放 |
| 不加验证就写「已完成」 | 按阶段 6 跑浏览器证据 |
| 照搬设计稿里的绝对定位 | 用响应式布局重写，按断点说明变化 |
| 在已有项目里另起风格或组件库 | 先读现有代码，沿用并增量修改 |

## 红线——停下返工

出现任一条就回到对应阶段重做：

- 没有设计系统和明确方向就动手编码；或页面风格与产出的设计系统不一致
- 交付前没跑对比度实测、没有浏览器截图证据，却在摘要里写「已完成」「已验证」
- 用 emoji 当图标、用 lorem ipsum 当正式文案、留占位按钮无任何交互
- 把 Major / Critical 无障碍问题用「后续优化」一笔带过
- 对不存在的工具或设计稿内容编造结果（如没调用 MCP 却说解析了 Figma）
- 把整页代码或无关文件（`.git`、`node_modules`）写进交付清单刷屏

## 随包资源

- `references/design-principles.md` — 美学方向、字体、色彩、动效、空间布局、反 AI 套路清单
- `references/design-system.md` — token 体系、组件状态、模式库，设计系统审计 / 文档 / 扩展方法
- `references/design-to-code.md` — Figma JSON / 截图 / 自定义布局转代码，MCP 工具与降级路线，框架选择
- `references/accessibility.md` — WCAG 2.1 AA 条目快查、常见问题、测试方法、严重级与报告模板
- `references/ux-copy.md` — CTA、错误、空态、确认弹窗、工具提示、加载与引导文案
- `references/verification.md` — 浏览器实测：工具选择、视口矩阵、交互与证据留存
- `references/data-display.md` — 图表选型、仪表盘布局与数据可访问性
- `references/fountain-gui.md` — fountain 仓颉 GUI：`f_gfx` / `f_font` / `f_ui` / `f_view_core` / `f_view` / `f_view_wasm` 能力、性能/原生约束、声明式控件与布局/主题样式/事件焦点/语义树、控件清单与运行能力（输入/导航/集合/浮层/拖拽、CSS 级样式与每边盒模型、动画运行时与确定性时钟、IME/剪贴板服务与字符集）、断点与安全区验收矩阵、平台宿主接入（`PlatformDriver`/`ViewSession`/假平台、线程与薄层职责）、平台层 `f_view` 七端与 `f_view_wasm`（条件编译、cjcj 0.0.9、实机/交叉编译/仅代码边界、服务与模态验收）、液态玻璃磨砂子集与回退、文本度量/断行/CJK 禁则/缺失字形、headless 像素与基准验证、后续 `f_view` 接入
- `assets/design-system.template.md` — 复制为 `<项目>/design-system/MASTER.md`
- `assets/handoff-spec.template.md` — 交接规范模板
- `assets/critique.template.md` — 设计评审报告模板
- `assets/a11y-audit.template.md` — 无障碍审计报告模板
- `scripts/contrast_check.py` — WCAG 对比度计算、批量检查、可达标颜色建议

---

*Version 1.10.2 · 版本 1.10.2 · 变更记录见 `CHANGELOG.md` · 安装说明见 `INSTALL.md`*
