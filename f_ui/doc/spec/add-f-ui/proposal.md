# Proposal: 新增声明式 UI 内核模块 `f_ui`

## Why

`f_gfx` 已提供绘制场景与 CPU 光栅（含液态玻璃与 `TextRun`），`f_font` 已提供字体解析、基础整形、断行与字形栅格化，但两者之间还没有界面层：没有声明式视图函数、响应式状态、样式主题、布局、事件焦点与保留式协调器，无法用「`view = f(state)`」描述界面并 headless 验收。阶段 2 的 `f_ui` 正是连接状态与渲染的内核；平台窗口/输入与 `f_view` 分离，后续 `f_view` / `f_view_wasm` 只实现平台外壳与注入事件。

本期遵循设计总纲 §3、§6、§7 与里程碑 2：纯仓颉、性能第一优先、声明式 + 保留式协调、单一几何真相、headless 可测（出图/事件回放/断言/快照），并保持 wasm 可用的 std 子集（不读文件系统、不假设线程）。

## What Changes

- 新增模块 `f_ui`（`cjc-version = "1.3.0"`、`version = "1.3.2036"`、`output-type = "dynamic"`、`--dy-std -O2`），依赖 `f_gfx` 与 `f_font`（path 依赖），不依赖 `f_base` / `f_svg` / `std.fs`。
- **响应式内核（`reactive`）**：`Readable<T>` / `Signal<T>` / `Computed<T>` / `Effect` / `Scope`，基于依赖收集的细粒度更新；`batch` / `untracked` / 自定义比较策略 / `modify` 强制通知；`Computed` 懒求值 + 缓存 + 版本戳校验避免 glitch；`Effect` 脏了才执行、同帧合并、重入保护；`Scope` 生命周期域统一退订与释放。
- **绑定（`binding`）**：`Binding<T>`（读/写/投影/转换与校验）、方向显式（默认 `OneWay`，`TwoWay` 显式）、写回时机与校验失败保留输入不覆盖模型。
- **布局（`layout`）**：约束（min/max/tight/loose）、`vp`/`px`/`fp` 单位与 dpr/fontScale 换算、`Row`/`Column`（Flex，gap/padding/flex weight/主轴与交叉轴对齐）、`Stack`（层叠对齐）、`Grid`（列/间距/自动换行）、`AspectRatio`、`Spacer`；两级测量与布局缓存；容器查询式断点 `compact`/`medium`/`expanded`；安全区 inset；溢出诊断；文本测量接入 `f_font`。
- **主题与样式（`theme` / `style`）**：主题 token（颜色语义角色、字体/字阶、间距、圆角、阴影、`glassSurface` 玻璃材质描述）、亮暗主题与 `ThemeScope` 主题作用域、语义角色样式与交互状态样式（hover / press / focus / disabled）；`Modifier` 链式修饰器按顺序生效并按影响阶段打标（layout / paint / event）；样式优先级：token/主题 → 角色样式 → 局部 Modifier → 状态叠加；玻璃映射到 `f_gfx` `GlassStyle`（含 `Off` / `opaqueFallback` 回退与可读性约定）。
- **控件与运行时（`widgets` / `runtime` / `events`）**：声明式视图函数 `() -> Widget` 返回不可变控件描述；控件集：`Text`、`Button`、`Row`、`Column`、`Stack`、`Grid`、`Spacer`、`AspectRatio`、`ThemeScope`、`Canvas`（只读自定义绘制）、`Keyed` / `ForEach`（按键稳定身份）；保留式协调器按键/类型/路径复用节点与局部状态、离树节点与订阅 `dispose`；三类脏标记（build / layout / paint）与帧生命周期（事件 → 响应式 flush → 重建 → 对账 → 布局 → 绘制 → 输出）；`Pointer` / `Key` / `Focus` 事件按捕获→目标→冒泡派发；命中测试共用布局几何与绘制顺序；`FocusManager` 维护焦点环与 Tab/Shift+Tab、焦点恢复；交互态（hover/press/focus）仅 paint 脏，不重建、不重排、不重测文本；语义树导出（角色/标签/状态/包围盒，供测试与后续平台无障碍桥接）；`UiApp` 门面输出 `f_gfx` `DrawScene` 并可 headless 渲染为 `Bitmap`/PNG。
- **诊断与上限**：`UiStats`（build/layout/paint 次数、节点创建/复用/销毁、订阅数、阶段耗时、溢出与缺失字体告警）；`UiLimits`（最大节点数、树深、effect 重入次数等）。
- **性能基准与门禁**：`-O2` 单线程 headless 固定合成树/字体预算：增量更新 ≤4 ms、交互态 paint-only ≤2 ms、1000 节点冷挂载 ≤20 ms；断言交互态不触发重建/重排/文本重测。
- 文档与配套：`f_ui/README.md` 与 `README_en.md`、根 `README.md` / `README_en.md` 登记、`.modules` 追加 `f_ui`、`f_ui/doc/spec/add-f-ui/` 规格副本；技能 `skills/designing-and-building-gui` 升至 1.3.0（`references/fountain-gui.md` 增加 `f_ui` 声明式/布局/主题/事件/验收说明）。

**本期明确不做（后续变更或阶段 4/5）**：`@Widget` 注解与尾随 lambda 的语法糖宏（本期视图函数为普通仓颉函数 + 具名参数构造）；平台窗口/事件循环/IME（`f_view`）；文本编辑、剪贴板、浮层/Portal/Modal、动画（阶段 4）；滚动视口与虚拟化列表（阶段 3/4 或独立变更）；完整 CSS 样式表解析、RTL 与编译期样式 hash（后续）；平台无障碍树桥接（阶段 5，本期仅语义树导出）；命令式 UI 事务/ref/query（阶段 5）；不透明外部子树（阶段 5）；GPU `Painter`（5.2）。

## Capabilities

### New Capabilities

- `f-ui/reactive`: 细粒度响应式原语（Signal/Readable/Computed/Effect/Scope）、依赖收集、批量与强制通知、生命周期释放
- `f-ui/binding`: 绑定读写、投影与校验、方向与写回时机、失败保留输入
- `f-ui/layout`: 约束与单位换算、Flex/Stack/Grid 等布局、两级缓存、断点与安全区、文本测量与溢出诊断
- `f-ui/theme-style`: 主题 token 与主题作用域、语义角色样式、Modifier 链与样式优先级、交互状态样式与玻璃材质描述
- `f-ui/runtime`: 声明式控件描述与基础控件、保留式协调与键身份、脏标记与帧生命周期、事件派发/命中/焦点、绘制输出与语义树、诊断与上限
- `f-ui/performance`: 交互态零重建/零重排/零重测、增量更新/冷挂载性能预算、基准口径与诊断统计

### Modified Capabilities

（无：全新模块，不修改既有能力规格。）

## Impact

- 新增目录 `f_ui/`（`reactive`、`binding`、`theme`、`style`、`layout`、`widgets`、`events`、`runtime` 子包、测试/基准、`doc/spec/add-f-ui/`、中英 README）。
- 依赖 `f_gfx`、`f_font`（path 依赖）；不修改二者公开 API。
- `.modules` 追加 `f_ui`；根 `README.md` / `README_en.md` 登记；根 `cjpm.toml` 聚合依赖不动；技能升至 1.3.0。
- 后续 `f_view` / `f_view_core` / `f_view_wasm` 将基于 `UiApp` 注入平台事件并上屏，本变更不涉及平台代码。
