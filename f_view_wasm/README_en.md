# f_view_wasm

WebAssembly platform driver (regular package `fountain::f_view_wasm`) implementing `f_view_core`'s `PlatformDriver`: the host is injected via `WasmHost` (JS glue in the browser, `MemoryWasmHost` in tests); Canvas presentation and DOM events are bridged by `WasmEventCodec`/`WasmEventCoalescer`/`WasmHandlerRegistry`.

- `src/WasmHost.cj`: `WasmHost` interface and `MemoryWasmHost` test double (presented frames, clock, fonts).
- `src/WasmDriver.cj`: `WasmPlatformDriver` (metrics/DPR, present bytes, wakeup, nowMs, prepareText, dispose; `onPointer/onWheel/onKey/onFocus/onClose`).
- `src/WasmBridge.cj`: event codec, handler id table, coalescer for high-frequency pointermove/wheel/resize.
- `js/f_view_wasm.js`: browser Canvas 2D + DOM event glue template (rAF coalescing, putImageData, pointer/key/wheel/resize/focus/close, font loading).
- `wasm_adapter/WasmJsHost.cj`: cjcj `wasm32-js` adapter template (JS imports `fview_js_present/wakeup/now_ms/load_font` plus `fview_js_clip_write/read`).
- Services: `WasmPlatformDriver` implements `PlatformClipboard` (via `WasmHost.readClipboardBytes/writeClipboardBytes`; `MemoryWasmHost` in-memory clipboard, JS `createClipboardHost()` uses `navigator.clipboard` with in-memory fallback) and `PlatformIme` (records cursor rect, `onImePreedit/onImeCommit/onImeCancel` + `WasmEventCodec.ime*`; JS `attachImeInput()` hooks hidden-input `compositionupdate/compositionend`).

## Toolchains and verification

- Native logic tests (WSL): `source /mnt/d/docs/work/cangjie/cangjie.sh && cd f_view_wasm && cjpm test` -> 3/3 passed.
- cjcj 0.0.9 wasm build (WSL): `source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh`, `CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx`, `cjpm build --target wasm32-js` -> success; artifact `target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm` (requires `[target.wasm32-js.bin-dependencies]` in `cjpm.toml`; `f_gfx` also gained that section to resolve `stdx.compress.zlib`).
- Not verified: browser runtime (CSP `wasm-unsafe-eval`, glue/export wiring to be validated in browser); `wasm_adapter` export names follow the actual cjcj export convention.
