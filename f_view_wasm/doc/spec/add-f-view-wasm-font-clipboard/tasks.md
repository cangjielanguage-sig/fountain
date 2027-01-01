# Tasks: add-f-view-wasm-font-clipboard

- [x] 1. `fview_register_font`/`fview_font_count` 与 `WasmDriverOptions.fonts` 接入
- [x] 2. `JsWasmHost.readClipboardBytes` 解析 `fview_js_clip_read` 长度前缀缓冲
- [x] 3. `fview_wasm_runtime.js` registerFont/setClipboard/getClipboard 与宿主缓冲区
- [x] 4. `make_test_font.mjs` 与 `browser_app` 字体/粘贴断言（14→17）
- [x] 5. 重建 wasm、WSL/Windows 自动自测、文档/技能/归档
