# Proposal

## Why

`f_qrcode` 的 2026-12-19 模块审查（`docs/review/2026-12-19/f_qrcode.md`，`reviews/202612191540_f_qrcode/todo.md`）发现 **1 条严重** 与 **12 条一般** 缺陷：字节对齐时多补 8 个 `0` 位产生非标准 `0x00` 填充码字并与参考库 `segno` 同源（黄金向量因此无法暴露）；结构化追加片数估算与 Kanji/Hanzi parity 错误；Micro QR 自动版本跳过 M1 且错误类型不符；`QrCode.warnings()` 恒空、样式校验漏检颜色与 Logo 重叠保护；编码入口缺少输入上限（OOM 面）；`QrCode` 暴露可变引用；黄金向量缺少可复现来源与独立校验；测试/README 覆盖缺口。这些问题在标准符合性、数据正确性、可扫描安全、内存边界与 API 契约上均需在后续实现前先形成可评审的修复规格与任务。

## What Changes

- **编码正确性（f_qrcode-1/2/3/4/11）**：
  - Model 2 / Micro QR 在数据位流已按字节对齐时不再追加 8 个 `0` 位：补位长度改为 `(8 - len % 8) % 8`；填充码字严格为 `0xEC`/`0x11` 交替并填满数据容量，不产生额外 `0x00` 码字；补充已对齐/未对齐边界的白盒位流断言，并按修正口径重建黄金向量。
  - 结构化追加按候选片数 2–16 精确计算每片的 SA 头（20 bit）+ 模式/字符计数头 + 分片数据位并逐片校验容量，选择最少可行片数；Kanji/Hanzi 的 parity 按实际段编码（Shift_JIS/GB2312）而非 `options.encoding` 计算。
  - Micro QR 自动版本选择从 M1 起，M1 仅在 Numeric 可行时选用并忽略 L/M/Q；`ecc = H` 属于 Micro 不支持的纠错等级时抛 `Unsupported`，容量不足才抛 `DataTooLong`。
  - **GS1/FNC1 边界澄清**：`gs1 = true` 仅插入 FNC1 第一位置模式指示符，不做 `%` 自动转义；文档/需求中删除“自动按标准转义”的承诺，明确调用方需按 ISO/IEC 18004 自行处理（如 Alphanumeric 字面 `%` 写作 `%%`），补充对应行为用例。
- **结果对象与内存上限（f_qrcode-5/8/9）**：
  - 明确 `QrCode.warnings()` 契约：仅返回编码/构造期告警的防御性副本（当前确定性为空）；样式告警统一通过 `QrStyleValidator.validate(code, options)` 获取，`strict` 路径保持不变；删除未接线内部的 `withWarnings`，同步需求/技术文档/spec。
  - `QrStructuredAppendInfo` 字段改为只读（`public let`），`QrCode.segments()` / `warnings()` 返回防御性拷贝、`matrix()` 保持拷贝，保证共享读取无数据竞争；**BREAKING**：调用方不能再修改 `index/total/parity`。
  - 编码入口（`encode` / `encodeBytes` / `encodeSegments` / `encodeStructured`）在分配/DP 前按家族与模式做输入上限预检（超限抛 `DataTooLong`）；`QrMatrix` 增加尺寸上限（边长 ≤ 177 且乘积不溢出，非法抛 `InvalidArgument`）。
- **样式校验与 Logo 安全（f_qrcode-6/7）**：
  - 样式校验补齐 `QrFrame`（`background` / `borderColor` / `foreground`）与 `QrLogo.background` 的颜色合法性检查；`logo.ratio <= 0` 时不再产生 Logo 相关告警；告警顺序保持稳定。
  - 实现 Logo 清空区/图片区与功能图案（定位、时序、对齐、格式/版本、暗模块）的重叠检测：重叠时确定性收缩至不覆盖功能图案（无法容纳则跳过 Logo），新增 `QrStyleWarningKind.LogoOverlapsFunctionPattern` 告警，`strict = true` 抛 `StyleUnsafe`；**BREAKING**：`QrStyleWarningKind` 新增枚举成员，下游穷举匹配需补充分支。
- **黄金向量、测试与文档（f_qrcode-10/12/13）**：
  - 将黄金向量生成脚本随仓库提交（记录参考库版本、输入清单与修正后的 ISO 补位口径），重建 319+ 条向量；测试输出更具体差异（首处差异/矩阵行），补充已对齐边界、RS/掩码、自动掩模最优性与相关表锚点断言。
  - 补齐审查指出的测试缺口：`sunCode` 校验/严格模式、`boostEcc`、ECI 8/16/24 位头、ISO-8859-1/非法字符、`structuredAppend` 单符号入口、`alignmentShape`/`timingShape`/区域配色/`moduleInset`、`warnings()` 空契约、`saveSvg` 失败、GS1 `%` 行为等；删除恒真/重复断言，临时文件改唯一路径并清理。
  - README 中英补齐公开 API 文档（`QrEncodeOptions` 字段表、`QrSegment`、`QrVersion` 便捷构造、`QrStyle.circular`/`moduleInset`、`QrMatrix`、`QrStructuredAppendInfo`、`QrTextEncoding`、`contrastRatio` 等）并同步行为边界说明。
- **范围说明**：仅纳入审查 `todo.md` 的严重 + 一般（13 条：`f_qrcode-1` ~ `f_qrcode-13`，编号实际为 `f_qrcode-1` ~ `f_qrcode-13`）；9 条轻微项、6 条无基线优化方案（堆 1 / CPU 5）与 9 条待验证假设不在本变更内，待用户另行决定。

## Capabilities

### New Capabilities

（无。）

### Modified Capabilities

- `qr-encoding`: 修正 Model 2 / Micro 字节对齐补位规则、结构化追加片数估算与 parity 编码、Micro 自动版本与错误 kind、GS1/FNC1 行为边界、参考黄金向量与白盒补位验收要求。
- `qr-symbol-model`: 明确 `QrCode.warnings()` 契约与 `withWarnings` 移除方向、结果对象只读/防御性拷贝（`QrStructuredAppendInfo` 只读、`segments()`/`warnings()` 拷贝），新增加密/尺寸输入上限与 `QrMatrix` 上限要求。
- `qr-svg-rendering`: 补齐 `QrFrame`/`QrLogo` 颜色校验与 `logo.ratio <= 0` 边界、新增 Logo 与功能图案重叠检测/收缩/跳过与 `LogoOverlapsFunctionPattern` 告警、`warnings()`/`QrStyleValidator.validate` 两入口关系与严格模式行为。

## Impact

- **代码（`f_qrcode/src/`）**：`QrModel2Encoder.cj`、`QrMicroEncoder.cj`、`QrEncoder.cj`、`QrOptimizer.cj`、`QrSegment.cj`、`QrCore.cj`、`QrCode.cj`、`QrTypes.cj`、`QrStyle.cj`、`QrRenderer.cj`、`QrWarning.cj`、`QrMatrix.cj` 及对应 `*_test.cj`、`QrGoldenVectors_test.cj`。
- **新增工具/产物**：黄金向量生成脚本（随仓库，记录参考库版本与输入清单）、重建的黄金向量、新增/修正测试与样例（如需重生成 `docs/samples/`）。
- **文档**：`f_qrcode/README.md`、`README_en.md`、`docs/需求文档.md`、`docs/技术文档.md`、`f_qrcode/doc/spec/add-f-qrcode/`（行为/边界同步）；OpenSpec 主规格在归档时合并。
- **API/兼容性**：**BREAKING**：`QrStructuredAppendInfo` 字段改为只读、`QrStyleWarningKind` 新增枚举成员、`QrMatrix` 新增尺寸上限；行为变化：对齐数据位流的矩阵输出按 ISO 修正（与旧向量不同）、超限输入更早抛 `DataTooLong`；`QrCode.warnings()` 语义澄清且 `withWarnings` 移除；`gs1 = true` 不再声称自动转义 `%`。
- **非目标（待用户决定）**：轻微 9 条（死代码/未用 import/重复启发式/非 UTF-8 DP 成本/rMQR 角部样式/超大 logo.ratio 射线边界/README 示例覆盖/草案文档漂移/未用 import）、性能优化 6 条与性能待验证假设（无基线不立项）。
