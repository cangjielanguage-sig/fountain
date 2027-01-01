# Spec Delta: f-view/wasm

## ADDED Requirements

### Requirement: wasm 运行期字体加载与重注册
系统 SHALL 导出 `fview_load_font` 并实现 `env.fview_js_load_font` 长度前缀缓冲；`loadFontBytes(urlOrBytes, family)` SHALL 在 init 后通过 `ViewSession.registerFont` 即时刷新文本布局；`UiApp.refreshTextLayout` MUST 清测量缓存并失效文本节点缓存。

#### Scenario: init 后加载与重注册
- **WHEN** 无字体 init/首帧后 `await app.loadFontBytes(font, "Sans")`，再 `registerFont` 与 data URL 加载 AltSans
- **THEN** 首帧无亮色字形；加载后 `fontCount()==1`、按钮亮色像素 >10；重注册 count=1；URL 加载后 count=2

### Requirement: 剪贴板双向异步桥与回退
系统 SHALL 在 `fview_js_clip_write` 后异步调用 `navigator.clipboard.writeText`，提供 `readClipboardFromNavigator()`；不可用或拒绝时 MUST 保留本地缓存、Ctrl+V 仍可用。

#### Scenario: read/write/deny 与 Ctrl+C/X/V
- **WHEN** 注入 clipboardBridge 依次读取 NAV 粘贴、Ctrl+C、Ctrl+X、粘贴恢复、拒绝后读取/粘贴/复制
- **THEN** 文本依次为「你好aABNAV」并写回；剪切清空可粘贴恢复；拒绝后读取 false、缓存保留、粘贴重复成功

### Requirement: 可见 demo、DOM IME、像素回归与性能基准
系统 SHALL 提供 `demo/index.html` 演示页，并自动验证真实 DOM composition IME、滚轮列表、Canvas 固定态 RGBA SHA-256 回归与首帧/点击帧基准。

#### Scenario: 自测与基准
- **WHEN** 运行 `bash js/selftest/run_selftest.sh`
- **THEN** JS/WebGPU 24/24、wasm loader 5/5、wasm app 34/34；WSL 与 Windows Chrome 通过
