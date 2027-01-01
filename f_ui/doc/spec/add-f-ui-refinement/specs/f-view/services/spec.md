# Spec Delta: f-view/services

## Purpose

补充 Linux X11 跨应用 CLIPBOARD 选择协议契约。

## ADDED Requirements

### Requirement: Linux X11 CLIPBOARD 选择协议
系统 SHALL 在 Linux 驱动的 `PlatformClipboard` 中实现 X11 CLIPBOARD 选择协议：`writeBytes` 缓存字节并 `XSetSelectionOwner(CLIPBOARD)`；收到 `SelectionRequest` 时以 `UTF8_STRING`（或 `TARGETS` 返回支持类型列表）通过 `XChangeProperty` 写属性并回发 `SelectionNotify`；非属主 `readBytes` 通过 `XConvertSelection` 请求并等待 `SelectionNotify` 后用 `XGetWindowProperty` 读取同一窗口属性并清理；收到 `SelectionClear` 时清除所有权与缓存；保留自属主内存快速路径与 300ms 读取超时。

#### Scenario: 双驱动跨窗口剪贴板往返
- **WHEN** 驱动 A 写入 UTF-8 文本并后台轮询事件，驱动 B 调用 `ClipboardText.readText`
- **THEN** B 读取到与 A 写入一致的文本（WSL 真实 X 显示 :0 验证）
