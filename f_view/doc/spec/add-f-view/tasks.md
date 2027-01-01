# Tasks

> 严格 TDD：每个行为任务先写失败测试并确认 Red（功能缺失/断言不满足，不是编译错误或拼写错误），再最小实现转 Green，必要时重构保持绿；测试绿后才勾选。Linux 原生构建测试在 WSL Ubuntu-24.04 执行（先 `source /mnt/d/docs/work/cangjie/cangjie.sh`）；Windows 原生构建测试在本机 Windows 用 cjcj 0.0.9 工具链执行（`D:\docs\work\cangjie\cjcj-0.0.9\windows-x64\cangjie` + `stdx-windows-x64`，需 UCRT `libwinpthread-1.dll`，见 `f_view/doc/toolchain-0.0.9.md`）；Android/OHOS/wasm 在 WSL 用 cjcj 0.0.9 编译（测试运行由用户目标机/浏览器后续执行）；Apple 三端仅交付功能代码与测试用例。平台区分使用条件编译 `@When[...]`（`f_view` 为普通单包 `fountain::f_view`，不使用 cjpm 实验性 source-sets；原因与最小复现见 `D:\docs\work\cangjie\study\cjpm-source-set-org-repro\README.md`）。新增 `.cj` 文件均带 Apache-2.0 版权头（年份取新建年，放 `package` 之前）；性能基准用 `-O2`；不提交外部字体二进制。

## 1. 工具链安装与模块骨架

- [x] 1.1 在 WSL Ubuntu-24.04 从 <https://github.com/cjcj-dev/cjcj/releases/tag/v0.0.9> 安装 `linux-x64-android`、`linux-x64-ohos`、`linux-x64-wasm` 与 `stdx-0.0.9-wasm` 到独立目录（`/home/running/cjcj-0.0.9/`，不覆盖既有原生 cjc/cjpm）；sha256 校验与版本/目标模块记录在 `f_view/doc/toolchain-0.0.9.md`。验证：下载经镜像校验通过，`cjc --version` = `0.0.9 (cjcj)`、`cjpm --version` = `1.3.0-alpha.08`，目标模块列表已记录。
- [x] 1.2 在本机 Windows 从同一发布页安装 `cjcj-0.0.9-windows-x64.zip` 与 `cjcj-stdx-0.0.9-windows-x64.zip` 到独立目录（`D:\docs\work\cangjie\cjcj-0.0.9\`，不覆盖既有原生 cjc/cjpm），补齐 MSYS2 UCRT `libwinpthread-1.dll` 使 `cjpm.exe` 可运行，记录路径/版本/限制（`libgdi32.a` 仅在 cjcj 包完整提供）。验证：`f_view/doc/toolchain-0.0.9.md` 与 `doc/baseline-add-f-view.md` 存档。
- [x] 1.3 新建 `f_view/` 普通单包 `cjpm.toml`（`organization = "fountain"`、`src-dir = ""`、依赖 `f_view_core`/`f_ui`/`f_font`/`f_gfx` path，Linux 目标链接 `-lX11`、Windows 目标链接 `-luser32 -lgdi32`，不启用 experimental/source-set/feature）；建 `src/cfg.toml`（`fview_watchos = "0"`）与 `src/PlatformOptions.cj`、`src/Platform{Linux,Windows,Android,Harmony,MacOS,IOS,WatchOS}.cj` 条件编译骨架（Linux `os == "Linux" && env == "gnu"`、Windows `os == "Windows"`、Android `Linux && android`、Harmony `Linux && ohos`、macOS `os == "macOS"`、iOS `os == "iOS" && fview_watchos == "0"`、watchOS `fview_watchos == "1"`）。验证：WSL `cjpm build` 仅选 Linux 条件声明，Windows `cjpm build` 仅选 Windows 条件声明。
- [x] 1.4 在 `src/PlatformOptions.cj` 写 `EmbeddedFont`/`FontFile`/`NativeOptions` 与 `createPlatformDriver(options)` 门面；各平台文件在条件编译下提供 `createNativePlatformDriver` 与 `NativePlatformDriver` 骨架；`.modules` 在 `f_view_core` 后追加 `f_view`、`f_view_wasm`；根 `cjpm.toml` 不改；创建 `f_view/README.md` 与 `README_en.md` 初版（含条件编译说明、工具链与验证矩阵）。验证：`Factory_test.cj` 的工厂测试在 Linux 与 Windows 通过。
- [x] 1.5 记录 Linux（WSL）与 Windows（cjcj 0.0.9）两平台 `f_view` 骨架的构建/测试基线（工具链版本、cjpm source-set 上游缺陷与最小复现、Windows 缺 `libgdi32.a` 与 `libwinpthread` 处理、构建/测试退出码）。验证：`f_view/doc/baseline-add-f-view.md` 存档。

## 2. Linux X11 驱动（WSL 实测）

- [x] 2.1 写 X11 键名/修饰键/按钮/滚轮/窗口消息映射纯测试（Enter/Tab/Backspace/Escape/方向键/Space/字符键、Shift/Control/Alt、Button1-3、Button4/5、WM_DELETE_WINDOW/Expose/Focus），再在 `src/PlatformLinux.cj` 条件编译区块实现映射纯函数与常量表。验证：纯映射单测通过。
- [x] 2.2 写 X11 ABI 偏移校验测试（由 WSL gcc `offsetof/sizeof` 生成的 `XEvent`/`XWindowAttributes` 期望值），再实现 Xlib FFI 声明、不透明事件缓冲与字段解析辅助。验证：ABI 断言与解析单测通过。
- [x] 2.3 实现 X11 `NativePlatformDriver` 窗口生命周期（`XOpenDisplay`/创建/掩码/标题/`WM_DELETE_WINDOW`/销毁/dispose 幂等/`isAvailable`/无显示错误）与度量（客户区尺寸、`MetricsChanged`）；写冒烟测试（无 DISPLAY 时跳过并输出原因）。验证：WSL `:0` 下窗口创建/关闭冒烟通过。
- [x] 2.4 实现 X11 呈现（`LibC.malloc` 像素缓冲 + `XCreateImage`/`XCreateGC`/`XPutImage`，RGBA→X11 像素格式转换，尺寸变化重建，清理释放）并写真实窗口首帧/resize 冒烟测试。验证：窗口首帧与 resize 后呈现测试通过。
- [x] 2.5 实现 X11 事件循环（`XPending`/`XNextEvent`、`XConnectionNumber`+pipe+`poll` 有界等待、`wakeup` 写 pipe、事件→`PlatformEvent` 入队、平台事件注入测试入口）并写超时返回、跨线程唤醒、事件映射测试。验证：`pollEvents(0)` 立即返回、`pollEvents(50)` 约 50ms、唤醒及时、映射正确。
- [x] 2.6 实现 X11 `prepareText`（读 `NativeOptions.fontFiles` 并 `TextEngine.register`，失败错误处理）与字体注入测试。验证：字体测试通过（无字体文件时用失败路径断言）。
- [x] 2.7 写 Linux 真实窗口端到端冒烟（`ViewSession`+真实驱动：首帧 Presented、注入点击事件触发按钮回调并呈现、度量同步、关闭请求/释放）。验证：Linux 冒烟测试通过。
- [x] 2.8 Linux 性能基准（真实窗口驱动 `present` 400×300 20 次 ≤3ms；`pollEvents(0)` 1000 次 ≤10ms；端到端点击交互帧 ≤16ms；报告字段/非门禁）并记录结果。验证：达标或记录优化证据。

## 3. Windows Win32 驱动（本机 Windows 实测，cjcj 0.0.9 工具链）

- [x] 3.1 写 Win32 虚拟键/修饰键/客户区坐标（SIGNED 16 位、滚轮高字）/窗口消息映射纯测试，再在 `src/PlatformWindows.cj` 条件编译区块实现映射纯函数与常量表。验证：Windows 侧纯映射单测通过。
- [x] 3.2 写 Win32 `@C struct` 布局/编译冒烟（`WNDCLASSEXW`/`MSG`/`RECT`/`BITMAPINFOHEADER`），再实现 Win32 FFI 声明与窗口过程路由（静态句柄表 + `@C func wndProc` + `DefWindowProcW` + 创建/销毁/注销类）。验证：Windows 侧窗口创建/销毁测试通过。
- [x] 3.3 实现 Win32 度量/尺寸（`GetClientRect`、`GetDpiForWindow` 回退、`WM_SIZE`→`MetricsChanged`、关闭/焦点映射）与呈现（`StretchDIBits` + 顶向下 32bpp BGRA 缓冲、`GetDC`/`ReleaseDC`）；写首帧/resize 测试。验证：Windows 侧测试通过。
- [x] 3.4 实现 Win32 消息循环（`PeekMessageW`/`DispatchMessageW`、有界 `MsgWaitForMultipleObjects`、`PostMessageW(WM_APP)` 唤醒、鼠标/滚轮/键盘/字符/焦点/关闭/重绘映射入队）与 `prepareText` 字体注入；写超时/唤醒/映射/字体测试。验证：Windows 侧测试通过。
- [x] 3.5 写 Windows 真实窗口端到端冒烟（`ViewSession`+真实驱动：首帧、`PostMessageW` 注入按下/抬起触发点击并呈现、度量同步、关闭请求/释放）。验证：Windows 冒烟测试通过。
- [x] 3.6 Windows 性能基准（`present` 400×300 20 次 ≤3ms、`pollEvents(0)` 1000 次 ≤10ms、端到端点击交互帧 ≤16ms、报告字段/非门禁）并记录结果。验证：达标或记录优化证据。

## 4. Android 平台驱动（WSL cjcj 编译 + 测试用例）

- [x] 4.1 实现 `src/PlatformAndroid.cj` 中 Android `NativePlatformDriver`：ANativeWindow FFI（fromSurface/setBuffersGeometry/lock/unlockAndPost/release、`ANativeWindow_Buffer` 布局）、RGBA_8888 呈现与尺寸/度量、`NativeOptions.embeddedFonts` 字体注入、dispose；写映射/桥/驱动参数测试用例（内存缓冲/假表面替身）。验证：WSL 下用 cjcj `linux-x64-android` 编译驱动与测试文件成功（记录命令/退出码/产物）；设备运行留待用户。
- [x] 4.2 实现 Android JNI/事件桥（handler id 表、导出入口、触摸 action/坐标/按键/尺寸/焦点/安全区→`PlatformEvent`、`ViewSession` 驱动约定 README）与测试用例。验证：WSL cjcj 编译通过、代码与用例齐全并标注设备测试步骤。

## 5. HarmonyOS 平台驱动（WSL cjcj 编译 + 测试用例）


## 6. Apple 三端（仅功能代码 + 测试用例，不在本机编译）

- [x] 6.1 macOS：实现 AppKit 薄垫片 `shim/MacosAppKit.m`（窗口/视图 `drawRect:` 位图呈现、`NSEvent` 事件拉取与转换、尺寸/backingScaleFactor/关闭）与 `src/PlatformMacOS.cj`（条件编译 `@When[os == "macOS"]`：FFI、事件映射、度量、字体注入、dispose）；写键映射/事件/度量测试用例与 README 构建步骤。验证：代码与用例齐全。
- [x] 6.2 iOS：实现 UIKit 薄垫片 `shim/IosUIKit.m`（`UIWindow`/`UIView`/`UIImage`/`CALayer` 呈现、`UITouch`/`UIKey`、安全区/scale/contentSizeCategory）与 `src/PlatformIOS.cj`（`@When[os == "iOS" && fview_watchos == "0"]`）；写安全区/触摸/键映射/度量测试用例与构建步骤。验证：代码与用例齐全。
- [x] 6.3 watchOS：实现 `shim/WatchHost.swift`（WatchKit/SwiftUI 图像呈现、手势/Digital Crown 事件）与 `src/PlatformWatchOS.cj`（`@When[fview_watchos == "1"]`、能力位降级、度量）；写 Digital Crown/手势/能力位/度量测试用例与独立 WatchOS SDK 构建说明（`--cfg "fview_watchos = 1"`）。验证：代码与用例齐全并标注工具链待验证。

## 7. wasm 独立模块 `f_view_wasm`（WSL cjcj 编译 + 原生逻辑测试）

- [x] 7.1 新建 `f_view_wasm/` 普通 cjpm 包（不启用 source-sets，依赖 `f_view_core`/`f_ui`/`f_font`/`f_gfx` path）与 `WasmHost` 接口、`MemoryWasmHost` 假宿主；实现 `WasmPlatformDriver`（metrics/DPR、present 字节与尺寸、wakeup、nowMs、prepareText 字体字节、dispose）及驱动/假宿主测试（`ViewSession` 首帧、度量更新、呈现记录）。验证：WSL 原生 `cjpm test` 通过（内存宿主）。
- [x] 7.2 实现 DOM 事件编码/解码、handler id 表、rAF/时间窗高频 pointermove/wheel/resize 合并、焦点/关闭映射及纯测试。验证：编码/合并/表测试通过。
- [x] 7.3 编写 JS 胶水模板 `js/f_view_wasm.js` 与 `wasm_adapter/WasmJsHost.cj`（按 cjcj FFI 约定，独立于常规 cjpm 扫描）、README（cjcj `wasm32-js` 编译命令使用 WSL `linux-x64-wasm` 与 `stdx-0.0.9-wasm`、Canvas `putImageData`、DOM 事件、字体随包、CSP `wasm-unsafe-eval`、浏览器验收与未验证声明）；在 WSL 用 cjcj 编译 wasm 产物成功并记录命令/退出码/产物大小。验证：原生逻辑测试与 cjcj 编译均通过。
- [x] 7.4 确认 `.modules` 已追加 `f_view_wasm`、依赖方向与 README 一致。验证：`git diff .modules` 清晰。

## 8. 文档、技能与根登记

- [x] 8.1 完成 `f_view/README.md` 与 `README_en.md`：条件编译映射与 `cfg.toml`/`--cfg`、cjcj 0.0.9 工具链安装（WSL 三个 Linux 包+stdx wasm、Windows 两个 zip、`libwinpthread` 补齐、`libgdi32.a` 说明）、Linux/Windows 实机命令与实测数据、Android/HarmonyOS/wasm 的 WSL cjcj 编译命令与产物、Apple 三端测试与垫片构建步骤、验证矩阵与未验证声明、非目标与限制。验证：中英同步。
- [x] 8.2 完成 `f_view_wasm/README.md` 与 `README_en.md`：包结构、WasmHost/胶水接口、JS 胶水用法、cjcj 编译命令、字体/CSP、内存宿主测试、浏览器验收步骤与未验证声明。验证：中英同步。
- [x] 8.3 同步根 `README.md` / `README_en.md`（场景表与模块小节登记 `f_view`、`f_view_wasm`）；确认根 `cjpm.toml` 不变。验证：diff 清晰。
- [x] 8.4 更新 `skills/designing-and-building-gui`（升至 1.5.0）：`references/fountain-gui.md` 里程碑表与新增「平台层与真机验收（f_view / f_view_wasm）」章节（条件编译分区与 `cfg.toml`、cjpm source-sets 上游缺陷与最小复现、FFI 与薄垫片边界、Linux/Windows 实窗口验证、cjcj 0.0.9 工具链与 Android/OHOS/wasm 编译验证、Apple 仅代码+测试口径、wasm JS 胶水/CSP/字体、平台性能预算、已验证/未验证声明）；`SKILL.md` 同步；记录 RED 基线（改造前无平台层内容）与 GREEN；更新 `VERSION.txt` 与 `CHANGELOG.md`。验证：`quick_validate.py` 与 `release_engine.py` 通过。
- [x] 8.5 确认 `f_view/doc/spec/add-f-view/` 副本与 `openspec/changes/add-f-view/` 一致（proposal / specs / design / tasks 四件套，含 cjcj 工具链、验证矩阵与条件编译方案）。验证：目录齐全、内容一致。

## 9. 集成验证与 OpenSpec 收尾

- [x] 9.1 WSL 运行 `f_view` Linux 全量测试与基准并记录输出；运行 `f_view_core`/`f_ui`/`f_gfx`/`f_font` 测试确认无回归；运行 `f_view_wasm` 原生逻辑测试与 cjcj wasm 编译并记录；记录结果存档。验证：输出存档。
- [x] 9.2 WSL 用 cjcj 编译 `f_view` 的 Android 与 HarmonyOS 目标（含测试文件）并记录命令/退出码/产物；确认 Apple 三端代码与测试用例齐全（不编译）。验证：构建记录与目录检查存档。
- [x] 9.3 本机 Windows 用 cjcj 0.0.9 运行 `f_view` 全量测试与基准并记录输出（若环境阻塞则保存完整错误与已完成证据，按工作流向用户报告/确认）。验证：输出存档或如实记录阻塞。
- [x] 9.4 运行 `openspec validate add-f-view --strict` 与 `opsx:verify`；CRITICAL 清零，WARNING/SUGGESTION 记录并交用户决定。验证：报告无 CRITICAL。
- [x] 9.5 按仓库交付流程提交、推送；执行 `opsx:archive` 归档并用最终版覆盖更新 `f_view/doc/spec/add-f-view/`。验证：提交推送成功、归档完成、副本一致。

## 阻塞与延后（HarmonyOS 官方编译）

- 5.1/5.2 已安装官方 nightly `cangjie-sdk-linux-x64-ohos-1.3.0-alpha.20270101001009.tar.gz`（`/home/running/cangjie-nightly/<V>/ohos-sdk`）与 `cangjie-stdx-ohos-aarch64-...zip`（`ohos-stdx`）；`cjpm build --target aarch64-linux-ohos` 在编译阶段通过、链接阶段失败：`ld.lld: error: cannot open crtn.o/crti.o`、`unable to find library -lc -lm -ldl`，需要 HarmonyOS NDK sysroot（官方公共 SDK 约 2.6GB），本次未下载。HarmonyOS 源码与测试用例齐全（`PlatformHarmony.cj`、`Mobile_test.cj`、README 协作约定），待补齐 sysroot 后完成编译验证。

## Workflow follow-up

- 用户评审 `design.md` / `tasks.md` 并确认后才进入 `opsx:apply` 逐任务 TDD。
- 完成后按仓库交付流程提交、推送（需要时建 tag）；执行 `opsx:archive` 归档，并用最终版覆盖更新 `f_view/doc/spec/add-f-view/`。
- 后续里程碑：`f_view.sys` 系统能力桥；阶段 4 文本编辑/IME/剪贴板/浮层/动画；阶段 5 无障碍桥接/多窗口/GPU 后端；Android/HarmonyOS 设备测试、wasm 浏览器验收与 Apple 三端目标机验证记录。
