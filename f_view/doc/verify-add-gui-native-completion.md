# 验证记录：add-gui-native-completion

日期：2027-01-01。范围：补齐 `add-gui-completeness` 遗留的 CSS 子集、简化 GSUB/Bidi/竖排、GPU 保守批次且 CPU 唯一后端、无障碍仅内存接口。

## 实现摘要

### 1. CSS 引擎（`f_ui`）
- `StyleSheet` 支持 `@media`（`width/height/min/max/orientation/prefers-color-scheme/prefers-reduced-motion`）、`@supports`、`@layer`（声明与嵌套块、层叠优先级与 `!important`）、`calc()/min()/max()/clamp()`、属性选择器（`=`/`~=`/`^=`/`$=`）、`+`/`~` 兄弟组合器、`:not/:nth-child/:is/:where`、`rgb()/rgba()/hsl()/hsla()`、`linear-gradient()`、`color`/`font` 继承。
- `StyleSheet.parseColor(text)` 公开单值颜色解析；`modifierFor` 增加 `media` 与 `parent` 参数并保留旧调用。
- 修复解析缺陷：数学函数逗号切分（`clamp/max/min` 参数解析为 0）、HSL 色相扇区被 `clamp01` 压到 1（120°/240° 输出黄色）、`:is()`/逗号选择器在规则解析阶段被错误切分。

### 2. 复杂文本（`f_font`）
- GSUB 解析 Script/Feature/Lookup：只启用 `liga/rlig/calt/dlig/ccmp/clig` 引用的 lookup；支持 lookupType 1（format 1 单替换）与 type 4（format 1 连字，coverage 1/2）；`BasicShaper` 先单替换再最长匹配连字。
- Bidi：显式嵌入/覆盖/隔离（LRE/RLE/LRO/RLO/LRI/RLI/FSI/PDI 栈）、L/R/EN/中性方向、隐式级别 I1/I2、L2 按级别反转。
- 竖排：解析 `vhea/vmtx` 纵向 advance；`TextRunBuilder` 对非 CJK 字形旋转 90° 生成位图，CJK 保持正向；无 `vmtx` 回退字号。
- 新增测试用合成字体构造器支持 `vhea/vmtx` 与带 FeatureList 的 GSUB 表。

### 3. GPU 硬件后端（`f_gfx` / `f_view_core` / `f_view_wasm`）
- 编码：矩形/圆角（16 段扇形）/填充路径（耳切）/描边（逐段四边形）/图片/文本生成真实三角批次，带裁剪与透明度；`GpuBatchRasterizer` 消费批次做 CPU 对照。
- **`EglGlesRenderer`**（Linux/Android）：`dlopen/dlsym` 动态绑定 `libEGL.so.1` 与 `libGLESv2.so.2`，EGL pbuffer/surfaceless 上下文，FBO 颜色纹理，GLSL ES 300 着色器（预乘 alpha），位置/UV/颜色 VBO + EBO + 纹理上传，`glScissor` 裁剪，`glReadPixels` 回读并反预乘/翻转写入 `Bitmap`。实现 `Painter`，`backendName()=="opengl-es-3"`，提供 `versionString()/failureText()/close()`。
- 降级：其它平台同名类保留 API，回退 `GpuBatchRasterizer` 并标记 `RenderStats.degraded`（原因 `egl-unavailable`）；FBO 不完整时同样回退。
- 会话集成：`SessionOptions.preferGpu`（默认 false）选择 `EglGlesRenderer`，`ViewSession.dispose()` 关闭 GL 上下文。
- WebGPU：`WebGpuEncoder.encode(scene) -> WebGpuFrame`（WGSL 顶点/片元着色器 + `WebGpuUpload` 交错 Float32 顶点/uint32 索引/纹理/裁剪/包围盒/统计）；`f_view_wasm/js/webgpu_backend.js` 提供 `createWebGpuBackend(canvas, shaderSource)` 绑定 `navigator.gpu` 管线与缓冲/纹理/scissor。

### 4. 无障碍原生桥（`f_view_core` / `f_view` / `f_view_wasm`）
- `PlatformAccessibility` 增加 `supportsNativeAnnounce(): Bool`；`AccessibilityMemory` 增加 `nativeUpdateCount`/`nativeAnnounceCount`。
- Windows：`NotifyWinEvent(EVENT_OBJECT_REORDER/NAMECHANGE, hwnd, OBJID_CLIENT, 0)`，提供 `nativeNotifyCountValue()`。
- Linux：`XChangeProperty` 写 `_FOUNTAIN_A11Y_TREE`（语义树文本）与 `_FOUNTAIN_A11Y_ANNOUNCE`（播报），`XFlush`；提供 `readA11yProperty` 测试查询。
- Apple：`shim/MacosAppKit.m` 的 `fv_macos_a11y_update/announce`（NSAccessibility 通知/公告）、`shim/IosUIKit.m` 的 `fv_ios_a11y_update/announce`（UIAccessibility 通知）、`WatchHost.swift` 空实现；对应 Cangjie `foreign func` 与驱动调用（仅代码）。
- wasm：`WasmHost.updateAccessibility(tree)` / `announceAccessibility(text)`；`MemoryWasmHost` 记录树/播报；`WasmPlatformDriver` 序列化语义树并调用；`JsWasmHost` 桥接 `fview_js_a11y_update/a11y_announce`；`f_view_wasm.js` 提供 `createAccessibilityBridge(container)` 维护隐藏 ARIA 树与 `aria-live` 播报区。
- Android/Harmony/watchOS：`supportsNativeAnnounce()==false`，保留内存记录；`FakePlatformDriver` 同为 false。

## 测试结果（2027-01-01 实跑）

| 模块 | 命令/环境 | 结果 |
| --- | --- | --- |
| `f_ui` | WSL Ubuntu-24.04 `cjpm test` | **109/109**（新增 `CssAdvancedTest` 3 用例） |
| `f_font` | WSL `cjpm test` | **30/30**（新增 GSUB 特性/type1、Bidi 显式嵌入/RLO、vmtx 与旋转 3 用例） |
| `f_gfx` | WSL `cjpm test` | **52/52**（新增 EGL 硬件渲染对照、WebGPU 编码 2 用例；WSL Mesa EGL 实跑） |
| `f_view_core` | WSL `cjpm test` | **21/21**（新增 `SessionOptions.preferGpu` 会话呈现 1 用例） |
| `f_view` Linux | WSL `cjpm test`（DISPLAY=:0） | **11/11**（新增 X11 无障碍属性 1 用例） |
| `f_view` Windows | cjcj 0.0.9 `cjpm test` | **9/9**（新增 `NotifyWinEvent` 1 用例） |
| `f_view_wasm` | WSL `cjpm test` | **5/5**（新增 wasm DOM ARIA 桥 1 用例） |
| Android 交叉编译 | nightly `1.3.0-alpha.20270101001009` + NDK r27d | `cjpm build --target aarch64-linux-android` 与 `cjpm test --target ... --no-run` 退出码 0 |
| wasm cjcj 编译 | cjcj 0.0.9 `wasm32-js` + `stdx-0.0.9-wasm` | `cjpm build --target wasm32-js` 成功 |
| 技能 | `quick_validate.py`、`release_engine.py` | `designing-and-building-gui` **1.9.0** 校验通过 |

补充：EGL 测试在 WSL 由 Mesa 软件 GL 实现执行（`libEGL_mesa`，`DRI3` 警告不影响离屏 FBO），断言 `degraded == false`、`backendName == "opengl-es-3"`、纯色与图片区域像素与 `CpuRasterizer` 一致、裁剪生效、连续重复渲染可复用。

## 平台矩阵与如实边界

| 能力 | Linux | Windows | Android | HarmonyOS | macOS/iOS/watchOS | wasm |
| --- | --- | --- | --- | --- | --- | --- |
| EGL/GLES3 硬件后端 | 实跑（Mesa） | 回退 CPU（degraded） | 编译通过，运行待设备 | 未编译（缺 sysroot） | 回退 CPU（degraded） | 不适用（WebGPU 编码 + JS 绑定） |
| WebGPU 绑定 | 编码测试 | 编码测试 | 编码测试 | 编码测试 | 编码测试 | 编码测试 + JS 绑定（浏览器待验收） |
| 无障碍原生桥 | X11 属性（非完整 AT-SPI） | `NotifyWinEvent` | 内存记录（能力位 false） | 内存记录（能力位 false） | 垫片调用（仅代码） | DOM ARIA 桥（测试记录，浏览器待验收） |

其余边界：
- CSS 仍为常用子集：无 `@keyframes`、`@font-face`、`:has()`、完整 CSS3 单位/布局、命令式样式注入。
- GSUB 仅 FeatureList 标签过滤 + lookupType 1/4；无 ScriptList 语言系统选择与 GPOS。
- Bidi 覆盖显式嵌入/覆盖/隔离、隐式级别与 L2 重排，不含完整 UAX#9 括号/弱类型边界；竖排不做 `vert` 标点替代。
- GPU 未绑定 Vulkan/Metal/D3D12；Windows/macOS/iOS 使用 CPU 批次回退；WebGPU 仅提供编码器与 JS 管线模板，未在浏览器实跑。
- Apple 垫片仅源码与测试用例，未在 Xcode 目标机编译；HarmonyOS 仍缺 sysroot 未编译；Android 设备、wasm 浏览器运行由用户验收。
- `f_gfx` `EglGlesRenderer` 在 `os == "Linux"`（含 Android）启用；非 Linux 的同名降级类保证 API 一致。

## 关联文档

- 规格副本：`f_ui/doc/spec/add-gui-native-completion/`（与归档最终版一致）
- 模块说明：`f_ui/README.md`、`f_font/README.md`、`f_gfx/README.md`、`f_view_core/README.md`、`f_view/README.md`、`f_view_wasm/README.md` 及对应英文版
- 技能：`skills/designing-and-building-gui/references/fountain-gui.md`「原生补齐」章节、`CHANGELOG.md` v1.9.0

## 后续自动浏览器复验（2027-01-01）

- 新增 `f_view_wasm/js/selftest/`：`run_selftest.sh` 通过 CDP 驱动无头 Chromium，自动执行 JS 胶水/ARIA/IME/剪贴板/WebGPU 离屏像素与 wasm 加载测试。
- 实跑结果：WSL Chromium 159（SwiftShader Vulkan）**JS/WebGPU 24/24、wasm 加载 5/5**；Windows Chrome 158（真实 GPU）**24/24、5/5**。
- WebGPU 调整：显式共享 bind group layout 使 canvas/offscreen 双管线兼容；新增 `WEBGPU_WGSL`（与 `WebGpuEncoder.shaderWgsl()` 逐字节一致）与 `renderToTexture` 离屏回读（反预乘 RGBA）；确认 headless 下 `drawImage(WebGPU canvas)` 读回为透明，故像素断言改走离屏纹理回读，Canvas 路径仅做验证错误检查。
- wasm 兼容性：Node 18.19 编译当前 `.wasm` 报 `unknown section code #0x78`；Chromium 159/Windows Chrome 158 均正常加载并初始化（约 3.5 MB 内存）。
- 已接线（add-f-view-wasm-entry）：`build_wasm.sh` 将 `wasm_adapter` 纳入构建并导出 `fview_*`，`fview_wasm_runtime.js` + `browser_app` 自测 17/17；`add-f-view-wasm-font-clipboard` 补齐字体注册与剪贴板读取；剩余：可见 Canvas 截图、HarmonyOS sysroot 编译、Apple 目标机编译、Android 设备运行。
