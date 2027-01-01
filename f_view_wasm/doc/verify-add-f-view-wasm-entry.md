# 验证记录：add-f-view-wasm-entry

日期：2027-01-01。范围：把 `wasm_adapter` 纳入 `wasm32-js` 构建并导出 `fview_*` 入口，提供可自动验收的浏览器运行时与端到端自测。

## 实现摘要

- **构建接入**：`f_view_wasm/cjpm.toml` 增加 `[target.wasm32-js] link-option = "--import-undefined"`，使 `WasmJsHost.cj` 的 `foreign func fview_js_*` 链接为 wasm `env` imports；`f_view_wasm/build_wasm.sh` 构建前把 `wasm_adapter/*.cj` 临时写入 `src/__wasm_adapter_*.cj`（删除同包 `import fountain::f_view_wasm.*`，避免 cjpm cyclic dependency），构建后 `trap` 清理。
- **C ABI 导出**（`wasm_adapter/WasmEntry.cj`）：`@C` 导出 `fview_init`、`fview_frame`、`fview_pointer`、`fview_wheel`、`fview_resize`、`fview_key`、`fview_ime_preedit`、`fview_ime_commit`、`fview_ime_cancel`、`fview_focus`、`fview_close`、`fview_shutdown`。整数参数统一 Int32、浮点 Float64、字符串 `(CPointer<Byte>, Int32)`，JS 侧无需 BigInt。
- **演示界面**：`fview_init` 创建 `JsWasmHost` + `WasmPlatformDriver` + `ViewSession`，内置 Column：64×48 色块（点击按钮后红/绿切换）、`Count N` 按钮（点击递增）、受控 TextField（支持 IME/键盘输入），默认 200×160 vp；不依赖外部字体。
- **浏览器运行时**（`js/fview_wasm_runtime.js`）：`loadFViewWasm(input, options)` 直接 `WebAssembly.instantiate` 原始 wasm；提供 WASI 预览 1 最小垫片（`environ_*`、`clock_time_get`、`fd_*`、`proc_exit`）和 `env` 宿主回调（`present/wakeup/now_ms/load_font/clip_*/a11y_*`）；执行 `__wasm_call_ctors → CJ_MRT_CjRuntimeInit → CJ_MRT_PreInitializePackage(0)`；字符串参数经 `malloc/free` 写入 UTF-8；传入 `canvas` 时与 `attachFViewWasm` 胶水对接（`present` 走 `putImageData`，DOM 事件回调 wasm 入口）。
- **自测**：`js/selftest/browser_app.html/.mjs` 14 项断言，`run_selftest.sh` 汇总三组自测。

## 验证结果（2027-01-01 实跑）

| 检查 | 环境 | 结果 |
| --- | --- | --- |
| wasm 构建 | WSL cjcj 0.0.9 `bash build_wasm.sh` | 成功；raw exports 含 12 个 `fview_*` 与 `malloc/free`；imports 含 `env.fview_js_present/wakeup/now_ms/clip_write/a11y_update/a11y_announce`；`src/` 无残留临时文件 |
| 原生逻辑测试 | WSL `cd f_view_wasm && cjpm test` | **5/5** |
| 浏览器自测（WSL） | Chromium 159 + SwiftShader Vulkan，`bash js/selftest/run_selftest.sh` | JS/WebGPU **24/24**、wasm loader **5/5**、wasm app **17/17**（后续补齐字体/剪贴板后） |
| 浏览器自测（Windows） | Windows Chrome 158 `--enable-unsafe-webgpu` | 同一页面 JS/WebGPU **24/24**、wasm loader **5/5**、wasm app **17/17**（后续补齐字体/剪贴板后） |

`browser_app` 断言明细：runtime 加载、`fview_init=1`、首帧 200×160、Canvas 背景 `(20,20,26)`、色块初始红 `(217,38,38)`、ARIA 树含 `button`/`Count 0`、点击 (40,76) 后色块绿 `(26,204,51)` 且 ARIA `Count 1`、点击 TextField 后 IME 提交「你好」、键盘 `a` 后值为「你好a」、resize 后帧 240×180、Canvas 派发 pointerdown/up 经胶水触发新帧并变 `Count 2`、shutdown 后 `frame()` 返回 0。产物体积约 2.9 MB。

## 已知边界

- 字体与剪贴板读取已由 `add-f-view-wasm-font-clipboard` 补齐：`fview_register_font`/`fview_js_clip_read` 接入（见 `verify-add-f-view-wasm-font-clipboard.md`）；`fview_js_load_font` 仍返回空（字体经显式注册）。
- 生成的 cjcj `.mjs` loader 仅暴露通用 loader API（不暴露 raw `fview_*`），完整应用使用 `fview_wasm_runtime.js`；`.mjs` 加载测试在补齐 env 桩函数后通过。
- 真实浏览器可见呈现/中文文字渲染仍需用户目验；本机浏览器自动化覆盖 Canvas 2D 像素（putImageData）而非 GPU 合成截图。
- 未改变：HarmonyOS 缺 sysroot、Apple 仅代码、Android 设备运行需用户。

## 关联文档

- 规格副本：`f_view_wasm/doc/spec/add-f-view-wasm-entry/`
- 说明：`f_view_wasm/README.md` / `README_en.md`
- 自测入口：`f_view_wasm/js/selftest/run_selftest.sh`（`index.html`、`wasm_loader.html`、`browser_app.html`）
