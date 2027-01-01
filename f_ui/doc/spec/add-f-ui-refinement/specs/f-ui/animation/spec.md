# Spec Delta: f-ui/animation

## Purpose

补充控件状态变化的默认微过渡契约。

## ADDED Requirements

### Requirement: 控件状态默认微过渡
系统 SHALL 在 `Tabs`/`List`/`TableView`/`Tree`/`Accordion`/`BladeView` 等控件的选中键、展开键、勾选或值变化时，以 `theme.motion.fast` 启动 opacity 从 0.86 到 1.0 的默认过渡，并在 `reduceMotion` 时跳过（不增加 `animationsStarted`）。

#### Scenario: 选中变化微过渡与 reduceMotion
- **WHEN** 切换 Tabs 的选中项并推进时钟
- **THEN** 起始 opacity 小于 0.95、中间值上升、结束后为 1 且 `isAnimating()` 为 false；`reduceMotion` 下 opacity 立即为 1 且不产生动画
