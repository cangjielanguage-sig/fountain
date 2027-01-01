# Design: 新增平台无关视图核心 `f_view_core`

## Context

- 总纲：`docs/图形界面库设计.md` §3（`f_ui → Platform`、`f_view_core` 共享层、`f_view` 原生七端、`f_view_wasm` 独立模块）、§8.1.1（模块组织）、§8.3（事件闭环）、§8.4（线程模型：单 UI 线程、平台回调只入队）、§8.6（承载/能力 seam）、§11 阶段 3。
- 已落地上游：`f_ui`（`UiApp`、`UiOptions`、`UiEnv`/`Insets`、`UiException`、`SemanticsNode`、`UiStats`、`PointerEvent`/`KeyEvent`、`Theme`、`TextEngine` 透传）、`f_gfx`（`Bitmap`、`CpuRasterizer`、`DrawScene`）。
- 本模块是 `f_view`（原生七端 common/specific + source-sets）与 `f_view_wasm`（cjcj + JS 胶水）的共同依赖：只做平台无关的会话/事件/呈现骨架，不写 FFI、不读文件、不建线程；平台实现只提供 `PlatformDriver`。

## Goals / Non-Goals

**Goals**

1. 定义 `PlatformDriver` 切口、`PlatformInfo`/`WindowMetrics`/`PresentFrame` 数据与 `FakePlatformDriver` 测试替身。
2. 平台事件模型与归一化：物理像素 → 逻辑 vp、键名映射、`InputQueue` 保序与连续 Move 合并、容量上限与统计。
3. `ViewSession`：首帧与后续帧驱动（poll → 归一化入队 → 控制事件 → 派发 → `UiApp.frame()` → 按需渲染位图 → `present`），度量变更同步，无工作不渲染不呈现，`run` 循环、关闭/重绘/唤醒、`SessionStats`、释放。
4. `f_ui` 附加 `UiApp.setEnvironment` / `environment()`，支持运行期 dpr/fontScale/安全区/无障碍开关更新且保持节点身份与焦点。
5. 性能预算与基准：万级事件归一化合并 ≤2 ms、千次空闲帧 ≤3 ms 且零呈现、400×300 交互帧 ≤8 ms。
6. 文档、`.modules`、根 README、技能 1.4.0、OpenSpec 全流程。

**Non-Goals**

- 具体平台实现（X11/Win32/Cocoa/UIKit/WatchKit/Android/OHOS/浏览器 JS 胶水）与薄垫片——归 `f_view` / `f_view_wasm` 的后续变更。
- 文本编辑/IME 组合事件、剪贴板/文件对话框/通知/多窗口等 `f_view.sys` 能力（仅保留 `PlatformInfo` 能力位与扩展点）。
- 滚动/动画/浮层；真实多线程与锁模型（单 UI 线程，驱动 poll 在主线程调用）；GPU 呈现。
- 字体文件读取与注册（由平台在 `prepareText` 内完成，核心只依赖注入的 `TextEngine`）。

## 模块结构

```text
f_view_core/
  cjpm.toml                # cjc-version 1.3.0, version 1.3.2036, dynamic, --dy-std -O2；依赖 f_ui（path）
  README.md / README_en.md
  doc/spec/add-f-view-core/
  src/
    f_view_core.cj         # 门面：public import 子包
    events/                # PlatformEvent/Kind + 工厂、normalizePointer/normalizeKey、InputQueue
    platform/              # PlatformInfo、WindowMetrics、PresentFrame、PlatformDriver、FakePlatformDriver
    session/               # SessionOptions、SessionStats、SessionFrameResult、RunResult、ViewSession
    test/                  # *_test.cj（各子包或根包）与 UiBench_test.cj
```

- 依赖方向：`f_ui`（含其公开的 `f_gfx`/`f_font` 类型）← `events` / `platform` → `session` → 门面。`platform` 的 `prepareText(engine: f_font.engine.TextEngine)` 直接引用 `f_font` 类型（`f_font` 作为直接依赖显式声明：`f_gfx`、`f_font`、`f_ui` 均 path 依赖，避免依赖传递假设）。
- `cjpm.toml`：`cjc-version = "1.3.0"`、`version = "1.3.2036"`、`output-type = "dynamic"`、`--dy-std -O2`、`[target]` 与 `f_ui` 对齐；`[dependencies]` 为 `fountain::f_ui`、`fountain::f_font`、`fountain::f_gfx` 的 path 依赖。
- `.modules` 在 `f_ui` 后追加 `f_view_core`；根 `cjpm.toml` 聚合依赖不动。

## Decisions

### D1. 平台驱动切口（`platform`）
- `public class PlatformInfo{ name: String; supportsIme, supportsClipboard, supportsMultiWindow, supportsTouch: Bool }`（能力位只描述宿主事实，不承载调用实现；完整 `f_view.sys` 能力桥后续另立）。
- `public class WindowMetrics`：`widthPx: Int64`、`heightPx: Int64`、`dpr: Float64`、`fontScale: Float64`、`safeArea: Insets`、`reduceTransparency: Bool`、`reduceMotion: Bool`；构造校验宽高/ dpr/fontScale 为正，否则 `UiException(InvalidArgument)`；`equalsMetrics()` 逐字段比较。
- `public class PresentFrame`：`bitmap: Bitmap`、`generation: Int64`、`widthPx: Int64`、`heightPx: Int64`（冗余便于驱动快速读取）；`present` 只是把当前完整位图交给平台，不传递局部脏区（CPU 光栅输出全帧；后续可扩展 dirty 列表）。
- `public interface PlatformDriver`：
  ```
  func describe(): PlatformInfo
  func initialMetrics(): WindowMetrics
  func metrics(): WindowMetrics
  func prepareText(engine: TextEngine): Unit
  func pollEvents(timeoutMs: Int64): Array<PlatformEvent>
  func present(frame: PresentFrame): Unit
  func wakeup(): Unit
  func nowMs(): Int64
  func dispose(): Unit
  ```
  `pollEvents(timeoutMs <= 0)` 必须立即返回（非阻塞），`timeoutMs > 0` 可在超时内阻塞等待（平台事件循环/`poll`/`select`）；不得永久阻塞；核心单线程调用，不并发访问驱动。`wakeup()` 用于跨线程/JS 事件打断等待（主循环之后处理 pending 事件）；`nowMs()` 单调毫秒用于会话统计计时（核心不直接用 `std.time`，保持 wasm 可编译）。
- `FakePlatformDriver`：构造参数 `scene!`（`FakePlatform`/配置类：平台名、初始度量、可选 `textHook: Option<(TextEngine) -> Unit>`）；方法 `push(event)`、`setMetrics(metrics, notify!: Bool = true)`（可选追加 `MetricsChanged` 事件）、`presented(): Array<PresentFrame>`、`presentCount()`、`wakeupCount()`、`setNow(ms)`/`advance(ms)`/`nowMs()`、`prepareText` 执行可选 hook、`pollEvents` 取出并清空内存队列（忽略 timeout）；`dispose` 置标记并可重复调用。测试断言呈现帧数、最后位图、帧序号与事件消费。

### D2. 事件模型与归一化（`events`）
- `PlatformEventKind`：`PointerMove`、`PointerDown`、`PointerUp`、`PointerLeave`、`Wheel`、`KeyDown`、`KeyUp`、`MetricsChanged`、`FocusChanged`、`RedrawRequested`、`CloseRequested`。
- `PlatformEvent` 字段：`kind`、`xPx`/`yPx: Float64`（指针物理像素）、`button: Int64`、`deltaX`/`deltaY: Float64`（滚轮）、`key: String`、`text: String`、`shift/ctrl/alt/meta: Bool`、`focused: Bool`；静态工厂 `pointerMove/pointerDown/pointerUp/pointerLeave/wheel/keyDown/keyUp/metricsChanged/focusChanged/redrawRequested/closeRequested` 均带命名默认参数。
- `normalizePointer(event, dpr): Option<f_ui.events.PointerEvent>`：仅处理 PointerMove/Down/Up/Leave；Move→Move、Down→Down、Up→Up、Leave→Leave；坐标 `xPx / dpr`、`yPx / dpr`（Leave 传 0）；`dpr <= 0` 抛 `UiException(InvalidArgument)`；其他事件返回 `None`。
- `normalizeKey(event): Option<f_ui.events.KeyEvent>`：仅 KeyDown/KeyUp；键名规范化：`"Space"` → `" "`，其余（`Tab`、`Enter`、`Escape`、`Backspace`、`ArrowUp/Down/Left/Right`、`Home`、`End`、`Delete`、字符键等）原样传递；保留 `shift/ctrl/alt/meta`。
- `UiInput`：归一化后的输入容器（`pointer: Option<PointerEvent>`、`key: Option<KeyEvent>`，静态工厂 `ofPointer/ofKey`）。
- `InputQueue(capacity! = 1024)`：`pushPointer(ev)`、`pushKey(ev)`、`push(input)`、`drain(): Array<UiInput>`、`size()`、`coalescedCount()`、`droppedCount()`。合并规则：若队尾是 Pointer 且其 kind 为 Move，且新输入也是 Pointer Move，则替换队尾并 `coalescedCount++`；其余一律追加；达到容量时丢弃队尾最旧的 **Move**（若无 Move 则丢弃最旧项）并 `droppedCount++`，保持按下/抬起/键事件不被 Move 挤出（实现：容量满时从头部找第一个 Move 移除；若全是按键事件则移除最旧项）。`drain` 清空队列并返回数组，累计计数保留。

### D3. 会话（`session`）
- `SessionOptions`（命名参数，均有默认）：`theme: Theme = Theme.light()`、`diagnosticsEnabled: Bool = true`、`limits: UiLimits = UiLimits()`、`eventQueueCapacity: Int64 = 1024`、`fontFamily: Option<String> = None`（默认用 `theme` 的字体族；若提供则在创建会话时把主题字体族统一设为该族）、`maxEventsPerFrame: Int64 = 256`（单帧轮询上限保护，超出的留在驱动队列/丢弃策略由驱动决定，Fake 返回全部）。
- 构造流程：
  1. 校验/保存驱动；创建 `TextEngine`（默认 limits? 使用 `TextEngine()`）并调用 `driver.prepareText(engine)`。
  2. 读取 `metrics = driver.initialMetrics()`（校验合法性）。
  3. 构造 `UiOptions`：`theme`、`dpr = metrics.dpr`、`fontScale = metrics.fontScale`、`viewportWidthVp = widthPx / dpr`、`viewportHeightVp = heightPx / dpr`、`safeArea = metrics.safeArea`、`reduceTransparency`、`reduceMotion`、`diagnosticsEnabled`、`limits`、`textEngine: Some(engine)`；构造 `UiApp(view, options)`。
  4. 初始化 `InputQueue(eventQueueCapacity)`、空度量快照、`bitmap: Option<Bitmap> = None`、`closed=false`、`generation=0`、统计对象。
- `frame(timeoutMs!: Int64 = 0): SessionFrameResult`（枚举 `Closed` / `Presented` / `Idle` / `UpdatedNoPaint`? 简化为 `Closed`、`Presented`、`Idle`；有事件但未导致绘制（如滚轮/焦点外）且无度量变化时结果为 `Idle` 但统计 `frames` 增加、事件已消费；重绘请求强制呈现为 `Presented`）。
  流程：
  1. 若 `closed` 返回 `Closed`（不轮询、不呈现）。
  2. `t0 = driver.nowMs()`；`raw = driver.pollEvents(timeoutMs)`；统计 `eventsPolled += raw.size`。遍历（上限 `maxEventsPerFrame`）：`MetricsChanged` → `pendingMetrics = true`（立即处理或本帧末统一处理）；`CloseRequested` → `closed=true`（停止处理后续事件的派发，但仍执行度量？直接返回可见结果 `Closed`，不呈现）；`FocusChanged(false)` → 归一化一个 PointerLeave 入队并清 pressed（f_ui 无焦点清理 API，用 Leave 清 hover；`focused=true` 时调用 `app.requestFrame()`）；`RedrawRequested` → `forceRedraw=true`；`Wheel` → `wheelEvents++` 忽略；指针/键 → 归一化入队（指针 Move 等由 `normalizePointer` 映射、键由 `normalizeKey` 映射；`normalizePointer` 抛错（dpr 非法）不可能发生因 metrics 已校验）。
  3. 若 `pendingMetrics`：读取 `newMetrics = driver.metrics()`；若 `!newMetrics.equalsMetrics(metrics)`：更新 `metrics`；计算新逻辑视口；若物理宽高变化重建/调整位图（`bitmap = None` 或在渲染时按新尺寸重建）；调用 `app.setEnvironment(dpr, fontScale, safeArea, reduceTransparency, reduceMotion)`（仅当环境相关字段变化；该方法自身等值无工作）；若逻辑视口变化调用 `app.setViewport(wVp, hVp)`（同样幂等）；`metricsChanged=true`。
  4. `inputs = queue.drain()`；对每个 input 调用 `app.dispatchPointer` / `app.dispatchKey`；`inputsDispatched += inputs.size`。
  5. `paintsBefore = app.stats().paints`；`frameRes = app.frame()`（处理事件并完成帧）；`paintChanged = app.stats().paints > paintsBefore`。首次（`bitmap.isNone()` 或 `generation == 0`）、`metricsChanged`、`forceRedraw` 或 `paintChanged` 时需要渲染呈现；若需渲染：
     - 确保位图存在且尺寸 == `metrics.widthPx×heightPx`（不同尺寸则新建 `Bitmap(widthPx, heightPx)`，同尺寸复用）；`bitmap.clear()`；`scene = app.paintScene()`；`CpuRasterizer().render(scene, bitmap)`（不复用 `app.render` 以避免二次 frame 调用与无法清空；`app.render(bitmap)` 也可用但需清空）；`generation += 1`；`driver.present(PresentFrame(bitmap, generation, widthPx, heightPx))`；`presentedFrames++`；返回 `Presented`。
     - 否则 `skippedFrames++`；若 `closed` 返回 `Closed`，否则 `Idle`。
  6. 统计：`frames++`、`lastFrameNs = driver.nowMs() - t0`、阶段耗时（可选累计 `pollNs/presentNs` 用 nowMs 粒度可能为 0，仅记录非负值；基准使用外部 `MonoTime` 测整体）。`driver.present` 不保留位图引用所有权：位图由会话复用，驱动如需留存应由驱动自行拷贝（文档说明）。
- `frame()` 中如果 `Closed`：返回 `Closed` 后 `closed=true`；仍更新统计 `frames++`。
- `run(maxIterations!: Int64 = 1_000_000, timeoutMs!: Int64 = 16): RunResult`：循环 `iterations < maxIterations`；每轮若 `closed` 退出；调用 `frame(timeoutMs)`；`r==Closed` 退出；返回 `RunResult{frames, closed, stopReason}`（`RunStop.Closed` / `RunStop.IterationLimit`）；无事件时由驱动 `pollEvents(timeoutMs)` 负责等待超时，不额外 sleep。
- `requestFrame()`：`app.requestFrame()`；`wake(): Unit` 设置内部 pending wake 标记并调用 `driver.wakeup()`；下一次 `frame` 开始时清 pending 并 `app.requestFrame()`？`wake` 语义：驱动事件线程调用 `driver.wakeup`；会话 `wake()` 仅改用 `app.requestFrame()` 并调用 `driver.wakeup()`（以便驱动打断 poll 并处理已入队事件）；实现为调用 `app.requestFrame()` + `driver.wakeup()`，不清额外状态（语义简单、可测）。
- `stop()`：`closed = true` + `driver.wakeup()`（若尚未关闭）；后续 `frame` 返回 `Closed`。`dispose()`：若已 dispose 返回；`closed=true`；`app.dispose()`；`bitmap=None`；`driver.dispose()`；`disposed=true`；统计查询仍可读；`frame/run` 在 disposed 后返回 `Closed` 且不再访问驱动。
- `SessionStats` 字段：`frames`、`presentedFrames`、`skippedFrames`、`eventsPolled`、`inputsDispatched`、`coalescedInputs`、`droppedInputs`、`wheelEventsIgnored`、`generation`、`lastWidthPx`、`lastHeightPx`、`lastFrameNs`、`closed`；`stats()` 返回当前对象引用或快照（返回 `SessionStats` 引用即可，文档说明实时读取）。
- 位图清空：`Bitmap.clear()` 已存在于 `f_gfx.base.Bitmap`；渲染通过 `CpuRasterizer().render(scene, bitmap)`；背景透明区域在清空后保持透明（由平台与场景填充策略决定；会话不清空时复用旧画面会导致残影）。

### D4. `f_ui` 的 `UiApp.setEnvironment`（附加 API）
- 在 `f_ui/src/runtime/UiApp.cj` 增加：
  ```
  public func environment(): UiEnv
  public func setEnvironment(dpr!: Float64 = ..., fontScale!: Float64 = ..., safeArea!: Insets = ..., reduceTransparency!: Bool = ..., reduceMotion!: Bool = ...) : Unit
  ```
  Cangjie 无法用当前值做命名默认（表达式可读字段？默认参数须编译期常量/调用允许？为稳妥全部为必填命名参数，或用 `Option`；采用全部必填命名参数：`setEnvironment(dpr!: Float64, fontScale!: Float64, safeArea!: Insets, reduceTransparency!: Bool, reduceMotion!: Bool)`，内部构造新 `UiEnv`（构造校验 dpr/fontScale>0、安全区非负）。若与环境所有字段相同（dpr/fontScale/safeArea 值/reduceTransparency/reduceMotion 均相等）直接返回，不标脏。否则替换 `this.env`；递归遍历节点清空 `cachedTextRuns`、`textResult`?（`layoutNode` 会重新测量并更新 `textResult`；清空 `cachedTextRuns` 与 `cachedRunsColor`），将所有节点 `measureValid=false` / `layoutDirty=true` / `subtreeLayoutDirty=true`、`cachedConstraints` 保留但 `layoutDirty` 使缓存失效；`markLayoutDirty(root)` + `needsPaint=true`；视图依赖保持不变（不重建节点、不改路径、焦点保留）。`UiEnv` 值相等比较用字段比较；`setViewport` 已有（修改 viewport 并标 layout 脏，但不清文本 runs；安全区导致的视口改变通过 `setEnvironment` 的根 layout 重排处理；`ViewSession` 先 `setEnvironment` 再 `setViewport`）。
- 相关 `f_ui` 测试新增：`RuntimeTest.environmentUpdate`（改 dpr/fontScale 后文本/按钮尺寸变化、焦点/语义 id 不变；改 safeArea 后根盒变化；改 reduceTransparency 后玻璃回退计数变化；等值更新后 frame 返回 `NoWork`；非正 dpr/fontScale 抛 `InvalidArgument` 且环境不变）。`f_ui` README 方法列表补充。

### D5. 线程、错误与 wasm 约束
- 单 UI 线程模型：`ViewSession` 与 `UiApp` 只在调用 `frame/run` 的线程访问；`PlatformDriver` 实际实现在 OS 主线程运行，后台/JS 事件线程只经 `wakeup` + 内部队列投递（由平台实现负责加锁/JS 桥）；本模块不引入 `std.fs`/`std.net`/`std.reflect`/`std.sync`/`std.time`（计时经 `driver.nowMs()`），保持 wasm（cjcj）可编译的 std 子集；错误以 `UiException`/`FontException` 为主，`normalizePointer` 非法 dpr 抛 `UiException(InvalidArgument)`。
- 输入队列合并/丢弃策略确定性；`PlatformEvent`、`PresentFrame`、`WindowMetrics` 等为轻量不可变/只读值对象。

### D6. 测试策略（TDD，headless）
- 合成视图：使用 `f_ui` 的简单控件（`Column`/`Row`/`Button`/`Text`）与**未注册字体**（依赖 `f_ui` 缺失字体回退占位，不提交字体二进制）构建按钮可点击、有背景画面的视图；按钮尺寸/位置通过 `session.app().semantics()` 在首帧后读取。
- 用例分布：
  - `PlatformTest`：`WindowMetrics` 校验/相等、`FakePlatformDriver` 事件入队/度量更新/呈现记录/时钟/wakeup/dispose、`prepareText` hook 与未注册字体回退。
  - `EventsTest`：`PlatformEvent` 工厂、指针坐标 DPR 换算、键名 `Space`→`" "` 与修饰键、非输入事件返回 `None`、非法 dpr、`InputQueue` 合并/保序/容量丢弃/`drain` 清空与计数。
  - `SessionTest`：首帧呈现尺寸与 `prepareText` 顺序、逻辑视口换算、点击派发与呈现、多事件顺序、关闭请求/stop 停止呈现、重绘请求不重建节点、度量变更（尺寸/dpr/安全区/fontScale）重排重绘且位图尺寸更新、度量未变不呈现、空闲不呈现且不重建、位图复用与尺寸变化、`run` 关闭/迭代上限、`requestFrame`/`wake`/`stop`、`SessionStats` 计数与呈现+跳过=帧数、`dispose` 幂等与关闭后 frame。
  - `FViewCoreBenchTest`：三项预算与报告字段/非门禁。
- `f_ui` 侧新增 `RuntimeTest.environmentUpdate` 覆盖 `setEnvironment`。

### D7. 性能预算与基准（`-O2` 单线程 headless）
- `view-normalize-10k`：10,000 个 `PlatformEvent.pointerMove` 归一化+入同一 `InputQueue`+`drain` → 中位数 ≤ 2 ms；断言输出 1 条且坐标最后。实现要点：归一化不分配额外字符串；队列用数组/ArrayList 并原地替换队尾；避免每事件创建临时对象链。
- `view-idle-1000`：完成首帧的会话循环 1,000 次 `frame(timeoutMs: 0)` → 单次批量中位数 ≤ 3 ms；断言呈现次数不变、`UiApp` rebuilds/layouts/paints 不变。实现要点：`frame` 在无事件/无度量变化时早退（仅 `app.frame()` 返回 NoWork）；统计用整数字段。
- `view-interactive-frame`：400×300 视图约 50 个控件（按钮+文本），假驱动注入按钮中心按下+抬起并执行一帧 → 中位数 ≤ 8 ms；断言点击回调 1 次、呈现 +1。另一悬停场景注入 Move 到按钮并执行一帧 ≤ 8 ms 且 rebuilds/layouts 不变。
- 基准报告 `BenchResult` 含 name/budget/median/p95/samples/gate/passed 与 `toString`；非 `-O2` 以 `gate: false` 标记；基准夹具每次预热+5 次采样取中位数。

### D8. 文档与技能
- `f_view_core/README.md` / `README_en.md`：定位、模块结构、依赖、`PlatformDriver` 契约、事件模型与归一化/队列、`ViewSession` 生命周期/帧流程/统计、`FakePlatformDriver` 用法、`f_ui.setEnvironment` 说明、性能预算与实测、非目标与平台接入示例（Linux/Windows/macOS/iOS/watchOS/Android/HarmonyOS/wasm 各自实现 `PlatformDriver` 的职责与薄垫片注意）、后续 `f_view.sys` 预留。
- 根 `README.md` / `README_en.md` 场景表与模块小节登记 `f_view_core`；`.modules` 追加；根 `cjpm.toml` 不改。
- `f_ui/README.md` / `README_en.md` 补充 `setEnvironment`/`environment()`；`f_ui/doc/spec/add-f-view-core/` 不需要（跨模块时规格放主模块；f_ui 规格 delta 已在本变更 specs 下）。
- 技能 `designing-and-building-gui` 升至 1.4.0：`references/fountain-gui.md` 里程碑表与「平台宿主接入（f_view_core）」小节（`PlatformDriver` 职责、`prepareText` 注入字体、事件归一化/DPR、`ViewSession` 帧循环与按需呈现、FakePlatform 无窗口验收、线程/主线程约束、后续 `f_view` 端薄层职责与性能预算）；`SKILL.md` 资源/实现说明同步；`VERSION.txt`/`CHANGELOG.md` 记录 RED/GREEN；跑 `quick_validate.py`/`release_engine.py`。

### D9. 被否决的替代方案
- 在每个平台模块里各自实现事件循环与呈现骨架：否决——7 个原生端 + wasm 重复逻辑且难以测试；抽入 `f_view_core` 用假平台统一验证。
- 在 `f_view_core` 直接读字体文件/创建线程：否决——wasm 约束与平台职责；字体由 `prepareText` 注入，线程由平台实现。
- 每次 `frame()` 都重建 `UiApp`/位图：否决——丢失焦点/节点状态、分配大位图；改为会话持有并 `setEnvironment` 增量更新。
- 使用 `std.time` 计时：否决——保持 wasm 可编译子集；时间由 `PlatformDriver.nowMs()` 注入。
- 事件队列保存原始事件到派发时再归一化：否决——归一化与合并应在入口完成并统计；`InputQueue` 直接存归一化 `UiInput`。

## Risks / Trade-offs

- [`setEnvironment` 全树失效成本] → 度量变更不频繁；整树失效后下一次布局复用 `f_ui` 布局缓存与文本测量缓存；基准不针对度量变更设预算，单测取小树。
- [无字体测试覆盖不足] → 会话测试不依赖字体文件；`f_ui` 缺失字体回退保证占位可点击；`prepareText` 注入流程用假驱动的 hook 计数与自定义引擎断言验证；真实字体渲染由 `f_ui`/`f_font` 既有测试与后续平台冒烟覆盖。
- [呈现位图复用生命周期] → `PresentFrame` 文档声明位图由会话复用、驱动不得跨帧持有；`FakePlatformDriver` 若需留存测试数据可拷贝；避免释放后使用。
- [`frame()` 的 Closed/Idle/Presented 语义] → 用枚举与统计明确；事件被消费但无绘制返回 Idle 且 frames 计数增加，测试锁定。
- [平台驱动阻塞/唤醒语义] → 接口文档明确超时有界、主线程调用、`wakeup` 置 pending 并打断等待由平台实现；单测用 Fake 覆盖逻辑，真实阻塞行为在平台变更冒烟。
- [wasm 兼容] → 本模块零 `std.fs`/`std.net`/`std.reflect`/线程/`std.time`；后续 wasm 里程碑用 cjcj 实测 `f_view_core` 与依赖可编译性。

## 实现偏差与落地记录

- **`f_ui.setEnvironment` 落地**：新增 `UiApp.environment()` 与 `UiApp.setEnvironment(dpr!, fontScale!, safeArea!, reduceTransparency!, reduceMotion!)`（全部命名必填）。构造新 `UiEnv` 并校验 dpr/fontScale 为正、安全区非负；与环境字段完全相同时直接返回不标脏；变化时递归清空节点 `cachedTextRuns`/`cachedRunsColor`、置 `measureValid=false`、`layoutDirty/subtreeLayoutDirty=true` 并 `markLayoutDirty(root)`、`needsPaint=true`，不置 `needsFrame`（节点、路径、焦点、语义 id 均不变）。同时修复文本重排后旧 `TextRun` 未失效的问题：`measureTextNode` 每次更新 `textResult` 时清空 `cachedTextRuns`（此前仅在控件属性变化时清空，视口/环境驱动重排会导致复用旧文本行）。未改动 `setViewport` 既有语义（只标 layout/paint 脏）。`f_ui` 新增 `RuntimeTest.environmentUpdate` 用例，测试数由 34 增至 35。
- **事件与队列**：`PlatformEvent` 以单一类 + `PlatformEventKind` 表达全部事件；归一化支持 `Space`→`" "`，其余键名原样透传；`normalizePointer` 对 `dpr<=0` 抛 `InvalidArgument`。`InputQueue.pushInput` 满容量时优先移除最旧 `Move`（无 `Move` 时移除最旧项），`drain()` 清空待处理并保留累计 `coalescedCount`/`droppedCount`；连续 `Move` 仅在队尾为 `Move` 时合并（非 Move 打断）。
- **驱动与假平台**：`WindowMetrics` 带默认值（400×300、dpr/fontScale=1.0、空安全区）并带 `withSize/withDpr/withSafeArea/withFontScale/withAccessibility` 与 `equalsMetrics`（不是值类型 `==`）。`PlatformDriver` 接口无默认方法；`FakePlatformDriver.initialMetrics()` 返回当前度量；`present` 在 dispose 后忽略；`prepareText` 记录 `wasTextPrepared` 并执行可选 `textHook`；`setMetrics(notify!)` 可自动追加 `MetricsChanged`。
- **会话语义**：`SessionFrameResult` 取 `Closed` / `Presented` / `Idle` 三态；被消费但无绘制的事件（滚轮、按键抬起、无视觉变化的点击等）返回 `Idle` 并计入 `skippedFrames`；正常与关闭帧均满足 `frames == presentedFrames + skippedFrames`（处理到 `CloseRequested` 的帧计 `frames+skippedFrames`，不呈现）；会话已关闭/已释放后的 `frame()` 直接返回 `Closed` 且不增加 `frames`、不访问驱动。`SessionOptions.maxEventsPerFrame`（默认 256）对单帧轮询事件数做保护性截断（超出部分不再处理）。`FocusChanged(true)` 调 `app.requestFrame()`，`FocusChanged(false)` 入队一个指针 `Leave` 以清除悬停/按压；`RedrawRequested` 不清空 `UiApp.paints`、直接复用 `paintScene()` 清位图重渲染并呈现（节点不重建）；`MetricsChanged` 重新读 `driver.metrics()`，仅字段变化时调用 `setEnvironment`/`setViewport` 并在物理尺寸变化时丢弃旧位图。渲染使用会话持有的复用 `Bitmap`：每次 `clear()` 后 `CpuRasterizer().render(app.paintScene(), bitmap)`，不调用会再次 `frame()` 的 `app.render`。`wake()` 仅调用 `driver.wakeup()`；`requestFrame()` 单独请求 `UiApp` 重建；`stop()` 置关闭并 `wakeup`。`SessionOptions.fontFamily` 通过 `theme.withFontFamily` 应用；会话默认创建独立 `TextEngine` 并调用 `driver.prepareText`。
- **测试与基准**：`f_view_core` 16 个用例全部通过（Events 4、Platform 2、Session 6、Bench 4）；测试使用 `f_ui` 缺失字体回退，不依赖外部字体/窗口。`-O2` 单线程 headless 实测（中位数/P95）：`view-normalize-10k` 0.49/0.54 ms（≤2）、`view-idle-1000` 0.23/0.24 ms（≤3，1000 帧批量一次采样）、`view-interactive-frame` 0.69/0.73 ms（≤8）、`view-hover-frame` 0.62/0.63 ms（≤8；悬停帧 rebuilds/layouts 不增加）。
- **技能**：`skills/designing-and-building-gui` 升至 1.4.0，`references/fountain-gui.md` 新增「平台宿主接入（f_view_core）」章节与里程碑表行，`quick_validate.py` 通过、`release_engine.py` 8/8 通过（4.80/5.0）。

## Migration Plan

无既有数据/API 迁移。新增 `f_view_core/` 模块与 `.modules` 登记；`f_ui` 仅新增两个公开方法（附加、不破坏既有调用方）；`f_gfx`/`f_font` 不改。回滚：删除 `f_view_core/` 与 `.modules` 行、撤回 `f_ui` 新增方法与 README/技能改动。

## Open Questions

- `f_view.sys` 系统能力桥（剪贴板、文件对话框、显示器、语言等）与 `PlatformInfo` 能力位扩展在 `f_view` 下一变更中定稿。
- `f_view`（原生七端，`common`/`specific` + source-set + 平台薄垫片）与 `f_view_wasm`（cjcj + JS 胶水）作为后续独立变更；本模块保持其可实现的驱动契约。
