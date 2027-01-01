# Spec Delta: f-font/layout

## ADDED Requirements

### Requirement: 竖排 vmtx 度量与字形旋转
系统 SHALL 解析可选 `vhea`/`vmtx` 纵向度量并用每字形纵向 advance 布局竖排文本；无纵向表时回退字号；`TextRunBuilder` 竖排时对非 CJK/需旋转的拉丁数字标点字形旋转 90° 生成位图，输出纵向 glyph 坐标与宽高。

#### Scenario: 竖排纵向 advance 与旋转
- **WHEN** 用带 vhea/vmtx 的合成字体布局竖排 "AB" 并由 TextRunBuilder 生成竖向 run；另用无 vmtx 字体比较拉丁字形位图尺寸
- **THEN** 高度为各字形纵向 advance 之和；拉丁字形位图宽高互换（旋转后），CJK 不旋转
