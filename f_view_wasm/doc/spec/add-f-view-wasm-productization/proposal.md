# Proposal: add-f-view-wasm-productization

补齐 wasm 浏览器产品化：运行期字体加载/重注册、剪贴板双向异步桥与拒绝回退、可见 demo（Canvas/按钮/TextField/IME/滚动列表）、DOM IME/像素回归/性能基准；核心增加 `TextMeasurer.clearCache`、`UiApp.refreshTextLayout`、`ViewSession.registerFont`。
