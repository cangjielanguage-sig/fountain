# verify-add-f-gfx-transform

## 结论

`add-f-gfx-transform` 完成并验证，可归档：`f_gfx` 新增仿射变换组命令（平移/缩放/旋转/组透明），`f_ui` 接入 `Modifier.transform`、TextArea 跨行选区与行导航、Menu 锚定翻转、Tooltip 延迟显示与按下隐藏。既有与新增测试全部通过。

## 验证证据

| 范围 | 命令/环境 | 结果 |
| --- | --- | --- |
| `f_gfx` | WSL `cjpm test` | 49/49 通过（新增 `TransformGroupTest`：平移/缩放/旋转、组透明度、奇异矩阵、`Transform2D` 运算） |
| `f_ui` | WSL `cjpm test` | 82/82 通过（新增 `TransformStyleTest`、`TextAreaLineTest`、`OverlayAnchorTest`） |
| `f_view_core` / `f_view_wasm` / `f_view` / `f_font` | WSL 回归 | 见回归记录（19/4/10/24 通过） |
| wasm 编译 | WSL cjcj 0.0.9 `wasm32-js` | 编译成功（记录见提交说明/回归脚本） |
| Android 编译 | WSL nightly SDK/STDX + NDK r27d | `cjpm build --target aarch64-linux-android` 与 `cjpm test --no-run` 退出码 0 |
| 技能 | `quick_validate.py` | 通过（1.6.1） |
| OpenSpec | `openspec validate add-f-gfx-transform --strict` | 通过 |

## 行为与边界

- `f_gfx.TransformGroup`：局部离屏位图尺寸为 `rect`，子命令按局部坐标绘制；目标像素用 `transform.inverse()` 反算并双线性采样（预乘 alpha），乘以 `opacity` 后经 `writePixel` 合成（受裁剪/图层影响）；奇异矩阵直接跳过；离屏字节计入 `offscreenPeakBytes`，超 `maxOffscreenBytes` 标记 `transform_group_offscreen_limit` 降级。
- `f_ui.transform`：以节点中心为支点 `T(-c) → S → R → T(c + translate)`；scale<=0 抛 `UiException`；命中/布局仍使用未变换几何（限制）。
- TextArea：行高 20vp、等宽 8vp 近似映射并落到 rune 边界；`ArrowUp/Down` 保持行内列、`Shift+Up/Down` 扩选、`Home/End` 行首尾；逐行选区高亮/光标按行绘制；修复点击到文本末尾时 `text[size]` 越界。
- Menu：`anchorX/anchorY` 锚定，右/下溢出翻转为 `anchor - size` 并夹在视口内；绘制、命中、点击行、外部点击统一使用 `overlayRectOf`。
- Tooltip：`delayMs` 延迟显示（`tooltipRevealAtNs` + `tickTooltips` 纳入 `runFrame` 活跃条件），任意指针 Down 立即隐藏，边缘避让；`UiApp.tooltipShown(path)` 检查。

## 未纳入（延后）

- 变换后的命中/布局；精确按字形测量的文本选区（仍为等宽/行高近似）；Tooltip hover 自动探测触发（受控 `show` + `delayMs`）；拖拽与 ScrollView/List 自动滚动协同；每边边框圆角与 `Animated` 包装；HarmonyOS 编译（缺 sysroot）。
