# Design

## Context

见 `proposal.md` 的 Why 与 `docs/review/2026-12-19/f_qrcode.md`（问题编号 `f_qrcode-1` ~ `f_qrcode-13`）。`f_qrcode` 为 `fountain::f_qrcode` 单包动态模块，当前实现与测试均集中在 `f_qrcode/src/`。现有行为、约束与命令入口见 `f_qrcode/docs/技术文档.md` 与 `f_qrcode/doc/spec/add-f-qrcode/`；本变更修改 `qr-encoding`、`qr-symbol-model`、`qr-svg-rendering` 三个既有 capability 的规格（见 `specs/`）。

本设计只覆盖审查 `todo.md` 中的严重 + 一般共 13 条；9 条轻微项、6 条无基线优化方案与 9 条待验证假设不在本次范围内。

## Goals / Non-Goals

**Goals**

1. 修复标准符合性阻塞项：字节对齐时不再多补 8 bit，不与 `segno` 的非标准补位行为绑定。
2. 修复结构化追加（精确片数、逐片容量、parity 编码）、Micro 自动版本/错误分类、输入规模防 OOM 与结果对象只读/防御性拷贝。
3. 补齐样式校验（frame/logo 颜色、`ratio <= 0`）与 Logo 功能图案重叠保护（收缩/跳过 + 告警 + strict）。
4. 让黄金向量可复现、可审计、可区分差异；补齐测试缺口；README 中英补齐公开 API 文档。
5. 保持现有 API 名称与调用方式（除 proposal 列出的 **BREAKING** 项），保持编码/渲染确定性。

**Non-Goals**

- 不修复 9 条轻微项（死代码清理、未用 import、恒假分支、重复启发式合并、非 UTF-8 DP 成本、rMQR 角部形状归属、超大 `logo.ratio` 射线边界、README 示例覆盖缺口、草案文档漂移）——待用户决定是否另开变更。
- 不做性能优化 6 条与性能假设验证（无 `cjpm bench -O2` / `cjprof` 基线）。
- 不实现自动 GS1 `%` 转义（选择澄清文档与契约边界，见 Decisions）。
- 不新增公开 API（不引入 `QrRenderResult` 等新类型）；不重命名既有类型/方法。
- 不走 Formatter/重构整模块；只改本变更涉及的路径与测试/文档。

## Decisions

### D1 — 补位规则以 ISO/IEC 18004 §7.4.10 为准，不再镜像 segno

- 依据：ISO 规定仅当码字边界未对齐时补 0。参考库 `segno` 的 `write_padding_bits` 使用 `8 - (length % 8)`，在已对齐时多加 8 bit；现有实现沿用该公式，导致非标准 `0x00` 填充码字。
- 决策：`QrModel2Encoder.qrEncodeModel2` 与 `QrMicroEncoder.qrEncodeMicro`（M2/M4）改为 `padBits = (8 - (buffer.size() % 8)) % 8`；终止符后断言 `buffer.size() <= capacity`；`padCount = capacity/8 - buffer.size()/8` 必须 ≥0（已满容量时为 0）；不再生成 `0x00` 码字。
- 备选：保留 segno 行为只改文档——拒绝，违反标准且无法通过唯一白盒/独立解码校验。
- 迁移：受影响的是终止符后恰为 8 bit 倍数的输入；其矩阵会变化（仍为合法 ISO 符号）。黄金向量按修正口径重建。

### D2 — 黄金向量生成脚本随仓库提交，参考库打 ISO 补丁

- 新增 `f_qrcode/tools/gen_golden_vectors.py`（或 `doc/tools/`，最终随实现确定位置；需可重复运行并写出 `QrGoldenVectors_test.cj` 与生成元数据注释）：
  - 使用 `segno`（QR/Micro）与 `rmqrcode`（rMQR）；在脚本内对 `segno.encoder.write_padding_bits` 应用 `(8 - length % 8) % 8` 补丁后再生成，确保参考结果符合 ISO 补位规则。
  - 生成文件首部注释生成脚本路径、运行命令、参考库版本（`segno.__version__` / `rmqrcode` 元数据或 commit/来源）、输入清单哈希；生成流程记录本仓库 `f_qrcode` 当前实现不参与生成（禁止自证）。
- 测试侧：保留 319+ 条 FNV 指纹批量比对（用于速度），另对代表样例（v1-M、v10-M 已对齐、Micro M2-L、rMQR R7x43）存储完整矩阵行并输出首处差异；新增白盒位流测试（终止符、`(8-len%8)%8` 补位、首/次填充码字、RS 分块交织），并覆盖 36/40/48 bit 等对齐边界。
- 备选：只把生成脚本放过程目录——拒绝，审查要求可复现与来源可审计。参考库版本不可用时在脚本注释写明获取方式，不静默换库。

### D3 — 结构化追加：候选片数精确校验 + 按实际段编码计算 parity

- 拆分策略：单符号可容纳时仍返回单符号（无 SA）；否则按现有规则确定 `splitMode`（显式 `options.mode`，或全数字→Numeric、全字母数字→Alphanumeric、否则 Byte；Kanji/Hanzi 需显式指定）。
- 片数选择：对候选版本（显式指定则固定该版本；否则 v=1..40 升序遍历）与候选片数 `count=2..16` 升序遍历：
  1. 按现有均分规则（前 `extra` 片多 1 个 rune）切分，构造每片实际段与 `QrStructuredAppendInfo(index, total=count, parity)`；
  2. 用 `qrModel2SegmentsBits([seg], version, Some(sa))` 计算每片实际位数（含 SA 头 20 bit + 模式/计数头 + Hanzi 子集 4 bit + 数据位）；
  3. 全部片位数 ≤ `capacityBits(version, ecc)` 且字符计数不越界时才入选；取「最小可行版本 → 最小可行片数」；显式版本下无可行 count 再按需报 `DataTooLong`（>16 片）。
  - 31 字节 ASCII（V1-L Byte）案例：count=2 时首片 16 字节（20+12+128=160>152）不可行，count=3（11/10/10 字节）可行。
- parity：`splitMode == Kanji` 用 `qrEncodeCharset(content, ShiftJis)`，`Hanzi` 用 `Gb2312`，其余用 `options.encoding`；对全部字节 XOR。与分片实际使用的编码一致。
- 边界：`encodeStructured` 过短或只需 1 片时保持既有语义（返回单符号）；显式/自动版本超过 16 片抛 `DataTooLong`。

### D4 — Micro QR 自动版本与错误分类

- 进入 `qrSelectMicroVersion` 前先校验 `ecc`：Micro 家族仅允许 L/M/Q；`ecc == H` 一律抛 `QrException(kind: Unsupported)`（包括 `version = None`）。
- `version = None` 时按 `v = 1..4` 升序：
  - `v == 1`：仅当所有段为 Numeric 且 `qrMicroSegmentsBits` 能放入 M1 时入选（M1 无纠错等级，`qrMicroLevel(1, None)`，`QrCode.ecc() == None`，忽略传入的 L/M/Q）；
  - `v == 2..4`：按 `(v, ecc)` 匹配合法等级（M2 L/M、M3 L/M、M4 L/M/Q）检查段模式与容量。
- 错误优先级：版本越界 `InvalidVersion` → Micro 不支持的纠错等级 H 或模式/版本不支持 `Unsupported` → 容量不足 `DataTooLong`。显式 `Micro(1)` 忽略 L/M/Q，但仍拒绝 H（与自动一致）。
- 备选：给 `QrEncodeOptions.ecc` 增加 `?QrEccLevel` 以表达“无纠错”——破坏兼容且影响所有家族；不采用，保持 M1 由版本显式或自动 Numeric 选中。

### D5 — 结果对象只读与防御性拷贝、`warnings()` 契约

- `QrStructuredAppendInfo` 字段改为 `public let`（构造参数保持具名 `index!/total!/parity!`）；调用方不可再写字段（**BREAKING**）。
- `QrCode` 构造时拷贝传入的 `segments`/`warnings` 数组；`segments()` 与 `warnings()` 每次返回新数组拷贝（`QrSegment` 自身字段均为 `public let`；数组元素对象不可变）；`matrix()` 保持拷贝；`structuredAppend()` 返回内部只读对象（字段 let 后共享安全）。
- `QrCode.warnings()` 契约收窄为「编码/构造期告警」的防御性副本；当前编码器不产生告警，故返回空数组。样式告警统一由 `QrStyleValidator.validate(code, options)` 返回（`strict` 仍使 `toSvg`/`toPng` 抛 `StyleUnsafe`）；删除内部未使用的 `withWarnings` 与 `rawMatrix`/`rawFunctionFlags`（仅删未使用内部/死代码，不改变公开 API；如涉及公开 API 则只删非 public 方法）。
- 同步需求/技术文档/spec/README，不再宣称渲染会隐式回填 `code.warnings()`。

### D6 — 输入规模上限（防 OOM）

- 新增内部预检函数（包内），在 `QrEncoder.encode(content)` / `encodeStructured` 最前、任何 `qrRuneArray`/DP 数组分配之前：
  - 单符号 `encode`：`content.size`（UTF-8 字节）> 11812 → 直接 `DataTooLong`（覆盖 Numeric 7089 位、Alnum 4296、Byte 2953 字节最坏 2× 编码膨胀、Kanji/Hanzi 1817 字符上限的安全上界）；若显式 `mode`，先按该模式更紧上限拦截（Numeric > 7089、Alphanumeric > 4296、Byte：Utf8 > 2953 否则 > 5906、Kanji/Hanzi > 5451 UTF-8 字节）。随后构建 rune 数组，若 `runes.size > 7089` → `DataTooLong`，再进入 DP/版本选择。
  - `encodeBytes`：`data.size > 2953` → `DataTooLong`。
  - `encodeStructured`：`content.size > 113424`（16 × 7089）→ `DataTooLong`；构建 runes 后按 `splitMode` 上限（Numeric > 16×7089，Alnum > 16×4296，Byte 编码字节 > 16×2953，Kanji/Hanzi > 16×1817）快速拒绝。
  - `QrMatrix(width, height)`：要求 `1 <= width <= 177`、`1 <= height <= 177`（覆盖 Model 2 V40 与 rMQR 最大宽度），否则抛 `InvalidArgument`；乘积在 Int64 下不会溢出（31329 上限）。
- 常量集中定义（如 `QrLimits`），不改变 `capacityBits` 语义。`encodeSegments` 不做 rune 预检（调用方已物化分段），仅做版本/容量校验。

### D7 — 样式颜色校验补全与 Logo 重叠保护

- 颜色校验：`QrStyleValidator.validate` 新增检查 `QrFrame.background`/`QrFrame.borderColor`/`QrFrame.foreground` 与 `QrLogo.background` 的可选值（每个 `Some` 都需通过 `SvgColor.tryParse`）；非法记入 `InvalidColor`，不重复计数（同一 kind 只产生一条告警）。`logo.ratio <= 0` 视为不启用 Logo，跳过全部 Logo 相关告警（含 `InvalidLogo`、`LargeLogo`、`LowEccForLogo`、`LogoOverlapsFunctionPattern`，也不校验 `href`）。
- 告警固定顺序：`SmallQuietZone` → `InvalidColor`/`LowContrast`（按现有逻辑）→ `InvalidLogo` → `LargeLogo` → `LowEccForLogo` → `LogoOverlapsFunctionPattern` → `NonStandardModuleCoverage` → `UnsupportedShape`（模块/形状校验产生的 `UnsupportedShape` 追加在后）。
- Logo 与功能图案重叠：新增包内 helper 在**模块坐标**计算（与 `moduleSize`/`margin` 无关，validator 与 renderer 共用同一结果，避免不一致）：
  1. 符号中心 `(cx, cy) = (w/2, h/2)`；请求 logo 边长模块 `logoSize = ratio * min(w,h)`，清空边长 `clearSize = logoSize + 2*padding`，`clearHalf = clearSize/2`；
  2. 枚举矩阵中所有功能模块（`code.isFunctionModule(x,y)`），对每个格 `[x,x+1)×[y,y+1)` 计算到中心点在 x/y 轴上的间隔距离 `dx`/`dy`（中心在格区间内时为 0），该格允许的最大半边长 `allowed = max(dx, dy)`；取所有功能模块的最小 `allowed` 得 `maxClearHalf`；
  3. 若 `clearHalf > maxClearHalf`：`LogoOverlapsFunctionPattern` 告警；渲染时收缩 `clearHalf = max(0, maxClearHalf)`（留 1e-6 余量避免边界接触），`logoSize = max(0, 2*clearHalf - 2*padding)`；若 `logoSize <= 1e-6` 则跳过 Logo（不绘制背景板/图片）；
  4. 收缩后 `clearSize`/`logoSize` 同时用于清模块与绘制；功能模块永不被清除或覆盖；
  5. 圆形辐射太阳码布局（`layout = Circular` 或 `style.circular`）不绘制功能模块单元格、射线从 Logo 清空区外接圆外起画，不做重叠检查/收缩/告警（保持现有辐射行为与用例）。
  - Micro QR M1 中心位于 7×7 定位图案内，`maxClearHalf < padding + 最小 logo` → 自动跳过 Logo 并告警；`strict=true` 抛 `StyleUnsafe`。Model 2 v1 ratio=0.2 若清空区触及格式/时序等则按计算收缩。
- 新增枚举成员 `QrStyleWarningKind.LogoOverlapsFunctionPattern`；同步 `toString` 与 README/需求/技术文档/spec（**BREAKING**：下游穷举匹配需补分支）。

### D8 — GS1/FNC1 不自动转义

- `options.gs1 = true` 继续只在段首插入 FNC1 第一位置指示符，`%` 按普通 Alphanumeric 值 38 编码；不改 `QrSegment`/分组优化转义逻辑（自动转义需推断调用方意图且容易双重转义）。
- 删除需求 FR-1.7 与面向用户文档中的“对 `%` 自动转义”承诺，改为明确说明调用方按 ISO/IEC 18004 自行转义（例如 Alphanumeric 字面 `%` 编码为 `%%`）；补充测试：`gs1=true` + 含 `%` 内容时编码正常且不受库自动改写，文档/README 有边界说明。

### D9 — 测试缺口与文档对齐

- 新增/补齐用例（对应 `f_qrcode-12`/`13`）：`sunCode()` 默认 `validate` 无告警 + 非法配置 strict 抛 `StyleUnsafe`；`boostEcc` 在可用容量下提升等级、不可用时保持；ECI 8/16/24 bit 头位（检查 `qrWriteModel2BitStream` 位串）；ISO-8859-1 编码与不可编码字符 `InvalidCharacter`；`QrEncodeOptions.structuredAppend` 单符号入口；自动掩模最优性（8 候选惩罚分与选择一致，平局取小）；表锚点 `R7x43` 总码字 13 与 `R17x139` M 数据位 1216（通过 `QR_RMQR_SPECS`/`QrTables` 内部访问）；`alignmentShape`/`timingShape`/区域颜色/`moduleInset` 渲染；`warnings()` 空契约；`saveSvg` 写失败 → `RenderError`；GS1 `%` 行为；Logo 重叠/颜色校验/strict；输入上限快速拒绝。
- 清理测试卫生：删除 `Iso8859_1 == Iso8859_1` 恒真断言与重复 `mask()` 断言；临时文件使用测试专属唯一路径（含进程/随机后缀或临时目录）并在用例结束删除；黄金失败信息输出差异。
- README 中英同步补齐公开 API 速查：`QrEncodeOptions` 全字段表、`QrSegment` 工厂与 `bitLength` 语义（仅数据位）、`QrVersion.v/m/rmqr`、`QrStyle.circular`/`moduleInset`/字段表、`QrMatrix`、`QrStructuredAppendInfo`、`QrTextEncoding`、`QrStyleValidator.contrastRatio`、`QrStyleWarningKind` 全量含新成员；示例与行为边界（GS1 不自动转义、warnings 契约、sunCode 非标准可扫描）。

## Risks / Trade-offs

- [补位修正导致既有对齐输入的矩阵/黄金向量全部变化] → 按 D1/D2 重建向量与完整矩阵代表样例；在实现前先写白盒 Red 用例确认旧实现失败；通道仍可解码（终止符后填充不承载语义），但不再与旧版逐字节一致。
- [结构化追加切分结果与旧实现不同（旧实现某些边界误报/分片错误）] → 新增边界用例与 segno 参照对齐（单符号不拆分行为保持不变）；15 字符/片等既有黄金用例保持 3 符号同矩阵（补位修正后如有变化按新向量核对）。
- [新增枚举成员 `LogoOverlapsFunctionPattern` 导致外部穷举匹配编译失败] → 在 proposal/README 标注 BREAKING，发布说明与版本记录体现；模块仍为 1.3.x 预发布线。
- [Logo 收缩计算与 validator/renderer 不一致] → 单一 helper 在模块坐标计算并返回有效尺寸与 overlap 标志，validator 与 renderer 共用；用 Micro M1、Model 2 v1、rMQR 样例断言。
- [输入上限预检误伤合法编码] → 单符号通用上界 11812 UTF-8 字节覆盖所有合法模式（含 UTF-8 4 字节/GBK 膨胀/数字上限）并在 runes 级二次上限 7089；用边界正例（7089 位数字成功、超 1 位失败）与既有黄金向量回归验证；显式模式的更紧上限需与容量表一致。
- [已归档的 `add-f-qrcode` 规格与 doc/spec 副本可能滞后] → 实现与任务完成后通过 `opsx:archive` 合并本变更主规格，并同步 `f_qrcode/doc/spec/fix-f-qrcode-review/`；需更新 `docs/需求文档.md`、`技术文档.md` 中相关承诺（GS1、warnings、Logo 重叠、上限、只读）。
- [性能无基线] → 不在本变更承诺性能数字；受影响的 DP/校验路径只做静态复杂度控制，性能优化项仍留在报告待验证。

## Migration Plan

1. 实现（apply）按 D2 先落地生成脚本与补位 Red 用例，再逐项修 `QrEncoder`/编码器/模型/样式/测试/文档；每任务 Red→Green→Refactor 后勾选。
2. 发布影响：模块 API/行为变更见 proposal 的 BREAKING 标注；无数据迁移（无持久化格式）。旧用户若依赖对齐输入矩阵或可写 `QrStructuredAppendInfo`，需按 README 新版说明调整。
3. 回滚策略：本变更集中在 `f_qrcode/` 模块，可按 `git revert` 对应提交回滚；规格通过 OpenSpec 归档同步。

## Open Questions

无（范围与 13 条修复口径均已确定；轻微项与优化方案的取舍由用户后续决定）。
