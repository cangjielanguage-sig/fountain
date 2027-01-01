# Spec Delta: f-view/wasm

## ADDED Requirements

### Requirement: wasm DOM 无障碍桥
系统 SHALL 在 `js/f_view_wasm.js` 与 wasm 驱动间提供无障碍桥：语义更新渲染隐藏 ARIA 树/可聚焦元素，announce 写入 aria-live 区域；`MemoryWasmHost` 与 JS 宿主对齐测试。

#### Scenario: wasm 宿主 ARIA 更新
- **WHEN** wasm 驱动收到语义快照与播报
- **THEN** 宿主记录的 ARIA 节点/播报文本更新，能力位声明原生无障碍
