# Spec Delta: f-ui/layout

## ADDED Requirements

### Requirement: RTL 布局方向
系统 SHALL 通过 `UiOptions.layoutDirection = LayoutDirection.Rtl`（并进入 `UiEnv`）镜像 Row 主轴排列与对齐、Column/Stack 水平对齐以及文本 Start/End 对齐，LTR 保持默认不变。

#### Scenario: RTL 行镜像与文本右对齐
- **WHEN** 在 Rtl 方向下布局 Row([A(40vp), B(60vp)]) 且宽度 100vp，并放置默认 textAlign 文本
- **THEN** A 位于右侧 x=60、B 位于左侧 x=0；默认文本靠右绘制
