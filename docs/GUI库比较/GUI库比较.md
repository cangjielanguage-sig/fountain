# GUI 库比较与设计讨论上下文（会话导出）

- 导出日期：2026-12-28
- 来源：fountain 设计会话（2026-12-23 ~ 2026-12-28）
- 对应设计文档：`docs/图形界面库设计.md`
- 状态：讨论稿，未立项；正式规格以 OpenSpec 为准

---

## 1. 会话脉络

| 时间 | 问题 / 输入 | 结论 |
|---|---|---|
| 12-23 | `f_svg` 已能生成 SVG，如何做能在 Linux/Windows/macOS/Android/鸿蒙显示 SVG 并响应键鼠的渲染器？ | `f_svg` 已是渲染内核（解析/CSS/光栅/命中/光标/时间轴），缺窗口与事件层；提出 `f_view` 分层 + 每平台薄 shim |
| 12-23 | 是否不依赖第三方库？ | 是；仓颉侧零三方，平台侧仅用 OS 自带库（X11 / user32+gdi32 / Cocoa / NDK / HarmonyOS NDK）；`f_base→charset4cj` 传递依赖待决 |
| 12-23 | C 垫片能否用 `f_util` CRC 硬件加速的方式替代？ | 可拆为两半：`foreign func` 直调系统库可用；CRC 的 mmap 机器码生成不适用且有 W^X 限制；macOS `.m`、JNI/NAPI 入口仍留薄垫片 |
| 12-23 | 改主意：`f_view` 改为风格灵活的图形界面库 | 模块拆 `f_ui`（纯仓颉内核）+ `f_view`（平台）+ Painter/TextShaper/Platform 注入；对数据绑定与自适应提出要求 |
| 12-23 | 界面库不依赖 `f_svg` | 自建 `f_gfx` 光栅与几何、`f_font` 字体；`f_svg` 仅可搬迁自有代码（字体解析、PNG 等），不作依赖 |
| 12-23 | 控件与数据对象自动双向绑定 | Signal / Computed / Effect / Scope 细粒度响应式 + Binding（显式方向、转换校验、判等防环、UI 线程写、Scope 自动解绑） |
| 12-23 | fountain 有哪些可复用代码？ | 可依赖：`f_base`、`f_macros`、`f_data`、`f_collection`、`f_cache`、`f_time`、`f_concurrent`、`f_util`、`f_zip`、`f_io`；可搬迁：`f_svg` 字体/PNG/CSS 思路、`f_tui` input/ansi/term（不含 ratatui 的 render） |
| 12-23 | 完整 GUI 库要多少代码量？ | 源码 45k–75k；含测试 80k–135k；MVP 22k–28k（后随 2D/3D 图元上调为 51k–83k / 90k–148k / 28k–36k） |
| 12-23 | 存档到 `docs/` | 生成 `docs/图形界面库设计.md`（之后多次迭代，至 664 行量级） |
| 12-23 | 学习仓翠、仓绘、CJMP | 新增 §13 竞品借鉴：CUI 声明式/状态/控件契约/Modifier/帧循环；CangHui 路线参考；CJMP SystemLibs/互操作生成器/测试工具链 |
| 12-23 | 学习 CJGUI | 新增 §13.4：写时复制绘制场景、效果组、内容签名复用、角色样式、命令与快捷键统一、文本范围约定、角色/无障碍、AI-Native 协议（可选演进） |
| 12-23 | 延期项作为最后里程碑 | §11 新增阶段 5 最终里程碑七项（5.1–5.7） |
| 12-24 | `f_gfx` 要能画 2D/3D 图元（线、曲线、曲面、多面体…），API 简单易用；控件自适应屏幕 | §4.4 图形 API、§4.5 三维管线、§6.2.1 自适应屏幕；3D 基础图元进阶段 0 |
| 12-25 | 学习 three.cj | §13.5：纯仓颉数学库、Geometry+Material→Mesh、Points/Line/Sprite、场景图层/图层、资源生命周期、动画系统、剖析指标、原生符号经验 |
| 12-28 | 界面库采用声明式 API | 立为硬约束：§6.1.1 声明式 API 规则；`view = f(state)`、`@Widget`、ForEach/条件、协调器仅在内部 |

---

## 2. 各家 GUI / 图形框架比较

| 维度 | 仓翠 CUI（CangjieGUI） | 仓绘 CangHui | CJMP | CJGUI | three.cj | 本方案（f_gfx + f_font + f_ui + f_view） |
|---|---|---|---|---|---|---|
| 定位 | 声明式自渲染桌面 GUI | 基于 CangCUI 的多平台应用框架 | 仓颉跨平台整体方案（UI+逻辑+工具链） | 纯仓颉 2D/3D · AI-Native 自绘 UI | 仓颉 3D 引擎运行时 | 零三方、声明式、跨平台图形界面库（含 2D/3D 图元与数据绑定） |
| 底层依赖 | SDL3 / SDL_ttf / SDL_image 封装 | 基于 CangCUI 拓展 | 自研为主 + Java/ObjC 互操作 | 直连系统 GPU（Metal / D3D11 / Vulkan / OH_Drawing / UIKit+Metal） | bgfx / OpenAL / Jolt / LuaJIT / SDL3 / ImGui / Tracy / OpenSSL 等封装 | 仓颉 std + 项目内模块 + OS 系统库（X11 / Win32 / Cocoa / NDK / HarmonyOS NDK）；**零三方** |
| 平台 | Win / macOS / Linux | 多平台扩展（公开细节少） | Android / iOS / HarmonyOS（逻辑跨端） | macOS / Windows / Linux / HarmonyOS / Android / iOS(开发中) | Win / HarmonyOS Next / macOS / Linux / Android / iOS | Linux / Windows / macOS / Android / HarmonyOS |
| UI 范式 | 声明式构建器 + 保留式协调；State/Observable 响应式 | 同左（继承 CUI） | 多前端（ArkUI/Taro/RN 式）、引擎共用 | 声明式组件树 + 运行时生成 + 外部 Agent 操作 | 场景图/命令式 3D API，无 2D GUI 框架 | **声明式 `view = f(state)`** + 内部保留式协调器 + 细粒度 Signal/Computed 绑定 |
| 渲染 | SDL3 GPU 自绘；图元缓存/增量 | 未公开 | 图形引擎适配器（Skia/Impeller/DDGR），自渲染/系统渲染双路径 | 自研 GPU 管线；CoW 绘制场景、effectGroup、bundle 资源 | bgfx 多后端；z-buffer、材质、灯光、后处理 | 自研 CPU 光栅（`f_gfx`）；写时复制场景、内容签名缓存、离屏上限、GPU 作为 Painter 可插后端（阶段 5.2） |
| 图形能力 | UI 图元为主，Canvas 自定义绘制 | 继承 CUI | 未细述 | 2D 矢量 + 3D 同树（cjgui3d 纯仓颉，可选） | 完整 3D：Mesh/Points/Line/Sprite、材质、灯光、相机控制器、后处理 | 2D 基础图元 + 曲线族 + 3D 平面/多面体/参数曲面 + 相机/投影/深度缓冲，统一 `Path`/`Mesh` 退化入口，API 简单易用（§4.4–4.5） |
| 文本与输入 | SDL_ttf 中文；IME 基础 | 继承 | 系统能力抽象 | 完整编辑链路、IME 组字与候选定位、UTF-16 选区 vs UTF-8 正文 | 无 2D 文本编辑 | 自研 `f_font`（glyf/cmap/hmtx/断行/整形基础）+ 编辑内核 + IME 预编辑（阶段 4）；复杂文字整形留阶段 5.4 |
| 状态与绑定 | State/Observable/Bindable/DerivedState/Binding.project/StateMutationPolicy | 继承 | 未细述 | 字段/约束/动作共享业务 Owner，draft 与 applied 分离，CAS | 无（游戏引擎侧重属性） | Signal/Computed/Effect/Scope + Binding（显式方向、校验、判等、Scope 解绑）+ `@Observable` 宏 |
| 主题/风格 | 链式 Modifier、亮暗主题、长度单位 px/vp/fp | 继承 | 组件/主题层 | 语义角色样式，换肤不变声明 | 材质/灯光 | token 主题 + 角色样式 + 轻量样式表 + Modifier + 声明式 `Canvas` 全量接管绘制 |
| 布局与自适应 | VStack/HStack/ZStack/Grid/FlowRow/SplitView/Lazy* | 继承 | 未细述 | 约束布局原语、五处共用布局结果 | 无 | Flex/Stack/Grid/Absolute + 容器集 + 断点/容器查询 + 安全区 + 200% 字体验收矩阵 |
| 性能与诊断 | bench、帧测试 | 未公开 | TestFramework / DevTools | 布局检查、呈现进度、显示审查 | Tracy 剖析（Zone/帧/内存/GPU 时间/锁竞争） | 基准入阶段 0；帧测试/快照/布局检查器/截屏/帧耗时三件套；诊断指标借鉴 Tracy 模型（不引依赖） |
| 工程配套 | 22 示例、文档完善 | 工具链 cuic | CLI/IDE/测试/调优全套 | 模板/源码 SDK/技能 | 教程、预构建静态产物、符号收敛脚本 | 渐进：先内核单测与 headless，再平台冒烟，再工具链（IDE 后置） |
| 许可/成熟度 | MIT，较成熟 | MIT，公开资料少 | 官方 SIG | Apache-2.0，部分 API experimental | 依赖 C 库各自许可 | 未立项；规格先行 |
| 对 fountain 的借鉴 | 控件契约、身份 key、Modifier、单位、按需帧循环、浮层焦点、MutationPolicy、信箱、troubleshooting | 内核/适配分离、适配工具链化 | SystemLibs、互操作生成器、多前端、测试/调优工具 | CoW 场景、effectGroup、内容签名复用、角色样式、文本范围、AI-Native 可选方向 | 数学库、Geometry+Material、Points/Line/Sprite、资源生命周期、动画系统、剖析指标、符号经验 | — |

---

## 3. 本会话确定的关键决策

1. **路线**：自绘、跨平台、声明式，不封装原生控件，不依赖 SDL/Qt/Skia/FreeType/HarfBuzz/WebView。
2. **零三方**：仓颉侧只用 std 与项目内模块；平台侧只用 OS 自带库；`f_base` 传递依赖 `charset4cj` 需剥离或列例外（待决）。
3. **解耦 `f_svg`**：界面库不依赖 `f_svg`；`f_gfx`/`f_font` 自建；`f_svg` 自有代码可搬迁（字体解析、PNG、CSS 思路），不搬依赖。
4. **模块**：`f_gfx`（2D/3D 图元、光栅、三维管线、PNG）→ `f_font`（字体/整形/断行）→ `f_ui`（声明式 DSL+协调器、reactive/binding、样式、布局、控件、事件/焦点、动画）→ `f_view`（窗口/输入/上屏/IME/系统能力）；可选 `f_ui_svg`。
5. **声明式 API**：对外 `view = f(state)`；`@Widget`、条件与 `ForEach(key)`、构建纯函数、控制器仅限焦点/滚动/选区/动画/Canvas；保留式协调器只在内部。
6. **数据绑定**：细粒度响应式内核 + 显式 Binding 投影；默认 OneWay，TwoWay 显式声明；判等防环；UI 线程写；Scope 自动解绑。
7. **图形 API**：2D/3D 统一几何心智（`Path`/`Mesh` 两种退化形式），内置线段/折线/基本形状/圆/椭圆/弧/正弦线/正弦波/方形波/抛物线/双曲线/贝塞尔/参数曲线/平面/多边形/多面体/球/椭球/柱/锥/抛物面/双曲面/圆环/参数曲面/高度场；默认参数可用、单位强类型、屏幕空间自适应细分、网格缓存；3D 右手系、深度缓冲、线框/曲面、CPU 基准（4k 三角形 512² ≤ 30ms）。
8. **自适应**：根约束 + 断点/容器查询 + 流式/滚动兜底 + 安全区/IME inset + `fp` 字体缩放 + 状态保持；验收矩阵 320–1440vp × DPR 1.0–2.0 × 字号 100–200%。
9. **平台层**：直连 FFI 优先；仅 macOS `.m`、Android JNI、ohos NAPI 保留薄垫片；主线程绑定与 native 回调入队；系统能力统一 `f_view.sys`。
10. **门控原则**：先无窗口可测（阶段 0–2），再平台（3），再编辑/IME（4），最后阶段 5 扩展七项（多窗口/拖放/托盘、GPU 后端、无障碍桥、复杂整形、主题编辑器、3D 场景图内核、AI-Native 协议）。

---

## 4. 代码量估算（最终版）

| 子系统 | 预估行数 |
|---|---:|
| `f_gfx`（含 2D/3D 图元、投影/深度缓冲） | 14k–20k |
| `f_font` | 4k–7k |
| `f_ui`（reactive/binding、style、layout、core、文本编辑、浮层、控件库） | 23k–39k |
| `f_view` 五端平台层 | 7k–12k |
| **合计（不含测试）** | **51k–83k** |
| 含测试 | 90k–148k |
| MVP 垂直切片（含 2D/3D 基础图元） | 源码 28k–36k，含测试 50k–65k |

未含（阶段 5 另加 8k–20k）：无障碍桥、多窗口/拖放/托盘、GPU 后端、复杂文字整形、主题编辑器、3D 场景图内核、AI-Native 协议。

---

## 5. 待决与风险

| 项 | 说明 |
|---|---|
| `charset4cj` | `f_base` 传递依赖，剥离 / 抽公共子集 / 列例外三选一 |
| Android 构建宿主 | 交叉 SDK 仅 x64 宿主；需补 x64 Linux 机器或容器 |
| 主线程亲和 | 仓颉线程随机调度；`exclusiveScope` 等绑定 OS 线程机制需实测 |
| 文本与 IME | 字体 glyf/CFF 缺口、复杂文字整形、IME 组字与候选定位是最大成本 |
| 渲染性能 | `f_svg` 基准（1024² 渐变裁剪 7.5s）为反面参照；增量/缓存/图集必须从阶段 0 入架构 |
| 声明式协调器 | key 对账、局部状态迁移、条件分支状态串位需专门测试 |
| 平台能力与符号 | 系统能力散落、互操作胶水膨胀、native 符号与全局状态单例 |
| 范围膨胀 | 3D 场景图/后处理/动画/资源管线严格留阶段 5，不把 UI 库做成引擎 |

---

## 6. 参考链接

- 本方案设计稿：`docs/图形界面库设计.md`
- 仓翠 CUI：`https://github.com/SunriseSummer/CangjieGUI`；CangjieSDL：`https://gitcode.com/CangjieArts/SDL`
- 仓绘 CangHui：`https://gitcode.com/CjKu/CangHui`
- CJMP：`https://gitcode.com/CJMP/Docs`
- CJGUI：`https://cjgui.com/docs/framework.html`、`https://cjgui.com/docs/ai-native.html`、`https://github.com/aiulms/cjgui`
- three.cj：`https://gitcode.com/Cangjie-TPC/three.cj`
- 仓颉跨平台互操作：`https://docs.cangjie-lang.cn/docs/1.1.0/dev-guide/source_zh_cn/multiplatform/`
