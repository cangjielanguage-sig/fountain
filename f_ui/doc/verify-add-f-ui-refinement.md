# verify-add-f-ui-refinement

## 结论

`add-f-ui-refinement` 已完成并验证，可归档。补齐了 `add-f-ui-widgets` 的延后项（鼠标选区、滚轮/滚动条/10k List、独立浮层模态语义、径向渐变、控件微过渡、Linux X11 CLIPBOARD 协议），并完成 `add-f-view` 文档、技能与验证收尾（HarmonyOS 编译因缺 sysroot 明确记录为阻塞）。

## 验证证据

| 范围 | 命令/环境 | 结果 |
| --- | --- | --- |
| `f_ui` 全量 | WSL Ubuntu-24.04 `cjpm test` | 78/78 通过（新增 `Interaction2Test` 5 例 + `OverlayInfraTest` 2 例） |
| `f_view` Linux | WSL `cjpm test`（`DISPLAY=:0`） | 10/10 通过（新增 `linuxX11ClipboardCrossDriver` 双驱动真实 X11 剪贴板往返） |
| `f_view` Windows | 本机 cjcj 0.0.9 `cjpm test` | 8/8 通过（含真实剪贴板/IME 映射） |
| `f_view_core` | WSL `cjpm test` | 19/19 通过（滚轮改为转发，`wheelEventsDispatched` 断言） |
| `f_view_wasm` | WSL `cjpm test` | 4/4 通过 |
| `f_font` / `f_gfx` | WSL `cjpm test` | 24/24、47/47 无回归 |
| Android | 官方 nightly SDK/STDX + NDK r27d：`cjpm build --target aarch64-linux-android`、`cjpm test --target aarch64-linux-android --no-run` | 均退出码 0 |
| wasm 编译 | cjcj 0.0.9 `cjpm build --target wasm32-js` | 成功（`f_view_wasm@fountain.wasm` ≈2.2MB） |
| HarmonyOS | 官方 nightly OHOS SDK/STDX 已装；`cjpm build --target aarch64-linux-ohos` | 编译阶段通过，链接失败：缺 OHOS sysroot（`crtn.o`/`crti.o`/`libc`/`libm`） |
| 技能 | `quick_validate.py` / `release_engine.py` | 通过，版本 1.6.0 |
| OpenSpec | `openspec validate add-f-ui-refinement --strict`、`add-f-view --strict` | 通过 |

基准（`runUiBench` 预算断言通过）：`ui-list-10k-scroll-frame`（6ms，10,000 项 List 滚动帧）、`ui-transition-frame-16ms`（8ms）、`ui-style-color-toggle`（4ms，且 `layouts` 不增）、既有 `UiBenchTest` 无回归。

## 与规格的偏差

- 文本鼠标定位采用等宽 8vp 近似（与既有光标/选区绘制一致），未做按字形测量的精确命中；跨行选区仍未实现。
- 浮层绘制顺序为树序；Menu 锚定翻转与 Tooltip hover 延迟未实现。
- CSS 变换（translate/scale/rotate）需 `f_gfx` 增加仿射变换命令，本次未实现；径向渐变已实现。
- HarmonyOS 编译需额外下载约 2.6GB OpenHarmony 公共 SDK 或 NDK sysroot；本次已安装官方 SDK/STDX 并记录失败证据，未声称通过。
