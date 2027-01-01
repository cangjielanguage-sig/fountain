# Spec Delta: f-ui/style

## Purpose

补充径向渐变样式契约。

## ADDED Requirements

### Requirement: 径向渐变背景
系统 SHALL 提供 `Modifier.radialGradient(colors, radius)`，少于 2 个颜色时抛 `UiException`；`ResolvedStyle.radialGradient` 保存颜色序列与半径，局部 `background(color)` 或 `backgroundGradient` MUST 清除径向渐变，反向亦然；绘制以节点中心为圆心、`radius`（vp，为 0 时取宽高一半）为半径构造 `Brush.radial` 填充矩形或圆角矩形。

#### Scenario: 径向渐变解析与像素
- **WHEN** 60×60 节点使用红→蓝径向渐变（半径 30vp）并渲染
- **THEN** 中心像素比角点更红、角点比中心更蓝；单色参数抛 `UiException`
