# f_qrcode 模块审查报告

- **审查日期**：2026-12-19
- **模块路径**：`f_qrcode`（22 个 `.cj` + 10 个 `.md`，共 32 个文件）
- **基线**：分支 `feature/f_qrcode-dev` → `sts/1.3.x`；`f_qrcode/` 相对 `sts/1.3.x` 为整模块新增（61 files / +9131 lines），全部发现均落在本次新增改动内（`git blame` 指向 `35a494aa4` / `ba6a376f5` / `59e86ff22`）
- **审查重点**：正确性、死代码、重复逻辑、空实现、栈溢出、OOM、并发安全与锁粒度、热点瓶颈、低性能、存量 BUG、内存/CPU 优化空间、local mode 可行性、冗余 String 重建/拷贝、测试真实性、文档/README 一致性与覆盖、功能完备性；未提供性能数据
- **报告版本**：v1（由第 1 部分实现源码 16 文件 + 第 2 部分测试/入口/文档 16 文件两轮串行子 agent 合并）
- **约束执行**：只读审查，未改源码、未跑构建、未提交；合并时已对两处黄金向量推断做校准

## 发现

### [严重] 数据位已按字节对齐时仍多补 8 个 0 位，产生非标准 `0x00` 填充码字并错位 `0xEC/0x11` 填充

- **位置**：`f_qrcode/src/QrModel2Encoder.cj:427-429`（`qrEncodeModel2`）；`f_qrcode/src/QrMicroEncoder.cj:146-149`（`qrEncodeMicro`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §11（边界/契约不符）+ §10 正确性；ISO/IEC 18004 数据填充规则与 `docs/技术文档.md:380`（“`0xEC`/`0x11` 交替填充”）；行内注释称“与参考实现一致的 `8 - len%8`”
- **证据**：静态确定 —— `padBits = 8 - (buffer.size() % 8)` 在 `buffer.size() % 8 == 0` 时得到 `8` 而不是 `0`，无条件 `appendZeros(8)`。反例：Model 2 指定版本 10、内容 `"100010"`（Numeric 6 位）：模式 4 bit + 计数 12 bit + 数据 20 bit = 36 bit，终止符 4 bit 后恰为 40 bit（已对齐）；此处再补 8 个 0 位，产生一个非法 pad 码字 `0x00`，其后 `0xEC/0x11` 整体错一位，RS 纠错码字、掩模评分与最终矩阵均偏离标准/参考实现。Micro QR M2/M4 在 `buffer.size() % 8 == 0` 时同样触发。若恰好已写满容量，还会生成 `capacity/8 + 1` 字节的 `toInts()` 结果（尾部多余字节后被块拷贝忽略，只是未校验）。
- **描述**：常见对齐长度（如 40 bit、80 bit 等）都会触发；产出的符号通常仍能被“读终止符即停”的扫码器解码，但不符合 ISO 填充规则，且与 `QrGoldenVectors_test.cj` 宣称由 segno 生成的 v10+ 黄金向量不能一致（需核对 golden 实际来源）。严格校验 pad 字节的解码/一致性测试会判失败。
- **建议**：两处统一改为 `let padBits = (8 - (buffer.size() % 8)) % 8`；并在补终止符后检查 `buffer.size() <= capacity`，以及 `padCount < 0` 时不要静默产出额外字节（终止符按剩余容量截断即可）。

> **主 Agent 合并校准**：已核对 `.autocode/tmp/gen.py` 与 `.autocode/tmp/ref/segno/encoder.py`，黄金向量确由 `segno` 生成；`segno` 的 `write_padding_bits` 同样写为 `8 - (length % 8)`，因此 319 条向量全部通过与“由 segno 生成”并不矛盾——二者共享同一边界补位行为。该问题仍按 ISO/IEC 18004 §7.4.10（已对齐时不追加 padding bits）保留为**严重**（非标准 `0x00` 填充码字），修复时应同步补充白盒位流断言并用修正口径重建黄金向量；下文重复的“自证/互斥”推断不成立，见校准后的黄金向量条目。

### [一般] 结构化追加符号数估算漏算每片重复段头，合法输入被误报 `DataTooLong`

- **位置**：`f_qrcode/src/QrEncoder.cj:390-421`（`qrSaSymbolCount`）、`f_qrcode/src/QrEncoder.cj:585-605`、`f_qrcode/src/QrEncoder.cj:631-633`（`encodeStructured`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §11（边界/错误处理）+ `docs/技术文档.md:405`（“保证每片在目标纠错等级下可容纳……片数 2–16”）
- **证据**：静态确定 —— `overhead = 4 + cc + 20` 只算了一片段头 + 一片 SA 头，随后 `total += 20 * (cnt - 1)` 只补了额外 SA 头，漏掉每片重复的 4 bit 模式指示符 + `cc` bit 字符计数（Hanzi 每片还另有 4 bit 子集指示符）。反例：Model 2 指定 `version = Model2(1)`、`ecc = L`、`mode = Byte`、31 个 ASCII 字节：`overhead(32) + 248 = 280` → `cnt = 2`；实际每片 32 bit 头（SA 20 + mode 4 + cc 8），两片最多承载 2×(152-32)=240 bit=30 字节；拆成 16+15 字节后首片 32+128=160 bit > 152 bit，第 631 行直接抛 `DataTooLong`，而分成 3 片（每片 32+88=120 ≤ 152 bit）是合法的。
- **描述**：估算值系统性偏小（漏 `(cnt-1)*(4+cc)`，Hanzi 为 `(cnt-1)*(8+cc)`），接近容量边界时会选错片数并在分片校验处抛错；而正确做法是发现放不下时增加片数/换版本，而不是直接失败。另有 `qrSaSymbolCount` 用整段总位数近似各片分配，分片后数字边界余数也可能产生偏差。
- **建议**：按候选片数 `2..16` 迭代：每个候选按实际切分（或按每片最坏长度）计算 `cnt * (20 + 4 + cc [+4 Hanzi]) + sum(chunkBits)`，逐片校验容量，满足才选中；若当前版本无解继续尝试版本或更大片数。

### [一般] `encodeStructured` 的 parity 在 Kanji/Hanzi 模式下按 `options.encoding` 而非实际段编码计算

- **位置**：`f_qrcode/src/QrEncoder.cj:571-576`（`contentBytes` 与 parity）、`f_qrcode/src/QrEncoder.cj:619-628`（分片构造 Kanji/Hanzi 段）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §11（契约不符）；`docs/技术文档.md:404`“`parity` 为全部待编码数据字节（按选定编码/原始字节）的按位异或”；ISO/IEC 18004 结构化追加 parity 语义
- **证据**：静态确定 —— `splitMode` 为 `QrMode.Kanji`/`QrMode.Hanzi` 时，第 624-627 行用 `QrSegment.kanji(chunk)`（Shift_JIS）或 `QrSegment.hanzi(chunk)`（GB2312）生成实际数据字节；但第 572 行 `qrEncodeCharset(content, options.encoding)` 使用 `options.encoding`（默认 `Utf8`）计算 parity。中文/日文内容在默认参数下 parity 与实际写入各片的数据字节不一致。
- **描述**：收到的每个 QrCode 的 `structuredAppend().parity` 都是错的（与分片数据字节不匹配），组码校验失败。
- **建议**：按 `splitMode` 选择 parity 编码：`Kanji => ShiftJis`、`Hanzi => Gb2312`、其余 `options.encoding`；或直接用最终各 chunk 的编码字节求 XOR。

### [一般] Micro QR 自动选版本从 M2 起算，永不选 M1；无可用纠错等级时错误类型为 `DataTooLong`

- **位置**：`f_qrcode/src/QrEncoder.cj:232-245`（`qrSelectMicroVersion` 的 `case None => var v = 2`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §11（逻辑/文档契约）；`docs/技术文档.md:144`（`version = None` 为“自动选最小版本”）；`f_qrcode/README.md:8,41`（M1–M4 全部支持，M1 无 ECC、Numeric）
- **证据**：静态确定 —— MicroQr + `version = None`、内容 `"12345"`（Numeric 5 位）：M1 位数 = 0（无模式位）+ 3（cc）+ 17 = 20 ≤ M1 容量 20，最小合法版本是 M1；代码从 `v = 2` 开始，返回 M2（或更高），永远不会自动选 M1。另：`ecc = H` 时 `qrMicroLevel(v, Some(H))` 对 v=2..4 全为 `None`，循环落空后抛 `DataTooLong("数据超出 Micro QR 容量")`，但 H 是 Micro 不支持的纠错等级，应按文档抛 `Unsupported`（`docs/技术文档.md:390`、错误表 `:497`）。
- **描述**：自动版本非最小（11×11 可容纳却生成 13×13）；错误场景的 `QrErrorKind` 与承诺不符。
- **建议**：`v` 从 1 开始；`v == 1` 用 `qrMicroLevel(1, None)` 且忽略 `ecc`；先校验 `ecc` 是否属于该家族合法等级（L/M/Q），无该等级时抛 `Unsupported`，容量不足才抛 `DataTooLong`。

### [一般] `QrCode.warnings()` 永远返回空数组，样式告警从未回填（`withWarnings` 未接线）

- **位置**：`f_qrcode/src/QrCode.cj:29,42,112-114,140-146`；`f_qrcode/src/QrRenderer.cj:855-859`；`f_qrcode/src/QrMicroEncoder.cj:256-260`；`f_qrcode/src/QrModel2Encoder.cj:524-529`；`f_qrcode/src/QrRmqrEncoder.cj:328-337`
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §3（空实现/契约承诺）+ §11；`f_qrcode/README.md:328`、`f_qrcode/docs/技术文档.md:486`、`f_qrcode/docs/需求文档.md` FR-10.3、`f_qrcode/doc/spec/add-f-qrcode/specs/qr-svg-rendering/spec.md:121,131`
- **证据**：静态确定 —— `QrCode` 仅在 3 个 encoder 构造函数与 `withWarnings` 中创建；3 个 encoder 都未传 `warnings`，取默认空数组；`withWarnings` 全仓零引用；`qrBuildSvgDocument` 计算 `QrStyleValidator.validate(code, options)` 后只在 `strict` 时取 `warnings[0]` 抛错，其余场合直接丢弃，没有任何回写路径。
- **描述**：用户按文档调用 `code.warnings()` 恒得空数组，得不到 `LowContrast`/`LargeLogo` 等样式告警；渲染阶段告警与 `QrCode` 脱节，`withWarnings` 成死代码。属于承诺能力未落地。
- **建议**：明确契约归属：若 `warnings()` 只返回编码期告警，应在文档写清并删除/收敛 `withWarnings`；若要求返回样式告警，需提供可携带渲染选项的入口（例如 `QrStyleValidator.validate` 返回结果或 `RenderResult`），在当前不可变 `QrCode` + 单独 `QrRenderOptions` 结构下不能靠 `withWarnings` 隐式回写；至少让 `strict` 路径之外也能从同一入口取得告警。

### [一般] 样式校验漏检 `QrFrame` / `QrLogo` 的颜色字段，非法颜色被静默忽略或回落黑色

- **位置**：`f_qrcode/src/QrStyle.cj:485-634`（`QrStyleValidator.validate`）；渲染消费点 `f_qrcode/src/QrRenderer.cj:437,910-918,1050-1058,1101`
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §11（缺少边界校验）/ §14；`f_qrcode/README.md:89` 与 `docs/技术文档.md:482`（`InvalidColor`：颜色字符串不能被 `f_svg::SvgColor` 解析）；`docs/需求文档.md` FR-10.2（非法颜色应抛对应异常）
- **证据**：静态确定 —— `validate` 只检查 `style.foreground/background`、两个 gradient 的 stop、`finderOuterColor`/`finderInnerColor`/`alignmentColor`/`timingColor`；未检查 `frame.background`、`frame.borderColor`、`frame.foreground`、`logo.background`。渲染侧对非法 `frame.background`/`logo.background` 直接跳过（`SvgColor.tryParse(bg).isSome()` 为假时不画），对 `borderColor`/`frame.foreground` 用 `qrValidColorOr` 静默回落 `#000000`，均不产生告警。
- **描述**：非法颜色不触发 `InvalidColor`，`strict = true` 也不会抛 `StyleUnsafe`；输出与用户配置不一致且无提示。另 `logo.ratio <= 0` 时 `qrLogoBox` 视为 `hasLogo=false` 不绘制，但 `validate` 仍会因 `clearModules && ecc<Q` 报 `LowEccForLogo`（`QrStyle.cj:575-591`），属于边缘误告警。
- **建议**：把这些字段纳入 `validate` 颜色检查；对 `ratio <= 0` 的 Logo 跳过 Logo 相关告警；补非法 `frame`/`logo` 颜色与 `ratio=0` 用例。

### [一般] 技术文档承诺的 Logo 与功能图案重叠检测/收缩/告警未实现

- **位置**：`f_qrcode/src/QrStyle.cj:575-591`（Logo 校验仅查前缀/ratio/ECC）；`f_qrcode/src/QrRenderer.cj:649-667`（`qrLogoBox` 固定按 `ratio` 居中）、`f_qrcode/src/QrRenderer.cj:669-687`（`qrCellCleared` 只跳过功能模块，不做重叠判定）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §14（承诺了但未实现）+ §3；`f_qrcode/docs/技术文档.md:445`（“并重新校验 Logo 与功能图案不重叠；若重叠则收缩/跳过并产生告警”）；`docs/需求文档.md` FR-8.5/FR-8.8（功能图案不得被 Logo 破坏）
- **证据**：静态确定 —— 全模块没有计算 Logo 矩形与 `qrFinderBoxes`/时序/对齐/格式区域交集或收缩 `logoSize` 的代码，也没有对应告警分支（`QrStyleWarningKind` 中仅 `LargeLogo`/`LowEccForLogo`/`InvalidLogo`，无重叠告警）。反例：Micro QR M1（11×11）、Logo `ratio=0.2`、`padding=0.5`：`logoSize=2.2` 模块，`lx=4.4..6.6`，与左上 7×7 定位区 `0..6` 重叠；`clearModules=true` 时 `qrCellCleared` 仅因 `isFunctionModule` 为真不清除，但 Logo 图片仍覆在定位图案上绘制，`validate` 只可能给出 `LowEccForLogo`，不会报告“与功能图案重叠/已收缩”。
- **描述**：小尺寸符号（尤其 Micro）居中 Logo 会直接盖住定位图案；违背“不得破坏功能图案”的样式安全承诺，`strict=true` 下也未因重叠抛 `StyleUnsafe`。
- **建议**：在 `qrLogoBox` 或 validator 计算 Logo/clear 框与功能模块框、格式/版本区的相交面积；重叠时按文档收缩或跳过并在 `validate` 给出稳定告警（需在 `QrStyleWarningKind` 增加或复用明确 kind，并同步 README/技术文档）。

### [一般] 编码入口在容量校验前全量物化输入并分配多组 O(n) 数组，超大输入可 OOM

- **位置**：`f_qrcode/src/QrEncoder.cj:474-494`（`QrEncoder.encode`）；`f_qrcode/src/QrOptimizer.cj:42-48`（`qrRuneArray`）、`:119-143`（`qrOptimizeModel2` 6 个 `n` 长数组）；`f_qrcode/src/QrEncoder.cj:571`（`encodeStructured`）；`f_qrcode/src/QrMatrix.cj:23-29`（`QrMatrix(width, height)`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §5（全量物化 / 按不可信长度预分配，无拒绝路径）
- **证据**：静态确定 —— `QrEncoder.encode` 只检查 `content.size == 0`，随后 `qrBuildContentSegments → qrOptimizeModel2` 在未判断是否超过 QR 最大容量（Model 2 v40-L 最多约 7089 数字 / 2953 字节）前，`qrRuneArray` 构建 `ArrayList<Rune>` + `Array<Rune>`，再分配 `digit(n)`、`alnum(n)`、`prefixBytes(n+1)`、`dp(n+1)`、`prev(n+1)`、`prevMode(n+1)`；按 Int64 6 个数组 ≈ 34n 字节 + rune 数组 4n 字节，n=10^7 字符峰值约 380 MB，n=5×10^7 约 1.9 GB，尚未触发任何 `DataTooLong` 即可能 OOM。`qrOptimizeModel2` 在 `QrEncoder.encode` 中还会被调用两次（`group != 0` 时）放大分配与 CPU。`encodeStructured` 同样先 `qrRuneArray` + `qrEncodeCharset` 全量复制。`QrMatrix(width, height)` 仅校验 `>0`，无尺寸上限与 `width*height` 溢出检查，直接按乘积分配 Bool 数组。
- **描述**：公开库入口接收不可信/超长文本时缺少前置长度拒绝路径；极端输入导致 OOM 或长时间 GC/CPU（DP 内层在 v27+ 的 Byte 过渡上限 `maxByte=65535`，长文本成本可显著放大），而不是快速抛 `DataTooLong`。
- **建议**：在 `encode` / `encodeStructured` 最前按家族与模式上界做 rune/bytes 上限预检（例如统一超过 7089 runes 直接 `DataTooLong`；按编码字节上限更精确），再进入分配/DP；`QrMatrix` 增加合理尺寸常量上限并检查乘积溢出。

### [一般] `QrCode` 对外泄漏内部可变容器/对象引用，违背“结果不可变”并在共享时存在数据竞争

- **位置**：`f_qrcode/src/QrCode.cj:25,27,29,100-114`（`segments()` / `structuredAppend()` / `warnings()` 直接返回内部数组或对象引用）；`f_qrcode/src/QrTypes.cj:141-145`（`QrStructuredAppendInfo` 的 `index/total/parity` 为 `public var`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §12.1（发布可变状态，无同步）+ `docs/需求文档.md` FR-6.4 “结果不可变（matrix 可查询、不被渲染修改）”
- **证据**：静态确定 —— `segments()` 返回 `this.segs`（`Array<QrSegment>` 可索引赋值），`warnings()` 返回 `this.warnValues`，`structuredAppend()` 返回内部 `QrStructuredAppendInfo` 引用且其字段为 `public var`。`QrCode` 被多个线程共享渲染/查询时，若一方修改 `code.segments()[0] = ...` 或 `code.structuredAppend().parity = ...`，另一方在 `qrWriteModel2BitStream` / `structuredAppend().parity` / `qrCollectSunBits` 等读取处即产生数据竞争；`matrix()` 已做防御拷贝，但其余三个 getter 没有。模块内无锁/原子保护，设计定位为不可变结果对象。
- **建议**：将 `QrStructuredAppendInfo` 改为 `public let`（构造参数 `index!/total!/parity!` 或保持兼容的只读 getter）；`segments()`/`warnings()` 返回拷贝或只读视图（注意不要在每帧渲染热路径复制大数组，可缓存不可变视图并禁止 `set`）；文档明确线程安全契约。

### [轻微] 死代码与只写不读字段/参数（§1）

- **位置**：
  - `f_qrcode/src/QrCode.cj:132-134` `rawMatrix()`、`:136-138` `rawFunctionFlags()`、`:140-146` `withWarnings()` —— 均为 public 类的非 public 成员，全仓（含测试）零引用；
  - `f_qrcode/src/QrOptimizer.cj:83-115` `qrHeuristicSegments()` —— 全仓零调用；
  - `f_qrcode/src/QrRenderer.cj:158-168` `qrResolvePaint` 的 `fallback` 参数（第 168 行签名）从未读取，调用方 `fgColor` 依赖无效；
  - `f_qrcode/src/QrSegment.cj:156,170` `encoding` 字段只赋值不读取；
  - `f_qrcode/src/QrTables.cj:47-48,52-53` `QrMicroSpec.version` / `.size` 只赋值不读取（全仓含测试无引用）；
  - `f_qrcode/src/QrRenderer.cj:30,47` `QrRenderGeometry.margin` 只赋值不读取
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §1 死代码（`internal`/`private` 符号在包及子包内无引用；只写不读字段/参数）
- **证据**：静态确定 —— 逐符号全仓搜索（`grep -rn --include='*.cj'`）；仅测试引用的非 public 符号 `qrGfDiv`（QrCore.cj:123）、`QrBitBuffer.get`（QrCore.cj:52）、`QrRmqrSpec.totalCodewords`（QrTables.cj:63）按规则记为测试专用/可见性建议，不判死代码。
- **描述**：死方法与只写字段增加维护负担；`QrResolvePaint` 的未用 `fallback` 还使读者误以为非法颜色会回落到 `fgColor`，实际回落到 `basePaint`（可能是 `url(#qr-fg)`）。
- **建议**：删除 `rawMatrix`/`rawFunctionFlags`/`qrHeuristicSegments` 与只写字段（`encoding`/`QrMicroSpec.version,size`/`QrRenderGeometry.margin`）；`withWarnings` 按上一条 `warnings()` 契约一并处理；`qrResolvePaint` 删除未用参数或真正使用 fallback 并明确语义。

### [轻微] 恒假分支：非圆形渲染分支内再次判断 `geom.circular`

- **位置**：`f_qrcode/src/QrRenderer.cj:1021-1028`（位于 `else` of `if (geom.circular)`，该分支第 954 行进入时已保证 `geom.circular == false`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §1（恒真恒假分支 / 死代码）
- **证据**：静态确定 —— 第 1021 行 `if (geom.circular)` 的 `Square => Circle` 转换永远不会执行；且圆形布局已在第 954-961 行走径向太阳码路径，不调用 `qrRenderFinder`。
- **描述**：死分支与注释“圆形布局强制使用同心圆环样式”矛盾，误导后续维护。
- **建议**：删除该条件分支与误导注释；若未来圆形布局复用 `qrRenderFinder`，再在调用点统一转换形状。

### [轻微] 重复逻辑：自动分段启发式三处复制、两个函数语义重复

- **位置**：`f_qrcode/src/QrOptimizer.cj:83-115` `qrHeuristicSegments` 与 `f_qrcode/src/QrEncoder.cj:98-132` `qrHeuristicSegmentsFor`（前者等价于 `allowHanzi=true` 的后者，且已被死代码）；`allDigits/allAlnum` 全量扫描复制在 `QrEncoder.cj:103-119`、`QrOptimizer.cj:88-99`、`QrEncoder.cj:550-565`
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §2（表现形式不同的重复逻辑）
- **证据**：静态确定 —— 三处对同一 `runes` 计算 `cp`、`qrAlnumValue`、全数字/全字母数字标志，输入输出语义相同；`qrTryKanji`/`qrTryHanzi` 次序也重复。
- **描述**：一处规则变更（例如新增允许字符或调整 Kanji/Hanzi 优先级）容易三处漂移；`encodeStructured` 的判定与 `qrHeuristicSegmentsFor` 已经可能出现行为差异。
- **建议**：抽取单一 `qrClassifyRunes` / `qrHeuristicSegmentsCore(text, encoding, allowHanzi)`，`QrEncoder`、`QrOptimizer`、`encodeStructured` 复用；删除 `qrHeuristicSegments`。

### [轻微] `qrOptimizeModel2` 的 Byte 过渡固定按 UTF-8 字节长度估算，非 UTF-8 编码下不再是最小位数分段

- **位置**：`f_qrcode/src/QrOptimizer.cj:128-133`（`prefixBytes[i+1] = prefixBytes[i] + qrUtf8Length(cp)`）、`:180-192`（Byte 过渡成本 `8 * byteLen`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §10 正确性/§11 语义与文档不符；`docs/技术文档.md:375`“Byte 用所选编码的字节长度”
- **证据**：静态确定 —— `encoding` 参数仅在第 251 行构造段时使用，DP 阶段的 `qrUtf8Length` 完全不看 `encoding`。当 `encoding = Iso8859_1`（Latin-1 字符 UTF-8 为 2-3 字节、实际 1 字节）或 `Gb2312`/`ShiftJis`（GB2312 汉字 UTF-8 为 3 字节、实际 2 字节）时，Byte 段成本被高估，DP 选出的分段总位数可能大于最优；最终段仍按真实编码生成，所以输出可解码，只是不满足“总位数最少”承诺。
- **建议**：按编码预计算每个 rune 的字节长度（ISO-8859-1 简单判断、ShiftJIS/GB2312 通过 `charset4cj` 预编码或查表；至少传入非 UTF-8 分支长度函数），DP 用同一口径；补非 UTF-8 分段最优对照用例。

### [轻微] rMQR 角部定位图案按 `dataShape` 而非 `finderShape` 绘制（设计一致性待确认）

- **位置**：`f_qrcode/src/QrRenderer.cj:1036-1040`（`finderExtraCells` 调用 `qrDrawCells(..., dataShape, finderOuterPaint, ...)`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §10 设计一致性/§14；`docs/技术文档.md:397-401,429` 将 rMQR 左下/右上角部图案列为功能定位图案，并规定定位图案按 `finderShape`
- **证据**：待确认（行为静态确定：代码传 `dataShape`；是否设计意图缺文档明确约定）—— 当 `dataShape != finderShape`（如 `dataShape=Circle, finderShape=Square`）时，rMQR 角部定位图案呈圆形而非定位形状；`QrFinderShape` 与 `QrModuleShape` 枚举不共用，无法直接传参。
- **建议**：明确角部图案归属；若属于定位图案，映射 `QrFinderShape -> QrModuleShape` 或专用绘制函数；若有意跟随数据形状，在技术文档与注释中写明并补样式用例。

### [轻微] 圆形太阳码在超大 `logo.ratio` 下 `rIn` 可能超过 `rOut`，生成负 `stroke-width` / 无效射线

- **位置**：`f_qrcode/src/QrRenderer.cj:779-789`（计算 `rIn`、`rOut`、`span`、`cellSize`、`rayWidth`）；`:657`（`logo.ratio` 仅 clamp 到 `1.5`）
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §11（边界校验缺失）
- **证据**：静态确定 —— 有 Logo 时 `rIn = max(outerR*0.12, logoBox.clearSize*0.7071)`；`logo.ratio` 可到 1.5，`clearSize ≈ (ratio*side + padding*2)*ms`，圆形画布 `outerR ≈ (sqrt(2)/2*side + margin)*ms`，ratio 取 1.0 以上（例如 1.2、padding 0.5）时 `clearSize*0.7071` 已大于 `rOut=0.90*outerR`，`span = rOut - rIn < 0`，`cellSize < 0`、`rayWidth = min(cellSize*0.5, outerR*0.03) < 0`，随后 `p.strokeWidth(rayWidth)` 写入负值；`r1 > r0` 恒假导致不绘制任何射线。
- **描述**：非严格模式下 `toSvg()` 静默产出无射线/负描边宽度的无效 SVG；`LargeLogo` 告警（>0.25）不阻止输出，`strict=false` 是默认。
- **建议**：在 `qrLogoBox`/圆形分支限制 `rIn <= outerR*0.85`（或按可用 `span` 反向限制 logo 最大尺寸），`rayWidth` 取 `max(..., 0)`；超限时告警或抛 `InvalidArgument`。

### [一般] 黄金向量缺少可复现生成脚本/来源元数据，且仅比对 32 位指纹（与 segno 共有的非标准补位未被向量暴露）

- **位置**：`f_qrcode/src/QrGoldenVectors_test.cj:102-169`（v10–v26 × L/M/Q/H 共 68 条 numeric 6 位数向量）、`:66-384`（全表，无来源/生成脚本）；`f_qrcode/src/QrGolden_test.cj:47-100`（只比对 `mask()` 与 FNV-1a 指纹）
- **来源**：本次改动（`35a494aa4` 新增、`ba6a376f5` 扩充至 319 条）
- **判据**：review-checklist §13（规格与实现漂移）+ §10 正确性 / 测试真实性；承诺源：`f_qrcode/docs/技术文档.md:369,510`（“开发期由 `segno` 生成”“与参考实现逐位一致”）、`f_qrcode/docs/需求文档.md:19,79,190-193`、`f_qrcode/doc/spec/add-f-qrcode/specs/qr-encoding/spec.md:12,107`（“与参考黄金向量逐位一致”）
- **证据**：静态确定（算术 + 代码）—— Goldens 的 Model 2 v10–v26 数值向量内容均为 6 位数字（`"100100"`–`"100260"`）：模式 4 bit + 计数 12 bit + 6 位数字 2 组 20 bit = 36 bit，终止符 4 bit 后恰为 40 bit（已字节对齐）；而 `QrModel2Encoder.cj:427-429` 写的是 `padBits = 8 - (buffer.size() % 8)`，此时再补 8 个 0 位，产生额外 `0x00` 码字并使 `0xEC/0x11` 整体错位（第 1 部分严重项）。若这 68 条确由 `segno` 等参考实现生成，本实现下必然 68 条全部不匹配；仓库内没有黄金生成脚本、参考输出或来源元信息，而任务清单 3.6/4.4/5.5/9.3 全部勾选完成，只能说明向量由本实现自身生成（自证）。`QrGolden_test.cj:80-85` 仅比较 32 位指纹/掩模号，失败也不输出 `toLines()` 差异，无法暴露逐位漂移。
- **描述**：测试套件看起来覆盖了 Model 2 全 40 版本 × 4 纠错，但对最关键的补位/RS/掩模正确性只能验证“与自身一致”，无法证明符合 ISO/参考实现；核心标准缺陷（补位多 8 bit）在 319 条黄金向量全绿的情况下漏过。后续若按第 1 部分修复补位，这 68 条及依赖它们的向量都需要重算。
- **建议**：用独立参考实现（`segno` / `rmqrcode`，离线）重新生成全部黄金向量，并把生成脚本/版本/输入清单随仓库提交（或写入样例说明）；同时增加针对位流/码字的白盒断言（终止符、字节对齐、`0xEC/0x11` 填充、RS 码字）以及 36/40/48 bit 等对齐边界向量；指纹不一致时输出首处差异或完整 `toLines()`。


> **主 Agent 合并校准**：最终确认黄金向量由 `segno`（以及 `rmqrcode`）生成；`segno/encoder.py:340` 的 `write_padding_bits` 同样为 `8 - (length % 8)`，因此 319 条向量与当前实现逐位一致，并非测试自证，“68 条必然不匹配”的推导不成立。保留的有效问题是：生成脚本/版本/输入清单未随仓库提交、无独立标准或第二参考实现向量、仅 32 位指纹比对且失败时不输出差异，导致与 segno 共有的非标准补位未被发现；修复补位后需用独立口径重建/校正黄金向量。
### [一般] GS1/FNC1 第一位置的 `%` 标准转义规则未实现，且无任何用例

- **位置**：`f_qrcode/docs/需求文档.md:64`（FR-1.7：“第一位置时对 `%` 等字符按标准转义规则处理”）；`f_qrcode/src/QrEncoder.cj:136-144`（`qrApplyControlPrefix` 仅补插 `Fnc1First` 段）；`f_qrcode/src/QrSegment.cj:50-62`（`%`(37) 映射为普通 Alphanumeric 值 38，无 `%%`/GS 处理）；测试 `f_qrcode/src/QrEncoding_test.cj:118-121,205-210` 只断言首段模式为 `Fnc1First`，输入不含 `%`
- **来源**：本次改动（`35a494aa4` 新增）
- **判据**：review-checklist §14.1（承诺了但没实现）+ §11（契约与实现不符）；承诺源为需求文档 FR-1.7 与 README/标准覆盖表 `README.md:40,7`（FNC1 第一位置支持）
- **证据**：静态确定 —— 全仓搜索 `%` / `0x25` / `percent` 在编码路径无任何转义逻辑；`options.gs1 = true` 只调用 `qrApplyControlPrefix` 在段首插入 `QrSegment.fnc1FirstPosition()`。当内容含 `%`（如 GS1 应用标识数据中的百分号）时，Alphanumeric 段按普通字符值 38 编码；按 ISO/IEC 18004 的 GS1 规则，Alphanumeric 中 `%` 表示 FNC1，字面 `%` 必须编码为 `%%`（Byte 模式则有对应的分隔/转义处理），当前产出的符号不是合规 GS1 码。
- **描述**：`gs1 = true` 对含 `%`（或 GS 分隔符 `0x1D`）的内容会生成语义错误的 GS1 数据；测试只用纯数字输入验证了首段插入，掩盖了转义规则缺失。
- **建议**：明确需求口径（若确定支持 GS1 转义，则在 `gs1` 分段前/段编码时按模式转义：Alphanumeric 字面 `%` → `%%`、Byte 模式下 GS 字符映射等；若不做，则删除 FR-1.7 的转义承诺并在 README/技术文档声明仅插入 FNC1 头）；补含 `%`、`%%`、GS 分隔符的 GS1 用例与黄金向量。

### [一般] 测试覆盖缺口与 tasks 勾选不符：多个已承诺能力/验收场景零用例，断言存在恒真与卫生问题

- **位置**：`f_qrcode/doc/spec/add-f-qrcode/tasks.md:34,39,67-75,94`；测试文件：`f_qrcode/src/QrRender_test.cj:300-301,305-394,397-445,468-470`、`f_qrcode/src/QrBase_test.cj:61,230,237,281-298`、`f_qrcode/src/QrEncoding_test.cj:38-41,118-121,205-210`、`f_qrcode/src/QrGolden_test.cj:47-100`
- **来源**：本次改动（`ba6a376f5` 补测/文档、`35a494aa4`）
- **判据**：review-checklist §13（spec 与测试/实现漂移）+ §14.1/§14.2；判“缺测试”依据为 grep 全量测试文件无对应断言/无对应输入，tasks 仍勾选 `[x]`
- **证据**：静态确定（逐项在 `src/*_test.cj` 搜索）：
  - **sunCode 校验**：tasks 7.9 勾选“sunCode() 默认无告警；留白不足/内缩过大触发告警；strict 抛 StyleUnsafe”，`QrRender_test.cj:305-394`（`sunCodeCircularStyle`）只验证 SVG/像素，从未对该样式调用 `QrStyleValidator.validate` 或设置 `strict`；FR-12.3 的“默认参数不产生样式告警”无断言。
  - **boostEcc**：tasks 3.2 勾选“boostEcc 行为”，全部测试文件 0 次出现 `boostEcc`（实现入口 `QrEncoder.cj:341-343` 完全未测）。
  - **ECI 16/24 bit 赋值号**：tasks 3.7 勾选；测试仅 `QrEncoding_test.cj:38-39` 构造 `QrSegment.eci(26)`（`bitLength==0` 只反映数据位为空），未验证 8/16/24 bit 头长度与位流前缀；spec `qr-encoding/spec.md:66-69` 要求的 ECI 头位序列无断言（仅 `eci()==Some(26)`，`:125-129`）。
  - **文本编码**：FR-1.5/技术文档 4.8 的 ISO-8859-1 与非法字符回退/报错无测试；`Iso8859_1` 仅出现在 `QrBase_test.cj:61` 的恒真断言 `QrTextEncoding.Iso8859_1 == QrTextEncoding.Iso8859_1`。
  - **结构化追加单符号入口**：FR-5.1（`QrEncodeOptions.structuredAppend` 接收 `QrStructuredAppendInfo`）无测试；全部测试未设置 `structuredAppend = Some(...)`，只测了自动拆分。
  - **自动掩模最优**：spec `qr-encoding/spec.md:28-31` 要求“遍历 8 种强制掩模求最小惩罚分、并列取小号”，`QrBase_test.cj:281-298` 只对两个合成矩阵断言总惩罚分，从未比较自动选择与 8 个候选惩罚；强掩模向量只证明可复现自身。
  - **表锚点**：spec `qr-encoding/spec.md:123-126` 点名的 R7x43 总码字 13、R17x139 M 数据位 1216 未断言（`QrBase_test.cj:268-272` 只查 `>0`）；Model 2 容量表只测 V1/V40 的少数锚点。
  - **样式选项与告警**：tasks 7.1/7.2 勾选 `alignmentShape`/`timingShape`/按区域配色/渐变 stop 的 offset/opacity，但测试对 `alignmentShape`/`timingShape`/`finderOuterColor`/`finderInnerColor`/`alignmentColor`/`timingColor` 0 次出现；`moduleInset` 仅用于触发告警（`:436,:521`）与预设等价（`:481`），未验证渲染缩放；`UnsupportedShape` 的严格模式抛错也未测（strict 仅覆盖 `SmallQuietZone`、`InvalidLogo`）。
  - **warnings() 契约**：spec `qr-symbol-model` / `qr-svg-rendering:128-131` 的“合规样式 `warnings()` 为空”无测试；全部测试 0 次调用 `warnings()`（实现恒空问题见第 1 部分）。
  - **写出失败**：`saveSvg` 失败抛 `RenderError`（FR-7.5 / spec `qr-svg-rendering:135`）无测试，仅测了 `savePng` 失败（`QrRender_test.cj:470`）。
  - **测试卫生/有效性**：`QrBase_test.cj:61` 恒真断言；`:230` 与 `:237` 重复的 `first.mask() == second.mask()`；`QrRender_test.cj:468-469` 向固定路径 `/tmp/qr_test_render.svg/.png` 写入且不清理、不校验内容，并行/重跑有残留与互相覆盖风险；`QrGolden_test.cj` 指纹失败信息不含矩阵行内容。
- **描述**：README:338 与 tasks 把测试描述为已覆盖上述能力，实际缺少回归保护；尤其 sunCode 校验与 boostEcc 已作为任务“完成”，误导评审和后续改动。
- **建议**：按上列逐项补用例（优先 sunCode validate/strict、boostEcc、ECI 8/16/24 位流前缀、自动掩模最优性、GS1 `%`、ISO-8859-1/编码报错、`structuredAppend` 单符号）；删除恒真/重复断言；临时文件改用唯一路径并清理，或断言内容后删除；修正 tasks 勾选或在任务说明中标注实际用例落点。

### [一般] README / README_en 缺失公开 API 文档：`QrEncodeOptions` 字段表、`QrSegment`、`QrVersion` 便捷构造、`QrStyle.circular`/`moduleInset` 等

- **位置**：`f_qrcode/README.md:63-91`、`f_qrcode/README_en.md:63-91`；对照源码：`f_qrcode/src/QrEncoder.cj:20-31`（11 个 `QrEncodeOptions` 字段）、`f_qrcode/src/QrSegment.cj:151-154,174-314`（`mode`/`bitLength`/`charCount` 与 9 个静态工厂）、`f_qrcode/src/QrTypes.cj:41-53`（`QrVersion.v/m/rmqr`）、`f_qrcode/src/QrStyle.cj:285,292`（`moduleInset`、`circular`）、`f_qrcode/src/QrStyle.cj:461`（`contrastRatio`）、`f_qrcode/src/QrTypes.cj:141-146`（`QrStructuredAppendInfo`）
- **来源**：本次改动（`35a494aa4` 新增、后续文档同步仍未补齐）
- **判据**：review-checklist §14.2（公开 API 未文档化 / 关键配置完全无文档）；README 只写了 `QrRenderOptions` 字段清单（`README.md:91`），`QrEncodeOptions` 却只在示例中出现 `version/ecc/mode` 等少数赋值
- **证据**：静态确定 —— 在 `README.md` / `README_en.md` 检索：
  - `QrEncodeOptions` 的 `mask`、`encoding`、`eci`、`gs1`、`structuredAppend`、`optimizeSegments`、`boostEcc` 均无说明（全文仅在示例代码里出现 `options.version/ecc/mode/family`）；
  - `QrSegment` 仅作为 `encodeSegments` 的参数类型出现（`:68`），`numeric/alphanumeric/bytes/text/kanji/hanzi/eci/fnc1FirstPosition/fnc1SecondPosition` 与 `bitLength/charCount` 无任何列出；`QrSegment.bitLength` 实际为纯数据位（`QrSegment.cj:170` `bits.size`），README 未说明；
  - `QrVersion.v/m/rmqr`（`QrTypes.cj:41-53`）未提及；
  - `QrStyle.circular`（公共字段，`sunCode()` 等价开关）、`QrStyle.moduleInset`（0–0.45 内缩）未在样式表（`README.md:80-89`）出现；
  - `QrMatrix` 的 `width/height/get/set/withQuietZone/toLines`、`QrStructuredAppendInfo` 的 `index/total/parity`、`QrStyleValidator.contrastRatio`、`QrTextEncoding` 四个取值也未文档化。
- **描述**：使用者只能读源码才能发现强制掩模、手动分段、GS1/ECI、纠错提升、ISO-8859-1、`QrVersion` 便捷构造、`circular`/`moduleInset` 等能力；与“核心能力/配置项表”缺失的 §14.2 判据相符。
- **建议**：README 中英同步增加 `QrEncodeOptions` 字段表（类型/默认值/约束）、`QrSegment` 工厂与 `bitLength` 语义、`QrVersion` 构造方式、`QrStyle` 全字段（含 `circular`/`moduleInset`）与 `QrMatrix`/`QrStructuredAppendInfo`/`QrTextEncoding` 速查；示例中演示手动分段、强制掩模与 GS1（修完转义后）。

### [轻微] README 示例展示未达 FR-13.1 的覆盖要求，样例文件缺少可复现校验

- **位置**：`f_qrcode/README.md:212-303`、`f_qrcode/README_en.md:212-303`；`f_qrcode/docs/需求文档.md:166-173`（FR-13.1/13.3）
- **来源**：本次改动（`35a494aa4`、`ba6a376f5`、`59e86ff22`）
- **判据**：review-checklist §13（关键段落/示例覆盖缺失）+ §14.2（示例覆盖不足）
- **证据**：静态确定 —— 需求 FR-13.1 要求“至少覆盖……Micro QR（M1–M4 代表样例）、rMQR（如 R7x43 / R11x77）……汉字/日文模式样例”；README 只有 1 个 Micro 样例（`:247-264`，M4-L `"12345"`）、1 个 rMQR 样例（`:266-283`，R11x77，无 R7x43）、1 个 Hanzi 样例（`:285-303`），没有 Kanji/日文样例，也无 M1/M2/M3 代表样例；框架示例 `:219` 仅 `let frame = QrFrame()`（未设置 `text`/文字位置等字段），未展示框架文字能力。`docs/samples/` 28 个文件均存在，但仓库无生成脚本/测试校验样例与当前输出一致，FR-13.3“可复现”只能靠手工运行。
- **描述**：README 示例与需求文档的示例覆盖矩阵不一致；框架示例无法展示 FR-8.6 的文字能力；样例漂移时 CI 无感知。
- **建议**：补 Kanji、M1/M2/M3、R7x43 样例（或更新 FR-13.1 口径说明代表性即可）；框架示例加 `frame.text = Some(...)`；在 `tests` 或脚本中提供可重复的样例生成/比对步骤（或注明生成命令与版本）。

### [轻微] 草案文档与实现漂移：文件规划、API 默认值/`bitLength` 语义、`provider`/`UnknownColor`/按模式容量查询/间隙配置

- **位置**：`f_qrcode/docs/技术文档.md:48-70,129,160,265-271,275`；`f_qrcode/docs/需求文档.md:7,43,70,117,130,229`；`f_qrcode/src/f_qrcode.cj:19-30`
- **来源**：本次改动（`35a494aa4`、`ba6a376f5`）
- **判据**：review-checklist §13（API/配置/默认值与源码不符、文档过期）
- **证据**：静态确定：
  - 技术文档 `:54-70` 规划的文件（`QrBitBuffer.cj`/`QrGalois.cj`/`QrBch.cj`/`QrStructuredAppend.cj`/`QrSvgRenderer.cj`/`QrPngRenderer.cj` 等）与 17 个测试文件实际不存在；实现为 `QrCore.cj`/`QrRenderer.cj`/`QrCode.cj` 等 16 个 `.cj` 与 5 个 `*_test.cj`；
  - 技术文档 `:129` 注释 `bitLength // 该段编码后的位数（含模式/计数指示符）`，实际 `QrSegment.cj:166-170` 为 `bits.size`（仅数据位），`QrEncoding_test.cj:28,31,35,37,39` 固化了该语义（如 Numeric 8 位 = `10+10+7=27`、ECI=0）；下游按文档累加会少算模式和字符计数位；
  - 技术文档 `:265` `QrGradient.y2 = 1.0`，实际 `QrStyle.cj:196` 默认 `0.0`（线性渐变方向不同）；`:160` `QrStructuredAppendInfo` 位置构造 `init(index,total,parity)`，实际 `QrTypes.cj:146` 仅具名参数 `index!/total!/parity!`；`:269` `QrGradient()` 无参构造与实际 `QrStyle.cj:201`（具名 `kind!/stops!`）不一致；`:275` 与需求文档 `:43` 提到“provider 引用”，源码 `QrLogo`（`QrStyle.cj:222-247`）只有字符串 `href`，无 provider 注入入口；
  - 需求文档 `:130` 告警类型写 `UnknownColor`，实现 `QrWarning.cj:18-27` 为 `InvalidColor`（README 已写对）；`:70` FR-2.2 承诺“按模式的字符容量查询”，`QrEncoder` 只有 `capacityBits`/`supportedModes`（`QrEncoder.cj:424-471`）；`:117` FR-8.2“可选外框与内芯间隙”在 `QrStyle`/`QrFrame` 无对应字段；`:7` 版本“草案 v1”与 `:229` 变更记录“v1.1”不一致；
  - `f_qrcode.cj:19-30` 模块文档仍称“规划中的职责边界”，与已交付状态不符。
- **描述**：技术文档/需求文档头部已注明“草案 v1、待评审、签名以最终代码与 README 为准”，但未同步收敛，容易被当成现行契约；其中 `bitLength` 语义与 `QrGradient.y2` 默认值会直接导致按文档写出的代码行为偏差。
- **建议**：将技术文档/需求文档标为历史草案或按实现同步：更新文件/测试清单、修正 `bitLength` 注释与 `y2`/`QrGradient`/`QrStructuredAppendInfo` 签名、删除 provider/UnknownColor/按模式容量/间隙等未落地承诺；`f_qrcode.cj` 改为已实现现状描述。

### [轻微] 未使用的 import（§1 死代码）

- **位置**：`f_qrcode/src/QrRender_test.cj:22`（`SvgBitmap`）
- **来源**：本次改动（`35a494aa4`）
- **判据**：review-checklist §1（未使用的 import）
- **证据**：静态确定 —— 全文件检索 `SvgBitmap` 仅在 import 行出现；位图类型均为 `SvgPngDecoder.decode` 推导，未显式引用该名。
- **描述**：冗余 import 增加噪声，可能触发 lint 告警。
- **建议**：改为 `import fountain::f_svg.{SvgParser, SvgPngDecoder, SvgColor}`。

## 优化可行性方案

> 非缺陷项；“证据状态”全部为 `无基线（待验证，不进 tasks）`——`scope.md` 明确未提供 bench / `cjprof` 数据。

> 非缺陷项；“证据状态”全部为 `无基线（待验证，不进 tasks）`——`scope.md` 明确未提供 bench / `cjprof` 数据。

### [堆内存] 复用编码中间矩阵/数组与位缓冲，降低单次编码峰值与 GC 压力

- **现状**：`QrBitBuffer` 用 `ArrayList<Bool>` 按位存储（`QrCore.cj:21-75`），每次 `toInts()`/`toBoolArray()` 再复制一份；`QrModel2Encoder.cj:512-521` 每个候选掩模 `qrCopyMatrix(state.matrix)` 新建整矩阵（v40 177×177 = 31329 cells，8 候选即最多 8 份 31 KB Bool 副本同时有 1 份被保留）；`QrOptimizer.cj:124-143` 为 DP 分配 6 个 n 长数组（约 34n 字节），`qrRuneArray` 额外分配 `ArrayList` + `Array<Rune>`（约 4n 字节）。单个编码请求生命周期短，当前均随 GC 回收，无长期累积（无全局容器增长）。
- **方案**：位缓冲改为按字节追加（或预留 `Array<Byte>`，最后按需截断），消除 Bool 列表 + 两次数组转换；掩模评分使用两块可复用 scratch 矩阵（best/trial）或原地应用+撤销，避免每次 `qrCopyMatrix`；DP 的 `digit/alnum/prefixBytes/dp/prev/prevMode` 改为复用/位压缩（`digit`/`alnum` 可合并为位图，`prevMode` 可压进 `prev` 高位），`qrRuneArray` 与 `qrEncodeCharset` 结果在同一编码流程内只构造一次。
- **预期**：降低单次 encode 峰值内存与分配次数（尤其 v40 多块/长文本），减少 GC 次数；无实测数据不写具体降幅。
- **代价**：实现复杂度上升，需保持 `QrBitBuffer`/`QrMatrix` 现有行为与确定性输出；掩模复用需防止状态污染。
- **验证**：`cjpm bench -O2` 对照（固定版本 40 多风格/多编码内容），同时记录 `getAllocatedHeapSize()`、RSS 与 GC 时间；`cjprof record` 对比分配热点。
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] 按 `eccCount` 预计算/缓存 Reed-Solomon 生成多项式与系数

- **现状**：`QrCore.cj:134-153` `qrRsGenerator(eccCount)` 每次调用都做 `eccCount` 轮多项式乘法与数组分配；`qrRsEncode`（`:156-182`）每个数据块都会重新调用 `qrRsGenerator(eccCount)` 并在内层重复 `qrGfLog(generator[j])`。Model 2 高版本（如 v40 数十个块）、rMQR 多块模式下同一 `eccCount` 会被反复计算数十次（未实测占比）。
- **方案**：在模块加载期预生成 `eccCount = 2..30` 的不可变生成多项式表及对应 `log` 系数表（与 `QR_GF_TABLES` 同风格的 `let` 表，只读无并发写）；`qrRsEncode` 直接取表并用预计算 `log(g)` 避免内层 log 查表/取模。
- **预期**：消除每块重复的 O(ecc²) 构造与数组分配；v40/大容量多块编码收益更明显（需 profile 确认占比）。
- **代价**：静态表占用少量内存（30 项 × 最多 31 字节）；需要从现有 `qrRsGenerator` 生成一次并校验与旧实现逐字节一致。
- **验证**：对 RS 全 `eccCount` 对照 `QrGoldenVectors_test`/新增单测逐字节一致；`cjpm bench -O2` 对比；`cjprof` 看 `qrRsGenerator/qrRsEncode` 自耗时与调用次数。
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] 掩模惩罚与掩模应用热循环去边界检查、复用 scratch 数组

- **现状**：`qrModel2Penalty`（`QrModel2Encoder.cj:83-156`）对每个候选掩模各调用一次（v40 最多 8 次），每次：N1 行/列每格调用 `QrMatrix.get`（内部 `check()` 双重边界比较）+ N2 每 2×2 调 4 次 `get` + N3 每行/列新建 `Array<Bool>(n)`（2n 次分配）且 `qrN3Count` 每次调用新建 7 元素 pattern 数组；`qrCopyMatrix`（`QrMatrixState.cj:62-72`）与 `qrApplyMaskMatrix`（`QrModel2Encoder.cj:372-389`）同样逐格 `get/set` 走边界检查。v40 单个编码约 31k 格 × 8 掩模 × 多次访问，数百万次带检查调用（无 profile 不能定为热点）。
- **方案**：在 `QrModel2Encoder` 内为惩罚计算复用两个 `Array<Bool>(n)` 行/列缓冲，`qrN3Count` 用内联位比较或静态只读 pattern；提供同包内无边界检查的 `QrMatrix` 单元格读写/整块拷贝（`cells.copyTo`）供内部热点使用；掩模应用直接遍历 `cells` 数组并利用 `funcs` 一次遍历。
- **预期**：减少 CPU 指令、临时数组分配与 GC；具体收益待 profile（目标函数：`qrModel2Penalty`/`qrCopyMatrix`/`qrApplyMaskMatrix`）。
- **代价**：新增内部访问路径需确保外部 `QrMatrix.get/set` 边界检查不变；`cells.copyTo`/直接数组访问要遵守只读外部契约。
- **验证**：`cjpm bench -O2` 对 v1–v40 混合内容强制/自动掩模对照（矩阵一致性 + 耗时中位数/离散度）；`cjprof record/report` 查看各函数 self time 占比。
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] 消除 `QrEncoder.encode` 中重复的优化/选版本/控制前缀计算

- **现状**：Model 2 自动分段路径中：`qrBuildContentSegments` 调 `qrOptimizeModel2(content, 0, ...)`（`QrEncoder.cj:376`）；`QrEncoder.encode` 再次 `qrSelectModel2Version`（`:482`）；若最终版本组非 0 又调一次 `qrOptimizeModel2`（`:485`）；`qrApplyControlPrefix` 在 `:480`、`:486`、`qrEncodePrepared:336` 共执行最多 3 次；`qrEncodePrepared` 内 `qrSelectModel2Version` 又跑一遍（`:339`）。`qrSelectModel2Version` 对自动版本从 v=1 逐个到 40 重复调用 `qrModel2SegmentsBits`；`qrOptimizeModel2` 对同一输入最多做两次 DP（含 6 数组分配与逐字符循环）。
- **方案**：将 Model 2 编码流程收敛为：一次生成/优化分段 → 首次选版本 → 仅当版本组变化时按新组重优化并用分段缓存/增量成本重算 → 直接把已选版本与已加前缀的 segments 传入底层 `qrEncodeModel2`，避免 `qrEncodePrepared` 重复选择与前缀；`qrSelectModel2Version` 可先按无版本相关项（段数、数据位数）估算下界跳过不可能版本。
- **预期**：减少编码请求的 CPU 与临时分配；长内容（数百字节/数字）及 v10+ 路径收益更大；无基线不写降幅。
- **代价**：管线耦合合并需谨慎保持 `encodeSegments`（已有控制段）、`structuredAppend`、`boostEcc` 分支语义；需补等价性用例。
- **验证**：`cjpm bench -O2` 对比 encode 不同内容/版本组；`cjprof` 看 `qrOptimizeModel2`、`qrSelectModel2Version`、`qrApplyControlPrefix` 调用次数与耗时；矩阵/掩模结果与现有 golden 向量逐字节对照。
- **证据状态**：`无基线（待验证，不进 tasks）`

### [CPU] 冗余字符串重建/拷贝与逐字符对象构造（§6.5 等价替代写法）

- **现状**：
  - `QrRenderer.cj:486-487`、`:496-497`、`:816-817`：同一函数内 `if (builder.toString().size > 0) { builder.path(d: builder.toString()) }` 连续两次 `StringBuilder.toString()`，第二次重新生成同一大字符串（如 177×177 单路径 d 可达数十万字符）；
  - `QrStyle.cj:414-415` `qrBase64Char` 每输出一个 Base64 字符都构造 `Array<Rune>` + 新 `String`，`qrBase64Encode`（`:418-444`）对 `QrLogo.fromPng` 的大 PNG 逐字符调用；`QrRenderer.cj:449`/`qrStyle` 扫描颜色/路径也使用 `toArray()` 做只读字节视图；
  - `QrMatrix.cj:65-78` `toLines()` 在内层循环用 `line += "#"`/`line += "."` 逐字符拼接（O(w²) 拷贝，虽 w≤177 但属于典型低效模式）；
  - `QrRenderer.cj:1149` `File.writeTo(Path(path), svg.toArray())`：`svg` 为局部变量写完即弃，可只读 UTF-8 视图（若 `f_base` 的 `unsafeBytes()` 可直接供 `File.writeTo` 读取，避免一次整份 SVG 字节拷贝）；需先确认 `File.writeTo` 不保存/修改数组。
- **方案**：`let d = builder.toString(); if (d.size > 0) { ... d ... }` 只转一次；Base64 改为 64 字符静态查找表（`String` 片段或按 `StringBuilder.append(Rune)`）或直接使用现成 Base64 API（若依赖允许）；`toLines` 改用 `StringBuilder`/`StringGenerator`；只读扫描使用 `unsafeBytes()`；`qrSaveSvg` 评估 `unsafeBytes()`（只读、调用后不复用）。
- **预期**：消除重复字符串拷贝与每次字符的对象分配，降低渲染/保存路径的 GC 与内存峰值；无实测占比不写端到端降幅。
- **代价**：`toLines`/渲染输出必须逐字节一致；`unsafeBytes()` 为只读视图，调用方不得写入/长期持有，若 `File.writeTo` 签名需要可写 `Array<Byte>` 则保持 `toArray()`。
- **验证**：`cjpm bench -O2` 对 v40 样式渲染 + `saveSvg` 大小/耗时对照；`cjprof` 查看 `toString`/Base64 分配；输出 SVG/PNG/golden 指纹逐字节一致。
- **证据状态**：`无基线（待验证，不进 tasks）`

> 非缺陷项；本部分仅测试辅助代码存在可等价替换的低效模式，无生产热路径代码。

### [CPU] 测试辅助函数消除 O(n²) 逐行拼串与只读 `toArray()` 整串拷贝

- **现状**：
  - `f_qrcode/src/QrGolden_test.cj:50-56` `qrFingerprint` 对 319 条黄金用例逐条执行 `for (i in 0..lines.size) { text += "\n"; text += lines[i] }`；v40 矩阵 177 行 × 177 字符约 31.6 KB，逐行 `+=` 每次复制增长缓冲，单条最大约 5.6 MB 拷贝，319 条累计可达数亿字节（仅测试路径，无产品影响）；
  - 同类只读字节视图拷贝：`QrGolden_test.cj:58` `text.toArray()`、`QrRender_test.cj:87` `d.toArray()`（遍历 SVG path 的 `d` 属性，v40 单路径可达数十万字符）、`QrEncoding_test.cj:221` `QR_GOLDEN_SEQUENCE_CONTENT.toArray()`；均只需读、无后续写或复用；
  - `QrGolden_test.cj:82-84` 错误消息为跨行 `+` 拼接（仅失败路径，影响可忽略）。
- **方案**：`qrFingerprint` 改为逐行直接更新哈希（行间喂入 `\n` 的字节 `10`，不再构造中间大字符串），或用 `String.join(lines, "\n")` / `StringGenerator` 一次拼接；只读字节扫描改用 `f_base` 的 `unsafeBytes()`（验证 `String` 为局部只读视图、不保存、不写入）；错误消息如需统一风格可用 `StringGenerator`。
- **预期**：消除测试套件辅助函数的 O(n²) 复制与 3 处整串 UTF-8 字节拷贝，降低 `cjpm test` 的 CPU/GC 时间；输出哈希与黄金值逐条保持一致（无产品语义变化）。不写具体降幅（无基线）。
- **代价**：需保证 `qrFingerprint` 对行间分隔符与空行处理与旧实现逐字节一致；`unsafeBytes()` 为只读内部视图，不得写入或长期持有。
- **验证**：WSL 下运行 `cjpm test`，对 319 条黄金向量 + SA/mixed 指纹逐条比对不变；对 `qrFingerprint` 加已知输入的哈希向量用例；用 `time` 或测试分用例计时记录改前/改后中位数与离散度。
- **证据状态**：`无基线（待验证，不进 tasks）`（§6.5 等价替换静态可证，测试侧耗时收益未测）

## 待验证假设

> 没有性能测试数据支撑的猜测（热点、瓶颈、优化收益）。**不进 `todo.md` / `tasks.md`**，只用于下一轮补数据。

| # | 假设 | 位置 | 缺什么数据 | 怎么采 |
| --- | --- | --- | --- | --- |
| 1 | `qrModel2Penalty` + `qrCopyMatrix`/`qrApplyMaskMatrix` 的自耗时占比高（v40、8 候选掩模） | `f_qrcode/src/QrModel2Encoder.cj:83-156,372-389,512-521` | v40 自动掩模 encode 的 self time 占比、调用次数 | `cjpm bench -O2` 固定 v40 内容；`cjprof record`/`report` 跑 1000 次 encode |
| 2 | `qrRsGenerator`/`qrRsEncode` 在多元块高版本中重复构造多项式占比高 | `f_qrcode/src/QrCore.cj:134-182` | 每个 encode 的生成器调用次数与耗时占比 | `cjprof` 统计 `qrRsGenerator` 调用数；`cjpm bench -O2` v1–v40 对照 |
| 3 | `qrOptimizeModel2` 二次 DP 与 `qrSelectModel2Version` 线性扫描在长内容上成为 CPU 热点 | `f_qrcode/src/QrEncoder.cj:474-494,176-203`；`f_qrcode/src/QrOptimizer.cj:118-255` | 长数字/混合文本的 DP 耗时与分配量、版本扫描次数 | `cjpm bench -O2` 输入长度梯度（100/1000/5000 字符）；`cjprof` |
| 4 | 渲染器 `qrDrawCells`/`qrModuleKind`/路径字符串构建是 `toSvg`/`toPng` 主耗时 | `f_qrcode/src/QrRenderer.cj:445-500,592-646,969-1042` | v40 + Connected/CustomPath 渲染的分段耗时与自耗时占比 | 对 `toSvg`/`toPng` 分段计时 + `cjprof record`，固定样式与输出尺寸 |
| 5 | Base64 逐字符构造与 `saveSvg` 的 `svg.toArray()` 拷贝在 Logo/保存路径上分配明显 | `f_qrcode/src/QrStyle.cj:414-444`；`f_qrcode/src/QrRenderer.cj:1149` | PNG Logo 大小与分配字节数、保存路径耗时 | `cjprof heap`/`getAllocatedHeapSize()` 跑 `QrLogo.fromPng` 大图与 `saveSvg` |
| 6 | 临时数组/字符串若迁入 local mode（实验特性）可降低峰值内存，但需评估 `cjLocalRegionMaxSize` 与收益 | `f_qrcode/src/QrOptimizer.cj:124-143`；`f_qrcode/src/QrModel2Encoder.cj:512-521` | 启用 `--experimental --enable-local-mode` 前后峰值 RSS/堆与分配量对照 | 需独立分支开启实验开关，`getAllocatedLocalObjectSize()` + 峰值 RSS 对照；无数据前不改造 |
| 7 | `qrFingerprint` 的逐行 `+=` 与只读 `toArray()` 拷贝对 `cjpm test` 总耗时/分配占比明显 | `f_qrcode/src/QrGolden_test.cj:49-62`；`QrRender_test.cj:87`；`QrEncoding_test.cj:221` | 测试套件总耗时、该 helper 的自耗时/分配量 | 在 WSL 对 `cjpm test` 前后 `time` 取中位数；`cjprof record` 跑 `QrGolden_test` |
| 8 | 319 条黄金用例逐条完整编码（含 v40 × 4 纠错及掩模）是测试套件主要耗时 | `f_qrcode/src/QrGolden_test.cj:47-100`；`QrGoldenVectors_test.cj:66-384` | 各 TestCase 耗时占比 | 用 unittest 计时/分段计时输出单 TestCase 耗时，重复 3 轮取中位数 |
| 9 | 若启用 local mode（需 `--experimental --enable-local-mode`）对测试辅助构建的临时字符串/数组峰值无收益且不适用于 dynamic 模块 | `f_qrcode/src/QrGolden_test.cj:49-62`；`f_qrcode/src/QrEncoding_test.cj:139,158,193` | 启用前后峰值 RSS/分配量；dynamic 模块可行性 | 独立分支实验开启开关，`getAllocatedLocalObjectSize()` + 峰值 RSS 对照；无数据前不改造（本模块 `output-type = "dynamic"`，§9.1 不适用） |

## 文件覆盖

> 与 `{workdir}/files/f_qrcode.txt` 一一对应，**一行都不能少**；漏文件即本轮未完成。

| # | 文件 | 类型 | 已读 | 说明 |
| --- | --- | --- | --- | --- |
| 1 | `f_qrcode/README.md` | .md | ✅ | 全读；与实现大体一致，示例代码签名已核对可编译；命中发现 #2/#4/#5；`warnings()` 承诺同 §1 部分 |
| 2 | `f_qrcode/README_en.md` | .md | ✅ | 全读；与 README.md 章节/参数/示例逐节对齐（无同步缺失）；同 #4/#5 问题 |
| 3 | `f_qrcode/doc/spec/add-f-qrcode/design.md` | .md | ✅ | 全读；架构/关键决策与当前实现基本一致；`segno/rmqrcode` 交叉校验表述见 #1 |
| 4 | `f_qrcode/doc/spec/add-f-qrcode/proposal.md` | .md | ✅ | 全读；范围/能力/影响与实现一致；黄金验收锚点见 #1 |
| 5 | `f_qrcode/doc/spec/add-f-qrcode/specs/qr-encoding/spec.md` | .md | ✅ | 全读；逐 Scenario 对照实现/测试：自动掩模最优、表锚点、ECI 头位等无测试（#3）；参考黄金表述见 #1 |
| 6 | `f_qrcode/doc/spec/add-f-qrcode/specs/qr-svg-rendering/spec.md` | .md | ✅ | 全读；渲染验收场景对照：sunCode 校验/严格模式、部分样式选项无测试（#3）；warnings() 同 §1 部分 |
| 7 | `f_qrcode/doc/spec/add-f-qrcode/specs/qr-symbol-model/spec.md` | .md | ✅ | 全读；模型/异常/确定性验收对照，`warnings()` 空断言缺失见 #3 |
| 8 | `f_qrcode/doc/spec/add-f-qrcode/tasks.md` | .md | ✅ | 全读；勾选项与测试实际对照：3.2/3.7/7.1/7.2/7.9 等无对应用例（#3） |
| 9 | `f_qrcode/docs/技术文档.md` | .md | ✅ | 全读；文件规划/`bitLength`/默认值/provider 漂移见 #6；Logo 重叠/告警契约同 §1 部分 |
| 10 | `f_qrcode/docs/需求文档.md` | .md | ✅ | 全读；FR 与实现对账：GS1 转义见 #2，FR-13 示例见 #5，容量查询/间隙/UnknownColor/provider/版本头见 #6 |
| 11 | `f_qrcode/src/QrBase_test.cj` | .cj | ✅ | 全读；13 个 `@TestCase`；恒真/重复断言见 #3；表/掩模/版本校验锚点已核对 |
| 12 | `f_qrcode/src/QrCode.cj` | .cj | ✅ | 已全读；见发现 `warnings()`/可变引用/死方法 |
| 13 | `f_qrcode/src/QrCore.cj` | .cj | ✅ | 已全读；GF/RS/BCH/位缓冲核对，RS 生成器重复构造列入优化方案 |
| 14 | `f_qrcode/src/QrEncoder.cj` | .cj | ✅ | 已全读；发现 §2/§3/§4 及优化管线重复 |
| 15 | `f_qrcode/src/QrEncoding_test.cj` | .cj | ✅ | 全读；9 个 `@TestCase`；GS1/ECI/boostEcc/编码覆盖缺口见 #2/#3；只读 `toArray` 见优化方案 |
| 16 | `f_qrcode/src/QrError.cj` | .cj | ✅ | 已全读；错误枚举与异常语义一致 |
| 17 | `f_qrcode/src/QrGoldenVectors_test.cj` | .cj | ✅ | 全读；319 条黄金向量（Model 2 1–40×4、模式/强制掩模、Micro、rMQR、SA/mixed 常量）；自证矛盾见 #1 |
| 18 | `f_qrcode/src/QrGolden_test.cj` | .cj | ✅ | 全读；2 个 `@TestCase` 执行器；黄金来源/仅指纹断言见 #1；逐行拼串/`toArray` 见优化方案 |
| 19 | `f_qrcode/src/QrMatrix.cj` | .cj | ✅ | 已全读；边界校验与 `toLines` 低效模式 |
| 20 | `f_qrcode/src/QrMatrixState.cj` | .cj | ✅ | 已全读；功能图案绘制与矩阵拷贝 |
| 21 | `f_qrcode/src/QrMicroEncoder.cj` | .cj | ✅ | 已全读；发现补位 8 bit bug |
| 22 | `f_qrcode/src/QrModel2Encoder.cj` | .cj | ✅ | 已全读；发现补位 8 bit bug、惩罚热点候选 |
| 23 | `f_qrcode/src/QrOptimizer.cj` | .cj | ✅ | 已全读；发现重复/死函数、非 UTF-8 字节成本、DP 分配 |
| 24 | `f_qrcode/src/QrRender_test.cj` | .cj | ✅ | 全读；8 个 `@TestCase`；未用 import 见 #7，固定 `/tmp` 写入与缺 sunCode/样式校验用例见 #3 |
| 25 | `f_qrcode/src/QrRenderer.cj` | .cj | ✅ | 已全读；发现死分支、Logo 重叠、颜色校验、冗余 toString |
| 26 | `f_qrcode/src/QrRmqrEncoder.cj` | .cj | ✅ | 已全读；格式/放置/掩模对照文档，未见硬错误 |
| 27 | `f_qrcode/src/QrSegment.cj` | .cj | ✅ | 已全读；发现 `encoding` 只写不读字段 |
| 28 | `f_qrcode/src/QrStyle.cj` | .cj | ✅ | 已全读；发现样式校验漏项、Logo 校验、Base64 低效 |
| 29 | `f_qrcode/src/QrTables.cj` | .cj | ✅ | 已全读；校验了 Micro/rMQR 分块与数据位一致性，发现只写字段 |
| 30 | `f_qrcode/src/QrTypes.cj` | .cj | ✅ | 已全读；发现 `QrStructuredAppendInfo` 可变字段 |
| 31 | `f_qrcode/src/QrWarning.cj` | .cj | ✅ | 已全读；告警结构体与 kind 定义完整 |
| 32 | `f_qrcode/src/f_qrcode.cj` | .cj | ✅ | 全读；仅包声明与模块文档；`规划中的职责边界` 措辞过期见 #6；无代码/无导入 |

合计：`.cj` 22 个 / `.md` 10 个 / 共 32 个，全部读完。

## 覆盖自检

> 全部维度都必须出现，命中 0 条也要写理由。

| 维度 | 命中 | 未命中时的说明 |
| --- | --- | --- |
| 正确性 / 设计 / 语言特性 / 可读性 / 安全性 | 11 | 合并两轮命中：补位/结构化追加计数/parity/Micro 自动版本/warnings 契约/颜色校验/Logo 重叠/大输入物化/可变引用泄漏（9）+ GS1 `%` 转义缺失/文档语义漂移（2）；其余路径逐函数核对 |
| §1 死代码 | 2 | 已逐符号搜引用：`rawMatrix`/`rawFunctionFlags`/`withWarnings`/`qrHeuristicSegments`/`encoding`/`QrMicroSpec.version,size`/`margin`/`fallback`、`QrRender_test.cj` 未使用 import `SvgBitmap`；恒假分支 1 条单列轻微；仅测试引用的非 public 符号不判死代码；对外可达 public 不判 |
| §2 重复逻辑 | 1 | 已两两比对 `qrHeuristicSegments` 与 `qrHeuristicSegmentsFor`（语义重复）、三处 `allDigits/allAlnum` 扫描；测试 helper 不同输出不合并、文档成对副本属要求 |
| §3 空实现 | 1 | `QrCode.warnings()` 恒空且 `withWarnings` 未接线；无 TODO/空函数体，`catch` 均有重抛或有意回退 |
| §4 栈溢出 | 0 | 全模块无递归（DP 回溯、放置、渲染均为显式循环），无自引用结构递归与大栈帧局部数组 |
| §5 OOM | 1 | 编码入口未做容量上限预检即物化 6 个 O(n) 数组 + rune 数组，`QrMatrix` 尺寸无上限（已量化）；测试/渲染容器均有界 |
| §6.1 热点瓶颈 | 0 | 未提供 bench/profile 数据，热点结论不成立，仅列入优化可行性与待验证假设 |
| §6.2 大粒度锁 | 0 | 模块内无锁、无 `synchronized`、无并发容器，无临界区 |
| §6.3 并发串行 | 0 | 无 `spawn`/线程池/异步任务提交 |
| §6.4 低效算法 | 0 | 已检查 DP/RS/掩模/渲染循环，写入优化方案/待验证假设；无 profile 证据不把“循环多/复杂度高”定为缺陷 |
| §7 降堆内存方案 | 1 | 复用矩阵/数组/位缓冲方案 1 条（无基线，不进 tasks） |
| §8 降 CPU 方案 | 5 | RS 生成多项式缓存、惩罚/掩模去检查复用、encode 管线去重复、字符串/拷贝低效模式（4）+ 测试辅助 O(n²) 拼串与只读 `toArray`（1）（均无基线） |
| §9 local mode 可行性 | 0 | `output-type = "dynamic"`，§9.1 executable 约定不适用；无峰值内存对照，仅列待验证假设 |
| §11 现有代码的 BUG（存量） | 0 | 相对 `sts/1.3.x` 本模块为整模块新增（blame：`35a494aa4`/`ba6a376f5`/`59e86ff22`），无存量代码可比 |
| §12 并发安全与锁粒度 | 1 | 无内部共享可变状态写入（全局表 `let` 只读）；命中 `QrCode` 对外泄漏内部可变容器/`QrStructuredAppendInfo` 可变字段，共享时存在数据竞争；无锁粒度问题 |
| §13 文档一致性 | 4 | 命中 FR-1.7 承诺与实现不符、README 公开 API 缺口、FR-13 示例缺口、草案文档与实现漂移；`QrCode.warnings()` 同 §3/§14 |
| §14 功能完备性与 README 覆盖 | 6 | 命中 `warnings()` 样式告警未回填、Logo 重叠校验/收缩未实现、frame/logo 无效颜色校验缺失、GS1 转义未实现、README 公开 API 未文档化、README 示例覆盖不足 |
| 文件覆盖（§13 等） | 32/32 | 两轮清单 `f_qrcode.part1.txt`(16) + `f_qrcode.part2.txt`(16) = `files/f_qrcode.txt`(32) 全部逐文件读完 |

## 模块统计

| 严重程度 | 数量 |
| --- | --- |
| 严重 | 1 |
| 一般 | 12 |
| 轻微 | 9 |
| 优化方案（堆内存 / CPU） | 1 / 5 |

存量缺陷 0 条（模块相对 `sts/1.3.x` 全部为本次新增）；是否纳入修复由用户决定（本报告仅只读审查，未改源码、未跑构建）。

## 总评

`f_qrcode` 整体结构清晰：GF(256)/Reed-Solomon/BCH/标准数据表、分段优化、Model 2/Micro/rMQR 编码、基于 `f_svg` 的渲染与样式校验职责拆分合理，纯计算路径无锁、无内部共享写入，无递归/栈溢出，编码与渲染黄金向量、演示样例、测试与文档成对维护整体完成度较高。

**阻塞项（严重 1）**：Model 2 / Micro 的字节对齐补位在已对齐时多补 8 个 0 位，产生非标准 `0x00` 填充码字并使 `0xEC/0x11` 填充错位；该行为与参考库 `segno` 的 `write_padding_bits` 同源，因此现有 319 条由 segno 生成的黄金向量全部通过但无法证明符合 ISO，需要按 ISO/IEC 18004 §7.4.10 修正并重建/补充独立白盒断言与黄金向量（修正后预期原先对齐用例会变化）。

**应排期的一般问题（12）**集中在：结构化追加（片数估算漏每片段头、Kanji/Hanzi parity 编码错）、Micro 自动版本跳过 M1 与错误 kind、`QrCode.warnings()` 恒空/`withWarnings` 未接线、样式校验漏检 frame/logo 颜色与 Logo 与功能图案重叠保护未实现、编码入口缺少输入容量前置上限（OOM 面）、`QrCode` 泄漏内部可变容器破坏不可变/线程安全承诺、黄金向量缺少可复现生成脚本与独立口径、GS1 `%` 转义缺失、多项已承诺测试缺口（sunCode 校验、boostEcc、ECI 16/24 位等）、README 公开 API 文档缺口。

**轻微问题（9）**为死代码/未使用 import/恒假分支、重复启发式与非 UTF-8 DP 字节成本偏差、rMQR 角部图案形状归属、超大 logo.ratio 圆形渲染边界、README 示例覆盖与草案文档漂移。

性能方面因未提供任何基准/profile 数据，仅给出可执行的优化可行性方案（堆 1 / CPU 5）与待验证假设（9 条），未写成结论；建议后续先补 `cjprof`/`cjpm bench -O2` 基线再排期 RS 缓存、掩模热循环与管线去重复。存量缺陷 0 条。
