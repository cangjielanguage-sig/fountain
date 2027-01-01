# Design: add-f-view-wasm-entry

## 构建接入

- cjcj 的 `wasm-js` 目标默认把未解析符号当错误；`[target.wasm32-js] link-option = "--import-undefined"`（实测 `link-option` 在 target 节生效）把 `foreign func fview_js_*` 链接为 `env` 模块的 wasm imports。
- `build_wasm.sh` 在调用 `cjpm build --target wasm32-js` 前把 `wasm_adapter/WasmJsHost.cj`、`wasm_adapter/WasmEntry.cj` 复制为 `src/__wasm_adapter_*.cj`，并用 `sed` 删除自包 `import fountain::f_view_wasm.*`（否则 cjpm 报 cyclic dependency）；`trap` 在退出时删除临时文件。原生 `cjpm test` 不扫描 `wasm_adapter/`，仍 5/5。

## C ABI 与入口语义

- `@C` 导出函数经 cjcj wasm 链接为原始 wasm 导出；整数参数统一用 Int32（wasm i32），浮点用 Float64（f64），字符串用 `(CPointer<Byte>, Int32)`（wasm i32 指针+长度）；避免 JS 侧 BigInt 参数转换。
- 会话状态放在包级 `Option<ViewSession>`/`Option<WasmPlatformDriver>`；`fview_init(width,height,dpr)` 重建会话（先释放旧会话），创建 `JsWasmHost` + `WasmPlatformDriver` + `ViewSession`，返回 1；无效尺寸返回 0。
- 事件入口把参数转发给 `WasmPlatformDriver`（`onPointer/onWheel/onKey/onIme*/onFocus/onClose/configureMetrics`），返回 1/0 表示是否入队；`fview_resize` 同时更新演示界面根尺寸并在下一帧生效。
- `fview_init` 内置演示界面：根 Column（200×160 vp 默认，深色背景、padding 8）→ 64×48 色块（点击按钮后红/绿切换）→ 160×40 按钮（label `Count N`，点击 N+1）→ 200×36 TextField（受控 `text` 信号，支持 IME/键盘）。不依赖外部字体（缺字体时文本不渲染，但布局/背景/语义/事件完整）。
- `fview_key`/`fview_ime_*` 通过 wasm 线性内存读取 UTF-8 字符串构造 Cangjie `String`；`entryReadUtf8` 处理空指针/零长度。

## 浏览器运行时

- `js/fview_wasm_runtime.js` 的 `loadFViewWasm(wasmUrlOrBytes, options)`：`WebAssembly.compile/instantiate`，提供 WASI 预览 1 最小垫片（`environ_get/sizes_get`、`clock_time_get`、`fd_*`、`proc_exit`）和 `env` 回调（`present/wakeup/now_ms/load_font/clip_*/a11y_*`）。`now_ms` 返回 BigInt；`present` 的 `widthPx/heightPx/generation` 是 i64 BigInt，转 Number 后复制 RGBA 并回调/绘制。
- 初始化序列与 cjcj loader 一致：`__wasm_call_ctors()` → `CJ_MRT_CjRuntimeInit()` → `CJ_MRT_PreInitializePackage(0)`。
- 字符串参数包装：`malloc` 分配、`new Uint8Array(memory.buffer, ptr, len)` 写入 UTF-8（每次新建视图以应对内存增长）、`free` 释放。
- 与 `attachFViewWasm(canvas, wrappers, 1)` 对接：若传 `canvas`，`present` 默认调用 `glue.present(width,height,rgba)`；事件由胶水转换后调用 wrappers（`fview_frame/pointer/wheel/resize/key/focus/close`）。返回 `api`（`init/frame/pointer/wheel/resize/key/imePreedit/imeCommit/imeCancel/focus/close/shutdown` 及 `raw/state/glue`）。
- 生成的 `.mjs` loader 只暴露通用 loader API，不暴露原始 wasm 导出；`wasm_loader` 自测在提供 env 桩函数后验证其仍可加载初始化。

## 测试

- `browser_app.mjs`（14 项）：runtime/入口存在；`fview_init` 返回 1；首帧 200×160；Canvas 背景/红色块像素；ARIA 树含 `button`/`Count 0`；点击 (40,76) 后色块变绿、ARIA `Count 1`；点击 TextField 后 IME 提交「你好」、键盘 `a` 后值为「你好a」；resize 后帧 240×180；Canvas 派发 pointerdown/up 经胶水触发帧并变为 `Count 2`；shutdown 后 `frame()` 返回 0。
- WSL Chromium 159（SwiftShader）与 Windows Chrome 158 均实跑通过：JS/WebGPU 24/24、wasm loader 5/5、wasm app 14/14。
