# Spec Delta: f-ui/style

## ADDED Requirements

### Requirement: CSS 完整样式解析与继承
系统 SHALL 支持 `@media`（width/min-width/max-width/orientation/prefers-color-scheme/prefers-reduced-motion）、`@supports`、`@layer` 层叠层、`calc()`/`min()`/`max()`/`clamp()` 数值函数、属性选择器（`[attr=value]`）、兄弟组合器（`+`/`~`）、`:not()`/`:nth-child()`/`:is()`/`:where()`、`rgb()/rgba()/hsl()` 颜色、CSS 继承（color/font）与 `StyleSheet.modifierForElement`；旧 `modifierFor` 保持兼容并支持 media 参数。

#### Scenario: 媒体查询、计算值与继承
- **WHEN** 解析含 `@media (max-width: 500px)`、`calc(10px + 5px)`、`[data-theme=dark]`、`:nth-child(2)`、`@layer base` 与父元素 color/font 的样式表
- **THEN** 在对应媒体/元素上下文下匹配与不匹配、calc 结果为 15、属性/子序号选择器命中、层叠层按声明顺序覆盖；子元素未声明 color 时继承父级颜色
