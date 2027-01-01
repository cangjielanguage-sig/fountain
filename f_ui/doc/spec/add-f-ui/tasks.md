# Tasks

> 严格 TDD：每个行为任务先写失败测试并确认 Red（功能缺失/断言不满足，不是编译错误或拼写错误），再最小实现转 Green，必要时重构保持绿；测试绿后才勾选。测试/构建在 WSL Ubuntu-24.04 下 `source cangjie.sh` 后执行；新增 `.cj` 文件均带 Apache-2.0 版权头（年份取新建年，放 `package` 之前）；性能基准用 `-O2`、单线程、headless；测试用合成字体/合成树，不提交外部字体二进制。

## 1. 模块骨架与依赖

- [x] 1.1 新建 `f_ui/` 模块目录与 `cjpm.toml`（参照 `f_gfx/cjpm.toml`：`cjc-version = "1.3.0"`、`version = "1.3.2036"`、`name = "f_ui"`、`organization = "fountain"`、`output-type = "dynamic"`、`compile-option = "--dy-std -O2"`、目标段对齐；`[dependencies]` 仅 `fountain::f_gfx` 与 `fountain::f_font` 的 path 依赖），并建子包空骨架（`reactive` / `binding` / `theme` / `style` / `layout` / `widgets` / `events` / `runtime` / 门面）。验证：WSL 下 `cjpm build` 成功、无循环依赖、不依赖 `f_base`/`f_svg`/`std.fs`。
- [x] 1.2 `.modules` 的 `[include]` 在 `f_font` 后追加 `f_ui`；确认根 `cjpm.toml` 聚合依赖不动。验证：`git diff .modules` 仅新增一行、根 `cjpm.toml` 无改动。
- [x] 1.3 创建 `f_ui/README.md` 与 `README_en.md` 初版骨架（职责、子包、依赖、声明式示例、性能预算、非目标与边界）。验证：中英文结构一致，覆盖性能第一优先/仓颉原生/不用 C++/不依赖 `f_svg` 约束。
- [x] 1.4 在 WSL 记录 `f_ui` 骨架的 `cjpm build` 与 `cjpm test` 基线。验证：命令输出存档到交付说明。

## 2. 响应式内核（`reactive`）

- [x] 2.1 写 `Readable` / `Signal` 测试（读写、版本递增、订阅者通知、`Readable` 不暴露写入），再实现接口、信号与订阅登记。验证：断言通过。
- [x] 2.2 写判等策略测试（默认每次写入通知、自定义比较器相等抑制、永不相等策略、`modify` 强制通知且异常不通知），再实现比较策略与 `modify`。验证：断言通过。
- [x] 2.3 写 `Computed` 测试（懒求值/缓存、同批多上游只重算一次无 glitch、动态依赖切换清空旧依赖），再实现推导图、版本戳与追踪上下文。验证：断言通过。
- [x] 2.4 写 `batch` / `untracked` 测试（嵌套 batch 合并通知与去重、batch 内异常后仍结束、untracked 不建依赖），再实现批次深度、待通知集合与追踪暂停。验证：断言通过。
- [x] 2.5 写 `Effect` 测试（脏了才执行、同批多次写入合并、执行中改自身依赖再执行一次不溢出、重入超限终止并报告），再实现副作用调度与重入保护。验证：断言通过。
- [x] 2.6 写 `Scope` 测试（域释放取消订阅与副作用、重复释放安全、嵌套子域联动、订阅计数归零、按 id 精确退订），再实现域、释放与资源列表。验证：断言通过。

## 3. 绑定（`binding`）

- [x] 3.1 写 `Binding` 基础测试（读/写、默认 `OneWay` 只读、显式 `TwoWay` 写回、映射转换 `Int64↔String`），再实现绑定类型与工厂。验证：断言通过。
- [x] 3.2 写写回前判等与防回声测试（等值不写不通知、源更新不触发写回），再实现判等与防回声状态。验证：断言通过。
- [x] 3.3 写校验与失败保留测试（非法输入不覆盖源且记录错误、后续合法清除错误、校验器异常视同失败），再实现校验结果与错误状态。验证：断言通过。
- [x] 3.4 写投影测试（字段投影写回保留其他字段、同批多投影写回合并为一次通知），再实现投影绑定。验证：assert 通过。
- [x] 3.5 写写回时机测试（立即策略、提交策略暂存候选、取消丢弃、提交成功/失败），再实现策略状态机。验证：断言通过。

## 4. 主题与样式（`theme` / `style`）

- [x] 4.1 写主题 token 测试（语义色、字阶、间距、圆角、阴影、glassSurface 字段、`Theme.light()`/`Theme.dark()` 默认完整、默认文本/背景色对 AA 对比度），再实现 token 类型与默认主题。验证：token 断言与对比度测试通过。
- [x] 4.2 写主题作用域测试（`ThemeScope` 覆盖子树、外层不受影响、缺失扩展 token 回退默认并记录诊断），再实现主题上下文与解析。验证：断言通过。
- [x] 4.3 写 `Modifier` 测试（`padding`/`background`/`border`/`borderRadius`/`width`/`height`/`size`/`align`/`opacity`/`glass`/`then`、链式后写覆盖前写、阶段标记组合、纯绘制修饰不触发 layout），再实现修饰器值对象与阶段标记。验证：断言通过。
- [x] 4.4 写角色样式与状态叠加测试（角色默认值、局部 Modifier 覆盖、状态优先级 disabled > press > focus > hover、只覆盖已声明属性），再实现样式解析。验证：断言通过。
- [x] 4.5 写玻璃材质测试（主题参数映射 `f_gfx` `GlassStyle`、减少透明效果/质量 Off 回退不透明并计数、前景文本位于玻璃之上清晰），再实现玻璃样式解析与回退。验证：断言通过。

## 5. 布局（`layout`）

- [x] 5.1 写 `Constraints` 与 `UiEnv` 单位换算测试（松/紧约束、min>max 与负尺寸拒绝、vp/px/fp 按 dpr/fontScale 换算），再实现约束与环境。验证：断言通过。
- [x] 5.2 写 `Row`/`Column`（Flex）测试（gap/padding、flex 权重分配、justify 各模式、align 各模式含 Stretch、超出截断并记溢出），再实现 Flex 度量与布局。验证：断言通过。
- [x] 5.3 写 `Stack` 九宫格对齐与 `Grid` 等宽/行高/自动折行/非法列数测试，再实现 Stack 与 Grid 布局。验证：断言通过。
- [x] 5.4 写 `Spacer` 与 `AspectRatio` 测试（弹性占位、按比例在约束内求尺寸、约束夹紧），再实现。验证：断言通过。
- [x] 5.5 写断点与安全区测试（320/768/1024 → compact/medium/expanded、安全区收缩根内容、根紧约束），再实现断点与安全区。验证：断言通过。
- [x] 5.6 写文本测量接入测试（合成字体 `f_font` 布局、`wrap: true` 换行高度、`wrap: false` 截断诊断、缺失字体回退占位并记录诊断、200% fontScale），再实现 `TextMeasurer` 与回退。验证：断言通过。
- [x] 5.7 写布局/文本测量缓存测试（内容/约束/样式变化才失效、未变子树重排不重新测量文本、缓存条目上限），再实现两级缓存与计数。验证：断言通过。
- [x] 5.8 写节点/深度上限测试（超过 `UiLimits` 抛 `LimitExceeded`），再实现检查与诊断。验证：断言通过。

## 6. 控件与运行时（`widgets` / `runtime`）

- [x] 6.1 写 `Widget` 值与构造器测试（`Text`/`Button`/`Row`/`Column`/`Stack`/`Grid`/`Spacer`/`AspectRatio`/`ThemeScope`/`Canvas`/`Keyed`/`ForEach` 不可变、默认参数、`ForEach` 键提取），再实现控件值模型与构造器。验证：断言通过。
- [x] 6.2 写保留节点与键复用测试（同 key 同类型复用身份与节点作用域、key/类型变化重建并卸载旧节点、`ForEach` 重排/插入保留身份、删除释放），再实现 `Node` 与协调器。验证：断言通过。
- [x] 6.3 写脏标记与帧生命周期测试（状态写入标脏、无工作帧不调用 view/布局/绘制、同一批多写入一帧完成、仅受影响节点标 layout/paint、悬停只标 paint），再实现 `UiApp.frame()` 与三级脏标记。验证：断言通过。
- [x] 6.4 写订阅捕获与卸载测试（重建不累积订阅、分支切换释放旧依赖、根置空后订阅归零），再实现节点 `Scope` 接管依赖与对账释放。验证：断言通过。
- [x] 6.5 写 `UiStats`/`UiLimits`/诊断开关测试（计数与实际一致、诊断关闭不更新且输出一致、节点上限与效果重入上限错误类型），再实现统计、上限与异常类型。验证：断言通过。
- [x] 6.6 写 `ThemeScope`/主题切换与视图重建测试（切换主题信号后配色更新、控件声明不变），再实现主题接入运行时。验证：断言通过。

## 7. 事件、焦点与语义（`events` / `runtime`）

- [x] 7.1 写命中测试（矩形包含、层叠取上层、父裁剪/边界外不命中、控件局部坐标、被禁用按钮仍可参与父级冒泡但不可激活），再实现命中遍历。验证：断言通过。
- [x] 7.2 写指针事件三阶段派发测试（捕获→目标→冒泡、消费停止、点击触发与按下/抬起同目标判定、移出后抬起不触发），再实现派发与指针状态。验证：断言通过。
- [x] 7.3 写 hover/press 交互态测试（移入移出/按下抬起更新状态并只标 paint），再实现交互状态与脏标记联动。验证：断言通过。
- [x] 7.4 写焦点管理测试（Tab/Shift+Tab 顺序与跳过禁用、循环、焦点回调、重建保持焦点、删除焦点节点后转移/清空、语义焦点同步），再实现 `FocusManager`。验证：断言通过。
- [x] 7.5 写键盘测试（Enter/Space 激活焦点按钮并消费、键盘事件沿焦点链冒泡、非焦点节点不直接接收），再实现键盘派发。验证：断言通过。
- [x] 7.6 写语义树测试（角色/标签/状态/包围盒与布局一致、节点身份稳定、删除后消失、Canvas 角色），再实现语义导出。验证：断言通过。

## 8. 绘制输出（`runtime`）

- [x] 8.1 写绘制场景测试（背景圆角、边框、阴影、padding、透明度/裁剪命令、子节点绘制顺序、`Stack` 后绘制在上），再实现节点绘制到 `f_gfx` `Canvas`。验证：场景指令断言通过。
- [x] 8.2 写文本绘制测试（`Text`/`Button` 经 `f_font` 布局与 `TextRunBuilder` 输出 `TextRun` 并用 `drawText`；合成字体像素断言；缺失字体不崩溃），再实现文本节点绘制。验证：像素/场景断言通过。
- [x] 8.3 写玻璃绘制测试（玻璃面板 + 前景文本顺序正确、减少透明效果时使用不透明回退）、`Canvas` 自定义绘制测试（回调只读、绘制在背景后），再实现。验证：像素/场景断言通过。
- [x] 8.4 写 headless 渲染确定性测试（相同视图/状态/视口两次 `renderToBitmap` 逐字节一致、`DrawScene` 命令一致）与悬停后绘制更新测试，再实现 `renderToBitmap`/场景更新。验证：确定性断言通过。
- [x] 8.5 写 paint 局部更新测试（悬停仅替换受影响节点指令/不重建未变指令，若实现场景重建则先测量再优化），再实现稳定 `commandId` 与场景更新策略。验证：场景正确且 `UiStats.paints` 合理增加。

## 9. 性能基准与门禁（`bench`）

- [x] 9.1 建立 `f_ui` 基准夹具（固定约 1000 节点合成树 + 合成字体、预热、≥5 次采样、中位数/P95、报告字段、`-O2` 单线程 headless、非 `-O2` 标记非门禁），先写报告字段/判定测试再实现。验证：基准可运行并输出报告字段。
- [x] 9.2 实现增量更新基准 `ui-incremental-1000` 并断言中位数 ≤4 ms 且未变节点文本测量/布局次数不增；超预算先优化并记录。验证：`-O2` 下通过并记录数据。
- [x] 9.3 实现交互态基准 `ui-hover-paint-1000` 断言中位数 ≤2 ms 且 `rebuilds==0`、`layouts==0`、`textMeasureCount` 不增。验证：`-O2` 下通过并记录数据。
- [x] 9.4 实现冷挂载基准 `ui-cold-mount-1000` 断言中位数 ≤20 ms 且每个文本节点单帧测量 ≤1 次。验证：`-O2` 下通过并记录数据。
- [x] 9.5 运行全部基准并归档中位数/P95 到 README 与交付说明；同时运行 `f_gfx`、`f_font` 既有测试确认无回归。验证：全部达标、既有模块不受影响。

## 10. 文档与配套技能

- [x] 10.1 完成 `f_ui/README.md` 与 `README_en.md`（子包/API 摘要、视图函数与控件集、响应式/绑定/布局/主题样式/事件焦点/语义/诊断、非目标、示例、性能预算与实测）；中英同步。验证：章节与要点一致。
- [x] 10.2 同步根 `README.md` / `README_en.md`（场景表与模块小节登记 `f_ui`）与 `.modules`；不改根 `cjpm.toml`。验证：中英同步、diff 清晰。
- [x] 10.3 更新 `skills/designing-and-building-gui`（升至 1.3.0）：`references/fountain-gui.md` 里程碑表把 `f_ui` 标为已实现并新增「声明式界面与布局（f_ui）」章节（视图函数/控件集/主题与状态/断点安全区/事件焦点/语义树/自适应验收矩阵/性能预算）；`SKILL.md` 相关条目同步；记录 RED 基线（改造前无 `f_ui` 指南）与 GREEN；更新 `references/VERSION.txt` 与 `CHANGELOG.md`。验证：`quick_validate.py` 与 `release_engine.py` 通过。
- [x] 10.4 确认 `f_ui/doc/spec/add-f-ui/` 副本与 `openspec/changes/add-f-ui/` 一致（proposal / specs / design / tasks 四件套，含 6 份 spec）。验证：目录结构与文件齐全、内容一致。

## 11. 集成验证与 OpenSpec 收尾

- [x] 11.1 运行 `f_ui` 全量单测与基准，确认全绿并记录命令/输出摘要；运行 `f_gfx`、`f_font` 全量测试确认未受影响。验证：测试与基准输出存档。
- [x] 11.2 运行 `openspec validate add-f-ui --strict` 与 `opsx:verify`；CRITICAL 清零，WARNING/SUGGESTION 记录并交用户决定。验证：校验/验证报告无 CRITICAL。
- [x] 11.3 按仓库交付流程提交、推送；执行 `opsx:archive` 归档并用最终版覆盖更新 `f_ui/doc/spec/add-f-ui/`。验证：提交推送成功、归档完成、副本与最终版一致。

## Workflow follow-up

- 用户评审 `design.md` / `tasks.md` 并确认后才进入 `opsx:apply` 逐任务 TDD。
- 完成后按仓库交付流程提交、推送（需要时建 tag）；执行 `opsx:archive` 归档，并用最终版覆盖更新 `f_ui/doc/spec/add-f-ui/`。
- 后续里程碑：`f_view_core` / `f_view` / `f_view_wasm`（平台窗口、事件循环、IME/文本编辑、浮层/动画、滚动与虚拟化）；阶段 5：无障碍平台桥接、完整 CSS 样式表与 RTL、@Widget 宏语法糖、命令式 UI 事务、不透明子树、GPU `Painter`。
