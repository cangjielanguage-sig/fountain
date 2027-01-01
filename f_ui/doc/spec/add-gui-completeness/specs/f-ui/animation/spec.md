# Spec Delta: f-ui/animation

## ADDED Requirements

### Requirement: Animated 多类型插值、弹簧与性能基准
系统 SHALL 提供 `AnimatedColor`、`AnimatedTransform`、`AnimatedSize` 与 `Animated(..., spring: Some(SpringSpec))`：颜色按通道、Transform 按平移/缩放/旋转分量、尺寸按宽高线性插值并支持中途续接；弹簧模式 MUST 按刚度和阻尼推进至目标并满足收敛阈值后停帧；新增可重复运行的 `ui-animated-frame-16ms` 性能基准用例。

#### Scenario: 颜色/Transform 插值、弹簧收敛与基准
- **WHEN** 目标颜色/Transform 变化推进 100ms；弹簧目标从 0 变 100 逐帧推进至稳定；运行动画帧基准
- **THEN** 颜色/Transform 中间值为起止线性中点（缓动后）；弹簧单调靠近并在阈值内静置、`isAnimating()` 变 false；基准产出中位数/P95 且通过预算
