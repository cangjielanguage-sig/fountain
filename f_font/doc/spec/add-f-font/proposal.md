# Proposal: 新增字体与文本模块 `f_font`

## Why

`f_gfx` 已具备文本绘制能力，但 `TextRun` / `TextGlyph` 只消费预先光栅化的字形位图；fountain 目前没有任何模块负责 TrueType 字体解析、字形查询、字体回退、基础整形、断行与字形栅格化。图形界面管线的下一环（`f_ui`）必须依赖真实文本排版，否则控件只能画占位色块。因此现在补齐阶段 1 的 `f_font`：纯仓颉、只用 wasm 也可用的 std 子集、性能第一优先，并与 `f_gfx` 的文本行接口直接打通。

`f_svg` 内已有一份同作者的 TrueType 解析实现（`SvgTrueTypeFont`：`cmap` 4/12、简单/复合 `glyf`、度量与 kerning），但 `f_svg` 依赖 `f_base` 与 SVG 语义，核心不得依赖 `f_svg`，也不引入 `f_base`（当前本机 SDK 下 `f_base` 无法编译）。因此 `f_font` 自包含重写解析器，复用其算法思路与测试向量构造方法，不 import `f_svg`。

## What Changes

- 新增模块 `f_font`（纯仓颉、`output-type = "dynamic"`、`--dy-std -O2`、版本 `1.3.2036`），唯一模块依赖为 `f_gfx`（复用 `Bitmap`、`ContentCache`、`TextRun` / `TextGlyph`、`Color` 与几何值类型）；不依赖 `f_base` / `f_svg` / `std.fs`。
- **TrueType 解析（`ttf` 子包）**：从调用方注入的字节解析字体（不读文件系统）；支持 `head` / `hhea` / `maxp` / `hmtx` / `loca` / `glyf` / `cmap`（格式 4 与 12）/ 可选 `kern`（格式 0）/ 可选 `OS/2`；简单与复合字形轮廓（二次贝塞尔、复合变换与递归深度上限）；`FontLimits` 安全上限；`FontException` / `FontErrorKind` 错误语义；CFF/OTF、`.ttc`、WOFF、可变字体、hinting 明确不支持。
- **字体注册与基础整形（`font` / `shape` 子包）**：`FontRegistry` 按族名、字重、斜体登记与选择（显式元数据，不解析 `name` 表）；按码点的回退链与缺失字形处理；`TextShaper` 接口 + 默认 `BasicShaper`（LTR 水平、逐码点映射、`kern` 字距、`advance` 累计、`cluster` 记录、`letterSpacing`）；替换接口为阶段 5.4 复杂整形预留。
- **断行与段落布局（`layout` 子包）**：贪心断行、简化 CJK 禁则（行首禁闭标点 / 行尾禁开标点）、拉丁单词整体换行与超长单词字符级硬断、显式换行与空白处理；输出段落行、行宽、行高、基线偏移与总尺寸；对齐、省略号截断、双向文本与竖排不在本期。
- **字形栅格化与文本行（`glyph` 子包）**：解析覆盖率抗锯齿（非零环绕）、y 轴翻转、尺寸 1/4 像素量化；复用 `f_gfx.raster.ContentCache` 按字节上限缓存字形位图并统计命中；`TextRunBuilder` 把布局结果组装为 `f_gfx` 的 `TextRun` / `TextGlyph`（位图 alpha 为覆盖率，颜色取自 run）。
- **文本引擎门面与诊断**：`TextEngine` 统一持有注册表、形、布局与字形缓存；`FontStats` 记录阶段耗时、字形栅格数、缓存命中/未命中与缺失字形数，关闭诊断时零测量开销。
- **性能基准**：`-O2` 单线程 headless，固定合成字体的栅格化、整形+布局、缓存查找预算并断言；超预算先优化或按设计降级并记录证据。
- 文档与配套：`f_font/README.md` 与 `README_en.md`、根 `README.md` / `README_en.md` 模块清单、`.modules` 登记 `f_font`、`f_font/doc/spec/add-f-font/` 规格副本；技能 `skills/designing-and-building-gui` 更新 `references/fountain-gui.md` 的字体能力与文本验收说明并升至 1.2.0。

## Capabilities

### New Capabilities

- `f-font/ttf`: TrueType 字节解析、字符映射、简单/复合字形轮廓、字体度量与字距、安全上限与错误语义
- `f-font/shaping`: 字体注册与选择、回退链、基础整形（`TextShaper`）与文本样式/度量换算
- `f-font/layout`: 断行机会、CJK 禁则、贪心换行与超长硬断、段落布局与度量输出
- `f-font/raster`: 字形覆盖率栅格化、字形缓存与字节上限、与 `f_gfx` `TextRun` / `TextGlyph` 的组装、确定性与资源统计
- `f-font/performance`: 字体处理各阶段性能预算、基准测量口径、内建诊断统计与回归门禁

### Modified Capabilities

（无：全新模块，不修改既有能力规格。）

## Impact

- 新增目录 `f_font/`（`src/ttf`、`src/font`、`src/shape`、`src/layout`、`src/glyph`、门面 `src/f_font.cj`、测试与基准、`doc/spec/add-f-font/`、中英 README）。
- `.modules` 的 `[include]` 增加 `f_font`；根 `cjpm.toml` 聚合依赖不动；根 README 中英同步登记模块。
- 依赖 `f_gfx`（path 依赖）；不修改 `f_gfx` 公开 API；不引入 `f_base` / `f_svg` 依赖。
- 技能仓库 `skills/designing-and-building-gui` 升至 1.2.0（补充字体与文本验收说明）。
- 文档 `docs/图形界面库设计.md` 仅在需要时补记落地状态（可选）。
