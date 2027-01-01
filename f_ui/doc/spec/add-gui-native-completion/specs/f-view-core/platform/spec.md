# Spec Delta: f-view-core/platform

## ADDED Requirements

### Requirement: 无障碍原生通知桥对齐
系统 SHALL 在 `PlatformAccessibility` 上声明方法 `supportsNativeAnnounce(): Bool`（内存实现返回 false），并在 wasm 驱动接入 DOM ARIA/aria-live、Apple 垫片接入 NSAccessibility/UIAccessibility 通知、Windows 调用 `NotifyWinEvent`、Linux 写入 X11 无障碍属性/通知；无原生桥时仍保留内存记录并通过测试验证各驱动能力位与调用不崩溃。

#### Scenario: 原生通告调用与回退
- **WHEN** 会话更新语义并调用 announce；wasm JS 宿主记录 ARIA 节点/播报，Windows/Linux/Apple 驱动调用对应本机通知接口
- **THEN** 原生桥函数被调用且内存快照保持同步；无原生桥的驱动安全回退
