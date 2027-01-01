# Spec Delta: f-view/services

## Purpose

定义 `f_view_core` 与平台层（`f_view`、`f_view_wasm`）的输入法（IME）与系统剪贴板服务契约：可选接口、事件种类、各平台实现与无能力平台的降级、跨平台测试口径。

## ADDED Requirements

### Requirement: 核心服务接口与 IME 事件
系统 SHALL 在 `f_view_core` 定义可选接口 `PlatformClipboard`（`readBytes(): Option<Array<Byte>>`、`writeBytes(bytes: Array<Byte>): Bool`，以及默认 UTF-8 的 `readText()`/`writeText(text)` 便捷方法）与 `PlatformIme`（`startIme(cursorRect: Rect)`、`updateImeCursor(cursorRect: Rect)`、`stopIme()`），并允许 `PlatformDriver` 实现方可选实现；`PlatformEventKind` MUST 新增 `ImePreedit`、`ImeCommit`、`ImeCancel` 及对应 `PlatformEvent` 工厂与字段（预编辑文本/提交文本/光标长度），不破坏既有事件与 `PlatformDriver` 方法签名。

#### Scenario: 事件兼容
- **WHEN** 既有平台驱动仅实现原 `PlatformDriver` 方法
- **THEN** 旧事件归一化、队列与 `ViewSession` 行为不变，服务探测返回 None

#### Scenario: IME 事件归一化
- **WHEN** 驱动入队 `ImePreedit("ni", 2)` 与 `ImeCommit("你")`
- **THEN** `ViewSession` 将预编辑交给当前聚焦编辑控件且不写入模型，提交后写入并清空预编辑

### Requirement: 平台剪贴板与 IME 实现矩阵
系统 SHALL 按平台实现服务：Linux X11 通过 CLIPBOARD 选择读写并支持基础 IME（XIM 可用时）或降级事件；Windows 通过剪贴板 API 与 `WM_IME_*` 消息；macOS/iOS 经薄垫片调用 NSPasteboard/UIPasteboard 与 IME 宿主；watchOS 剪贴板能力为 false；Android/HarmonyOS 经宿主桥导出入口与能力位；wasm 经 JS 胶水使用隐藏输入 composition 事件与 Clipboard API/回退。不可用能力 MUST 通过 `PlatformInfo` 能力位与 `None/false` 返回安全降级。

#### Scenario: Windows IME 提交
- **WHEN** Win32 驱动收到 `WM_IME_COMPOSITION` 与提交结果
- **THEN** 驱动产出对应 `ImePreedit`/`ImeCommit` 事件，编辑控件写入提交文本

#### Scenario: watchOS 剪贴板降级
- **WHEN** watchOS 驱动被查询剪贴板能力
- **THEN** `PlatformInfo.supportsClipboard == false`，复制/粘贴安全失败并计数

#### Scenario: wasm 组合输入
- **WHEN** 浏览器 JS 胶水在隐藏输入框收到 `compositionupdate`/`compositionend`
- **THEN** 胶水编码为预编辑与提交入口调用，Cangjie 侧产出 IME 事件，预编辑期间模型不变

### Requirement: 平台服务验证口径
系统 SHALL 为服务契约提供纯测试与平台冒烟：`f_view_core`/`f_ui` 用假驱动/内存剪贴板测试全流程；Linux（WSL X11）与 Windows 本机运行真实剪贴板往返及编辑控件测试；Android 在 WSL 用官方 nightly SDK/STDX/NDK 交叉编译驱动与测试（设备运行由用户）；wasm 原生逻辑测试 + cjcj `wasm32-js` 编译；Apple 三端仅代码与测试用例；无法实测的平台 MUST 如实标注并以纯映射/假宿主测试覆盖。

#### Scenario: 剪贴板往返与字符集
- **WHEN** 在支持剪贴板的平台写入 "hello" 后读取，并以 GBK 字节写入再按 GBK 读取
- **THEN** 默认 UTF-8 与显式 GBK 均往返一致；Linux/Windows 有实跑冒烟记录，其他平台标注编译/未验证范围

#### Scenario: 克隆编辑控件回归
- **WHEN** 通过 TextField 复制→粘贴测试运行于 Linux 与 Windows
- **THEN** 两端均通过且 `f_view_core`/`f_ui`/`f_view`/`f_view_wasm` 既有测试无回归
