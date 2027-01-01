# Spec Delta: f-ui/interaction

## ADDED Requirements

### Requirement: Tooltip 目标包装、淡入与浮层 z-index 栈
系统 SHALL 提供 `Tooltip(target: Widget, message, delayMs, key)` 把悬停触发绑定到任意目标控件；Tooltip 显示时 MUST 按主题快速动效淡入（`reduceMotion` 立即不透明，`tooltipOpacity(path)` 可查）；`Modifier.zIndex` SHALL 参与浮层排序，多个 Dialog/Menu/Tooltip 同开时按 zIndex 稳定绘制、模态/Esc 取最高 zIndex 的 Dialog。

#### Scenario: 目标包装 hover 与 z-index 排序
- **WHEN** 在按钮目标上使用 `Tooltip(target, "Tip", delayMs: 200)` 悬停并推进时钟；同时打开两个不同 zIndex 的 Menu
- **THEN** 延迟后 Tooltip 淡入（中途透明度 <1，结束后=1）且移出隐藏；高 zIndex 菜单的像素覆盖低 zIndex 菜单，Esc/外部点击按最高层处理
