# Proposal: add-f-view-wasm-font-clipboard

## Why

上一步已让浏览器 wasm 应用可运行，但 `fview_js_load_font`/`fview_js_clip_read` 仍返回空：演示界面没有字体，文字不渲染；剪贴板读取路径（Ctrl+V）也拿不到宿主内容。

## What Changes

- 字体加载：`WasmEntry.cj` 新增 `@C` 导出 `fview_register_font(familyPtr, familyLen, dataPtr, dataLen)` 与 `fview_font_count()`，全局字体表在 `fview_init` 时转为 `WasmDriverOptions.fonts` 注入 `TextEngine`（必须在 `fview_init` 前注册）；`fview_wasm_runtime.js` 新增 `app.registerFont(family, bytes)` 与 `options.fonts`。
- 剪贴板读取：`JsWasmHost.readClipboardBytes()` 调用 `fview_js_clip_read()`，按 `[u32 小端长度][UTF-8 字节]` 约定从 wasm 线性内存读取；`fview_wasm_runtime.js` 实现 `fview_js_clip_read`（复用宿主缓冲区 `writeHostBuffer`，`shutdown` 释放），提供 `app.setClipboard(data)` / `app.getClipboard()` 与 `options.clipboard`。
- 自动测试：`make_test_font.mjs`（与 `f_ui` 合成字体同构，映射按钮文本和中/文/你/好等）供浏览器自测；`browser_app` 新增 registerFont/fontCount、按钮字形像素、Ctrl+V 粘贴断言（14 → 17 项）。
- 文档/验证/技能同步。

## Impact

- 仅 `f_view_wasm` 适配层、JS 运行时与测试；不改 `f_ui`/`f_view_core`。
