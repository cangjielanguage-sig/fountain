# Spec Delta: f-ui/style

## ADDED Requirements

### Requirement: 百分比/椭圆圆角与逐角过渡
系统 SHALL 提供 `Modifier.borderRadiusEachPercent`（按宽高百分比解析为椭圆半径）与 `Modifier.borderRadiusElliptical`（每角 x/y 半径），绘制 MUST 按 CSS 规则统一 clamp；`Modifier.transition` SHALL 对四角半径变化逐角插值（`ResolvedStyle.radius*Px` 在过渡中得到中间值）。

#### Scenario: 椭圆/百分比圆角像素与逐角动画
- **WHEN** 40×20 节点应用百分比圆角并切换为不同四角半径并开启 200ms transition，推进 100ms
- **THEN** 百分比圆角左上区域透明并按 40/20 比例成椭圆；`resolvedStyleOf` 的四角半径处于起止中间值，结束后等于终值

### Requirement: CSS 样式表解析器
系统 SHALL 提供 `StyleSheet.parse(css)` 解析注释、规则集、逗号选择器、类型/类/ID/通配/后代/子组合器与 `:hover/:focus/:active/:disabled` 伪类、`--自定义属性`/`var()`、`!important`，并通过 `modifierFor(tag,id,classes,flags)` 返回按特异性/顺序/重要性合并的 `Modifier`（颜色、字体、边框、圆角、padding/margin、尺寸、透明度、transform、z-index 等）。

#### Scenario: 变量、伪类与特异性
- **WHEN** 解析包含 `:root{--accent:#ff0000} .btn{background:var(--accent);border-radius:4px} .btn:hover{background:blue} #go.btn{color:white !important}` 的样式表
- **THEN** 普通按钮修饰器背景为红色、圆角 4vp；hover 标志下背景为蓝色；id 规则 `!important` 覆盖顺序更后的声明
