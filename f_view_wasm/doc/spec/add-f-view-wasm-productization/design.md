# Design

- 字体：`fview_register_font` 在会话存在时调用 `ViewSession.registerFont`（engine.register + `UiApp.refreshTextLayout` 清测量缓存/失效文本节点缓存/requestFrame），否则入全局字体表待 `fview_init` 注入；`fview_load_font` 通过 `JsWasmHost.loadFont` → `env.fview_js_load_font` 取 `[u32 len][bytes]`；运行时 `loadFontBytes` 支持 URL/字节并写入 JS 字体表后走宿主路径。
- 剪贴板：`fview_js_clip_write` 更新本地缓存后异步 `navigator.clipboard.writeText`；`readClipboardFromNavigator()` 异步 `readText` 更新缓存；拒绝时保留旧缓存并记 `lastClipboardError`；`options.clipboardBridge` 可注入。
- 测试：`browser_app` 34 项，含 init 后字节/data URL 字体加载、DOM composition IME、剪贴板双向/拒绝、滚轮列表、Canvas RGBA SHA-256 快照回归 `9f1093e9…`、首帧/16 点击帧基准；可见页 `demo/index.html`。
