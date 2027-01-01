# Design

## Context

动机与范围见 `proposal.md`，需求契约见 `specs/f-gfx/**/spec.md`。本设计只回答 `f_gfx` 阶段 0 的实现取舍。

约束（来自 `docs/图形界面库设计.md`）：

- **性能第一优先**：解析 AA、无 4×4 超采样；热点路径避免重建/重复栅格化；基准随模块一起立项。
- **尽量不用 C/C++，尽量仓颉原生**：`f_gfx` 全仓颉实现，不写 C/C++、不引 `f_svg` 或任何第三方图形库。
- **零三方**：只依赖仓颉 std / stdx（`stdx.compress.zlib` 用于 PNG）与 fountain 项目内模块。
- **wasm 兼容**：核心只用 wasm 也可能提供的 std 子集；不依赖 `std.reflect` / `std.fs` / `std.net`，不假设 OS 线程与 ThreadLocal。
- **可 headless 测试**：无窗口、无平台代码；输入位图/场景，输出 RGBA8 位图与统计；所有验收可用像素/几何断言。
- 性能基准必须在 WSL Ubuntu-24.04 + `-O2` + 单线程下跑（`cjpm test` 默认 `-O0` 只作功能验证）；仓库既有 `f_svg` 是性能反面参照（1024² 渐变+裁剪约 7.5 s）。

## Goals / Non-Goals

**Goals:**

- 建立可被 `f_ui` 在阶段 2 直接消费的绘制后端契约：`DrawScene`（写时复制绘制指令表）+ `Painter` 接口 + CPU 光栅实现。
- 提供 2D/3D 图元的统一几何 API（`Path` / `Mesh` 两种退化形式），覆盖设计文档 §4.4 列表（隐式曲面采样除外）。
- 满足 §4.3/§4.5 的性能门槛（2D 四项，含磨砂玻璃子集基准 + 3D 球面基准），并带可重复基准与诊断统计。
- 提供 PNG 编解码（headless 出图/金样/资源）、资源引用计数与离屏上限。
- 提供液态玻璃渲染原语 `GlassEffect`（背景抓取/模糊/着色/圆角裁剪/高光/折射与高光参数接口/质量档位/降级/缓存/上限），阶段 0 CPU 交付磨砂玻璃子集，为阶段 5.2 GPU 完整折射/动态高光预留后端契约。
- 作为 `f_gfx` 模块独立编译、单测与基准全绿，不改变既有模块公开 API。

**Non-Goals:**

- 不做 `f_font` / `f_ui` / `f_view` / `f_view_core` / `f_view_wasm`；不解析字体文件、不做文字整形（文本行只接收字形位图）；不在 `f_gfx` 声明主题/角色样式（`f_ui` 负责 `glassSurface` 等声明与可读性回退）。
- 不做窗口/输入/IME/无障碍/多平台适配；不做 GPU 后端（阶段 5.2）与**液态玻璃完整折射/动态高光**（阶段 5.2 GPU；本变更只交付 `GlassEffect` 原语、质量/降级/缓存与 CPU 磨砂子集）；不做完整 3D 场景图、射线拾取、实例化/LOD/蒙皮、多灯/雾、后处理（阶段 5.6）；不做动画时间线。
- 不实现 SVG 文档/滤镜（`feTurbulence` 等）；不把控件建立在 `SvgDocument` 上。
- 不引入 C/C++ 或第三方库；不依赖 `f_svg`。
- 不实现 `InstancedMesh` / `BatchedMesh` / 蒙皮（只保证 Mesh/Points/Line/Sprite 同级进管线，点/线可批处理）。
- 不实现隐式曲面/隐式方程采样（设计文档 §4.4 标为后置）。

## Decisions

### D1. 模块与子包划分

```text
f_gfx/
  cjpm.toml                 # version 随仓库（1.3.2036），output-type = "dynamic"，-O2
  README.md / README_en.md
  src/
    f_gfx.cj                # 门面包：public import + 便捷入口
    base/                   # GfxException / GfxErrorKind / Resource 引用计数 / Bitmap / PixelFormat
    geom/                   # Units / Point2/3 / Vec2/3 / Rect / Transform2D / Mat4 / Quaternion / Color / Path
    shapes/                 # 2D 图元与曲线工厂 / 3D 图元与曲面工厂 / Geometry+Material+Mesh / 细分 / 网格缓存
    raster/                 # DrawScene(CoW) / DrawCommand / Canvas / Painter / CpuRasterizer / Gradient / Image / TextRun / Layer / Shadow / EffectGroup / GlassEffect / Cache / Stats
    scene3d/                # Camera / Scene3D / Object3D / Pipeline / Shading / Clipping
    png/                    # PngEncoder / PngDecoder
```

依赖方向（无环）：

```text
base ← geom ← shapes ← raster ← scene3d
  ↑              ↑         ↑
  └──────────────┴── png ─┘
root f_gfx = public import 以上子包
```

**替代**：单包平铺。否决——`geom`/`png` 可独立复用，子包隔离后可测试性、增量编译与后续 GPU 后端替换更清晰；且避免根包与子包循环依赖。**替代**：`f_gfx` 依赖 `f_svg` 的 PNG/路径代码。否决——设计 §3 禁止核心引用 `f_svg`；PNG/路径实现思路可参考/搬迁自 `f_svg`（同作者、同 License），但 `f_gfx` 自包含。

### D2. 依赖与编译选项

- 依赖：`fountain::f_base`（`UnsafeBytes` 等基础）、`fountain::f_collection`（`BitSet` 等）、`fountain::f_cache`（图层/字形/图片缓存）、`fountain::f_util`（FNV / murmur 内容签名）；`stdx.compress.zlib` 用于 PNG deflate/inflate。
- **落地偏差（实现期）**：本机 SDK nightly `1.3.0-alpha.20261231001009` 下 `f_base` 编译失败（`Result.cj:209` generic infinite instantiation），且 `f_gfx` 在内部自带异常/上限/资源计数、字节上限 `ContentCache` 与内容哈希即可自洽，因此 `f_gfx/cjpm.toml` 当前**仅依赖标准库与 `stdx.compress.zlib`**，不引入 `f_base` / `f_collection` / `f_cache` / `f_util` 的 path 依赖；后续 SDK 或上游修复后可再评估接入。
- 设计文档 §9.1 的复用项在模块内按 path 依赖；根 `cjpm.toml` 聚合依赖不动（沿用 `f_a2a` 等新模块惯例），`.modules` 的 `[include]` 增加 `f_gfx`。
- `cjpm.toml` 参照 `f_svg`：`cjc-version = "1.2.0"`、`version = "1.3.2036"`、`output-type = "dynamic"`、`compile-option = "--dy-std -O2"`（去掉 `--experimental --enable-local-mode` 等与 `f_gfx` 无关的实验项）。
- **wasm 风险**：`f_base` / `f_collection` / `f_cache` / `f_util` 自身是否可被 `cjcj wasm32-js` 编译需在实现期验证；`f_gfx` 自身不 import `std.fs`/`std.net`/`std.reflect`、不假设线程；`stdx.compress.zlib` 的 wasm 可用性未验证，PNG 编解码把 deflate/inflate 隔离在内部适配点，后续 wasm 里程碑再补纯仓颉回退。

### D3. 单位与几何类型

- 单位类型均为值类型 `struct`：`Vp`、`Px`、`Fp`、`Deg`、`Rad`（内部 `Float64`），提供加减、标量乘除、比较；换算显式：`vp.toPx(dpr)`、`px.toVp(dpr)`、`fp.toVp(fontScale)`、`deg.toRad()`、`rad.toDeg()`。
- 字面量糖：`extend Int64 / Float64` 提供 `.vp` / `.px` / `.fp` / `.deg` / `.rad` 属性（与设计文档 §4.4 API 草案 `20.vp` / `0.deg` 一致）；公共 API 只接受强类型单位，不裸传 `Float64`（3D 世界坐标/数学矩阵用 `Float64` 是坐标而非屏幕长度，保持文档约定）。
- `Path` 为不可变值对象 + 构建器；内部保存命令序列（`MoveTo/LineTo/QuadTo/CubicTo/ArcTo/Close`）。`flatten(tolerance)` 用平坦度判定递归细分二次/三次贝塞尔；圆弧先转不超过 90° 的三次贝塞尔再细分；`bounds()` 基于扁平化点列（空路径返回 `None`）；`transform` 对仿射变换解析变换控制点。
- `Transform2D` 采用行/列向量约定在文档明确（设计采用列向量，`compose` 顺序 = 先右后左；测试锁定）。奇异矩阵求逆返回 `Option<Transform2D>`，不产生 `NaN`。
- 3D 数学类型放 `geom`：`Mat4` 列主序、右手系；`Frustum` 由视图/投影矩阵提取 6 个平面；`Ray`/`Plane` 只提供基础相交（拾取阶段 5.6 用）。所有数学操作纯仓颉、可单测。

### D4. 图元 API 与退化

- 2D 图元工厂统一返回 `Path`（`line` / `polyline` / `rect` / `roundedRect` / `circle` / `ellipse` / `arc` / `triangle` / `polygon` / `sineWave` / `squareWave` / `parabola` / `hyperbola` / `bezier` / `parametric` / `dataPolyline` / `scatter` / `stepLine`）。默认参数产完整形状；`domain` / 起止角可截取；非法参数（`duty ∉ [0,1]`、负半径、负尺寸、非法 domain）抛 `GfxException(InvalidArgument)`。
- 3D 图元工厂统一返回 `Mesh`（`plane` / `polygon3` / `polyhedron` / `box` / `prism` / `pyramid` / `regularPolyhedron` / `sphere` / `ellipsoid` / `cylinder` / `cone` / `paraboloid` / `hyperboloid` / `torus` / `surface` / `heightField`）；同时支持 `Points` / `Line` / `Sprite` 同级实体。`polygon3` 校验共面（容忍 1e-9 相对误差），`polyhedron` 校验顶点/面索引与退化面（三点共线）并给出明确错误。
- `Geometry`（顶点属性位置/法线/UV/索引/分组）+ `Material`（颜色、线框/曲面、双面、光照开关）分离，`Mesh = Geometry + Material`（材质可作为 Mesh 的绘制属性或独立参数，默认简单光照、双面、`fill`）。`wireframe` 只画边；`lighting = None` 输出纯色。
- 自适应细分：2D 曲线按屏幕空间误差 `0.25–0.5 px` 默认容差（`flatten` 参数）；3D 曲面默认按屏幕像素误差/相机距离映射到容差，`segments` / `tolerance` 可覆盖；网格缓存 key = `(参数签名 → 版本号, 容差, 细分策略)`，仅相机/变换变化时复用网格。测试锁定「相机移动不重建网格」「参数/版本变化重建」。
- 默认样式：图元工厂只产几何；绘制时样式缺省取 `DrawStyle` 内置默认（1 px 深色描边、灰色填充），`f_ui` 后续用主题覆盖（`Canvas` 可传样式）。

### D5. Bitmap、颜色与混合

- `Bitmap`：RGBA8、行优先、**非预乘**（与 `f_svg.SvgBitmap` 约定一致），`pixels.size == width * height * 4`；提供 `pixel/setPixel/fill/blendTo`（`blendTo` 以预乘中间值做 source-over 再反预乘写回）；宽高与像素数上限校验（避免乘法溢出）。
- 内部混合统一用预乘 RGBA（`Float64` 或定点，按热点选择）；alpha/coverage 0 与 1 走快路径；所有混合公式抽纯函数并单测（含半透明、透明、多次叠加）。
- `Color` 为 0–1 浮点 RGBA，8 位转换用四舍五入并夹到 0–255；`lerp` 线性插值。

### D6. 绘制场景（CoW）与 Painter

- `DrawScene` 是持久化树（`SceneNode`：几何/样式/变换/裁剪/图层/子节点/稳定 `nodeId`）；`SceneBuilder` 构建不可变场景；更新节点返回新 `DrawScene`，未受影响子树共享，旧场景保持可读；每个场景带 `revision` 与根脏区 `Rect`（由变更节点的新旧包围盒并集得到）。
- 纯交互态（hover/press/focus）更新只替换受影响节点的样式/属性（写时复制），不重建路径/网格/布局（`f_ui` 后续调用路径）；无变化时不产生脏区。
- `DrawCommand` 指令类型：`FillPath` / `StrokePath` / `FillRect` / `FillRoundedRect` / `DrawImage` / `DrawTextRun` / `DrawScene3D` / `PushClip` / `PopClip` / `PushLayer` / `PopLayer` / `DrawEffectGroup` / `DrawShadow` 等；指令只含语义参数，不含 CPU 专属字段。
- `Painter` 接口：`render(scene: DrawScene, target: Bitmap, dirty: Option<Rect>): RenderStats`（以及可选 `submit` 增量入口）；`CpuRasterizer <: Painter` 为阶段 0 实现；GPU 后端以后实现同一接口。`Canvas` 是面向应用/`f_ui` 的场景构建便捷门面（`canvas.line/circle/.../draw(scene)` 等把命令写入内部 `DrawScene` 构建器）。
- 场景检查/导出不依赖光栅器：可遍历 `SceneNode`/指令列表断言结构与版本。

### D7. CPU 光栅核心算法

- **解析 AA**：路径填充用扫描线 + 活动边表 + 像素覆盖率面积累积（signed-area coverage，非 4×4 超采样）；非零环绕规则；每行收集 `(x, coverage)` 跨度写入。对轴对齐矩形/圆角矩形提供专用快路径（圆角四象限解析覆盖率 + 直边 span 填充），保证 hover 脏区 ≤ 2 ms。
- **填充/描边**：`Path` 填充直接走覆盖扫描；描边先把路径偏移/展开为轮廓多边形（支持 `Butt/Round/Square` cap、`Miter/Round/Bevel` join、`miterLimit`），再按填充绘制；零长度/退化子路径跳过并记录诊断。
- **渐变**：线性渐变按投影参数 `t = dot(p - p0, dir) / |dir|²` 预计算每像素位置（按行增量）；径向渐变按距离/半径计算；默认 clamp；渐变对象与路径/矩形绑定，带缓存 key。
- **裁剪**：矩形裁剪用区间求交；路径裁剪生成覆盖掩码（alpha mask，按路径内容签名缓存）；裁剪栈只保存不可变条目，`save/restore` 成对校验。
- **图层与离屏**：`Layer` 画到离屏 `Bitmap`，合成时按 opacity 与 source-over 合并；离屏分配走统一内存上限（字节/数量）；超出时抛明确错误或按策略降级。
- **阴影**：先渲染形状 alpha 到临时掩码，再做可分离模糊（3 次盒式模糊近似高斯，半径由 blur radius 推导；固定迭代、确定性），偏移后以阴影颜色合成到目标；大半径受离屏上限保护。
- **效果组**：组内内容先绘到离屏层，按 `normal` / `multiply` 合成；线性 Alpha 遮罩用 1D 渐变生成 alpha 掩码；`backdropBlur` 先取组区域背后的目标像素做模糊再合成；嵌套深度与离屏字节上限检查，超限降级并置 `RenderStats.degraded`。
- **图片**：最近邻/双线性采样（双线性用预乘避免透明边黑边）；九宫格按 9 个子矩形映射；越界 clamp；尺寸非法/空图报错。
- **文本行**：输入 `TextRun`（字形位图/图集引用、位置、advance、基线、颜色、可用占位位图）；只做 alpha 覆盖 blit；不读取字体文件、不依赖 `f_font`。
- **增量渲染**：`renderDirty(dirtyRect)`：把脏区与目标位图求交并裁剪；只遍历影响脏区的节点（场景节点记录旧/新包围盒）；空脏区直接返回零工作；与全量渲染逐字节一致由测试保证。多脏区支持合并为外接矩形或逐个提交（API 接受数组，内部合并策略按面积选择，测试覆盖）。
- **缓存**：`LayerCache`（图层位图）、`ContentCache`（字形/文本行/图片/路径裁剪掩码/网格），key 用内容签名（FNV-1a/murmur，来自 `f_util` 或内部等价实现）+ 版本/代次；`f_cache` 的容量/寿命/淘汰管理；淘汰回调释放资源；缓存命中/未命中计入统计。

### D8. 资源生命周期

- 大块资源（`Bitmap`、`Layer`、离屏缓冲、`GlyphAtlas`、`Mesh` 的顶点/索引缓冲、缓存条目）实现 `Resource`（`std.core.Resource`：`isClosed`/`close`）或带引用计数句柄：`retain()`/`release()`；`release` 到 0 时确定性释放内部大数组/原生缓冲；try-with-resources 作用域结束自动 `close`。
- 缓存持有引用；淘汰时 release；测试断言创建/释放后 `liveCount`、`liveBytes` 回到基线；离屏/缓存/位图都有上限配置（`GfxLimits`），超限明确失败或降级。
- **替代**：完全依赖 GC。否决——设计文档 §4.2 明确不把大块像素/网格回收全甩给 GC；引用计数可测、可控峰值。

### D9. 3D 管线

- `Camera`：透视（`fov` 用 `Deg`、`near/far`、aspect）与正交；`lookAt`；轨道辅助（orbit/pan/zoom 参数计算）。`near <= 0`、`far <= near` 拒绝。
- 顶点管线：`model → view → projection → clip`（6 平面 Sutherland-Hodgman，三角形裁剪）+ `÷w` → viewport；属性含 position/normal/uv/color；透视正确插值用 `1/w` 权重。
- 光栅：重心坐标 + 边缘函数，top-left rule 避免共享边重复写；边缘 AA 用边缘覆盖率；32 位浮点深度缓冲（`Array<Float32>` 或等效）优先；深度测试为近者赢；深度写入可配置。
- 着色：单方向光（环境光 + 方向光，Lambert/半 Lambert 可选）或平面着色；`lighting = None` 纯色；`Material` 支持 `fill`/`wireframe`、双面、法线材质；wireframe 用边线光栅（与 2D 描边共享线宽/AA 逻辑或专用边光栅）。
- 节点树与图层：`Object3D`（transform、visible、layerMask、children、附件几何）；场景遍历时继承变换、先按 `visible`/图层掩码剔除，再变换/裁剪；`ClippingGroup` 支持屏幕空间裁剪栈与相机空间裁剪平面（至少支持一种并测试；设计文档要求组裁剪叠加统一裁剪栈）。
- 半透明：收集透明三角形，按相机空间深度降序（远→近）排序后绘制；`stable sort` 保证同深度稳定；OIT 后置。
- 2D/3D 共处：`canvas.draw(scene)` 与 `Scene3D` 渲染到离屏位图，按统一裁剪栈/图层透明度合成；`Scene3D` 节点的脏区单独重绘；离屏尺寸/深度缓冲计入 `GfxLimits`；超预算按「网格容差 → 视口分辨率 → 线框」降级并记录。
- 性能基准场景：64×32 球面（约 4096 三角形）512×512 ≤ 30 ms（单线程 `-O2`）；实现时避免每三角形分配、预分配裁剪/插值临时缓冲。

### D10. PNG 编解码

- 编码：RGBA8 / RGB8 / 灰度8 / 灰度+Alpha8；签名 + IHDR + IDAT（zlib 压缩、filter 0、Adler-32）+ IEND；CRC32 查表/标准实现；输入确定性输出逐字节一致；复用 `stdx.compress.zlib`（WrapType.DeflateFormat 或等价，加 zlib 头与 Adler-32，写法对齐 `f_svg` 的确定性编码）。
- 解码：校验签名；解析 IHDR（8 位、非隔行、color type 0/2/3/4/6、位深 8）；PLTE/tRNS；IDAT 拼接解压（校验 Adler-32）；filter 0–4 还原；CRC 校验每块；拒绝 16 位/隔行/未知关键块/截断/超限；像素上限 16M、流上限 64MB、累计像素预算（可配置）在分配前检查；返回 `Bitmap`（或原始格式转换）。
- **安全**：所有尺寸/长度乘法用防溢出检查；错误全部走 `GfxException`（含 `SizeLimit`/`DecodeFailed`/`Unsupported` 等 kind）；不 panic。
- **替代**：直接移植 `f_svg` 的 PNG 类并 import `f_svg`。否决——核心不得依赖 `f_svg`；可在 `f_gfx/png` 内重写/搬迁实现（保留 Apache-2.0 版权头）。

### D11. 性能与诊断

- 基准入口：`f_gfx/src/bench/`（或 `*_bench_test.cj`）提供固定场景与可读报告；执行需 `-O2`、单线程、headless；每场景预热 + ≥5 次重复，输出中位数/P95 与通过情况；`cjpm test` 可跑功能与像素断言，性能门禁用 `-O2` 脚本/命令显式执行。
- 预算：2D 1024² 典型控件画面 ≤ 50 ms；hover 脏区 ≤ 2 ms；文本滚动逐帧 ≤ 16 ms；CPU 磨砂玻璃子集 256×256（模糊半径 12，quality Low/Medium）≤ 8 ms；3D 球面 ≤ 30 ms。基准场景固定（纯色/圆角/少量渐变、单按钮 hover、虚拟列表滚动、磨砂玻璃区域、球面）；超预算先优化或按降级路径处理；完整液态玻璃折射/高光 benchmark 在阶段 5.2 GPU 立项。
- 热点优化：矩形/圆角专用快路径；span 填充；脏区裁剪；避免每帧/每像素新对象；预分配 scratch；缓存键快速哈希；渐变按行增量；路径扁平化/网格只在必要处重建；`-O2`。
- 诊断：`RenderStats` 含阶段耗时（细分、填充、描边、渐变、阴影、合成、3D 变换/裁剪/光栅/着色、PNG）、缓存命中/未命中、脏区面积、指令数、离屏/缓存字节与峰值、降级标志；用 `std.time.MonotonicCounter`（或 f_time）统计；可用编译/运行开关关闭；不引 Tracy。

### D12. 错误模型与 API 约定

- `GfxException <: Exception` 带 `GfxErrorKind`（`InvalidArgument`、`Unsupported`、`SizeLimit`、`DecodeFailed`、`ResourceExhausted` 等）与清晰消息；公共 API 对非法输入显式抛错，不返回垃圾数据；`Result` 风格仅在检测类接口（如 `bounds()` 返回 `Option`、`tryInvert()` 返回 `Option`）使用。
- 所有公开类型/函数放 `public`，测试放在语义所属子包（`*_test.cj`），helper 用 `internal/private`；文件带 Apache-2.0 版权头（年份 2027 或建立年，符合仓库规则）。
- 公共 API 命名与草案对齐（`canvas.circle(center, radius)`、`Scene3D`、`Camera.perspective`、`sphere`/`surface` 等）；设计文档说「命名可调」，实现时以 `design.md` + 代码注释为准，评审前可反馈。

### D13. 测试与 TDD 策略

- 每个任务严格 Red-Green-Refactor：先写失败测试（断言行为缺失，不是编译错误/拼写错误），运行确认 Red，再最小实现转 Green，重构保持绿；每个子包完成后跑该子包全部测试，最后跑 `f_gfx` 全量测试。
- 测试分层：
  - 纯数学/路径/图元：几何断言（点坐标、包围盒、网格顶点数/法线、退化输入错误）。
  - 光栅：小位图（如 16×16、32×32）像素断言 + 参考值（AA 覆盖率、渐变端点、裁剪交集、图层混合、阴影衰减、九宫格角不拉伸、增量 vs 全量逐字节一致）。
  - 3D：小场景深度/遮挡/透视插值/线框/透明排序断言 + 视锥裁剪/剔除统计。
  - PNG：已知字节/往返/损坏数据/安全上限。
  - 性能：固定场景基准（`-O2`），结果输出可读报告；基准不通过作为门禁（在可复现参考环境）。
- 测试运行环境：WSL Ubuntu-24.04 下 `source cangjie.sh` 后模块级 `cjpm test`/`cjpm build`；本机 Windows 的 `cjpm` 不用于最终验收；基准用 `-O2`。

### D14. 模块配套与技能同步

- 模块登记：`.modules` `[include]` 加 `f_gfx`；`f_gfx/README.md` 与 `README_en.md` 成对同步（模块职责、子包、API 摘要、性能预算、依赖与边界）；根 README（如有模块清单）按既有新模块惯例同步；不改根 `cjpm.toml` 聚合依赖。
- 技能 `skills/designing-and-building-gui`：本变更新增 `references/fountain-gui.md`（fountain 图形库定位、性能第一/仓颉原生/不用 C++ 硬约束、当前 `f_gfx` 能力清单（含液态玻璃原语/磨砂子集/降级与可读性约束）、headless 像素/基准验证方式、后续 `f_ui`/`f_view` 接入计划），在 `SKILL.md` 的随包资源与适用说明中引用该文件，并按 `skill-generator` 要求同步 `VERSION.txt` / `CHANGELOG.md`（初始 1.1.0），跑结构校验与收口检查脚本。**不**在本变更中编造完整 UI 设计流程——等 `f_ui`/`f_view` 里程碑再补界面设计/开发章节与真实测试。
- 性能优先与原生仓颉约束同时写入模块 README 与技能参考，避免后续开发或使用技能时引入 C/C++ 包装库或忽略基准。

### D15. 液态玻璃特效（Liquid Glass）

- **归属**：渲染原语放 `f_gfx.raster`（`GlassEffect` 指令/effect pass + `GlassStyle`/`GlassQuality`），不写死成控件或主题；`f_ui` 后续通过主题/角色样式/Modifier 声明 `glassSurface(blur, tint, refraction, highlight, elevation, quality)`，并负责可读性/对比度检查、动画、系统「减少透明效果/减少动态效果」回退。
- **API 形态**：`DrawCommand` 增加 `DrawGlass(shape: Path|RoundedRect, style: GlassStyle)`；`GlassStyle` 含 `blurRadius: Vp`、`tint: Color`、`vibrancy: Float64`、`refraction: Float64`（0–1，CPU 忽略）、`highlight: Float64`（0–1）、`quality: GlassQuality`（`Off`/`Low`/`Medium`/`High`）、`opaqueFallback: Bool`；参数校验（负值/非法档位抛 `InvalidArgument`）；场景可检查、写时复制语义与普通指令一致。
- **背景抓取与前后景分离**：玻璃只处理背景层已绘制像素（不含自身与后续前景）；抓取遵守裁剪栈/变换/DPR；背景快照/模糊结果按 `(背景内容签名, 区域, 模糊半径, tint/vibrancy, DPR)` 缓存；嵌套玻璃抓取深度默认 1（可配），超限降级并标记；前景文本/子节点在玻璃之后绘制、保持清晰。
- **CPU 磨砂子集（阶段 0 交付）**：背景抓取 → 可分离模糊（复用阴影/效果组的盒式近似模糊）→ tint/vibrancy（按 alpha 混合与提亮/饱和调整）→ 圆角裁剪（复用圆角掩码/裁剪栈）→ 边缘高光（沿圆角轮廓的渐变/描边）；不实现折射位移/动态高光。输出确定性，同输入逐字节一致。
- **质量与降级**：`quality = Off` 或 `opaqueFallback`（对应系统「减少透明效果」）输出不透明表面，不抓取背景；CPU 上 `Low/Medium` 运行磨砂子集；CPU 上 `High` 或 `refraction > 0` 降级为磨砂子集并置 `RenderStats.degraded = true`；`refraction = 0 && highlight = 0` 等价于磨砂子集。模糊半径、离屏字节、嵌套深度受 `GfxLimits` 约束，超限降级或拒绝。
- **GPU 完整效果（阶段 5.2 验收）**：GPU 后端实现 `refraction > 0` 的透镜位移（按圆角轮廓高度场或位移映射偏移 backdrop UV，位移受 `refraction` 与最大位移像素上限控制）与动态高光（随光照/边缘角度/交互移动变化）；CPU 后端保持磨砂回退；同一场景 CPU 磨砂与 GPU 磨砂子集逐区域对齐（允许模糊/插值实现误差容差），GPU 完整效果单列质量/性能验收。
- **性能**：CPU 磨砂子集基准 256×256 圆角玻璃区域（模糊半径 12）≤ 8 ms（单线程 `-O2`）；玻璃耗时/缓存/降级计入 `RenderStats`；不得造成既有 2D/3D 基准回归；完整效果 GPU 预算在 5.2 立项时按设备实测确定。
- **替代**：把玻璃效果做成 `f_ui` 里的硬编码控件/主题效果。否决——绕开 `DrawScene`/`Painter` 解耦、缓存、资源上限与 GPU 后端，且无法被 `f_ui` 作为角色样式复用；**替代**：阶段 0 就实现完整折射/动态高光。否决——CPU 成本高、性能预算无法保证，且设计文档已明确 CPU 只做磨砂子集、完整效果随 GPU 后端。

## Risks / Trade-offs

- [解析 AA 与描边几何复杂度超出预期] → 先实现填充/矩形/圆角/简单描边并通过像素断言，再补复杂 join/cap；以 4×4 超采样离线结果作参考校验解析 AA 精度（仅测试用）。
- [性能不达标] → 矩形/圆角专用快路径、span 填充、脏区裁剪、`-O2`、早期基准；超预算按设计降级并记录数据，不无数据接受回归。
- [CoW 场景 API 与后续 `f_ui` 需求不匹配] → 场景只暴露最小节点/指令集与 builder，内部字段保持私有；在 `f_ui` 立项时通过评审调整而不破坏既有语义。
- [3D 精度/裁剪边界错误] → 32 位深度、near/far 校验、透视正确插值单测、视锥裁剪拓扑测试、半透明排序测试。
- [缓存/资源内存膨胀] → 全局 `GfxLimits` + 引用计数 + 淘汰回调 + 内存峰值统计与测试断言；离屏/缓存上限可配。
- [wasm 依赖不可编译] → `f_gfx` 核心不直接依赖 `std.fs`/`std.net`/`std.reflect`/线程；PNG deflate 隔离适配；实现期用 cjcj 编译验证共享依赖（不在本变更交付 wasm 端，但不得把核心写死成原生专属）。
- [PNG 兼容性/安全性] → 只支持明确子集并在文档/错误中说明；损坏输入/超限测试；与 `f_svg` 的 PNG 解码器互相验证已知样本（不 import）。
- [基准环境噪声] → 报告含环境、预热与多次统计；以中位数判定；超预算调查而非直接放宽。
- [技能更新范围膨胀] → 本变更只加 `references/fountain-gui.md` 与入口说明，完整 UI 流程留到 `f_ui`/`f_view` 里程碑；按 `skill-generator` 的校验脚本验收，不伪造测试。
- [液态玻璃 CPU 成本高/影响可读性] → 阶段 0 只交付磨砂子集与 `GlassEffect` 原语，完整折射/动态高光留阶段 5.2 GPU；质量档位 + 不透明回退 + 8 ms CPU 预算 + 缓存/上限；`f_ui` 主题层负责对比度检查与「减少透明效果/动态效果」；技能/README 写清降级与可读性约定。
- [玻璃背景抓取递归/缓存键失效] → 嵌套抓取深度默认 1 且可配上限；缓存键含背景内容签名、区域、模糊半径、tint/vibrancy 与 DPR；前景内容在玻璃之后绘制并测试保持清晰。

## 实现偏差与落地记录

- 依赖：仅标准库 + `stdx.compress.zlib`（见 D2）；`.modules` 新增 `f_gfx`；根 `cjpm.toml` 未改动。
- 缓存与资源：`ContentCache`（字节上限淘汰）与 `GfxResource` / `GfxResourceStats` 在 `f_gfx` 内部实现；玻璃缓存键为区域、半径、`tint`/`vibrancy`/`highlight` 与背景像素 32 位哈希。
- 模糊：最终采用整数可分离盒式滤波（RGBA8 直通、窗口固定 `2r+1`、边界钳制、定点乘倒数），避免每通道浮点数组与逐像素除法；单遍水平+垂直。
- 2D 光栅：填充/圆角/玻璃合成内部区域走快路径（无 SDF、直接字节索引）；玻璃像素合成与全量逐字节一致。
- 3D 光栅：2×2 子采样解析覆盖、标量边系数（无每像素函数调用）、法线朝向用未归一化视线向量判号、光照/背面判定与深度/裁剪语义不变。
- 性能实测（WSL Ubuntu-24.04，cjc 1.3.0-alpha.20261231001009，`-O2` 单线程 headless，中位数/P95）：`2d-typical-1024` 8.33/8.62 ms（≤50），`2d-hover-dirty` 0.13/1.62 ms（≤2），`2d-text-scroll-line` 0.09/0.10 ms（≤16），`glass-frosted-256` 3.26/3.51 ms（≤8），`3d-sphere-4k-512` 15.08/15.32 ms（≤30）；47 个测试全绿。
- 技能：`skills/designing-and-building-gui` 升至 1.1.0，新增 `references/fountain-gui.md`，`quick_validate.py` 通过、`release_engine.py` 8/8 通过（综合 4.80/5.0）。

## Migration Plan

无既有模块/数据迁移。新增 `f_gfx` 模块与 `.modules` 登记；不修改任何既有 API 或运行期行为。回滚方式：删除新增 `f_gfx/` 目录与 `.modules` 中的 `f_gfx` 行、撤回技能新增文件即可。

## Open Questions

- 根 `README.md` / `README_en.md` 的模块清单是否按既有惯例登记 `f_gfx`（实现时按仓库现状确认并保持中英同步）。
- `f_base` / `f_collection` / `f_cache` / `f_util` 在 `cjcj wasm32-js` 下的可编译性需在实现期实测；若个别依赖不可用，优先在 `f_gfx` 内部做最小替代，不改这些既有模块的公开 API。
- PNG 编码是否额外支持 RGB8/灰度以外的 16 位/隔行格式：本阶段明确不支持（错误提示），后续有需求再扩展。
