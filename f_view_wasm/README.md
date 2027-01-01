# f_view_wasm

wasm 端平台驱动（普通单包 `fountain::f_view_wasm`），实现 `f_view_core` 的 `PlatformDriver`：宿主经 `WasmHost` 注入（浏览器由 JS 胶水实现，测试用 `MemoryWasmHost`），Canvas 上屏与 DOM 事件经 `WasmEventCodec`/`WasmEventCoalescer`/`WasmHandlerRegistry` 桥接。

- `src/WasmHost.cj`：`WasmHost` 接口与 `MemoryWasmHost` 假宿主（记录呈现帧、时钟、字体）。
- `src/WasmDriver.cj`：`WasmPlatformDriver`（metrics/DPR、present 字节、wakeup、nowMs、prepareText、dispose；`onPointer/onWheel/onKey/onFocus/onClose`）。
- `src/WasmBridge.cj`：事件编码映射、handler id 表、高频 pointermove/wheel/resize 合并器。
- `js/f_view_wasm.js`：浏览器 Canvas 2D + DOM 事件胶水模板（rAF 合并、putImageData、pointer/key/wheel/resize/focus/close、字体读取）。
- `wasm_adapter/WasmJsHost.cj`：cjcj `wasm32-js` 适配层模板（JS 导入函数 `fview_js_present/wakeup/now_ms/load_font` 与 `fview_js_clip_write/read`）。
- 无障碍：`WasmPlatformDriver` 实现 `PlatformAccessibility`（`supportsNativeAnnounce=true`），语义树经 `WasmHost.updateAccessibility(tree)` / `announceAccessibility(text)` 交给 JS `createAccessibilityBridge()` 渲染隐藏 ARIA 树与 `aria-live` 播报区。
- GPU：`js/webgpu_backend.js` 提供 `createWebGpuBackend(canvas, shaderSource)`，消费 `f_gfx.WebGpuEncoder` 的 WGSL 与批次，通过 `navigator.gpu` 管线/缓冲/纹理/裁剪执行（浏览器运行待用户验收）。
- 服务：`WasmPlatformDriver` 实现 `PlatformClipboard`（经 `WasmHost.readClipboardBytes/writeClipboardBytes`，`MemoryWasmHost` 内存剪贴板、JS 侧 `createClipboardHost()` 使用 `navigator.clipboard` 并回退内存缓存）与 `PlatformIme`（记录光标矩形、`onImePreedit/onImeCommit/onImeCancel` 与 `WasmEventCodec.ime*`；JS 侧 `attachImeInput()` 通过隐藏输入框 `compositionupdate/compositionend` 触发）。

## 工具链与验证

- 原生逻辑测试（WSL）：`source /mnt/d/docs/work/cangjie/cangjie.sh && cd f_view_wasm && cjpm test` → 5/5 通过。
- cjcj 0.0.9 wasm 编译（WSL）：`source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh`，`CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx`，`cjpm build --target wasm32-js` → 成功，产物 `target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm`（需在 `cjpm.toml` 的 `[target.wasm32-js.bin-dependencies]` 配置 stdx 静态路径；`f_gfx` 也补充了该节以解析 `stdx.compress.zlib`）。
- 自动浏览器自测（WSL Chromium 159 + SwiftShader Vulkan，以及 Windows Chrome 158（`--enable-unsafe-webgpu`））：`bash js/selftest/run_selftest.sh` → JS/WebGPU 自测 **24/24**、wasm 加载自测 **5/5**（见下节）。
- 未验证：完整应用 UI 的浏览器运行仍需把 `wasm_adapter` 纳入 wasm 构建并导出 `fview_*` 入口（当前 `.wasm-js-exports` 只有 `module dylib`，无应用入口导出）；`wasm_adapter` 的导出名以 cjcj 实际导出约定为准。
- 兼容性实测：Node 18.19 加载当前 `.wasm` 报 `WebAssembly.compile(): unknown section code #0x78`（旧 V8 不支持 cjcj 产出的 tag/异常处理段），Chromium 159 / Windows Chrome 158 可正常实例化（初始化后内存约 3.5 MB）。


## 构建与测试命令

```bash
# 原生逻辑测试（内存宿主，WSL Ubuntu-24.04）
source /mnt/d/docs/work/cangjie/cangjie.sh
export CJPM_CONFIG=/mnt/d/docs/work/cangjie/repository
cd f_view_wasm && cjpm test      # 5/5

# cjcj 0.0.9 wasm32-js 编译（WSL）
source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh
export CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx
export CANGJIE_STDX_PATH=$CANGJIE_STDX_STATIC_PATH
export CANGJIE_STDX_DYNAMIC_PATH=$CANGJIE_STDX_STATIC_PATH
cd f_view_wasm && cjpm build --target wasm32-js
# 产物：target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm（约 2.2MB）
```

## 包结构与接口

- `src/WasmHost.cj`：`WasmHost` 接口（`present`/`wakeup`/`nowMs`/`loadFont`/`readClipboardBytes`/`writeClipboardBytes`/`updateAccessibility`/`announceAccessibility`）与 `MemoryWasmHost`（记录帧、时钟、字体、内存剪贴板）。
- `src/WasmDriver.cj`：`WasmPlatformDriver`（实现 `PlatformDriver` + `PlatformClipboard` + `PlatformIme`）：metrics/DPR、present RGBA、prepareText 字体注入、`onPointer/onWheel/onKey/onFocus/onClose/onImePreedit/onImeCommit/onImeCancel`。
- `src/WasmBridge.cj`：`WasmEventKind`/`WasmEventCodec`（pointer/wheel/key/focus/close/ime 编解码）、`WasmHandlerRegistry`、`WasmEventCoalescer`（高频 move/wheel/resize 合并）。
- `js/f_view_wasm.js`：`attachFViewWasm(canvas, wasmExports, handlerId)`（rAF 合并、`putImageData`、pointer/key/wheel/resize/focus/close）、`attachImeInput(container, emit)`（隐藏 input `compositionstart/update/end` + `input`）、`createClipboardHost()`（`navigator.clipboard` + 内存回退）、`loadFontBytes(url)`。
- `wasm_adapter/WasmJsHost.cj`：cjcj `wasm32-js` JS 导入占位模板（`fview_js_present/wakeup/now_ms/load_font/clip_read/clip_write/a11y_update/a11y_announce`，未纳入常规 cjpm 编译）。
- `js/selftest/`：无头浏览器自动化自测：`index.html` + `selftest.mjs`（JS 胶水、ARIA 桥、IME、剪贴板回退、rAF 合并、WebGPU 离屏像素）；`wasm_loader.html` + `wasm_loader.mjs`（加载构建产物并初始化）；`cdp_eval.py`（零依赖 CDP 轮询器）；`run_selftest.sh`（本地 HTTP 服务 + Chromium 一键运行）。
- `js/webgpu_backend.js`：`WEBGPU_WGSL` 导出（与 `f_gfx.WebGpuEncoder.shaderWgsl()` 逐字节一致）、共享 bind group layout 的 canvas/offscreen 双管线、`renderToTexture(frame,w,h)` 离屏 `rgba8unorm` 渲染并回读反预乘 RGBA、`render(frame,w,h)` Canvas 呈现。

## 字体与 CSP

- 字体随包通过 `WasmDriverOptions.fonts`（字节）或宿主 `host.loadFont(family)` 注入 `TextEngine`；浏览器端中文需随包提供 TTF（`f_font` 仅支持 `glyf`）。
- 页面需允许 `wasm-unsafe-eval`（`script-src 'wasm-unsafe-eval'`）；剪贴板 API 需用户手势与权限，失败时退回内存缓存。

## 浏览器验收步骤与未验证声明

1. 在浏览器/静态服务器加载 `f_view_wasm@fountain.wasm` 与 `f_view_wasm@fountain.mjs`（导出名以实际 `.wasm-js-exports` 为准），调用 JS 胶水挂到 `<canvas>`。
2. 验证 Canvas 上屏、点击/键盘/滚轮交互、IME 组合输入（预编辑不写模型、提交写回）、复制/粘贴。
3. 自动自测已覆盖：JS 胶水事件/IME/剪贴板/ARIA 桥；WebGPU 适配器（SwiftShader 与 Windows Chrome）纯色/纹理/scissor/alpha 像素断言与验证错误作用域；wasm 产物加载与初始化。完整应用 UI 的可见页面验收仍由用户后续执行并记录。
4. 无障碍：`createAccessibilityBridge(container)` 更新隐藏 ARIA 节点与 `aria-live` 播报；WebGPU：`createWebGpuBackend(canvas).render(frame, w, h)` 消费 `WebGpuFrame`，`renderToTexture` 可做离屏像素验收。

## 无头浏览器自测（自动可复验）

- 命令（WSL Ubuntu-24.04，需 `chromium` 与 `python3`）：
  ```bash
  cd f_view_wasm
  bash js/selftest/run_selftest.sh
  ```
  脚本在 `f_view_wasm` 根启动本地 HTTP 服务，用 CDP 启动带 `--enable-unsafe-webgpu --enable-features=Vulkan --use-vulkan=swiftshader --use-angle=swiftshader` 的 Chromium。
- 覆盖（WSL Chromium 159 + SwiftShader，**24/24 + 5/5**；Windows Chrome 158（`--enable-unsafe-webgpu`） 同一页面 **24/24 + 5/5**）：
  - JS 胶水：pointer/wheel/key/focus/close 事件与 rAF 合并、pointer 坐标 DPR 换算、`present` 写入 2D Canvas、close 钩子；
  - 无障碍桥：`createAccessibilityBridge` 隐藏 ARIA 树（role/aria-label/data-bounds）、节点增删、`aria-live` 播报；
  - IME：隐藏 input 的 compositionstart/update/end 与提交/取消；
  - 剪贴板：`createClipboardHost` 内存回退；
  - WebGPU：适配器/管线创建、验证错误作用域、纯色矩形、2×2 蓝色纹理、scissor 裁剪、alpha 0.5 混合（反预乘 RGBA 断言）、Canvas 呈现代码路径无验证错误；
  - wasm：加载构建产物 `.mjs`、实例化 `_start` 运行时（内存 3,538,944 B）；当前导出仅 loader API，应用 `fview_*` 入口尚未接线。
- Windows Chrome 运行（可选）：
  ```powershell
  # 先在 f_view_wasm 根启动静态服务（如 python -m http.server 8782）
  $env:CDP_CHROME="C:\Program Files\Google\Chrome\Application\chrome.exe"
  $env:CDP_GPU_FLAGS="--enable-unsafe-webgpu"
  python js/selftest/cdp_eval.py "http://127.0.0.1:8782/js/selftest/index.html" 30 "window.__SELFTEST__ ? JSON.stringify(window.__SELFTEST__) : null"
  ```
- 失败征兆：`navigator.gpu` 缺失（浏览器/安全上下文不支持）；`adapter` 为空（无可用 GPU/驱动，需要启用 WebGPU 或 SwiftShader 标志）；`webgpu` 验证错误非 null；wasm 加载报 `unknown section code`（旧运行时，如 Node 18，改用 Chromium/新 Node）。
