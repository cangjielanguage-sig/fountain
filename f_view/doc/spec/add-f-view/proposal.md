# Proposal: 新增平台层 `f_view`（原生七端）与 `f_view_wasm`（wasm 宿主）

## Why

`f_view_core` 已确定平台驱动切口（`PlatformDriver`）、事件归一化与会话帧循环，但还没有任何真实平台驱动：无法打开窗口、接收键鼠事件、呈现位图或注入字体字节，`UiApp` 只能在 `FakePlatformDriver` 下 headless 运行。阶段 3 需要按平台顺序补齐：Linux（X11）→ Windows（Win32）→ Android（NDK/JNI）→ HarmonyOS（XComponent/NAPI）→ macOS（AppKit）→ iOS（UIKit）→ watchOS（WatchKit/SwiftUI）→ wasm（`f_view_wasm`，cjcj + JS 胶水）。

按用户要求：**Linux 在 WSL Ubuntu-24.04、Windows 在本机 Windows 完成功能开发与实机测试**；**Android、HarmonyOS、wasm 在 WSL Ubuntu-24.04 用 cjcj 0.0.9 完成功能开发、测试用例开发与编译**（不要求在 WSL 运行设备/浏览器）；macOS、iOS、watchOS 仅完成功能代码与测试用例（由用户在对应 Apple 机器上编译测试）。工具链按发布页安装：<https://github.com/cjcj-dev/cjcj/releases/tag/v0.0.9>：WSL 安装 `linux-x64-android`、`linux-x64-ohos`、`linux-x64-wasm` 与 `stdx-0.0.9-wasm`；Windows 安装 `cjcj-0.0.9-windows-x64.zip` 与 `cjcj-stdx-0.0.9-windows-x64.zip`。原生七端组织在一个模块 `f_view` 内：因实测 cjpm 多平台 source-sets 在带 `organization` 的模块上存在上游缺陷（公共源集 cjo 路径错误，最小复现见 `D:\docs\work\cangjie\study\cjpm-source-set-org-repro`），改为普通单包 + 条件编译 `@When[...]`（保留 `organization = "fountain"` 与包名 `fountain::f_view`），wasm 为独立模块 `f_view_wasm`。

## What Changes

- 新增模块 `f_view`（`cjc-version = "1.3.0"`、`version = "1.3.2036"`、`output-type = "dynamic"`、`organization = "fountain"`，普通单包 `fountain::f_view`，不使用 cjpm 实验性 source-sets），依赖 `f_view_core`（及其传递的 `f_ui`/`f_font`/`f_gfx`）；平台薄层直接用 `foreign func` / `@C struct` 直连系统 C 符号，仅在无法直连处保留极薄垫片（macOS/iOS/watchOS 的 ObjC/Swift 宿主、Android JNI 导出、HarmonyOS NAPI 注册）。
- **工具链准备**：在 WSL Ubuntu-24.04 从 cjcj `v0.0.9` 发布页安装 Android / OHOS / wasm 三个 Linux 宿主工具链与 `stdx-0.0.9-wasm`；在 Windows 安装 `cjcj-0.0.9-windows-x64.zip` 与 `cjcj-stdx-0.0.9-windows-x64.zip`，并记录版本/路径到 README 与交付说明。
- **模块组织（`f-view/build`）**：普通单包 `fountain::f_view`（`src/`），平台文件 `src/Platform<平台>.cj` 用条件编译 `@When[...]` 选择：Linux `os == "Linux" && env == "gnu"`、Windows `os == "Windows"`、Android `os == "Linux" && env == "android"`、HarmonyOS `os == "Linux" && env == "ohos"`、macOS `os == "macOS"`、iOS `os == "iOS" && fview_watchos == "0"`、watchOS `fview_watchos == "1"`；共享声明（`NativeOptions`/`EmbeddedFont`/`FontFile`/`createPlatformDriver`）在 `src/PlatformOptions.cj`，各平台提供 `createNativePlatformDriver` 与 `NativePlatformDriver`；可复用逻辑继续留在 `f_view_core`。`src/cfg.toml` 提供 `fview_watchos = "0"` 默认条件，watchOS 构建追加 `--cfg "fview_watchos = 1"`。`cjpm.toml` 平台目标链接选项：Linux `-lX11`（X11 库）、Windows `-luser32 -lgdi32`、其余平台链接各自框架/库；macOS/iOS/watchOS 的薄垫片源码随平台 FFI 配置挂接。
- **Linux X11（`f-view/linux`）**：`NativePlatformDriver`（Xlib FFI）：`XOpenDisplay`/`XCreateSimpleWindow`/`XStoreName`/`WM_DELETE_WINDOW`、`XSelectInput` 监听指针/按键/尺寸/曝光/焦点、`XPutImage` 呈现（无 XShm 开发头时使用核心 XPutImage，保留 XShm 后续优化）、`XPending`+`select`（pipe 唤醒）+ 超时轮询、X11 keysym→`f_view_core` 键名映射、`ConfigureNotify` 尺寸与基础 dpr（Xft/XRandR 可后续）、`prepareText` 从配置字体路径读字节并注册（平台侧允许 `std.fs`）、`dispose` 清理窗口/display/pipe；纯映射函数可单测，真实窗口冒烟在 WSL `:0` 下执行（无 `DISPLAY` 时跳过并报告）。
- **Windows Win32（`f-view/windows`）**：`NativePlatformDriver`（`kernel32`/`user32`/`gdi32` FFI）：`RegisterClassExW`/`CreateWindowExW`/`ShowWindow`/`UpdateWindow`、`@C func WndProc` 回调经静态表路由到驱动、`PeekMessageW`/`TranslateMessage`/`DispatchMessageW` 与超时等待、`PostMessageW(WM_APP)` 唤醒、`StretchDIBits`（32bpp 自顶向下 DIB）呈现、`GetClientRect` + `GetDpiForWindow` 度量、`WM_SIZE`/`WM_PAINT`/`WM_MOUSEMOVE`/`WM_LBUTTONDOWN`/`WM_LBUTTONUP`/`WM_MOUSEWHEEL`/`WM_KEYDOWN`/`WM_KEYUP`/`WM_CHAR`/`WM_SETFOCUS`/`WM_KILLFOCUS`/`WM_CLOSE` 映射、VK→键名映射、`prepareText` 读字体并注册、`dispose` 销毁窗口/注销类；纯映射函数单测 + 真实窗口冒烟（Windows 侧 `cjpm test`）。
- **Android（`f-view/mobile`）**：`NativePlatformDriver` 通过 `ANativeWindow_fromSurface`/`ANativeWindow_lock`/`ANativeWindow_unlockAndPost` 呈现 RGBA_8888、JNI 导出入口与 handler id 表接收 Java 侧触摸/按键/尺寸/焦点事件、输入法/安全区占位（`supportsIme` 能力位由宿主注入）、`prepareText` 通过宿主提供的字体字节回调；**在 WSL Ubuntu-24.04 用 cjcj `linux-x64-android` 完成功能开发、测试用例开发与编译**（产物/编译输出存档，设备运行测试由用户后续执行）。
- **HarmonyOS（`f-view/mobile`）**：NAPI 模块注册导出、`OHNativeWindow` 提交 buffer、`XComponent` 表面生命周期与触摸/鼠标/焦点/按键/hover 事件经 handler 表入队、ArkTS 宿主壳协作约定；**在 WSL Ubuntu-24.04 用 cjcj `linux-x64-ohos` 完成功能开发、测试用例开发与编译**（设备运行测试由用户后续执行）。
- **Apple 三端（`f-view/mobile`，仅代码与测试用例，不在本机编译/运行）**：macOS（AppKit `.m` 薄垫片：NSApplication/NSWindow/NSView `drawRect:` 呈现位图，NSEvent→`PlatformEvent`，窗口尺寸/DPI）；iOS（UIKit 薄垫片：UIWindow/UIView + CGImage 上屏，UITouch/UIKey 事件，安全区与字体缩放，软键盘 inset 占位）；watchOS（条件编译分支 `fview_watchos == "1"` + WatchKit/SwiftUI 宿主薄桥：`WKInterfaceImage`/SwiftUI `Image` 呈现 RGBA 位图、手势/Digital Crown 事件、受限能力位降级；独立 WatchOS SDK 目标，不假设本机工具链可用）；三端均提供功能代码与测试用例，待用户在对应机器验证。
- **wasm（`f-view/wasm`）**：独立模块 `f_view_wasm`（普通 cjpm 包；用 cjcj `linux-x64-wasm`（`wasm32-js` 目标 + `stdx-0.0.9-wasm`）**在 WSL Ubuntu-24.04 完成功能开发、测试用例开发与编译**），依赖 `f_view_core`；`WasmPlatformDriver`（handler id 表 + 导出入口）：JS 胶水负责 DOM pointer/keyboard/resize/focus 事件→`PlatformEvent`（按 rAF 合并高频移动/滚动/尺寸）、注册字体字节经 `prepareText` 注入、`present` 位图经 `putImageData` 上屏、`wakeup` 触发下一 rAF；附 `js/` 手写胶水模板与 README；浏览器运行验收由用户后续在浏览器执行。
- **性能与验收（`f-view/performance`）**：Linux（WSL）/Windows（本机）实机路径的驱动层预算（400×300 位图 `present` 额外开销中位数 ≤ 3 ms；无事件 `pollEvents(0)` ≤ 1 ms；点击→归一化→`ViewSession` 呈现端到端 ≤ 16 ms）；Android/HarmonyOS 以 WSL cjcj 编译成功 + 测试用例齐全为门禁，wasm 以 WSL cjcj 编译成功 + 原生宿主测试通过为门禁，Apple 三端以代码/测试用例齐全为门禁（不设本机运行预算）；Linux/Windows 全量测试与 `f_view_core`/`f_ui`/`f_gfx`/`f_font` 回归通过。
- **文档与配套**：`f_view/README.md` 与 `README_en.md`（模块组织、平台顺序、cjcj 0.0.9 安装与本机/交叉编译命令、Linux/Windows 实测、Android/HarmonyOS/wasm 在 WSL 的 cjcj 编译步骤、Apple 测试指引与已知限制）、`f_view_wasm/README.md` 与 `README_en.md`、根 README 中英登记、`.modules` 追加 `f_view` 与 `f_view_wasm`、`f_view/doc/spec/add-f-view/` 副本；技能 `designing-and-building-gui` 升至 1.5.0（平台薄层接入、构建/测试矩阵与真机验收口径）。

**本期不做**：X11 Wayland、XShm 优化（待 dev 头可用或后续变更）；Win32 Direct2D/GPU；系统剪贴板/文件对话框等 `f_view.sys` 能力（仅 `PlatformInfo` 能力位与扩展点）；文本编辑/IME 组合事件（阶段 4）；多窗口/托盘/拖放（阶段 5）；真实 GPU 呈现；watchOS 工具链实测。

## Capabilities

### New Capabilities

- `f-view/build`: `f_view` 模块的单包条件编译组织、条件映射与 watchOS 自定义条件、共享 API 与 `PlatformDriver` 工厂、平台链接与垫片挂接、工具链与验证矩阵
- `f-view/linux`: X11 平台驱动（窗口、呈现、事件映射、度量/通知、唤醒与超时、字体注入、测试）
- `f-view/windows`: Win32 平台驱动（窗口类/WndProc、DIB 呈现、消息映射、DPI/尺寸、唤醒、字体注入、测试）
- `f-view/mobile`: Android、HarmonyOS、macOS、iOS、watchOS 五个平台驱动与薄垫片/事件桥（功能代码 + 测试用例）
- `f-view/wasm`: 独立 `f_view_wasm` 模块（cjcj 构建、JS 胶水契约、DOM 事件归一化与 rAF 合并、`putImageData` 呈现、字体内嵌、handler id 表、测试）
- `f-view/performance`: 平台驱动呈现/轮询/端到端预算、基准口径与回归门禁

### Modified Capabilities

（无：不修改 `f_view_core`/`f_ui` 既有规格；`f_view` 与 `f_view_wasm` 实现 `PlatformDriver`。）

## Impact

- 新增目录 `f_view/`（`src/` 含 `PlatformOptions.cj`、`cfg.toml`、各平台 `Platform<平台>.cj` 与测试；`shim/` 含 `.m`/`.swift` 薄垫片；`doc/spec/add-f-view/`、`doc/toolchain-0.0.9.md`、中英 README）与 `f_view_wasm/`（`src/`、`js/`、README）；不修改 `f_view_core` / `f_ui` / `f_gfx` / `f_font` 公开 API。
- `.modules` 追加 `f_view`、`f_view_wasm`；根 `README.md` / `README_en.md` 登记；根 `cjpm.toml` 聚合依赖不动。
- 平台构建需要对应目标工具链（Linux：libX11/头文件与 X 显示；Windows：cjcj 0.0.9 Windows 工具链提供 `libgdi32.a` 并链接 user32/gdi32；Android/OHOS/Apple 交叉 SDK；wasm：cjcj）；Linux 本机 WSL `:0` 可实跑冒烟，Windows 本机用 cjcj 0.0.9 的 `cjpm test` 可实跑冒烟。
- 上游缺陷记录：cjcj 0.0.9 Windows `cjpm.exe` 缺带 `clock_gettime64` 的 `libwinpthread-1.dll`（已用 MSYS2 UCRT 版本补齐，见 `f_view/doc/toolchain-0.0.9.md`）；cjpm 多平台 source-sets 带 `organization` 的最小复现见 `D:\docs\work\cangjie\study\cjpm-source-set-org-repro\README.md`。
