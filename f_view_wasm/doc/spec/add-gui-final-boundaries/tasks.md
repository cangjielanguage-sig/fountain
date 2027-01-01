# Tasks

- [x] 1. f_ui CSS：`@keyframes` 解析与采样、`animation-*`、`:has()`、`@font-face`、`vw/vh/vmin/vmax/rem/em/%`、`::before/::after`、`:empty/:only-child/:nth-last-child/[attr*=]/[attr|=]`，补测试并回归 f_ui
- [x] 2. f_font：GSUB ScriptList/LangSys 选择与 `vert`；GPOS（type 2 format 1/2、type 9 扩展）字距/定位；UAX#9 重写（括号 N0、弱类型 W1–W7、L1）；补测试并回归 f_font/f_ui
- [x] 3. f_gfx：Windows WGL/OpenGL 后端（隐藏窗口 + 兼容上下文 + GLSL 130 + FBO 回读）与降级回退；Windows 本机 cjcj 像素对照测试
- [x] 4. f_view：Linux AT-SPI D-Bus 桥（`libdbus-1` 动态绑定，Properties/Accessible/Component/Embed/Announcement）与协议级测试
- [x] 5. f_view_wasm：运行时加载错误提示 + `describeEnvironment`/`explainClipboardError`；CSP 阻断页/放行页 + `csp_server.py` + 自测接入
- [x] 6. 跨端回归：Android build/test-compile、wasm cjcj build + 无头自测、WSL 各模块测试
- [x] 7. 文档（各 README 中英、技能 1.10.0、verify 文档）、openspec 归档与提交推送
