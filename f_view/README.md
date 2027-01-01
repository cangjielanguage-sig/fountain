# f_view

平台层：原生七端（Linux X11、Windows Win32、Android、HarmonyOS、macOS、iOS、watchOS）的 `PlatformDriver` 实现，把 `f_view_core` 的驱动契约落到真实窗口/表面与事件源。wasm 端为独立模块 `f_view_wasm`。

## 组织方式

本模块为普通单包（`fountain::f_view`，依赖 `f_view_core`/`f_ui`/`f_font`/`f_gfx`），不使用 cjpm 实验性多平台 `[[source-set]]`：实测当前 `cjpm` 在带 `organization` 的模块上存在公共源集 cjo 路径缺陷（见 `D:\docs\work\cangjie\study\cjpm-source-set-org-repro`），因此平台区分改用仓颉条件编译 `@When[...]`：

- 平台文件位于 `src/Platform<平台>.cj`，每个声明对应条件：
  - Linux：`os == "Linux" && env == "gnu"`
  - Windows：`os == "Windows"`
  - Android：`os == "Linux" && env == "android"`
  - HarmonyOS：`os == "Linux" && env == "ohos"`
  - macOS：`os == "macOS"`
  - iOS：`os == "iOS" && fview_watchos == "0"`
  - watchOS：`fview_watchos == "1"`（自定义条件，默认值由 `src/cfg.toml` 提供 `fview_watchos = "0"`；watchOS 构建需追加 `--cfg "fview_watchos = 1"` 或对应目标编译选项）
- 公共声明（`NativeOptions`、`EmbeddedFont`、`FontFile`、`createPlatformDriver` 门面）在 `src/PlatformOptions.cj`；各平台文件提供 `createNativePlatformDriver(options)` 与 `NativePlatformDriver`。
- 平台链接选项按 cjpm `[target.*]` 配置：Linux `-lX11`，Windows `-luser32 -lgdi32`。

## 工具链与验证矩阵

工具链按 cjcj v0.0.9 发布页准备（记录见 `doc/toolchain-0.0.9.md`）：

- WSL Ubuntu-24.04：`/home/running/cjcj-0.0.9/{android,ohos,wasm,stdx-wasm}`；Linux 原生构建使用既有 WSL `cjpm`/`cjc`。
- Windows：`D:\docs\work\cangjie\cjcj-0.0.9\windows-x64\cangjie` 与 `D:\docs\work\cangjie\cjcj-0.0.9\stdx-windows-x64`（Windows 版 `f_view` 构建/测试使用该 cjcj 0.0.9 工具链及其 `libgdi32.a`）。

| 平台 | WSL Ubuntu-24.04 | 本机 Windows | 目标机/浏览器（用户后续） |
| --- | --- | --- | --- |
| Linux X11 | 开发 + `cjpm test`（真实窗口）+ 性能基准 | — | — |
| Windows Win32 | — | 开发 + `cjpm test`（真实窗口）+ 性能基准 | — |
| Android | 开发 + 测试用例 + cjcj `linux-x64-android` 编译 | — | 设备/模拟器运行 |
| HarmonyOS | 开发 + 测试用例 + `cjpm build`/`cjpm test --no-run`（nightly OHOS SDK/STDX + DevEco Native sysroot） | — | 鸿蒙 PC 实机运行（4/4） |
| wasm（`f_view_wasm`） | 开发 + 内存宿主 `cjpm test` + cjcj `linux-x64-wasm`（`wasm32-js` + `stdx-0.0.9-wasm`）编译 | — | 浏览器运行验收 |
| macOS / iOS / watchOS | — | — | 仅交付功能代码与测试用例，目标机编译运行 |

开发顺序：Linux → Windows → Android → HarmonyOS → macOS → iOS → watchOS → wasm。

## 当前状态

- Linux（X11）与 Windows（Win32）：已实现并通过实机测试与性能基准（WSL 13/13、Windows 9/9，见 `doc/progress-add-f-view.md` 与 `doc/verify-add-gui-native-completion.md`）。
- wasm（`f_view_wasm`）：原生测试 5/5 通过，WSL cjcj `wasm32-js` 编译成功。
- Android：已用官方 nightly SDK `1.3.0-alpha.20270101001009` + STDX `android-aarch64` + NDK r27d 完成 `cjpm build --target aarch64-linux-android` 与 `cjpm test --target aarch64-linux-android --no-run`（均退出码 0，详见 `doc/toolchain-nightly-android.md`）；设备运行待用户执行。
- HarmonyOS：官方 nightly SDK/STDX（`/home/running/cangjie-nightly/1.3.0-alpha.20270101001009/{ohos-sdk,ohos-stdx}`）+ DevEco Studio 自带 OpenHarmony Native sysroot（`D:\Applications\Huawei\DevEco Studio\sdk\default\openharmony\native\sysroot`，WSL 软链见下）下，`cjpm build --target aarch64-linux-ohos` 与 `cjpm test --target aarch64-linux-ohos --no-run` 均成功（产物 aarch64 ELF / `/lib/ld-musl-aarch64.so.1`）；构建需导出 `CANGJIE_OHOS_SYSROOT`（sysroot 根）、`DEVECO_OH_NATIVE_HOME`（`.../native`，供 `charset4cj` 依赖配置）与 `DEVECO_CANGJIE_HOME`；`aarch64-linux-ohos` 目标用 `-B/-L <sysroot>/usr/lib/aarch64-linux-ohos --sysroot <sysroot>`，`f_view` 另链 `-lnative_window -lnative_buffer`。**已有鸿蒙 PC 实机运行**：测试 ELF 与各模块 `.so` 去 `.codesign` 段并用 `binary-sign-tool sign -selfSign 1` 重签后，在鸿蒙 PC 上带 `LD_LIBRARY_PATH` 直接执行 `unittest_bin/f_view@fountain`，4/4 通过（FactoryTest、HarmonyTest 含 `harmonyPresentRecordsFrame`、HarmonyServicesTest）。鸿蒙驱动同步补齐 `prepareText` 读取 `fontFiles`（系统字体，如 `/system/fonts/FZHeiT-SC-Regular.ttf`），`present` 记录最近呈现帧（`lastPresentedFrame()`/`presentedFrameCount()`，供无头截图与诊断）。
- Apple 三端：macOS/iOS/watchOS 驱动、`shim/MacosAppKit.m`、`shim/IosUIKit.m`、`shim/WatchHost.swift` 与 `Apple_test.cj` 已补齐（仅代码+测试，目标机编译验证）。
- 进度与阻塞：`doc/progress-add-f-view.md`。


## 平台服务（剪贴板 / IME）

驱动在实现 `PlatformDriver` 之外按能力实现 `PlatformClipboard`（`readBytes`/`writeBytes`）与 `PlatformIme`（`startIme`/`updateImeCursor`/`stopIme`）；`ViewSession` 构造时探测并注入 `UiApp`，`PlatformInfo` 能力位同时声明。

| 平台 | 剪贴板 | IME | 实测范围 |
| --- | --- | --- | --- |
| Linux X11 | X11 CLIPBOARD 选择协议（`CLIPBOARD`/`UTF8_STRING`/`TARGETS`、SelectionRequest 应答、ConvertSelection/Notify 读取、SelectionClear 失效；属主内存快速路径） | 未实现（`supportsIme=false`，字符经键事件 `text`） | WSL 真实窗口：双驱动跨窗口剪贴板往返 + TextField e2e |
| Windows Win32 | `FountainClipboard` 自定义格式（`OpenClipboard`/`GlobalAlloc`/`SetClipboardData`/`GetClipboardData`） | `WM_IME_STARTCOMPOSITION`/`WM_IME_COMPOSITION`/`WM_IME_ENDCOMPOSITION`/`WM_IME_CHAR` + imm32 `ImmGetCompositionStringW`（链接 `-limm32`） | 本机 cjcj 0.0.9：真实剪贴板往返、TextField e2e、IME 能力与映射 |
| Android | 进程内缓存 + `PlatformIme` 光标记录（能力位 true；宿主可经 JNI 桥扩展） | 同左 | WSL nightly SDK/NDK：`cjpm build` 与 `cjpm test --no-run` 通过；设备运行待用户 |
| HarmonyOS | 进程内缓存 + `PlatformIme` 光标记录（能力位 true；宿主可经 NAPI 桥扩展） | 同左 | 鸿蒙 PC 实机：剪贴板/IME 服务单测通过、字体文件加载与呈现帧记录通过 |
| macOS / iOS | 经薄垫片 `fv_macos_clipboard_*`/`fv_ios_clipboard_*` 调用 NSPasteboard/UIPasteboard（自定义类型） | `PlatformIme` 记录光标矩形 | 仅代码与测试用例（目标机编译） |
| watchOS | 不实现服务，`supportsClipboard=false` | 未实现，`supportsIme=false` | 仅代码与测试用例 |

测试数：Linux 13/13、Windows 9/9、HarmonyOS 4/4（含服务、映射与呈现帧记录；Linux 另含 `AtspiBridgeTest` 2 项，需 `dbus-run-session` 或可用会话总线）。

深色标题栏：`NativeOptions(darkTitleBar: true)` 在 Windows 通过 `DwmSetWindowAttribute`（沉浸式深色 + Win11 标题栏/文字/边框配色）切换深色系统标题栏，Linux/X11 设置 `_GTK_THEME_VARIANT=dark`；示例应用 `--dark` 会自动开启。

Windows 消息泵线程：仓颉是 M:N 线程模型，仓颉线程会在 native 线程间迁移，而 Win32 窗口消息队列绑定到创建窗口的 native 线程。`NativePlatformDriver` 因此用 `CreateThread` 起专属 native 线程（`windowsPumpThreadEntry` → `runMessagePump`）创建窗口并运行 `GetMessageW` 消息循环；`WndProc` 仅把事件写入加锁队列，`pollEvents` 只取队列并按上限等待，`present` 用 `GetDC(hwnd)` 跨线程绘制。修复窗口失焦/被遮挡后点击任务栏切不回、系统显示“未响应”的问题（见 `doc/verify-win-pump-thread.md`）。


## 构建与测试命令

- Linux（WSL Ubuntu-24.04）：
  ```bash
  source /mnt/d/docs/work/cangjie/cangjie.sh
  export CJPM_CONFIG=/mnt/d/docs/work/cangjie/repository
  cd f_view && dbus-run-session -- cjpm test   # 13/13（DISPLAY=:0 真实窗口 + X11 剪贴板协议 + X11 无障碍属性 + AT-SPI 桥）
  ```
- Windows（本机，cjcj 0.0.9；`CANGJIE_HOME`/`PATH` 指向 `D:\docs\work\cangjie\cjcj-0.0.9\windows-x64\cangjie`，`CANGJIE_STDX_*` 指向 `stdx-windows-x64`）：
  ```powershell
  cd f_view; cjpm test            # 9/9（含真实剪贴板往返、WM_IME 能力与映射、NotifyWinEvent 无障碍）
  ```
- Android（WSL 官方 nightly SDK/STDX + NDK r27d，环境见 `doc/toolchain-nightly-android.md`）：
  ```bash
  cjpm build --target aarch64-linux-android
  cjpm test --target aarch64-linux-android --no-run
  ```
- HarmonyOS（WSL 官方 nightly OHOS SDK/STDX + DevEco Studio Native sysroot）：
  ```bash
  # sysroot 来自 DevEco Studio 自带 OpenHarmony Native SDK（含 crti.o/crtn.o/libc.so/libm.a/libdl.a）
  ln -sfn "/mnt/d/Applications/Huawei/DevEco Studio/sdk/default/openharmony/native/sysroot" /home/running/ohos-sysroot
  source /home/running/cangjie-nightly/1.3.0-alpha.20270101001009/ohos-sdk/cangjie/envsetup.sh
  N=/home/running/cangjie-nightly/1.3.0-alpha.20270101001009
  export CANGJIE_STDX_STATIC_PATH=$N/ohos-stdx/linux_ohos_aarch64_cjnative/static/stdx
  export CANGJIE_STDX_DYNAMIC_PATH=$N/ohos-stdx/linux_ohos_aarch64_cjnative/dynamic/stdx
  export CANGJIE_OHOS_SYSROOT=/home/running/ohos-sysroot
  export DEVECO_OH_NATIVE_HOME="/mnt/d/Applications/Huawei/DevEco Studio/sdk/default/openharmony/native"
  export DEVECO_CANGJIE_HOME=$N/ohos-sdk/cangjie
  cd f_view
  cjpm build --target aarch64-linux-ohos
  cjpm test --target aarch64-linux-ohos --no-run
  ```
  说明：`cjpm.toml` 各模块 `[target.aarch64-linux-ohos]` 使用 `-B/-L "${CANGJIE_OHOS_SYSROOT}/usr/lib/aarch64-linux-ohos" --sysroot "${CANGJIE_OHOS_SYSROOT}"`；`-B` 必需（SDK 自带 `ld.lld` 不通过 `-L` 搜索裸名 `Scrt1.o/crti.o/crtn.o`）；`charset4cj` 依赖按自身 `cjpm.toml` 读取 `DEVECO_OH_NATIVE_HOME`/`DEVECO_CANGJIE_HOME`。
- wasm（`f_view_wasm`，WSL cjcj 0.0.9）：`source /home/running/cjcj-0.0.9/wasm/cangjie/envsetup.sh`，`CANGJIE_STDX_STATIC_PATH=/home/running/cjcj-0.0.9/stdx-wasm/wasm32_js_cjnative/static/stdx`，`cd f_view_wasm && cjpm build --target wasm32-js`，产物 `target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm`。
- Apple（macOS/iOS/watchOS）：`shim/*.m`/`WatchHost.swift` 与 `Platform{MacOS,IOS,WatchOS}.cj` 需在目标机 Xcode 工具链构建接入；watchOS 使用 `--cfg "fview_watchos = 1"`。本机仅纯映射与垫片剪贴板测试代码，未编译。

## 限制

- Linux 无 XIM 输入法；X11 剪贴板只处理 UTF8_STRING/TARGETS，非 UTF-8 文本由应用经 `charset4cj` 自行转码。
- 无障碍桥：Linux 写 `_FOUNTAIN_A11Y_TREE`/`_FOUNTAIN_A11Y_ANNOUNCE` X11 属性，并尽力连接 AT-SPI D-Bus 桥导出对象与播报信号（见下节）；Windows 调用 `NotifyWinEvent`（`EVENT_OBJECT_REORDER`/`EVENT_OBJECT_NAMECHANGE`）；Apple 垫片调用 NSAccessibility/UIAccessibility（未在目标机编译）；Android/Harmony 仍为内存记录；`supportsNativeAnnounce()` 标明是否接入本机通知。
- HarmonyOS 已在本机鸿蒙 PC 完成实机运行（4/4 单测 + 控件总览三态渲染截图见 `f_gui_showcase_app/doc/harmony-pc/`）；原生窗口依赖 ArkTS XComponent 宿主，当前无头路径记录最近呈现帧供截图/诊断；Android/wasm/Apple 运行时验收由用户在目标机/浏览器执行。


### Linux AT-SPI D-Bus 桥（add-gui-final-boundaries）

- `AtspiBridge`（Linux/gnu）：`libdbus-1.so.3` 动态绑定；连接会话总线后调用 `org.a11y.Bus.GetAddress` 获取无障碍总线并 `dbus_bus_register`（无该服务或失败时回退会话总线）；向 `org.a11y.atspi.Registry` 发送 `org.a11y.atspi.Socket.Embed`（失败不致命，`embeddedToRegistry()`/`usingAccessibilityBus()` 可查），成功时 `embedded` 为 true。
- 导出根对象 `/org/a11y/atspi/accessible/root`，语义节点路径 `/org/a11y/atspi/accessible/root/<索引>`；`updateSemantics(nodes)` 重建节点快照。由 `pump(timeoutMs)` 经 `dbus_connection_read_write` + `dbus_connection_pop_message` 拉取并分发方法调用（无 C 回调）：`org.freedesktop.DBus.Properties.Get/GetAll/Set`（Name/Description/ChildCount/Role/Interfaces/States）、`org.a11y.atspi.Accessible`（GetChildAtIndex/GetChildren/GetName/GetParent/GetRole/GetRoleName/GetState/GetInterfaces/GetAttributes/GetChildCount/GetDescription）、`org.a11y.atspi.Component.GetExtents`（四边整数边界）、`org.freedesktop.DBus.Peer.Ping`、`org.freedesktop.DBus.Introspectable.Introspect`。
- `announce(text)` 在已连接时发送 `org.a11y.atspi.Event.Object` 的 `Announcement` 信号（字符串负载）；`supportsNativeAnnounce()` 在 Linux 仍为 true。
- `NativePlatformDriver` 在 X11 初始化后尽力创建并连接桥：`updateSemantics` 同步节点、`announce` 转发播报、`pollEvents` 每次以 `pump(0)` 非阻塞分发、`dispose` 关闭；失败时保持 X11 属性桥（`_FOUNTAIN_A11Y_TREE`/`_FOUNTAIN_A11Y_ANNOUNCE`）回退。
- 测试 `AtspiBridgeTest`（WSL，`dbus-run-session -- cjpm test`）：用 `gdbus` 经桥的同一总线（`connectionAddress()` 为空用 `--session`，否则 `--address`）协议级验证上述方法与属性，`dbus-monitor` 捕获 `Announcement` 信号与文本；`f_view` Linux 13/13 通过。真实桌面 AT-SPI 客户端（orca/accerciser）联调仍由用户在带桌面会话的机器上验收。
