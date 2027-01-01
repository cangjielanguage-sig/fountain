# f_view_core

The **platform-independent view host core** shared by native platforms and wasm: it defines the `PlatformDriver` seam, the platform event model with normalization and coalescing queue, the `ViewSession` frame loop with on-demand presentation throttling, and the `FakePlatformDriver` test double. `f_view` (seven native ends) and `f_view_wasm` (cjcj + JS glue) only implement the driver seam and do not duplicate the event loop or presentation skeleton.

Depends only on `f_ui`, `f_font`, `f_gfx`; pure Cangjie with no FFI, no filesystem access, no threads and no `std.time` (time comes from `driver.nowMs()`), keeping a wasm-compilable std subset.

> Overall design: [`docs/图形界面库设计.md`](../docs/图形界面库设计.md) §8 (platform layer); module spec: [`doc/spec/add-f-view-core/`](doc/spec/add-f-view-core/).

## Modules and API

| Subpackage | Responsibility | Main entry points |
| --- | --- | --- |
| `fountain::f_view_core.platform` | Driver seam, metrics, presented frames, fake platform | `PlatformDriver`, `PlatformInfo`, `WindowMetrics` (`withSize`/`withDpr`/`withSafeArea`/`withFontScale`/`withAccessibility`/`equalsMetrics`), `PresentFrame`, `FakePlatformDriver` |
| `fountain::f_view_core.events` | Raw events, normalization, input queue | `PlatformEvent` / `PlatformEventKind` (`pointerMove` / `pointerDown` / `pointerUp` / `pointerLeave` / `wheel` / `keyDown` / `keyUp` / `metricsChanged` / `focusChanged` / `redrawRequested` / `closeRequested`), `UiInput`, `normalizePointer(event, dpr)`, `normalizeKey(event)`, `InputQueue` |
| `fountain::f_view_core.session` | Session and frame loop | `ViewSession`, `SessionOptions`, `SessionStats`, `SessionFrameResult` (`Presented` / `Idle` / `Closed`), `RunResult` / `RunStop` |

The root package `fountain::f_view_core` re-exports all subpackages.

## `PlatformDriver` contract

```cangjie
public interface PlatformDriver {
    func describe(): PlatformInfo            // name and capability bits (IME/clipboard/multi-window/touch)
    func initialMetrics(): WindowMetrics     // initial metrics
    func metrics(): WindowMetrics            // current metrics (re-read on MetricsChanged)
    func prepareText(engine: TextEngine): Unit  // platform loads/registers fonts here (core never reads files)
    func pollEvents(timeoutMs: Int64): Array<PlatformEvent>  // bounded wait, never block forever
    func present(frame: PresentFrame): Unit  // present a full bitmap; must not retain it across frames
    func wakeup(): Unit                      // interrupt waiting / notify external posts
    func nowMs(): Int64                      // monotonic milliseconds for session stats
    func dispose(): Unit                     // idempotent
}
```

- `WindowMetrics`: `widthPx`/`heightPx` (physical pixels, positive), `dpr`/`fontScale` (positive), `safeArea: Insets` (vp, non-negative), `reduceTransparency`/`reduceMotion`; invalid values throw `UiException(InvalidArgument)`.
- `PlatformInfo`: `name`, `supportsIme`, `supportsClipboard`, `supportsMultiWindow`, `supportsTouch` (capability description only; the full `f_view.sys` bridge is a later change).
- Threading: driver and `ViewSession` are called on the UI main thread only; platform worker threads or JS event queues push events into their own queue and call `wakeup`, never into the core concurrently. The core holds no locks and assumes no threading.
- `present` receives `PresentFrame{bitmap, generation, widthPx, heightPx}`: `bitmap` is reused by the session, so the platform must copy/upload it before returning and must not retain it across frames.

### `FakePlatformDriver` (headless testing)

```cangjie
let driver = FakePlatformDriver(
    info: PlatformInfo(name: "fake"),
    metrics: WindowMetrics(widthPx: 400, heightPx: 300, dpr: 1.0),
    textHook: Some({ engine: TextEngine => /* optional: register fonts */ () })
)
driver.push(PlatformEvent.pointerMove(120.0, 80.0))
driver.push(PlatformEvent.pointerDown(120.0, 80.0))
driver.push(PlatformEvent.pointerUp(120.0, 80.0))
driver.setMetrics(WindowMetrics(widthPx: 800, heightPx: 600, dpr: 2.0), notify: true)
let session = ViewSession(view, driver)
let r = session.frame(timeoutMs: 0)       // "Presented"
driver.presented()                        // recorded frames
driver.lastPresented()                    // latest frame (bitmap, generation, size)
driver.wakeupCount()
driver.wasTextPrepared()
```

## Event model and normalization (`events`)

- `PlatformEvent` fields: pointer `xPx`/`yPx` (physical pixels), `button`; wheel `deltaX`/`deltaY`; keyboard `key`/`text` and `shift`/`ctrl`/`alt`/`meta`; focus `focused`; every kind has a static factory with named defaults.
- `normalizePointer(event, dpr)`: maps Move/Down/Up/Leave to `f_ui` `PointerEvent` with coordinates `xPx / dpr`, `yPx / dpr` (0 for Leave); other events return `None`; `dpr <= 0` throws `InvalidArgument`.
- `normalizeKey(event)`: maps KeyDown/KeyUp to `f_ui` `KeyEvent`; `"Space"` becomes `" "`, other names (`Tab`, `Enter`, `Escape`, `Backspace`, `Arrow*`, ...) pass through; modifiers pass through; other events return `None`.
- `InputQueue(capacity! = 1024)`: `pushPointer` / `pushKey` / `drain` / `size` / `coalescedCount` / `droppedCount`; consecutive pointer `Move` events coalesce to the latest position (a non-Move event breaks coalescing), everything else keeps strict order; when full the oldest `Move` is dropped first (otherwise the oldest item) and counted in `droppedCount`; `drain()` empties the queue while retaining cumulative counters.

## Session (`session`)

### Construction

`ViewSession(view: () -> Widget, driver: PlatformDriver, options!: SessionOptions = SessionOptions())`:

1. Creates a `TextEngine` and calls `driver.prepareText(engine)`.
2. Reads `driver.initialMetrics()`; logical viewport is `widthPx / dpr` by `heightPx / dpr`; dpr/fontScale/safe area/accessibility flags plus theme, diagnostics, limits and text engine are passed to `UiApp`.
3. `SessionOptions`: `theme` (default `Theme.light()`), `diagnosticsEnabled`, `limits`, `eventQueueCapacity`, `fontFamily: Option<String>`, `maxEventsPerFrame`.
4. Exposes `app(): UiApp`, `textEngine(): TextEngine`, `metricsSnapshot()`, `stats()`, `isClosed()`, `generationValue()`.

### Frame `frame(timeoutMs! = 0): SessionFrameResult`

1. Closed or disposed sessions return `Closed` without polling or presenting.
2. `driver.pollEvents(timeoutMs)` events are processed: pointer/key events are normalized and queued; `MetricsChanged` marks pending synchronization; `FocusChanged(false)` enqueues a pointer Leave (clears hover), `FocusChanged(true)` requests a frame; `RedrawRequested` forces a redraw; `Wheel` increments the ignored counter; `CloseRequested` stops the frame and closes the session (`Closed`, no present).
3. On `MetricsChanged` the session re-reads `driver.metrics()`: changed dpr/fontScale/safe area/accessibility call `UiApp.setEnvironment(...)`, changed logical viewport calls `UiApp.setViewport(...)`, changed physical size drops the old bitmap; unchanged metrics do no work.
4. `InputQueue.drain()` inputs are dispatched via `app.dispatchPointer` / `app.dispatchKey`.
5. `app.frame()` runs; only when first frame, bitmap size change, metrics change, forced redraw or `UiStats.paints` increased: reuse/rebuild `Bitmap(widthPx, heightPx)`, `clear()`, `CpuRasterizer().render(app.paintScene(), bitmap)`, `generation += 1`, `driver.present(...)`, returning `Presented`; otherwise counts a skipped frame and returns `Idle`.
6. `SessionStats`: `frames`, `presentedFrames`, `skippedFrames`, `eventsPolled`, `inputsDispatched`, `coalescedInputs`, `droppedInputs`, `wheelEventsIgnored`, `generation`, `lastWidthPx`, `lastHeightPx`, `lastFrameNs`, `closed`; for normal frames `frames == presentedFrames + skippedFrames`.

### Running and control

- `run(maxIterations! = 1_000_000, timeoutMs! = 16): RunResult{frames, closed, stopReason}` loops frames until closed (`RunStop.Closed`) or the iteration limit (`RunStop.IterationLimit`); without events the driver performs the bounded wait for `timeoutMs`, with no extra sleep/busy loop.
- `requestFrame()` asks `UiApp` to re-evaluate/update (e.g., after external state changes).
- `wake()` calls `driver.wakeup()` to break an idle wait (no forced redraw).
- `stop()` marks the session closed and wakes the driver; later `frame()` calls return `Closed`.
- `dispose()` is idempotent: disposes `UiApp`, drops the bitmap and calls `driver.dispose()`; no further driver presentation happens.
- The bitmap is cleared before every render so reuse never leaves ghost pixels.

## Interaction with `f_ui`: `UiApp.setEnvironment`

`f_ui` gains two additive methods:

```cangjie
app.environment(): UiEnv
app.setEnvironment(dpr!: Float64, fontScale!: Float64, safeArea!: Insets,
    reduceTransparency!: Bool, reduceMotion!: Bool)
```

- Updates DPI, font scaling, safe area and accessibility switches at runtime; non-positive `dpr`/`fontScale` or negative safe-area insets throw `UiException(InvalidArgument)` without changing the environment.
- Real changes clear cached text layouts/runs and re-measure, lay out and paint the whole tree under the new environment while preserving node identity, paths/semantics ids and focus; equal values do no extra work.
- `ViewSession` calls this during metrics synchronization, so platforms never recreate `UiApp`.

## Platform implementation guide (for `f_view` / `f_view_wasm`)

- **Native `f_view` (Linux X11 first; Windows, macOS, iOS, watchOS, Android, HarmonyOS)**: organize with `common`/`specific` + cjpm source-sets/features; the thin platform layer implements `PlatformDriver`: `pollEvents` drains a thread-safe queue / native poll and translates to `PlatformEvent`; `present` copies the bitmap in platform format (XShm, StretchDIBits, CGImage, ANativeWindow, OHNativeWindow, ...); `prepareText` reads font bytes and registers them via `f_font` `TextEngine.register`; window/DPI/safe-area/accessibility changes update `metrics()` and push `MetricsChanged`; worker threads only post events and call `wakeup`; the event loop runs on the OS main thread; shims stay minimal (`foreign func` + `@C struct` first, thin C/ObjC/Swift/JS layers only where unavoidable).
- **`f_view_wasm`**: a regular package compiled with cjcj (`wasm32-js`); JS glue turns DOM events into `PlatformEvent` (coalescing high-frequency events per rAF), hands `present` bitmaps to Canvas `putImageData`, and injects bundled font bytes through `prepareText`; the driver obeys the same contract with no core changes.
- **`f_view.sys` capabilities (later)**: clipboard, file dialogs, displays/locale, notifications, drag & drop and multi-window extend `PlatformInfo` capability bits and separate capability interfaces; they do not enter this event loop.

## Performance budgets and measurements

Environment: WSL Ubuntu-24.04, `cjc 1.3.0-alpha`, `-O2`, single-threaded headless, fixed synthetic view/fake platform; `cjpm.toml` fixes `-O2`.

| Benchmark | Scenario | Budget | Measured median | Measured P95 |
| --- | --- | --- | --- | --- |
| `view-normalize-10k` | 10,000 pointer-move events normalized and enqueued (coalesced in one frame) | <= 2 ms | 0.49 ms | 0.54 ms |
| `view-idle-1000` | 1,000 consecutive idle frames after first present (no events/dirty) | <= 3 ms | 0.23 ms | 0.24 ms |
| `view-interactive-frame` | 400x300 ~50-control view: click -> dispatch -> app frame -> render -> present | <= 8 ms | 0.69 ms | 0.73 ms |
| `view-hover-frame` | hover paint frame on the same view (no rebuild/relayout) | <= 8 ms | 0.62 ms | 0.63 ms |

How to run:

```bash
source /path/to/cangjie.sh
cd f_view_core
cjpm test --filter "FViewCoreBenchTest" --show-all-output
```

## Tests

```bash
source /path/to/cangjie.sh
cd f_view_core
cjpm test
```

21 test cases (`fountain::f_view_core`): platform events/normalization/input queue, platform driver/fake platform, session/metrics sync/present throttling/keyboard smoke, clipboard/IME/accessibility services, GPU session (`SessionOptions(preferGpu: true)` presenting through `EglGlesRenderer`), benchmarks. Includes `PlatformAccessibility` (`updateSemantics`/`announce`/`supportsNativeAnnounce`), `PlatformInfo.supportsAccessibility`, `AccessibilityMemory` native counters, `ViewSession` semantic sync on UI updates with no duplicate idle syncs, and `SessionOptions.preferGpu` selecting the EGL/GLES3 backend (CPU fallback on other targets) with GL context cleanup on `dispose()`.

## Non-goals and follow-ups

- No real platform windows/input/presentation/FFI, no font file reading, no threads (owned by `f_view` / `f_view_wasm`).
- No text editing/IME, `f_view.sys` capabilities, multi-window sessions, scrolling/animations or GPU presentation; `PlatformInfo` capability bits and `PresentFrame` leave extension points for these.
