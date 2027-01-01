# Spec Delta: f-view/linux

## ADDED Requirements

### Requirement: Linux X11 无障碍桥
系统 SHALL 在 Linux X11 驱动更新语义时设置窗口无障碍属性（`_FOUNTAIN_A11Y_TREE`/`_NET_WM_NAME`）并在 announce 时更新 `_FOUNTAIN_A11Y_ANNOUNCE` 属性，触发 PropertyNotify；确保 X11 FFI 安全。

#### Scenario: X11 属性更新
- **WHEN** Linux 驱动 updateSemantics/announce
- **THEN** 窗口属性成功写入且不崩溃，内存快照同步
