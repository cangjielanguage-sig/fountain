# Spec Delta: f-ui/style

## Purpose

补充每边边框圆角契约。

## ADDED Requirements

### Requirement: 每边边框圆角
系统 SHALL 提供 `Modifier.borderRadiusEach(topLeft, topRight, bottomRight, bottomLeft)` 与 `ResolvedStyle` 的四角半径（px），并保持统一 `borderRadius(vp)`/角色/状态/动画圆角同时设置四角；背景、渐变、径向渐变、玻璃回退、描边与阴影 MUST 按四角半径路径绘制，相邻边半径之和超过对应边长时 MUST 按 CSS 规则等比缩小全部圆角，圆角外的背景像素保持透明/未绘制。

#### Scenario: 非对称圆角像素与解析
- **WHEN** 对 40×40 节点应用 `borderRadiusEach(topLeft: 20vp, topRight: 0, bottomRight: 0, bottomLeft: 0)` 并填充纯色
- **THEN** 左上角 (2,2) 未被填充，右上角/左下角/右下角保持矩形填充；`resolvedStyleOf` 报告四角半径 tl=20、tr=br=bl=0；统一 `borderRadius(10vp)` 仍报告 radiusPx=10 且四角均为 10
