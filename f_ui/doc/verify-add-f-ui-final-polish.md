# 验证记录：add-f-ui-final-polish

## 范围

收尾 `add-f-gfx-transform` 延后的六项体验缺口（均位于 `f_ui`，未改动 `f_gfx`/`f_font`/`f_view*` 平台代码）：

1. 变换后的命中测试（`nodePaintTransform` 逆矩阵映射，绘制与命中共用矩阵）。
2. 按字形精确测量的文本选区/光标（`TextMeasurer`/`ParagraphLayout` advance 与行高，缺字体回退 8vp/20vp；`caretRectOf` 查询）。
3. Tooltip hover 自动探测（`Tooltip(..., hover: Bool = false)`，延迟、移出取消/隐藏、按下隐藏且移出前不复现、再进入重新计时；受控 `show` 保留）。
4. 拖拽与 `ScrollView`/`List`/`TableView` 自动滚动协同（边缘 28vp、4~8vp/步，移动与每帧推进，事件前同步布局使 DropTarget 命中使用最新滚动位置）。
5. 每边边框圆角（`Modifier.borderRadiusEach`、`CornerRadii`、`ResolvedStyle.radius*Px`；四角路径绘制 + CSS 半径 clamp；统一 `borderRadius` 仍写四角）。
6. `Animated` 包装（`WidgetKind.Animated`、`Animated(target, builder, spec, key)`；`TransitionSpec`/`EasingKind` + UI 时钟，目标变化从当前显示值续接，`reduceMotion`/零时长直达终值，收敛停帧）。

## 新增/修改文件

- 新增：`f_ui/src/widgets/Animated.cj`、`f_ui/src/runtime/Polish.cj`、`f_ui/src/FinalPolish_test.cj`、`f_ui/doc/verify-add-f-ui-final-polish.md`、`f_ui/doc/spec/add-f-ui-final-polish/**`。
- 修改：`f_ui/src/runtime/UiApp.cj`、`f_ui/src/runtime/Types.cj`、`f_ui/src/style/Style.cj`、`f_ui/src/widgets/{Widgets.cj,Controls.cj,Navigation.cj}`、`f_ui/README.md`、`f_ui/README_en.md`、根 `README.md`/`README_en.md`、`skills/designing-and-building-gui/*`（升至 1.7.0）。

## 测试与回归结果

| 范围 | 命令/方式 | 结果 |
| --- | --- | --- |
| `f_ui` 全量（含新增 12 个用例：`TransformHitTest` 2、`GlyphTextSelectionTest` 3、`TooltipHoverAutoTest` 1、`DragAutoScrollTest` 2、`PerCornerRadiusTest` 2、`AnimatedWrapperTest` 2） | WSL Ubuntu-24.04 `cjpm test` | 94/94 通过 |
| `f_gfx` | WSL `cjpm test` | 49/49 通过 |
| `f_font` | WSL `cjpm test` | 24/24 通过 |
| `f_view_core` | WSL `cjpm test` | 19/19 通过 |
| `f_view_wasm` | WSL `cjpm test` | 4/4 通过 |
| `f_view`（Linux X11） | WSL `cjpm test` | 10/10 通过（首次并发跑全模块回归时 `linuxX11ClipboardCrossDriver` 1s 超时失败，单独重跑 10/10 通过） |
| `f_view`（Windows cjcj） | Git Bash 调 cjcj `cjpm.exe test` | 8/8 通过 |
| Android 交叉编译（`f_view` 及依赖） | nightly SDK/NDK `cjpm build --target aarch64-linux-android` | exit=0，产出 `libf_view@fountain.so` 等 |
| Android 测试编译 | nightly `cjpm test --target aarch64-linux-android --no-run` | exit=0（单独执行；此前与 wasm cjcj 构建并发时出现 `androidPointerKind` 未声明，串行重跑通过） |
| wasm（cjcj 0.0.9 `wasm32-js`） | `wsl-wasm-cjcj.sh` | `cjpm build success` |
| 技能校验 | `quick_validate.py`、`release_engine.py --step version,syntax,compat,smoke` | 通过（1.7.0 一致） |

## 未验证/遗留边界

- HarmonyOS 仍缺 OpenHarmony sysroot（未编译）；Android 设备、wasm 浏览器与 Apple 目标机运行仍待用户实机执行。
- 变换命中按绘制变换逆矩阵判定；`nodeBounds`/布局/语义包围盒保持布局几何。
- 密码模式按 rune 映射为 `*` 并保留换行偏移；文本布局仍受 `f_font` 逐码点水平 LTR 整形限制。
- Tooltip hover 触发区为 Tooltip 节点自身布局盒，不是对任意包装子控件的自动探测；浮层仍按树序绘制。
- 每边圆角不参与 `Modifier.transition` 的半径动画；`Animated` 仅插值标量 `Float64` 并逐帧重建子控件（无颜色/变换/弹簧插值）。
- 拖拽自动滚动为固定 4~8vp/步进，无速度惯性/加速曲线。
