# Spec Delta: f-ui/drag-drop

## ADDED Requirements

### Requirement: 拖拽自动滚动横向、加速与惯性
系统 SHALL 在拖拽时同时支持 ScrollView 的左右与上下边缘区自动滚动（List/TableView 支持上下），按住边缘时间越长单帧步进越大（加速曲线），离开边缘或释放后 MUST 保留速度并以衰减惯性继续滚动直至停止；`ScrollView` MUST 支持 `ScrollController` 与 `UiApp.scrollOffsetX(path)` 横向偏移。

#### Scenario: 横向边缘滚动、加速与惯性
- **WHEN** 拖拽指针停在 400vp 宽内容/200vp 宽 ScrollView 右边缘区，逐帧推进若干帧后移出并释放
- **THEN** `scrollOffsetX` 逐帧增大、相邻帧增量随按住时间上升；释放后若干帧仍递减增长并最终停止；垂直边缘同样呈现加速
