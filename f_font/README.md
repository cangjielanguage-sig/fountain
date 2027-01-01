# f_font

图形界面库的**字体与文本内核**：从内存字节解析 TrueType 字体（`glyf` / `cmap` 4·12 / `hmtx` / `kern`），字体注册与回退链，基础水平整形（`TextShaper` 可替换），贪心断行与简化 CJK 禁则，解析覆盖率字形栅格化与字节上限缓存，并组装为 `f_gfx` 的 `TextRun` / `TextGlyph`。

纯仓颉实现，不写 C/C++；只依赖仓颉标准库与 `f_gfx`（path 依赖），不依赖 `f_base` / `f_svg` / `f_cache`，不读文件系统；可在任何支持仓颉的平台运行。

> 设计总纲见 [`docs/图形界面库设计.md`](../docs/图形界面库设计.md) §5；本模块规格见 [`doc/spec/add-f-font/`](doc/spec/add-f-font/)。

## 约束与边界

- **性能第一优先**：解析按需、字形轮廓/位图均有缓存与字节上限；栅格化用解析覆盖率抗锯齿；所有基准在 `-O2` 单线程 headless 下断言预算。
- **仓颉原生**：无 C/C++ 绑定、无平台分支；字体文件读取由平台端注入字节（`std.fs` 不进入本模块）。
- **本期支持**：TrueType `glyf` 简单/复合字形、`cmap` 格式 4 与 12、`hmtx`、`hhea`/`head`/`maxp`、可选 `kern`（格式 0）、可选 `OS/2`；逐码点映射、同字体 `kern` 字距、`letterSpacing`、`lineHeight`；拉丁/CJK 贪心断行与简化禁则；字形覆盖率栅格化（非零环绕、1/4 像素尺寸量化）；`f_gfx` 文本行组装。
- **明确不做**：CFF/CFF2/OTF、`.ttc`、WOFF/WOFF2、变量字体、hinting、位图/彩色字形；完整复杂文字整形（阿拉伯/印度连写）、GPOS mark 定位、多行段落级 Bidi、组合字符归一化；对齐、省略号截断、行内富文本（属 `f_ui`）；`name` 表族名自动解析（由调用方登记元数据）；字体发现与系统字体扫描（属 `f_view` / 应用）。GSUB ScriptList/语言系统选择与 type1/type4、GPOS 成对调整（type 2/9）、`vert` 竖排替换、UAX#9（W1–W7/N0/N1–N2/I1–I2/L1/L2）与 `vhea/vmtx` 竖排已支持，边界见下方「复杂文字与排布边界扩展」。

## 依赖与安装

```toml
[dependencies]
  "fountain::f_font" = { path = "../fountain/f_font" }
```

模块版本 `1.3.2036`、`output-type = "dynamic"`、`cjc-version = "1.3.0"`、编译选项 `--dy-std -O2`；仓库根 `.modules` 已登记 `f_font`。

## 子包与 API

| 子包 | 职责 | 主要入口 |
| --- | --- | --- |
| `fountain::f_font.ttf` | 字节解析、字形轮廓、度量、字距、错误与上限 | `TrueTypeFont.parse(bytes, limits)`、`glyphIndex(cp)`、`glyphOutline(glyphId)`、`advanceWidth(glyphId)`、`kern(left, right)`、`metrics()`、`GlyphOutline` / `OutlinePoint` / `FontMetrics`、`FontException` / `FontErrorKind`、`FontLimits` / `FONT_DEFAULT_LIMITS` |
| `fountain::f_font.font` | 字体元数据、注册表、选择与回退链 | `FontFace`、`FontSlant`、`FontRegistry`（`register` / `registerBytes` / `resolve` / `resolveChain` / `setDefaultFallback` / `setFamilyFallback`） |
| `fountain::f_font.shape` | 文本样式、整形输出、可替换整形器 | `TextStyle`、`ShapedGlyph`、`ShapedText`、`TextShaper` 接口、`BasicShaper` |
| `fountain::f_font.layout` | 断行与段落布局 | `TextLayout.layout(text, style, registry, maxWidth!)`、`ParagraphLayout`、`TextLine` |
| `fountain::f_font.glyph` | 字形栅格化、缓存、文本行组装 | `GlyphRasterizer`、`GlyphCache`、`TextRunBuilder`、`quantizeSizePx` |
| `fountain::f_font.engine` | 统一门面与诊断 | `TextEngine`、`FontStats` |

根包 `fountain::f_font` 重新导出上述全部子包。

## 快速开始

### 解析字体、整形、布局并绘制到 `f_gfx`

```cangjie
import std.fs.{File, Path}
import fountain::f_gfx.*
import fountain::f_font.*

let engine = TextEngine()
let face = engine.register(File.readFrom(Path("MyFont.ttf")), "My Sans", weight: 400)
let style = TextStyle("My Sans", 16.0, lineHeight: 1.4)
let layout = engine.layout("Hello 世界", style, maxWidth: Some(320.0))
let runs = engine.buildRuns(layout, 16.0, 16.0, Color(0.1, 0.1, 0.1))

let canvas = Canvas()
canvas.drawText(runs[0])
let scene = canvas.build()
let target = Bitmap(360, 120)
let stats = CpuRasterizer().render(scene, target)
```

### 回退链与缺失字形

```cangjie
let engine = TextEngine()
engine.register(latinBytes, "Latin")
engine.register(cjkBytes, "CJK")
engine.setDefaultFallback(["CJK"])
let layout = engine.layout("A中文B", TextStyle("Latin", 16.0))
```

主字体缺少的码点按回退链顺序查找；全部缺失时使用主字体 `.notdef`（字形 0）并标记 `missing = true`，`TextRunBuilder` 对缺失字形输出 `bitmap = None` 但保留前进量，`f_gfx` 绘制时计入 `skippedGlyphs`。

### 直接使用低层子包

```cangjie
let font = TrueTypeFont.parse(bytes, limits: FONT_DEFAULT_LIMITS)
let outline = font.glyphOutline(1)          // Option<GlyphOutline>（字体单位，y 向上）
let bitmap = GlyphRasterizer().rasterize(font, 1, 16.0)  // Option<Bitmap>，alpha 为覆盖率
let registry = FontRegistry()
registry.register(font, "My Sans", weight: 400)
let shaped = BasicShaper().shape("Hi", TextStyle("My Sans", 16.0), registry)
```

## 字体解析（`ttf`）

- **从字节解析**：`TrueTypeFont.parse(bytes, limits)`，无文件系统访问；魔数必须为 TrueType（`0x00010000` / `true`）；`.ttc`、WOFF/WOFF2、CFF/OTF 抛 `FontException(Unsupported)`；缺必需表、截断、偏移越界抛 `FontException(InvalidFont)`。
- **必需表**：`head`、`hhea`、`maxp`、`hmtx`、`loca`、`glyf`、`cmap`；可选 `kern`、`OS/2`。`loca` 短/长格式均支持；`hmtx` 尾部字形复用最后一个前进宽度；`OS/2` 缺失时 `xHeight` / `capHeight` 为 `None`。
- **字符映射**：`cmap` 格式 4（段查找、`idRangeOffset` 与字形数组）与格式 12（二进制分组查找，含超 BMP 码点）；同时存在多子表时优先 Unicode 子表（平台 3 编码 10/1 或平台 0）；无可用子表抛 `Unsupported`。未映射码点 `glyphIndex` 返回 `None`。
- **字形轮廓**：`glyphOutline(glyphId) -> Option<GlyphOutline>`，返回按轮廓分组的点（`x` / `y` / `onCurve`，字体单位，y 向上）与像素无关边界框 `bounds`。简单字形支持直线点、二次贝塞尔离线点与隐式中点；复合字形支持 XY 偏移、统一缩放、X/Y 缩放与 2×2 变换，递归深度超过 `maxCompositeDepth` 或循环引用抛 `InvalidFont`。空字形返回空轮廓（`Some`，`bounds = None`）；单个字形数据损坏返回 `None`；越界 `glyphId` 抛 `InvalidFont`。
- **度量与字距**：`metrics()` 返回 `unitsPerEm`、`ascent`、`descent`（均正值）、`lineGap`、`xHeight` / `capHeight`；`advanceWidth` 返回字体单位前进宽度；`kern(left, right)` 返回 `kern` 格式 0 的带符号字距（无表/无字对为 0）。
- **安全上限（`FontLimits`）**：默认 `maxFontBytes = 32 MiB`、`maxGlyphs = 65536`、`maxPointsPerGlyph = 10000`、`maxCompositeDepth = 8`、`maxCmapSegments = 4096`、`maxKernPairs = 65536`、`maxGlyphCacheBytes = 8 MiB`；超限抛 `FontException(SizeLimit)`，所有读取先做边界检查。

## 字体注册与回退（`font`）

`FontRegistry.register(font, family, weight!, slant!)` 为每个字体分配递增且稳定的 `FontId`；族名不能为空、字重必须 ≥ 1（否则 `InvalidArgument`）。

- 选择：同族内按字重差值最小选（差值相同取更大字重）；斜体请求在无斜体时回退同族正体；族不存在返回 `None`。
- 回退链：`resolveChain(family, weight!, slant!)` 返回主字体 + 族级回退（`setFamilyFallback`）+ 全局回退（`setDefaultFallback`），按 `FontId` 去重、保持顺序。

## 基础整形（`shape`）

`TextStyle(family, fontSizePx, weight!, slant!, letterSpacing!, lineHeight!)`：字号非正、`letterSpacing` 为负、`lineHeight` 非正、字重 < 1 抛 `FontException(InvalidArgument)`。

`TextShaper` 接口：`shape(text, style, registry) -> ShapedText`。默认 `BasicShaper`：

- 按 Unicode 标量逐码点映射（`cluster` 为码点序号），不做连字、组合与 Bidi；每个码点恰好一个 `ShapedGlyph`。
- 逐码点经回退链得到字形；前进宽度 = `hmtx.advance * fontSizePx / unitsPerEm + letterSpacing`；相邻同字体字形应用 `kern`（加到前一字形前进量）；`xOffset` / `yOffset` 为 0。
- 输出 `ShapedGlyph{fontId, glyphId, codePoint, cluster, xAdvance, xOffset, yOffset, missing}` 与 `ShapedText{glyphs, width, ascent, descent, missingCount}`；`ascent` / `descent` 为正值像素度量（取自首字体）。
- 未登记族（解析链为空）抛 `FontException(InvalidArgument)`。
- 复杂整形（阶段 5.4）实现同一 `TextShaper` 接口注入 `TextLayout` / `TextEngine`，不改布局与 `f_ui`。

## 断行与段落布局（`layout`）

`TextLayout(shaper!).layout(text, style, registry, maxWidth!) -> ParagraphLayout`：

- 断行机会：空格后、连字符 `-` 后、相邻 CJK 表意字符之间；字母/数字连续序列内不断行；`maxWidth` 缺失时不自动换行；非正 `maxWidth` 抛 `InvalidArgument`。
- 简化 CJK 禁则：闭标点（`，。、；：？！）］｝」』】〕》〉”’…—～` 等）不得居行首，开标点（`（［｛「『【〔《〈“'` 等）不得居行尾；与断行机会冲突时禁则优先，将前一个字符带到下一行（或把后一个字符并入当前行），保证终止。
- 贪心换行：下一断点导致宽度超过 `maxWidth` 时在最近合法断点换行；单个不可断片段超过行宽时字符级硬断并置 `overflow = true`；行宽不计行首/行尾空白。
- 显式换行：`\n`、`\r\n`、`\r` 强制换行，空行保留行高；`\t` 视为单个空格；空字符串返回 0 行、宽高 0。
- 输出：`ParagraphLayout{lines, width, height, overflow, missingGlyphs, fontSizePx, lineHeightPx, ascent, descent}`；`TextLine{glyphs, startCluster, endCluster, width, baselineY, hardBreak, missingCount}`；`baselineY = lineIndex * lineHeightPx + ascent`；`height = lineCount * lineHeightPx`。

## 字形栅格化、缓存与文本行（`glyph`）

- **栅格化**：`GlyphRasterizer.rasterize(font, glyphId, sizePx) -> Option<Bitmap>`。字号量化到 1/4 像素步长（`quantizeSizePx`）；轮廓缩放到像素空间并翻转 y 轴；二次贝塞尔按平坦度约 0.2px 自适应扁平化；每像素行取 8 条纵向子采样线求平均（避免 <1px 的细横画恰好落在两行采样线之间而整段丢失，如 14px 下的「框」）、非零环绕（保留孔洞）；位图宽高为轮廓包围盒向上取整，alpha 为覆盖率、RGB 置 255。空字形/无轮廓返回 `None`；非正字号抛 `InvalidArgument`；单字形位图超过 4M 像素抛 `SizeLimit`。
- **缓存**：`GlyphCache(maxBytes)` 复用 `f_gfx.raster.ContentCache`，键为 `"fontId:glyphId:sizeQ"`；超出字节上限淘汰旧条目，单条超限时不缓存但仍返回位图；暴露 `hits()` / `misses()` / `usedBytes()` / `rasterizedCount` / `clear()`。默认上限取 `FontLimits.maxGlyphCacheBytes`（8 MiB）。
- **文本行组装**：`TextRunBuilder(registry, cache!, rasterizer!).build(layout, originX, originY, color) -> Array<TextRun>`（每行一个 `TextRun`，空行为空字形 run）：
  - 位图左上角 `x = round(originX + 行内累计前进量) + floor(bounds.x * scale)`，`y = round(originY + line.baselineY) + floor(-(bounds.y + bounds.height) * scale)`；`scale` 使用量化后的字号；`TextGlyph.advance` 为该字形前进量。
  - 缺失字形输出 `bitmap = None` 并保留前进量；颜色原样传给 `TextRun`。
  - `TextGlyph.x/y` 为位图左上角在目标位图坐标系的像素坐标，与 `f_gfx` `drawText` 的坐标约定一致。
- **确定性**：相同输入（字体、文本、样式、原点）两次栅格化/组装得到逐字节一致的位图与逐项一致的坐标。

## 引擎门面与诊断（`engine`）

`TextEngine(limits!, shaper!)` 统一持有 `FontRegistry`、`GlyphCache`、`GlyphRasterizer`、`TextRunBuilder`、`TextLayout`：

- `register(bytes, family, weight!, slant!)`、`registerFont`、`setDefaultFallback`、`setFamilyFallback`
- `shape(text, style)`、`layout(text, style, maxWidth!)`、`buildRuns(layout, originX, originY, color)`、`rasterize(fontId, glyphId, sizePx)`、`clearCache()`
- `FontStats`：`parseNs`、`shapeNs`、`layoutNs`、`rasterNs`、`rasterizedGlyphs`、`cacheHits`、`cacheMisses`、`missingGlyphs`、`cacheBytes`；`engine.diagnosticsEnabled = false` 时不更新统计（热路径不测量），输出结果不变。

## 性能预算与实测

环境：WSL Ubuntu-24.04，`cjc 1.3.0-alpha`，`-O2` 单线程 headless，固定合成字体；`cjpm.toml` 已固定 `-O2`。

| 基准 | 场景 | 预算 | 实测中位数 | 实测 P95 |
| --- | --- | --- | --- | --- |
| `glyph-raster-32` | 32px 复杂轮廓（40 点含离线点）字形栅格化 | ≤ 0.5 ms | 0.025 ms | 0.035 ms |
| `shape-layout-1000cjk` | 1000 个 CJK 字符整形 + 800px 贪心断行（不栅格化） | ≤ 8 ms | 0.223 ms | 0.288 ms |
| `shape-layout-1000cjk-repeat` | 同上重复调用 | ≤ 8 ms | 0.199 ms | 0.262 ms |
| `glyph-cache-lookup-1000` | 已缓存字形 1000 次查找（命中不栅格化） | ≤ 1 ms | 0.012 ms | 0.012 ms |

运行方式：

```bash
source /path/to/cangjie.sh
cd f_font
cjpm test --filter "FontBenchTest" --show-all-output
```

## 测试

```bash
source /path/to/cangjie.sh
cd f_font
cjpm test
```

共 36 个用例（`fountain::f_font`）：解析与错误映射、`cmap` 4/12 与双子表优先级、度量/`hmtx` 尾部复用/`kern`/`OS/2`、简单/复合（偏移/缩放/2×2）轮廓、安全上限、注册与字重/斜体选择、回退链与缺失字形、整形与字距、样式校验、断行机会、CJK 禁则、贪心与硬断、显式换行与空白、几何与确定性、可替换整形器、覆盖率与孔洞、缓存上限与淘汰、文本行组装、`f_gfx` 集成渲染、引擎统计与诊断开关、基准、GSUB 特性过滤与 type1 单替换、UAX#9 显式嵌入/覆盖 Bidi、`vhea/vmtx` 纵向度量与竖排字形旋转、GSUB ScriptList 语言系统选择、竖排 `vert` 替换、GPOS format 1/2 与扩展 lookup、UAX#9 弱类型/NSM/括号配对/隔离。

测试使用内置合成 TrueType 构造器（`src/FontBuilder_test.cj`），不提交外部字体二进制、不依赖网络。

## 后续接入

- `f_ui`：用 `TextEngine` 度量/布局文本，布局结果直接驱动控件尺寸；字形位图复用缓存；需要 GPU 图集时按同一缓存键扩展。
- `f_view` / `f_view_wasm`：负责读取字体字节并注入 `TextEngine.register`；wasm 下字体随包/按需加载。
- 阶段 5.4：复杂文字整形与 Bidi 实现同一 `TextShaper` 接口；阶段 5.2：GPU 字形图集基于 `GlyphCache` 键扩展。


## 复杂文本扩展（add-gui-completeness）

- `TrueTypeFont` 解析可选 `GSUB` ScriptList/FeatureList/LookupList：只启用 `liga/rlig/calt/dlig/ccmp/clig` 等特性引用的 lookup，支持 lookupType 1（format 1 单替换）与 type 4（format 1 连字，coverage 1/2）；提供 `singleSubstitution(glyphId)`、`ligatureGlyph(first, components)` 与 `ligatureMaxComponents()`；`BasicShaper` 先做单替换再做最长匹配连字（cluster 取首 rune、advance 取连字 glyph）。
- `TextLayout` 按 UAX#9 核心规则处理显式嵌入/覆盖（LRE/RLE/LRO/RLO 与 PDF/LRI/RLI/FSI/PDI 栈）、L/R/EN/中性方向、隐式级别 I1/I2 与 L2 按级别反转；`ParagraphLayout.baseRtl` 记录基础方向；不含完整括号配对与全部弱类型规则。
- `WritingMode.Vertical`：`TextStyle.writingMode`、`ParagraphLayout.writingMode`；每段为一列、按 `vhea/vmtx` 纵向 advance 沿 y 堆叠（无表回退字号）、列从右向左；`TextRunBuilder.build` 对非 CJK 字形旋转 90° 后输出纵向 glyph 坐标；`f_ui` 通过 `Modifier.verticalText()` 接入。
### 复杂文字与排版边界扩展（add-gui-final-boundaries）

- GSUB：解析 ScriptList（DefaultLangSys 与 LangSysRecord）与 FeatureList；`TextStyle.scriptTag`/`languageTag` 选择脚本与语言系统（空脚本按 `DFLT`→`latn`→首个脚本回退，空语言取默认语言系统，缺失时回退全特性）；`TrueTypeFont.resolvedGsub(script, language, vertical)` 与 `gsubFeatureTags(script, language)` 公开；水平启用 `liga/rlig/calt/dlig/ccmp/clig`，竖排（`WritingMode.Vertical`）另启用 `vert/vrt2`；支持 lookupType 1（format 1 偏置与 format 2 映射）与 type 4 连字；`BasicShaper` 按选定替换表做单替换与最长匹配连字。
- GPOS：解析 ScriptList/FeatureList/LookupList，启用 `kern`/`vkrn`；支持 lookupType 2（PairAdjustment format 1 精确对与 format 2 类矩阵）与 type 9 扩展解包；`TrueTypeFont.gposAdjust(left, right, script, langSys)` 返回 `GposAdjustment`（两字形的 x/y placement 与 advance）；整形器优先 GPOS 并把 xOffset/yOffset 与 advance 变化写入 `ShapedGlyph`，无匹配时回退 `kern` 表。
- UAX#9 重写：完整字符类型分类（L/R/AL/EN/ES/ET/AN/CS/NSM/BN/B/S/WS/ON 与显式格式符）与标准括号对表；X1–X8 显式嵌入/覆盖/隔离（含 FSI 方向探测、溢出计数与 PDI/PDF 栈处理）；W1–W7 弱类型；N0 括号配对（栈匹配、按开启位置排序、N0b/N0c 上下文判定）；N1–N2；I1–I2；L1 行尾/分隔符重置；L2 反转。
- 竖排：`vert` 替换只在竖排样式生效；垂直度量仍由 `vhea/vmtx` 提供。
- 限制：不支持阿拉伯/印度连写与组合簇、GPOS mark/akrn 定位、`GPOS` lookupType 3/4/5/6、GSUB 上下文替换/阿拉伯形式、多行段落级 Bidi 与组合字符归一化。
