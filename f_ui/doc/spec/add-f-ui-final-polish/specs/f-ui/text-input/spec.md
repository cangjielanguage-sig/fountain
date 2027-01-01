# Spec Delta: f-ui/text-input

## Purpose

补充按字形精确测量的文本选区与光标契约。

## ADDED Requirements

### Requirement: 按字形精确的文本选区与光标
系统 SHALL 在字体已登记时用 `TextMeasurer`/`ParagraphLayout` 的真实字形 advance 与行高计算 TextField/TextArea 的行盒、光标 x 位置、选区高亮矩形、鼠标命中的字节索引、上下行移动落点与 IME 光标矩形；字体未登记时 MUST 回退到 8vp/rune 与 20vp 行高的近似并保持既有行为；密码模式 MUST 按 rune 映射为星号显示且点击/选区偏移与原文对应；`UiApp.caretRectOf(path)` SHALL 返回当前光标矩形（px）。

#### Scenario: 比例字形下点击与拖选按真实 advance 映射
- **WHEN** 使用登记字体（字符 advance 不等于 8vp，例如 0.5em/1em）的 TextField 输入 "iiWW"，点击第一/第二个字符的视觉中心并拖选
- **THEN** 光标落在按累计字形 advance 计算的字节边界，`caretRectOf` 的 x 等于 padding 加上前缀字形 advance 之和，选区替换范围与点击位置一致

#### Scenario: 多行行高与上下行移动按字形度量
- **WHEN** 使用登记字体（字号 16vp、行高 1.4，行高 22.4px）的 TextArea 输入 "ab\nWW" 并点击第二行、按 ArrowUp
- **THEN** 第二行行盒位于 y=padding+22.4，上下行移动保持按字形宽度的水平落点，跨行选区高亮覆盖正确行盒

## REMOVED Requirements

### Requirement: TextArea 跨行选区与按行导航
**Reason**: 由“按字形精确的文本选区与光标”替代等宽 8vp/行高 20vp 近似描述。
**Migration**: 现有调用方无需改动；未登记字体时仍保留 8vp/20vp 回退。
