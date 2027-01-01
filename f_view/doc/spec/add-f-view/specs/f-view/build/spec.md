# Spec Delta: f-view/build

## Purpose

定义 `f_view` 模块的构建组织与工具链/验证矩阵：模块为普通单包 `fountain::f_view`（保留 `organization = "fountain"`），平台区分改用条件编译 `@When[...]`（因实测 cjpm 多平台 source-sets 在带 `organization` 的模块上存在公共源集 cjo 路径与自定义 feature 命名缺陷，最小复现见 `D:\docs\work\cangjie\study\cjpm-source-set-org-repro`），并按 cjcj 0.0.9 工具链安装方案约定 Linux/Windows 实机测试与 Android/HarmonyOS/wasm 的 WSL cjcj 编译验证。

## ADDED Requirements

### Requirement: cjcj 0.0.9 工具链安装
系统 SHALL 按 <https://github.com/cjcj-dev/cjcj/releases/tag/v0.0.9> 的发布资产准备工具链：在 WSL Ubuntu-24.04 安装 `linux-x64-android`、`linux-x64-ohos`、`linux-x64-wasm` 与 `stdx-0.0.9-wasm`；在 Windows 安装 `cjcj-0.0.9-windows-x64.zip` 与 `cjcj-stdx-0.0.9-windows-x64.zip`；安装 MUST 使用独立目录且不覆盖既有原生 cjc/cjpm，版本、路径与构建命令 MUST 记录到交付说明。

#### Scenario: WSL cjcj 安装
- **WHEN** 检查 WSL Ubuntu-24.04 的工具链目录
- **THEN** 存在 `linux-x64-android`、`linux-x64-ohos`、`linux-x64-wasm` 与 `stdx-0.0.9-wasm` 解压内容及记录的命令输出，且未覆盖原生 cjc/cjpm

#### Scenario: Windows cjcj 安装
- **WHEN** 检查 Windows 的工具链目录
- **THEN** 存在 `cjcj-0.0.9-windows-x64.zip` 与 `cjcj-stdx-0.0.9-windows-x64.zip` 解压内容及可执行文件路径/版本输出；`cjpm.exe` 缺失运行库依赖的补齐方式与 Windows 构建可用性记录在案

### Requirement: 开发与验证矩阵
系统 SHALL 按平台执行验证矩阵：Linux 在 WSL Ubuntu-24.04 完成开发与 `cjpm test` 实机测试；Windows 在本机 Windows 完成开发与 `cjpm test` 实机测试；Android/HarmonyOS 在 WSL 用 cjcj 完成功能开发、测试用例开发与编译；wasm 在 WSL 用 cjcj（`wasm32-js` + `stdx-0.0.9-wasm`）完成功能开发、测试用例开发与编译；macOS/iOS/watchOS 仅交付功能代码与测试用例，由目标机编译运行。任一平台编译失败时 MUST 保存命令、退出码与完整日志并如实报告，不伪造通过。

#### Scenario: 验证矩阵执行
- **WHEN** 交付各平台目标
- **THEN** Linux/Windows 有实跑测试记录，Android/HarmonyOS/wasm 有 WSL cjcj 编译记录，Apple 三端源码与用例齐全

#### Scenario: 编译失败如实记录
- **WHEN** 任一平台目标编译失败
- **THEN** 保存命令、退出码与完整错误日志，按工作流报告阻塞，不伪造编译通过

### Requirement: 普通单包约束
系统 SHALL 将 `f_view` 保持为普通单包：`[package] name = "f_view"`、`organization = "fountain"`、`src-dir = ""`，不配置 `[profile] experimental`、`[[feature]]` 与 `[[source-set]]`。

#### Scenario: 不启用实验性多平台 source-sets
- **WHEN** 检查 `f_view/cjpm.toml`
- **THEN** 无 `experimental`、`[[feature]]`、`[[source-set]]` 配置，且包名为 `fountain::f_view`

### Requirement: 条件编译平台映射
系统 SHALL 在 `src/Platform<平台>.cj` 中以 `@When[...]` 标注 import 与声明选择平台实现，条件映射 MUST 为：Linux `os == "Linux" && env == "gnu"`、Windows `os == "Windows"`、Android `os == "Linux" && env == "android"`、HarmonyOS `os == "Linux" && env == "ohos"`、macOS `os == "macOS"`、iOS `os == "iOS" && fview_watchos == "0"`、watchOS `fview_watchos == "1"`；`@When` 不得嵌套、不得标注 `package`；`src/cfg.toml` MUST 提供默认 `fview_watchos = "0"`，watchOS 构建通过 `--cfg "fview_watchos = 1"` 覆盖。

#### Scenario: Linux 只编译 Linux 条件声明
- **WHEN** 在 Linux 目标（`os == "Linux" && env == "gnu"`）执行 `cjpm build` / `cjpm test`
- **THEN** 仅激活 Linux 条件分支的 `NativePlatformDriver`/FFI/映射声明，Windows/移动/Apple 条件分支不参与编译

#### Scenario: Windows 只编译 Windows 条件声明
- **WHEN** 在 Windows 目标（`os == "Windows"`）执行 `cjpm build` / `cjpm test`
- **THEN** 仅激活 Windows 条件分支，Linux/移动/Apple 条件分支不参与编译

#### Scenario: watchOS 自定义条件
- **WHEN** 使用 `--cfg "fview_watchos = 1"`（或等价目标编译选项）构建 watchOS 目标
- **THEN** 仅激活 watchOS 条件分支；默认构建使用 `src/cfg.toml` 的 `fview_watchos = "0"` 选中 iOS 分支

### Requirement: 共享 API 与驱动工厂
系统 SHALL 在 `src/PlatformOptions.cj` 定义共享类型 `NativeOptions`（标题/初始客户区物理尺寸/字体路径与内嵌字体字节）与唯一公开入口 `createPlatformDriver(options!: NativeOptions): PlatformDriver`（默认参数 `NativeOptions()`），各平台文件在对应 `@When` 条件下提供 `createNativePlatformDriver(options)` 与 `NativePlatformDriver` 实现；门面 MUST 返回当前目标平台驱动且类型可赋给 `PlatformDriver`，可复用会话/事件/队列逻辑 MUST 留在 `f_view_core`，`f_view` 不得修改 `f_view_core` 公开契约。

#### Scenario: 通过统一入口创建驱动
- **WHEN** 调用 `createPlatformDriver(options: NativeOptions(...))`
- **THEN** 返回当前平台对应的 `PlatformDriver` 实现，类型可赋给 `PlatformDriver`

#### Scenario: 共享声明不依赖平台
- **WHEN** 检查 `src/PlatformOptions.cj`
- **THEN** 仅含平台无关的共享类型与门面委托，不出现平台专属 FFI、条件编译或头文件路径

### Requirement: 平台链接选项与薄垫片挂接
系统 SHALL 为各平台目标配置所需链接选项（Linux `-lX11`；Windows `-luser32 -lgdi32`；Apple/Android/HarmonyOS 各自框架/库在对应目标配置或文档说明），macOS/iOS/watchOS 的 Objective-C/Swift 薄垫片 MUST 以最小入口只负责宿主对象与回调桥，不实现业务逻辑；垫片源码放在模块内并随平台条件编译/FFI 配置声明。

#### Scenario: Linux 链接 X11
- **WHEN** 在 Linux 目标构建 `f_view`
- **THEN** 链接选项包含 X11 库，FFI 符号可解析并生成动态库

#### Scenario: Windows 链接 user32/gdi32
- **WHEN** 在 Windows 目标构建 `f_view`
- **THEN** 链接选项包含 `user32` 与 `gdi32`，Win32 FFI 符号可解析

#### Scenario: Apple 垫片最小化
- **WHEN** 检查 macOS/iOS/watchOS 垫片文件
- **THEN** 垫片仅提供窗口/视图/事件/位图呈现的薄桥（并由 Cangjie 侧驱动调用），不含布局、事件归一化或业务逻辑

### Requirement: 平台交付矩阵与测试入口
系统 SHALL 按验证矩阵交付并测试：Linux 与 Windows 执行实机构建、测试与基准；Android 与 HarmonyOS MUST 交付功能代码与测试用例并在 WSL 用 cjcj `linux-x64-android`/`linux-x64-ohos` 编译通过（测试运行由用户目标机执行）；wasm（`f_view_wasm`）MUST 交付功能代码与测试用例，在 WSL 运行原生内存宿主测试并用 cjcj `linux-x64-wasm` 编译通过（浏览器验收由用户执行）；macOS、iOS、watchOS 仅交付功能代码与测试用例（目标机编译运行）；README 中英 MUST 给出各平台构建/测试命令、已验证与未验证边界与非目标；无显示/无对应 SDK/目标不可达时测试 MUST 显式跳过或报告不可用原因而非伪造通过。

#### Scenario: Linux/Windows 实机验证
- **WHEN** 在 Linux（WSL `:0`）与 Windows 上运行 `f_view` 测试
- **THEN** 纯映射测试与真实窗口冒烟测试均执行并给出结果；无显示时显示相关用例跳过并说明原因

#### Scenario: Android/HarmonyOS/wasm 编译验证
- **WHEN** 交付 Android、HarmonyOS 或 wasm 目标
- **THEN** WSL 存在对应 cjcj 编译命令、退出码与产物记录（编译成功），测试用例齐全，README 标注设备/浏览器运行未在本机执行及目标机测试步骤

#### Scenario: Apple 仅交付代码与用例
- **WHEN** 交付 macOS/iOS/watchOS 目标
- **THEN** 对应平台源码与测试用例齐全，README 标注「未在本机编译运行」及目标机验证步骤
