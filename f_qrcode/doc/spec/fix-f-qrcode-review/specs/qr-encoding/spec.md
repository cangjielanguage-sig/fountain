# qr-encoding

## MODIFIED Requirements

### Requirement: QR Code Model 2 全版本编码

系统 SHALL 支持 ISO/IEC 18004 QR Code Model 2 版本 1–40（21×21 至 177×177）、纠错等级 L/M/Q/H，以及 Numeric、Alphanumeric、Byte、Kanji、Hanzi 模式；编码管线 SHALL 包含模式/字符计数指示符、终止符（至多 4 bit）、仅当数据位流未落在码字边界时补 0 至字节对齐（补位数 `(8 - len % 8) % 8`）、`0xEC`/`0x11` 交替填充至数据容量、按版本/纠错分块、GF(256) `0x11D` Reed-Solomon 纠错、数据块与纠错块交织、余数位、功能图案、Z 字形放置、格式信息（BCH(15,5) + `0x5412`，两份）与版本信息（版本 ≥ 7，18 bit BCH(18,6)）。

#### Scenario: 黄金矩阵覆盖

- **WHEN** 对覆盖版本 1、2、7、10、27、40 与 L/M/Q/H 及四种基本模式的输入分别编码
- **THEN** 生成的矩阵与按 ISO 修正补位口径的独立参考黄金向量逐位一致，且 `mask()` 与参考实现相同

#### Scenario: 已对齐数据位流的补位

- **WHEN** 数据位流加终止符后恰为 8 bit 的整数倍（例如 Model 2 版本 10、Numeric 6 位数字：模式 4 + 计数 12 + 数据 20 + 终止符 4 = 40 bit）
- **THEN** 不再追加 8 个 `0` 位，填充码字从 `0xEC`、`0x11` 交替开始填满数据容量，不出现额外的 `0x00` 码字

#### Scenario: 指定版本容量不足

- **WHEN** 指定 `version = Model2(1)`、`ecc = H` 编码超过 7 字节的数据
- **THEN** 抛 `QrException` 且 `kind == DataTooLong`

#### Scenario: 自动版本选择

- **WHEN** 不指定版本编码 200 bit 数据、纠错 M
- **THEN** 选出的版本是容量满足条件的最小版本，且 `capacityBits(version, M) >= 数据位数 + 终止符`

### Requirement: ECI、FNC1 与结构化追加

系统 SHALL 支持 ECI（8/16/24 bit 赋值号）、FNC1 第一/第二位置与 Structured Append（头 `0011` + 4 bit 序号 + 4 bit 总数减一 + 8 bit parity）；`encodeStructured` SHALL 以精确分片容量选择最少可行片数（2–16），`parity` 为实际编码数据字节的按位异或；`gs1 = true` 仅写入 FNC1 第一位置指示符，不自动转义 `%`；超过 16 片抛 `DataTooLong`。

#### Scenario: ECI 头

- **WHEN** 设置 `eci = Some(26)` 并编码 UTF-8 文本
- **THEN** 位流以 ECI 头（模式 `0111` + 8 bit 赋值号 26）开始，矩阵与参考实现一致，`eci()` 返回 `Some(26)`

#### Scenario: ECI 长赋值号

- **WHEN** 设置 `eci = Some(200)` 或 `Some(100000)` 编码
- **THEN** 位流分别以模式 `0111` + 16 bit / 24 bit ECI 赋值号编码（含 `10` / `110` 前缀），长度与 ISO/IEC 18004 一致

#### Scenario: 结构化追加拆分

- **WHEN** 对超长文本调用 `encodeStructured` 且需要 3 个符号
- **THEN** 返回 3 个 `QrCode`，每个 `structuredAppend()` 返回 `total == 3`、序号依次为 0/1/2、三个符号的 `parity` 相同且等于全部数据字节异或

#### Scenario: 结构化追加容量边界

- **WHEN** 指定 `version = Model2(1)`、`ecc = L`、`mode = Byte` 编码 31 个 ASCII 字节
- **THEN** 选择 3 个符号（每片头部与分片数据均不超过 152 bit 容量），不得误报 `DataTooLong`；每片 `structuredAppend().total == 3`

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

- **WHEN** 在 M1 上请求 Byte 模式或在 M2 上请求纠错 Q
- **THEN** 抛出对应的 `QrException`：不支持的模式/版本组合为 `Unsupported`，Micro 不支持的纠错等级 H 为 `Unsupported`，合法组合但容量超出为 `DataTooLong`

#### Scenario: Micro 自动版本选择

- **WHEN** `family = MicroQr`、未指定版本、Numeric 内容 `"12345"`（默认 `ecc = M`）
- **THEN** 自动选择 `Micro(1)`（11×11、`ecc() == None`）；当 `ecc = H` 时抛 `QrException(kind: Unsupported)`

#### Scenario: Micro 自动掩模

- **WHEN** 未指定掩模编码 Micro 符号
- **THEN** `mask()` 为 0–3 中按 Micro 评分规则最优者，格式信息按 Micro 表写入
