# f_view_wasm

wasm 端平台驱动（普通单包 `fountain::f_view_wasm`），实现 `f_view_core` 的 `PlatformDriver`：宿主经 `WasmHost` 注入（浏览器由 JS 胶水实现，测试用 `MemoryWasmHost`），Canvas 上屏与 DOM 事件经 `WasmEventCodec`/`WasmEventCoalescer`/`WasmHandlerRegistry` 桥接。

- `src/WasmHost.cj`：`WasmHost` 接口与 `MemoryWasmHost` 假宿主（记录呈现帧、时钟、字体）。
- `src/WasmDriver.cj`：`WasmPlatformDriver`（metrics/DPR、present 字节、wakeup、nowMs、prepareText、dispose；`onPointer/onWheel/onKey/onFocus/onClose`）。
- `src/WasmBridge.cj`：事件编码映射、handler id 表、高频 pointermove/wheel/resize 合并器。
- `js/f_view_wasm.js`：浏览器 Canvas 2D + DOM 事件胶水模板（rAF 合并、putImageData、pointer/key/wheel/resize/focus/close、字体读取）。
- `wasm_adapter/WasmJsHost.cj`：cjcj `wasm32-js` JS 宿主导入实现（`fview_js_present/wakeup/now_ms/load_font/clip_read/clip_write/a11y_update/a11y_announce`）。
- `wasm_adapter/WasmEntry.cj`：`@C` 导出 `fview_init/fview_frame/fview_pointer/fview_wheel/fview_resize/fview_key/fview_ime_preedit/fview_ime_commit/fview_ime_cancel/fview_focus/fview_close/fview_shutdown`；内置演示界面（点击切换色块、按钮计数、TextField）。
- `build_wasm.sh`：构建前把 `wasm_adapter/*.cj` 临时并入 `src/`（去自包 import）、构建后清理，配合 `[target.wasm32-js] link-option="--import-undefined"`。
- 无障碍：`WasmPlatformDriver` 实现 `PlatformAccessibility`（`supportsNativeAnnounce=true`），语义树经 `WasmHost.updateAccessibility(tree)` / `announceAccessibility(text)` 交给 JS `createAccessibilityBridge()` 渲染隐藏 ARIA 树与 `aria-live` 播报区。
- GPU：`js/webgpu_backend.js` 提供 `createWebGpuBackend(canvas, shaderSource)`，消费 `f_gfx.WebGpuEncoder` 的 WGSL 与批次，通过 `navigator.gpu` 管线/缓冲/纹理/裁剪执行（浏览器运行待用户验收）。
- 服务：`WasmPlatformDriver` 实现 `PlatformClipboard`（经 `WasmHost.readClipboardBytes/writeClipboardBytes`，`MemoryWasmHost` 内存剪贴板、JS 侧 `createClipboardHost()` 使用 `navigator.clipboard` 并回退内存缓存）与 `PlatformIme`（记录光标矩形、`onImePreedit/onImeCommit/onImeCancel` 与 `WasmEventCodec.ime*`；JS 侧 `attachImeInput()` 通过隐藏输入框 `compositionupdate/compositionend` 触发）。

## 工具链与验证

- 原生逻辑测试（WSL）：`source /mnt/d/docs/work/cangjie/cangjie.sh && cd f_view_wasm && cjpm test` → 5/5 通过。
- cjcj 0.0.9 wasm 编译（WSL）：`source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh`，`CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx`，`cjpm build --target wasm32-js` → 成功，产物 `target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm`（需在 `cjpm.toml` 的 `[target.wasm32-js.bin-dependencies]` 配置 stdx 静态路径；`f_gfx` 也补充了该节以解析 `stdx.compress.zlib`）。
- 自动浏览器自测（WSL Chromium 159 + SwiftShader Vulkan，以及 Windows Chrome 158（`--enable-unsafe-webgpu`））：`bash js/selftest/run_selftest.sh` → JS/WebGPU **24/24**、wasm loader **5/5**、wasm 应用入口 **36/36**（见下节）。
- 已自动实跑完整 wasm 应用 UI：初始化、首帧 Canvas 像素、点击、ARIA 语义更新、IME 提交、键盘输入、resize、胶水指针事件与 shutdown；仍依赖外部字体渲染文字（演示界面缺字体时只显示背景/控件色块），真实设备/浏览器可见呈现由用户验收。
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
cd f_view_wasm && bash build_wasm.sh
# 产物：target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm（约 2.9MB，含 fview_* 导出）
```

## 包结构与接口

- `src/WasmHost.cj`：`WasmHost` 接口（`present`/`wakeup`/`nowMs`/`loadFont`/`readClipboardBytes`/`writeClipboardBytes`/`updateAccessibility`/`announceAccessibility`）与 `MemoryWasmHost`（记录帧、时钟、字体、内存剪贴板）。
- `src/WasmDriver.cj`：`WasmPlatformDriver`（实现 `PlatformDriver` + `PlatformClipboard` + `PlatformIme`）：metrics/DPR、present RGBA、prepareText 字体注入、`onPointer/onWheel/onKey/onFocus/onClose/onImePreedit/onImeCommit/onImeCancel`。
- `src/WasmBridge.cj`：`WasmEventKind`/`WasmEventCodec`（pointer/wheel/key/focus/close/ime 编解码）、`WasmHandlerRegistry`、`WasmEventCoalescer`（高频 move/wheel/resize 合并）。
- `js/f_view_wasm.js`：`attachFViewWasm(canvas, wasmExports, handlerId)`（rAF 合并、`putImageData`、pointer/key/wheel/resize/focus/close）、`attachImeInput(container, emit)`（隐藏 input `compositionstart/update/end` + `input`）、`createClipboardHost()`（`navigator.clipboard` + 内存回退）、`loadFontBytes(url)`。
- `wasm_adapter/WasmJsHost.cj`：cjcj `wasm32-js` JS 导入实现（`fview_js_present/wakeup/now_ms/load_font/clip_read/clip_write/a11y_update/a11y_announce`）。
- `wasm_adapter/WasmEntry.cj`：`@C` 导出浏览器应用入口；`build_wasm.sh` 负责把适配层临时并入 `src/` 后构建 `wasm32-js`。
- `js/fview_wasm_runtime.js`：自定义浏览器运行时 `loadFViewWasm(urlOrBytes, { canvas, onPresent, ... })`：WASI 预览 1 最小垫片 + `env.fview_js_*` 回调 + Cangjie wasm 运行时初始化 + `fview_*` 包装（字符串经 `malloc/free` UTF-8 写入）+ `attachFViewWasm` 胶水/Canvas 2D 呈现。
- `js/selftest/`：无头浏览器自动化自测：`index.html` + `selftest.mjs`（JS 胶水、ARIA 桥、IME、剪贴板回退、rAF 合并、WebGPU 离屏像素）；`wasm_loader.html` + `wasm_loader.mjs`（加载构建产物并初始化）；`cdp_eval.py`（零依赖 CDP 轮询器）；`run_selftest.sh`（本地 HTTP 服务 + Chromium 一键运行）。
- `js/webgpu_backend.js`：`WEBGPU_WGSL` 导出（与 `f_gfx.WebGpuEncoder.shaderWgsl()` 逐字节一致）、共享 bind group layout 的 canvas/offscreen 双管线、`renderToTexture(frame,w,h)` 离屏 `rgba8unorm` 渲染并回读反预乘 RGBA、`render(frame,w,h)` Canvas 呈现。

## 字体与 CSP

- 字体随包通过 `WasmDriverOptions.fonts`（字节）或宿主 `host.loadFont(family)` 注入 `TextEngine`；浏览器端中文需随包提供 TTF（`f_font` 仅支持 `glyf`）。
- 页面需允许 `wasm-unsafe-eval`（`script-src 'wasm-unsafe-eval'`）；剪贴板 API 需用户手势与权限，失败时退回内存缓存。CSP 阻止或剪贴板被拒时运行时给出可读提示（`cspHint`/`explainClipboardError`），并有 `csp_blocked.html`/`csp_ok.html` 自动检查页。

## 浏览器验收步骤与未验证声明

1. 在浏览器/静态服务器加载 `f_view_wasm@fountain.wasm` 与 `f_view_wasm@fountain.mjs`（导出名以实际 `.wasm-js-exports` 为准），调用 JS 胶水挂到 `<canvas>`。
2. 验证 Canvas 上屏、点击/键盘/滚轮交互、IME 组合输入（预编辑不写模型、提交写回）、复制/粘贴。
3. 自动自测已覆盖：JS 胶水事件/IME/剪贴板/ARIA 桥；WebGPU 适配器（SwiftShader 与 Windows Chrome）纯色/纹理/scissor/alpha 像素断言与验证错误作用域；wasm 产物加载与初始化；完整 wasm 应用 UI（init/首帧/Canvas 像素/点击/IME/键盘/resize/胶水事件/shutdown）。真实字体渲染与目标浏览器可见呈现仍由用户验收。
4. 无障碍：`createAccessibilityBridge(container)` 更新隐藏 ARIA 节点与 `aria-live` 播报；WebGPU：`createWebGpuBackend(canvas).render(frame, w, h)` 消费 `WebGpuFrame`，`renderToTexture` 可做离屏像素验收。

## 无头浏览器自测（自动可复验）

- 命令（WSL Ubuntu-24.04，需 `chromium` 与 `python3`）：
  ```bash
  cd f_view_wasm
  bash js/selftest/run_selftest.sh
  ```
  脚本在 `f_view_wasm` 根启动本地 HTTP 服务，用 CDP 启动带 `--enable-unsafe-webgpu --enable-features=Vulkan --use-vulkan=swiftshader --use-angle=swiftshader` 的 Chromium。
- 覆盖（WSL Chromium 159 + SwiftShader，**24/24 + 5/5 + 36/36 + 10 项截图断言 + CSP 6/6**；Windows Chrome 158（`--enable-unsafe-webgpu`）同一页面 **24/24 + 5/5 + 36/36 + CSP 6/6**，截图 10/10 经 WSL Pillow 校验）：
  - JS 胶水：pointer/wheel/key/focus/close 事件与 rAF 合并、pointer 坐标 DPR 换算、`present` 写入 2D Canvas、close 钩子；
  - 无障碍桥：`createAccessibilityBridge` 隐藏 ARIA 树（role/aria-label/data-bounds）、节点增删、`aria-live` 播报；
  - IME：隐藏 input 的 compositionstart/update/end 与提交/取消；
  - 剪贴板：`createClipboardHost` 内存回退；
  - WebGPU：适配器/管线创建、验证错误作用域、纯色矩形、2×2 蓝色纹理、scissor 裁剪、alpha 0.5 混合（反预乘 RGBA 断言）、Canvas 呈现代码路径无验证错误；
  - wasm loader：生成的 `.mjs`（补齐 env 桩后）加载并初始化（内存 3,538,944 B）；原 json 导出仍只暴露 loader API。
  - wasm 应用入口：`browser_app.html` + `fview_wasm_runtime.js`：`registerFont` 返回 1 且 `fontCount=1`、按钮区域字形像素 >10、`fview_init`/首帧 200×160/Canvas 背景与红色块/点击变绿与 ARIA `Count 1`/IME 提交「你好」/键盘 `a` 得到「你好a」/Ctrl+V 粘贴「AB」得到「你好aAB」/resize 240×180/胶水 pointer 事件触发帧并 `Count 2`/shutdown 后 frame=0。
- Windows Chrome 运行（可选）：
  ```powershell
  # 先在 f_view_wasm 根启动静态服务（如 python -m http.server 8782）
  $env:CDP_CHROME="C:\Program Files\Google\Chrome\Application\chrome.exe"
  $env:CDP_GPU_FLAGS="--enable-unsafe-webgpu"
  python js/selftest/cdp_eval.py "http://127.0.0.1:8782/js/selftest/index.html" 30 "window.__SELFTEST__ ? JSON.stringify(window.__SELFTEST__) : null"
  ```
- 失败征兆：`navigator.gpu` 缺失（浏览器/安全上下文不支持）；`adapter` 为空（无可用 GPU/驱动，需要启用 WebGPU 或 SwiftShader 标志）；`webgpu` 验证错误非 null；wasm 加载报 `unknown section code`（旧运行时，如 Node 18，改用 Chromium/新 Node）。

## 浏览器应用入口（add-f-view-wasm-entry）

- 构建（WSL cjcj 0.0.9）：
  ```bash
  source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh
  export CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx
  export CANGJIE_STDX_PATH=$CANGJIE_STDX_STATIC_PATH
  export CANGJIE_STDX_DYNAMIC_PATH=$CANGJIE_STDX_STATIC_PATH
  cd f_view_wasm && bash build_wasm.sh
  ```
  `build_wasm.sh` 把 `wasm_adapter/*.cj`（`WasmJsHost.cj`、`WasmEntry.cj`）临时并入 `src/`，`[target.wasm32-js] link-option="--import-undefined"` 把 `foreign func fview_js_*` 链接为 `env` imports，产物导出 `fview_*` 原始 wasm 函数；构建结束自动清理，不污染原生 `cjpm test`。
- 浏览器使用：
  ```js
  import { loadFViewWasm } from "./js/fview_wasm_runtime.js";
  const canvas = document.querySelector("#view");
  const app = await loadFViewWasm("./f_view_wasm@fountain.wasm", { canvas });
  app.init(400, 300, window.devicePixelRatio || 1);
  app.frame();                       // 绘制并 present 到 Canvas 2D
  // 也可直接调用：app.pointer(1, x, y, 0); app.key(true, "a"); app.imeCommit("你好");
  // app.resize(480, 320, dpr); app.shutdown();
  ```
  `loadFViewWasm` 内置 WASI 预览 1 最小垫片与 `env` 宿主回调，完成 Cangjie wasm 运行时初始化，并把 `fview_*` 包装成 JS 可调用的数字参数函数（字符串经 `malloc/free` 写入 UTF-8）。传入 `canvas` 时会创建 `attachFViewWasm` 胶水：`present` 自动 `putImageData` 上屏，DOM 指针/滚轮/键盘/焦点事件经胶水调用 wasm 入口。`fview_init` 的演示界面包含色块（点击按钮后在红/绿间切换）、按钮 `Count N` 与 TextField；字体通过 `app.registerFont("Sans", ttfBytes)`（或 `options.fonts`）在 `fview_init` 前注册，剪贴板通过 `app.setClipboard(textOrBytes)` 预置、Ctrl+V 经 `fview_js_clip_read` 读取。
- 导出入口：`fview_init(width,height,dpr)->1`、`fview_frame(id)->1`、`fview_register_font(familyPtr,familyLen,dataPtr,dataLen)->1`、`fview_font_count()`、`fview_pointer(id,kind,x,y,button)`、`fview_wheel(id,x,y,dx,dy)`、`fview_resize(id,w,h,dpr)`、`fview_key(id,down,keyPtr,keyLen,shift,ctrl,alt,meta)`、`fview_ime_preedit/commit/cancel`、`fview_focus`、`fview_close`、`fview_shutdown(id)`；wasm imports 为 `env.fview_js_present/wakeup/now_ms/clip_read/clip_write/a11y_update/a11y_announce`。
- 自测：`browser_app.html` 自动验证 34 项（init 后字节/data URL 字体加载与重注册、DOM composition IME、navigator 剪贴板双向与拒绝回退、滚轮列表、RGBA 快照 SHA-256 回归、首帧/16 点击帧基准）；WSL 与 Windows Chrome 均通过。可见演示页：`demo/index.html`。


### CSP / 安全上下文检查与运行时提示（add-gui-final-boundaries）

- `fview_wasm_runtime.js` 新增 `cspHint(error)`、`describeEnvironment()`（`secureContext`/`hasClipboard`/`crossOriginIsolated`/`hasFetch`/`origin`）、`explainClipboardError(message)`；`loadFViewWasm` 捕获 fetch/WebAssembly 编译/实例化错误并抛出带 `wasm-unsafe-eval` 提示的 `Error`（记录 `state.lastLoadError`，`cspBlocked` 标记），剪贴板失败记录带中文解释（权限拒绝/非安全上下文/不可用）。
- `js/selftest/csp_server.py` 按路径返回不同 CSP 响应头：`csp_blocked.html` 不含 `wasm-unsafe-eval`（预期 `WebAssembly.compile` 被拒绝且页面显示提示），`csp_ok.html` 含 `'wasm-unsafe-eval'`（预期加载 wasm、注册字体、渲染一帧并输出环境摘要）；`csp_verify.py` 校验两页 `__CSPTEST__` 的 6 项断言，`run_selftest.sh` 自动起服务并纳入汇总。
- 实测：WSL Chromium 159+SwiftShader 与 Windows Chrome 158（`--enable-unsafe-webgpu`）均通过：JS/WebGPU 24/24、wasm loader 5/5、wasm 应用 36/36、截图 10/10、CSP 6/6。

控件总览示例页 `demo/showcase.html` 也支持深色版：`demo/showcase.html?theme=dark`（导出入口 `fview_use_showcase_dark`，会话使用 `Theme.dark()`，配合 `buildShowcase(..., dark: true)`）。
