# Spec Delta: f-view/wasm

## ADDED Requirements

### Requirement: wasm 构建纳入适配层并导出 fview_* 入口
系统 SHALL 提供 `f_view_wasm/build_wasm.sh`，在 `cjpm build --target wasm32-js` 前把 `wasm_adapter/*.cj` 临时并入 `src/` 并在退出时清理；`[target.wasm32-js]` MUST 启用 `link-option = "--import-undefined"` 使 `foreign func fview_js_*` 成为 wasm `env` imports。构建产物 MUST 导出 `fview_init/fview_frame/fview_pointer/fview_wheel/fview_resize/fview_key/fview_ime_preedit/fview_ime_commit/fview_ime_cancel/fview_focus/fview_close/fview_shutdown` 原始 wasm 函数，且原生 `cjpm test` 不受影响。

#### Scenario: 构建导出入口且原生测试不受影响
- **WHEN** 在 WSL 用 cjcj 0.0.9 运行 `bash build_wasm.sh` 后检查 wasm 导出/导入，并运行原生 `cjpm test`
- **THEN** wasm 导出包含全部 `fview_*` 与 `malloc/free`，imports 含 `env.fview_js_present/wakeup/now_ms/clip_write/a11y_update/a11y_announce`；`src/` 无残留临时文件；原生测试 5/5 通过

### Requirement: 浏览器运行时与真实界面驱动
系统 SHALL 提供 `js/fview_wasm_runtime.js` 的 `loadFViewWasm(input, options)`：以 WASI 预览 1 最小垫片和 `env` 宿主回调实例化 wasm，执行 Cangjie 运行时初始化序列，返回 `init/frame/pointer/wheel/resize/key/ime*/focus/close/shutdown` 等包装入口；提供 `canvas` 时必须经 `attachFViewWasm` 可把 `present` 位图写入 Canvas 2D 并处理指针/滚轮/键盘/焦点事件。内置演示界面 MUST 在点击按钮时切换色块颜色与按钮语义标签，在聚焦 TextField 后接受 IME 提交与键盘输入，并在 resize 后以新尺寸呈现。

#### Scenario: 无头浏览器端到端驱动 wasm 界面
- **WHEN** 无头 Chromium 加载 `js/selftest/browser_app.html` 并依次执行初始化、首帧、按钮点击、IME 提交、键盘输入、resize、Canvas 胶水指针事件与 shutdown
- **THEN** `fview_init` 返回 1，首帧 200×160 且 Canvas 色块为红色，点击后变绿且语义含 `Count 1`，输入后语义含「你好a」，resize 后帧 240×180，胶水事件触发新帧并变为 `Count 2`，shutdown 后 `fview_frame` 返回 0（14/14 断言通过）
