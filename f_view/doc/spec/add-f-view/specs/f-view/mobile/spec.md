# Spec Delta: f-view/mobile

## Purpose

定义 `f_view` 中 Android、HarmonyOS、macOS、iOS 与 watchOS 五个平台驱动的功能代码与测试用例契约：各自实现 `PlatformDriver` 的窗口/表面呈现、事件桥接、度量与字体注入，并交付纯映射单测与驱动用例；其中 Android 与 HarmonyOS 在 WSL Ubuntu-24.04 用 cjcj 0.0.9 编译验证（测试运行由用户在目标机执行），macOS、iOS、watchOS 仅交付功能代码与测试用例（不本机编译，由用户在 Apple 机器验证）。

## ADDED Requirements

### Requirement: Android ANativeWindow 驱动与 JNI 事件桥
系统 SHALL 提供 Android `NativePlatformDriver`：通过 `ANativeWindow_fromSurface`/`ANativeWindow_setBuffersGeometry`/`ANativeWindow_lock`/`ANativeWindow_unlockAndPost` 以 RGBA_8888 呈现 `PresentFrame`；通过 JNI 导出函数与 handler id 表接收 Java/ArkUI 侧触摸（ACTION_DOWN/MOVE/UP/CANCEL）、按键、窗口尺寸、焦点与安全区/键盘 inset 事件并转为 `PlatformEvent`；`prepareText` 从宿主提供的字体字节表注册字形；`dispose` 释放窗口引用并注销处理器；`PlatformInfo` 按宿主能力设置 `supportsIme`/`supportsTouch`/`supportsClipboard`。

#### Scenario: Android 触摸事件桥
- **WHEN** Java 层通过 JNI 导出的指针入口投递 (120, 80) 的 DOWN/UP
- **THEN** 驱动事件队列按序产出 `PointerDown`/`PointerUp` 物理像素事件

#### Scenario: Android 表面呈现
- **WHEN** 驱动收到 400×300 的 `PresentFrame`
- **THEN** 驱动锁定窗口缓冲并按 RGBA_8888 写入后提交，尺寸与帧一致

#### Scenario: Android 释放
- **WHEN** 调用 `dispose()` 两次
- **THEN** 窗口引用释放一次且二次调用无异常，后续呈现不再访问表面

### Requirement: HarmonyOS XComponent/NAPI 驱动
系统 SHALL 提供 HarmonyOS `NativePlatformDriver`：通过 NAPI 模块注册导出入口与 handler id 表，使用 `OHNativeWindow`（XComponent Surface 生命周期回调）提交 RGBA 位图；将触摸/鼠标/焦点/按键/hover 事件转为 `PlatformEvent`；提供 surface 创建/变更/销毁回调注册；`prepareText` 注入随包字体；能力位反映 ArkTS 宿主声明。

#### Scenario: HarmonyOS 表面生命周期
- **WHEN** 宿主创建、改变尺寸并销毁 XComponent surface
- **THEN** 驱动相应绑定/更新度量并推送 `MetricsChanged`，销毁后不再呈现且后续重绑可恢复

#### Scenario: HarmonyOS 输入事件
- **WHEN** 宿主通过 NAPI 导出入口投递触摸按下与抬起
- **THEN** 驱动队列产出对应 `PointerDown`/`PointerUp` 事件且坐标保持物理像素

### Requirement: Android/HarmonyOS WSL cjcj 编译验证
系统 SHALL 在 WSL Ubuntu-24.04 用 cjcj `linux-x64-android` 编译 Android 驱动与测试文件、用 cjcj `linux-x64-ohos` 编译 HarmonyOS 驱动与测试文件，两次编译 MUST 退出码为 0 并记录命令、退出码与产物；设备运行测试由用户后续在目标机执行。

#### Scenario: Android WSL cjcj 编译
- **WHEN** 在 WSL Ubuntu-24.04 以 cjcj `linux-x64-android` 编译 Android 驱动与测试文件
- **THEN** 编译命令退出码为 0 并产出目标产物（设备运行由用户后续执行）

#### Scenario: HarmonyOS WSL cjcj 编译
- **WHEN** 在 WSL Ubuntu-24.04 以 cjcj `linux-x64-ohos` 编译 HarmonyOS 驱动与测试文件
- **THEN** 编译命令退出码为 0 并产出目标产物（设备运行由用户后续执行）

### Requirement: macOS AppKit 驱动与薄垫片
系统 SHALL 提供 macOS `NativePlatformDriver`：通过少量 Objective-C 薄垫片（`NSApplication`/`NSWindow`/`NSView` 的 `drawRect:` 呈现位图）完成窗口与上屏；`NSEvent`（鼠标移动/按下/抬起/滚轮/键盘/修饰键/窗口关闭/尺寸变化/焦点）映射为 `PlatformEvent`；`metrics()` 使用内容区尺寸与 `backingScaleFactor` 作为 dpr；`prepareText` 读取字体并注册；Cangjie 侧只负责事件映射、消息队列与 `PlatformDriver` 语义。

#### Scenario: macOS 窗口与呈现
- **WHEN** 创建驱动并执行首帧
- **THEN** 垫片创建窗口并调用视图呈现接口把位图画到视图，`metrics()` 给出内容尺寸与 dpr

#### Scenario: macOS 事件映射
- **WHEN** 收到 NSEvent 的鼠标按下/抬起与 `⌘`/`Shift` 修饰键
- **THEN** 产出对应 `PointerDown`/`PointerUp` 事件且修饰键与平台一致

### Requirement: iOS UIKit 驱动与安全区
系统 SHALL 提供 iOS `NativePlatformDriver`：通过 Objective-C 薄垫片（`UIWindow`/`UIView`/`UIImage` 或 `CALayer` 上屏）呈现位图；`UITouch`/`UIKey`/手势事件映射到 `PlatformEvent`；`metrics()` 使用视图像素尺寸、`contentScaleFactor` 作为 dpr、`safeAreaInsets` 作为安全区（vp）、`UIContentSizeCategory` 映射 fontScale；`dispose` 清理视图与观察者。

#### Scenario: iOS 安全区度量
- **WHEN** 宿主视图报告 safeAreaInsets 与 scale=3.0
- **THEN** `metrics()` 的 dpr 为 3.0 且安全区与宿主报告一致

#### Scenario: iOS 触摸映射
- **WHEN** 收到手指按下/移动/抬起
- **THEN** 驱动产出对应物理像素坐标的指针事件

### Requirement: watchOS 独立目标驱动与薄桥
系统 SHALL 在条件编译分支 `@When[fview_watchos == "1"]`（watchOS 构建以 `--cfg "fview_watchos = 1"` 启用）与独立 WatchOS SDK 目标下提供 `NativePlatformDriver`：通过 Swift/Objective-C 薄桥以 `WKInterfaceImage` 或 SwiftUI `Image` 呈现 RGBA 位图；将触控手势与 Digital Crown 事件映射为 `PlatformEvent`（至少指针/滚轮/关闭）；`metrics()` 返回手表屏幕像素尺寸、dpr、fontScale 与安全区；能力位按手表实际可用项设置（`supportsClipboard=false` 等）并对不可用能力提供降级；不得复用 iOS UIKit 驱动。

#### Scenario: watchOS 位图呈现
- **WHEN** 驱动收到 `PresentFrame`
- **THEN** 薄桥把位图转换为宿主可显示图像并更新，屏幕尺寸与度量一致

#### Scenario: watchOS Digital Crown
- **WHEN** 收到 Digital Crown 旋转事件
- **THEN** 驱动产出带增量的 `Wheel` 事件；不可用能力位按降级报告

### Requirement: 移动/Apple 平台测试用例与 WSL cjcj 编译
系统 SHALL 为 Android、HarmonyOS、macOS、iOS、watchOS 各提供测试文件：纯映射（键码/触摸/尺寸/安全区/能力位/事件桥）单测与驱动功能用例（安装到对应目标后可编译运行）；Android 与 HarmonyOS 的驱动与测试文件 MUST 在 WSL Ubuntu-24.04 分别用 cjcj `linux-x64-android` 与 `linux-x64-ohos` 编译通过并记录命令/退出码/产物；macOS、iOS、watchOS 仅交付代码与测试用例（不本机编译）；README MUST 标注已在 WSL 编译验证与未在本机运行/验证的平台范围，并给出各平台构建与测试命令及宿主薄垫片/桥的集成说明；工具链与编译失败时 MUST 如实记录日志，不伪造通过。

#### Scenario: 测试文件齐全
- **WHEN** 检查五个平台目录与测试文件
- **THEN** 每个平台均含驱动实现与对应测试用例，测试覆盖核心映射与生命周期

#### Scenario: Android/HarmonyOS WSL 编译验证
- **WHEN** 在 WSL Ubuntu-24.04 用 cjcj 编译 Android 与 HarmonyOS 驱动及测试文件
- **THEN** 两次编译退出码为 0、产物与命令记录存档

#### Scenario: 未验证声明
- **WHEN** 阅读 README 与交付说明
- **THEN** 明确列出已在本机验证（Linux/Windows 实机测试；Android/HarmonyOS 在 WSL 用 cjcj 编译）与未验证（Android/HarmonyOS 设备运行、macOS/iOS/watchOS 编译运行，含 watchOS 工具链）范围及目标机验证步骤
