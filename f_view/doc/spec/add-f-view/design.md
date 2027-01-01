# Design: 新增平台层 `f_view` 与 `f_view_wasm`

## Context

- 总纲：`docs/图形界面库设计.md` §3、§8（八端、§8.1.1 模块组织、§8.2 直连 FFI 优先、§8.3 事件闭环、§8.4 线程模型、§8.6 承载/能力 seam）、§11 阶段 3。
- 上游已就绪：`f_view_core`（`PlatformDriver`、`PlatformEvent`、`InputQueue`、`ViewSession`、`FakePlatformDriver`）、`f_ui`（`UiApp`、`UiEnv`/`setEnvironment`）、`f_font`（`TextEngine`）、`f_gfx`（`Bitmap`）。
- 本机环境实测：WSL Ubuntu-24.04 有 `X11/Xlib.h`、`libX11.so` 与可用的 X 显示 `:0`（`xdpyinfo` 可用），但无 `X11/extensions/XShm.h`、`libXext.so` 开发符号链接与 `Xvfb`；Linux 首版用 Xlib 核心 `XPutImage` 呈现（XShm 留作后续优化）。Windows 侧有 `cjc 1.3.0-alpha.20261112001016` 与 `cjpm.exe`。
- **cjcj 工具链（用户要求，发布页 <https://github.com/cjcj-dev/cjcj/releases/tag/v0.0.9>）**：
  - WSL Ubuntu-24.04 安装 `linux-x64-android`、`linux-x64-ohos`、`linux-x64-wasm` 与 `stdx-0.0.9-wasm`，用于 Android / OHOS / wasm 的功能开发、测试用例开发与编译。
  - Windows 安装 `cjcj-0.0.9-windows-x64.zip` 与 `cjcj-stdx-0.0.9-windows-x64.zip`（独立目录，不覆盖既有原生 cjc/cjpm），记录版本与路径。Windows 版 `f_view` 使用 cjcj 0.0.9 工具链构建/测试（既有 `cangjie-win-bin` SDK 缺 `libgdi32.a`，cjcj 包带完整 mingw 库）；发布包缺带 `clock_gettime64` 的 `libwinpthread-1.dll`，用 MSYS2 UCRT 版本补齐（详见 `f_view/doc/toolchain-0.0.9.md`）。
- **平台区分机制调整（用户确认）**：原设计使用 cjpm 实验性 `[[source-set]]` + `common`/`specific`。实测当前 cjpm（原生 1.3.0-alpha.17 与 cjcj 0.0.9 的 1.3.0-alpha.08）在 `organization = "fountain"` 时：① `[[feature]]` 自定义 feature 被要求以 `user.fountain::f_view.` 开头而 qname 语法不允许 `::`；② common 源集生成 `f_view@fountain.cjo`，但产品源集的 `--common-part-cjo` 传 `fountain::f_view.cjo`（`build_parallel.cj` 未对 cjo 用 `swapOrgName`），无法同时保留 `fountain::f_view` 与 common 源集。最小复现保存在 `D:\docs\work\cangjie\study\cjpm-source-set-org-repro\README.md`。决策：保留 `organization = "fountain"` 与包名 `fountain::f_view`，改为普通单包 + 条件编译 `@When[...]`。
- **交付与验证矩阵**：

| 平台 | WSL Ubuntu-24.04 | 本机 Windows | 目标机/浏览器（用户后续） |
| --- | --- | --- | --- |
| Linux X11 | 开发 + `cjpm test`（真实窗口）+ 性能基准 | — | — |
| Windows Win32 | — | 开发 + `cjpm test`（真实窗口）+ 性能基准 | — |
| Android | 开发 + 测试用例 + cjcj `linux-x64-android` 编译 | — | 设备/模拟器运行测试 |
| HarmonyOS | 开发 + 测试用例 + cjcj `linux-x64-ohos` 编译 | — | 设备运行测试 |
| wasm（`f_view_wasm`） | 开发 + 内存宿主 `cjpm test` + cjcj `linux-x64-wasm`（`wasm32-js`、`stdx-0.0.9-wasm`）编译 | — | 浏览器运行验收 |
| macOS / iOS / watchOS | — | — | 仅交付功能代码与测试用例，目标机编译与运行 |

开发顺序（用户指定）：Linux → Windows → Android → HarmonyOS → macOS → iOS → watchOS → wasm。

## Goals / Non-Goals

**Goals**

1. `f_view` 平台组织：普通单包 `fountain::f_view` + 条件编译 `@When[...]`（按 os/env 选择平台文件，watchOS 用自定义条件 `fview_watchos`）、共享 `platform` 选项与工厂、按目标链接选项。
2. Linux X11：窗口、事件、映射、`XPutImage` 呈现、pipe+`select` 有界轮询与唤醒、字体注入、尺寸/度量、dispose；纯映射单测 + 真实窗口冒烟 + 基准（WSL 实测）。
3. Windows Win32：窗口类/`@C func` 窗口过程路由、`StretchDIBits` 呈现、消息映射、客户区/DPI、`PeekMessageW`+`MsgWait`/`PostMessageW(WM_APP)` 唤醒、字体注入、dispose；单测 + 真实窗口冒烟 + 基准（Windows 实测）。
4. Android（ANativeWindow + JNI handler 表）与 HarmonyOS（OHNativeWindow + NAPI handler 表）：功能代码、测试用例，并在 WSL 用 cjcj 编译通过；Apple 三端（macOS AppKit、iOS UIKit、watchOS WatchKit/SwiftUI）交付功能代码、薄垫片与测试用例（不本机编译）。
5. `f_view_wasm` 独立模块：`WasmPlatformDriver` + `WasmHost` 接口 + JS 胶水契约 + 内存宿主测试；在 WSL 用 cjcj 编译 `wasm32-js` 产物。
6. 文档（模块/根 README 中英、工具链安装与构建矩阵）、`.modules`、技能 1.5.0、OpenSpec 归档；性能预算与回归门禁。

**Non-Goals**

- `f_view.sys` 系统能力（剪贴板/文件对话框/显示器/通知/拖放/多窗口）与 IME/文本编辑（阶段 4/5，仅保留 `PlatformInfo` 能力位与扩展点）。
- Wayland、XShm 优化、Win32 Direct2D/GPU、GPU 呈现、多窗口/托盘。
- Apple 三端本机编译/运行与 watchOS 工具链实测；Android/OHOS 设备运行测试与 wasm 浏览器运行验收（由用户目标机执行）。

## 模块结构

```text
f_view/
  cjpm.toml                # 普通单包（organization = fountain，无 source-sets/experimental）；依赖 f_view_core/f_ui/f_font/f_gfx；目标链接选项
  README.md / README_en.md
  doc/spec/add-f-view/     # OpenSpec 规格副本
  doc/toolchain-0.0.9.md   # 工具链安装/校验/版本记录
  src/
    cfg.toml               # 自定义条件默认值：fview_watchos = "0"
    PlatformOptions.cj     # EmbeddedFont / FontFile / NativeOptions / createPlatformDriver 门面
    PlatformLinux.cj       # @When[os == "Linux" && env == "gnu"]：X11 驱动、映射、FFI、测试、基准
    PlatformWindows.cj     # @When[os == "Windows"]：Win32 驱动、映射、FFI、测试、基准
    PlatformAndroid.cj     # @When[os == "Linux" && env == "android"]：ANativeWindow + JNI 桥与测试
    PlatformHarmony.cj     # @When[os == "Linux" && env == "ohos"]：OHNativeWindow + NAPI 桥与测试
    PlatformMacOS.cj       # @When[os == "macOS"]：AppKit 驱动与测试
    PlatformIOS.cj         # @When[os == "iOS" && fview_watchos == "0"]：UIKit 驱动与测试
    PlatformWatchOS.cj     # @When[fview_watchos == "1"]：WatchKit/SwiftUI 驱动与测试
  shim/                    # Apple 薄垫片（MacosAppKit.m / IosUIKit.m / WatchHost.swift）
f_view_wasm/               # 独立普通包
  cjpm.toml / README.md / README_en.md
  js/f_view_wasm.js        # 手写 JS 胶水模板（DOM 事件、rAF 合并、putImageData、字体字节）
  wasm_adapter/            # WasmJsHost.cj（cjcj wasm32-js 适配，独立于常规 cjpm 扫描）
  src/                     # WasmPlatformDriver、WasmHost、MemoryWasmHost、桥编码/合并
```

- `f_view/cjpm.toml` 要点：普通 `[package]`（`name = "f_view"`、`organization = "fountain"`、`src-dir = ""`、`output-type = "dynamic"`）+ `[dependencies]` + `[target.*]` 链接选项（Linux `-lX11`、Windows `-luser32 -lgdi32`）；不设置 `[profile] experimental`、`[[feature]]`、`[[source-set]]`。
- 条件编译约定（`@When` 不允许嵌套，只标注 import 与声明，不标注 `package`）：
  - Linux：`os == "Linux" && env == "gnu"`
  - Windows：`os == "Windows"`
  - Android：`os == "Linux" && env == "android"`
  - HarmonyOS：`os == "Linux" && env == "ohos"`
  - macOS：`os == "macOS"`
  - iOS：`os == "iOS" && fview_watchos == "0"`
  - watchOS：`fview_watchos == "1"`；`src/cfg.toml` 默认 `fview_watchos = "0"`，watchOS 目标通过编译选项 `--cfg "fview_watchos = 1"` 覆盖（cjc 检测到 `--cfg key=value` 时忽略 cfg.toml，watchOS 构建只依赖该变量）。
- `src/PlatformOptions.cj` 定义 `EmbeddedFont`/`FontFile`/`NativeOptions` 与 `public func createPlatformDriver(options!: NativeOptions = NativeOptions()): PlatformDriver`（调用 `createNativePlatformDriver(options)`）；每个平台文件以条件编译定义 `createNativePlatformDriver` 与 `NativePlatformDriver`；会话/事件/队列逻辑全部留在 `f_view_core`。
- 上游缺陷最小复现：`D:\docs\work\cangjie\study\cjpm-source-set-org-repro\`（含 `README.md`、`cjpm.toml`、`common/`、`linux/`）。

## Decisions

### D0. 工具链安装、验证矩阵与构建命令记录（含 cjpm 缺陷与条件编译决策）
- WSL 安装 cjcj `linux-x64-android`、`linux-x64-ohos`、`linux-x64-wasm` 与 `stdx-0.0.9-wasm`（独立目录，不覆盖既有 `/mnt/d/docs/work/cangjie` 原生 cjc/cjpm；按发布包说明配置 PATH/环境变量与 stdx 路径）。执行前记录 `cjcj` 版本/帮助与支持目标。
- Windows 解压 `cjcj-0.0.9-windows-x64.zip` 与 `cjcj-stdx-0.0.9-windows-x64.zip` 到独立目录并记录路径/版本；Windows 原生 `f_view` 仍用既有 `cjpm` + Windows cjc 构建测试。
- 验证矩阵如上表：Linux/Windows 运行测试+基准；Android/OHOS 在 WSL 用 cjcj 编译（驱动与测试文件通过编译；测试运行由用户在目标机执行）；wasm 在 WSL 用 cjcj 编译 `wasm32-js` 产物并运行原生内存宿主逻辑测试；macOS/iOS/watchOS 只交付功能代码与测试用例。Windows 原生 `cjpm test` 使用 cjcj 0.0.9 工具链（其 mingw 库含 `libgdi32.a`；`cjpm.exe` 需补齐 UCRT `libwinpthread-1.dll`，已记录）。
- 每条 cjcj/cjpm 构建命令、退出码、产物路径与警告写入交付说明；若目标因工具链/SDK 限制无法通过编译，先按发布说明与日志定位、在允许范围内调整平台代码/构建参数；仍阻塞则按工作流停下向用户报告证据，不伪造通过。

### D1. 平台驱动公共形态
- 每个平台文件在对应 `@When` 条件下提供 `NativePlatformDriver` 实现 `PlatformDriver` 与 `createNativePlatformDriver(options)`；事件队列用 `Mutex` 保护的 `ArrayList<PlatformEvent>` + `wakeup` 标志（跨线程回调如 Android Java UI 线程、Harmony ArkTS、wasm JS 事件；单线程 WndProc/X11 同线程也可复用该队列）。
- 键/坐标映射为平台文件内公开纯函数（如 `linuxKeyName`/`windowsVirtualKeyName`/`androidMapPointerAction` 等），供测试直接断言。
- 字体注入：`prepareText(engine)` 按 `NativeOptions`：桌面（Linux/Windows/macOS）用 `std.fs.File.readFrom(Path(...))` 读取并 `engine.register(bytes, family)`；Android/HarmonyOS/wasm 使用宿主提供字节（`embeddedFonts` 或宿主回调）；读取失败记录错误并继续（不崩溃），README 说明。
- 错误与可用性：构造失败抛 `UiException(InvalidArgument, ...)`；提供 `public static func isAvailable(): Bool` 供显示/桌面相关测试跳过（Linux 探测 `XOpenDisplay` 后立即关闭；Windows 检查桌面/窗口创建可行性）。

### D2. Linux X11（首版 `XPutImage`）
- FFI 声明集中在 `linux/X11Ffi.cj`（`foreign func`，`unsafe` 调用）：`XOpenDisplay`、`XCloseDisplay`、`XDefaultScreen`、`XRootWindow`、`XCreateSimpleWindow`、`XDestroyWindow`、`XSelectInput`、`XStoreName`、`XInternAtom`、`XSetWMProtocols`、`XMapWindow`、`XFlush`、`XPending`、`XNextEvent`、`XLookupKeysym`、`XCreateGC`、`XFreeGC`、`XPutImage`、`XCreateImage`、`XDestroyImage`、`XGetWindowAttributes`、`XConnectionNumber`、`XSendEvent`（如需注入）、`pipe`/`read`/`write`/`close`/`poll`（可复用 f_tui POSIX FFI 的声明方式）。
- ABI 布局：在 `linux/X11Abi.cj` 用 `@C struct` 定义 `XEvent` 原始缓冲（固定若干 `Int64` 字段，足够容纳 192 字节）与所需字段偏移常量；`linux/X11Abi_test.cj` 锁定偏移/大小（期望值来自 WSL gcc `offsetof/sizeof` 生成并写入测试），`XNextEvent` 写入该缓冲后按偏移读取 `type`、`window`、`x/y`、`state`、`button`、`keycode`、`width/height` 等。`XCreateImage` 需要 visual：用 `XGetWindowAttributes` 读取 `visual`/`depth`（偏移经 gcc 校验）或使用 `XDefaultVisual` 不可调用（宏）；若实测 `XCreateImage(null visual)` 崩溃则改用 `XGetWindowAttributes.visual`。
- 呈现：`LibC.malloc` 持久像素缓冲（按窗口尺寸重建、`LibC.free` 释放），每帧将 `Bitmap.pixels` RGBA 转为 X11 32bpp 小端像素格式（B,G,R,X），`XCreateImage(display, visual, depth, ZPixmap=2, 0, bufferPtr, w, h, 32, stride)` + `XPutImage` + `XFlush`；`XDestroyImage` 释放图像及其 data（避免重复 free，策略在实现时确认）。`XCreateGC`/`XFreeGC` 于窗口生命周期内复用。
- 事件循环：`pollEvents(timeoutMs)` 先排空队列与 `XPending` + `XNextEvent` 解析为 `PlatformEvent`；若 `timeoutMs <= 0` 立即返回；否则对 `XConnectionNumber(dpy)` 与 wakeup pipe 读端 `poll` 等待 `timeoutMs`，醒来读事件并排空 pipe。`wakeup()` 向 pipe 写一字节。事件映射：MotionNotify→PointerMove、ButtonPress（4/5→Wheel，1/2/3→PointerDown）、ButtonRelease→PointerUp、LeaveNotify→PointerLeave、KeyPress/Release→KeyDown/Up（`XLookupKeysym` + keysym 表：0x20 Space、0xFF0D Enter、0xFF09 Tab、0xFF08 Backspace、0xFF1B Escape、0xFF51..0xFF56 Arrow*、ASCII 可打印字符）、ConfigureNotify→尺寸更新 + `MetricsChanged`、ClientMessage(WM_DELETE_WINDOW)→CloseRequested、Expose→RedrawRequested、FocusIn/Out→FocusChanged；修饰键由 state 位 ShiftMask 0x1/ControlMask 0x4/Mod1Mask 0x8 折算。
- 度量：客户区尺寸（ConfigureNotify/初始窗口尺寸）；dpr=1.0（可后续经 XRandR/Xft 注入）；fontScale=1.0、安全区 0、无障碍 false；`nowMs` 使用 `std.time.MonoTime`（平台模块允许）。`prepareText` 按 `fontFiles` 读取并注册。`dispose` 销毁窗口/GC/图像/缓冲/关闭 display/pipe，幂等。
- 测试：映射纯测试 + ABI 偏移测试 + 真实窗口冒烟（`isAvailable` 为假时跳过并输出说明）：创建驱动/会话首帧 Presented、尺寸/度量变化、内部平台事件注入触发按钮点击与呈现、关闭请求/释放、`present` 热路径基准、`pollEvents(0)` 批量基准、端到端点击基准。测试注入入口 `injectPlatformEvent(event)` 为平台测试内部方法（非公开稳定 API）。

### D3. Windows Win32
- FFI（`windows/Win32Ffi.cj`，链接 `user32`、`gdi32`、`kernel32` 默认）：`RegisterClassExW`、`UnregisterClassW`、`CreateWindowExW`、`ShowWindow`、`UpdateWindow`、`DestroyWindow`、`DefWindowProcW`、`PeekMessageW`、`TranslateMessage`、`DispatchMessageW`、`PostMessageW`、`MsgWaitForMultipleObjects`（或 `MsgWaitForMultipleObjectsEx`）、`GetClientRect`、`GetDpiForWindow`（不可用回退 `GetDpiForSystem`/96）、`GetDC`、`ReleaseDC`、`StretchDIBits`、`GetKeyState`、`GetTickCount64`、`GetModuleHandleW`。
- `@C struct`：`WNDCLASSEXW`（含 `lpfnWndProc: CPointer<Byte>`/`CFunc` 调用约定）、`MSG`、`RECT`、`POINT`、`BITMAPINFOHEADER`；布局用测试/编译验证。窗口过程 `@C func wndProc(hwnd, msg, wParam, lParam): IntNative` 通过静态 `Mutex` 保护的表（`HashMap<Int64, NativePlatformDriver>` 以窗口句柄为键）在 `WM_NCCREATE`/首个消息时绑定创建中的驱动（`static var creatingDriver: Option<NativePlatformDriver>`），调用驱动 `onMessage` 并返回处理结果，未处理交 `DefWindowProcW`。每实例窗口类名唯一（`FViewWnd_<id>`，实例计数用 `AtomicInt64`）。
- 窗口与消息：`CreateWindowExW(WS_OVERLAPPEDWINDOW=0x00CF0000, title, w,h)`，`ShowWindow(SW_SHOW=5)`，`UpdateWindow`；`WM_CLOSE`→CloseRequested；`WM_SIZE`→客户区尺寸更新 + `MetricsChanged`；`WM_MOUSEMOVE`/`WM_LBUTTONDOWN`/`WM_LBUTTONUP`/`WM_RBUTTONDOWN`/`WM_RBUTTONUP`/`WM_MOUSEWHEEL`（`GET_WHEEL_DELTA_WPARAM = i16(wParam>>16)`）/`WM_KEYDOWN`/`WM_KEYUP`/`WM_CHAR`/`WM_SETFOCUS`/`WM_KILLFOCUS`/`WM_PAINT`→`RedrawRequested`（或由 present 直接绘制）。坐标由 `lParam` 低/高 16 位有符号取；键名 `win32KeyName(vk: Int64)` 映射 VK_RETURN(0x0D) Enter、0x09 Tab、0x08 Backspace、0x1B Escape、0x25-0x28 Arrow*、0x20 Space、0x30-0x39/0x41-0x5A 数字/字母，修饰键由 `GetKeyState(0x10/0x11/0x12)` 折算；`WM_CHAR` 文本附于键事件 `text`。`pollEvents`：`PeekMessageW(PM_REMOVE=1)` 循环处理，无消息且 `timeoutMs>0` 时 `MsgWaitForMultipleObjects(0, null, timeoutMs, QS_ALLINPUT=0x04FF)` 等待；`wakeup` 调 `PostMessageW(hwnd, WM_APP+1, 0, 0)`，窗口过程对其返回 0。
- 呈现：`present(frame)` 将 `Bitmap.pixels` RGBA 转为 BGRA 缓冲（`LibC.malloc` 持久，尺寸变化重建）并填 `BITMAPINFOHEADER`（biBitCount=32、biCompression=BI_RGB=0、biHeight=-h 顶向下、biSizeImage=w*h*4）；`GetDC(hwnd)` → `StretchDIBits(dc, 0,0,w,h, 0,0,w,h, buf, &bmi, DIB_RGB_COLORS=0, SRCCOPY=0x00CC0020)` → `ReleaseDC`。`metrics`：客户区尺寸 + `GetDpiForWindow(hwnd)/96.0` 作为 dpr、fontScale=1、安全区 0。`nowMs` 用 `GetTickCount64`。`dispose` 销毁窗口、注销类、释放缓冲/表项，幂等。
- 测试（Windows 侧 `cjpm test`）：映射纯测试；真实窗口冒烟（首帧呈现、通过 `PostMessageW` 向窗口投递 `WM_LBUTTONDOWN/UP` 触发按钮点击与呈现、尺寸变化同步、`WM_CLOSE`/释放）；基准（`present` 400×300 20 次中位数 ≤3ms、`pollEvents(0)` 1000 次 ≤10ms、端到端点击交互帧 ≤16ms）。若 Windows 链接/运行失败，记录完整命令/错误并按工作流报告，不伪造通过。

### D4. Android、HarmonyOS 与 Apple 三端
- **Android（WSL cjcj 编译）**：
  - `src/PlatformAndroid.cj`（条件编译区块）：`ANativeWindow_fromSurface`（opaque `CPointer<Byte>` 参数）、`ANativeWindow_setBuffersGeometry`、`ANativeWindow_lock`、`ANativeWindow_unlockAndPost`、`ANativeWindow_release`；`@C struct ANativeWindow_Buffer { width: Int32; height: Int32; stride: Int32; format: Int32; bits: CPointer<Byte>; reserved0..2: Int64 }`（按 Android NDK ABI 声明并在注释/测试标注需目标 NDK 头校验）。`present` 锁定窗口缓冲逐行拷贝 RGBA 为 `WINDOW_FORMAT_RGBA_8888` 并提交（尺寸变化重新设置缓冲区几何）。`prepareText` 使用 `NativeOptions.embeddedFonts` 字节注册。`PlatformInfo(name:"android", supportsIme:true, supportsClipboard:true, supportsTouch:true)`。
  - JNI/事件桥：`AndroidBridge`（静态 handler 表 + `Mutex` 队列）提供导出 C 入口函数（如 `fview_android_pointer(x,y,action,button)`、`fview_android_key(code,down,shift,ctrl,alt)`、`fview_android_resize(w,h,dpr)`、`fview_android_focus(focused)`、`fview_android_safe_area(top,right,bottom,left)`、`fview_android_font(bytes)`），Java/Kotlin 侧经 `RegisterNatives` 或 `System.loadLibrary` 绑定调用；`AndroidMap` 纯函数将 action（0=DOWN/1=UP/2=MOVE/3=CANCEL）/keyCode 映射到 `PlatformEvent`；`ViewSession` 周期调用 `frame()`（由宿主 Android 主循环/Choreographer 驱动约定写入 README）。测试用例：映射、桥入队/度量/字体、驱动呈现参数（假 surface/内存缓冲替身）等；在 WSL 用 cjcj `linux-x64-android` 编译（如目标 API/库差异导致编译失败，按日志修正 FFI/类型，仍阻塞则报告）。
- **HarmonyOS（WSL cjcj 编译）**：
  - `src/PlatformHarmony.cj`（条件编译区块）：NAPI 模块注册导出（`napi_module_register`/`napi_define_properties` 等最小声明）、`OHNativeWindow` 呈现（`OH_NativeWindow_RequestBuffer`/`FlushBuffer` 或等价 NDK buffer 接口，按目标 SDK 头校验）、`XComponent` surface 生命周期绑定与尺寸/安全区；`prepareText` 使用宿主传入字体字节。`PlatformInfo(name:"harmony", supportsIme:true, supportsClipboard:true, supportsTouch:true)`。
  - 事件桥：`HarmonyBridge`（handler 表 + 队列）导出入口处理触摸/鼠标/焦点/按键/hover；`HarmonyMap` 纯函数映射触摸 action/键码到 `PlatformEvent`；ArkTS 侧通过 XComponent 回调/NAPI 调用导出函数并驱动 `ViewSession.frame()`（README 约定）。测试用例：映射、桥入队/度量/生命周期/字体、驱动生命周期与呈现参数替身；在 WSL 用 cjcj `linux-x64-ohos` 编译。
- **macOS（仅代码+测试用例）**：`shim/MacosAppKit.m`（`NSApplication`/`NSWindow`/`NSView` 子类 `drawRect:` 把 RGBA 位图画入视图、`nextEventMatchingMask:` 拉取 `NSEvent` 并转为事件结构、窗口尺寸/`backingScaleFactor`/关闭）；`src/PlatformMacOS.cj` 声明薄 C 接口（`fv_macos_create/present/poll/destroy/metrics/wakeup`）；macOS `NativePlatformDriver` 实现 `PlatformDriver`、事件映射（鼠标/滚轮/键盘/修饰键/窗口关闭/尺寸/焦点）、`prepareText` 读字体；测试：键映射、事件映射、度量（backingScaleFactor）、dispose 等用例；README 给出 `clang -fobjc-arc -framework Cocoa -shared ...` 生成垫片动态库与链接步骤（或 cjpm FFI 配置）。
- **iOS（仅代码+测试用例）**：`shim/IosUIKit.m`（`UIWindow`/`UIView`/`UIImage` 或 `CALayer` 呈现、`UITouch`/`UIKey` 事件、安全区 `safeAreaInsets`、`contentScaleFactor`、`UIContentSizeCategory`）；`src/PlatformIOS.cj` 内 iOS `NativePlatformDriver`、映射/安全区/度量/字体测试；README 给出 Xcode/UIKit 框架与薄垫片集成步骤。
- **watchOS（仅代码+测试用例）**：`src/PlatformWatchOS.cj` 以 `@When[fview_watchos == "1"]` 选中（`--cfg "fview_watchos = 1"`）；`shim/WatchHost.swift`（`WKInterfaceImage`/SwiftUI `Image` 呈现、触控手势与 `WKCrownSequencer` Digital Crown→事件）与 `src/PlatformWatchOS.cj` 内 watchOS `NativePlatformDriver`；`PlatformInfo` 能力位按手表降级（`supportsClipboard=false`、`supportsMultiWindow=false` 等）；测试：手势/Digital Crown/能力位/度量/安全区；README 说明独立 WatchOS SDK、Swift 薄桥构建与工具链需目标机验证。三端代码均按已编译 Cangjie 语法与 C ABI 约定书写，FFI 集中并标注目标机验证项。

### D5. wasm 独立模块 `f_view_wasm`
- 普通 cjpm 包（不启用 source-sets），`cjc-version = "1.3.0"`、版本 `1.3.2036`、`output-type = "dynamic"`；依赖 `f_view_core`/`f_ui`/`f_font`/`f_gfx` path；不引用 `std.fs`/`std.net`/`std.reflect`/线程/`std.time`（时间经宿主 `nowMs`）。
- 核心抽象：`WasmHost` 接口（`present(width, height, rgba: Array<Byte>)`、`wakeup()`、`nowMs(): Int64`、`loadFontBytes(family): Option<Array<Byte>>`/`registerFont`、`requestFrameCallback` 等宿主操作）；`MemoryWasmHost` 测试替身记录呈现字节/尺寸、可控时钟、字体字节与帧回调。`WasmPlatformDriver(host)` 实现 `PlatformDriver`：`metrics` 由 `configureMetrics(widthPx,heightPx,dpr,fontScale,safeArea,reduce...)`/宿主事件更新；`present` 调用 `host.present`；`wakeup` 调 `host.wakeup`（JS 侧调度 rAF）；`nowMs` 调 `host.nowMs`；`prepareText` 从 `NativeOptions.embeddedFonts` 或 `host.loadFontBytes(family)` 取字节注册；`pollEvents(timeoutMs)` 排空内部 `PlatformEvent` 队列（由 `WasmBridge` 入队），不阻塞。
- DOM 事件桥：`WasmBridge`/`WasmEventCodec` 纯函数 + handler id 表：JS 胶水编码事件字段（kind、物理坐标、按钮、滚轮增量、键名、修饰键、焦点、尺寸、dpr、关闭）调用导出的 C 入口（如 `fview_wasm_on_pointer(kind,x,y,button)`、`fview_wasm_on_key(kind,keyPtr,keyLen,mods)`、`fview_wasm_on_resize(w,h,dpr)`、`fview_wasm_on_metrics(...)`、`fview_wasm_on_focus(focused)`、`fview_wasm_on_close()`、`fview_wasm_on_font(family,...)`，最终名称以 cjcj FFI 约定为准）；高频 `pointermove`/`wheel`/`resize` 在 JS 侧按 rAF 合并为最新状态，Cangjie 侧 `WasmEventCoalescer` 再次保证合并/计数；键盘 `Space` 等键名经共享规范化逻辑。
- JS 胶水模板 `js/f_view_wasm.js`：创建 Canvas 2D、缓存 ImageData、绑定 pointer/mouse/wheel/keyboard/resize/blur/unload、`requestAnimationFrame` 帧回调调用导出帧驱动函数、`present` 读取 wasm 内存 RGBA 写入 `ImageData` 并 `putImageData`；字体字节由宿主读取（随包 fetch/内嵌）传给导出入口；README 给出 cjcj `wasm32-js` 编译命令（结合 WSL 安装的 `linux-x64-wasm` 与 `stdx-0.0.9-wasm`）、CSP `wasm-unsafe-eval`、胶水接线与浏览器验收步骤。
- 适配器：`wasm_adapter/WasmJsHost.cj` 用 `foreign func` 绑定 JS 导入函数（或 cjcj 约定），与核心 `src/` 分离（普通 cjpm `test` 只编译 `src/` 与测试，不含 `wasm_adapter`；cjcj 编译时把 `wasm_adapter` 加入源目录/按发布工具说明构建）；README 记录实际命令与产物。
- 测试：`MemoryWasmHost` 驱动/会话首帧、度量/DPR 更新、present 尺寸与字节记录、字体注入、事件编码/键名/修饰键、rAF 合并/容量、handler id 表、焦点/关闭映射、`ViewSession` 联调；普通 `cjpm test` 在 WSL 运行这些逻辑测试；cjcj 编译 wasm 产物在 WSL 验证退出码与产物存在。

### D6. 测试策略与回归
- Linux/WSL：`cjpm test`（Linux 源集）运行映射/ABI 单测、真实窗口冒烟（`DISPLAY=:0`）、基准；`f_view_core`/`f_ui`/`f_gfx`/`f_font` 全量测试回归通过。
- Windows：PowerShell 下 `cjpm test`（Windows 源集）运行映射单测、真实窗口冒烟（含 `PostMessageW` 注入点击）、基准；若 Windows 工具链阻塞，记录完整证据并向用户报告。
- Android/OHOS：WSL 下用 cjcj 分别按 android/ohos 目标编译平台文件与测试（目标三元组的 `os`/`env` 分别命中 `Linux&&android`、`Linux&&ohos` 条件）；记录命令/退出码/产物；测试运行留待用户目标机。
- wasm：WSL 下运行 `f_view_wasm` 逻辑测试（原生 `cjpm test`）并用 cjcj 编译 `wasm32-js` 目标（`linux-x64-wasm` + `stdx-0.0.9-wasm`）；浏览器验收交用户。
- Apple：仅代码与测试用例，不本机编译/运行（watchOS 使用自定义条件 `fview_watchos == "1"`）。
- 测试严禁伪造：跳过用例（无显示/无窗口）需输出原因；未执行平台在 README/交付说明明确标注。

### D7. 性能预算与基准（Linux/Windows 实机）
- `present` 400×300 位图连续 20 次中位数 ≤ 3 ms（仅驱动 `present`）。
- `pollEvents(0)` 无事件批量 1000 次中位数 ≤ 10 ms；`wakeup` 后阻塞轮询在 100 ms 内返回。
- 400×300 约 50 控件视图端到端点击交互帧（注入/消息→驱动→`ViewSession.frame`→渲染→present）中位数 ≤ 16 ms；回调一次、呈现一次。
- 基准报告 `BenchResult`（name/budget/median/p95/samples/gate/passed）与 `gate:false` 非门禁标记；基准文件位于 `linux/` 与 `windows/` 平台源集（仅对应平台编译）；超预算先优化并记录证据，预算调整需记录理由与实测。

### D8. 文档与技能
- `f_view/README.md`/`README_en.md`：模块结构、条件编译映射与 `cfg.toml`/`--cfg` 说明、cjcj 0.0.9 工具链安装（WSL/Windows 资产名、Windows `libwinpthread` 补齐与 `libgdi32.a` 说明）、Linux/Windows 实机构建/测试/基准命令与实测数据、Android/HarmonyOS/wasm 在 WSL 的 cjcj 编译命令、Apple 三端测试与垫片构建步骤、验证矩阵与未验证声明、非目标。
- `f_view_wasm/README.md`/`README_en.md`：包结构、WasmHost/胶水接口、JS 胶水用法、cjcj 编译命令（WSL `linux-x64-wasm` + `stdx-0.0.9-wasm`）、字体/CSP、内存宿主测试、浏览器验收步骤与未验证声明。
- 根 README 中英登记 `f_view`/`f_view_wasm`；`.modules` 追加两者；`f_view/doc/spec/add-f-view/` 副本同步。
- 技能 `designing-and-building-gui` 1.5.0：`references/fountain-gui.md` 里程碑表状态更新（Linux/Windows 已实现实测；Android/HarmonyOS 代码+测试+WSL cjcj 编译；wasm 代码+测试+WSL cjcj 编译；Apple 仅代码+测试）与新增「平台层与真机验收（f_view / f_view_wasm）」章节（条件编译分区、FFI 与薄垫片边界、Linux/Windows 实窗口验证、cjcj 工具链与编译验证、wasm 胶水/CSP、性能预算、已验证/未验证声明）；`SKILL.md` 同步；`VERSION.txt` 1.5.0、`CHANGELOG.md` 记录 RED/GREEN；运行 `quick_validate.py`/`release_engine.py`。

### D9. 被否决的替代方案
- 在 `f_view_core` 直接写平台 FFI：否决——破坏核心 wasm 可编译子集与模块边界。
- cjpm 实验性 source-sets + `common`/`specific`：否决（本期）——带 `organization` 时存在上游 cjo 路径与自定义 feature 命名缺陷（复现见 `study\cjpm-source-set-org-repro`），为保留 `fountain::f_view` 命名空间改用普通单包 + 条件编译 `@When`。
- 每端一个模块：否决——设计 §8.1.1 指定原生七端同模块、wasm 独立。
- Linux 先上 XShm：否决——本机缺少 `XShm.h` 与 `libXext.so` 符号链接；`XPutImage` 足够冒烟与基准。
- 移动/Apple/wasm 仅写文档/空壳：否决——用户要求功能代码+测试用例（Android/HarmonyOS/wasm 还要求 WSL cjcj 编译）。

## Risks / Trade-offs

- [Windows 原生工具链/链接问题] → 既有 `cangjie-win-bin` SDK 缺 `libgdi32.a`，已改用 cjcj 0.0.9 Windows 工具链（补齐 UCRT `libwinpthread-1.dll`）；仍失败时记录完整证据并报告，不伪造通过。
- [cjpm source-sets 上游缺陷] → 已记录最小复现并改用条件编译；若上游修复可再评估迁移。
- [Android/OHOS/wasm 在 WSL 用 cjcj 编译失败（目标名/API/stdx 路径差异）] → 按发布包说明与编译日志定位，调整构建参数与 FFI/类型；若为目标工具链限制则停下报告证据并与用户确认；不伪造通过。
- [Apple 三端无法本机编译] → 严格沿用已编译 Cangjie 语法与 C ABI 约定，FFI 集中并注释；目标机验证；不宣称已通过。
- [X11 ABI 偏移与 XImage visual 获取] → 用 gcc 生成偏移校验测试锁定；若 `XCreateImage` visual 为空不可行则用 `XGetWindowAttributes` 读取；实现阶段实测。
- [X11 无真实输入注入] → 纯映射单测 + 驱动内部平台事件注入入口覆盖端到端；真实输入由人工/后续验证，README 说明。
- [性能预算] → 先测后调；超预算记录数据并优化（如像素转换缓冲复用、减少分配），调整预算需证据。
- [平台代码量大] → 公共逻辑留在 `f_view_core`，平台薄层只做窗口/事件映射/呈现/字体注入；测试以纯函数+小窗口冒烟为主。

## Migration Plan

无既有 API/数据迁移。新增 `f_view/` 与 `f_view_wasm/`、`.modules` 登记、根 README、技能更新；不修改 `f_view_core`/`f_ui`/`f_gfx`/`f_font`。回滚：删除两目录、`.modules` 行与 README/技能改动。

## Open Questions

- cjcj 0.0.9 三个 Linux 目标包与 `stdx-0.0.9-wasm` 的产物形式/目标名已记录到 `doc/toolchain-0.0.9.md`（android/ohos/wasm 模块名、wasm stdx 仅 static）；具体交叉编译命令在对应实现任务中验证并记录。
- watchOS 的 cjc 目标三元组与 `--cfg "fview_watchos = 1"` 传参方式由目标机验证；README 给出文档化步骤。
- Apple 三端垫片在 cjpm 中的挂接方式（`[target.*.ffi.c]` 或外部构建静态/动态库）需在目标机最终确认，README 给出文档化步骤。
