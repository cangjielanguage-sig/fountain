# Tasks

## 1. 补位修正与黄金向量基础设施（f_qrcode-1 / f_qrcode-10）

- [x] 1.1 新增随仓生成脚本 `f_qrcode/tools/gen_golden_vectors.py`（记录 `segno`/`rmqrcode` 版本与输入清单哈希，脚本内对 `segno.encoder.write_padding_bits` 应用 `(8 - length % 8) % 8` 补丁）；运行脚本可重建 `f_qrcode/src/QrGoldenVectors_test.cj`，文件头部包含脚本路径、运行命令与参考库版本，`git diff --stat` 确认仅该测试数据文件变化
- [x] 1.2 在 `QrBase_test.cj` / `QrEncoding_test.cj` 新增白盒位流 Red 用例：终止符后已对齐（如 8/16/24 bit 整字节）不再追加 8 个 `0`、未对齐按 `(8 - len % 8) % 8` 补齐、首/次填充码字严格为 `0xEC`/`0x11` 且填满容量、无 `0x00` 码字；确认旧实现用例失败（Red）
- [x] 1.3 修改 `QrModel2Encoder.cj` 与 `QrMicroEncoder.cj`（M2/M4）补位公式与填充码字生成，验证 1.2 白盒用例转绿且终止符/容量边界断言通过
- [x] 1.4 用 1.1 脚本重建黄金向量（覆盖 Model 2 全版本/模式/纠错、Micro M1–M4、rMQR 32×M/H 与结构追加），在 `QrGolden_test.cj` 增加代表样例（v1-M、v10-M 已对齐、Micro M2-L、rMQR R7x43）完整矩阵行与首处差异输出；验证 `cd f_qrcode && cjpm test -i` 全部黄金用例通过

## 2. 结构化追加片数估算与 parity 编码（f_qrcode-2 / f_qrcode-3）

- [x] 2.1 新增 Red 用例：31 字节 ASCII + `version=1, L, mode=byte` 应切为 3 片（2 片时首片超容量）、16 片边界与超 16 片抛 `DataTooLong`、Kanji/Hanzi 内容下三符号 `parity` 等于按 Shift_JIS/GB2312 字节 XOR；确认旧实现失败
- [x] 2.2 重写 `QrEncoder.encodeStructured` 片数选择：对候选版本（显式固定，否则 v=1..40 升序）与候选片数 2..16 按均分规则构造每片 `QrSegment` + `QrStructuredAppendInfo`，用 `qrModel2SegmentsBits([seg], version, Some(sa))` 逐片校验容量与字符计数，取最小可行版本/片数；验证 2.1 片数用例通过
- [x] 2.3 修正 parity 计算：`splitMode == Kanji` 用 `qrEncodeCharset(content, QrCharset.ShiftJis)`、`Hanzi` 用 `Gb2312`、其余用 `options.encoding`；验证 2.1 parity 用例与既有结构化追加黄金用例通过

## 3. Micro QR 自动版本与错误分类（f_qrcode-4）

- [x] 3.1 新增 Red 用例：`family=MicroQr, version=None, ecc=M` 且短 Numeric 内容应选 `Micro(1)` 且 `ecc() == None`；`ecc=H` 在自动与显式 `Micro(2)` 下抛 `QrException(kind: Unsupported)`；容量不足时抛 `DataTooLong`；确认旧实现失败
- [x] 3.2 修改 `qrSelectMicroVersion`：自动从 `v=1` 起遍历，M1 仅在全部段为 Numeric 且容量可行时入选并忽略 L/M/Q；入口先拒绝 `ecc == H` 为 `Unsupported`；验证 3.1 用例与 Micro 黄金用例通过

## 4. GS1/FNC1 行为边界澄清（f_qrcode-11）

- [x] 4.1 新增用例：`gs1 = true` 且内容含 `%` 时仅插入 FNC1 第一位置段、`%` 按名确认未做自动转义（编码成功且与显式 `fnc1FirstPosition() + alphanumeric` 段矩阵一致）；确认通过
- [x] 4.2 删除需求文档 FR-1.7、技术文档与 README 中“自动对 `%` 按标准转义”的承诺，改为说明调用方自行转义（如 Alphanumeric 字面 `%` 写作 `%%`）；用 `grep -rn "自动转义" f_qrcode` 确认仅剩边界说明与测试名

## 5. 结果对象只读、防御性拷贝与 `warnings()` 契约（f_qrcode-5 / f_qrcode-9）

- [x] 5.1 将 `QrStructuredAppendInfo` 字段改为 `public let`，`QrCode` 构造与 `segments()`/`warnings()` 返回防御性副本，删除未接线的 `withWarnings` 及未使用的内部 `rawMatrix`/`rawFunctionFlags`；新增用例验证修改返回数组不影响再次取值、字段只读（编译验证），并确认既有矩阵 `toLines()` 不变
- [x] 5.2 明确 `warnings()` 契约用例：编码器产出的 `QrCode.warnings()` 恒为空数组，样式告警只由 `QrStyleValidator.validate` 返回；同步需求/技术文档与 spec 描述，验证 `grep -rn "withWarnings" f_qrcode` 无残留

## 6. 输入规模上限与矩阵尺寸上限（f_qrcode-8）

- [x] 6.1 新增内部上限预检（单符号 `encode`：UTF-8 字节 > 11812 或 runes > 7089、按显式模式更紧上限；`encodeBytes` > 2953 字节；`encodeStructured` > 113424 字节或按 splitMode 上限；`QrMatrix` 边长 1..177），在分配 rune/DP 数组前拒绝并抛 `DataTooLong`/`InvalidArgument`；补正反例边界用例（7089 位数字成功、7090 失败、2953 字节成功、2954 失败、超大输入快速失败不 OOM）
- [x] 6.2 验证 `QrMatrix(0, 10)` / `QrMatrix(178, 10)` / `QrMatrix(10, 178)` 抛 `QrException(kind: InvalidArgument)`，并确认全部既有编码与黄金用例回归通过

## 7. 样式颜色校验与 Logo 重叠保护（f_qrcode-6 / f_qrcode-7）

- [x] 7.1 扩充 `QrStyleValidator.validate`：校验 `QrFrame.background`/`borderColor`/`foreground` 与 `QrLogo.background` 非法颜色（去重记入 `InvalidColor`），`logo.ratio <= 0` 时跳过全部 Logo 告警；补用例验证各字段非法颜色与 `ratio <= 0` 无告警
- [x] 7.2 新增包内 Logo 重叠计算 helper（模块坐标，返回有效清空/Logo 尺寸与 overlap 标记），新增 `QrStyleWarningKind.LogoOverlapsFunctionPattern` 与固定告警顺序；`QrRenderer` 清模块/绘制与 `logoBox` 共用该 helper，重叠时收缩、无法容纳则跳过 Drawing；补用例（Model 2 v1、Micro M1、rMQR、Model 2 v1 收缩、strict 抛 `StyleUnsafe`），并验证功能图案不被清除
- [x] 7.3 同步 `QrStyleWarningKind.toString`、README/需求/技术文档中的枚举清单与 BREAKING 说明；验证 `QrRender_test.cj` 告警顺序用例更新后通过

## 8. 测试缺口补齐与测试卫生（f_qrcode-12）

- [x] 8.1 补齐编码类用例：`boostEcc` 可提升等级与容量不足保持、ECI 8/16/24 位头位流、ISO-8859-1 编码与不可编码字符 `InvalidCharacter`、`QrEncodeOptions.structuredAppend` 单符号入口、自动掩模最优性（8 候选惩罚分与选择一致、平局取小）、表锚点（`R7x43` 总码字 13、`R17x139` M 数据位 1216）；验证全部通过
- [x] 8.2 补齐渲染类用例：`QrStyle.sunCode()` 默认 `validate` 无告警且非法配置 strict 抛 `StyleUnsafe`、`alignmentShape`/`timingShape`/区域配色/`moduleInset` 渲染、`saveSvg` 写失败抛 `RenderError`；验证全部通过
- [x] 8.3 清理测试卫生：删除恒真断言（如 `Iso8859_1 == Iso8859_1`）与重复 `mask()` 断言，临时文件改用唯一路径并在用例结束删除；验证 `cd f_qrcode && cjpm test -i` 全绿且工作区无残留临时文件

## 9. 文档同步与回归（f_qrcode-13）

- [x] 9.1 `f_qrcode/README.md` 与 `README_en.md` 成对补齐公开 API 文档（`QrEncodeOptions` 全字段表、`QrSegment` 工厂与 `bitLength` 语义、`QrVersion` 便捷构造、`QrStyle.circular`/`moduleInset`/字段、`QrMatrix`、`QrStructuredAppendInfo`、`QrTextEncoding`、`QrStyleValidator.contrastRatio`、含新成员的 `QrStyleWarningKind`）及行为边界（GS1 不自动转义、`warnings()` 契约、Logo 重叠收缩、输入上限、sunCode 非标准可扫描、BREAKING）；逐项核对 README 中符号存在实现
- [x] 9.2 同步 `f_qrcode/docs/需求文档.md`、`docs/技术文档.md` 与 `doc/spec/add-f-qrcode/` 对应描述；按需重生成受影响的 `docs/samples/`；验证 `git diff --stat` 仅含预期文档/样例
- [x] 9.3 全量回归：`cd f_qrcode && cjpm test -i` 全绿且 `f_qrcode` 无新增编译警告，`openspec validate --specs --strict` 通过；确认 `f_qrcode/cjpm.toml` 与根登记未受影响

## Workflow follow-up

- 执行 `opsx:verify` 对实现与 spec/tasks 做映射校验，清零 CRITICAL。
- 执行 `opsx:archive` 归档 `fix-f-qrcode-review`，并把最终四件套同步到 `f_qrcode/doc/spec/fix-f-qrcode-review/`。
- 按仓库发布流程推送分支与（如需要）打 tag。
