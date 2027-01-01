# Spec Delta: f-view-core/platform

## Purpose

定义 `f_view_core` 的平台驱动切口：平台无关的窗口度量、能力描述、事件轮询、帧呈现、文本准备与时钟接口，以及确定性可注入的假平台实现，使原生平台与 wasm 端实现同一套契约。

## ADDED Requirements

### Requirement: 平台驱动接口
系统 SHALL 定义 `PlatformDriver` 接口，至少包含：能力描述 `describe(): PlatformInfo`、度量读取 `initialMetrics()` / `metrics()`、文本准备 `prepareText(engine: TextEngine)`、事件轮询 `pollEvents(timeoutMs: Int64): Array<PlatformEvent>`、帧呈现 `present(frame: PresentFrame)`、唤醒 `wakeup()`、单调时间 `nowMs(): Int64`、释放 `dispose()`；轮询 MUST 在给定超时内返回（无事件可返回空数组），不得永久阻塞核心；驱动实现不得假设核心在多线程下调用。

#### Scenario: 最小驱动加载与首帧呈现
- **WHEN** 使用实现完整的驱动创建会话并执行首帧
- **THEN** 核心先调用 `prepareText` 准备文本引擎，再读取度量，最终调用 `present` 一次并携带正确尺寸的位图

#### Scenario: 轮询超时有界返回
- **WHEN** 驱动无事件可返回且 `pollEvents(timeoutMs)` 被调用
- **THEN** 调用在超时后返回空数组，不阻塞会话

#### Scenario: 释放驱动
- **WHEN** 会话被释放或外部调用驱动 `dispose`
- **THEN** 释放可重复调用且不抛出异常，后续呈现不再发生

### Requirement: 平台能力描述与窗口度量
系统 SHALL 定义 `PlatformInfo`（平台名、是否支持 IME、剪贴板、多窗口、指针等能力位）与 `WindowMetrics`（物理宽高像素、dpr、fontScale、安全区 `Insets`、是否减少透明效果/动态效果）；`widthPx`、`heightPx`、`dpr`、`fontScale` MUST 为正，非法度量 MUST 抛出 `UiException(InvalidArgument)`；会话 MUST 在驱动度量变化后重新读取 `metrics()` 并基于最新度量驱动布局与位图尺寸。

#### Scenario: 度量合法性
- **WHEN** 构造宽高或 dpr/fontScale 非正的 `WindowMetrics`
- **THEN** 抛出 `UiException(InvalidArgument)`

#### Scenario: 度量变更生效
- **WHEN** 驱动把窗口从 400×300 改为 800×600 并上报 `MetricsChanged`
- **THEN** 会话按新物理尺寸重建或调整位图、按新逻辑尺寸布局并重新呈现

### Requirement: 文本准备由平台注入
系统 SHALL 通过 `PlatformDriver.prepareText(engine)` 把字体加载与注册留给平台实现（核心不读文件系统、不依赖 `std.fs`）；准备完成后会话创建的 `UiApp` MUST 使用该引擎进行文本测量与字形绘制；平台未注册字体时 MUST 表现为 `f_ui` 的缺失字体回退与诊断而非崩溃。

#### Scenario: 平台注册字体
- **WHEN** 驱动的 `prepareText` 向引擎登记了 "Sans" 族
- **THEN** 会话中默认字族的文本正常测量并绘制，不产生缺失字体诊断

#### Scenario: 未注册字体回退
- **WHEN** 驱动的 `prepareText` 不注册任何字体
- **THEN** 会话仍可首帧呈现，文本使用占位高度且 `UiStats` 中出现缺失字体诊断

### Requirement: 假平台驱动
系统 SHALL 提供 `FakePlatformDriver` 作为测试替身：支持注入 `PlatformEvent`、设置/变更 `WindowMetrics` 并可选上报 `MetricsChanged`、记录 `present` 的帧列表与帧序号、统计 `wakeup` 次数、提供可控 `nowMs` 与可选的 `prepareText` 回调；记录数据 MUST 可供测试读取以断言呈现次数、位图内容与事件消费顺序。

#### Scenario: 注入事件与记录呈现
- **WHEN** 测试向假驱动注入按下/抬起事件并驱动会话帧
- **THEN** 事件按注入顺序被消费，假驱动记录的呈现帧数按需增加且最后一帧包含当前视图位图

#### Scenario: 度量变更可编排
- **WHEN** 测试调用假驱动的度量更新接口并上报变更
- **THEN** 会话在下一次帧中读取新度量并按新尺寸呈现，测试可读取更新后的度量快照

#### Scenario: 不呈现时不记录帧
- **WHEN** 无事件且无布局/绘制变化的会话帧执行
- **THEN** 假驱动的呈现记录与帧序号不增加
