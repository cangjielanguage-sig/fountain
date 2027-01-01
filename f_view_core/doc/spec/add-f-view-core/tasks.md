# Tasks

> 严格 TDD：每个行为任务先写失败测试并确认 Red（功能缺失/断言不满足，不是编译错误或拼写错误），再最小实现转 Green，必要时重构保持绿；测试绿后才勾选。测试/构建在 WSL Ubuntu-24.04 下 `source cangjie.sh` 后执行；新增 `.cj` 文件均带 Apache-2.0 版权头（年份取新建年，放 `package` 之前）；性能基准用 `-O2`、单线程、headless；测试不提交外部字体二进制。

## 1. 模块骨架与依赖

- [x] 1.1 新建 `f_view_core/` 模块目录与 `cjpm.toml`（`cjc-version = "1.3.0"`、`version = "1.3.2036"`、`name = "f_view_core"`、`organization = "fountain"`、`output-type = "dynamic"`、`--dy-std -O2`、目标段与 `f_ui` 对齐；`[dependencies]` 为 `fountain::f_ui`、`fountain::f_font`、`fountain::f_gfx` 的 path 依赖），并建子包空骨架（`events` / `platform` / `session` / 门面）。验证：WSL 下 `cjpm build` 成功、无循环依赖、不依赖 `std.fs`/`std.net`/`std.reflect`/`std.sync`/`std.time`。
- [x] 1.2 `.modules` 的 `[include]` 在 `f_ui` 后追加 `f_view_core`；确认根 `cjpm.toml` 聚合依赖不动。验证：`git diff .modules` 仅新增一行、根 `cjpm.toml` 无改动。
- [x] 1.3 创建 `f_view_core/README.md` 与 `README_en.md` 初版骨架（职责、子包、依赖、平台切口、事件/会话流程、性能预算、非目标与边界）。验证：中英文结构一致。
- [x] 1.4 在 WSL 记录 `f_view_core` 骨架的 `cjpm build` 与 `cjpm test` 基线。验证：命令输出存档到交付说明。

## 2. `f_ui` 运行期环境更新（附加 API）

- [x] 2.1 在 `f_ui` 写 `UiApp.setEnvironment` / `environment()` 测试（dpr/fontScale 变化后文本与按钮尺寸变化、节点路径/焦点/语义 id 保持；safeArea 改变根内容区域；reduceTransparency 改变玻璃回退；等值更新后帧返回 `NoWork`；非正 dpr/fontScale 与负安全区抛 `InvalidArgument` 且环境不变），再实现 API 并更新 `f_ui` README 中英说明。验证：`f_ui` 既有 34 个用例 + 新用例全部通过。
- [x] 2.2 运行 `f_ui`、`f_gfx`、`f_font` 全量测试确认 `setEnvironment` 变更无回归。验证：既有测试全绿。

## 3. 事件模型与归一化（`events`）

- [x] 3.1 写 `PlatformEvent` 工厂与字段测试（PointerMove/Down/Up/Leave、Wheel、KeyDown/Up、MetricsChanged/FocusChanged/RedrawRequested/CloseRequested 的构造与字段），再实现事件种类与事件类。验证：断言通过。
- [x] 3.2 写 `normalizePointer` 测试（dpr=2 的坐标换算、Move/Down/Up/Leave 映射、按钮透传、dpr<=0 抛 `InvalidArgument`、非指针事件返回 `None`）与 `normalizeKey` 测试（`Space`→`" "`、标准键名保持、修饰键透传、非键事件 `None`），再实现归一化函数与 `UiInput`。验证：断言通过。
- [x] 3.3 写 `InputQueue` 测试（连续 Move 合并保留最新且计数、非 Move 打断合并、事件顺序保持、容量上限丢弃策略与丢弃计数、`drain` 后队列清零且累计统计保留），再实现队列。验证：断言通过。

## 4. 平台切口与假平台（`platform`）

- [x] 4.1 写 `WindowMetrics` 测试（合法构造与默认值、非正宽高/dpr/fontScale 抛 `InvalidArgument`、`Insets` 非法、`equalsMetrics` 逐字段比较、复制/相等），再实现 `WindowMetrics` 与 `PlatformInfo`。验证：断言通过。
- [x] 4.2 写 `FakePlatformDriver` 测试（事件注入与 `pollEvents` 取出/清空、`setMetrics` 通知与不通知、呈现帧记录/帧序号/最后位图、`wakeupCount`、`nowMs`/`advance`、`prepareText` hook 调用、`dispose` 幂等），再实现假驱动与 `PresentFrame`/`PlatformDriver` 接口契约。验证：断言通过。

## 5. 会话与帧循环（`session`）

- [x] 5.1 写会话创建测试（调用 `prepareText` 顺序、初始度量决定逻辑视口、首帧呈现位图物理尺寸、选项主题/诊断/上限透传、未注册字体回退不崩溃），再实现 `ViewSession` 构造与 `SessionOptions`。验证：断言通过。
- [x] 5.2 写事件派发测试（注入按钮处按下+抬起触发一次点击并呈现、多事件按顺序消费、滚轮忽略并计数、焦点失活清 hover、重绘请求触发呈现且不重建节点、关闭请求停止派发与呈现），再实现事件循环中的轮询/归一化/入队/派发与控制事件处理。验证：断言通过。
- [x] 5.3 写度量同步测试（尺寸/dpr 变化重建或调整位图并重排重绘、安全区/fontScale 变化调用 `setEnvironment` 且焦点/身份保持、度量未变不额外呈现、逻辑视口换算），再实现度量同步与位图尺寸管理。验证：断言通过。
- [x] 5.4 写按需渲染/呈现节流测试（空闲帧不渲染不呈现、悬停绘制变化仅重新呈现不重排、位图同尺寸复用、尺寸变化重建并完整渲染、`clear` 后渲染无残影），再实现渲染/呈现逻辑。验证：断言通过。
- [x] 5.5 写运行循环与控制测试（`run` 遇到关闭退出并报告已关闭、达到 `maxIterations` 退出、`requestFrame` 触发更新并呈现、`wake`/`stop` 行为、关闭后 `frame` 返回 `Closed` 且不访问驱动），再实现 `run`/`requestFrame`/`wake`/`stop`/`dispose`。验证：断言通过。
- [x] 5.6 写 `SessionStats` 测试（帧数/呈现数/跳过数一致、轮询事件数分类、输入派发数、合并/丢弃计数、滚轮计数、帧序号与尺寸、`lastFrameNs` 非负；关闭/释放后统计可读），再实现统计计数与 `SessionFrameResult`/`RunResult`/`RunStop`。验证：断言通过。
- [x] 5.7 写释放测试（`dispose` 幂等、释放后不再呈现、会话关闭后不访问驱动）与假平台端到端冒烟（无字体按钮点击 + 键盘 Tab/Enter 驱动焦点与点击），再确认整体集成。验证：冒烟断言通过。

## 6. 性能基准与门禁（`bench`）

- [x] 6.1 建立基准夹具（固定约 50 控件 400×300 视图与假平台、预热、≥5 次采样、中位数/P95、报告字段、`-O2` 单线程 headless、非 `-O2` 标记非门禁），先写报告字段/判定测试再实现。验证：基准可运行并输出报告字段。
- [x] 6.2 实现 `view-normalize-10k` 基准并断言中位数 ≤ 2 ms、队列合并为 1 条且坐标正确；超预算先优化并记录。验证：`-O2` 下通过并记录数据。
- [x] 6.3 实现 `view-idle-1000` 基准并断言中位数 ≤ 3 ms、呈现数不增且 `UiApp` 计数不变；超预算先优化并记录。验证：`-O2` 下通过并记录数据。
- [x] 6.4 实现 `view-interactive-frame`（点击与悬停两场景）基准并断言中位数 ≤ 8 ms、点击 1 次、呈现 1 次/悬停不重建不重排；超预算先优化并记录。验证：`-O2` 下通过并记录数据。
- [x] 6.5 运行 `f_view_core` 全量测试与基准并归档中位数/P95；运行 `f_ui`、`f_gfx`、`f_font` 全量测试确认无回归。验证：输出存档、全部达标。

## 7. 文档与配套技能

- [x] 7.1 完成 `f_view_core/README.md` 与 `README_en.md`（平台切口、事件/队列、会话帧流程、`setEnvironment`、假平台用法、统计、性能实测、平台接入指南与限制）；中英同步。验证：章节与要点一致。
- [x] 7.2 同步根 `README.md` / `README_en.md`（场景表与模块小节登记 `f_view_core`）与 `.modules`；不改根 `cjpm.toml`。验证：中英同步、diff 清晰。
- [x] 7.3 更新 `skills/designing-and-building-gui`（升至 1.4.0）：`references/fountain-gui.md` 里程碑表与新增「平台宿主接入（f_view_core）」小节（`PlatformDriver` 职责、`prepareText` 字体注入、事件归一化/DPR、`ViewSession` 帧循环与按需呈现、FakePlatform 验证、主线程/线程约束、性能预算）；`SKILL.md` 资源/实现条目同步；记录 RED 基线（改造前无 `f_view_core` 信息）与 GREEN；更新 `references/VERSION.txt` 与 `CHANGELOG.md`。验证：`quick_validate.py` 与 `release_engine.py` 通过。
- [x] 7.4 确认 `f_view_core/doc/spec/add-f-view-core/` 副本与 `openspec/changes/add-f-view-core/` 一致（proposal / specs / design / tasks 四件套，含 4 份 f-view-core spec 与 1 份 f-ui/runtime delta）。验证：目录结构与文件齐全、内容一致。

## 8. 集成验证与 OpenSpec 收尾

- [x] 8.1 运行 `f_view_core` 全量单测与基准，确认全绿并记录命令/输出摘要；运行 `f_ui` / `f_gfx` / `f_font` 全量测试确认未受影响。验证：测试与基准输出存档。
- [x] 8.2 运行 `openspec validate add-f-view-core --strict` 与 `opsx:verify`；CRITICAL 清零，WARNING/SUGGESTION 记录并交用户决定。验证：校验/验证报告无 CRITICAL。
- [x] 8.3 按仓库交付流程提交、推送；执行 `opsx:archive` 归档并用最终版覆盖更新 `f_view_core/doc/spec/add-f-view-core/`。验证：提交推送成功、归档完成、副本与最终版一致。

## Workflow follow-up

- 用户评审 `design.md` / `tasks.md` 并确认后才进入 `opsx:apply` 逐任务 TDD。
- 完成后按仓库交付流程提交、推送（需要时建 tag）；执行 `opsx:archive` 归档，并用最终版覆盖更新 `f_view_core/doc/spec/add-f-view-core/`。
- 后续里程碑：`f_view`（原生七端：Linux X11 先行、Windows、macOS、iOS、watchOS、Android、HarmonyOS；`common`/`specific` + cjpm source-sets + 薄垫片，实现 `PlatformDriver`）与 `f_view_wasm`（cjcj + JS 胶水）；`f_view.sys` 系统能力桥；阶段 4 编辑/IME/浮层/动画；阶段 5 无障碍桥接、多窗口、GPU 后端。
