# f_view_wasm

WebAssembly platform driver (regular package `fountain::f_view_wasm`) implementing `f_view_core`'s `PlatformDriver`: the host is injected via `WasmHost` (JS glue in the browser, `MemoryWasmHost` in tests); Canvas presentation and DOM events are bridged by `WasmEventCodec`/`WasmEventCoalescer`/`WasmHandlerRegistry`.

- `src/WasmHost.cj`: `WasmHost` interface and `MemoryWasmHost` test double (presented frames, clock, fonts).
- `src/WasmDriver.cj`: `WasmPlatformDriver` (metrics/DPR, present bytes, wakeup, nowMs, prepareText, dispose; `onPointer/onWheel/onKey/onFocus/onClose`).
- `src/WasmBridge.cj`: event codec, handler id table, coalescer for high-frequency pointermove/wheel/resize.
- `js/f_view_wasm.js`: browser Canvas 2D + DOM event glue template (rAF coalescing, putImageData, pointer/key/wheel/resize/focus/close, font loading).
- `wasm_adapter/WasmJsHost.cj`: cjcj `wasm32-js` adapter template (JS imports `fview_js_present/wakeup/now_ms/load_font` plus `fview_js_clip_write/read`).
- Accessibility: `WasmPlatformDriver` implements `PlatformAccessibility` (`supportsNativeAnnounce=true`); the semantics tree goes through `WasmHost.updateAccessibility(tree)` / `announceAccessibility(text)` to JS `createAccessibilityBridge()`, which maintains hidden ARIA nodes and an `aria-live` region.
- GPU: `js/webgpu_backend.js` provides `createWebGpuBackend(canvas, shaderSource)`, consuming `f_gfx.WebGpuEncoder` WGSL and batches through a `navigator.gpu` pipeline/buffers/textures/scissor (browser runtime acceptance left to the user).
- Services: `WasmPlatformDriver` implements `PlatformClipboard` (via `WasmHost.readClipboardBytes/writeClipboardBytes`; `MemoryWasmHost` in-memory clipboard, JS `createClipboardHost()` uses `navigator.clipboard` with in-memory fallback) and `PlatformIme` (records cursor rect, `onImePreedit/onImeCommit/onImeCancel` + `WasmEventCodec.ime*`; JS `attachImeInput()` hooks hidden-input `compositionupdate/compositionend`).

## Toolchains and verification

- Native logic tests (WSL): `source /mnt/d/docs/work/cangjie/cangjie.sh && cd f_view_wasm && cjpm test` -> 5/5 passed.
- cjcj 0.0.9 wasm build (WSL): `source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh`, `CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx`, `cjpm build --target wasm32-js` -> success; artifact `target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm` (requires `[target.wasm32-js.bin-dependencies]` in `cjpm.toml`; `f_gfx` also gained that section to resolve `stdx.compress.zlib`).
- Not verified: browser runtime (CSP `wasm-unsafe-eval`, glue/export wiring to be validated in browser); `wasm_adapter` export names follow the actual cjcj export convention.


## Build and test commands

```bash
# native logic tests (memory host, WSL Ubuntu-24.04)
source /mnt/d/docs/work/cangjie/cangjie.sh
export CJPM_CONFIG=/mnt/d/docs/work/cangjie/repository
cd f_view_wasm && cjpm test      # 5/5

# cjcj 0.0.9 wasm32-js build (WSL)
source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh
export CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx
export CANGJIE_STDX_PATH=$CANGJIE_STDX_STATIC_PATH
export CANGJIE_STDX_DYNAMIC_PATH=$CANGJIE_STDX_STATIC_PATH
cd f_view_wasm && cjpm build --target wasm32-js
# artifact: target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm (~2.2MB)
```

## Package layout and interfaces

- `src/WasmHost.cj`: `WasmHost` (`present`/`wakeup`/`nowMs`/`loadFont`/`readClipboardBytes`/`writeClipboardBytes`/`updateAccessibility`/`announceAccessibility`) and `MemoryWasmHost` (frames, clock, fonts, in-memory clipboard).
- `src/WasmDriver.cj`: `WasmPlatformDriver` implementing `PlatformDriver` + `PlatformClipboard` + `PlatformIme` (metrics/DPR, RGBA present, `prepareText`, `onPointer/onWheel/onKey/onFocus/onClose/onImePreedit/onImeCommit/onImeCancel`).
- `src/WasmBridge.cj`: `WasmEventKind`/`WasmEventCodec` (pointer/wheel/key/focus/close/ime), `WasmHandlerRegistry`, `WasmEventCoalescer`.
- `js/f_view_wasm.js`: `attachFViewWasm(canvas, wasmExports, handlerId)` (rAF coalescing, `putImageData`, pointer/key/wheel/resize/focus/close), `attachImeInput(container, emit)` (hidden input `composition*`/`input`), `createClipboardHost()` (`navigator.clipboard` + memory fallback), `loadFontBytes(url)`.
- `wasm_adapter/WasmJsHost.cj`: cjcj `wasm32-js` JS import template (`fview_js_present/wakeup/now_ms/load_font/clip_read/clip_write/a11y_update/a11y_announce`; excluded from regular cjpm builds).

## Fonts and CSP

- Fonts are injected via `WasmDriverOptions.fonts` or `host.loadFont(family)`; CJK needs a bundled TTF (`f_font` supports `glyf` only).
- The page must allow `wasm-unsafe-eval` (`script-src 'wasm-unsafe-eval'`); clipboard API requires user gestures/permissions and falls back to the in-memory cache.

## Browser acceptance steps and unverified scope

1. Serve `f_view_wasm@fountain.wasm` and `f_view_wasm@fountain.mjs` (export names per the actual `.wasm-js-exports`) and attach the JS glue to a `<canvas>`.
2. Verify Canvas presentation, pointer/keyboard/wheel input, IME composition (preedit does not touch the model, commit writes back), copy/paste.
3. Browser execution was not run locally (only WSL native memory-host tests 5/5 and successful cjcj build); acceptance is recorded by the user.
4. Accessibility: `createAccessibilityBridge(container)` updates hidden ARIA nodes and an `aria-live` announcement region; WebGPU: `createWebGpuBackend(canvas, shaderSource).render(frame, w, h)` consumes `WebGpuFrame`.
