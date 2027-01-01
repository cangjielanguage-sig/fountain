# Design: 新增字体与文本模块 `f_font`

## Context

- 设计总纲：`docs/图形界面库设计.md` §5（f_font 范围）、§4.2（字形图集/文本行）、§3（模块边界：`f_ui → f_gfx / f_font`）、§9.1（复用清单：`f_svg` 的 TrueType 解析 → `f_font`）。
- 已落地上游：`f_gfx`（`Bitmap`、`ContentCache`、`TextRun` / `TextGlyph`、`Pix`/`Px`/`Fp` 单位、`Color`、`Rect`、`Path`）；`f_gfx/src/raster/Rasterizer.cj:drawText` 只消费 `TextRun` 中每个 `TextGlyph.bitmap` 的 alpha 通道并按 `TextRun.color` 着色。
- 可借鉴源码：`f_svg/src/SvgTrueTypeFont.cj`（同作者、Apache-2.0；`cmap` 4/12、简单/复合 `glyf`、`hmtx`、`kern`/`GPOS` 等）。本变更只复用其算法思路与表读取经验，**不 import `f_svg`、不依赖 `f_base`**（本机 SDK nightly 20261231 下 `f_base` 编译失败，见 `f_gfx/doc/spec/add-f-gfx/design.md` D2 偏差记录）。
- 目标：纯仓颉、性能第一优先、只用 wasm 也可用的 std 子集（不读文件系统、不假设线程、不依赖 `std.reflect`/`std.net`），headless 可测。

## Goals / Non-Goals

**Goals**

1. 从调用方注入的字节解析 TrueType 字体：`head` / `hhea` / `maxp` / `hmtx` / `loca` / `glyf` / `cmap`（格式 4、12）/ 可选 `kern`（格式 0）/ 可选 `OS/2`。
2. 字体注册与选择（族名 / 字重 / 斜体）、按码点回退链、缺失字形处理。
3. 基础整形（`TextShaper` 接口 + 默认 `BasicShaper`）：逐码点映射、`kern` 字距、前进宽度、字母间距、簇索引；复杂整形留阶段 5.4。
4. 断行与段落布局：贪心、简化 CJK 禁则、显式换行、空白、超长硬断、段落尺寸与行几何。
5. 字形栅格化（覆盖率抗锯齿、非零环绕、y 翻转）、字形位图缓存（字节上限）、组装为 `f_gfx` 的 `TextRun` / `TextGlyph`。
6. 性能预算与基准、内建诊断统计、安全上限与稳定错误语义、确定性输出。

**Non-Goals（本版不做）**

- CFF/CFF2/OTF、`.ttc`、WOFF/WOFF2、变量字体、字体 hinting/自动字节码、位图/彩色字形（CBDT/COLR/sbix）。
- 复杂文字整形（阿拉伯 / 印度等连写）、字形替换（GSUB）、GPOS 定位、双向文本（Bidi）、竖排、连字、组合字符归一化。
- 对齐、省略号截断、行内富文本、段落缩进、选区与命中检测（属于 `f_ui` 的布局/控件层）。
- 解析 `name` 表自动发现族名（本版由调用方登记时提供元数据）；字体发现与系统字体扫描（属于 `f_view` / 应用）。

## 模块结构

```text
f_font/
  cjpm.toml                 # version 1.3.2036, dynamic, --dy-std -O2；依赖 f_gfx（path）
  README.md / README_en.md
  doc/spec/add-f-font/      # proposal / specs / design / tasks 副本
  src/
    f_font.cj               # 门面：public import 子包
    ttf/                    # 字节解析：FontReader、TrueTypeFont、GlyphOutline、FontMetrics、KernTable、FontLimits
    font/                   # FontFace / FontId / FontStyle(FontWeight/FontSlant) / FontRegistry / 回退链
    shape/                  # TextStyle、ShapedGlyph、ShapedText、TextShaper 接口、BasicShaper
    layout/                 # BreakOpportunity、LineBreaker、ParagraphLayout、TextLine、TextLayout
    glyph/                  # GlyphRasterizer、GlyphCache、TextRunBuilder、FontStats
    TextEngine?             # 放 fountain::f_font.engine 子包或 font 子包（见 D8）
    test/benchmark 文件与各子包同目录（*_test.cj）
```

依赖方向（无环）：

```text
f_gfx(base/geom/raster) ← ttf ← font ← shape ← layout ← glyph
                                                        ↑
                                                   f_font 门面
```

- `ttf` 只用 std + `f_gfx.base`（`GfxException` 风格的自有异常放 `ttf`）；`font` / `shape` 依赖 `ttf`；`layout` 依赖 `shape` / `font`；`glyph` 依赖 `layout` / `font` / `f_gfx`（`Bitmap`、`ContentCache`、`TextRun`、`TextGlyph`、`Color`）、`f_gfx.geom`（`Rect`）。
- `f_font.cj` 重新导出所有子包（`public import fountain::f_font.{ttf,font,shape,layout,glyph}.*`）。
- `cjpm.toml`：参照 `f_gfx/cjpm.toml`（`cjc-version = "1.3.0"`、`version = "1.3.2036"`、`output-type = "dynamic"`、`compile-option = "--dy-std -O2"`、`[target]` 段与 `f_gfx` 对齐），`[dependencies]` 仅 `"fountain::f_gfx" = { path = "../f_gfx" }`。不依赖 `f_base` / `f_svg` / `f_cache` / stdx（`stdx.compress.zlib` 仅供 `f_gfx.png` 使用）。
- `.modules` 的 `[include]` 在 `f_gfx` 后新增 `f_font`；根 `cjpm.toml` 聚合依赖不动。

## Decisions

### D1. 纯字节解析、无文件系统
`TrueTypeFont.parse(bytes: Array<Byte>, limits!: FontLimits = FONT_DEFAULT_LIMITS)` 只接受内存字节；文件读取由 `f_view` / 应用注入（wasm 下字体随包加载）。所有表访问经统一的边界检查读取器 `FontReader`（偏移 + 长度检查，越界抛 `FontException(InvalidFont)`），不注册文件读取计数/不引入 `std.fs`。

**替代**：提供 `load(path)` 便利函数。否决——会把 `std.fs` 带进核心，破坏 wasm 兼容；调用方一行 `File.readFrom(path)` 足够。

### D2. TrueType 数据模型与解析范围
- 必需表：`head`、`hhea`、`maxp`、`hmtx`、`loca`、`glyf`、`cmap`；可选：`kern`、`OS/2`。表目录按 tag 查找，记录原始偏移/长度；解析时完成表头基本校验（magic `0x00010000` 或 `true`；`ttcf`/`wOFF`/`wOF2`/含 `CFF ` 或 `CFF2` 轮廓 → `Unsupported`）。
- `head`：`unitsPerEm`（16..16384 校验）、`indexToLocFormat`；`maxp`：`numGlyphs`；`hhea`：`ascender`/`descender`/`lineGap`/`numberOfHMetrics`；`hmtx`：按 `numberOfHMetrics` 解析，末尾单值复用；`loca`：短/长格式；`OS/2`：`sxHeight`/`sCapHeight`（版本不足或表缺失为 `None`）。
- `cmap`：优先 Unicode 子表（平台 3 编码 1/10、平台 0）；支持格式 4（段查找，含 `idRangeOffset`）与格式 12（组查找）；其他格式在无可用子表时抛 `Unsupported`。未映射码点返回“缺失”（`Option` 为 `None` 或专用 `GlyphId(0)` 语义，见 D3）。
- `kern`：仅格式 0 的成对值，按 `(left,right)` 建哈希索引；表缺失或版本/格式不支持则 `kern` 恒为 0。
- 字形轮廓在首次请求时解析并缓存于字体对象（按 glyphId），避免全量预解析大字体；解析结果按不可变数据结构保存（不缓存可变引用）。

**替代**：全量预解析所有字形。否决——解析成本与内存随字体大小线性增长，UI 通常只用少量字形。**替代**：复用 `f_svg.SvgTrueTypeFont`。否决——`f_svg` 依赖 `f_base` 与 SVG 语义，且核心禁止依赖 `f_svg`；复制/重写解析器保持自包含。

### D3. 数值与坐标系约定
- 字体单位（design units）用 `Int64` / `Float64` 混合：表内坐标保留整数；对外轮廓坐标用 `Float64`（字体单位，y 向上，原点为基线左端）。
- `GlyphId` 用 `Int64`；缺失映射统一通过 `TrueTypeFont.glyphIndex(codePoint): Option<Int64>` 表达（`None` = 无映射），`.notdef` 是字形 0。
- 轮廓类型：`GlyphOutline` 含 `contours: Array<Array<OutlinePoint>>`（每个点 `x: Float64, y: Float64, onCurve: Bool`）与 `bounds: Option<Rect>`（`f_gfx.geom.Rect`，字体单位，空字形为 `None`）；二次贝塞尔按 TrueType 约定处理连续离线点（隐式中点），不在解析层转三次曲线。
- 复合字形组件按 `flags` 应用 `ARG_1_AND_2_ARE_WORDS`、`ARGS_ARE_XY_VALUES`、`WE_HAVE_A_SCALE`、`WE_HAVE_AN_X_AND_Y_SCALE`、`WE_HAVE_A_TWO_BY_TWO`、`MORE_COMPONENTS`；仅支持 XY 偏移（点对齐方式按 0 偏移处理或拒绝，记为 `InvalidFont`）；递归深度超过 `FontLimits.maxCompositeDepth`（默认 8）抛 `InvalidFont`，并维护活动集合防环。
- 缩放：像素值 = 字体单位 × `fontSizePx / unitsPerEm`；布局阶段 y 向下（与 `f_gfx` 位图坐标一致），栅格化时翻转 y。

### D4. 字体注册、选择与回退
- `FontFace` 持有 `TrueTypeFont` 与元数据（`family: String`、`weight: Int64`、`slant: FontSlant`、`FontId`）；`FontRegistry` 分配递增 `FontId` 并持有表；`register(face)` 或 `registerParsed(bytes, family, weight, slant, limits)` 返回 `FontId` / `FontFace`。
- 字重采用 CSS 常见值 `1..1000`（`Normal = 400`、`Medium = 500`、`SemiBold = 600`、`Bold = 700`），不做严格区间校验，仅要求 `>= 1`。
- 选择算法：过滤同族同斜体（斜体缺失时回退同族正体）→ 取字重差最小者（差值相同取更大字重，与 CSS 字体匹配一致）→ 无族匹配返回 `None`。
- 回退链：全局默认回退族列表 + 可按族覆盖；整形时对每个码点按 主字体 → 覆盖回退 → 全局回退 依次查询 `glyphIndex`，命中即用；全部缺失时用主字体的字形 0（`.notdef`）并置 `missing = true`。回退字体的 `FontId` 记录在字形上，前进宽度按该字体计算。
- 元数据显式提供：不解析 `name` 表，避免名称表编码/语言复杂度；后续需要时再扩展，不破坏现有 API。

### D5. 基础整形（`TextShaper`）
- `TextStyle`：`family: String`（族名）、`fontSizePx: Float64`、`weight: Int64 = 400`、`slant: FontSlant = Upright`、`letterSpacing: Float64 = 0.0`、`lineHeight: Float64 = 1.2`；构造校验：`fontSizePx > 0`、`letterSpacing >= 0`、`lineHeight > 0`，否则 `FontException(InvalidArgument)`。
- 接口：`public interface TextShaper { func shape(text: String, style: TextStyle, registry: FontRegistry): ShapedText }`；默认实现 `BasicShaper`。
- 遍历字符串按 Unicode 标量（仓颉 `String` 的 runes/字符迭代；`cluster` 为码点序号）。每个码点经回退链得到 `(fontId, glyphId)`，输出 `ShapedGlyph{fontId, glyphId, codePoint, cluster, xAdvance, xOffset, yOffset, missing}`。
- 前进量：`advance = hmtx.advance * fontSizePx / unitsPerEm + letterSpacing`（每个字形后加 `letterSpacing`，包括末尾——由布局在行尾统一不计入行宽或保留？约定：计入 `ShapedGlyph.xAdvance`，行宽扣除最后一个字形的 `letterSpacing`）。`kern`：相邻两字形同一字体时，前一字形 `xAdvance += kern(left,right) * fontSizePx / unitsPerEm`。`xOffset/yOffset` 本期恒 0（留给复杂整形）。
- `ShapedText{glyphs: Array<ShapedGlyph>, width: Float64, ascent: Float64, descent: Float64, missingCount: Int64}`；宽度为各 `xAdvance` 之和（含尾随 `letterSpacing`，布局按行宽定义使用）。
- 无 GSUB/GPOS/连字：每个码点严格对应一个字形（`.notdef` 也占位）；组合字符不做归一化/叠放，按独立字形处理并在文档写明。

**替代**：直接做 HarfBuzz 子集。否决——工作量超出整个控件库且本阶段只需拉丁 + CJK 基础行为；`TextShaper` 接口保证阶段 5.4 可替换而不动布局与 f_ui。

### D6. 断行与段落布局
- `LineBreaker` / `TextLayout.layout(text, style, registry, maxWidth: Option<Float64>, shaper!): ParagraphLayout`。
- 断行机会：空格后、连字符后（连字符保留在上一行）、CJK 表意字符之间；字母/数字连续序列内无机会（同一“词”）；换行符 `\n` / `\r\n` / `\r` 强制换行；`\t` 视为单个空格；不设 `maxWidth` 时仅显式换行。字符串切分以码点为单位，记录 `startCluster` / `endCluster`（左闭右开）。
- 简化 CJK 禁则（可行集，与设计 §5 “CJK 禁则（简化 UAX#14）”一致）：行首禁字符集（闭标点/省略号/长音/间隔等）与行尾禁字符集（开标点等）作为常量表；禁止断点 = 会在下一行行首产生禁字符，或在当前行行尾留下禁字符。与断行机会冲突时禁则优先：把断点回退到前一个合法位置；若回退后该行变空则忽略禁则强制硬断，保证终止。
- 贪心：在当前行从上一个断点后累计字形宽度（含 `kern`，不含行尾 `letterSpacing` 与外层空白），若加入下一片段后宽度 > `maxWidth` 且存在更早合法断点则在该点换行；若单个不可断片段本身宽度 > `maxWidth`，按字形逐个放入当前行直到满行后硬断（字符级），标记 `ParagraphLayout.overflow = true`；空行保留行高。
- 输出：`ParagraphLayout{lines: Array<TextLine>, width: Float64, height: Float64, overflow: Bool, missingGlyphs: Int64}`；`TextLine{glyphs: Array<ShapedGlyph>, startCluster: Int64, endCluster: Int64, width: Float64, baselineY: Float64}`；`baselineY = lineIndex * lineHeightPx + ascent`（`lineHeightPx = fontSizePx * style.lineHeight`）；`height = lineCount * lineHeightPx`（空字符串 0 行、宽高 0）；行内字形用 `ShapedGlyph` 的累计横坐标（从 0 起）给出，布局结果不存绝对 x（由 `TextRunBuilder` 应用原点）。`width` 为最宽行宽度。
- 行宽定义：行宽 = 行内字形 `xAdvance` 之和减去最后一个字形追加的 `letterSpacing`，并排除行首/行尾空白字形的前进量（空白仍保留在字形序列中，绘制时无位图）。

### D7. 字形栅格化与缓存
- `GlyphRasterizer.rasterize(font: TrueTypeFont, glyphId: Int64, sizePx: Float64, limits!): Option<Bitmap>`：
  - 量化：`sizeQ = round(sizePx * 4)`（1/4 像素步长），实际使用 `sizeQ / 4.0`；`sizeQ <= 0` 拒绝。
  - 轮廓 → 像素坐标（缩放 + y 翻转，整数/浮点边界按像素中心 `+0.5` 对齐规则）；二次贝塞尔自适应扁平化为线段（平坦度阈值约 0.25 px，递归深度上限）；连续封闭轮廓构成有向边。
  - 覆盖率填充：扫描线 + 活动边，按 signed-area 解析覆盖率（每行 `(x, coverage)` 跨度累加），非零环绕规则决定填充（保留孔洞）；输出位图宽高为包围盒向上取整（`ceil`），原点为位图左上角；像素 alpha = `quantize(coverage)`，RGB = 255（`f_gfx` 按 alpha 着色）。
  - 空轮廓/空格 → `None`；位图尺寸 0 → `None`。
- 缓存：`GlyphCache` 包装 `f_gfx.raster.ContentCache(maxBytes)`（复用既有字节上限与 LRU 淘汰语义），键为 `"${fontId}:${glyphId}:${sizeQ}"`；字节数 `width * height * 4`；单条超过上限时绕过缓存直接返回；暴露 `hits` / `misses` / `usedBytes` / `rasterizedCount`。缓存默认上限 `FontLimits.maxGlyphCacheBytes = 8 MiB`。
- 不在本版打包单一图集纹理：`f_gfx.raster.TextRun` 消费独立的 `TextGlyph.bitmap`，位图缓存即内存边界；后续 GPU 后端需要图集时在 `f_ui`/GPU 里程碑基于同一缓存键扩展，不改变本模块公开语义。
- `TextRunBuilder.build(layout: ParagraphLayout, originX: Float64, originY: Float64, color: Color, cache: GlyphCache, engine?): Array<f_gfx.raster.TextRun>`：
  - 字形原点：`glyphX = originX + 行内累计横坐标`（累计前进量，舍入规则：位图左上角 x = `round(glyphX + bearingX)`；`bearingX` 来自轮廓边界左端缩放），`glyphY = originY + line.baselineY - ascentOfBitmap`（位图左上角 = 基线 y − 字形顶端）。采用整数像素定位（v1 不做亚像素横向定位，保证确定性）；`TextGlyph.advance` = `ShapedGlyph.xAdvance`；位图 `bitmap: Option<Bitmap>`。
  - 每个有字形行输出一个 `TextRun(glyphs, color)`；整段返回 `Array<TextRun>`（每行一个，多行段落按行顺序）；空行也返回空字形列表的 run 或不返回——约定：每行都返回一个 `TextRun`，空行 `glyphs` 为空数组。
  - `TextGlyph.x/y` 为位图左上角在目标位图坐标系的像素坐标（与 `f_gfx` `drawText` 的 `round(g.x)`/`round(g.y)` 一致）；`color` 原样传给 `TextRun`。

### D8. 引擎门面与诊断
- 根门面之外提供 `TextEngine`（放 `font` 子包或独立 `engine` 子包，定稿放 `fountain::f_font.engine`）：持有 `FontRegistry`、`GlyphCache`、`TextShaper`（默认 `BasicShaper`）、`FontLimits` 与 `FontStats`；API：`register(bytes, family, weight, slant)`、`setFallback`、`resolve`、`shape(text, style)`、`layout(text, style, maxWidth!)`、`buildRuns(layout, originX, originY, color)`、`rasterize(fontId, glyphId, sizePx)`、`clearCache`。
- `FontStats`：`parseNs`、`shapeNs`、`layoutNs`、`rasterNs`、`rasterizedGlyphs`、`cacheHits`、`cacheMisses`、`missingGlyphs`、`cacheBytes`；`engine.diagnosticsEnabled` 默认 `true`，置 `false` 时不更新耗时/计数（热路径零测量开销），输出不变。
- 计时使用 `std.time.MonoTime`（与 `f_gfx` 相同，wasm 可用性待验证，若不可用则改用可选注入计时器；记录风险）。

### D9. 安全上限与错误语义
- `FontErrorKind`：`InvalidFont`、`Unsupported`、`SizeLimit`、`InvalidArgument`；`FontException <: Exception` 携带 `kind` 与消息，`toString` 可读。
- `FontLimits` 默认：`maxFontBytes = 32 MiB`、`maxGlyphs = 65536`、`maxPointsPerGlyph = 10000`、`maxCompositeDepth = 8`、`maxCmapSegments = 4096`、`maxKernPairs = 65536`、`maxGlyphCacheBytes = 8 MiB`；全部可构造覆盖。
- 结构错误在解析时抛出（缺表、截断、越界偏移、非法 `unitsPerEm`）；超限抛 `SizeLimit`；单字形损坏在 `outline()` 时抛 `InvalidFont` 或返回 `None`（约定：字体结构级损坏抛异常；单个字形轮廓数据损坏返回 `None` 并在整形/栅格化时作为缺失处理，不使整段文本失败——写入测试）。
- 所有输入（码点范围 0..0x10FFFF 外、负字号、越界 glyphId）均需校验，不得越界/崩溃。

### D10. 测试策略（TDD，无外部字体二进制）
- 测试内提供合成 TrueType 构造器（类似 `f_svg` 测试的 `m4BuildTtf` 思路）：按字段拼装 `head` / `hhea` / `maxp` / `hmtx` / `loca` / `glyf` / `cmap`（4 与 12）/ `kern` / `OS/2`，可配置字形数、简单字形轮廓（矩形、三角形、带曲线与孔洞）、复合字形（偏移、缩放、2×2）、损坏/超限变体。
- 断言层次：表解析与映射断言；轮廓点列与边界；度量/字距数值；整形前进量与簇；断行位置（含禁则与硬断）；栅格化像素（中心覆盖率、孔洞、AA 边界、包围盒）；缓存命中/淘汰与位图字节上限；`TextRun` 位置；确定性（两次逐字节相同）；性能基准（`bench` 文件随模块）。
- 测试不依赖系统字体文件与网络；不提交字体二进制。

### D11. 文档与技能
- `f_font/README.md` 与 `README_en.md` 成对同步（职责、子包、依赖、API 摘要、能力边界/非目标、性能预算与实测、示例、后续接入）。
- 根 `README.md` / `README_en.md` 登记 `f_font`（场景表与模块小节）；`.modules` 增加 `f_font`。
- 技能 `skills/designing-and-building-gui`（worktree 内 1.1.0）升至 1.2.0：`references/fountain-gui.md` 增加 `f_font` 能力、文本验收（度量/断行/CJK/缺失字形/性能）与 `TextRun` 组装说明；`SKILL.md` 相关条目链接；`VERSION.txt` 与 `CHANGELOG.md` 同步；按 `skill-generator` 记录 RED 基线并跑 `quick_validate.py` / `release_engine.py`。

### D12. 被否决的替代方案
- 在 `f_gfx` 内实现字体解析：否决——`f_gfx` 职责是渲染内核，字体解析/整形独立演进（且 `f_ui` 只需要 `TextShaper` 接口）。
- 依赖 `f_svg` 的 `SvgTrueTypeFont`：否决——核心不依赖 `f_svg`，且 `f_svg` 依赖 `f_base`（本机不可编译）。
- 第三方字体/整形库：否决——零三方依赖。
- 解析 `name` 表自动发现族名、解析 CFF/OTF、复杂整形、Bidi：否决/后置——本阶段明确边界，接口预留后续扩展。

## Risks / Trade-offs

- [CJK 字体多为 CFF/OTF] → 本版只支持 `glyf` 字体（如 Noto Sans CJK 的 TTF 变体 / Source Han Sans TTF）；README 明确写出，后续里程碑补 CFF；不隐藏该限制。
- [字形栅格化性能与大轮廓] → 量化尺寸 + 字节上限缓存 + 解析覆盖率 + 扁平化阈值；基准断言 32px ≤0.5 ms；超预算先优化并在设计记录。
- [简化禁则不满足所有排版规范] → 明确“简化 UAX#14 子集”，用固定字符集表 + 单测覆盖常见闭/开标点；不承诺完整断行算法。
- [`std.time.MonoTime` 在 wasm/cjcj 的可用性] → 与 `f_gfx` 相同风险；若不可用采用可选注入计时器/禁用统计（记录 WORKAROUND）。
- [f_gfx 的 `ContentCache` 容量与淘汰语义不足] → 先复用；若需要按字形大小精确记账，在 `GlyphCache` 包装层做字节核算与上限保护（必要时在 `f_font` 内实现最小 LRU，不改 `f_gfx` 公开 API）。
- [字体字节不受信任] → 所有表读取边界检查 + 资源上限 + 拒绝对齐/超大分配；损坏输入用例覆盖。
- [文本行定位与 `f_gfx` drawText 坐标约定] → 用 `TextGlyph.x/y` 为位图左上角像素坐标、`TextRunBuilder` 应用原点；用像素断言锁定。

## 实现偏差与落地记录

- 子包新增 `engine`（`TextEngine`/`FontStats` 放在 `fountain::f_font.engine`），其余按 D1 组织；`cjpm.toml` 按用户要求 `cjc-version = "1.3.0"`（全仓模块同步为 1.3.0），依赖仅 `fountain::f_gfx`。
- 解析：`TrueTypeFont` 表读取全部经 `FontReader` 边界检查；`cmap` 优先选 (3,10) > (0,*) > (3,1) > (0,*) 格式 12/4 子表；`kern` 只接受版本 0、格式 0 且 horizontal 位为 1 的子表；`OS/2` 仅版本 ≥ 2 且长度 ≥ 90 时读 `sxHeight`/`sCapHeight`，否则为 `None`。
- 轮廓：`glyphOutline` 返回 `Option<GlyphOutline>`（空字形 `Some` 空轮廓；单字形数据损坏返回 `None`；复合递归超限/循环引用/按点对齐取点抛 `InvalidFont`）；`bounds` 由实际点（含离线控制点）计算，复合字形合并子轮廓后重算。
- 整形/布局：`BasicShaper` 在字体族未登记（解析链为空）时抛 `FontException(InvalidArgument)`；`TextLine` 额外暴露 `hardBreak` 与 `missingCount`；`ParagraphLayout` 额外暴露 `fontSizePx`、`lineHeightPx`、`ascent`、`descent`；禁则回退实现为「前一个字符随闭标点移到下一行 / 开标点并入下一字符所在行」，无法回退时整对保留在当前行（可能超过 `maxWidth` 并置 `overflow`）；自定义 `TextShaper` 的输出按 `cluster` 聚合前进量并驱动断行。
- 字形/缓存：`GlyphCache` 直接包装 `f_gfx.raster.ContentCache`，键 `fontId:glyphId:sizeQ`，`quantizeSizePx` 四舍五入到 1/4 像素；`GlyphRasterizer` 对单字形位图设 4M 像素上限（超出 `SizeLimit`）；`TextRunBuilder` 缺失字形输出 `bitmap = None` 且不栅格化 `.notdef`；位图原点按字形包围盒像素值取整，`TextGlyph.x/y` 加段落原点与基线；每行（含空行）输出一个 `TextRun`。
- 诊断：`FontStats` 包含 `parseNs`/`shapeNs`/`layoutNs`/`rasterNs`（解析/整形/布局/栅格化的累计耗时）、`rasterizedGlyphs`、`cacheHits`/`cacheMisses`（缓存累计值）、`missingGlyphs`（`shape` 与 `layout` 累计缺失数）、`cacheBytes`；`diagnosticsEnabled = false` 时上述字段均不更新，输出结果不变。
- 测试：`src/FontBuilder_test.cj` 提供合成 TrueType 构造器（简单/复合/2×2/曲线、cmap 4/12/双表/字形数组、kern、OS/2、短/长 loca、hmtx 尾部复用），共 24 个用例全部通过；覆盖禁用 cmap 格式、损坏字形、各 `FontLimits` 上限、CJK 禁则回退、`f_gfx` 集成渲染与 `skippedGlyphs`。
- 性能实测（WSL Ubuntu-24.04，cjc 1.3.0-alpha，`-O2` 单线程 headless，合成字体，中位数/P95）：`glyph-raster-32` 0.025/0.035 ms（≤0.5），`shape-layout-1000cjk` 0.223/0.288 ms（≤8），`shape-layout-1000cjk-repeat` 0.199/0.262 ms（≤8），`glyph-cache-lookup-1000` 0.012/0.012 ms（≤1）；全部达标。
- 技能：`skills/designing-and-building-gui` 升至 1.2.0（`references/fountain-gui.md` 新增「文字与字体（f_font）」章节与限制/验收说明），`quick_validate.py` 通过、`release_engine.py` 8/8 通过。

## Migration Plan

- 无既有数据/API 迁移。新增 `f_font/` 目录、`.modules` 登记与 README 更新；`f_gfx` 不改公开 API。回滚：删除 `f_font/` 与 `.modules` 中的 `f_font` 行、撤回相关 README/技能改动。

## Open Questions

- `name` 表族名自动解析是否在后续小版本补充（当前由调用方登记元数据）。
- wasm 下 `std.time.MonoTime` 与 `f_gfx` 依赖链的 `stdx.compress.zlib` 可用性需在 wasm 里程碑实测（本变更不交付 wasm 产物，但保持无平台 IO）。
- 阶段 5.4 复杂整形（HarfBuzz 类）与 bidi 由 `TextShaper` 接口扩展，届时评审是否拆分独立模块或扩展 `f_font`。
