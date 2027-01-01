# Proposal

## Why

图形界面库设计（`docs/图形界面库设计.md`）已完成讨论但尚未立项：设计明确「性能第一优先、尽量不用 C/C++、零三方、CPU 光栅先行」，并把 `f_gfx` 列为阶段 0。现有 `f_svg` 的 SVG 光栅器性能不达标（1024² 渐变 + 裁剪约 7.5 s），且其语义绑定 SVG 文档，不能作为 UI 光栅器。

没有 `f_gfx`，`f_font` / `f_ui` / `f_view` 都无法做无窗口（headless）验证，也无法在第一天守住 §4.3 的性能门槛（1024² 典型控件画面 ≤ 50 ms 冷渲染、单个按钮 hover 脏区重绘 ≤ 2 ms、文本滚动稳定 60 fps）。本变更立项图形界面库第一阶段：新建纯仓颉渲染内核模块 `f_gfx`，并把**液态玻璃（Liquid Glass）**作为可选效果能力纳入计划：阶段 0 交付 `GlassEffect` 原语、质量/降级/缓存/上限与 CPU 磨砂玻璃子集，完整折射/动态高光随阶段 5.2 GPU 后端实现，`f_ui` 只负责主题/角色样式声明。

## What Changes

新建动态库模块 `f_gfx`（`package fountain::f_gfx`，`output-type = "dynamic"`，纯仓颉；依赖 `f_base` / `f_collection` / `f_cache` / `f_util` 与 `stdx.compress.zlib`，不依赖 `f_svg`）：

| 子包 | 内容 |
|---|---|
| `fountain::f_gfx.geom` | 几何（`Point2/3`、`Rect`、变换、包围盒、颜色）、长度/角度强类型单位（`vp` / `px` / `fp`、`deg` / `rad`）、`Path` 与路径构建/扁平化/包围盒 |
| `fountain::f_gfx.shapes` | 2D 图元与曲线族（线段、折线、矩形、圆角矩形、三角形、多边形、圆、椭圆、圆弧、正弦/方形波、抛物线、双曲线、贝塞尔、参数曲线、数据折线/散点/阶梯线）；3D 平面/多面体/常用多面体/曲面（球、椭球、柱、锥、抛物面、双曲面、圆环面、参数曲面、高度场）；统一退化为 `Path` / `Mesh`；屏幕空间误差自适应细分与网格缓存 |
| `fountain::f_gfx.raster` | 绘制指令表与写时复制绘制场景；CPU 光栅：解析覆盖率 AA、填充/描边、圆角矩形、线性/径向渐变、裁剪栈、图层透明度与离屏合成、高斯阴影、图片采样（最近/双线性/九宫格）、文本行字形位图；`renderDirty(dirtyRect)` 增量、图层/内容签名缓存、效果组（`normal` / `multiply` / 线性 Alpha 遮罩 / backdrop blur）与离屏上限、资源引用计数与确定性释放；**液态玻璃原语 `GlassEffect`**（背景抓取/模糊/tint-vibrancy/圆角裁剪/边缘高光/折射与高光参数接口、质量档位、降级、缓存与上限；阶段 0 CPU 交付磨砂玻璃子集，完整折射/动态高光留阶段 5.2 GPU） |
| `fountain::f_gfx.scene3d` | 相机（透视/正交）、模型→视图→投影→视口、视锥裁剪、三角形光栅、32 位深度缓冲、平面/Lambert 着色与线框/曲面模式、轻量节点树与图层、半透明按相机深度排序、3D 预算与降级 |
| `fountain::f_gfx.png` | 确定性 PNG 编解码（RGBA8/RGB8/灰度/灰度+Alpha；解码支持 8-bit 真彩/灰度/索引及 Alpha，非隔行；CRC/Adler-32 校验；像素与流大小上限） |
| `fountain::f_gfx` | 门面包：重导出常用类型与图元入口（`Canvas` / `Scene3D` / `image` 等） |

同时新增：

- 性能基准与门禁：§4.3 2D 基准（含 256×256 磨砂玻璃子集 ≤ 8 ms）+ §4.5 3D 基准（4k 三角形 512² ≤ 30 ms，CPU 单线程，`-O2`）；
- 测试：几何/路径/图元/光栅（含液态玻璃磨砂子集/降级/缓存）/3D/PNG 单测 + headless 像素/几何断言 + 小尺寸金样；遵循严格 TDD；
- 模块配套：`f_gfx/cjpm.toml`、`README.md` / `README_en.md`、`.modules` 登记 `f_gfx`；根 `cjpm.toml` 聚合依赖按新模块惯例不动（§9.1 的复用项在模块内直接 path 依赖）；
- 配套文档/技能：同步在 `skills/designing-and-building-gui` 增加 Fountain 图形库入口与 `references/fountain-gui.md`（记录已落地的 `f_gfx` 能力、液态玻璃原语与降级/可读性约束、headless 像素/性能验证方式与后续 `f_ui`/`f_view` 接入点）；同步更新 `docs/图形界面库设计.md` 的 §4.2/§4.3/§6.3/§11/§12。

**本变更不做**：`f_font` / `f_ui` / `f_view` / `f_view_core` / `f_view_wasm`；窗口/平台层、IME、无障碍、GPU 后端（阶段 5.2）与**液态玻璃完整折射/动态高光**（阶段 5.2 GPU；本变更只做 CPU 磨砂子集、`GlassEffect` 原语与降级）、完整 3D 场景图/射线拾取/实例化/LOD/蒙皮/多灯/雾/后处理（阶段 5.6）、动画时间线与控件；不引入任何 C/C++ 实现或第三方图形库。

## Capabilities

### New Capabilities
- `f-gfx/geometry`：几何类型、强类型单位、变换、包围盒与路径
- `f-gfx/shapes`：2D/3D 图元、Path/Mesh 统一退化、自适应细分与网格缓存
- `f-gfx/raster`：绘制指令表/写时复制场景、CPU 光栅、图层与离屏、缓存、资源生命周期
- `f-gfx/glass`：液态玻璃渲染原语（背景抓取、模糊/着色、折射/高光接口、质量档位与降级、缓存与基准）
- `f-gfx/scene3d`：三维相机/投影/裁剪/深度/着色/线框/半透明与预算
- `f-gfx/png`：PNG 编解码、格式与安全上限
- `f-gfx/performance`：性能基准与门禁、降级策略

### Modified Capabilities
（无）

## Impact

- 新增目录 `f_gfx/`（`cjpm.toml` / `README.md` / `README_en.md` / `src/`），`.modules` 增加 `f_gfx`；
- 不改动任何既有模块的公开 API；`f_svg` 保持现状、不被 `f_gfx` 依赖（PNG/路径等实现思路可借鉴/搬迁自 `f_svg`，但 `f_gfx` 自包含）；
- `f_gfx` 的 `Painter`/绘制指令表/图元 API 成为后续 `f_ui` 的绘制后端契约（`f_ui → f_gfx`）；液态玻璃 `GlassEffect` 成为 `f_ui` 主题 `glassSurface(...)` 的渲染基础（阶段 5.2 再接入 GPU 完整折射/动态高光）；
- 测试与性能：新增 `f_gfx` 模块单测 + headless 出图/像素断言 + 性能基准；性能不达标不得进入完成态；
- 技能 `skills/designing-and-building-gui` 新增 Fountain 图形库参考入口（后续 `f_ui`/`f_view` 里程碑继续扩展为完整界面设计与开发路径）；
- 工具链：编译/测试在 WSL Ubuntu-24.04（`source cangjie.sh`）下执行；基准用 `-O2`；wasm 端不在本变更（`f_gfx` 只用 wasm 也可用的 std 子集，不引入 `std.reflect` / `std.fs` / `std.net` / 多线程假设）。
