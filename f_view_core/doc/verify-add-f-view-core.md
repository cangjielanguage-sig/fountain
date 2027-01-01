# add-f-view-core 验证报告（opsx:verify 口径）

- 变更：`add-f-view-core`（`f_view_core` 平台无关宿主核心 + `f_ui` 运行期环境更新）
- 验证时间：2027-01-01
- 证据：`f_view_core` 16/16 测试通过；基准达标（`view-normalize-10k` 0.49/0.54 ms ≤2；`view-idle-1000` 0.23/0.24 ms ≤3；`view-interactive-frame` 0.69/0.73 ms ≤8；`view-hover-frame` 0.62/0.63 ms ≤8）；`f_ui` 35/35、`f_gfx` 47/47、`f_font` 24/24 回归通过；`openspec validate add-f-view-core --strict` 通过。

## Summary

| Dimension | Status |
| --- | --- |
| Completeness | 30/30 tasks, 18 reqs（17 新 + 1 个 f-ui/runtime 增量） |
| Correctness | 18/18 ADDED reqs 在代码与测试中有落点 |
| Coherence | 设计 D1–D9 遵循；偏差（`SessionFrameResult` 三态、关闭帧计入跳过、`maxEventsPerFrame` 截断、`wake` 仅唤醒、`measureTextNode` 清空旧文本行缓存等）已回写 design.md「实现偏差与落地记录」 |

## Spec Coverage（按能力）

- `f-view-core/platform`（4 条）：`src/platform/Platform.cj`；`PlatformTest`（`WindowMetrics` 非法值/相等/with* 派生、`FakePlatformDriver` 事件队列/度量通知/文本 hook/呈现记录/时钟/wakeup/dispose）。
- `f-view-core/events`（3 条）：`src/events/Events.cj`；`EventsTest`（11 种事件工厂字段、DPR 坐标换算与非法 dpr/非输入返回 None、键名 `Space`→`" "` 与修饰键、输入队列 100 次 Move 合并/保序/容量优先丢弃 Move/全按键丢弃最旧/累计计数）。
- `f-view-core/session`（6 条）：`src/session/Session.cj`；`SessionTest` 6 例（构造首帧与选项/上限透传、事件派发/滚轮/重绘/关闭请求与后续帧、run 关闭与迭代上限/requestFrame/wake/stop、度量同步尺寸+dpr+安全区+fontScale+未变不呈现+仅视口变化、空闲不呈现/位图复用清空无残影/悬停零重建零重排/尺寸变化、键盘 Tab/Enter/Space 冒烟与统计计数/释放幂等）。
- `f-view-core/performance`（4 条）：`src/Bench_test.cj`；4 个基准用例（归一化合并 10k、空闲 1000 帧、点击/悬停交互帧、报告字段与非门禁）。
- `f-ui/runtime`（+1 条）：`UiApp.environment()`/`setEnvironment(...)`；`RuntimeTest.environmentUpdate`（dpr/fontScale 改变几何且焦点/语义 id 保持、等值无工作、安全区根区域、reduceTransparency 玻璃回退、非法值拒绝且环境不变）。

## Design Adherence

- 依赖仅 `f_ui`/`f_font`/`f_gfx`；未修改 `f_gfx`/`f_font` 公开 API；`f_ui` 仅新增两个方法；`f_view_core` 不引用 `std.fs`/`std.net`/`std.reflect`/`std.sync`/`std.time`、无 FFI/线程。
- 性能余量：归一化 0.49/2 ms；空闲 0.23/3 ms；交互 0.69/8 ms；悬停 0.62/8 ms。

## Issues

- CRITICAL：无。
- WARNING：无。
- SUGGESTION：
  1. `FakePlatformDriver` 保存 `PresentFrame` 的位图引用，而会话复用同一 `Bitmap`；测试如需回看历史帧像素应即时断言或由驱动拷贝（README 已说明驱动不得跨帧持有位图）。
  2. 单帧 `maxEventsPerFrame` 截断尚未对超出事件计数；后续 `f_view` 接入真实事件队列时按平台策略补充。
  3. `f_view`（Linux X11 等七端）与 `f_view_wasm` 作为后续独立变更实现 `PlatformDriver` 与平台薄垫片；真实窗口交互尚未验证。

## Final Assessment

无 CRITICAL 问题；3 条 SUGGESTION。可归档。
