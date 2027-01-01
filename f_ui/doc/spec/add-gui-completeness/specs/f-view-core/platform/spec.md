# Spec Delta: f-view-core/platform

## ADDED Requirements

### Requirement: 平台无障碍服务接口与各端对齐
系统 SHALL 在 `f_view_core.platform` 提供可选 `PlatformAccessibility` 接口（`updateSemantics(nodes)`/`announce(text)`），`PlatformInfo` 增加 `supportsAccessibility`；`ViewSession` MUST 在语义变化/每帧把 `UiApp.semantics()` 同步给实现该接口的驱动；假驱动与各平台驱动（Linux/Windows/Android/HarmonyOS/macOS/iOS/watchOS/wasm）MUST 对齐能力位并提供内存记录实现（`FakePlatformDriver` 与测试可读最新语义/播报）。

#### Scenario: 会话语义同步与能力位
- **WHEN** FakePlatformDriver 会话挂载含 Button/Text 的界面并渲染一帧，随后触发 announce
- **THEN** 假驱动记录到最新语义节点（含 button 角色与 bounds），announce 文本被记录；各平台驱动描述中的 supportsAccessibility 与其实现一致
