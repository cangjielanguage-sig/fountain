# Spec Delta: f-ui/animation

## Purpose

补充 Animated 声明式插值包装契约。

## ADDED Requirements

### Requirement: Animated 包装
系统 SHALL 提供 `Animated(target: Float64, builder: (Float64) -> Widget, spec: TransitionSpec, key)` 与 `WidgetKind.Animated`：首次构建以 `target` 调用 builder 不播动画；`target` 变化时从当前显示值按 `spec.durationMs` 与 `spec.easing` 用 UI 时钟插值并逐帧以插值结果重建子控件；`reduceMotion=true` 或 `durationMs<=0` 时 MUST 直接跳到终值；动画完成后 MUST 到达精确终值并停止帧调度（`isAnimating()` 为 false，空闲帧不重绘）；动画中途修改目标 MUST 从当前显示值续接到新目标并计入 `animationsStarted`/`animationsCompleted`。

#### Scenario: 确定性时钟插值与停帧
- **WHEN** `Animated` 目标由 0 改为 100（200ms、EaseInOut，先注入确定性时钟），推进 100ms 与 200ms 后各渲染一帧
- **THEN** 首帧子控件宽度为 0，100ms 时宽度为 50，200ms 后宽度为 100 且 `isAnimating()` 为 false、后续空闲帧不增加 paints；`reduceMotion` 应用在目标变化后首帧宽度直接为 100
