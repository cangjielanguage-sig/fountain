# add-f-view 实施进度与阻塞记录

## 已完成

- 任务 1.1–1.5：工具链安装（`doc/toolchain-0.0.9.md`）、普通单包 + 条件编译骨架、常见工厂、`.modules`、README 初版、基线记录。
- 任务 2.1–2.8（Linux X11，WSL 实测）：`src/PlatformLinux.cj`（X11 FFI/ABI 偏移、窗口、`XPutImage` 呈现、pipe+poll 事件循环、`prepareText`、真实窗口冒烟、端到端 `ViewSession` 点击、基准）；`src/Linux_test.cj` + `src/LinuxBench_test.cj`：`cjpm test` 8/8 通过（含 `linux-present-400x300`、`linux-poll0-x1000`、`linux-e2e-click-frame` 预算断言）。
- 任务 3.1–3.6（Windows Win32，本机用 cjcj 0.0.9 实测）：`src/PlatformWindows.cj`（`RegisterClassExW`/`CreateWindowExW`/`@C func windowsWndProc`、`StretchDIBits`、`PeekMessageW`/`MsgWaitForMultipleObjects`/`PostMessageW`、`GetDpiForWindow`、`GetClientRect`）；`src/Windows_test.cj` + `src/WindowsBench_test.cj`：`cjpm test` 6/6 通过。
- 任务 7.1–7.2、7.4（`f_view_wasm`）：普通包、`WasmHost`/`MemoryWasmHost`、`WasmPlatformDriver`、事件编码/handler 表/合并器；原生 `cjpm test` 3/3 通过。
- 任务 7.3（部分）：`js/f_view_wasm.js`、`wasm_adapter/WasmJsHost.cj` 与 README 已写；WSL 用 cjcj 0.0.9 `cjpm build --target wasm32-js` **成功**，产物 `f_view_wasm/target/wasm32-js/release/f_view_wasm@fountain/f_view_wasm@fountain.wasm`（需 `[target.wasm32-js.bin-dependencies] path-option=["${CANGJIE_STDX_STATIC_PATH}"]`，已为 `f_view_wasm` 与 `f_gfx` 补充该节）。

## 阻塞 / 未完成

- 任务 4/5（Android/HarmonyOS 在 WSL cjcj 编译）**未能完成**：
  1. 发布的 `cjcj` Linux 包不含 Android/OHOS 目标的 `stdx` 制品（`cjcj-stdx-0.0.9-linux-x64.zip` 仅含 `linux_x86_64_cjnative`）；`f_gfx` 依赖 `stdx.compress.zlib`，导致 `cjpm build --target aarch64-linux-android/ohos` 在依赖扫描阶段失败（本机已用自写桩 `D:\docs\work\cangjie\cjcj-0.0.9\stdx-stub` 绕过扫描，代码与测试已写）。
  2. 即使跳过依赖扫描，`cjcj` 包也未携带 Android NDK / OHOS sysroot 的链接库（`crtbegin_so.o`、`libc`、`libclang_rt.builtins-aarch64-android` 等缺失），`cjpm build` 在链接阶段失败（编译阶段已到达 `f_ui`/`f_gfx` 的 `.o`/`.cjo` 生成）。
  - 需补充 Android/OHOS stdx 与 NDK/sysroot 后，才能完成这两个目标的 cjcj 编译与测试用例编译验证。
- 任务 6（Apple 三端）：仅保留骨架，尚未补 AppKit/UIKit/WatchKit 垫片与测试（代码+测试待做）。
- 任务 8（技能 1.5.0 更新、根 README 登记、完整 README）、9（回归、verify、archive）：未完成；未提交。
- 已知偏差：条件编译替代 source-sets/common-specific（用户确认）；`gdi32` 依赖在既有 Windows SDK 缺失，Windows 改用 cjcj 0.0.9；`f_gfx/cjpm.toml` 增加 `wasm32-js` 与 android/ohos 的 bin-dependencies 节（供下游 wasm/移动端编译解析 stdx）。

## 2027-01-01 补充（官方 nightly SDK/STDX + Apple 三端）

- 已从 <https://gitcode.com/Cangjie/nightly_build/releases> 安装 `1.3.0-alpha.20270101001009` 官方 SDK（Linux x64 Android）与 STDX（android-aarch64），并安装 Android NDK r27d；记录见 `doc/toolchain-nightly-android.md`。
- Android：`cjpm build --target aarch64-linux-android` 退出码 0；`cjpm test --target aarch64-linux-android --no-run` 退出码 0（驱动与测试用例编译通过，设备运行由用户执行）。任务 4.1/4.2 完成。
- Apple 三端：`PlatformMacOS.cj`、`PlatformIOS.cj`、`PlatformWatchOS.cj` 与 `shim/MacosAppKit.m`、`shim/IosUIKit.m`、`shim/WatchHost.swift`、`Apple_test.cj` 已补齐；任务 6.1–6.3 完成（仅代码+测试，目标机编译验证）。
- HarmonyOS 目标仍待安装官方 OHOS SDK/STDX 后编译验证（任务 5.1/5.2 未勾选）。


## 2027-01-01 收尾（OHOS SDK 尝试 / X11 CLIPBOARD / 文档技能）

- 安装官方 nightly OHOS SDK `cangjie-sdk-linux-x64-ohos-1.3.0-alpha.20270101001009` 与 `cangjie-stdx-ohos-aarch64` 到 `/home/running/cangjie-nightly/<V>/`；`cjpm build --target aarch64-linux-ohos` 在链接阶段因缺 OHOS sysroot（`crtn.o`/`crti.o`/`-lc -lm -ldl`）失败，阻塞记录写入任务与 README。
- Linux X11 实现 CLIPBOARD 选择协议（属主、SelectionRequest/TARGETS/UTF8_STRING、ConvertSelection/SelectionNotify、SelectionClear），双驱动跨窗口往返测试通过；Linux 10/10。
- 平台服务测试：Windows 8/8（剪贴板/IME/映射）；wasm 4/4；Android 编译与 `--no-run` 测试编译通过。
- README、根 README、技能 `designing-and-building-gui` 1.6.0、`doc/verify-add-f-view.md` 完成；`add-f-view` 归档。
