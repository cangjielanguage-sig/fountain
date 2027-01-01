# 验证记录：add-f-view-wasm-productization

- WSL cjcj 构建成功；`run_selftest.sh`（WSL Chromium 159 SwiftShader）：JS/WebGPU 24/24、wasm loader 5/5、wasm app 34/34；像素快照 SHA-256 `9f1093e9cff03f1812b25320e820c01d16cc98dd1a92a99f3c8148f9e0fdc449`。
- Windows Chrome 158 同一 browser_app：34/34，快照哈希一致；基准：Windows 首帧 22.9ms、点击帧 median 6.3ms / p95 6.8ms；WSL 首帧 114.8ms（冷启动波动）、点击帧 median 6.8ms / p95 8.5ms。
- 原生回归：`f_ui` 109/109、`f_view_core` 21/21（`TextMeasurer.clearCache`、`UiApp.refreshTextLayout`、`ViewSession.registerFont`）。
- 演示页：`f_view_wasm/demo/index.html`（Canvas/按钮/TextField/IME/ScrollView 列表/剪贴板按钮/合成字体）。
- 未完成：WebGPU 真实画布截图验收、CSS @keyframes/:has/@font-face 等、GPOS/ScriptList/UAX#9 括号/vert、Windows WGL 后端、设备实机验收。
