# Spec Delta: f-view/wasm

## ADDED Requirements

### Requirement: wasm 字体加载入口
系统 SHALL 导出 `fview_register_font(familyPtr, familyLen, dataPtr, dataLen)` 与 `fview_font_count()`；`fview_init` MUST 将已注册字体通过 `WasmDriverOptions.fonts` 注入 `TextEngine`；JS 运行时 SHALL 提供 `registerFont(family, bytes)` 与 `options.fonts`。注册合成 TTF 后，演示按钮文字 MUST 出现实际字形像素。

#### Scenario: 注册字体并渲染字形
- **WHEN** 在无头浏览器中先 `app.registerFont("Sans", makeUiFont())`（`fontCount()==1`）再 `fview_init` 并绘制首帧
- **THEN** 按钮区域（8,56,160,40）出现 >10 个亮色字形像素，证明字体已注册且字形栅格化

### Requirement: wasm 剪贴板读取入口
系统 SHALL 实现 `env.fview_js_clip_read` 导入：以 `[u32 小端长度][字节]` 写出当前 JS 剪贴板内容并返回 wasm 内存指针（空内容返回 0）；`JsWasmHost.readClipboardBytes()` MUST 解析该格式；JS 运行时 SHALL 提供 `setClipboard(data)`、`getClipboard()` 与 `options.clipboard`，并在 `shutdown` 释放宿主缓冲。聚焦 TextField 后按 Ctrl+V MUST 将宿主剪贴板内容写入控件。

#### Scenario: 宿主剪贴板经 Ctrl+V 粘贴
- **WHEN** 浏览器自测聚焦 TextField 并输入「你好a」，调用 `app.setClipboard("AB")` 后发送 Ctrl+V 并推进一帧
- **THEN** 语义树中 TextField 的值为「你好aAB」
