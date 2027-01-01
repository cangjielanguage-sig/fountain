# Proposal: add-gui-completeness

## Why

补齐上一轮已明确列出的 GUI 能力缺口：输入控件无滚动视口/密码选区高亮；Tooltip 不能挂到任意目标、hover 无淡入、浮层无 z-index/多浮层栈；拖拽自动滚动无横向/加速/惯性；圆角不支持百分比与椭圆且不参与过渡；Animated 仅标量且无弹簧/基准；f_font 无连字/Bidi/竖排；缺完整 CSS 解析、RTL、`@Widget` 宏、平台无障碍桥与 GPU 绘制抽象。同时要求各端能力对齐（平台服务接口与构建验证）。

## What Changes

- 文本输入：TextField 横向滚动、TextArea 横纵滚动视口与光标自动可见；密码模式按 `*` 布局绘制选区高亮。
- 浮层：`Tooltip(target, message, delayMs)` 包装任意目标自动探测；Tooltip 显示淡入；`Modifier.zIndex` 支持浮层按 z 排序与多浮层栈（模态取最高 z）。
- 拖拽自动滚动：`ScrollView` 增加横向滚动；拖拽自动滚动支持横纵边缘、按住加速曲线与释放惯性。
- 圆角：`borderRadiusEachPercent` 百分比圆角与 `borderRadiusElliptical` 椭圆圆角（CSS 半径 clamp），四角半径纳入 `Modifier.transition` 逐角动画。
- Animated：新增 `AnimatedColor`/`AnimatedTransform`/`AnimatedSize` 与 `spring` 弹簧参数，补动画帧性能基准。
- f_font：GSUB 连字子集、简化 Bidi 行重排、竖排 `WritingMode.Vertical`（布局与 TextRunBuilder）；f_ui 暴露 `Modifier.verticalText()`。
- CSS 与 RTL：`StyleSheet` 解析器（选择器/组合器/伪类/自定义属性/`!important`/常用属性映射为 `Modifier`）与 `UiEnv.layoutDirection` RTL 布局/文本对齐。
- `@Widget` 宏：`fountain::f_ui.macros` 注解宏，允许省略返回类型与 `return`。
- 平台：`f_view_core` 新增 `PlatformAccessibility` 接口与 `ViewSession` 语义同步，各平台/假驱动对齐能力位与内存实现；f_gfx 新增 `GpuCommandEncoder`/`Painter` 批编码抽象（保留 CPU 光栅化）。
- 文档/技能/OpenSpec 验证记录同步。

## Impact

- 涉及 `f_ui`、`f_font`、`f_gfx`、`f_view_core`、`f_view`、`f_view_wasm` 及技能/README；所有新能力附确定性测试。
