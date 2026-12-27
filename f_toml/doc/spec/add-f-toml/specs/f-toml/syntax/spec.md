# Spec Delta

## Purpose

定义 `f_toml` 对 TOML v1.0.0 文档的严格解析行为：接受完整合法语法与全部值类型，拒绝非法输入，并以统一异常给出错误位置与错误分类。

## ADDED Requirements

### Requirement: 文档结构与输入编码

`f_toml` SHALL 按 TOML v1.0.0 解析 UTF-8 文档。输入 MUST 是合法 UTF-8 字节序列；文档开头至多一个 UTF-8 BOM MUST 被忽略，其余位置的非法 UTF-8 或非法控制字符 MUST 报错。LF 与 CRLF 均 MUST 作为换行接受并归一为 LF；孤立 CR MUST 报错。仅含空白、换行或注释的文档 SHALL 解析为空根表。

#### Scenario: 空文档与仅注释文档合法
- **WHEN** 输入为空串、纯空白，或只包含 `# comment` 与换行
- **THEN** 解析成功，返回根表不含任何键的 `TomlDocument`

#### Scenario: 可选 UTF-8 BOM 被忽略
- **WHEN** 输入以 UTF-8 BOM 开头后跟 `a = 1`
- **THEN** 解析得到根键 `a` 且值为整数 `1`

#### Scenario: 非法 UTF-8 与孤立 CR 被拒绝
- **WHEN** 输入含非法 UTF-8 字节序列，或在行尾出现未跟随 LF 的 CR
- **THEN** 抛出 `TomlException`，分别报告 `InvalidUtf8` 或 `Syntax`，且位置为 1-based 行列号

### Requirement: 键与点分键

键段 MUST 为非空裸键 `[A-Za-z0-9_-]+` 或基本/字面引号字符串；引号键 MUST 允许空串。点分键的点号两侧 MAY 有空白，每个键段 MUST 按各自规则解码。同一表内重复键 MUST 报 `DuplicateKey`。点分键 MUST 创建并定义中间表，但 MUST NOT 重定义已存在表、内联表或与标量/数组冲突。

#### Scenario: 裸键、引号键与点分键混合
- **WHEN** 解析 `"a.b".c-d = 1` 与 `"" = 2`
- **THEN** 根表分别存在由键段 `["a.b", "c-d"]` 与 `[""]` 定位的值

#### Scenario: 同表重复键报错
- **WHEN** 解析 `a = 1` 后同一表再次出现 `a = 2`，或 `a.b = 1` 后再出现 `a.b = 2`
- **THEN** 抛出 `TomlException`，分类为 `DuplicateKey`，位置指向重复键所在行列

#### Scenario: 点分键不能重定义或穿越标量
- **WHEN** 解析 `a = 1` 后出现 `a.b = 2`，或内联表 `x = { a = 1 }` 后出现 `x.a.b = 2`
- **THEN** 抛出 `TomlException`，分类为 `TableConflict`

### Requirement: 标准表与隐式父表

`[a.b]` 形式的表头 MUST 把后续键值归入该表。表头路径缺失的父表 MAY 作为隐式父表自动创建；隐式父表之后 MAY 被显式定义为 `[a]`。同一路径的表 MUST NOT 被重复定义为标准表；由点分键定义的表 MUST NOT 再用表头重定义，但其子表 MAY 继续声明。表头后 MUST 只允许空白、注释或行结束。

#### Scenario: 隐式父表与后置显式定义
- **WHEN** 解析 `[a.b]\nx = 1\n[a]\ny = 2`
- **THEN** 根表 `a` 同时包含子表 `b` 的 `x = 1` 与自己键 `y = 2`

#### Scenario: 重复表头报错
- **WHEN** 解析 `[a]\nx = 1\n[a]\ny = 2`
- **THEN** 抛出 `TomlException`，分类为 `TableConflict`

#### Scenario: 点分键定义的表不能再以表头打开
- **WHEN** 解析 `fruit.apple.color = "red"` 后出现 `[fruit.apple]`
- **THEN** 抛出 `TomlException`，分类为 `TableConflict`；若改为 `[fruit.apple.texture]` 则合法

### Requirement: 表数组与结构冲突

`[[a.b]]` MUST 向路径 `a.b` 的数组追加一个新表元素；同一路径可重复出现并依次追加。表数组元素下的子表 MUST 归属到最近一次追加的元素。路径已被标量、普通数组、标准表或内联表占用时，表头/表数组 MUST 报 `TableConflict`；静态数组 MUST NOT 通过 `[[...]]` 扩展。

#### Scenario: 重复表数组依次追加元素
- **WHEN** 解析两个 `[[products]]` 块，各含 `name`
- **THEN** 根表的 `products` 为长度 2 的数组，两元素分别为各自块中的表

#### Scenario: 子表归属最近的表数组元素
- **WHEN** 解析 `[[fruits]]\nname = "apple"\n[fruits.physical]\ncolor = "red"` 后再出现 `[[fruits]]\nname = "banana"`
- **THEN** 第一个元素的子表 `physical.color == "red"`，第二个元素不含 `physical`

#### Scenario: 表与数组类型冲突
- **WHEN** 解析 `[a]` 后出现 `[[a]]`，或 `a = []` 后出现 `[[a]]`
- **THEN** 抛出 `TomlException`，分类为 `TableConflict`

### Requirement: 基本字符串与字面字符串

单行基本字符串 MUST 支持 `\b`、`\t`、`\n`、`\f`、`\r`、`\"`、`\\`、`\uXXXX` 与 `\UXXXXXXXX`，非法转义、代理区码点与超过 `U+10FFFF` 的码点 MUST 报 `InvalidValue`；未转义控制字符与换行 MUST 报错。单行字面字符串 MUST 保留原样内容且不支持反斜杠转义。多行基本/字面字符串 MUST 去除紧跟开定界符的第一个换行，并保留其余换行与空白；多行基本字符串的行尾反斜杠 MUST 吞掉其后的换行与连续空白。

#### Scenario: 基本字符串转义与 Unicode 码点
- **WHEN** 解析 `s = "a\t\u4F60\U0001F600"`
- **THEN** 值为包含制表符、`你` 与 `😀` 的字符串

#### Scenario: 多行基本字符串续行与首换行裁剪
- **WHEN** 解析多行基本字符串：开定界符后紧跟换行，内容为 `hello \`（反斜杠在行尾）换行后跟空格与 `world`
- **THEN** 值等于 `"hello world"`（首换行被裁掉，续行空白被吞掉）

#### Scenario: 多行字面字符串不转义
- **WHEN** 解析 `s = '''\nC:\Users\new'''`
- **THEN** 值等于 `C:\Users\new`（保留反斜杠，首换行裁剪）

#### Scenario: 多行字符串结尾引号串
- **WHEN** 分别解析 `a = """x""""`、`b = """x"""""`、`c = """x""""""`，以及字面量 `d = '''x''''`、`e = '''x'''''`、`f = '''x''''''`
- **THEN** `a`/`d` 值为 `x"`（字面量为 `x'`），`b`/`e` 值为两引号内容，`c`/`f` 抛出 `TomlException`

### Requirement: 整数语法与范围

TOML 整数 MUST 支持十进制（可带 `+`/`-`）、十六进制 `0x`、八进制 `0o`、二进制 `0b`；非十进制 MUST NOT 带符号且数字前缀后 MUST 至少有一个数字。下划线 MUST 只出现在两个数字之间。十进制 MUST NOT 有冗余前导零（`0` 除外）。结果 MUST 落在 64 位有符号整数范围，溢出或非法格式 MUST 报 `InvalidValue` 或 `Syntax`。

#### Scenario: 接受各进制与下划线
- **WHEN** 解析 `a = 1_000`、`b = 0xdead_beef`、`c = 0o755`、`d = 0b1101_0010`、`e = -17`
- **THEN** 分别得到整数 1000、3735928559、493、210、-17

#### Scenario: 拒绝非法下划线与前导零
- **WHEN** 解析 `a = 1__0`、`b = _1`、`c = 01` 或 `d = +0x10`
- **THEN** 抛出 `TomlException`

#### Scenario: 整数溢出被拒绝
- **WHEN** 解析 `a = 9223372036854775808` 或 `b = 0xFFFFFFFFFFFFFFFF`
- **THEN** 抛出 `TomlException`，分类为 `InvalidValue`

### Requirement: 浮点数语法与特殊值

浮点数 MUST 包含小数部分或指数部分，支持可选符号、数字间下划线、`inf`/`+inf`/`-inf`/`nan`/`+nan`/`-nan`（大小写敏感、仅小写）。小数部分与指数中 MUST 有数字；整数部分 MUST 遵守十进制前导零规则；非法格式 MUST 报错。有限十进制字面量超出 IEEE 754 binary64 可表示范围（有限值上溢为无穷大）时 MUST 报 `InvalidValue`，不得静默转为无穷大。

#### Scenario: 常规浮点与特殊值
- **WHEN** 解析 `a = 1.0`、`b = -2e-3`、`c = 6.626e-34`、`d = inf`、`e = -nan`
- **THEN** 均为 `Float64` 值，其中 `a == 1.0`、`b == -0.002`、`d` 为正无穷、`e` 为 NaN

#### Scenario: 拒绝非法浮点格式
- **WHEN** 解析 `a = 1.`、`b = .5`、`c = 1e`、`d = 01.0`、`e = 1._0`
- **THEN** 抛出 `TomlException`

### Requirement: 布尔与四种日期时间

布尔 MUST 仅接受小写 `true` 与 `false`。日期时间 MUST 支持偏移日期时间、本地日期时间、本地日期、本地时间四种形式，日期时间分隔符支持 `T`/`t`/空格，偏移支持 `Z`/`z` 或 `±HH:MM`。解析 MUST 校验公历日期、闰年、时分秒与偏移范围，并保留小数秒数字串；非法日期时间 MUST 报 `InvalidValue`。本地形式 MUST NOT 被当作带时区值。

#### Scenario: 四种日期时间类型可区分
- **WHEN** 解析 `a = 1979-05-27T07:32:00Z`、`b = 1979-05-27 07:32:00`、`c = 1979-05-27`、`d = 07:32:00.999999`
- **THEN** 分别得到偏移日期时间、本地日期时间、本地日期、本地时间；`d` 保留小数秒 `"999999"`

#### Scenario: 日历与时钟范围校验
- **WHEN** 解析 `2023-02-29`、`2024-02-29`、`24:00:00`、`07:60:00` 或偏移 `+24:00`
- **THEN** 只有 `2024-02-29` 合法；其余抛出 `InvalidValue`

### Requirement: 数组与内联表

数组 MUST 允许跨行、尾随逗号、注释与异质元素；元素 MUST 以逗号分隔，缺失逗号 MUST 报错。内联表自身结构（键值之间、逗号后）MUST 使用单行空白，且 MUST NOT 有尾随逗号或注释；嵌套数组与多行字符串内部按其自身规则允许换行。空内联表合法；内联表内部 MUST 支持点分键并可嵌套数组/内联表。内联表一旦定义 MUST 不可再被外部通过表头或点分键扩展。

#### Scenario: 多行异质数组与尾随逗号
- **WHEN** 解析 `a = [\n  1, # one\n  "two",\n  [true],\n]`
- **THEN** 得到长度为 3 的数组，元素依次为整数、字符串、布尔数组

#### Scenario: 内联表单行结构与禁止尾随逗号
- **WHEN** 解析 `t = { a = 1, b = { c = 2 } }`，或 `t = { a = 1, }`，或 `t = { a = 1,\n b = 2 }`
- **THEN** 前者得到嵌套内联表；后两者抛出 `TomlException`

#### Scenario: 内联表内嵌套数组可含换行
- **WHEN** 解析 `t = { a = [\n 1,\n 2\n] }`
- **THEN** 解析成功，内联表 `t` 的 `a` 为含 1 与 2 的数组（换行位于数组值内部）

### Requirement: 错误定位与分类

解析失败 MUST 抛出 `TomlException`（继承 `BaseException`），包含 1-based `line` / `column` 与 `TomlErrorKind`。错误消息 MUST 包含出错行列号。`TomlErrorKind` SHALL 区分 `Syntax`、`DuplicateKey`、`TableConflict`、`InvalidValue`、`InvalidUtf8`、`LimitExceeded`、`WriterState`。

#### Scenario: 错误携带精确行列号
- **WHEN** 解析 `a = 1\nb = [1, 2`
- **THEN** 抛出 `TomlException`，`line == 2`，消息含「第 2 行」与列号，分类为 `Syntax`

### Requirement: 解析安全上限

`TomlParserOptions` SHALL 提供 `maxNestingDepth`（默认 256，覆盖数组、内联表与表头/点分键路径深度）与 `maxStringBytes`（默认 16 MiB，覆盖字符串值与引号键解码后的 UTF-8 字节数）。超限 MUST 抛出 `TomlException` 且分类为 `LimitExceeded`；超深输入 MUST NOT 导致栈溢出。限制状态 MUST 为解析器实例级，不得使用全局可变状态。

#### Scenario: 超深嵌套在限制处失败而不栈溢出
- **WHEN** 输入包含 10000 层嵌套数组，使用默认选项解析
- **THEN** 抛出 `TomlException`，分类为 `LimitExceeded`，而非进程崩溃

#### Scenario: 字符串长度边界
- **WHEN** 使用 `TomlParserOptions(maxStringBytes: 4)` 解析 `s = "1234"` 与 `s = "12345"`
- **THEN** 前者成功，后者抛出 `TomlException` 且分类为 `LimitExceeded`
