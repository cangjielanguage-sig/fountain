# 设计系统：token、组件、模式与审计

阶段 1 建立、阶段 5 审计时查阅。设计系统是把「这一次的视觉决策」变成「后续所有界面的约束」。

## 1. 组成

### 1.1 Design Tokens（原子值）

- **Colors**：品牌色、语义色（success / warning / danger / info）、中性色、表面与边框，亮 / 暗各一套。
- **Typography**：字体族、字阶（size / line-height / weight / letter-spacing）。
- **Spacing**：4 / 8 倍数刻度以及组件内边距惯例。
- **Borders**：圆角半径、线宽。
- **Shadows**：抬升层级（如 sm / md / lg / overlay）。
- **Motion**：时长（fast 150ms / base 200ms / slow 300ms）与缓动曲线。
- **Z-index**：有限层级表。
- 可选：图标尺寸、断点、栅格列数与间距、不透明度档位。

### 1.2 Components（可复用构件）

每个组件必须定义：变体（primary / secondary / ghost / destructive）、状态（default / hover / active / focus / disabled / loading / error）、尺寸（sm / md / lg）、行为（交互与动效）、无障碍（角色、ARIA、键盘）。

### 1.3 Patterns（模式）

- 表单：输入组、标签与提示、校验时机与错误呈现、提交流程。
- 导航：顶部栏、侧栏、标签页、面包屑、移动端抽屉。
- 数据展示：表格、卡片、列表、空态、分页与排序。
- 反馈：toast、modal、内联提示、确认弹窗。

## 2. 原则

1. **一致性优先于创造力**——系统存在就是为了不重复造轮子。
2. **约束内灵活**——组件可组合，不写死业务内容。
3. **文档即存在**——没写进设计系统的约定，下一个人（或下一个会话）一定会重新发明。
4. **版本与迁移**——破坏性改动要写迁移说明。

## 3. 命名与取值规则

- 用语义名，不用视觉名：`color.text.muted`、`color.surface.raised`、`space.inset-md`；避免 `gray-light`、`blue-500` 直接暴露在组件里。
- 同类命名风格一致：要么全 kebab-case，要么全 camelCase，不混用。
- 组件里禁止硬编码重复值：出现第二种颜色 / 间距写法时，先补 token 再改组件。
- 主题覆盖通过语义 token 切换，不在组件里写 `if dark` 分支堆色值。

## 4. 集中式设计系统与页面覆盖

多页项目用两层结构：

```
design-system/
├── MASTER.md           # 全局唯一真相：方向、token、组件规则、反模式
└── pages/
    └── analytics.md    # 该页相对 MASTER 的显式偏离
```

查找规则：做某页时先看 `pages/<page>.md`，存在则以它的偏离值为准，其余用 `MASTER.md`；不存在就只用 MASTER。模板见 `assets/design-system.template.md`。

## 5. 审计（阶段 5 用）

### 5.1 Naming Consistency

| Issue | Components | Recommendation |
| --- | --- | --- |
| 同一语义出现多个名字 | 列组件 / 文件 | 统一采用哪个名字 |

### 5.2 Token Coverage

| Category | Defined | Hardcoded Values Found |
| --- | --- | --- |
| Colors | 数量 | 硬编码 hex / rgb 的处数与位置 |
| Spacing | 数量 | 任意值（如 `mt-[13px]`）处数 |
| Typography | 数量 | 自定义字体 / 字号处数 |

### 5.3 Component Completeness

| Component | States | Variants | Docs | Score |
| --- | --- | --- | --- | --- |
| Button | 齐全 / 缺哪些 | 齐全 / 缺哪些 | 有 / 无 | n/10 |

### 5.4 输出

审计报告至少包含：摘要（审了多少组件、发现多少问题）、上面三张表、优先行动 Top 3。**状态缺失与硬编码值都必须标出来并给出修法**。

## 6. 记录组件（Document）

对指定组件输出：

- 描述与使用场景
- 变体表（何时用哪个）
- props / 属性表（名称、类型、默认值、说明）
- 状态表（视觉与行为）
- 无障碍（角色、键盘、读屏播报）
- Do / Don't 对照表
- 代码示例（与项目框架一致）

## 7. 扩展新组件或新模式（Extend）

1. **先证明缺口**：列出相关已有组件、相似点、为什么不够用。
2. **复用优先**：能扩展既有组件变体就不要新建；确实要新建时给出 API、变体、状态、用到的 token。
3. **无障碍先定**：角色、键盘交互、读屏预期。
4. **列出待决问题**，不要自己拍板高风险设计决策。
5. 落地后补文档，并把新约定写回 `design-system/MASTER.md`。若项目要求同步维护设计系统中的路径 / 版本引用，按项目文档约定更新。

## 8. 反模式

| 反模式 | 说明 |
| --- | --- |
| 组件里散落魔法色值 / 像素 | 审计不通过；补 token 或复用已有 token |
| 把页面特有样式塞进全局组件 | 用 variant 或页面级组合解决 |
| 只有默认状态没有禁用 / 加载 / 空 / 错 | 组件不完整，补状态 |
| 每个页面各搞一套卡片圆角与阴影 | 视觉不一致，回到 token |
| 设计系统文档与实际代码脱节 | 改了代码同步改 MASTER / 组件文档 |
