# Spec Delta: f-font/layout

## ADDED Requirements

### Requirement: 竖排 WritingMode.Vertical
系统 SHALL 在 `TextStyle`/`ParagraphLayout` 支持 `WritingMode.Vertical`：每个换行段为一列， glyph 沿 y 轴自上而下堆叠，列从右向左推进；`TextRunBuilder` MUST 为竖排布局生成纵向排列的 glyph 位置；`f_ui` 通过 `Modifier.verticalText()` 与 TextStyleToken 竖排标志接入文本测量/绘制。

#### Scenario: 竖排布局与字形位置
- **WHEN** 对 "AB
C" 使用 WritingMode.Vertical 布局并由 TextRunBuilder 生成 glyph；在 f_ui 中渲染 verticalText 文本
- **THEN** 第一列 x 位于第二列右侧、同列 glyph y 递增；布局高度按最大列字数、宽度按列数计算；f_ui 像素渲染非空且文字区域高大于宽
