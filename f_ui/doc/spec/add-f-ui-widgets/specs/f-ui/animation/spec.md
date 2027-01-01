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
系统 SHALL 为 `Dialog`、`Menu`、`Tooltip`、`Accordion`、`BladeView`、`Tabs` 与 List/Table 选择/展开提供默认过渡（淡入/滑入/高度或偏移展开），遵守 `reduceMotion` 与节点销毁清理；测试可用可注入时钟推进。

#### Scenario: Dialog 打开动画
- **WHEN** `Dialog` 从关闭变为打开
- **THEN** 遮罩与对话框按默认过渡在设定时长内到达目标透明度，期间背景已不可交互

#### Scenario: 销毁清理
- **WHEN** 动画中的节点被从树移除
- **THEN** 对应动画任务被取消且不访问已释放节点
