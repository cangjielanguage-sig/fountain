# verify-add-f-view

## 结论

`add-f-view` 平台层按 OpenSpec 流程完成实现与验证，可归档。Linux/Windows 实机测试与基准通过，Android 交叉编译与测试编译通过，wasm 原生测试与 cjcj 编译通过，Apple 三端代码与测试用例齐全；HarmonyOS 已安装官方 nightly SDK/STDX 并完成编译尝试，因缺 OHOS sysroot（链接所需 `crtn.o`/`crti.o`/`libc`/`libm`）未通过，已如实记录为阻塞。

## 验证证据

| 项 | 结果 |
| --- | --- |
| 工具链 | WSL cjcj 0.0.9（android/ohos/wasm + stdx-wasm）sha256 校验安装；Windows cjcj 0.0.9 + stdx + UCRT `libwinpthread-1.dll`；记录于 `doc/toolchain-0.0.9.md` |
| 架构决策 | 实测 cjpm source-sets 带 `organization` 缺陷（最小复现 `study/cjpm-source-set-org-repro`），经用户确认改为普通单包 + `@When[...]` 条件编译；watchOS 用 `cfg.toml` 默认值 + `--cfg` |
| Linux X11（WSL 实跑） | 10/10：映射、ABI 偏移、真实窗口创建/呈现/事件循环/唤醒、字体注入、端到端点击、性能基准、平台服务（X11 CLIPBOARD 选择协议双驱动跨窗口往返回归） |
| Windows Win32（本机实跑） | 8/8：映射、`@C` 结构、wndProc、`StretchDIBits`、消息循环、真实窗口冒烟与基准、真实剪贴板往返与 `WM_IME_*`/imm32 映射 |
| Android | 官方 nightly SDK `1.3.0-alpha.20270101001009` + STDX android-aarch64 + NDK r27d：`cjpm build --target aarch64-linux-android` 退出码 0，`cjpm test --target aarch64-linux-android --no-run` 退出码 0；设备运行待用户 |
| HarmonyOS | 官方 nightly OHOS SDK/STDX 安装到 `/home/running/cangjie-nightly/<V>/{ohos-sdk,ohos-stdx}`；`cjpm build --target aarch64-linux-ohos` 编译通过、`ld.lld` 缺 sysroot 失败；源码与测试用例齐全 |
| Apple | macOS/iOS/watchOS 驱动、`shim/{MacosAppKit.m,IosUIKit.m,WatchHost.swift}`（含剪贴板桥）与 `Apple_test.cj` 齐全；仅代码+测试，目标机编译 |
| wasm（`f_view_wasm`） | 原生 `cjpm test` 4/4；cjcj 0.0.9 `wasm32-js` 编译成功（约 2.2MB）；浏览器验收待用户 |
| 回归 | `f_view_core` 19/19、`f_ui` 78/78、`f_font` 24/24、`f_gfx` 47/47 |
| 文档/技能 | `f_view`/`f_view_wasm` 强 README 中英完整（工具链、命令、服务矩阵、限制）；根 README 中英登记两模块；技能 `designing-and-building-gui` 1.6.0 经 `quick_validate.py` 与 `release_engine.py` 校验通过 |
| OpenSpec | `openspec validate add-f-view --strict` 通过 |

## 偏差与延后

- HarmonyOS 编译：已安装官方 SDK/STDX，但需 HarmonyOS NDK sysroot（OpenHarmony 公共 SDK 约 2.6GB）才能链接；源码与测试用例已齐全，README 标注未编译。
- `wasm_adapter/WasmJsHost.cj` 为按 cjcj FFI 约定的模板，未纳入常规 cjpm 编译；实际导出名以 `.wasm-js-exports` 为准。
- Apple 三端与 Android/wasm 运行时验收由用户在目标机/浏览器执行，文档已注明。
- 平台服务细化（Linux X11 跨应用 CLIPBOARD、f_ui 浮层模态等）由 `add-f-ui-refinement` 记录与验证。
