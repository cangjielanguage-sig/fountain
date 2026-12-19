# qr-symbol-model

## MODIFIED Requirements

### Requirement: 模块矩阵模型

系统 SHALL 提供 `QrMatrix` 表示不含静区的模块矩阵，支持 `width()`、`height()`、`get(x, y)`（`true` 表示深色）、`set(x, y, dark)`、`withQuietZone(modules)`（返回新矩阵，不修改原对象）与 `toLines()`（`#` 表示深色、`.` 表示浅色）；构造 SHALL 限制宽高在 1–177 且校验乘积不溢出，非法尺寸抛 `QrException(kind: InvalidArgument)`。

#### Scenario: 读取与越界

- **WHEN** 矩阵尺寸为 21×21，写入 `(0, 0) = true`、`(20, 20) = false`
- **THEN** `get(0, 0)` 返回 `true`、`get(20, 20)` 返回 `false`；越界坐标抛 `QrException(kind: InvalidArgument)`

#### Scenario: 静区复制不修改原矩阵

- **WHEN** 对 21×21 矩阵调用 `withQuietZone(4)`
- **THEN** 返回 29×29 矩阵，四周 4 圈为浅色，内部 21×21 与原矩阵逐位相同，原矩阵仍为 21×21

#### Scenario: ASCII 导出

- **WHEN** 对已知矩阵调用 `toLines()`
- **THEN** 返回 `height()` 行字符串，每行长度等于 `width()`，深色为 `#`、浅色为 `.`

#### Scenario: 矩阵尺寸上限

- **WHEN** 构造 `QrMatrix(178, 1)`、`QrMatrix(0, 1)` 或 `QrMatrix(177, 177)`
- **THEN** 前两者抛 `QrException(kind: InvalidArgument)`，后者成功构造

### Requirement: 符号结果对象

系统 SHALL 提供 `QrCode` 结果对象，至少暴露 `family()`、`version()`、`ecc()`、`mask()`、`width()`、`height()`、`quietZone()`、`moduleAt(x, y)`、`isFunctionModule(x, y)`、`matrix()`、`segments()`、`eci()`、`structuredAppend()` 与 `warnings()`；M1 的 `ecc()` SHALL 返回 `None`，其余返回对应 `QrEccLevel`；`warnings()` SHALL 返回编码/构造期告警副本（当前为空数组），样式告警以 `QrStyleValidator.validate(code, options)` 为准；`segments()` 与 `warnings()` SHALL 返回防御性拷贝，`structuredAppend()` 返回只读信息对象。

#### Scenario: 元数据一致

- **WHEN** 编码 `"HELLO WORLD"` 为 Model 2 版本 1、纠错 Q
- **THEN** `family() == QrModel2`、`version() == Model2(1)`、`ecc() == Some(Q)`、`width() == 21`、`height() == 21`、`quietZone() == 4`

#### Scenario: 功能模块标记

- **WHEN** 编码任意 Model 2 符号并查询定位图案区域与数据区坐标
- **THEN** 定位图案中心 `(3, 3)` 的 `isFunctionModule` 为 `true`，未占用的数据坐标为 `false`；Micro/rMQR 的定位、时序、对齐与格式信息区域同样标记为功能模块

#### Scenario: warnings 与样式校验契约

- **WHEN** 使用合规样式编码并调用 `code.warnings()` 与 `QrStyleValidator.validate(code, options)`，再使用低对比度等不合规样式调用 `strict = false` 的 `validate` 与 `toSvg`
- **THEN** 合规时两者均为空；不合规时 `validate` 返回对应告警而 `code.warnings()` 保持空且对象/矩阵不被渲染隐式修改

### Requirement: 确定性与不可变结果

系统 SHALL 保证同一输入与同一选项的重复编码结果相同（矩阵逐位一致、`mask()` 相同、`segments()` 等价）；渲染 SHALL 不修改 `QrCode` 或其矩阵；`QrStructuredAppendInfo` 的 `index`/`total`/`parity` SHALL 只读，修改 `segments()` 或 `warnings()` 返回的数组不得影响 `QrCode` 内部状态，共享只读查询/渲染不存在数据竞争。

#### Scenario: 重复编码一致

- **WHEN** 对相同内容与选项连续调用两次 `QrEncoder.encode`
- **THEN** 两次结果的 `toLines()` 相同、`mask()` 相同、`version()` 相同

#### Scenario: 渲染不修改符号

- **WHEN** 对 `QrCode` 调用 `toSvg`、`toPng` 前后比较 `matrix().toLines()`
- **THEN** 矩阵内容与元数据保持不变

#### Scenario: 返回容器与结构化追加信息只读

- **WHEN** 调用方修改 `segments()` 或 `warnings()` 返回的数组元素后再次读取，并读取 `structuredAppend()` 的字段
- **THEN** `QrCode` 内部数据保持不变；`QrStructuredAppendInfo` 字段不可重新赋值（编译器拒绝），多线程共享 `QrCode` 渲染/查询结果一致

## ADDED Requirements

### Requirement: 编码输入规模上限

系统 SHALL 在编码入口进行容量相关分配前按符号家族与模式校验输入规模上限，超限 SHALL 抛 `QrException(kind: DataTooLong)`；`QrMatrix` 与内存分配 SHALL 受尺寸上限保护，不得因超长输入或不可信尺寸先全量物化导致 OOM。

#### Scenario: 超长文本快速拒绝

- **WHEN** 调用 `QrEncoder.encode` 传入超过模型上限的文本（如超过 7089 个 Numeric 字符或超过 2953 字节的 Byte 输入），或 `encodeBytes` 传入超过 2953 字节，或 `encodeStructured` 传入超过 16 个符号总容量的内容
- **THEN** 在构造完整分段/动态规划数组前即抛 `QrException(kind: DataTooLong)`，不分配与输入长度成比例的超大数组

#### Scenario: 输入上限边界

- **WHEN** 传入恰好达到 Model 2 版本 40、纠错 L 字符容量的 Numeric 内容（7089 位数字）和超过 1 位的输入
- **THEN** 前者编码成功（自动选择版本 40），后者抛 `QrException(kind: DataTooLong)`
