# Spec Delta: f-view/wasm

## ADDED Requirements

### Requirement: 加载失败与安全上下文的可见提示
系统 SHALL 在 `fview_wasm_runtime.js` 中捕获 wasm 获取/编译/实例化异常并附加可读提示（CSP 阻止 WebAssembly 时提示需要 `'wasm-unsafe-eval'`），提供 `describeEnvironment()`（secureContext、hasClipboard、crossOriginIsolated、origin）与 `explainClipboardError(message)`；`demo` 在加载失败与剪贴板失败时显示对应提示。

#### Scenario: CSP 阻断时的错误提示
- **WHEN** 页面以不含 `'wasm-unsafe-eval'` 的 CSP 响应头加载 `csp_blocked.html` 并调用 `loadFViewWasm`
- **THEN** 加载以异常拒绝，页面文本包含 `wasm-unsafe-eval` 提示，`window.__CSPTEST__` 记录 `blocked: true` 与错误信息

#### Scenario: CSP 放行与应用成功
- **WHEN** 页面以包含 `'wasm-unsafe-eval' 'self'` 的 CSP 加载 `csp_ok.html`
- **THEN** 应用初始化并绘制一帧，`window.__CSPTEST__` 记录 `ok: true`、`fontCount >= 1`、`secureContext` 与环境字段

### Requirement: CSP 自动检查页与自测接入
系统 SHALL 提供 `js/selftest/csp_server.py`（按路径返回不同 CSP 响应头并提供静态文件）与 `csp_blocked.html/.mjs`、`csp_ok.html/.mjs`，并在 `run_selftest.sh` 中启动该服务器用无头 Chromium 校验两页结果。

#### Scenario: 自测脚本运行 CSP 检查
- **WHEN** 执行 `f_view_wasm/js/selftest/run_selftest.sh`（wasm 产物已构建）
- **THEN** 输出包含 CSP 检查通过项（阻断与放行两页均通过），整体退出码为 0
