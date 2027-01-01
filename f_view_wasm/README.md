# f_view_wasm

wasm 端平台驱动（普通单包 `fountain::f_view_wasm`），实现 `f_view_core` 的 `PlatformDriver`：宿主经 `WasmHost` 注入（浏览器由 JS 胶水实现，测试用 `MemoryWasmHost`），Canvas 上屏与 DOM 事件经 `WasmEventCodec`/`WasmEventCoalescer`/`WasmHandlerRegistry` 桥接。

- `src/WasmHost.cj`：`WasmHost` 接口与 `MemoryWasmHost` 假宿主（记录呈现帧、时钟、字体）。
- `src/WasmDriver.cj`：`WasmPlatformDriver`（metrics/DPR、present 字节、wakeup、nowMs、prepareText、dispose；`onPointer/onWheel/onKey/onFocus/onClose`）。
- `src/WasmBridge.cj`：事件编码映射、handler id 表、高频 pointermove/wheel/resize 合并器。
- `js/f_view_wasm.js`：浏览器 Canvas 2D + DOM 事件胶水模板（rAF 合并、putImageData、pointer/key/wheel/resize/focus/close、字体读取）。
- `wasm_adapter/WasmJsHost.cj`：cjcj `wasm32-js` 适配层模板（JS 导入函数 `fview_js_present/wakeup/now_ms/load_font` 与 `fview_js_clip_write/read`）。
- 服务：`WasmPlatformDriver` 实现 `PlatformClipboard`（经 `WasmHost.readClipboardBytes/writeClipboardBytes`，`MemoryWasmHost` 内存剪贴板、JS 侧 `createClipboardHost()` 使用 `navigator.clipboard` 并回退内存缓存）与 `PlatformIme`（记录光标矩形、`onImePreedit/onImeCommit/onImeCancel` 与 `WasmEventCodec.ime*`；JS 侧 `attachImeInput()` 通过隐藏输入框 `compositionupdate/compositionend` 触发）。

## 工具链与验证

- 原生逻辑测试（WSL）：`source /mnt/d/docs/work/cangjie/cangjie.sh && cd f_view_wasm && cjpm test` → 3/3 通过。
- cjcj 0.0.9 wasm 编译（WSL）：`source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh`，`CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx`，`cjpm build --target wasm32-js` → 成功，产物 `target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm`（需在 `cjpm.toml` 的 `[target.wasm32-js.bin-dependencies]` 配置 stdx 静态路径；`f_gfx` 也补充了该节以解析 `stdx.compress.zlib`）。
- 未验证：浏览器运行（CSP `wasm-unsafe-eval`、胶水与 Cangjie 导出函数接线由浏览器验收），`wasm_adapter` 的导出名以 cjcj 实际导出约定为准。
