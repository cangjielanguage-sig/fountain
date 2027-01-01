# add-f-ui 验证报告（opsx:verify 口径）

- 变更：`add-f-ui`（`f_ui` 声明式 UI 内核）
- 验证时间：2027-01-01
- 证据：`f_ui` 34/34 测试通过；3 项基准达标（`ui-incremental-1000` 1.71/2.56 ms ≤4；`ui-hover-paint-1000` 0.42/0.55 ms ≤2；`ui-cold-mount-1000` 11.52/12.16 ms ≤20）；`f_gfx` 47/47、`f_font` 24/24 回归通过；`openspec validate add-f-ui --strict` 通过。

## Summary

| Dimension | Status |
| --- | --- |
| Completeness | 57/57 tasks, 37 reqs |
| Correctness | 37/37 ADDED reqs 在代码与测试中有落点 |
| Coherence | design D1–D14 遵循；偏差（`bindingOf` 顶层工厂、`Equatable` 约束、`Listener`/`Fragment`/`Flex` 扩展、布局算法位于 runtime、诊断类型移至 theme、`Vp(...)` 构造等）已回写 design.md「实现偏差与落地记录」 |

## Spec Coverage（按能力）

- `f-ui/reactive`（6 条）：`src/reactive/Reactive.cj`；`ReactiveTest` 6 例（读写与版本、相等/自定义/永不相等策略与 `modify`、Computed 懒求值/无 glitch/动态依赖、batch/untracked/异常、Effect 合并/自触发/重入上限、Scope 释放与订阅归零）。
- `f-ui/binding`（5 条）：`src/binding/Binding.cj`；`BindingTest` 4 例（方向/转换/等值不写回、校验失败与异常/校验器抛异常、投影合并与保留字段、OnCommit 暂存/取消/提交）。
- `f-ui/layout`（6 条）：`src/layout/Types.cj` 与 `src/runtime/UiApp.cj` 布局；`LayoutTest` 7 例（约束/单位、Flex 间距/对齐/权重/Spacer、Stack/Grid/AspectRatio、断点/安全区/字体缩放 200%、文本测量缓存/缺失字体回退/截断诊断、溢出诊断与节点/深度上限）。
- `f-ui/theme-style`（5 条）：`src/theme/Theme.cj`、`src/style/Style.cj`；`ThemeStyleTest` 6 例（默认主题与 AA 对比度、ThemeScope 与 ThemeController 切换、缺失 token 回退与诊断、Modifier 顺序/阶段/布局规格、样式优先级与状态叠加、玻璃映射/顺序/减少透明回退）。
- `f-ui/runtime`（10 条）：`src/widgets/Widgets.cj`、`src/events/Events.cj`、`src/runtime/*`；`RuntimeTest` 7 例（控件不可变/ForEach 按键复用/分支 key 变化、订阅捕获与分支/删除释放、帧脏标记与增量/无工作帧/同批合并、悬停零重建零重排与指针点击/禁用/捕获消费/冒泡、命中顺序与层叠、焦点 Tab/Shift+Tab/Enter/重建保持/删除焦点节点/键盘冒泡、语义树/确定性/诊断开关输出一致）。
- `f-ui/performance`（5 条）：`src/UiBench_test.cj`、`UiStats`；`UiBenchTest` 4 例（增量预算与未变节点零测量/布局计数有限、悬停绘制预算与零重建/零布局/零测量、冷挂载预算与文本测量≤节点数且仅 A/B/标签样式未命中、报告字段与非门禁标记）。

## Design Adherence

- D1–D14 实现；偏差已在 design.md 记录。依赖仅 `f_gfx`、`f_font`；不修改二者公开 API；不读文件系统；无平台代码。
- 实测性能余量：增量 1.71 ms / 预算 4 ms；悬停 0.42 ms / 预算 2 ms；冷挂载 11.52 ms / 预算 20 ms。

## Issues

- CRITICAL：无。
- WARNING：无。
- SUGGESTION：
  1. 首帧 `view()` 每帧值构造（1100 个短生命周期 Widget）成本随树规模线性，后续如需更大规模可评估节点级视图切片或宏级记忆化（需改设计）。
  2. `paint` 当前每次全树重建 `DrawScene`；悬停预算已达标（0.6 ms），若后续节点数大幅增加可叠加稳定 commandId + `replaceCommand` 局部更新。
  3. `@Widget` 尾随 lambda 语法糖、文本编辑/IME、浮层/动画、滚动/虚拟化与 CSS/RTL 按设计留待后续变更。

## Final Assessment

无 CRITICAL 问题；3 条 SUGGESTION。可归档。
