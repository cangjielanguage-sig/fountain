# Spec Delta: f-ui/drag-drop

## Purpose

定义 `f_ui` 的控件级拖拽交互：拖拽源、放置目标、阈值、指针捕获、事件阶段命中与回调契约（不含系统跨窗文件拖放）。

## ADDED Requirements

### Requirement: 拖拽源与放置目标
系统 SHALL 提供 `Draggable(payload, child, onDragStart, onDragEnd)` 与 `DropTarget(onDrop, accepts, child)` 控件；按下后移动超过阈值（默认 4vp）开始拖拽并捕获指针；经过可接受目标时高亮/记录悬停目标，释放时调用 `onDrop(DragEvent)` 或取消；拖拽结束 MUST 清理捕获与悬停态。

#### Scenario: 超过阈值开始拖拽
- **WHEN** 在 `Draggable` 上按下移动 2vp 后抬起
- **THEN** 不进入拖拽，不触发 `onDragStart`/`onDrop`，普通点击可发生

#### Scenario: 拖拽到目标并放置
- **WHEN** 按住 `Draggable(payload="a")` 移动超过阈值进入 `DropTarget(accepts)` 范围后释放
- **THEN** `onDragEnd` 报告已放置，目标 `onDrop` 收到含 payload 与释放物理坐标的 `DragEvent`

#### Scenario: 不接受或取消
- **WHEN** 拖到 `accepts` 返回 false 的目标上释放，或按 Esc 取消
- **THEN** 不触发 `onDrop`，`onDragEnd` 报告取消且目标高亮消失

### Requirement: 拖拽绘制与命中
系统 SHALL 在拖拽期间通过浮层绘制拖拽反馈（支持自定义预览或默认半透明占位），拖拽层不破坏底层布局；释放命中以顶层浮层坐标和 `DropTarget` 几何为准，不穿透模态遮罩。

#### Scenario: 拖拽浮层与模态
- **WHEN** Dialog 打开（模态）时拖动其内部 `Draggable`
- **THEN** 只能命中 Dialog 内目标，背景 `DropTarget` 不被命中

### Requirement: 拖拽与滚动/选择协同
系统 SHALL 在拖拽开始后抑制同一指针序列的点击与滑动，`ScrollView` 内默认不让拖拽源抢占滚动（可配置 `dragHandle` 或长按）；拖拽事件按帧合并坐标并保持跨帧状态。

#### Scenario: 拖拽不触发点击
- **WHEN** 从按钮内 `Draggable` 拖出后释放
- **THEN** 按钮 `onClick` 不触发，仅触发拖拽回调
