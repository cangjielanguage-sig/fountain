# Spec Delta: f-view/windows

## ADDED Requirements

### Requirement: Windows 原生无障碍通知
系统 SHALL 在 Windows 驱动更新语义时调用 `NotifyWinEvent(EVENT_OBJECT_NAMECHANGE/REORDER, hwnd, OBJID_CLIENT, ...)` 并在 announce 时触发可访问名称/通知事件；无窗口时安全忽略。

#### Scenario: Windows 通知调用
- **WHEN** Windows 驱动 updateSemantics/announce
- **THEN** 调用不崩溃、内存快照与能力位 `supportsAccessibility` 为 true
