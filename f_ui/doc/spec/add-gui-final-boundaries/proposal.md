# Proposal: add-gui-final-boundaries

补齐图形界面库剩余的规格边界与平台后端：`f_ui` CSS 引擎新增 `@keyframes` 动画采样、`:has()`、`@font-face`、`vh/vw/vmin/vmax/rem/em` 与百分比单位、`::before/::after` 伪元素与更多选择器；`f_font` 新增 GPOS 字距/定位（lookupType 2/9）、GSUB ScriptList 语言系统选择、竖排 `vert` 替换与更完整的 UAX#9（括号配对 N0、弱类型 W1–W7）；`f_gfx` 新增 Windows 原生 OpenGL/WGL 后端（`EglGlesRenderer` 的 Windows 实现，非 Windows/Linux 保持降级回退）；`f_view` 新增 Linux AT-SPI D-Bus 桥（经 `libdbus-1` 动态绑定导出语义树与无障碍事件，协议级测试）；`f_view_wasm` 新增 CSP/安全上下文检查页与运行时失败提示；并重跑 Android/wasm 跨端回归。

范围外：HarmonyOS sysroot 编译、Android 实机、Apple 目标机 Xcode 编译与运行。
