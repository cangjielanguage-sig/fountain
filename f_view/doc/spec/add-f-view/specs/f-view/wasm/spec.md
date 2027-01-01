# Spec Delta: f-view/wasm

## Purpose

定义独立模块 `f_view_wasm`（cjcj `wasm32-js` + JS 胶水）的契约：以普通包实现 `f_view_core` 的 `PlatformDriver`，浏览器 Canvas 上屏、DOM 事件归一化与 rAF 合并、handler id 表与导出入口、字体内嵌注入；在 WSL Ubuntu-24.04 用 cjcj `linux-x64-wasm` 与 `stdx-0.0.9-wasm` 完成功能开发、测试用例开发与编译，并交付功能代码与测试用例。

## ADDED Requirements

### Requirement: 独立包与 cjcj 构建配置
系统 SHALL 将 wasm 端实现为独立模块 `f_view_wasm`（普通 cjpm 包，不启用实验性 source-sets，`cjc-version = "1.3.0"`、版本 `1.3.2036`、依赖 `f_view_core` 及必要的 `f_ui`/`f_gfx` 类型），提供 cjcj `wasm32-js` 构建说明与 `js/` 手写胶水模板；模块 MUST 不依赖 `std.fs`/`std.net`/`std.reflect`/线程/`std.time`。系统 SHALL 在 WSL Ubuntu-24.04 从 cjcj `v0.0.9` 发布页安装 `linux-x64-wasm` 与 `stdx-0.0.9-wasm`（独立目录，不覆盖原生 cjc/cjpm），在 WSL 用 cjcj 编译 `f_view_wasm` 的 `wasm32-js` 产物成功并记录编译命令、退出码、stdx 路径与产物大小。

#### Scenario: wasm 模块清单
- **WHEN** 检查 `f_view_wasm`
- **THEN** 存在普通 cjpm 包配置、`src/`、`js/` 胶水与中英 README（含 cjcj 构建命令与限制）

#### Scenario: WSL cjcj wasm 编译
- **WHEN** 在 WSL Ubuntu-24.04 用 cjcj `linux-x64-wasm` 与 `stdx-0.0.9-wasm` 编译 `f_view_wasm` 到 `wasm32-js` 目标
- **THEN** 编译命令退出码为 0 并产出 wasm 产物，命令/退出码/产物大小记录到交付说明

#### Scenario: 无平台 IO 依赖
- **WHEN** 检索 `f_view_wasm` 源码导入
- **THEN** 不引用文件系统、网络、反射、线程或系统时钟 API

### Requirement: WASM 平台驱动与 Canvas 呈现
系统 SHALL 提供 `WasmPlatformDriver` 实现 `PlatformDriver`：`present(frame)` 通过导出入口把位图 RGBA 字节指针/尺寸交给 JS 胶水并调用 Canvas 2D `putImageData`（或等价像素写入）上屏；`metrics()` 返回宿主注入的 CSS 像素/物理像素尺寸、`devicePixelRatio`、`fontScale`、安全区（默认 0）与无障碍开关；`wakeup()` 调用 JS 调度下一帧 rAF；`nowMs()` 通过导入的 JS 时钟读取单调毫秒；`prepareText` 接收随包/按需字体字节并注册到引擎。

#### Scenario: 位图呈现接口
- **WHEN** 驱动收到 400×300 `PresentFrame`
- **THEN** 调用 JS 呈现入口的参数包含正确宽高与 RGBA 字节数据引用，胶水按帧写入 Canvas

#### Scenario: 度量与 DPR
- **WHEN** 宿主注入 800×600 物理像素、dpr=2.0 的度量
- **THEN** 驱动 `metrics()` 返回宽度 800、高度 600、dpr 2.0，会话按逻辑 400×300 布局

#### Scenario: 字体注入
- **WHEN** 宿主提供随包字体字节并调用 `prepareText`
- **THEN** 字体登记进 `TextEngine`，文本可正常测量绘制

### Requirement: DOM 事件桥与高频事件合并
系统 SHALL 定义 JS 胶水与 Cangjie 侧的 handler id 表契约：JS 侧把 DOM pointer/mouse/wheel/keyboard/resize/focus/close 事件按 `PlatformEvent` 字段编码（键名、修饰键、物理像素坐标、滚轮增量）调用导出的事件入口；高频 `pointermove`、`wheel`、`resize` MUST 在 JS 侧按 rAF/时间窗口合并为最新状态再送入；Cangjie 侧按 handler id 查表入队，提供纯函数编码/解码便于单测；通过 `wakeup` 或 rAF 回调驱动 `ViewSession.frame()`。

#### Scenario: DOM 指针与键盘编码
- **WHEN** JS 胶水产生指针按下/抬起（物理坐标）与 `Space`/`Tab`/方向键键盘事件
- **THEN** 编码后的 `PlatformEvent` 字段与坐标正确，键名可由 `normalizeKey` 映射为 `f_ui` 键名

#### Scenario: rAF 合并
- **WHEN** 单帧内 JS 侧出现大量 pointermove 与 resize 事件
- **THEN** 合并后只送入最新的移动/尺寸事件，事件队列不无限增长

#### Scenario: 焦点与关闭
- **WHEN** 页面失焦或关闭
- **THEN** 编码为 `FocusChanged(false)` 或 `CloseRequested`，会话按契约处理

### Requirement: wasm 测试用例与限制说明
系统 SHALL 提供 `f_view_wasm` 的功能代码与测试用例：纯编码/解码、handler id 表注册与调用、事件合并策略、驱动度量/呈现参数记录、`ViewSession` 与假宿主胶水联调（用内存胶水替身模拟 JS 导出/导入，不依赖浏览器）；在 WSL Ubuntu-24.04 运行原生逻辑测试（`cjpm test`）并记录结果，同时用 cjcj 编译测试/模块对应的 wasm 目标（以 cjcj 支持的范围为准并记录命令与产物）；README MUST 说明 cjcj 工具链安装（`linux-x64-wasm` 与 `stdx-0.0.9-wasm`）、编译、JS 胶水集成、字体随包、CSP（`wasm-unsafe-eval`）与「未在本机浏览器验证」范围。

#### Scenario: 内存胶水替身联调
- **WHEN** 测试用内存胶水替身注入 DOM 事件并驱动会话首帧
- **THEN** 呈现调用记录包含正确位图尺寸与帧序号，事件被派发到 `UiApp`

#### Scenario: 事件合并单测
- **WHEN** 测试向合并器注入连续 pointermove 与多次 resize
- **THEN** 输出仅保留最新状态，计数符合预期

#### Scenario: 原生逻辑测试与 cjcj 编译并存
- **WHEN** 在 WSL 运行 `f_view_wasm` 的原生逻辑测试并用 cjcj 编译 wasm 目标
- **THEN** 逻辑测试通过、cjcj 编译退出码为 0，两类结果分别记录

#### Scenario: 未在浏览器验证的声明
- **WHEN** 阅读 `f_view_wasm/README.md`
- **THEN** 明确列出 WSL cjcj 编译命令与工具链、胶水接口、字体/CSP 约束，以及未在本机浏览器实测的说明与浏览器验收步骤
