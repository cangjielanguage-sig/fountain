# Spec Delta: f-font/shaping

## ADDED Requirements

### Requirement: GSUB 连字与简化 Bidi 整形
系统 SHALL 解析可选 GSUB lookupType 4（format 1）连字表，`BasicShaper` 在逐码点映射后按最长匹配合并连字 glyph（cluster 为首 rune，advance 取连字 glyph）；布局阶段 MUST 对每行 glyph 做简化 Bidi 重排：RTL 强字符 run 反转 glyph 顺序，RTL 基础段落反转 run 顺序，保持逻辑 cluster 与总宽度。

#### Scenario: 连字合成与混合方向视觉顺序
- **WHEN** 用含 `f+i -> fi` 连字的字体整形 "fi"，以及用拉丁/希伯来字体布局 "Aאב" 与 "אבA"
- **THEN** "fi" 产出 1 个连字 glyph（cluster 0、宽度为连字 advance）；"Aאב" 视觉 glyph 顺序为 A、ב、א；"אבA" 为 A、ב、א 且段落为 RTL
