# 验证记录：add-f-view-wasm-font-clipboard

日期：2027-01-01。范围：补齐 wasm 浏览器的字体加载入口与剪贴板读取入口。

## 实现摘要

- **字体**：`WasmEntry.cj` 新增 `@C` 导出 `fview_register_font(familyPtr, familyLen, dataPtr, dataLen)` 与 `fview_font_count()`；全局字体表在 `fview_init` 转为 `WasmDriverOptions.fonts` 注入 `TextEngine`（须在 `fview_init` 前注册）。`fview_wasm_runtime.js` 新增 `app.registerFont(family, bytes)` 与 `options.fonts`，通过 `malloc/free` 写入 family/TTF 字节调用导出。
- **剪贴板读取**：`JsWasmHost.readClipboardBytes()` 读取 `fview_js_clip_read()` 返回的 `[u32 小端长度][字节]` 缓冲（空指针/0/超 16 MiB 返回 None）；`fview_wasm_runtime.js` 实现 `fview_js_clip_read`（复用 `state.hostBufferPtr` 宿主缓冲、`shutdown` 释放），新增 `app.setClipboard(data)`/`app.getClipboard()`/`options.clipboard`；`fview_js_clip_write` 仍同步 JS 状态。
- **测试字体**：`js/selftest/make_test_font.mjs` 移植合成字体构造器，映射空格、数字、`Count`/`AB` 字母与「中文你好」到 6 个方框字形。

## 验证结果（2027-01-01 实跑）

| 检查 | 环境 | 结果 |
| --- | --- | --- |
| wasm 导入/导出 | `bash build_wasm.sh`（WSL cjcj 0.0.9） | 导出含 `fview_register_font`、`fview_font_count`；imports 含 `env.fview_js_clip_read` 等 7 个 env 函数 |
| 浏览器自测（WSL） | Chromium 159 + SwiftShader，`run_selftest.sh` | JS/WebGPU **24/24**、wasm loader **5/5**、wasm app **17/17** |
| 浏览器自测（Windows） | Windows Chrome 158 `--enable-unsafe-webgpu`（browser_app） | wasm app **17/17** |

`browser_app` 新增断言：`registerFont` 返回 1 且 `fontCount()==1`；按钮区域 (8,56,160,40) 出现 >10 个亮色字形像素；`setClipboard("AB")` + Ctrl+V 后 TextField 语义值为「你好aAB」。

## 边界

- `fview_js_load_font` 仍返回空：字体经显式 `fview_register_font` 注册（不走 `WasmHost.loadFont`）；字体必须在 `fview_init` 前注册，运行中重注册需重新 `fview_init`。
- `fview_wasm_runtime.js` 的剪贴板内容是同步预置的 `setClipboard`/`options.clipboard`；`navigator.clipboard.readText()` 为异步 API，需应用在用户手势中读取后调用 `setClipboard`。
- 生成字体仅用于测试（无真实字体文件入库）；真实字体渲染需应用注入自己的 TTF。
