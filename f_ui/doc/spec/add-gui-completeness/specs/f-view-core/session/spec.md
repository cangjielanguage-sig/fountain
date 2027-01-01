# Spec Delta: f-view-core/session

## ADDED Requirements

### Requirement: ViewSession 无障碍语义同步
系统 SHALL 在 `ViewSession` 帧循环中当 UI 语义变化时调用驱动的 `PlatformAccessibility.updateSemantics`，并暴露 `ViewSession.accessibilityService()`（或等价查询）供测试检查；无无障碍能力驱动 MUST 安全跳过。

#### Scenario: 语义变化触发同步
- **WHEN** 会话首次渲染并随后修改信号改变按钮文本，连续推进帧
- **THEN** 驱动收到的语义快照同步更新为新标签，且不重复在无变化帧中发送相同快照
