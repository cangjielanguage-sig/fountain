# CJMP、CJGUI、仓翠、仓绘的跨平台与平台支持核查

- 日期：2026-12-23
- 口径：区分「目标/可构建平台」「官方 README 声明的平台」与「已实测/可交付状态」；三者不能混为一谈。

## 结论摘要

四者都声称跨平台，但路线不同：CJMP 是移动/鸿蒙三端（Android、HarmonyOS、iOS）；CJGUI、仓翠 CUI、仓绘 CangHui 是桌面 GUI 框架（Windows / macOS / Linux），其中 CJGUI 与仓绘有鸿蒙/移动适配或迁移工作，CUI 仅桌面。当前只有 CJMP 在移动/鸿蒙三端有正式平台目标与工具链；桌面三家里没有一家已在 Windows、macOS、Linux 三端同时成熟交付：CJGUI 以 macOS 为参考完全达成，CUI 以 Windows 完整验证为主，CangHui 以 macOS 桌面为当前唯一「可用」平台。

## 分项目情况

### CJMP（Cangjie MultiPlatform）：跨平台，目标是 Android / HarmonyOS / iOS

- 官方 CJMP Tools 文档：`CJMP Tools 是专为 CJMP 开发者设计的命令行工具，支持 Windows 和 macOS，主要用于 HarmonyOS、Android 和 iOS 应用的开发工作`。
- 应用目标平台（Docs）：
  - Android：APK/AAB，arm64，API 26，NDK 27.2.12479018，JDK 17（可兼容 JDK 8 legacy）。
  - HarmonyOS：HAP/HAR，工具链支持真机签名与模拟器。
  - iOS：App/IPA、Framework，arm64 与 arm64-simulator；iOS 模拟器与签名仅支持 macOS。
- Engine README 的构建目标：`android: arm64/arm/x86_64`、`ios: arm64/arm64-simulator`、`ohos_keels: arm64`。
- 宿主：Windows、macOS（不支持 Linux 作为 CJMP Tools 宿主；Windows/macOS 只是开发宿主，不是桌面应用目标）。
- 结论：移动/鸿蒙端跨平台；不是桌面 Windows/Linux/macOS 应用框架。

### CJGUI：跨平台桌面框架，macOS 为主，其余平台处于不同迁移/验证阶段

官方 README「平台矩阵与当前进展」：
- macOS（Apple Silicon）：参考主平台，AppKit + Metal；2026-12-06 首版有条件封版收口，实测最充分。
- Windows：共享核心迁移中；已有独立预览包、双窗连续编辑、部分预设菜单与系统 IME 验证，成熟度低于 macOS。
- Linux（X11）：已跑通窗口、组透明度隔离合成、普通负载（启动约 0.3s、静置 0 重绘）等；Wayland、物理 GPU、读屏与 IME 待验。
- HarmonyOS：复用仓颉共享核心，推进原生接入与真机验证中，未宣布完成。
- Android / iOS：当前 `main` 的 README 未列，仓库树也没有 `android/`、`ios/` 平台目录；2026-12 的公开文章称 Android（Vulkan）已跑通、五端覆盖，但这不属于当前主仓 README/平台目录可核验的声明，应视为未列入主仓或分支成果。
- 结论：跨平台设计成立；当前可核验的交付平台只有 macOS，Windows/Linux 部分验证，HarmonyOS 进行中。

### 仓翠 CUI（CangjieGUI / CUI）：跨平台桌面，Windows / macOS / Linux

- README：跨平台、自渲染、声明式桌面 GUI 框架；开发环境写 `Windows/Mac/Linux`，依赖 CangjieSDL（SDL3 栈）。
- 内部架构文档（2026-09）明确：`Windows 完整验证；macOS/Linux 尚待实机资格验证`；API/条件编译面向 Windows/macOS/Linux，但完整自动测试、真实窗口、性能、UIA 与干净交付证据来自 Windows x86_64；macOS/Linux 的字体、输入法、无障碍、窗口与 GPU 仍需各自实机基线。
- 平台目录只有 `platform/windows`（UIA C++ 桥）等 Windows 专项；无 Android/HarmonyOS/iOS 运行时支持。
- 结论：目标平台是桌面三端（Windows / macOS / Linux），当前成熟度以 Windows 为主；不是移动端框架。

### 仓绘 CangHui：源码层平台中立，当前仅 macOS 桌面「可用」

最新上游 GitHub `Celading/CangHui` 0.18.0 的 README 平台状态表（刻意保守）：
- macOS 桌面：可用（构建、框架/SDL/CLI 全量测试、Gallery、确定性截图在本机通过）。
- iOS：仅 native-surface 适配器已证明（模拟器与真机覆盖静态包 bootstrap、UIKit `CAMetalLayer`、生命周期、安全区、触摸、`CADisplayLink`、detach/reattach、Metal clear pass）；完整场景渲染、IME、无障碍与产品应用验收未完成。
- HarmonyOS / HarmonyPC：仅提供 XComponent 宿主入口与被版本化 C ABI / `HarmonyXComponentScene3DHost` 生命周期桥；ArkTS/HAP 宿主、像素、签名、独立设备验收由消费者负责。
- Windows / Linux：仅 `cuic` 有 bootstrap/doctor/构建代码路径；仓库不声称已主机级验证。
- Android：仅 native-surface bootstrap（Activity + SurfaceView→JNI→ANativeWindow，arm64-v8a 与 x86_64 可构建）；仓颉 Android SDK、渲染器桥、输入/IME、APK 打包与真机运行证明仍未完成。
- 另：GitCode `CjKu/CangHui` 镜像停在 0.9.2，README 写开发环境 Windows/Mac/Linux，移动端只证明公共布局、不构成平台运行声明；当前上游平台状态以上述 0.18.0 为准。
- 结论：架构面向多平台，但正式可交付/已验证只有 macOS 桌面；Windows/Linux 与移动/鸿蒙均是代码路径或适配器阶段。

## 横向对照

| 项目 | 是否跨平台 | 目标平台 | 已实测/可交付状态 | 明确不覆盖 |
|---|---|---|---|---|
| CJMP | 是（移动+鸿蒙） | Android、HarmonyOS、iOS；宿主 Windows/macOS | 官方 SDK/工具链提供三端构建、设备调试与测试支持 | 桌面 Windows/macOS/Linux 应用；Linux 宿主 |
| CJGUI | 是（桌面为主） | macOS、Windows、Linux(X11)、HarmonyOS；Android/iOS 未列入主仓 | macOS 首版达成；Windows 预览；Linux X11 部分验证；HarmonyOS 进行中 | 成熟的多平台同时交付；Android/iOS 主仓支持 |
| 仓翠 CUI | 是（桌面） | Windows、macOS、Linux | Windows 完整验证；macOS/Linux 待实机资格验证 | Android、HarmonyOS、iOS |
| 仓绘 CangHui | 设计上跨平台 | 桌面 macOS/Windows/Linux；移动 iOS/HarmonyOS/Android 适配 | 仅 macOS 桌面可用；其余为适配器/native-surface 或代码路径 | 完整移动/鸿蒙运行、Windows/Linux 已验证运行时 |

## 对选型的含义

- 若需要 **Android + HarmonyOS + iOS**：官方三端目标只有 CJMP；但 CJMP 的 Engine 是 C++ 实现主导（不是纯仓颉），且不提供桌面端。
- 若需要 **桌面 Windows/macOS/Linux**：CJGUI、CUI、CangHui 都面向桌面；当前没有一家三端都已成熟交付。CJGUI 的 macOS 最成熟且架构上最接近纯仓颉自绘；CUI 的 Windows 验证最完整但依赖 SDL3；CangHui 的移动/多平台多数还是适配器阶段。
- 若还要求 **HarmonyOS 全场景**：CJGUI 仍在真机验证中，CangHui 只有 XComponent 入口，CUI 不覆盖；三者都不能按成熟支持计。

## 参考来源

1. https://github.com/aiulms/cjgui README「平台矩阵与当前进展」
2. https://github.com/SunriseSummer/CangjieGUI README 与 `.dev/docs/cui-architecture-deep-dive.md`
3. https://github.com/Celading/CangHui README / README.zh-CN.md「平台状态」（0.18.0）
4. https://gitcode.com/CjKu/CangHui README（0.9.2 镜像）
5. https://gitcode.com/CJMP/Docs `zh-cn/1.develop-guide/1.app-dev/1.quick-start/start-overview.md`、`start-tools.md`、`project-structure.md`
6. https://gitcode.com/CJMP/Engine README「编译构建」
7. 腾讯云开发者社区文章《安卓也跑通了！仓颉纯原生 2D/3D UI 框架 CJGUI 打通五端》(2026-12-18)
