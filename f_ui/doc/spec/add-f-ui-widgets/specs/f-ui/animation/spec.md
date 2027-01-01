# Spec Delta: f-ui/animation

## Purpose

定义 `f_ui` 的动画与过渡系统：缓动/弹簧规格、节点属性插值、按需帧调度、减少动态效果与确定性测试时钟。

## ADDED Requirements

### Requirement: 动画规格与缓动
系统 SHALL 提供 `Easing`（Linear、EaseIn、EaseOut、EaseInOut、CubicBezier(x1,y1,x2,y2)）、`SpringSpec(stiffness, damping)`、`TransitionSpec(durationMs, easing)` 与动画时钟接口；提供 `Modifier.transition(spec)`、`Transition` 包装与 `Animated` 包装，对可插值属性（opacity、背景色、边框色/宽度、圆角、玻璃参数、尺寸偏移）在值变化时生成过渡。

#### Scenario: 缓动边界与插值
- **WHEN** 对 `EaseInOut` 在 t=0、0.5、1 采样
- **THEN** 结果分别为 0、0.5、1 且单调；非法 `CubicBezier` 控制点抛出可判别 `UiException`

#### Scenario: 属性变化触发过渡
- **WHEN** 节点的 `opacity` 从 1.0 变为 0.0 且带 200ms 过渡，随后推进时钟 100ms
- **THEN** 中间 opacity 约等于缓动(0.5)插值结果，结束后精确为 0.0

### Requirement: 帧调度与空闲停帧
系统 SHALL 仅在存在活动动画或过渡时请求下一帧；所有动画收敛后停止调度并不产生额外绘制；`ViewSession` 依据驱动 `wakeup`/超时驱动帧循环；存在无限循环动画时 MUST 提供可停止入口并在 `dispose` 时取消。

#### Scenario: 动画结束停止重绘
- **WHEN** 300ms 过渡完成后再推进 10 帧且无其他脏状态
- **THEN** `UiStats.paints` 不再增长、`requestFrame` 不再被调用

#### Scenario: 过渡中断改目标
- **WHEN** 200ms 过渡进行到一半时目标值反向修改
- **THEN** 动画从当前插值继续过渡到新目标，不跳到旧起点

### Requirement: 减少动态效果
系统 SHALL 在 `UiEnv.reduceMotion=true`（来自 `WindowMetrics.reduceMotion`）时跳过或立即完成非必要过渡，但保持最终状态正确并触发必要重绘；关键状态变化（焦点/值变化）仍即时可见。

#### Scenario: reduceMotion 即时完成
- **WHEN** `reduceMotion=true` 时触发 300ms 过渡
- **THEN** 该过渡在同一帧直接到达目标值且不产生后续动画帧

### Requirement: 控件过渡动画
系统 SHALL 为 `Dialog`、`Menu`、`Tooltip` 在 `isOpen` 由 false 变为 true 时提供默认淡入过渡（使用 `theme.motion.fast`，从 0 到 1 透明度），并遵守 `reduceMotion`（跳过过渡直接到达最终状态）与节点销毁清理（移除节点时清除其动画轨道与覆盖值）；其他控件（Accordion/BladeView/Tabs/List/Table 等）的展开/选中等变化可通过 `Modifier.transition(spec)` 驱动节点属性过渡（opacity/background/borderColor/radius），默认即时切换。测试可用 `setClockMs`/`advanceClockMs` 注入确定性时钟推进。

#### Scenario: Dialog 打开动画
- **WHEN** `Dialog` 从关闭变为打开且未开启 reduceMotion
- **THEN** 起始帧解析透明度接近 0，推进时钟中间态介于 0 与 1 之间，过渡结束后回到 1 且不再产生动画帧

#### Scenario: 销毁清理
- **WHEN** 动画中的节点被从树移除后继续推进时钟并执行帧
- **THEN** 对应动画被取消，`isAnimating()` 返回 false，不访问已释放节点

#### Scenario: 动态减少动态效果
- **WHEN** 过渡进行中调用 `setEnvironment(reduceMotion: true)`
- **THEN** 活动过渡立即完成到目标值并停止后续动画帧

### Requirement: 确定性动画时钟
系统 SHALL 提供 `UiApp.setClockMs(ms)`、`advanceClockMs(ms)`、`clearClockOverride()` 与 `isAnimating()` 公开入口，使测试与非实时环境可确定性推进过渡；`UiStats` 记录 `animationsStarted`/`animationsCompleted`。

#### Scenario: 时钟注入与统计
- **WHEN** 测试调用 `setClockMs(0)` 触发过渡并推进 200ms 完成
- **THEN** 采样值按缓动函数精确插值，`animationsStarted >= 1`、`animationsCompleted >= 1`
