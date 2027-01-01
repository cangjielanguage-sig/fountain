# Design

## f_ui CSS（f_ui/src/style/StyleSheet.cj）

- `@keyframes name { from { .. } 50% { .. } to { .. } }`：`parseRules` 分支解析关键帧，保存为 `CssKeyframes(name, frames: Array<CssKeyframe(percent, decls)>)`；`StyleSheet.keyframes(name)`、`sampleKeyframes(name, t): Option<Modifier>`（对支持的属性按区间线性插值：opacity、color、background-color、border-color、transform、border-radius）；`animation-name`/`animation-duration`/`animation-timing-function`/`animation-iteration-count`/`animation-direction` 由 `StyleSheet.animationForElement` 解析为 `CssAnimation`，`sampleAnimation(anim, timeMs)` 计算方向/迭代/延迟/缓动后的 `Modifier`。
- `:has(sel)`：`cssCompoundMatchesElement` 遍历 `el.siblings` 后代，支持后代与 `>` 子选择器；`cssCompoundSpecificity` 计入 `:has` 参数。
- `@font-face`：解析 `font-family`/`src`/`font-weight`/`font-style` 为 `CssFontFace`，`StyleSheet.fontFaces()` 暴露。
- 单位：`cssUnitValue(text, ctx)` 引入 `CssUnitContext(widthPx, heightPx, rootFontPx, fontPx, percentBasePx)`；`vw/vh/vmin/vmax` 依视口，`rem` 依根字号（默认 16，可从 `:root { font-size }` 派生），`em` 依元素计算字号（`modifierForElement` 先解析自身 `font-size`，否则继承 `parent` 字体或 16），`%` 依 `percentBasePx`（width 用视口宽、height 用视口高、padding/margin 用视口宽）。
- 伪元素：选择器识别 `::before`/`::after`，规则单独存放；`StyleSheet.pseudoElement(el, which)` 返回 `Option<CssPseudoElement(content, modifier)>`。
- 选择器扩展：`:empty`、`:only-child`、`:nth-last-child`、属性 `*=` 与 `|=`。

## f_font 文本（f_font/src/ttf/TrueTypeFont.cj、shape/Shaping.cj、layout/TextLayout.cj）

- GSUB 解析保留 ScriptList（DefaultLangSys 与 LangSysRecord）与 FeatureList（tag → lookup 索引），decode lookup（type 1 单替换、type 4 连字）为按 lookup 索引组织的表；`gsubLookups(script, langSys, vertical)` 选择默认或指定语言系统并按特性标签（水平：liga/rlig/calt/dlig/ccmp/clig；竖排另加 vert/vrt2）筛选。`TextStyle` 增加 `scriptTag`/`languageTag`（空则默认）。`BasicShaper` 使用选择后的单替换/连字；竖排模式启用 `vert`。`TrueTypeFont` 公开 `gsubFeatureTags(script, langSys)` 与 `gsubSingleWith(glyph, script, langSys, vertical)`。
- GPOS 解析 ScriptList/FeatureList/LookupList，启用 `kern`；lookupType 2 format 1（PairValueRecord）与 format 2（ClassDef1/2 类矩阵）、lookupType 9 扩展解包；`TrueTypeFont.gposAdjust(left, right, script, langSys)` 返回 `GposPairAdjustment(xPlacement, yPlacement, xAdvance, yAdvance, xAdvance2, ...)`（取第一字形值记录与第二字形 advance）。Shaper 优先 GPOS `kern`，无则回退 `kern` 表；应用到 ShapedGlyph 的 xOffset/yOffset 与 advance。
- UAX#9 重写 `reorderBidi`：完整字符类型分类（L/R/AL/EN/ES/ET/AN/CS/NSM/BN/B/S/WS/ON，含镜像括号表），X1–X8 显式嵌入/隔离（LRE/RLE/LRO/RLO/PDF/LRI/RLI/FSI/PDI），W1–W7（NSM 继承、EN→AN、ES/ET/CS 规则、ET 邻接 EN、EN→L），N0 括号配对（栈匹配、N0b 嵌套交换、仅最外层参与 N1/N2），N1–N2，I1–I2，L1 行尾重置，L2 反转。
- 竖排：`layoutVertical` 传 `WritingMode.Vertical` 给 shaper，`vert` 单替换生效。

## f_gfx Windows 后端（f_gfx/src/raster/WglGlRenderer.cj、EglFallback.cj）

- `@When[os == "Windows"]` 定义 `EglGlesRenderer <: Painter`：动态加载 `kernel32.dll`（LoadLibraryA/GetProcAddress/FreeLibrary）、`user32.dll`（CreateWindowExA/DestroyWindow）、`gdi32.dll`（GetDC/ReleaseDC/ChoosePixelFormat/SetPixelFormat）、`opengl32.dll`（wglCreateContext/wglMakeCurrent/wglDeleteContext/wglGetProcAddress 与 GL 1.1 函数）。创建隐藏窗口与 WGL 兼容上下文，GL 2.0+ 函数（shader/FBO/buffer/VAO 之外）经 `wglGetProcAddress` 解析；`#version 130` GLSL + `glBindAttribLocation`，离屏 RGBA8 纹理 + FBO 绘制、glReadPixels 回读翻转并反预乘，与 EGL 实现同语义（裁剪 scissor、透明度、白纹理）。
- `backendName()` 返回 `"opengl-wgl"`；失败/无驱动时降级 `GpuBatchRasterizer` 并 `markDegraded("wgl-...")`；`close()` 释放上下文与窗口。`EglFallback.cj` 仅保留给非 Linux/Windows 目标。
- 测试：Windows 本机 cjcj 运行 `EglGlesBackendTest`（现有测试按平台分支断言后端名：Windows 期望 `opengl-wgl`）与新增可跳过降级的对照断言。

## f_view Linux AT-SPI 桥（f_view/src/AtspiBridge.cj）

- `@When[os == "Linux"]` 新增 `AtspiBridge`：`libdbus-1.so.3` 动态绑定（dbus_bus_get、dbus_connection_send_with_reply_and_block、dbus_connection_add_filter、dbus_message_*、dbus_message_iter_* 等），连接会话总线后通过 `org.a11y.Bus.GetAddress` 获取无障碍总线（失败回退会话总线），注册唯一名，向 `org.a11y.atspi.Registry` 发送 `org.a11y.atspi.Socket.Embed`。
- 导出 `/org/a11y/atspi/accessible/root` 及按语义树索引的虚拟对象路径；处理 `org.freedesktop.DBus.Properties.Get/GetAll`（Name/Description/ChildCount/Role/Interfaces/States）、`org.a11y.atspi.Accessible` 方法（GetChildAtIndex/GetChildren/GetName/GetRole/GetRoleName/GetState/GetInterfaces/GetAttributes/GetParent/GetChildCount）、`org.a11y.atspi.Component.GetExtents`、`org.freedesktop.DBus.Introspectable.Introspect`、`org.freedesktop.DBus.Peer.Ping`；`updateSemantics(nodes)` 重建对象树，`announce(text)` 发送 `org.a11y.atspi.Event.Object.Announcement` 信号（信号从 root 发出）。
- `supportsNativeAnnounce()` 在桥连接成功时为 true。库缺失/总线不可用时保持 X11 属性桥回退。
- 测试：WSL 下 `dbus-run-session` 启动私有总线执行 `cjpm test`，`AtspiBridgeTest` 启动桥（无 registryd 时 Embed 失败不致命），用第二个 libdbus 连接或 `gdbus`/`dbus-send` 客户端查询对象属性/Children/GetExtents/State 断言。

## f_view_wasm CSP/安全上下文

- `fview_wasm_runtime.js`：`loadFViewWasm` 捕获 fetch/WebAssembly 编译实例化错误，附加 `cspHint`（含 wasm-unsafe-eval 提示）并记录 `state.lastLoadError`；导出 `describeEnvironment()`（secureContext、hasClipboard、crossOriginIsolated、userAgent）与 `explainClipboardError(msg)`。
- 新增 `js/selftest/csp_server.py`（对 `/js/selftest/csp_blocked.html` 返回不含 `wasm-unsafe-eval` 的 CSP，对 `/js/selftest/csp_ok.html` 返回含 `'wasm-unsafe-eval'` 的 CSP，其余正常）+ `csp_blocked.html/.mjs`（预期加载失败并在页面显示提示）、`csp_ok.html/.mjs`（预期加载成功并输出 `__CSPTEST__`）。`run_selftest.sh` 启动 csp_server 并用 CDP 校验两页结果。

## 跨端回归

- 重跑 Android `cjpm build` 与 `cjpm test --no-run`、wasm cjcj 构建与无头浏览器自测、WSL f_ui/f_font/f_gfx/f_view_core/f_view 测试；结果写入 `doc/verify-add-gui-final-boundaries.md`。
