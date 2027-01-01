# Spec Delta: f-view/performance

## Purpose

定义 `f_view` 平台驱动在 Linux X11 与 Windows Win32 实机路径上的性能预算与验收口径，以及 Android/HarmonyOS/wasm/Apple 的编译与交付门禁；确保驱动薄层不成为帧循环瓶颈。

## ADDED Requirements

### Requirement: 平台呈现开销预算
在 Linux（WSL `:0` X11）与 Windows（桌面会话）上，使用真实平台驱动呈现 400×300 的 `PresentFrame` 位图 SHALL 满足连续 20 次呈现的中位数 ≤ 3 ms（仅驱动 `present` 调用，不含 `UiApp` 渲染与业务逻辑）；`snapshot`/DIB 拷贝与系统上屏调用计入该预算。

#### Scenario: Linux present 预算
- **WHEN** 在可用 X 显示上创建窗口驱动并对 400×300 位图连续调用 `present` 取中位数
- **THEN** 中位数不超过 3 ms 且断言通过

#### Scenario: Windows present 预算
- **WHEN** 在 Windows 桌面会话创建窗口驱动并对 400×300 位图连续调用 `present` 取中位数
- **THEN** 中位数不超过 3 ms 且断言通过

### Requirement: 平台轮询与唤醒开销
在 Linux 与 Windows 实机上，无事件时 `pollEvents(0)` 连续调用 1,000 次 SHALL 满足总耗时中位数 ≤ 10 ms（每次 ≤ 10 µs 取平均口径：批量 1,000 次 ≤ 10 ms）；`wakeup()` 后阻塞中的 `pollEvents` 应在 100 ms 内返回。

#### Scenario: 无事件轮询批量预算
- **WHEN** 驱动窗口空闲时连续调用 1,000 次 `pollEvents(0)` 取批量中位数
- **THEN** 批量总耗时不超过 10 ms，且每次返回空数组

#### Scenario: 唤醒延迟
- **WHEN** 另一线程在 `pollEvents(500)` 阻塞期间调用 `wakeup()`
- **THEN** 轮询在 100 ms 内返回

### Requirement: 平台端到端交互帧预算
在 Linux 与 Windows 实机上，对固定 400×300 约 50 控件的视图（无自定义字体，使用缺失字体占位）通过真实驱动完成一次「注入/模拟按钮点击 → `ViewSession.frame` → 渲染 → `present`」端到端交互帧 SHALL 满足中位数 ≤ 16 ms，且点击回调执行一次、驱动收到一次呈现。

#### Scenario: Linux 端到端交互帧
- **WHEN** 通过 X11 事件注入或窗口消息注入按钮位置按下+抬起并驱动一帧取中位数
- **THEN** 中位数不超过 16 ms、回调执行一次、呈现一次

#### Scenario: Windows 端到端交互帧
- **WHEN** 通过 Win32 消息注入按钮位置按下+抬起并驱动一帧取中位数
- **THEN** 中位数不超过 16 ms、回调执行一次、呈现一次

### Requirement: 基准口径
性能基准 MUST 在 `-O2` 单线程 headless/实窗口下运行，使用固定视图与固定位图尺寸；每项至少 1 次预热、5 次采样（批量轮询为 5 批），报告名称、预算、中位数、P95 与通过标记，非 `-O2` 构建标记为非门禁。

#### Scenario: 报告字段与非门禁
- **WHEN** 运行 Linux/Windows 基准
- **THEN** 每项输出名称、预算、中位数、P95、样本数、门禁与通过标记；非门禁结果明确标记

### Requirement: 双平台与回归门禁
Linux（WSL 实测）与 Windows（本机实测）的 `f_view` 测试与基准 MUST 全绿，`f_view_core`/`f_ui`/`f_gfx`/`f_font` 既有测试 MUST 不回归。

#### Scenario: 双平台与回归门禁
- **WHEN** 完成实现准备合入
- **THEN** Linux 与 Windows 的 `f_view` 测试/基准通过，且 `f_view_core`/`f_ui`/`f_gfx`/`f_font` 测试无回归

### Requirement: Android/HarmonyOS/wasm 交付门禁
Android 与 HarmonyOS MUST 以「功能代码 + 测试用例齐全 + WSL cjcj `linux-x64-android`/`linux-x64-ohos` 编译成功」为交付门禁；wasm MUST 以「功能代码 + 测试用例齐全 + WSL 原生内存宿主测试通过 + WSL cjcj `linux-x64-wasm`（`wasm32-js`、`stdx-0.0.9-wasm`）编译成功」为交付门禁；设备/浏览器运行由用户后续执行且 README 注明未验证。

#### Scenario: Android/HarmonyOS/wasm 交付门禁
- **WHEN** 交付 Android、HarmonyOS 或 wasm 目标
- **THEN** 源码与测试用例齐全、WSL cjcj 编译成功并记录命令/退出码/产物（wasm 另有原生逻辑测试通过记录），设备/浏览器运行未验证项如实标注

### Requirement: Apple 交付门禁
macOS/iOS/watchOS MUST 以「功能代码 + 测试用例齐全 + 构建配置与 README 说明完整」为交付门禁（不设本机编译/运行预算），未编译运行项如实标注。

#### Scenario: Apple 交付门禁
- **WHEN** 交付 macOS/iOS/watchOS 目标
- **THEN** 源码与测试用例齐全、构建配置与 README 说明完整，未编译运行项如实标注
