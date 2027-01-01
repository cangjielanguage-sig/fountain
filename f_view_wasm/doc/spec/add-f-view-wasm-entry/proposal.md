# Proposal: add-f-view-wasm-entry

## Why

`f_view_wasm` 的 `wasm_adapter` 此前只是未纳入构建的模板：cjcj 产物 `f_view_wasm@fountain.wasm` 仅导出 loader 运行时（`malloc/free/_initialize` 等），没有 `fview_*` 应用入口，浏览器无法驱动真实界面；`wasm_adapter/WasmJsHost.cj` 的 `foreign func fview_js_*` 也未链接为 wasm imports。

## What Changes

- 构建接入：`f_view_wasm/cjpm.toml` 为 `wasm32-js` 配置 `link-option = "--import-undefined"`；新增 `f_view_wasm/build_wasm.sh`，构建前临时把 `wasm_adapter/*.cj` 并入 `src/`（去掉同包自引用），构建后清理，原生 `cjpm test` 不受影响。
- C ABI 入口：新增 `wasm_adapter/WasmEntry.cj`，`@C` 导出 `fview_init/fview_frame/fview_pointer/fview_wheel/fview_resize/fview_key/fview_ime_preedit/fview_ime_commit/fview_ime_cancel/fview_focus/fview_close/fview_shutdown`；内置演示界面（色块随点击在红/绿切换、按钮计数、TextField 输入），全局会话/驱动桥接 `WasmPlatformDriver` + `ViewSession`。
- 浏览器运行时：新增 `js/fview_wasm_runtime.js`，直接实例化 wasm（WASI 预览 1 最小垫片 + `env.fview_js_*` 宿主回调），完成 Cangjie wasm 运行时初始化序列，封装 `fview_*` 参数（字符串经 `malloc/free` UTF-8 写入），并与 `attachFViewWasm` 胶水/Canvas 2D 呈现对接。
- 自动验证：新增 `js/selftest/browser_app.html/.mjs`，无头 Chromium 自动验证初始化、首帧、Canvas 像素、按钮点击、ARIA 语义更新、IME 提交、键盘输入、resize、胶水指针事件路径与 shutdown；`run_selftest.sh` 汇总三组自测。
- 文档/验证记录：`f_view_wasm/README*.md`、`doc/verify-add-f-view-wasm-entry.md` 与技能同步。

## Impact

- 仅影响 `f_view_wasm` 构建/适配层/JS 与文档；不改 `f_ui`、`f_view_core`、`f_gfx` 公共 API；原生 `f_view_wasm` 测试保持 5/5。
