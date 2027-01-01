# Spec Delta: f-view/linux

## Purpose

定义 `f_view` 的 Linux X11 平台驱动契约：打开与销毁窗口、位图呈现、X11 事件到 `f_view_core` 事件的映射、尺寸与基础 DPI 度量、有界轮询与唤醒、字体加载注入，以及可在本机 `:0` 显示下执行的真实窗口冒烟。

## ADDED Requirements

### Requirement: X11 窗口生命周期
系统 SHALL 提供 `NativePlatformDriver`（X11）实现 `PlatformDriver`：创建时 `XOpenDisplay`、注册并创建窗口（`XCreateSimpleWindow` 或等价）、设置标题与 `WM_DELETE_WINDOW` 协议、选择指针/按键/尺寸/曝光/焦点事件掩码并映射窗口；`dispose` MUST 销毁窗口、关闭显示与唤醒管道，可重复调用；`XOpenDisplay` 失败时 MUST 抛出可判别错误（`UiException`）且不崩溃。

#### Scenario: 打开与关闭窗口
- **WHEN** 有可用 X 显示时创建驱动并调用 `dispose()` 两次
- **THEN** 窗口被创建并在首次释放时销毁，第二次释放无异常

#### Scenario: 无显示环境
- **WHEN** `DISPLAY` 不可用或连接失败
- **THEN** 创建驱动抛出可读错误；显示相关测试跳过并报告原因，不崩溃

### Requirement: X11 位图呈现与度量
系统 SHALL 在 `present(frame)` 把 `PresentFrame` 位图以 32 位像素格式通过 X11 图像请求（`XPutImage`/共享内存 PutImage）提交到窗口并按需刷新；驱动 `initialMetrics`/`metrics` MUST 返回窗口客户区物理尺寸、至少为 1.0 的 dpr、fontScale=1.0、零安全区与默认无障碍开关；窗口尺寸变化 MUST 更新度量并通过 `MetricsChanged` 事件通知会话；`nowMs` 返回单调毫秒。

#### Scenario: 首帧呈现尺寸
- **WHEN** 会话以初始 400×300 窗口创建驱动并执行首帧
- **THEN** 驱动成功提交一张 400×300 位图到窗口，`metrics()` 返回宽度 400、高度 300

#### Scenario: 窗口尺寸变化
- **WHEN** 窗口被调整为 640×480
- **THEN** 驱动的 `metrics()` 返回新尺寸并产生 `MetricsChanged` 事件

#### Scenario: 单调时钟
- **WHEN** 连续读取 `nowMs()`
- **THEN** 返回非负且单调不减的毫秒值

### Requirement: X11 事件映射与键名
系统 SHALL 把 X11 指针移动/按键按下/抬起/离开、滚轮（按键 4/5 或等价）、键盘按下/抬起（`KeySym` 映射为标准键名：Enter/Tab/Backspace/Escape/方向键/Space/字符键）、窗口关闭（`WM_DELETE_WINDOW`）、曝光（映射为 `RedrawRequested`）与焦点进出转换为 `PlatformEvent` 并携带物理像素坐标与修饰键；映射函数 MUST 可独立单测；键名映射表覆盖至少上述标准键。

#### Scenario: 指针与按键映射
- **WHEN** 收到指针坐标 (120, 80) 的移动与左键按下/抬起事件
- **THEN** 队列中出现坐标 (120, 80) 的 `PointerMove`/`PointerDown`/`PointerUp` 事件

#### Scenario: 键盘映射
- **WHEN** 收到 Enter、Tab、Backspace、Escape、方向键、Space 与普通字符键的按键事件
- **THEN** 键名分别为 Enter、Tab、Backspace、Escape、Arrow*、Space 与对应字符，且 Shift/Ctrl/Alt 修饰键正确置位

#### Scenario: 关闭与曝光
- **WHEN** 收到 `WM_DELETE_WINDOW` 或曝光事件
- **THEN** 分别产成 `CloseRequested` 与 `RedrawRequested`

### Requirement: X11 轮询、唤醒与字体注入
系统 SHALL 在 `pollEvents(timeoutMs)` 以有界等待（X 连接 fd + 唤醒管道 `select`/`poll` 或等价机制）读取事件：`timeoutMs <= 0` 立即返回，无事件时在超时内返回空数组；`wakeup()` MUST 使阻塞中的轮询尽快返回（self-pipe 或等价）；`prepareText(engine)` MUST 从驱动配置的字体路径读取字体字节并注册到给定 `TextEngine`（I/O 仅在平台驱动内，不进核心）。

#### Scenario: 超时不阻塞
- **WHEN** 无事件时调用 `pollEvents(0)` 与 `pollEvents(50)`
- **THEN** 前者立即返回空数组，后者在约 50 ms 内返回空数组

#### Scenario: 唤醒打断等待
- **WHEN** 另一线程在 `pollEvents(500)` 阻塞期间调用 `wakeup()`
- **THEN** 轮询在远小于 500 ms 内返回

#### Scenario: 字体注入
- **WHEN** 驱动配置了有效字体路径并调用 `prepareText(engine)`
- **THEN** 引擎中登记对应字体族，后续会话文本可正常测量绘制；路径不存在时不崩溃并报告错误

### Requirement: Linux 冒烟测试
系统 SHALL 提供纯映射单测（键名、指针坐标、修饰键、事件转换）与真实窗口冒烟用例：在 `DISPLAY` 可用时创建驱动与会话、执行首帧呈现、注入关闭请求并验证驱动释放与窗口关闭；无 `DISPLAY` 时冒烟用例 MUST 跳过并输出原因，不伪造通过。

#### Scenario: 真实窗口首帧冒烟
- **WHEN** 在可用 X 显示上运行 Linux 冒烟
- **THEN** 窗口创建成功、会话首帧返回 Presented、关闭请求后会话关闭并释放

#### Scenario: 无显示跳过
- **WHEN** 在无可用 X 显示环境运行测试
- **THEN** 显示相关用例声明跳过并给出原因，其他纯映射用例照常通过
