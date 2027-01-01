# Design: add-f-view-wasm-font-clipboard

## 字体加载

- Cangjie 全局字体表 `gEntryFonts: Option<HashMap<String, Array<Byte>>>` 延迟初始化，避免 wasm 模块初始化阶段依赖集合构造。
- `fview_register_font(familyPtr, familyLen, dataPtr, dataLen)` 从 wasm 线性内存复制 family 与 TTF 字节入表；返回 1 成功、0 非法输入/异常；`fview_font_count()` 返回已注册数。
- `fview_init` 遍历字体表构造 `Array<WasmFont>` 传入 `WasmDriverOptions(fonts: ...)`；`WasmPlatformDriver.prepareText` 逐个 `engine.register(bytes, family)`（无效字体被 try/catch 忽略）；因此字体需在 `fview_init` 前注册。
- JS：`toBytes()` 支持字符串/ArrayBuffer/TypedArray/数组；`registerFont(family, bytes)` 用 `malloc` 写入 family/data 两个缓冲区后调用导出并 `free`；`api.registerFont` 暴露；`options.fonts = [{family, bytes}]` 在返回前批量注册。
- 测试字体：`js/selftest/make_test_font.mjs` 移植 `f_ui/src/FontFixtures_test.cj` 的 `makeUiFont` 最小 TTF（head/hhea/maxp/hmtx/loca/glyf/cmap format 4），扩展映射数字、`Count` 字母、`A/B`、`中/文/你/好` 到 6 个方框字形，使演示按钮与 TextField 文本可在浏览器中实际栅格化。

## 剪贴板读取

- `WasmJsHost.readClipboardBytes()`：调用 `fview_js_clip_read(): CPointer<Byte>`；空指针/长度 0/超过 16 MiB 返回 None；否则读前 4 字节小端长度（`[u32][bytes]`）并复制字节为 `Array<Byte>`。
- `fview_wasm_runtime.js`：`state.clipboard` 初始为 `toBytes(options.clipboard)`；`fview_js_clip_read` 非空时调用 `writeHostBuffer(bytes)`：复用/扩容 `state.hostBufferPtr`（`malloc/free`），写入 `[u32 len][bytes]` 并返回指针；`fview_js_clip_write` 继续把 Cangjie 写出的字节存入 `state.clipboard`；`api.setClipboard/getClipboard`；`api.shutdown()` 释放宿主缓冲区。
- 粘贴链路：TextField 聚焦后 `Ctrl+V` → Session/UiApp 调用 `ClipboardService.readBytes` → `WasmPlatformDriver.readBytes` → `JsWasmHost.readClipboardBytes` → `fview_js_clip_read` 读当前 JS 剪贴板内容。
