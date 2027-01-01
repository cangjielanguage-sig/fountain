# 验证记录：add-gui-completeness

## 范围

一次性补齐上一轮列出的全部能力缺口并对齐各端：

- `f_ui`：TextField/TextArea 视口滚动与密码选区高亮；`Tooltip(target,...)` 目标包装 + 淡入 + `Modifier.zIndex` 多浮层栈；拖拽四边自动滚动/加速/惯性 + ScrollView 横向滚动；百分比/椭圆圆角与逐角过渡；`AnimatedColor/Transform/Size`、弹簧与 `ui-animated-frame-16ms` 基准；`StyleSheet` 解析器、`LayoutDirection.Rtl`、`@Widget` 宏、`Modifier.verticalText()`。
- `f_font`：GSUB lookupType 4 连字、简化 Bidi 视觉重排、`WritingMode.Vertical` 布局与 TextRunBuilder 竖排坐标。
- `f_gfx`：`GpuCommandEncoder`/`GpuEncodedScene`/`GpuDrawBatch` 批编码与统计（CPU `CpuRasterizer` 继续作为渲染后端）。
- `f_view_core` 与平台驱动：`PlatformAccessibility`、`PlatformInfo.supportsAccessibility`、`ViewSession` 语义同步/播报；Fake、Linux、Windows、Android、Harmony、macOS、iOS、watchOS、wasm 驱动接口与内存实现对齐。
- 文档/技能：`f_ui`/`f_font`/`f_gfx`/`f_view_core` 中英 README、根 README、技能 `designing-and-building-gui` 1.8.0。

## 测试与构建结果

| 范围 | 结果 |
| --- | --- |
| `f_ui`（WSL `cjpm test`，含新增 12 个用例） | 106/106 通过 |
| `f_font`（WSL，含新增 3 个用例） | 27/27 通过 |
| `f_gfx`（WSL，含新增 1 个用例） | 50/50 通过 |
| `f_view_core`（WSL，含新增无障碍用例） | 20/20 通过（idle 1000 帧基准通过） |
| `f_view` Linux（WSL，X11 实窗口测试） | 10/10 通过（首次运行遇 X11 剪贴板跨驱动超时，单独重跑 10/10） |
| `f_view` Windows（cjcj `cjpm.exe test`） | 8/8 通过 |
| `f_view_wasm`（WSL `cjpm test`） | 4/4 通过 |
| Android（nightly SDK/NDK，`cjpm build --target aarch64-linux-android`） | exit=0，产出 `libf_view@fountain.so` 等 |
| Android 测试编译（`cjpm test --target aarch64-linux-android --no-run`） | exit=0 |
| wasm（cjcj 0.0.9 `wasm32-js`） | `cjpm build success` |
| 技能校验（`quick_validate.py` / `release_engine.py`） | 通过（1.8.0） |

## 未验证/剩余边界

- HarmonyOS 仍因缺少 OpenHarmony sysroot 未编译；仅完成驱动接口/内存实现代码对齐。
- Android 设备运行、wasm 浏览器运行、Apple 目标机（macOS/iOS/watchOS）编译与运行仍待用户实机验证。
- `StyleSheet` 为常用 CSS 子集（不支持 `@media`、`calc()`、继承、完整 CSS3 选择器与级联层）。
- GSUB 仅 lookupType 4 连字（不区分 script/feature）；Bidi 为简化 UAX#9 强字符 run 算法（无嵌入/隔离控制）；竖排为字形垂直堆叠（不旋转、不读 `vmtx`）。
- `GpuCommandEncoder` 产出保守包围盒四边形批次统计，未实现真实硬件 GPU 后端；`PlatformAccessibility` 为平台对齐的内存语义记录/播报接口，未接系统原生无障碍 API。
- Tooltip 包装以目标布局盒为触发区；CSS z-index 仅作用于浮层稳定排序；`Animated` 多类型按逐帧重建子控件实现（弹簧仅标量）。
