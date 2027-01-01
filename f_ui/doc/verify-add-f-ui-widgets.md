# verify-add-f-ui-widgets

## 结论

`add-f-ui-widgets` 已按 OpenSpec 流程完成实现与验证，可归档。`f_ui` 全量 72/72 通过，平台与服务层回归全绿；Android 用官方 nightly SDK/STDX/NDK 交叉编译与测试编译通过；wasm 原生测试 4/4 与 cjcj `wasm32-js` 编译通过。HarmonyOS 编译、Apple 目标机编译、Android/wasm/Apple 运行时验收未在本机执行，已在 README 中如实标注。

## 验证证据

| 范围 | 命令/环境 | 结果 |
| --- | --- | --- |
| `f_ui` 全量 | WSL Ubuntu-24.04，`cjpm test`（`CJPM_CONFIG=/mnt/d/docs/work/cangjie/repository`） | 72/72 通过（含新增估算：盒模型/省略 4、动画运行时 5、服务 4、总览与基准 2） |
| `f_view_core` | WSL `cjpm test` | 19/19 通过（新增 IME 事件/队列、假驱动服务探测、ViewSession e2e 3 例） |
| `f_view` Linux | WSL `cjpm test`（`DISPLAY=:0` 真实窗口） | 9/9 通过（新增剪贴板缓存 + TextField 复制/粘贴 e2e） |
| `f_view` Windows | Windows 本机 cjcj 0.0.9 `cjpm test`（`-limm32`） | 8/8 通过（新增真实剪贴板往返、TextField e2e、IME 映射/能力） |
| `f_view_wasm` | WSL `cjpm test` | 4/4 通过（新增宿主剪贴板 + IME/编辑 e2e） |
| `f_font` / `f_gfx` | WSL `cjpm test` | 24/24、47/47 无回归 |
| Android | WSL nightly SDK `1.3.0-alpha.20270101001009` + android-aarch64 STDX + NDK r27d：`cjpm build --target aarch64-linux-android` 与 `cjpm test --target aarch64-linux-android --no-run` | 均退出码 0（设备运行待用户） |
| wasm 编译 | WSL cjcj 0.0.9 `linux-x64-wasm` + `stdx-0.0.9-wasm`：`cjpm build --target wasm32-js` | 成功（`f_view_wasm@fountain.wasm`，约 2.2MB） |
| HarmonyOS | 无官方 OHOS SDK/STDX | 源码与测试已写，未编译（如实标注） |
| Apple | 无 macOS/iOS/watchOS 工具链 | 源码、薄垫片与测试用例齐全，目标机编译（如实标注） |
| 技能 | `quick_validate.py` / `release_engine.py`（version,syntax,compat,smoke） | 通过，版本 1.5.0 |
| OpenSpec | `openspec validate add-f-ui-widgets --strict` | 通过（仅 1 条长需求文本 warning） |

基准（`UiBenchTest` + `OverviewAndServicesBenchTest`，`runUiBench` 采样，预算断言均通过）：

- `ui-transition-frame-16ms`：预算 8.0ms（过渡帧推进）。
- `ui-style-color-toggle`：预算 4.0ms；断言颜色切换后 `stats().layouts` 不增加（不触发重排）。
- 过渡 settled 后推进时钟并再次 `frame()`，`stats().paints` 不变（空闲停帧）。
- 既有 `UiBenchTest`（增量更新/悬停/冷挂载）无回归。

## 与规格的偏差与说明

- 动画「控件过渡动画」：实现 Dialog/Menu/Tooltip 打开淡入与通用 `Modifier.transition`；Accordion/BladeView/Tabs/List/Table 的默认内部过渡未实现（规格已按实际交付更新）。
- 样式「HTML/CSS/JS 级表现力」：已实现每边 padding/margin/单边 border、横向线性渐变、背景图、裁剪、textAlign、Ellipsis 省略、状态样式扩展；变换（translate/scale/rotate）、径向渐变、每边边框圆角未实现（规格已改写为实际交付范围，design 中列为延后项）。
- 服务：Linux 剪贴板为进程内缓存（跨应用 X11 CLIPBOARD 选择协议未实现），`supportsIme=false`；`PlatformClipboard`/`PlatformIme` 不提供默认方法体，改由 `ClipboardText` 静态方法提供 UTF-8 文本便捷读写（规格已更新）。
- 浮层：Dialog/Menu/Tooltip 仍为受控内联绘制（无独立 overlay 根/焦点陷阱/遮罩层），拖拽在打开 Dialog 时被禁止；列入延后项。
- 文本编辑：未实现鼠标点选/拖选、跨行选区；Shift 扩选/Ctrl+C/X/V/IME 已实现并有测试。

## 交付物

- 代码：`f_ui/src/{text/TextEdit.cj, text/TextCodec.cj, animation/Anim.cj, services/Services.cj, widgets/Controls.cj, widgets/Navigation.cj, widgets/Collections.cj, widgets/DragDrop.cj, style/Style.cj, theme/Theme.cj, runtime/UiApp.cj, runtime/Types.cj, events/Events.cj}` 及测试；`f_view_core/src/{events/Events.cj, platform/Platform.cj, session/Session.cj, Services_test.cj}`；`f_view/src/{PlatformLinux.cj, PlatformWindows.cj, PlatformAndroid.cj, PlatformHarmony.cj, PlatformMacOS.cj, PlatformIOS.cj, Mobile_test.cj, Apple_test.cj}`、`f_view/shim/*.m`；`f_view_wasm/src/*`、`js/f_view_wasm.js`、`wasm_adapter/WasmJsHost.cj`；`f_ui/cjpm.toml`（`charset4cj` 1.0.5）、`f_view/cjpm.toml`（`-limm32`）。
- 文档：`f_ui/doc/progress-add-f-ui-widgets.md`、各模块 README 中英、根 README 中英、技能 `designing-and-building-gui` 1.5.0、规格副本 `f_ui/doc/spec/add-f-ui-widgets/`。
