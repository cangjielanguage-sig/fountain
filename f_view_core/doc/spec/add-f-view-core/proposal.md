# Proposal: 新增平台无关视图核心 `f_view_core`

## Why

`f_ui` 已能 headless 构建界面并输出绘制场景与位图，但还没有一台「把平台事件送进来、把帧送出去」的宿主驱动器：窗口尺寸、DPI、安全区、窗口焦点、关闭请求等平台事实无人同步到 `UiApp`，平台事件也没有统一的归一化/合并队列，真实平台（`f_view` Linux/Windows/macOS/iOS/watchOS/Android/HarmonyOS 与独立 wasm 端 `f_view_wasm`）将各自重复实现同一套事件循环与呈现骨架。

阶段 3 先落共享层 `f_view_core`：它是纯仓颉、wasm 也可编译的平台无关模块，定义平台驱动切口（`PlatformDriver`）、事件模型与归一化、输入队列合并、`ViewSession` 帧驱动与呈现节流、DPR/安全区/视口同步、假平台测试替身。`f_view`（原生七端，common/specific + source-sets）与 `f_view_wasm`（cjcj）只实现 `PlatformDriver` 的薄平台部分，共用本模块的事件闭环（§8.3）、线程约束（§8.4）与承载/能力接缝（§8.6）。

同时为 `f_ui` 补一个小的附加 API `UiApp.setEnvironment(...)`：平台上报 DPI/字体缩放/安全区/无障碍开关变化时，运行中更新布局环境并重排重绘，保持节点身份、焦点与语义稳定（不重建 `UiApp`）。

## What Changes

- 新增模块 `f_view_core`（`cjc-version = "1.3.0"`、`version = "1.3.2036"`、`output-type = "dynamic"`、`--dy-std -O2`），仅依赖 `f_ui`（以及通过 `f_ui` 传递的 `f_gfx`/`f_font` 类型）；不依赖 `std.fs` / `std.net` / `std.reflect` / 线程 / `ThreadLocal`，保持 wasm（cjcj）可编译子集。
- **平台切口（`platform`）**：`PlatformDriver` 接口（`describe` / `initialMetrics` / `metrics` / `prepareText` / `pollEvents(timeoutMs)` / `present(PresentFrame)` / `wakeup` / `nowMs` / `dispose`）、`PlatformInfo`（平台名与能力描述）、`WindowMetrics`（物理像素尺寸、dpr、fontScale、安全区、减少透明/动态效果）、`PresentFrame`（位图 + 帧序号）。假平台 `FakePlatformDriver`：注入事件、设置/变更度量、记录呈现帧、可控时钟与 `wakeup` 计数，供无窗口测试。
- **事件模型与归一化（`events`）**：`PlatformEvent`（`PointerMove` / `PointerDown` / `PointerUp` / `PointerLeave` / `Wheel` / `KeyDown` / `KeyUp` / `MetricsChanged` / `FocusChanged` / `RedrawRequested` / `CloseRequested`）与工厂；`normalizePointer(event, dpr)` 把物理像素换算为逻辑 vp 并映射到 `f_ui` `PointerEvent`；`normalizeKey(event)` 把平台键名规范化为 `f_ui` 键名（`Space` → `" "` 等）；`InputQueue` 保序排队、对连续 `PointerMove` 合并为最新位置、容量上限与丢弃/合并计数。
- **会话与事件循环（`session`）**：`ViewSession` 持有 `UiApp`、驱动、输入队列、度量快照与复用位图；`frame(timeoutMs)` 顺序执行「poll 事件 → 归一化入队 → 处理度量/焦点/关闭/重绘 → 派发事件到 `UiApp` → `app.frame()` → 仅当 paint 变化（或首次/尺寸变化）时清空并渲染位图 → `driver.present(...)`」；无事件无脏时不渲染不呈现；`run(maxIterations!, timeoutMs!)` 驱动循环直到关闭或达迭代上限；`requestFrame` / `wake` / `stop` / `stats` / `dispose`；`SessionStats` 记录帧数、呈现次数、跳过次数、输入/丢弃/合并计数、帧序号与阶段耗时。度量变更事件触发 `UiApp.setEnvironment` 更新 dpr/fontScale/安全区/无障碍开关与视口尺寸并重建/复用位图。
- **`f_ui` 附加 API**：`UiApp.setEnvironment(dpr!, fontScale!, safeArea!, reduceTransparency!, reduceMotion!)` 与 `UiApp.environment(): UiEnv`；运行期更新布局环境、使布局与绘制失效（清空节点缓存的文本布局与 `TextRun`）、保持节点身份/焦点/语义 id 稳定；非法值抛 `UiException(InvalidArgument)`；对 `f_ui` 既有行为与测试无回归（新增规格 delta `f-ui/runtime`）。
- **性能预算**：`-O2` 单线程 headless：10,000 个指针移动事件归一化+队列合并 ≤ 2 ms；1,000 次空转空闲会话帧 ≤ 3 ms 且零呈现；400×300 小界面的点击→呈现交互帧 ≤ 8 ms。
- **文档与配套**：`f_view_core/README.md` 与 `README_en.md`、根 `README.md` / `README_en.md` 登记、`.modules` 追加 `f_view_core`、`f_view_core/doc/spec/add-f-view-core/` 规格副本；技能 `skills/designing-and-building-gui` 升至 1.4.0（补充 `f_view_core` 宿主会话/事件归一化/呈现节流与平台接入说明）。`f_ui` README 同步 `setEnvironment`。

**本期不做**：具体平台窗口/输入/上屏（`f_view` / `f_view_wasm` 及平台薄垫片）；文本编辑/IME 组合事件、剪贴板/文件对话框等 `f_view.sys` 系统能力（仅保留 `PlatformInfo` 能力位与后续扩展点）；滚动/动画；多窗口会话；GPU 呈现；字体文件读取（由平台在 `prepareText` 中完成并注入 `TextEngine`）。

## Capabilities

### New Capabilities

- `f-view-core/platform`: 平台驱动切口与度量模型（`PlatformDriver`/`PlatformInfo`/`WindowMetrics`/`PresentFrame`/`FakePlatformDriver`）
- `f-view-core/events`: 平台事件模型、坐标与键名归一化、输入队列合并与容量上限
- `f-view-core/session`: 视图会话帧循环、事件派发、度量同步、按需渲染与呈现节流、运行/停止/统计/释放
- `f-view-core/performance`: 事件归一化/空闲帧/交互帧性能预算、基准口径与回归门禁

### Modified Capabilities

- `f-ui/runtime`: 新增运行期环境更新（`UiApp.setEnvironment` / `environment()`）需求，保持节点身份、焦点与语义稳定，不破坏既有行为

## Impact

- 新增目录 `f_view_core/`（`events`、`platform`、`session` 子包、测试与基准、`doc/spec/add-f-view-core/`、中英 README）。
- 修改 `f_ui`：`UiApp.setEnvironment` / `environment()` 与对应测试、README 说明；其余 `f_ui` 行为不变。
- `.modules` 追加 `f_view_core`；根 README 中英登记；根 `cjpm.toml` 聚合依赖不动；技能升至 1.4.0。
- 后续 `f_view`（原生七端，common/specific + source-sets）与 `f_view_wasm`（cjcj，JS 胶水）实现 `PlatformDriver`，不修改本模块公开契约；`f_view.sys` 能力桥与 `PlatformInfo` 扩展另行变更。
