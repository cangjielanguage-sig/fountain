# f_view_wasm

WebAssembly platform driver (regular package `fountain::f_view_wasm`) implementing `f_view_core`'s `PlatformDriver`: the host is injected via `WasmHost` (JS glue in the browser, `MemoryWasmHost` in tests); Canvas presentation and DOM events are bridged by `WasmEventCodec`/`WasmEventCoalescer`/`WasmHandlerRegistry`.

- `src/WasmHost.cj`: `WasmHost` interface and `MemoryWasmHost` test double (presented frames, clock, fonts).
- `src/WasmDriver.cj`: `WasmPlatformDriver` (metrics/DPR, present bytes, wakeup, nowMs, prepareText, dispose; `onPointer/onWheel/onKey/onFocus/onClose`).
- `src/WasmBridge.cj`: event codec, handler id table, coalescer for high-frequency pointermove/wheel/resize.
- `js/f_view_wasm.js`: browser Canvas 2D + DOM event glue template (rAF coalescing, putImageData, pointer/key/wheel/resize/focus/close, font loading).
- `wasm_adapter/WasmJsHost.cj`: cjcj `wasm32-js` JS host implementation (`fview_js_present/wakeup/now_ms/load_font/clip_read/clip_write/a11y_update/a11y_announce`).
- `wasm_adapter/WasmEntry.cj`: `@C` exports `fview_init/fview_frame/fview_pointer/fview_wheel/fview_resize/fview_key/fview_ime_preedit/fview_ime_commit/fview_ime_cancel/fview_focus/fview_close/fview_shutdown` with a built-in demo UI (click-switched swatch, counter button, TextField).
- `build_wasm.sh`: stages `wasm_adapter/*.cj` into `src/` (stripping the self import) before `cjpm build --target wasm32-js` and cleans up afterwards; target link option `--import-undefined` turns host functions into wasm imports.
- Accessibility: `WasmPlatformDriver` implements `PlatformAccessibility` (`supportsNativeAnnounce=true`); the semantics tree goes through `WasmHost.updateAccessibility(tree)` / `announceAccessibility(text)` to JS `createAccessibilityBridge()`, which maintains hidden ARIA nodes and an `aria-live` region.
- GPU: `js/webgpu_backend.js` provides `createWebGpuBackend(canvas, shaderSource)`, consuming `f_gfx.WebGpuEncoder` WGSL and batches through a `navigator.gpu` pipeline/buffers/textures/scissor (browser runtime acceptance left to the user).
- Services: `WasmPlatformDriver` implements `PlatformClipboard` (via `WasmHost.readClipboardBytes/writeClipboardBytes`; `MemoryWasmHost` in-memory clipboard, JS `createClipboardHost()` uses `navigator.clipboard` with in-memory fallback) and `PlatformIme` (records cursor rect, `onImePreedit/onImeCommit/onImeCancel` + `WasmEventCodec.ime*`; JS `attachImeInput()` hooks hidden-input `compositionupdate/compositionend`).

## Toolchains and verification

- Native logic tests (WSL): `source /mnt/d/docs/work/cangjie/cangjie.sh && cd f_view_wasm && cjpm test` -> 5/5 passed.
- cjcj 0.0.9 wasm build (WSL): `source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh`, `CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx`, `cjpm build --target wasm32-js` -> success; artifact `target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm` (requires `[target.wasm32-js.bin-dependencies]` in `cjpm.toml`; `f_gfx` also gained that section to resolve `stdx.compress.zlib`).
- Automated browser self-test (WSL Chromium 159 + SwiftShader Vulkan, and Windows Chrome 158 (`--enable-unsafe-webgpu`)): `bash js/selftest/run_selftest.sh` -> JS/WebGPU **24/24**, wasm loader **5/5**, wasm application entry **36/36** (see below).
- Full wasm application UI now runs automatically: init, first frame canvas pixels, click, ARIA semantics update, IME commit, key input, resize, glue pointer events and shutdown; text glyph rendering still needs font injection (the demo shows backgrounds/control colors without fonts); visible acceptance on target browsers remains for the user.
- Compatibility observed: Node 18.19 fails loading the current `.wasm` with `WebAssembly.compile(): unknown section code #0x78` (old V8 lacks the tag/exception section emitted by cjcj); Chromium 159 and Windows Chrome 158 instantiate it normally (about 3.5 MB memory after init).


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
cd f_view_wasm && bash build_wasm.sh
# artifact: target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm (~2.9MB, includes fview_* exports)
```

## Package layout and interfaces

- `src/WasmHost.cj`: `WasmHost` (`present`/`wakeup`/`nowMs`/`loadFont`/`readClipboardBytes`/`writeClipboardBytes`/`updateAccessibility`/`announceAccessibility`) and `MemoryWasmHost` (frames, clock, fonts, in-memory clipboard).
- `src/WasmDriver.cj`: `WasmPlatformDriver` implementing `PlatformDriver` + `PlatformClipboard` + `PlatformIme` (metrics/DPR, RGBA present, `prepareText`, `onPointer/onWheel/onKey/onFocus/onClose/onImePreedit/onImeCommit/onImeCancel`).
- `src/WasmBridge.cj`: `WasmEventKind`/`WasmEventCodec` (pointer/wheel/key/focus/close/ime), `WasmHandlerRegistry`, `WasmEventCoalescer`.
- `js/f_view_wasm.js`: `attachFViewWasm(canvas, wasmExports, handlerId)` (rAF coalescing, `putImageData`, pointer/key/wheel/resize/focus/close), `attachImeInput(container, emit)` (hidden input `composition*`/`input`), `createClipboardHost()` (`navigator.clipboard` + memory fallback), `loadFontBytes(url)`.
- `wasm_adapter/WasmJsHost.cj`: cjcj `wasm32-js` JS import implementation (`fview_js_present/wakeup/now_ms/load_font/clip_read/clip_write/a11y_update/a11y_announce`).
- `wasm_adapter/WasmEntry.cj`: `@C` exported application entrypoints; `build_wasm.sh` stages the adapter into `src/` before building `wasm32-js`.
- `js/fview_wasm_runtime.js`: custom browser runtime `loadFViewWasm(urlOrBytes, { canvas, onPresent, ... })`: minimal WASI preview 1 shims + `env.fview_js_*` callbacks + Cangjie wasm runtime initialization + `fview_*` wrappers (strings passed via `malloc/free` UTF-8 buffers) + `attachFViewWasm` glue / Canvas 2D presentation.
- `js/selftest/`: automated headless-browser self-test: `index.html` + `selftest.mjs` (JS glue, ARIA bridge, IME, clipboard fallback, rAF coalescing, WebGPU offscreen pixels); `wasm_loader.html` + `wasm_loader.mjs` (load and initialize the built wasm); `cdp_eval.py` (zero-dependency CDP poller); `run_selftest.sh` (local HTTP server + Chromium one-shot runner).
- `js/webgpu_backend.js`: exports `WEBGPU_WGSL` (byte-identical to `f_gfx.WebGpuEncoder.shaderWgsl()`), canvas/offscreen dual pipelines sharing an explicit bind group layout, `renderToTexture(frame,w,h)` offscreen `rgba8unorm` rendering with un-premultiplied RGBA readback, and `render(frame,w,h)` Canvas presentation.

## Fonts and CSP

- Fonts are injected via `WasmDriverOptions.fonts` or `host.loadFont(family)`; CJK needs a bundled TTF (`f_font` supports `glyf` only).
- The page must allow `wasm-unsafe-eval` (`script-src 'wasm-unsafe-eval'`); clipboard API requires user gestures/permissions and falls back to the in-memory cache. CSP blocks and clipboard denials surface readable hints (`cspHint`/`explainClipboardError`), with automated `csp_blocked.html`/`csp_ok.html` check pages.

## Browser acceptance steps and unverified scope

1. Serve `f_view_wasm@fountain.wasm` and `f_view_wasm@fountain.mjs` (export names per the actual `.wasm-js-exports`) and attach the JS glue to a `<canvas>`.
2. Verify Canvas presentation, pointer/keyboard/wheel input, IME composition (preedit does not touch the model, commit writes back), copy/paste.
3. The browser entry now runs: `build_wasm.sh` produces a wasm with `fview_*` exports, and `loadFViewWasm` instantiates it and exposes `app.init/frame/pointer/key/imeCommit/resize/shutdown` (see `js/selftest/browser_app.html`); visible page/font rendering acceptance remains for the user.
4. Accessibility: `createAccessibilityBridge(container)` updates hidden ARIA nodes and an `aria-live` announcement region; WebGPU: `createWebGpuBackend(canvas, shaderSource).render(frame, w, h)` consumes `WebGpuFrame`.

## Headless browser self-test (automatic, reproducible)

- Command (WSL Ubuntu-24.04 with `chromium` and `python3`):
  ```bash
  cd f_view_wasm
  bash js/selftest/run_selftest.sh
  ```
  The script serves `f_view_wasm` locally and drives Chromium over CDP with `--enable-unsafe-webgpu --enable-features=Vulkan --use-vulkan=swiftshader --use-angle=swiftshader`.
- Coverage (WSL Chromium 159 + SwiftShader **24/24 + 5/5 + 36/36 + 10 screenshot checks + CSP 6/6**; Windows Chrome 158 (`--enable-unsafe-webgpu`) **24/24 + 5/5 + 36/36 + CSP 6/6**, screenshots 10/10 verified with WSL Pillow):
  - JS glue: pointer/wheel/key/focus/close events with rAF coalescing, DPR coordinate conversion, `present` into a 2D Canvas, close hook;
  - Accessibility bridge: hidden ARIA tree (role/aria-label/data-bounds), node add/remove, `aria-live` announcement;
  - IME: hidden input compositionstart/update/end and commit/cancel;
  - Clipboard: `createClipboardHost` in-memory fallback;
  - WebGPU: adapter/pipeline creation, validation error scope, solid red rect, 2x2 blue texture, scissor clipping, alpha 0.5 blend (un-premultiplied RGBA assertions), Canvas presentation path without validation errors;
  - wasm loader: the generated `.mjs` (with env stubs supplied) imports and initializes (3,538,944 B memory); its own exports still expose loader APIs only.
  - wasm application entry: `browser_app.html` + `fview_wasm_runtime.js`: `registerFont` returns 1 with `fontCount=1`, >10 glyph pixels in the button, `fview_init`, first 200x160 frame, canvas background and red swatch, click -> green bar + ARIA `Count 1`, IME commit `你好`, key `a` -> `你好a`, Ctrl+V pasting `AB` -> `你好aAB`, resize 240x180, glue pointer event triggering a frame with `Count 2`, frame=0 after shutdown.
- Windows Chrome run (optional):
  ```powershell
  # serve the f_view_wasm root first (e.g. python -m http.server 8782)
  $env:CDP_CHROME="C:\Program Files\Google\Chrome\Application\chrome.exe"
  $env:CDP_GPU_FLAGS="--enable-unsafe-webgpu"
  python js/selftest/cdp_eval.py "http://127.0.0.1:8782/js/selftest/index.html" 30 "window.__SELFTEST__ ? JSON.stringify(window.__SELFTEST__) : null"
  ```
- Failure signals: missing `navigator.gpu` (unsupported browser/context); null `adapter` (no GPU/driver, enable WebGPU or SwiftShader flags); non-null WebGPU validation error; wasm `unknown section code` on old runtimes such as Node 18 (use Chromium or a newer Node).

## Browser application entry (add-f-view-wasm-entry)

- Build (WSL cjcj 0.0.9):
  ```bash
  source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh
  export CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx
  export CANGJIE_STDX_PATH=$CANGJIE_STDX_STATIC_PATH
  export CANGJIE_STDX_DYNAMIC_PATH=$CANGJIE_STDX_STATIC_PATH
  cd f_view_wasm && bash build_wasm.sh
  ```
  `build_wasm.sh` temporarily stages `wasm_adapter/*.cj` into `src/`; `[target.wasm32-js] link-option="--import-undefined"` links `foreign func fview_js_*` as `env` imports, and the artifact exports the raw `fview_*` wasm functions. Staged files are cleaned up afterwards so native `cjpm test` is unaffected.
- Browser usage:
  ```js
  import { loadFViewWasm } from "./js/fview_wasm_runtime.js";
  const canvas = document.querySelector("#view");
  const app = await loadFViewWasm("./f_view_wasm@fountain.wasm", { canvas });
  app.init(400, 300, window.devicePixelRatio || 1);
  app.frame(); // renders and presents into the 2D canvas
  // direct calls: app.pointer(1, x, y, 0); app.key(true, "a"); app.imeCommit("你好");
  // app.resize(480, 320, dpr); app.shutdown();
  ```
  `loadFViewWasm` provides minimal WASI preview 1 shims and `env` host callbacks, runs the Cangjie wasm runtime initialization, and wraps `fview_*` with plain numeric arguments (strings are copied into wasm memory via `malloc/free`). With `canvas`, it creates the `attachFViewWasm` glue: `present` writes pixels via `putImageData`, and DOM pointer/wheel/keyboard/focus events call the wasm entrypoints. The `fview_init` demo UI contains a click-switched red/green swatch, a `Count N` button and a TextField; fonts are registered via `app.registerFont("Sans", ttfBytes)` (or `options.fonts`) before `fview_init`, and clipboard content is preset via `app.setClipboard(textOrBytes)` then read by Ctrl+V through `fview_js_clip_read`.
- Exports: `fview_init(width,height,dpr)->1`, `fview_frame(id)->1`, `fview_register_font(familyPtr,familyLen,dataPtr,dataLen)->1`, `fview_font_count()`,  `fview_pointer(id,kind,x,y,button)`, `fview_wheel(id,x,y,dx,dy)`, `fview_resize(id,w,h,dpr)`, `fview_key(id,down,keyPtr,keyLen,shift,ctrl,alt,meta)`, `fview_ime_preedit/commit/cancel`, `fview_focus`, `fview_close`, `fview_shutdown(id)`; wasm imports are `env.fview_js_present/wakeup/now_ms/clip_read/clip_write/a11y_update/a11y_announce`.
- Self-test: `browser_app.html` asserts 17 items automatically in headless Chromium (WSL SwiftShader and Windows Chrome both pass); see `run_selftest.sh` output.


### CSP / secure-context checks and runtime hints (add-gui-final-boundaries)

- `fview_wasm_runtime.js` adds `cspHint(error)`, `describeEnvironment()` (`secureContext`/`hasClipboard`/`crossOriginIsolated`/`hasFetch`/`origin`) and `explainClipboardError(message)`; `loadFViewWasm` wraps fetch/WebAssembly compile/instantiate errors into an `Error` carrying a `wasm-unsafe-eval` hint (`state.lastLoadError`, `cspBlocked` flag), and clipboard failures record a readable explanation (permission denied / insecure context / unavailable).
- `js/selftest/csp_server.py` serves different CSP headers per path: `csp_blocked.html` omits `wasm-unsafe-eval` (expected to reject `WebAssembly.compile` and show the hint), `csp_ok.html` includes `'wasm-unsafe-eval'` (expected to load the wasm, register the font and render one frame with an environment summary); `csp_verify.py` checks 6 assertions from both pages' `__CSPTEST__`, wired into `run_selftest.sh`.
- Verified on WSL Chromium 159+SwiftShader and Windows Chrome 158 (`--enable-unsafe-webgpu`): JS/WebGPU 24/24, wasm loader 5/5, wasm app 36/36, screenshots 10/10, CSP 6/6.

The showcase page `demo/showcase.html` also has a dark variant: `demo/showcase.html?theme=dark` (export `fview_use_showcase_dark`, session uses `Theme.dark()` with `buildShowcase(..., dark: true)`).
