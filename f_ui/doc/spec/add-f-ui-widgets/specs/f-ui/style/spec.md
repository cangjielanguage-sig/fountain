# Spec Delta: f-ui/style

## Purpose

定义样式与主题扩展：任意指定控件/布局的颜色与字体颜色，并提供与 HTML+CSS+JS 相当甚至更强的声明式表现力（本地覆盖、状态样式、渐变/阴影/圆角/变换/裁剪/过渡、主题变量与可编程 Canvas）。

## ADDED Requirements

### Requirement: 任意颜色与字体颜色覆盖
系统 SHALL 允许在任意 `Widget` 的 `Modifier` 上直接指定前景色（文本/图标）、背景色（纯色）、边框色、阴影色与玻璃色调，并在布局容器、文本、按钮、输入控件、导航控件和自定义 Canvas 上生效；颜色支持 `Color(r,g,b,a)`、十六进制 `#RRGGBB/#RRGGBBAA` 与命名色解析，未指定时回退主题角色色，局部覆盖优先于状态样式与主题。

#### Scenario: 任意控件颜色覆盖
- **WHEN** 给 `Text`、`Row`、`Button`、`TextField` 分别设置 `.foreground(color).background(color).border(1, color)` 且主题为浅色
- **THEN** 绘制使用指定的前景色/背景色/边框色；子控件未覆盖时从父样式继承或回退主题

#### Scenario: 十六进制与透明度
- **WHEN** 使用 `Color.parse("#336699cc")` 或 `Color.parse("#336699")`
- **THEN** 正确解析为对应 RGBA（alpha=0xCC 或 255），非法字符串抛出可判别 `UiException`

### Requirement: 字体样式任意指定
系统 SHALL 支持对任意文本设置字体族、字号、字重、斜体、行高、字距与颜色，既可经 `Modifier`（`.font(family, size, weight, italic, lineHeight, letterSpacing)` 等）局部指定，也可经 `TextStyleToken`/`Theme.typography`/`Theme.withFontFamily` 统一指定；局部字体覆盖 MUST 影响测量、断行与绘制结果；缺失字体按既有回退链处理并产生诊断。

#### Scenario: 局部字体覆盖测量与绘制
- **WHEN** 同一文本分别以默认样式与 `.font(family:"Missing", size: 24fp, weight: 700, italic: true, lineHeight: 32, letterSpacing: 1)` 测量
- **THEN** 测量高度/宽度随字号/行高变化，`TextMeasureResult` 记录请求样式，缺失族产生 `MissingFont` 诊断

#### Scenario: 继承与作用域
- **WHEN** 在 `ThemeScope(themeA)` 内未覆盖字体，且外层容器局部指定 color
- **THEN** 字体取 themeA，颜色取局部指定，嵌套覆盖互不污染

### Requirement: HTML/CSS/JS 级表现力
系统 SHALL 提供声明式样式能力覆盖常见 CSS 表现：任意盒模型（padding/margin/border 宽度与每边分别指定）、圆角、透明度、裁剪/溢出、渐变背景（线性/径向）、阴影、背景图、变换（平移/缩放/旋转/倾斜）、文本对齐/换行/省略、hover/press/focus/disabled 状态样式、主题变量（自定义 token/颜色方案）与过渡动画；并保留 `Canvas` 完全可编程绘制（类 JS Canvas 2D）与事件/拖拽/浮层/动画组合能力。

#### Scenario: 复合样式
- **WHEN** 对一个容器设置渐变背景、圆角裁剪、内边距、阴影、hover 状态背景与子文本颜色
- **THEN** 正常/悬停状态渲染对应样式，裁剪不越界，无布局抖动

#### Scenario: 可编程与声明式组合
- **WHEN** 在同一界面混合声明式控件、渐变/变换样式、Canvas 自绘与动画过渡
- **THEN** 绘制顺序与状态一致，Canvas 可访问主题 token 与布局矩形

### Requirement: 主题扩展与覆盖优先级
系统 SHALL 在 `Theme` 中提供可扩展的颜色、排版、间距、圆角、阴影、玻璃与动效 token，并保持唯一覆盖顺序：主题 token → 角色样式 → 状态样式 → 局部 `Modifier` → 过渡瞬时值；`Theme.withExtra/customToken` 与局部样式可组合，不破坏既有主题测试。

#### Scenario: 覆盖顺序
- **WHEN** 按钮同时受主题角色、hover 状态样式与局部 `Modifier.background` 作用且处于 hover
- **THEN** 局部背景色优先，其次状态样式，其次角色/主题
