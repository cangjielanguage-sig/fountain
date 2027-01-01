# f_view_core

**平台无关的视图宿主核心**：定义原生平台与 wasm 端共用的平台驱动切口（`PlatformDriver`）、平台事件模型与归一化队列、`ViewSession` 帧循环与按需呈现节流，以及 `FakePlatformDriver` 测试替身。`f_view`（原生七端）与 `f_view_wasm`（cjcj + JS 胶水）只实现驱动切口，不重复事件循环与呈现骨架。

只依赖 `f_ui`、`f_font`、`f_gfx`；纯仓颉、无 FFI、不读文件、不建线程、不使用 `std.time`（时间经驱动 `nowMs()` 注入），保持 wasm 可编译的 std 子集。

> 设计总纲见 [`docs/图形界面库设计.md`](../docs/图形界面库设计.md) §8（平台层）；本模块规格见 [`doc/spec/add-f-view-core/`](doc/spec/add-f-view-core/)。

## 模块与 API

| 子包 | 职责 | 主要入口 |
| --- | --- | --- |
| `fountain::f_view_core.platform` | 驱动切口、度量、呈现帧与假平台 | `PlatformDriver`、`PlatformInfo`、`WindowMetrics`（`withSize`/`withDpr`/`withSafeArea`/`withFontScale`/`withAccessibility`/`equalsMetrics`）、`PresentFrame`、`FakePlatformDriver` |
| `fountain::f_view_core.events` | 原始事件、归一化、输入队列 | `PlatformEvent` / `PlatformEventKind`（`pointerMove` / `pointerDown` / `pointerUp` / `pointerLeave` / `wheel` / `keyDown` / `keyUp` / `metricsChanged` / `focusChanged` / `redrawRequested` / `closeRequested`）、`UiInput`、`normalizePointer(event, dpr)`、`normalizeKey(event)`、`InputQueue` |
| `fountain::f_view_core.session` | 会话与帧循环 | `ViewSession`、`SessionOptions`、`SessionStats`、`SessionFrameResult`（`Presented` / `Idle` / `Closed`）、`RunResult` / `RunStop` |

根包 `fountain::f_view_core` 重新导出全部子包。

## `PlatformDriver` 契约

```cangjie
public interface PlatformDriver {
    func describe(): PlatformInfo            // 平台名与能力位（IME/剪贴板/多窗口/触控）
    func initialMetrics(): WindowMetrics     // 首次度量
    func metrics(): WindowMetrics            // 当前度量（MetricsChanged 后由会话重新读取）
    func prepareText(engine: TextEngine): Unit  // 平台在此加载/注册字体（核心不读文件）
    func pollEvents(timeoutMs: Int64): Array<PlatformEvent>  // 有界等待，不得永久阻塞
    func present(frame: PresentFrame): Unit  // 呈现完整位图；不得跨帧持有位图引用
    func wakeup(): Unit                      // 打断等待/外部投递提醒
    func nowMs(): Int64                      // 单调毫秒，用于会话统计
    func dispose(): Unit                     // 可重复调用
}
```

- `WindowMetrics`：`widthPx`/`heightPx`（物理像素，正）、`dpr`/`fontScale`（正）、`safeArea: Insets`（vp，非负）、`reduceTransparency`/`reduceMotion`；非法值构造抛 `UiException(InvalidArgument)`。
- `PlatformInfo`：`name`、`supportsIme`、`supportsClipboard`、`supportsMultiWindow`、`supportsTouch`（仅能力描述，完整 `f_view.sys` 能力桥后续变更）。
- 线程：驱动与 `ViewSession` 均只在 UI 主线程调用；平台后台/JS 事件线程只负责把事件放入自己的队列并通过 `wakeup` 唤醒主循环（由平台实现负责），核心不持锁、不假设多线程。
- `present` 的 `PresentFrame{bitmap, generation, widthPx, heightPx}`：`bitmap` 由会话复用，平台须在返回前完成拷贝/上屏，不得跨帧持有。

### `FakePlatformDriver`（无窗口测试）

```cangjie
let driver = FakePlatformDriver(
    info: PlatformInfo(name: "fake"),
    metrics: WindowMetrics(widthPx: 400, heightPx: 300, dpr: 1.0),
    textHook: Some({ engine: TextEngine => /* 可选：注册字体 */ () })
)
driver.push(PlatformEvent.pointerMove(120.0, 80.0))
driver.push(PlatformEvent.pointerDown(120.0, 80.0))
driver.push(PlatformEvent.pointerUp(120.0, 80.0))
driver.setMetrics(WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0), notify: true)
let session = ViewSession(view, driver)
let r = session.frame(timeoutMs: 0)       // "Presented"
driver.presented()                        // 已呈现帧记录
driver.lastPresented()                    // 最近一帧（含位图、generation、尺寸）
driver.wakeupCount()
driver.wasTextPrepared()
```

## 事件模型与归一化（`events`）

- `PlatformEvent` 字段：指针 `xPx`/`yPx`（物理像素）、`button`；滚轮 `deltaX`/`deltaY`；键盘 `key`/`text` 与 `shift`/`ctrl`/`alt`/`meta`；焦点 `focused`；每类都有命名默认参数的静态工厂。
- `normalizePointer(event, dpr)`：Move/Down/Up/Leave 映射为 `f_ui` 的 `PointerEvent`，坐标 `xPx / dpr`、`yPx / dpr`（Leave 坐标 0）；其他事件返回 `None`；`dpr <= 0` 抛 `InvalidArgument`。
- `normalizeKey(event)`：KeyDown/KeyUp 映射为 `f_ui` 的 `KeyEvent`；键名 `"Space"` 规范化为 `" "`，其余（`Tab`、`Enter`、`Escape`、`Backspace`、`Arrow*` 等）原样；修饰键透传；其他事件返回 `None`。
- `InputQueue(capacity! = 1024)`：`pushPointer` / `pushKey` / `drain` / `size` / `coalescedCount` / `droppedCount`；连续指针 `Move` 合并为最新位置（非 Move 事件打断合并），其余输入严格保序；容量满时优先丢弃最旧 `Move`（全为按键时丢最旧项）并计入 `droppedCount`；`drain()` 清空队列并保留累计计数。

## 会话（`session`）

### 构造

`ViewSession(view: () -> Widget, driver: PlatformDriver, options!: SessionOptions = SessionOptions())`：

1. 创建 `TextEngine` 并调用 `driver.prepareText(engine)`；
2. 读取 `driver.initialMetrics()`，以 `widthPx / dpr`、`heightPx / dpr` 作为逻辑视口，把 dpr/fontScale/安全区/无障碍开关与主题、诊断、上限、文本引擎透传给 `UiApp`；
3. `SessionOptions`：`theme`（默认 `Theme.light()`）、`diagnosticsEnabled`、`limits`、`eventQueueCapacity`、`fontFamily: Option<String>`、`maxEventsPerFrame`。
4. 会话暴露 `app(): UiApp`、`textEngine(): TextEngine`、`metricsSnapshot()`、`stats()`、`isClosed()`、`generationValue()`。

### 帧流程 `frame(timeoutMs! = 0): SessionFrameResult`

1. 已关闭/已释放返回 `Closed`（不轮询、不呈现）。
2. `driver.pollEvents(timeoutMs)` 取事件：指针/键经归一化入队；`MetricsChanged` 标记待同步；`FocusChanged(false)` 入队一个指针 Leave（清除悬停），`FocusChanged(true)` 请求重建帧；`RedrawRequested` 强制重绘标记；`Wheel` 计入忽略计数；`CloseRequested` 停止本帧并关闭会话（返回 `Closed`，不呈现）。
3. 若有 `MetricsChanged`：重新读取 `driver.metrics()`；字段变化时调用 `UiApp.setEnvironment(...)`（dpr/fontScale/安全区/无障碍）与 `UiApp.setViewport(...)`（逻辑视口变化），物理尺寸变化时丢弃旧位图；度量未变不做任何工作。
4. `InputQueue.drain()` 后把输入逐个 `app.dispatchPointer` / `app.dispatchKey`。
5. 调用 `app.frame()`；仅当首次、位图尺寸变化、度量变化、强制重绘或 `UiStats.paints` 增加时：复用/重建 `Bitmap(widthPx, heightPx)`、`clear()`、`CpuRasterizer().render(app.paintScene(), bitmap)`、`generation += 1`、`driver.present(...)`，返回 `Presented`；否则计入跳过帧返回 `Idle`。
6. `SessionStats`：`frames`、`presentedFrames`、`skippedFrames`、`eventsPolled`、`inputsDispatched`、`coalescedInputs`、`droppedInputs`、`wheelEventsIgnored`、`generation`、`lastWidthPx`、`lastHeightPx`、`lastFrameNs`、`closed`；正常帧恒有 `frames == presentedFrames + skippedFrames`。

### 运行与控制

- `run(maxIterations! = 1_000_000, timeoutMs! = 16): RunResult{frames, closed, stopReason}`：循环执行帧直到关闭（`RunStop.Closed`）或达到迭代上限（`RunStop.IterationLimit`）；无事件时由驱动按 `timeoutMs` 有界等待，不额外 sleep/忙等。
- `requestFrame()`：请求 `UiApp` 重新求值/更新（如外部状态变化后）。
- `wake()`：调用 `driver.wakeup()` 打断空闲等待（不强制重绘）。
- `stop()`：标记关闭并唤醒驱动；后续 `frame()` 返回 `Closed`。
- `dispose()`：幂等；释放 `UiApp`、丢弃位图、`driver.dispose()`；关闭/释放后不再访问驱动呈现。
- 位图清空：每次渲染前 `Bitmap.clear()`，避免复用位图产生残影。

## 与 `f_ui` 的配合：`UiApp.setEnvironment`

`f_ui` 新增附加 API：

```cangjie
app.environment(): UiEnv
app.setEnvironment(dpr!: Float64, fontScale!: Float64, safeArea!: Insets,
    reduceTransparency!: Bool, reduceMotion!: Bool)
```

- 运行期更新 DPI、字体缩放、安全区与无障碍开关；非正 `dpr`/`fontScale` 或负安全区抛 `UiException(InvalidArgument)` 且环境不变。
- 实际变化时清空节点缓存的文本布局/文本行并使整棵树按新环境重新测量、布局与绘制，同时保持节点身份、路径/语义 id 与焦点稳定；等值更新不产生额外工作。
- `ViewSession` 在度量同步时调用该 API；平台无需重建 `UiApp`。

## 平台实现指南（后续 `f_view` / `f_view_wasm`）

- **原生 `f_view`（Linux X11 先行，Windows、macOS、iOS、watchOS、Android、HarmonyOS）**：用 `common`/`specific` + cjpm source-sets/features 组织；平台薄层实现 `PlatformDriver`：`pollEvents` 从线程安全事件队列/原生 `poll` 读取并翻译为 `PlatformEvent`；`present` 把位图按平台格式拷贝/上屏（XShm、StretchDIBits、CGImage、ANativeWindow、OHNativeWindow 等）；`prepareText` 读字体字节并调用 `f_font` `TextEngine.register`；窗口/DPI/安全区/无障碍变化更新 `metrics()` 并压入 `MetricsChanged`；后台线程只投递事件并 `wakeup`；事件循环绑定 OS 主线程；平台垫片保持极薄（优先 `foreign func` + `@C struct`，仅必要处保留 C/ObjC/Swift/JS 薄层）。
- **`f_view_wasm`**：普通包用 cjcj（`wasm32-js`）编译，JS 胶水负责 DOM 事件→`PlatformEvent`（按 rAF/帧合并高频事件）、Canvas `putImageData` 接收 `present` 位图、字体随包字节经 `prepareText` 注入；驱动实现与原生同一契约，核心不改。
- **`f_view.sys` 能力（后续）**：剪贴板、文件对话框、显示器/语言、通知、拖放、多窗口等在 `PlatformInfo` 能力位与独立能力接口上扩展，不进入本模块事件循环。

## 性能预算与实测

环境：WSL Ubuntu-24.04，`cjc 1.3.0-alpha`，`-O2` 单线程 headless，固定合成视图/假平台；`cjpm.toml` 固定 `-O2`。

| 基准 | 场景 | 预算 | 实测中位数 | 实测 P95 |
| --- | --- | --- | --- | --- |
| `view-normalize-10k` | 10,000 个指针移动事件归一化并入队（同帧合并） | ≤ 2 ms | 0.49 ms | 0.54 ms |
| `view-idle-1000` | 已呈现会话连续 1,000 次空闲帧（无事件/无脏） | ≤ 3 ms | 0.23 ms | 0.24 ms |
| `view-interactive-frame` | 400×300 约 50 控件视图：点击→派发→应用帧→渲染→呈现 | ≤ 8 ms | 0.69 ms | 0.73 ms |
| `view-hover-frame` | 同上视图的悬停绘制帧（不重建不重排） | ≤ 8 ms | 0.62 ms | 0.63 ms |

运行方式：

```bash
source /path/to/cangjie.sh
cd f_view_core
cjpm test --filter "FViewCoreBenchTest" --show-all-output
```

## 测试

```bash
source /path/to/cangjie.sh
cd f_view_core
cjpm test
```

共 21 个用例（`fountain::f_view_core`）：平台事件/归一化/输入队列 4、平台驱动与假平台 2、会话/度量同步/呈现节流/键盘冒烟等、服务与无障碍语义同步、GPU 会话（`SessionOptions(preferGpu: true)` 经 `EglGlesRenderer` 呈现）1、基准 4。测试使用 `f_ui` 默认缺失字体回退，不依赖外部字体或系统窗口。

## 非目标与后续

- 不做具体平台窗口/输入/上屏与 FFI、不读字体文件、不建线程（属 `f_view` / `f_view_wasm`）。
- 不做文本编辑/IME、`f_view.sys` 系统能力、多窗口会话、滚动/动画、GPU 呈现；`PlatformInfo` 能力位与 `PresentFrame` 为这些能力预留扩展点。


## 无障碍接口（add-gui-completeness）

- `PlatformAccessibility`（`updateSemantics(nodes)` / `announce(text)` / `supportsNativeAnnounce()`）；`PlatformInfo.supportsAccessibility` 默认 true。
- `ViewSession` 探测驱动是否实现 `PlatformAccessibility`，提供 `accessibilityService()` 与 `announce(text)`；当 `UiApp.frame()` 返回非 `NoWork` 时比较语义签名，变化才调用 `updateSemantics`（空闲帧不重复发送）。
- `AccessibilityMemory` 为各平台驱动提供统一内存记录（`lastNodes`/`announcements`/`updateCount`/`nativeUpdateCount`/`nativeAnnounceCount`）；`FakePlatformDriver` 暴露 `lastSemantics()`/`announcements()`/`accessibilityUpdates()` 且 `supportsNativeAnnounce=false`；各原生/wasm 驱动在内存记录外接入本机通知（Windows `NotifyWinEvent`、Linux X11 属性、Apple 垫片、wasm DOM ARIA）并暴露 `supportsNativeAnnounce()` / `nativeNotifyCountValue()`。
- 渲染后端：`SessionOptions.preferGpu` 为 true 时使用 `EglGlesRenderer`（Linux/Android 真实 EGL+GLES3，其它平台自动回退 CPU 并标记 `degraded`），默认仍为 `CpuRasterizer`；`dispose()` 关闭 GL 上下文。
