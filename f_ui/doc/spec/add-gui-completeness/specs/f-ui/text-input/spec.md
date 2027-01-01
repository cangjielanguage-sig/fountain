# Spec Delta: f-ui/text-input

## ADDED Requirements

### Requirement: 输入控件滚动视口与密码选区高亮
系统 SHALL 为 TextField 提供水平滚动视口、为 TextArea 提供水平与垂直滚动视口，光标移动/输入/点击 MUST 自动保持光标可见，绘制 MUST 裁剪到内容区，`UiApp.inputScrollOf(path)` SHALL 返回当前滚动偏移 (x,y)；密码模式 MUST 按星号字形布局映射选区并绘制选区高亮（不再跳过）。

#### Scenario: 长文本输入滚动与密码选区像素
- **WHEN** 在 60vp 宽 TextField 中输入超宽文本并把光标移到末尾；在密码 TextField 中拖选部分星号
- **THEN** `inputScrollOf` 显示横向偏移 >0 且 `caretRectOf` 落在内容区内；密码选区区域出现非背景的主色高亮像素，替换后原文字符被替换
