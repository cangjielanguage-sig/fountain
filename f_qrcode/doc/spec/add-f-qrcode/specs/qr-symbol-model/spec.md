# qr-symbol-model

## ADDED Requirements

### Requirement: 统一的符号家族与版本模型

系统 SHALL 提供 `QrFamily`（`QrModel2`、`MicroQr`、`Rmqr`）、`QrVersion`（`Model2(Int64)`、`Micro(Int64)`、`Rmqr(Int64, Int64)`）与 `QrEccLevel`（`L`、`M`、`Q`、`H`）；版本合法性 SHALL 在编码与容量查询入口校验：Model 2 版本 1–40、Micro 版本 1–4、rMQR 仅接受 ISO/IEC 23941 的 32 个有效高×宽组合，非法版本抛 `QrException(kind: InvalidVersion)`。

#### Scenario: 合法版本构造

- **WHEN** 调用方构造 `QrVersion.Model2(1)`、`QrVersion.Micro(4)`、`QrVersion.Rmqr(7, 43)`
- **THEN** 三个值均可表示并通过合法性检查，`toString` 分别输出可读名称

#### Scenario: 非法版本拒绝

- **WHEN** 构造 `QrVersion.Model2(0)`、`QrVersion.Model2(41)`、`QrVersion.Micro(5)` 或 `QrVersion.Rmqr(14, 55)`
- **THEN** 编码入口抛 `QrException` 且 `kind == InvalidVersion`

### Requirement: 模块矩阵模型

系统 SHALL 提供 `QrMatrix` 表示不含静区的模块矩阵，支持 `width()`、`height()`、`get(x, y)`（`true` 表示深色）、`set(x, y, dark)`、`withQuietZone(modules)`（返回新矩阵，不修改原对象）与 `toLines()`（`#` 表示深色、`.` 表示浅色）。

#### Scenario: 读取与越界

- **WHEN** 矩阵尺寸为 21×21，写入 `(0, 0) = true`、`(20, 20) = false`
- **THEN** `get(0, 0)` 返回 `true`、`get(20, 20)` 返回 `false`；越界坐标抛 `QrException(kind: InvalidArgument)`

#### Scenario: 静区复制不修改原矩阵

- **WHEN** 对 21×21 矩阵调用 `withQuietZone(4)`
- **THEN** 返回 29×29 矩阵，四周 4 圈为浅色，内部 21×21 与原矩阵逐位相同，原矩阵仍为 21×21

#### Scenario: ASCII 导出

- **WHEN** 对已知矩阵调用 `toLines()`
- **THEN** 返回 `height()` 行字符串，每行长度等于 `width()`，深色为 `#`、浅色为 `.`

### Requirement: 符号结果对象

系统 SHALL 提供 `QrCode` 结果对象，至少暴露 `family()`、`version()`、`ecc()`、`mask()`、`width()`、`height()`、`quietZone()`、`moduleAt(x, y)`、`isFunctionModule(x, y)`、`matrix()`、`segments()`、`eci()`、`structuredAppend()` 与 `warnings()`；M1 的 `ecc()` SHALL 返回 `None`，其余符号返回对应 `QrEccLevel`。

#### Scenario: 元数据一致

- **WHEN** 编码 `"HELLO WORLD"` 为 Model 2 版本 1、纠错 Q
- **THEN** `family() == QrModel2`、`version() == Model2(1)`、`ecc() == Some(Q)`、`width() == 21`、`height() == 21`、`quietZone() == 4`

#### Scenario: 功能模块标记

- **WHEN** 编码任意 Model 2 符号并查询定位图案区域与数据区坐标
- **THEN** 定位图案中心 `(3, 3)` 的 `isFunctionModule` 为 `true`，未占用的数据坐标为 `false`；Micro/rMQR 的定位、时序、对齐与格式信息区域同样标记为功能模块

### Requirement: 容量与支持模式查询

系统 SHALL 提供 `QrEncoder.capacityBits(version, ecc)` 返回该版本/纠错等级可用的数据位数（不含终止符与填充），并 SHALL 提供 `QrEncoder.supportedModes(version, ecc)` 返回该组合允许的编码模式；对非法版本/纠错组合 SHALL 抛 `QrException(kind: Unsupported)` 或 `InvalidVersion`。

#### Scenario: 容量锚点

- **WHEN** 查询 `capacityBits(Model2(1), L)`、`capacityBits(Model2(40), L)`、`capacityBits(Micro(1), None)`、`capacityBits(Rmqr(7, 43), M)`
- **THEN** 分别返回 152、23648、20、48

#### Scenario: 模式支持矩阵

- **WHEN** 查询 `supportedModes(Micro(1), None)` 与 `supportedModes(Model2(1), M)`
- **THEN** 前者只包含 `Numeric`；后者包含 `Numeric`、`Alphanumeric`、`Byte`、`Kanji` 及扩展模式（ECI/FNC1/Structured Append/Hanzi）

### Requirement: 统一异常语义

系统 SHALL 提供 `QrException <: BaseException` 与 `QrErrorKind`（至少含 `InvalidArgument`、`DataTooLong`、`InvalidCharacter`、`Unsupported`、`InvalidVersion`、`InvalidMask`、`EncodingError`、`RenderError`、`StyleUnsafe`），并在所有非法输入路径抛出带准确 kind 的 `QrException`，不得静默返回空结果。

#### Scenario: 非法输入分类

- **WHEN** 以空字符串编码、指定掩模 9 编码 Model 2、在 Micro M1 上使用 Byte 模式
- **THEN** 分别抛 `QrException`，`kind` 为 `InvalidArgument`、`InvalidMask`、`Unsupported`

### Requirement: 确定性与不可变结果

系统 SHALL 保证同一输入与同一选项的重复编码结果相同（矩阵逐位一致、`mask()` 相同、`segments()` 等价）；渲染 SHALL 不修改 `QrCode` 或其矩阵。

#### Scenario: 重复编码一致

- **WHEN** 对相同内容与选项连续调用两次 `QrEncoder.encode`
- **THEN** 两次结果的 `toLines()` 相同、`mask()` 相同、`version()` 相同

#### Scenario: 渲染不修改符号

- **WHEN** 对 `QrCode` 调用 `toSvg`、`toPng` 前后比较 `matrix().toLines()`
- **THEN** 矩阵内容与元数据保持不变
