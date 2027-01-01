# Tasks

> 严格 TDD：每个行为任务先写失败测试并确认 Red（功能缺失/断言不满足，不是编译错误或拼写错误），再最小实现转 Green，必要时重构保持绿；测试绿后才勾选。测试/构建在 WSL Ubuntu-24.04 下 `source cangjie.sh` 后执行；新增 `.cj` 文件均带 Apache-2.0 版权头（年份取新建年，放 `package` 之前）；性能基准用 `-O2`、单线程、headless；测试内用合成 TrueType 构造器，不提交外部字体二进制。

## 1. 模块骨架与依赖

- [x] 1.1 新建 `f_font/` 模块目录与 `cjpm.toml`（参照 `f_gfx/cjpm.toml`：`cjc-version = "1.3.0"`、`version = "1.3.2036"`、`name = "f_font"`、`organization = "fountain"`、`output-type = "dynamic"`、`compile-option = "--dy-std -O2"`、目标段与 `f_gfx` 对齐；`[dependencies]` 仅 `"fountain::f_gfx" = { path = "../f_gfx" }`），并建子包空骨架（`ttf` / `font` / `shape` / `layout` / `glyph` / `engine` / 门面）。验证：WSL 下 `cjpm build` 成功、无循环依赖、不依赖 `f_base`/`f_svg`/`f_cache`/`std.fs`。
- [x] 1.2 `.modules` 的 `[include]` 在 `f_gfx` 后新增 `f_font`；确认根 `cjpm.toml` 聚合依赖保持不动。验证：`git diff .modules` 仅新增一行、根 `cjpm.toml` 无改动。
- [x] 1.3 创建 `f_font/README.md` 与 `README_en.md` 初版骨架（职责、子包、依赖、性能预算、非目标与边界、与 `f_gfx` 文本行对接）。验证：中英文结构一致、覆盖性能第一/仓颉原生/不用 C++/不依赖 `f_svg`/不读文件系统约束。
- [x] 1.4 在 WSL 记录 `f_font` 骨架的 `cjpm build` 与 `cjpm test` 基线（空测试通过）。验证：命令输出存档到交付说明。

## 2. TrueType 解析基础（`ttf`）

- [x] 2.1 先写测试用合成 TrueType 构造器（拼装 `head`/`hhea`/`maxp`/`hmtx`/`loca`/`glyf`/`cmap`/`kern`/`OS/2`，可配置字形、轮廓、变换与损坏变体），再实现 `FontException`/`FontErrorKind` 与 `FontLimits` 边界测试。验证：构造器产物可被后续解析测试复用、错误类型/消息测试通过。
- [x] 2.2 写 `FontReader` 与表目录解析测试（magic、必需表缺失、截断、偏移越界、CFF/OTF、`.ttc`、WOFF 拒绝），再实现边界检查读取器与字体头校验。验证：合法字体解析成功，非法输入映射为 `InvalidFont`/`Unsupported`/`SizeLimit`。
- [x] 2.3 写 `head` / `maxp` / `loca` 读取测试（`unitsPerEm`、`indexToLocFormat`、字形数、短/长 `loca`、`unitsPerEm` 越界拒绝），再实现。验证：表字段与构造器值一致，越界抛 `InvalidFont`。
- [x] 2.4 写 `hhea` / `hmtx` / 可选 `OS/2` 测试（上升/下降/行间距、`numberOfHMetrics`、尾部前进宽度复用、缺 `OS/2` 返回 `None`、越界 `glyphId` 拒绝），再实现度量查询。验证：度量测试全部通过。
- [x] 2.5 写 `cmap` 格式 4 与 12 测试（连续/跳跃段、`idRangeOffset`、超 BMP 码点、子表优先级、无可用子表 `Unsupported`、未映射码点缺失），再实现字符到字形映射。验证：映射测试通过，缺失不返回任意有效字形。
- [x] 2.6 写 `kern` 格式 0 测试（正负字距、未登记字对为 0、缺表恒为 0、格式不支持不报错），再实现字距查询。验证：字距测试通过。

## 3. 字形轮廓（`ttf`）

- [x] 3.1 写简单字形轮廓测试（直线点、离线点、隐式中点、多轮廓、边界框、空字形返回空轮廓），再实现 `glyf` 简单字形解析与轮廓缓存。验证：点列/坐标/边界断言通过。
- [x] 3.2 写复合字形测试（XY 偏移、`ARG_1_AND_2_ARE_WORDS`、缩放/2×2 变换、`MORE_COMPONENTS`、递归深度超限与循环引用 `InvalidFont`），再实现组件变换与合并。验证：复合轮廓与手工展开一致、超限拒绝。
- [x] 3.3 写损坏字形与越界测试（轮廓端点越界、点数超限 `SizeLimit`、截断数据 `InvalidFont`/返回 `None` 约定），再实现结构/单字形损坏处理。验证：不崩溃、错误类型正确。
- [x] 3.4 写解析安全上限测试（`FontLimits` 各上限：字体字节、字形数、单字形点数、复合深度、`cmap` 段数、`kern` 字对数），再实现全部上限检查。验证：超限抛 `SizeLimit`、不分配大块内存。

## 4. 字体注册与基础整形（`font` / `shape`）

- [x] 4.1 写 `FontFace`/`FontId`/`FontWeight`/`FontSlant` 测试（登记元数据、稳定标识、非法字重拒绝），再实现类型与注册基础。验证：标识稳定且字段可读。
- [x] 4.2 写 `FontRegistry` 选择测试（族匹配、字重最近且差值相同取更重、斜体缺失回退正体、族不存在返回 `None`），再实现选择算法。验证：选择测试通过。
- [x] 4.3 写回退链测试（主字体缺失走回退链首个有字形者、全部缺失用 `.notdef` 并标记、按族覆盖优先于全局回退、回退字体前进宽度独立），再实现回退解析与缺失标记。验证：混合文本与缺失场景断言通过。
- [x] 4.4 写 `TextStyle` 校验测试（非正字号、负 `letterSpacing`、非正 `lineHeight` 抛 `InvalidArgument`）与度量缩放测试（`fontSizePx / unitsPerEm`、行高 `fontSizePx * lineHeight`），再实现样式与缩放。验证：断言通过。
- [x] 4.5 写 `TextShaper` 接口与 `BasicShaper` 测试（逐码点一形、簇索引、`fontSizePx` 缩放、`letterSpacing`、同字体相邻 `kern`、`xOffset`/`yOffset` 为 0、缺失字形占位），再实现默认整形器。验证：整形输出与前进宽度断言通过。
- [x] 4.6 写可替换整形器测试（自定义 `TextShaper` 子类驱动布局），再确认接口契约。验证：布局使用自定义实现且不依赖 `BasicShaper` 细节。

## 5. 断行与段落布局（`layout`）

- [x] 5.1 写断行机会测试（空格后、连字符后、拉丁单词不拆、字母/数字连续序列不拆、CJK 字符间可断），再实现机会扫描。验证：断点位置断言通过。
- [x] 5.2 写简化 CJK 禁则测试（行首闭标点禁止、行尾开标点禁止、禁则优先于断行机会、连续禁则退化硬断），再实现禁则字符集与回退断点逻辑。验证：行首/行尾字符断言通过且终止。
- [x] 5.3 写贪心换行测试（宽度恰好/略超、单个超长单词字符级硬断与 `overflow` 标记、不设 `maxWidth` 不自动换行），再实现贪心与硬断。验证：行数与每行文本断言通过，无字符丢失。
- [x] 5.4 写显式换行与空白测试（`\n`/`\r\n`/`\r`、空行保留行高、`\t` 按单空格、空字符串 0 行 0×0、行首行尾空白不计行宽），再实现。验证：断行与尺寸断言通过。
- [x] 5.5 写段落布局几何测试（行数、`lineHeightPx`、总高度、每行相对横坐标与基线、`width` 为最宽行、`missingGlyphs`），再实现 `ParagraphLayout`/`TextLine` 输出。验证：几何断言与两次确定性一致。
- [x] 5.6 写段落整合测试（混合拉丁+CJK+回退字体+禁则+显式换行，固定合成字体），再实现并断言完整行切分。验证：端到端断行快照断言通过。

## 6. 字形栅格化与文本行（`glyph`）

- [x] 6.1 写轮廓扁平化测试（直线边、二次曲线自适应细分、平坦度单调性、退化/空轮廓），再实现像素空间变换与二次贝塞尔扁平化。验证：边端点与线段数量断言通过。
- [x] 6.2 写覆盖率栅格化测试（实心方块中心 255 与边界抗锯齿、三角/曲线覆盖率、孔洞非零环绕、y 翻转、包围盒尺寸、空字形 `None`），再实现扫描线解析覆盖率填充。验证：像素断言通过。
- [x] 6.3 写尺寸量化与缓存键测试（1/4 像素步长、16.0 与 16.1 命中同键、不同字体/字形隔离、非法字号拒绝），再实现量化与键生成。验证：断言通过。
- [x] 6.4 写字形缓存测试（命中不再栅格化、字节上限淘汰、单条超限绕过缓存、占用不超上限、清空后正确、命中/未命中统计），再实现 `GlyphCache`（复用 `f_gfx.raster.ContentCache` 或内部等价 LRU）。验证：缓存与字节断言通过。
- [x] 6.5 写 `TextRunBuilder` 测试（单行字形位图非空与位置、原点/基线/行高偏移、`advance` 等于整形前进量、缺失/无位图 `bitmap = None`、多行多 `TextRun`、空行为空字形 run、颜色透传），再实现组装。验证：`TextGlyph` 位置与 run 数量断言通过。
- [x] 6.6 写确定性与资源测试（同输入两次位图逐字节一致、两次组装位置一致、位图字节计入缓存上限、缓存清空释放占用），再实现并补齐资源计数。验证：确定性/字节断言通过。
- [x] 6.7 写 `f_gfx` 集成测试（用 `Canvas` + `drawText` + `CpuRasterizer` 渲染由 `f_font` 组装的 `TextRun`，断言绘制像素与缺失字形计数 `skippedGlyphs`），再确认接线。验证：跨模块集成测试通过且不改 `f_gfx` 公开 API。

## 7. 引擎门面与诊断（`engine`）

- [x] 7.1 写 `TextEngine` 测试（登记字体、设置回退、整形、布局、组装、栅格化、清缓存），再实现统一门面。验证：门面测试通过。
- [x] 7.2 写 `FontStats`/`diagnosticsEnabled` 测试（各耗时非负、解析/整形/布局/栅格计数正确、缓存命中/未命中/占用、缺失字形数、关闭诊断不更新且输出一致），再实现统计。验证：统计测试通过。
- [x] 7.3 写 `TextEngine` 多字体回退 + 多行文本端到端测试（布局→栅格→`TextRun`→`f_gfx` 渲染），再确认集成。验证：端到端像素与统计断言通过。

## 8. 性能基准与门禁（`bench`）

- [x] 8.1 建立基准夹具（固定合成字体、预热、≥5 次采样、中位数/P95、可读报告、`-O2` 单线程 headless），先写报告字段/判定测试再实现。验证：基准可运行并输出报告字段。
- [x] 8.2 实现 32px 复杂 CJK 字形栅格化基准并断言中位数 ≤ 0.5 ms；超预算先优化并记录。验证：`-O2` 下通过并记录数据。
- [x] 8.3 实现 1000 字 CJK 整形 + 800px 换行布局基准并断言中位数 ≤ 8 ms；重复调用稳定性测试。验证：`-O2` 下通过并记录数据。
- [x] 8.4 实现 1000 次字形缓存查找基准并断言中位数 ≤ 1 ms（命中不触发栅格化）；非 `-O2` 标记非门禁。验证：`-O2` 下通过并记录数据。
- [x] 8.5 运行 `f_font` 全量基准并归档中位数/P95 到 README 与交付说明；同时跑 `f_gfx` 既有测试确认无回归。验证：全部达标、`f_gfx` 不受影响。

## 9. 文档与配套技能

- [x] 9.1 完成 `f_font/README.md` 与 `README_en.md`（API 摘要、字体解析/整形/断行/栅格/缓存/引擎、边界与非目标、示例、性能预算与实测）；中英同步。验证：两份 README 章节与要点一致。
- [x] 9.2 同步根 `README.md` / `README_en.md`（场景表与模块小节登记 `f_font`）及 `.modules`；不改根 `cjpm.toml`。验证：中英同步、diff 清晰。
- [x] 9.3 更新 `skills/designing-and-building-gui`（升至 1.2.0）：`references/fountain-gui.md` 补充 `f_font` 能力、文本度量/断行/CJK 禁则/缺失字形/性能验收与 `TextRun` 组装；`SKILL.md` 相关条目同步；记录 RED 基线（改造前无 `f_font` 信息）与 GREEN 结果；更新 `references/VERSION.txt` 与 `CHANGELOG.md`。验证：`quick_validate.py` 与 `release_engine.py` 通过。
- [x] 9.4 确认 `f_font/doc/spec/add-f-font/` 副本与 `openspec/changes/add-f-font/` 一致（proposal / specs / design / tasks 四件套，含 `f-font/*` 五份 spec）。验证：目录结构与文件齐全、内容一致。

## 10. 集成验证与 OpenSpec 收尾

- [x] 10.1 运行 `f_font` 全量单测与基准，确认全绿并记录命令/输出摘要；运行 `f_gfx` 全量测试确认未受影响。验证：测试与基准输出存档。
- [x] 10.2 运行 `openspec validate add-f-font --strict` 与 `opsx:verify`；CRITICAL 清零，WARNING/SUGGESTION 记录并交用户决定。验证：校验/验证报告无 CRITICAL。
- [x] 10.3 按仓库交付流程提交、推送；执行 `opsx:archive` 归档并用最终版覆盖更新 `f_font/doc/spec/add-f-font/`。验证：提交推送成功、归档完成、副本与最终版一致。

## Workflow follow-up

- 用户评审 `design.md` / `tasks.md` 并确认后才进入 `opsx:apply` 逐任务 TDD。
- 完成后按仓库交付流程提交、推送（需要时建 tag）；执行 `opsx:archive` 归档，并用最终版覆盖更新 `f_font/doc/spec/add-f-font/`。
- 后续里程碑：`f_ui`（依赖 `f_gfx` + `f_font`，主题/控件/布局/焦点/无障碍）→ `f_view_core` / `f_view` / `f_view_wasm`；阶段 5.4 复杂整形与 bidi 经 `TextShaper` 接口扩展；阶段 5.2 GPU 字形图集基于字形缓存键扩展。
