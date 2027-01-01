# Spec Delta: f-ui/interaction

## Purpose

补充跨行文本选区/按行导航、Menu 锚定翻转与 Tooltip 延迟显示契约。

## ADDED Requirements

### Requirement: TextArea 跨行选区与按行导航
系统 SHALL 为 `TextArea` 提供按行文本索引映射（行高 20vp、等宽 8vp 近似并落到 rune 边界）、跨行拖动选区及逐行选区高亮；`ArrowUp`/`ArrowDown` MUST 在行间保持列位置移动光标、`Shift+Up/Down` 扩选、`Home`/`End` 定位到当前行首尾，选区替换/删除按跨行范围生效。

#### Scenario: 跨行拖选替换与上下键扩选
- **WHEN** 在 "ab\ncd\nef" 上从第 0 行第 1 列拖到第 2 行第 1 列并输入 "X"
- **THEN** 文本变为 "aXf"；用上下键移动后 `Shift+ArrowDown` 选中跨行范围并 Backspace 得到 "ab\ncf"

### Requirement: Menu 锚定翻转与 Tooltip 延迟显示
系统 SHALL 支持 `Menu(anchorX, anchorY)` 以锚点在视口内定位，右/下溢出时 MUST 向左/上翻转并夹在视口内，绘制、命中与外部点击判定使用同一浮层矩形；`Tooltip(show, message, delayMs)` MUST 在打开后按 UI 时钟延迟 `delayMs` 再显示、任意指针按下立即隐藏并支持边缘避让，`UiApp.tooltipShown(path)` 可查询可见性。

#### Scenario: 菜单锚定翻转
- **WHEN** 在 200×150 视口以锚点 (180,130) 打开 100×60 菜单并点击第二行
- **THEN** 菜单翻转到 (80,70)，点击 (100,112) 选中第二项；锚点 (10,10) 不溢出时按原位命中第一行

#### Scenario: Tooltip 延迟、翻转与按下隐藏
- **WHEN** 200ms 延迟 Tooltip 打开并推进时钟 100/250ms，随后在视口内按下指针
- **THEN** 100ms 时不可见、250ms 后可见且右溢出翻转到左边缘；按下后立即不可见，重新打开后重新计时
