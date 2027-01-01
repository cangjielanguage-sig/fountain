# Spec Delta: f-font/ttf

## Purpose

定义 `f_font` 对 TrueType 字体字节流的解析契约：从内存字节重建可查询的字体对象，提供字符到字形映射、简单与复合字形轮廓、字体度量与字距，并在损坏或超限输入下给出稳定错误语义。

## ADDED Requirements

### Requirement: 从内存字节解析 TrueType 字体
系统 SHALL 从调用方注入的字节数组解析 TrueType 字体，不访问文件系统、不依赖平台路径；解析结果可重复查询且确定。缺少必需表、魔数非法、表目录截断 MUST 抛出 `FontException(InvalidFont)`；CFF/OTF、`.ttc` 集合、WOFF/WOFF2 MUST 抛出 `FontException(Unsupported)`。

#### Scenario: 解析合法字体
- **WHEN** 调用方传入合法 TrueType 字节（含 `head`、`hhea`、`maxp`、`hmtx`、`loca`、`glyf`、`cmap`）
- **THEN** 解析成功并返回可查询的字体对象，单位数 `unitsPerEm` 与字形总数来自字体表

#### Scenario: 非字体数据
- **WHEN** 传入空数组、随机字节或魔数非法的数据
- **THEN** 抛出 `FontException(InvalidFont)`，不崩溃、不越界访问

#### Scenario: 不支持的字形容器
- **WHEN** 传入 CFF/OTF、`.ttc`（`ttcf`）或 WOFF（`wOFF`）字节
- **THEN** 抛出 `FontException(Unsupported)`，消息说明不支持的容器类型

#### Scenario: 不读取文件系统
- **WHEN** 仅在内存中调用解析、查询与栅格化 API
- **THEN** 全程不触发任何文件系统读取

### Requirement: 字符到字形映射（cmap 4 与 12）
系统 SHALL 支持 `cmap` 格式 4 与格式 12 的字符到字形索引映射，并优先选择 Unicode 子表；未映射的码点 MUST 返回缺失（不返回任意有效字形）；无可用子表 MUST 在解析时报错 `FontException(Unsupported)`。

#### Scenario: 格式 4 映射
- **WHEN** 字体 `cmap` 仅有格式 4 且同一段内包含连续与跳跃的码点
- **THEN** 每个已映射码点返回预期字形索引，未映射码点返回缺失

#### Scenario: 格式 12 映射
- **WHEN** 字体 `cmap` 含格式 12 且存在超 BMP 码点（如 U+1F600）
- **THEN** 映射到对应字形索引，边界码点（段首/段尾）结果正确

#### Scenario: 选择 Unicode 子表
- **WHEN** 字体同时包含符号子表与 Unicode 子表
- **THEN** 选择 Unicode 子表进行映射

#### Scenario: 无可用子表
- **WHEN** `cmap` 只含不支持的格式
- **THEN** 解析抛出 `FontException(Unsupported)`

### Requirement: 简单与复合字形轮廓
系统 SHALL 把字形索引解析为轮廓：简单字形按轮廓端点还原直线点与二次贝塞尔离线点；复合字形 MUST 应用组件偏移、缩放与 2x2 变换，递归深度超过上限 MUST 报错；空字形（无轮廓，如空格）MUST 返回空轮廓而不是错误。

#### Scenario: 简单字形轮廓
- **WHEN** 查询一个含直线段与二次曲线点的简单字形
- **THEN** 返回按轮廓分组的点序列（坐标、是否在曲线上）与按字体单位计算的边界框

#### Scenario: 复合字形
- **WHEN** 查询引用其他字形并带偏移或缩放变换的复合字形
- **THEN** 返回组件变换后的合并轮廓，与手工展开的坐标一致

#### Scenario: 复合字形循环引用
- **WHEN** 字形通过多层嵌套或循环引用超过限定深度
- **THEN** 抛出 `FontException(InvalidFont)`，不无限递归

#### Scenario: 空字形
- **WHEN** 查询空格字形或程序性空字形（轮廓长度为 0）
- **THEN** 返回空轮廓，不抛错

### Requirement: 字体度量与水平前进宽度
系统 SHALL 提供字体单位下的度量：`unitsPerEm`、上升/下降/行间距、每字形水平前进宽度、字形数量、可选 x 高度与大小写高度（缺失 `OS/2` 时返回 `None`）。越界字形索引 MUST 被拒绝并抛出 `FontException(InvalidFont)`。

#### Scenario: 缩放前度量
- **WHEN** 查询字体的 `unitsPerEm`、上升/下降与字形前进宽度
- **THEN** 返回字体表中的原始字体单位值，前进宽度按 `hmtx`（含尾部单值复用规则）给出

#### Scenario: 缺少 OS/2 表
- **WHEN** 字体没有 `OS/2` 表
- **THEN** x 高度与大小写高度返回缺失，其他度量正常可用

#### Scenario: 越界字形索引
- **WHEN** 用负数或大于等于字形总数的索引查询轮廓或前进宽度
- **THEN** 抛出 `FontException(InvalidFont)`

### Requirement: 字距调整（kern 格式 0）
系统 SHALL 在字体含 `kern` 格式 0 子表时提供成对字形字距调整值（字体单位，带正负号）；不存在的字对 MUST 返回 0；`kern` 表缺失或格式不支持时 MUST 返回 0 而不报错。

#### Scenario: 存在的字对
- **WHEN** 查询 `kern` 表中登记的相邻字形对
- **THEN** 返回表中带符号的字距值

#### Scenario: 不存在的字对或缺少 kern 表
- **WHEN** 查询未登记的字对，或字体根本没有 `kern` 表
- **THEN** 返回 0，不影响整形与布局继续执行

### Requirement: 解析安全上限与稳定错误语义
系统 SHALL 通过 `FontLimits` 在解析或查询前检查资源上限（字体字节数、字形数、单字形点数、复合递归深度、`cmap` 段数、`kern` 字对数）；超限 MUST 抛出 `FontException(SizeLimit)`；所有结构读取 MUST 先做边界检查，不得越界或崩溃；错误类型可由 `FontErrorKind` 判别且消息可读。

#### Scenario: 超限拒绝
- **WHEN** 字体声明的字形数、单字形点数、`kern` 字对数、`cmap` 段数或输入字节数超过 `FontLimits` 对应上限
- **THEN** 抛出 `FontException(SizeLimit)`，不进行大块内存分配

#### Scenario: 截断表数据
- **WHEN** 任意表的数据被截断或偏移指向字体字节之外
- **THEN** 抛出 `FontException(InvalidFont)` 或 `FontException(SizeLimit)`，不崩溃

#### Scenario: 错误可判别
- **WHEN** 捕获解析或查询抛出的异常
- **THEN** 可读取 `kind`（`InvalidFont` / `Unsupported` / `SizeLimit` / `InvalidArgument`）与可读消息
