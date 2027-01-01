# Spec Delta: f-ui/style

## Purpose

定义样式与主题扩展：任意指定控件/布局的颜色与字体颜色，并提供声明式 CSS 级表现力（每边盒模型、边框、渐变、背景图、裁剪、文本对齐/省略、状态样式、主题动效 token 与过渡）。

## ADDED Requirements

### Requirement: 任意颜色与字体颜色覆盖
系统 SHALL 允许在任意 `Widget` 的 `Modifier` 上直接指定前景色、背景色、渐变、背景图、边框色/边框边与圆角，并在布局容器、文本、按钮、输入控件、导航控件与自定义 Canvas 上生效；颜色解析由 `ColorCodec.parse` 提供，支持 `#RGB`、`#RRGGBB`、`#RRGGBBAA` 与命名色（black/white/red/green/blue/yellow/gray/grey/transparent），非法输入抛 `UiException`；未指定时回退主题角色色。

#### Scenario: 任意控件颜色覆盖
- **WHEN** 给 `Text`、`Column`、`Button`、`TextField` 分别设置 `.foreground(color).background(color).border(Vp(1.0), color)` 且主题为浅色
- **THEN** 绘制使用指定的前景色/背景色/边框色；输入控件文本取 `res.foreground`，未覆盖时回退主题文本色

#### Scenario: 十六进制与透明度
- **WHEN** 使用 `ColorCodec.parse("#336699cc")`、`ColorCodec.parse("#f00")` 或 `ColorCodec.parse("red")`
- **THEN** 正确解析为对应 RGBA（alpha=0xCC/255 或 1.0），非法字符串抛出 `UiException`

### Requirement: 字体样式任意指定
系统 SHALL 支持对任意文本设置字体族、字号、字重、斜体、行高与字距，既可经 `Modifier.font(family, size, weight, italic, lineHeight, letterSpacing)` 局部指定，也可经 `TextStyleToken`/`Theme.typography`/`Theme.withFontFamily` 统一指定；局部字体覆盖 MUST 影响测量与绘制；缺失字体按既有回退链处理并产生 `MissingFont` 诊断；`TextStyleToken` 含 `italic` 字段并参与样式比较/签名。

#### Scenario: 局部字体覆盖
- **WHEN** 对文本应用 `.font(family:"Mono", size: 24.0, weight: 700, italic: true, lineHeight: 32.0, letterSpacing: 1.5)`
- **THEN** `ResolvedStyle.font` 记录对应 `TextStyleToken`，测量与绘制使用该样式

#### Scenario: 覆盖顺序
- **WHEN** 节点同时受主题角色、hover 状态样式、局部 Modifier 与动画瞬时值作用
- **THEN** 生效顺序为：主题 token → 角色样式 → 状态样式 → 局部 `Modifier` → 动画瞬时值

### Requirement: 每边盒模型与 CSS 级装饰
系统 SHALL 提供每边盒模型与装饰能力：`Modifier.paddingEach(left/right/top/bottom)` 与 `Modifier.padding(Insets)` 影响测量/布局/内容绘制；`Modifier.marginEach`/`margin(vp)` 在 Row/Column 弹性布局中计入主轴与交叉轴尺寸与偏移；`Modifier.borderSide(BoxSide, width, color)` 支持 Top/Right/Bottom/Left/All 单边边框绘制；`Modifier.backgroundGradient(colors)` 绘制横向线性渐变（少于 2 色抛 `UiException`，局部纯色背景清除渐变）；`Modifier.backgroundImage(bitmap)` 绘制背景图；`Modifier.clip()` 对子节点裁剪；`Modifier.textAlign(TextAlign)` 支持 Start/Center/End；`Modifier.textOverflow(TextOverflow)` 支持 Clip 与 Ellipsis（单行超宽时回退到可行前缀 + "…" 并重新测量）。

#### Scenario: 每边内边距与外边距
- **WHEN** 容器使用 `paddingEach(left:10,right:20,top:5,bottom:15)`，Row 子项使用 `marginEach(...)`
- **THEN** 子内容偏移与容器测量按四边分别计算；Row 中子项位置包含外边距且行高包含上下外边距

#### Scenario: 单边边框与渐变
- **WHEN** 节点设置 `borderSide(BoxSide.Left, Vp(4), red)` 与 `borderSide(BoxSide.Top, Vp(2), blue)`，另一节点设置双色渐变背景
- **THEN** 渲染位图在对应边出现指定颜色像素，渐变从左到右颜色过渡

#### Scenario: 背景图与裁剪
- **WHEN** 节点设置 `backgroundImage(bitmap).clip()` 并包含越界子内容
- **THEN** 背景图在节点矩形内绘制，子内容被裁剪在节点矩形内

#### Scenario: 文本省略
- **WHEN** 有限宽度下 `Text` 使用 `textOverflow(TextOverflow.Ellipsis)` 且文本超宽
- **THEN** 测量结果为单行、宽度不超过可用宽度，未指定省略时同文本换行为多行

### Requirement: 主题扩展与覆盖优先级
系统 SHALL 在 `Theme` 中提供颜色、排版、间距、圆角、阴影、玻璃与动效 token（`Theme.motion: MotionTokens`、`withMotion`），`StateStyle` 支持 background/foreground/borderColor/borderWidth/radius/opacity/shadow 覆盖，并保持唯一覆盖顺序：主题 token → 角色样式 → 状态样式 → 局部 `Modifier` → 动画瞬时值；`Theme.withExtra/customToken` 与局部样式可组合，不破坏既有主题测试。

#### Scenario: 状态样式扩展
- **WHEN** 角色 hover 状态提供 radius/opacity/shadow
- **THEN** 悬停时 `ResolvedStyle` 应用对应圆角（按 dpr 换算）、透明度与阴影

#### Scenario: 覆盖顺序
- **WHEN** 按钮同时受主题角色、hover 状态样式与局部 `Modifier.background` 作用且处于 hover
- **THEN** 局部背景色优先，其次状态样式，其次角色/主题
