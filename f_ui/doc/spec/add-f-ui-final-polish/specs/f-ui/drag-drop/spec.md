# Spec Delta: f-ui/drag-drop

## Purpose

补充拖拽与可滚动容器自动滚动协同契约。

## ADDED Requirements

### Requirement: 拖拽自动滚动协同
系统 SHALL 在拖拽进行中、指针位于承载指针的最近 `ScrollView`/`List`/`TableView` 上/下边缘区（28vp）内时自动滚动该容器：每次指针移动与每帧推进至少 4vp、至多 8vp（按进入深度线性）；滚动后命中测试与 `DropTarget` 判定 MUST 使用最新滚动偏移对应的布局位置；指针离开边缘区、离开容器或拖拽结束后 MUST 停止自动滚动。

#### Scenario: 拖拽到边缘自动滚动并命中新位置目标
- **WHEN** 在 `ScrollView`（高 80vp）内拖拽一个 Draggable 并把指针移到容器底部边缘区，连续推进若干帧
- **THEN** `scrollOffset` 逐帧增大，滚动后原先在视口外的 DropTarget 接管命中并在释放时触发 `onDrop`；指针移回中部或释放后偏移停止增长；对 `List` 拖拽悬停底部边缘同样逐帧滚动
