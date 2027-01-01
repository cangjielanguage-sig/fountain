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
- 未验证：浏览器运行（CSP `wasm-unsafe-eval`、胶水与 Cangjie 导出函数接线由浏览器验收），`wasm_adapter` 的导出名以 cjcj 实际导出约定为准。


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

## 字体与 CSP

- 字体随包通过 `WasmDriverOptions.fonts`（字节）或宿主 `host.loadFont(family)` 注入 `TextEngine`；浏览器端中文需随包提供 TTF（`f_font` 仅支持 `glyf`）。
- 页面需允许 `wasm-unsafe-eval`（`script-src 'wasm-unsafe-eval'`）；剪贴板 API 需用户手势与权限，失败时退回内存缓存。

## 浏览器验收步骤与未验证声明

1. 在浏览器/静态服务器加载 `f_view_wasm@fountain.wasm` 与 `f_view_wasm@fountain.mjs`（导出名以实际 `.wasm-js-exports` 为准），调用 JS 胶水挂到 `<canvas>`。
2. 验证 Canvas 上屏、点击/键盘/滚轮交互、IME 组合输入（预编辑不写模型、提交写回）、复制/粘贴。
3. 本机未执行浏览器实测（仅 WSL 原生内存宿主测试 5/5 与 cjcj 编译成功）；验收结果由用户记录。
4. 无障碍：`createAccessibilityBridge(container)` 更新隐藏 ARIA 节点与 `aria-live` 播报；WebGPU：`createWebGpuBackend(canvas, shaderSource).render(frame, w, h)` 消费 `WebGpuFrame`。
