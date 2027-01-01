# 验证记录：add-gui-final-boundaries

日期：2027-01-01。范围：CSS/文本规格边界、Windows 原生图形后端、wasm CSP/安全上下文检查、跨端复跑、Linux AT-SPI 桥（详见 `f_view/doc/verify-add-gui-final-boundaries.md`）。

## 1. f_ui CSS 边界（WSL，cjpm test）

- 新增 `src/CssBoundaries_test.cj`（`CssBoundariesTest`，6 项）：`keyframesAndAnimationSampling`、`animationDirectionDelayEasingAndIteration`、`hasAndExtendedSelectors`、`fontFaceParsing`、`viewportUnitsPercentagesAndRootFont`、`pseudoElements`。
- 覆盖：`@keyframes`（from/50%/to）与 `animation` 简写/长写解析、`sampleKeyframes` 插值 opacity/transform/background-color/border-radius、`sampleAnimation` 的 delay/iteration/alternate/reverse/ease-in/infinite；`:has(.badge)` 特异性覆盖、`:has(> .header)` 仅直接子元素、`:empty`、`:only-child`、`:nth-last-child`、`[attr*=]`、`[attr|=]`；`@font-face` 的 family/src/format/weight/italic；`:root { font-size: 20px }` 驱动 `rem`、`1.5em` 依父级字号/`padding: 2em` 依元素字号、`vw/vh/vmin/vmax/%` 与 `calc/clamp`；`::before/::after` 评估内容与 Modifier 且不污染元素自身样式。
- 结果：`f_ui` 共 **115/115** 通过（原 109 + 新增 6）。

## 2. f_font 文本规格边界（WSL，cjpm test）

- 新增 `src/ttf/OpenTypeLayout.cj`（GSUB/GPOS 解析与解析结果、UAX#9 独立文件 `src/layout/Bidi.cj`）与 `src/OpenTypeLayout_test.cj`（`OpenTypeLayoutAdvancedTest`，6 项）：
  - `gsubScriptLanguageSystemSelection`：合成 GSUB（`latn` 默认 `liga`→lookup0、`TRK ` 语言系统 `calt`→lookup1），默认与显式 `latn` 得 glyph 4，`languageTag="TRK "` 得 glyph 5，未知脚本 `grek` 回退 `latn`；`gsubFeatureTags` 返回对应标签。
  - `verticalVertSubstitution`：`vert` 特性水平不启用（glyph 1）、竖排启用（glyph 5），`layout` 竖排同样生效。
  - `gposPairAdjustFormat1AndExtension`：format 1 `vf1=0x0F`/`vf2=0x04` 得 `xOffset=1.0`、`yOffset=-0.5`、advance `42/44`（`kern` 表的 +10px 被 GPOS 覆盖），无 GPOS 对时回退 `kern`；type 9 扩展解包结果一致。
  - `gposPairAdjustFormat2ClassMatrix`：类别矩阵（类对 1,1=+40、1,0=-20），`AB` 宽 94、`AC` 宽 78，未覆盖首字形 `DB` 不调整。
  - `uax9WeakTypesAndNsm`：NSM 继承 R、W7（`A12` 数字保持顺序）、W5（`$` 邻接 EN）、W2（AL 后 EN→AN 使 `$` 保持 ON）、W4（EN CS EN）的视觉顺序断言。
  - `uax9BracketPairsAndIsolates`：N0b（括号内含 L 匹配嵌入方向 L 时两侧强类型为 R 仍取 L）、RTL 基段落内括号+数字、未配对括号回退 N1/N2、RLI/PDI 隔离移除与 cluster 断言。
- 结果：`f_font` 共 **36/36** 通过（原 30 + 新增 6）。

## 3. f_gfx Windows 原生 WGL 后端（Windows 本机 cjcj 0.0.9）

- 新增 `src/raster/WglGlRenderer.cj`（`@When[os == "Windows"]` 版 `EglGlesRenderer`）：动态加载 `kernel32/user32/gdi32/opengl32`，隐藏 `STATIC` 窗口 + `PIXELFORMATDESCRIPTOR` + WGL 兼容上下文，`wglGetProcAddress` 解析 GL 2.0+，GLSL 130 + `glBindAttribLocation`，RGBA8 FBO + `glReadPixels` 翻转反预乘；`backendName()=="opengl-wgl"`；FBO 不完整/无 GL3 时回退 `GpuBatchRasterizer` 并 `markDegraded`。
- `src/raster/EglFallback.cj` 条件改为 `@When[os != "Linux" && os != "Windows"]`；`GpuPainter_test.cj` 的 `expectedGpuBackendName()` 按平台返回 `opengl-wgl`/`opengl-es-3`。
- 结果：Windows 本机 `cjpm.exe test`（GPU：Intel Arc Graphics）**52/52** 通过，含 `EglGlesBackendTest.eglHardwareRenderMatchesCpu`（非降级、纯色/2×2 纹理/透明/scissor/重复渲染与 CPU 一致）。
- WSL 复跑 `f_gfx` 52/52（Linux EGL 路径无回归）。

## 4. f_view_wasm CSP/安全上下文（WSL Chromium 159 + SwiftShader；Windows Chrome 158）

- 运行时 `js/fview_wasm_runtime.js`：`cspHint`、`describeEnvironment`、`explainClipboardError`，加载错误包装为带 `wasm-unsafe-eval` 提示的 Error 并记录 `state.lastLoadError`，剪贴板失败记录可读原因。
- 新增 `js/selftest/csp_server.py`（按路径返回 CSP 头）、`csp_blocked.html/.mjs`、`csp_ok.html/.mjs`、`csp_verify.py`，并接入 `run_selftest.sh`（临时服务器端口 `PORT+1`）。
- 结果：
  - WSL `bash js/selftest/run_selftest.sh`：JS/WebGPU **24/24**、wasm loader **5/5**、wasm 应用 **36/36**（bench 首帧 126.00ms、点击 median 7.30ms/p95 8.80ms、快照哈希 `9f1093e9…`）、截图 **10/10**（demo 基线 `57eba874…`/整页 `49ade79b…`）、**CSP 6/6**（blocked 页触发 wasm-unsafe-eval 提示；ok 页加载应用+字体并报告 secureContext）。
  - Windows Chrome 158（`--enable-unsafe-webgpu`）：JS/WebGPU 24/24、loader 5/5、应用 36/36（首帧 58.70ms、点击 median 7.60ms/p95 8.40ms）、CSP 6/6；截图用同一 Chrome 截取后在 WSL Pillow 校验 10/10（demo 基线 `3003794c…`/整页 `54265809…`）。

## 5. 跨端与回归

- WSL：`f_ui` 115/115、`f_font` 36/36、`f_gfx` 52/52、`f_view_core` 21/21、`f_view` 13/13（`dbus-run-session`，含 `AtspiBridgeTest` 2 项）、`f_view_wasm` 5/5。
- Android（nightly `1.3.0-alpha.20270101001009` + NDK r27d）：`cjpm build --target aarch64-linux-android` 成功（`libf_view*.so` 等），`cjpm test --target aarch64-linux-android --no-run` 编译成功。
- wasm cjcj：`build_wasm.sh` 成功（生成 `f_view_wasm@fountain.wasm`）。
- Windows 本机 cjcj：`f_gfx` 52/52、`f_view` 9/9。

## 6. 未验证/边界

- HarmonyOS 缺 sysroot；Android 仅编译未上机；Apple 目标仅代码；真实桌面 AT-SPI 客户端（orca/accerciser）与可见页面/真实字体渲染仍需用户实机验收。
- GPU 仅 Linux EGL 与 Windows WGL；无 Vulkan/Metal/D3D 原生后端；CSS `animation-*` 采样需应用驱动，伪元素不自动插入节点；f_font 不覆盖阿拉伯/印度连写与 GPOS mark 定位。
