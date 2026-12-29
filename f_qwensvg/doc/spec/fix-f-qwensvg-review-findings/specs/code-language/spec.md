# code-language (delta)

## ADDED Requirements

### Requirement: 笔顺指引 SVG 的 XML 安全

`CodeLanguage.strokeGuideSvg(glyphId)` MUST 对来自字形的路径数据（`d`）及其他字符串属性按 XML 属性规则转义（至少 `&`、`<`、`>`、`"`、`'`），保证输出为良构 SVG 文本且不能闭合属性或注入新元素；不得将原始 `d` 直接拼入属性。

#### Scenario: 路径数据含 XML 特殊字符

- **WHEN** 字形含 `class="median"` 且 `d` 为 `M0 0L1 1" /><script>alert(1)</script>` 或包含 `&`/`<`/`>` 的路径文本
- **THEN** `strokeGuideSvg(glyphId)` 文本中特殊字符已转义（如 `&quot;`、`&amp;`、`&lt;`、`&gt;`），不出现未转义的 `" /><script>` 片段
- **AND** 用 `QwenSvgDocument.parse` 包裹 `<svg>` 后重新解析不抛异常且 `d` 属性解码后等于原路径文本
