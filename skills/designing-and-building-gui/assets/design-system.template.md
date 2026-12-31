# 设计系统：[项目名称]

> 复制本模板到 `<项目>/design-system/MASTER.md` 填写；多页项目可在 `design-system/pages/<page>.md` 写相对本文件的显式偏离（页面文件优先）。
> 版本：1.0 ｜ 更新日期：YYYY-MM-DD

## 1. 方向

- **产品 / 界面**：[名称与一句话定位]
- **目标用户与核心任务**：[谁在什么场景下完成什么]
- **语气关键词（选定一个极端）**：[如：编辑杂志风 / 极简精密 / 复古未来 / 奢华克制…]
- **差异化记忆点**：[用户会记住的那一个元素]
- **明确不做的风格**：[反模式清单]

## 2. Design Tokens

### 2.1 颜色（语义角色）

| Token | 亮色值 | 暗色值 | 用途 |
| --- | --- | --- | --- |
| `color.bg` | #______ | #______ | 页面底色 |
| `color.surface` | #______ | #______ | 卡片 / 面板 |
| `color.surface-raised` | #______ | #______ | 弹层 / 浮起面 |
| `color.text` | #______ | #______ | 正文 / 标题 |
| `color.text-muted` | #______ | #______ | 次要说明 |
| `color.border` | #______ | #______ | 边框 / 分隔 |
| `color.primary` | #______ | #______ | 主操作 / 品牌 |
| `color.on-primary` | #______ | #______ | 主色上的文字 |
| `color.accent` | #______ | #______ | 强调 / 高亮 |
| `color.success` | #______ | #______ | 成功 |
| `color.warning` | #______ | #______ | 警告 |
| `color.danger` | #______ | #______ | 错误 / 破坏性操作 |
| `color.info` | #______ | #______ | 信息提示 |

对比度实测（运行 `python scripts/contrast_check.py` 并贴结果）：

| 前景 | 背景 | 用途 | 比值 | AA |
| --- | --- | --- | --- | --- |
| `color.text` | `color.bg` | 正文 | __:1 | ✅/❌ |
| `color.on-primary` | `color.primary` | 主按钮文字 | __:1 | ✅/❌ |
| `color.text-muted` | `color.bg` | 弱化文字 | __:1 | ✅/❌ |
| `color.border` | `color.bg` | UI 边框（≥3:1） | __:1 | ✅/❌ |

### 2.2 字体

| 角色 | 字体族 | 大小 / 行高 | 字重 | 用途 |
| --- | --- | --- | --- | --- |
| display | ______ | __ / __ | ___ | 首屏主标题 |
| h1 / h2 / h3 | ______ | __ / __ | ___ | 标题 |
| body | ______ | 16 / 1.6 | 400 | 正文 |
| caption / label | ______ | __ / __ | ___ | 辅助文字 |

回退字体：______ ｜ 数字：tabular-nums（是 / 否）

### 2.3 间距、圆角、阴影、动效、层级

- 间距刻度：4 / 8 / 12 / 16 / 24 / 32 / 48 / 64（按需删减）
- 容器最大宽度：______ ｜ 栅格与 gutter：______
- 圆角：sm __ ｜ md __ ｜ lg __ ｜ full __
- 阴影：sm __ ｜ md __ ｜ lg __ ｜ overlay __
- 动效：fast 150ms ｜ base 200ms ｜ slow 300ms；缓动：______；reduced-motion 策略：______
- z-index：dropdown 10 ｜ sticky 20 ｜ modal 30 ｜ toast 50

## 3. 组件规则

| 组件 | 变体 | 状态 | 尺寸 | 备注 |
| --- | --- | --- | --- | --- |
| Button | primary / secondary / ghost / destructive | default / hover / active / focus / disabled / loading | sm / md / lg | |
| Input / Select | | default / focus / filled / error / disabled | | label 关联与错误文案 |
| Card | | default / hover / selected / disabled | | |
| Modal / Drawer | | opening / open / closing | | 焦点陷阱与 Esc |
| Toast / Alert | info / success / warning / error | auto / dismiss / action | | aria-live |
| Table | | loading / empty / error / sorted | | 表头与键盘排序 |
| Tabs / Nav | | default / hover / active / focus | | aria-selected / aria-current |

## 4. 布局与响应式

| 断点 | 宽度 | 变化规则 |
| --- | --- | --- |
| mobile | <768px | 单列；触控目标 ≥44px；正文 ≥16px |
| tablet | 768–1024px | ______ |
| desktop | >1024px | 容器 max-width ______ |
| wide | ≥1440px | ______ |

## 5. 无障碍基线

- 标准：WCAG 2.1 AA；正文 4.5:1，大字 / 图形 3:1，触控 ≥44×44px
- 焦点样式：______（可见 outline / ring 规格）
- `prefers-reduced-motion`：______
- 语言与地标：`html lang`、`main`、`nav`、标题层级不跳级

## 6. 文案基调

- 语气：______ ｜ 术语表：______ ｜ 禁用词：______

## 7. 反模式（不要做）

- [列出本项目明确不要的风格与写法，例如：不要紫白渐变、不要 emoji 图标、不要三列圆角卡片墙……]
