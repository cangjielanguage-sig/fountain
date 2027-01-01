# Spec Delta: f-view/windows

## Purpose

定义 `f_view` 的 Windows Win32 平台驱动契约：窗口类与窗口过程、DIB 位图呈现、消息到 `PlatformEvent` 的映射、客户区尺寸与 DPI 度量、消息等待与 `WM_APP` 唤醒、字体注入，以及 Windows 本机 `cjpm test` 可执行的真实窗口冒烟。

## ADDED Requirements

### Requirement: Win32 窗口类与窗口过程
系统 SHALL 提供 `NativePlatformDriver`（Win32）实现 `PlatformDriver`：创建时注册窗口类（`RegisterClassExW`）、创建窗口（`CreateWindowExW`）、显示并更新（`ShowWindow`/`UpdateWindow`）；窗口过程 MUST 通过 `@C func` 与静态处理器表将消息路由到对应驱动实例并在处理后调用 `DefWindowProcW`；`dispose` MUST 销毁窗口并注销窗口类，可重复调用；`NOTIFYICONDATA`/额外窗口等非本期能力不实现。

#### Scenario: 窗口创建与销毁
- **WHEN** 在 Windows 桌面会话中创建驱动并连续调用 `dispose()` 两次
- **THEN** 窗口被创建并在首次释放时销毁，第二次释放无异常

#### Scenario: 窗口过程路由
- **WHEN** 系统向已注册窗口投递尺寸/绘制/键盘消息
- **THEN** 对应驱动的窗口过程被调用并产生对应 `PlatformEvent` 或完成绘制处理

### Requirement: Win32 位图呈现与 DPI 度量
系统 SHALL 在 `present(frame)` 通过 `StretchDIBits`（或等价 DIB 呈现路径）把 32 位顶向下位图绘制到窗口客户区并刷新；`metrics()` MUST 返回客户区像素尺寸（`GetClientRect`）、基于系统/窗口 DPI 的 dpr（`GetDpiForWindow`，不可用时回退 96 DPI=1.0）、fontScale=1.0、零安全区与默认无障碍开关；窗口尺寸/DPI 变化后 MUST 更新度量并推送 `MetricsChanged`；`nowMs` 返回单调毫秒。

#### Scenario: 首帧呈现与客户区尺寸
- **WHEN** 创建 400×300 客户区驱动并执行首帧
- **THEN** 位图成功绘制到窗口，`metrics()` 客户区宽高为 400×300

#### Scenario: 尺寸变化通知
- **WHEN** 窗口收到 `WM_SIZE` 且客户区变为 640×480
- **THEN** 驱动更新度量并产生 `MetricsChanged` 事件

### Requirement: Win32 消息映射与键名
系统 SHALL 把 `WM_MOUSEMOVE`、`WM_LBUTTONDOWN`/`WM_LBUTTONUP`（及右键可选）、`WM_MOUSEWHEEL`、`WM_KEYDOWN`/`WM_KEYUP`、`WM_CHAR`、`WM_SETFOCUS`/`WM_KILLFOCUS`、`WM_CLOSE`、`WM_PAINT`（必要时）转换为 `PlatformEvent`：指针坐标为客户区物理像素，滚轮增量取自 `wParam` 高字，虚拟键码（VK_RETURN/VK_TAB/VK_BACK/VK_ESCAPE/方向键/VK_SPACE/字母数字）映射为标准键名，Shift/Ctrl/Alt 修饰键反映在事件上；映射函数 MUST 可独立单测。

#### Scenario: 指针与滚轮映射
- **WHEN** 收到客户区坐标 (120, 80) 的移动与左键按下/抬起，以及滚轮 +120 增量
- **THEN** 产生对应坐标与按钮的指针事件，以及增量约 +120 的 `Wheel` 事件

#### Scenario: 虚拟键映射
- **WHEN** 收到 VK_RETURN、VK_TAB、VK_BACK、VK_ESCAPE、方向键、VK_SPACE 与字母键消息
- **THEN** 事件键名分别为 Enter、Tab、Backspace、Escape、Arrow*、Space 与对应字母/字符

#### Scenario: 关闭与焦点
- **WHEN** 收到 `WM_CLOSE` 或 `WM_KILLFOCUS`
- **THEN** 分别产生 `CloseRequested` 与 `FocusChanged(false)`

### Requirement: Win32 消息循环、唤醒与字体注入
系统 SHALL 在 `pollEvents(timeoutMs)` 使用 `PeekMessageW`/`MsgWaitForMultipleObjects` 或等价有界等待抽取并派发消息：`timeoutMs <= 0` 立即返回，无消息时在超时内返回空数组；`wakeup()` MUST 通过 `PostMessageW(WM_APP…)` 等方式使等待尽快返回并转为无副作用的唤醒处理；`prepareText(engine)` MUST 读取配置字体文件并注册到 `TextEngine`。

#### Scenario: 超时与唤醒
- **WHEN** 无消息时调用 `pollEvents(0)` 与 `pollEvents(50)`，以及阻塞期间调用 `wakeup()`
- **THEN** 分别为立即返回空数组、在约 50 ms 内返回空数组、被唤醒后尽快返回

#### Scenario: 字体注入
- **WHEN** 驱动配置有效字体路径并调用 `prepareText`
- **THEN** 字体族登记进引擎；无效路径不崩溃并报告错误

### Requirement: Windows 冒烟测试
系统 SHALL 提供纯映射单测与真实窗口冒烟用例：在 Windows 桌面会话创建驱动与会话、执行首帧呈现、派发关闭请求并验证释放；无法创建桌面窗口（无交互桌面/会话）时冒烟 MUST 跳过并说明原因。

#### Scenario: Windows 真实窗口首帧冒烟
- **WHEN** 在 Windows 桌面会话运行 `cjpm test`
- **THEN** 窗口创建成功、首帧完成呈现、关闭请求后会话关闭并释放

#### Scenario: 非交互会话跳过
- **WHEN** Windows 测试运行在无法显示窗口的会话中
- **THEN** 冒烟用例跳过并输出原因，纯映射用例照常通过
