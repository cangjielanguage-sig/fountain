# qr-encoding

## ADDED Requirements

### Requirement: QR Code Model 2 全版本编码

系统 SHALL 支持 ISO/IEC 18004 QR Code Model 2 版本 1–40（21×21 至 177×177）、纠错等级 L/M/Q/H，以及 Numeric、Alphanumeric、Byte、Kanji 模式；编码管线 SHALL 包含模式/字符计数指示符、终止符（至多 4 bit）、仅当数据位流未落在码字边界时补 0 至字节对齐（补位数 `(8 - len % 8) % 8`）、`0xEC`/`0x11` 交替填充、按版本/纠错分块、GF(256) `0x11D` Reed-Solomon 纠错、数据块与纠错块交织、余数位、定位/分隔/时序/对齐/暗模块、数据 Z 字形放置、格式信息（BCH(15,5) + `0x5412`，两份）与版本信息（版本 ≥ 7，18 bit BCH(18,6)）。

#### Scenario: 黄金矩阵覆盖

- **WHEN** 对覆盖版本 1、2、7、10、27、40 与 L/M/Q/H 及四种基本模式的输入分别编码
- **THEN** 生成的矩阵与参考黄金向量逐位一致，且 `mask()` 与参考实现相同

#### Scenario: 已对齐数据位流的补位

- **WHEN** 数据位流加终止符后恰为 8 bit 的整数倍（例如 Model 2 版本 10、Numeric 6 位数字：模式 4 + 计数 12 + 数据 20 + 终止符 4 = 40 bit，或 Micro M4-L Numeric `"1234"`：3 + 6 + 14 + 9 = 32 bit）
- **THEN** 不再追加 8 个 `0` 位，填充码字从 `0xEC`、`0x11` 交替开始填满数据容量，不出现额外的 `0x00` 填充码字

#### Scenario: 指定版本容量不足

- **WHEN** 指定 `version = Model2(1)`、`ecc = H` 编码超过 7 字节的数据
- **THEN** 抛 `QrException` 且 `kind == DataTooLong`

#### Scenario: 自动版本选择

- **WHEN** 不指定版本编码 200 bit 数据、纠错 M
- **THEN** 选出的版本是容量满足条件的最小版本，且 `capacityBits(version, M) >= 数据位数 + 终止符`

### Requirement: 掩模评分与强制掩模

系统 SHALL 实现 Model 2 的 8 种掩模（0–7）与 4 项惩罚评分规则（N1 连续同色、N2 2×2 同色块、N3 类定位图案、N4 深色比例），未指定掩模时选择惩罚总分最小者（平局取较小掩模号），指定掩模时 SHALL 使用指定值并写入对应格式信息。

#### Scenario: 自动掩模最优

- **WHEN** 对同一输入遍历 8 种强制掩模并分别计算惩罚分
- **THEN** 自动选择的掩模号对应最小惩罚分（若有并列则为其中最小掩模号）

#### Scenario: 强制掩模生效

- **WHEN** 指定 `mask = 5` 编码
- **THEN** `mask()` 返回 5，格式信息与数据区掩模均按模式 5 生成，且结果可被参考实现识别为同一矩阵

#### Scenario: 非法掩模

- **WHEN** 在 Model 2 上指定 `mask = 8` 或 `mask = -1`
- **THEN** 抛 `QrException(kind: InvalidMask)`

### Requirement: 分段、自动优化与字符集

系统 SHALL 支持 `QrSegment` 的 Numeric、Alphanumeric、Byte、Kanji、Hanzi、ECI、FNC1 第一/第二位置段，并 SHALL 在 `optimizeSegments = true` 时通过动态规划选择总位数最少的混合分段；Byte 模式默认 UTF-8、可选 ISO-8859-1；Kanji 按 Shift_JIS 双字节区间编码；Hanzi 按 GB2312 双字节区间编码（模式指示符 `1101`）；非法字符 SHALL 抛 `QrException(kind: InvalidCharacter)`。

#### Scenario: 混合内容自动分段

- **WHEN** 编码 `"ABC1234567890def"`（字母数字 + 数字 + 小写字母）
- **THEN** 生成的段序列按 Numeric/Alphanumeric/Byte 混合编码，总位数不大于任何单模式编码；显式分段的矩阵与参考实现一致

#### Scenario: 手动分段与非法字符

- **WHEN** 调用 `QrSegment.numeric("12a")` 或编码含字母的 Numeric 段
- **THEN** 抛 `QrException(kind: InvalidCharacter)`

#### Scenario: Kanji 与 Hanzi

- **WHEN** 分别以 Kanji 编码 `"点茗"`、以 Hanzi 编码常见 GB2312 汉字
- **THEN** 字符计数指示符、13 bit 数据位与模式指示符符合标准，黄金矩阵与参考实现一致

### Requirement: ECI、FNC1 与结构化追加

系统 SHALL 支持 ECI（8/16/24 bit 赋值号编码）、FNC1 第一位置（GS1）与第二位置（AIM，带 8 bit 应用指示符）以及 Structured Append（头 `0011` + 4 bit 序号 + 4 bit 总数减一 + 8 bit parity）；`QrEncoder.encodeStructured` SHALL 自动把内容拆为 2–16 个符号（单符号可容纳时不拆分），`encodeStructured` SHALL 按每片实际 SA 头 + 模式/字符计数头 + 分片数据精确校验容量选择最少可行片数（2–16），parity 为实际编码数据字节的按位异或（Kanji 用 Shift_JIS、Hanzi 用 GB2312、其余按 `encoding`）；`gs1 = true` 仅写入 FNC1 第一位置指示符，不自动转义 `%`；超过 16 片 SHALL 抛 `QrException(kind: DataTooLong)`。

#### Scenario: ECI 头

- **WHEN** 设置 `eci = Some(26)` 并编码 UTF-8 文本
- **THEN** 位流以 ECI 头（模式 `0111` + 8 bit 赋值号 26）开始，矩阵与参考实现一致，`eci()` 返回 `Some(26)`

#### Scenario: 结构化追加拆分

- **WHEN** 对超长文本调用 `encodeStructured` 且需要 3 个符号
- **THEN** 返回 3 个 `QrCode`，每个 `structuredAppend()` 返回 `total == 3`、序号依次为 0/1/2、三个符号的 `parity` 相同且等于全部数据字节异或

#### Scenario: 结构化追加容量边界

- **WHEN** 指定 `version = Model2(1)`、`ecc = L`、`mode = Byte` 编码 31 个 ASCII 字节
- **THEN** 选择 3 个符号（每片 SA 头 + 模式/计数头 + 分片数据均不超过 152 bit 容量），不得误报 `DataTooLong`

#### Scenario: Kanji 与 Hanzi 的 parity

- **WHEN** `encodeStructured` 以 Kanji（Shift_JIS）或 Hanzi（GB2312）模式编码日文/中文内容
- **THEN** 每个符号的 `structuredAppend().parity` 等于总内容按对应字符集编码字节的按位异或，而非 UTF-8 字节异或

#### Scenario: GS1 字面百分号不自动转义

- **WHEN** 设置 `gs1 = true` 并编码含 `%` 的内容
- **THEN** 仅插入 FNC1 第一位置模式指示符，段内 `%` 按普通 Alphanumeric/Byte 字符编码；文档明确调用方需按 ISO/IEC 18004 自行转义（如 Alphanumeric 字面 `%` 写作 `%%`）

#### Scenario: 超过 16 片

- **WHEN** 构造必须拆成 17 片的结构化追加请求
- **THEN** 抛 `QrException(kind: DataTooLong)`

### Requirement: Micro QR Code 全版本编码

系统 SHALL 支持 ISO/IEC 18004 Micro QR Code M1–M4，遵守各版本的合法模式与纠错限制（M1 无纠错等级；M2/M3 仅 L/M；M4 为 L/M/Q），实现 Micro 专用模式指示符、字符计数宽度、终止符（3/5/7/9 bit）、单定位图案、时序图案、15 位格式信息与 4 种掩模评分；未指定版本时 SHALL 从 M1 起选择最小可容纳版本（M1 仅 Numeric 并忽略 L/M/Q），`ecc = H` SHALL 抛 `Unsupported`，不支持的组合或模式抛 `Unsupported`，容量不足抛 `DataTooLong`。

#### Scenario: Micro QR 全合法组合

- **WHEN** 对 M1 Numeric、M2 Numeric/Alphanumeric、M3 增加 Byte/Kanji、M4 四模式与全部合法纠错组合编码
- **THEN** 每个矩阵与参考黄金向量逐位一致，尺寸分别为 11/13/15/17 模块，`quietZone() == 2`

#### Scenario: 非法组合拒绝

- **WHEN** 在 M1 上请求 Byte 模式、在 M2 上请求纠错 Q，或在自动/显式版本下请求纠错 H
- **THEN** 抛 `QrException(kind: Unsupported)`；合法组合但容量超出抛 `DataTooLong`

#### Scenario: Micro 自动版本选择

- **WHEN** `family = MicroQr`、未指定版本、Numeric 内容 `"12345"`（默认 `ecc = M`）
- **THEN** 自动选择 `Micro(1)`（11×11、`ecc() == None`）；当 `ecc = H` 时抛 `QrException(kind: Unsupported)`

#### Scenario: Micro 自动掩模

- **WHEN** 未指定掩模编码 Micro 符号
- **THEN** `mask()` 为 0–3 中按 Micro 评分规则最优者，格式信息按 Micro 表写入

### Requirement: rMQR Code 全版本编码

系统 SHALL 支持 ISO/IEC 23941:2022 rMQR 的 32 个有效尺寸版本与 M/H 纠错等级以及 Numeric/Alphanumeric/Byte/Kanji 模式，实现主定位图案（左上 7×7）、副定位图案（右下 5×5）、角部定位图案、对齐图案（按宽度表）、水平/垂直时序图案、18 位格式信息两份（不同掩模）、单掩模 `mask(x, y) = (y / 2 + x / 3) % 2 == 0`、按版本表分块与 Reed-Solomon 纠错、从右下双列折返的数据放置与余数位；`quietZone()` SHALL 为 2。

#### Scenario: rMQR 全尺寸黄金矩阵

- **WHEN** 遍历 32 个版本 × M/H（含各模式代表输入）编码
- **THEN** 每个矩阵的宽高、功能图案位置、18 位格式信息与数据位均与参考黄金向量逐位一致

#### Scenario: rMQR 非法输入

- **WHEN** 构造 `Rmqr(14, 55)` 或请求 rMQR 的纠错等级 L/Q 或 ECI 模式
- **THEN** 抛 `QrException`，`kind` 分别为 `InvalidVersion` 与 `Unsupported`

#### Scenario: rMQR 容量锚点

- **WHEN** 查询 `capacityBits(Rmqr(7, 43), M)` 与 `capacityBits(Rmqr(17, 139), H)`
- **THEN** 分别返回 48 与 608

### Requirement: 标准数据表与纠错数学正确性

系统 SHALL 在模块内集中定义 Model 2 容量/分块/对齐坐标表、Micro 表、rMQR 32 版本表与 rMQR Reed-Solomon 生成多项式表，以及 GF(256) 运算与 BCH 计算；所有表项 SHALL 由单元测试核对，不得在运行时依赖外部二维码库或网络。

#### Scenario: 表锚点核对

- **WHEN** 运行表测试
- **THEN** 校验 Model 2 容量表（40×4）、分块表覆盖全部版本/纠错、对齐坐标表版本 2–40、Micro 4 版本参数、rMQR 32 版本 × 2 纠错参数，以及 V1-L=152、V40-L=23648、R7x43 总码字 13、R17x139 M 数据位 1216 等锚点

#### Scenario: 数学向量

- **WHEN** 运行 GF(256)/Reed-Solomon/BCH 测试
- **THEN** 已知多项式乘法、RS 纠错码字与标准 BCH 格式/版本信息向量全部匹配，8 种掩模惩罚函数在示例矩阵上的得分与标准一致
