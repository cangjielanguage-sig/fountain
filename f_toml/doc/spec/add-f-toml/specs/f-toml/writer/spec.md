# Spec Delta

## Purpose

定义 `f_toml` 的生成契约：把合法的 TOML DOM 确定性序列化为 UTF-8 的 TOML v1.0.0 文本，支持整树与增量两种写法，并对转义、表布局、选项、状态校验与输出缓冲给出可验收行为。

## ADDED Requirements

### Requirement: TomlWriter 整树入口与生命周期

`TomlWriter` SHALL 提供 `init(output: OutputStream, options!: TomlWriterOptions = TomlWriterOptions())`、`write(doc: TomlDocument)`、`write(table: TomlTable)`、`flush()` 与 `close()`。`flush()` MUST 冲刷内部缓冲并调用底层 `output.flush()`；`close()` MUST 冲刷缓冲、调用底层 flush，并在底层实现 `Resource` 时关闭它。`close()` 之后调用任何写入或 flush 方法 MUST 抛 `TomlException`（`WriterState`）；同一 writer 重复整树写出 MUST 抛 `WriterState`。

#### Scenario: 整树写出后 flush 与 close
- **WHEN** 调用 `writer.write(doc)` 后调用 `writer.flush()` 与 `writer.close()`
- **THEN** 底层流收到完整 TOML 字节；`close()` 后再次调用 `write` 或 `flush` 抛出 `WriterState`

#### Scenario: 重复整树写出报错
- **WHEN** 同一 `TomlWriter` 连续调用两次 `write(doc)`
- **THEN** 第二次抛出 `TomlException`（`WriterState`）

### Requirement: 键与字符串转义

Writer MUST 按 TOML 规则输出键段：匹配 `[A-Za-z0-9_-]+` 的裸键可原样输出，其余键段 MUST 输出为双引号基本字符串并转义 `"`、`\` 与控制字符，空键段输出 `""`。字符串值 MUST 输出为基本字符串，转义 `\b`、`\t`、`\n`、`\f`、`\r`、`\"`、`\\` 与其他 `U+0000`–`U+001F` 控制字符，非 ASCII 字符按 UTF-8 原样输出；Writer MUST NOT 输出裸控制字符。

#### Scenario: 特殊键段加引号
- **WHEN** 写出键段 `"a.b"`、`"a b"`、`""` 与 `"ok_1"`
- **THEN** 输出分别为 `"a.b"`、`"a b"`、`""` 与 `ok_1`

#### Scenario: 字符串控制字符转义
- **WHEN** 写出包含双引号、反斜杠、换行、制表符与 `U+0001` 的字符串
- **THEN** 输出为 `"\"\\\n\t\u0001"` 形态的合法基本字符串，重新解析后内容一致

### Requirement: 标量值序列化

Writer MUST 输出规范的标量 TOML：整数为十进制；浮点数为可往返的 IEEE 754 文本，整数值浮点数 MUST 带小数点或指数（如 `1.0`），无穷输出 `inf`/`-inf`，NaN 输出 `nan`，负零输出 `-0.0`；布尔输出 `true`/`false`；日期时间 MUST 使用值类型的规范文本（含 `T` 分隔、`Z` 或 `±HH:MM` 偏移与保留的小数秒）。Writer MUST NOT 依赖区域设置。

#### Scenario: 浮点边界值往返
- **WHEN** 写出 `FloatValue(1.0)`、`FloatValue(-0.0)`、`FloatValue(inf)`、`FloatValue(-inf)` 与 `FloatValue(nan)`
- **THEN** 输出分别包含 `1.0`、`-0.0`、`inf`、`-inf`、`nan`，重新解析后仍为对应浮点值

#### Scenario: 日期时间规范输出
- **WHEN** 写出偏移日期时间值与带小数秒的本地时间值
- **THEN** 输出 `1979-05-27T07:32:00Z` 与 `07:32:00.500`，重新解析得到相等的值对象

### Requirement: 数组与内联表序列化

数组 MUST 输出为 `[elem1, elem2]` 形式，空数组输出 `[]`，元素可为标量、数组或内联表；内联表 MUST 输出为 `{ k = v, ... }` 形式，空表输出 `{}`，内联表内 MUST NOT 出现尾随逗号、换行或注释。值位置出现的表（内联表、数组中的表）MUST 一律按内联表输出。

#### Scenario: 数组与内联表组合
- **WHEN** 写出包含数组 `[1, [true], { a = "x" }]` 与空内联表的文档
- **THEN** 输出为合法单行值文本，重新解析后结构与值一致

#### Scenario: 内联表无尾随逗号
- **WHEN** 写出含两个键的内联表 `{ a = 1, b = 2 }`
- **THEN** 输出结尾为 `2 }`，不存在 `, }`

### Requirement: 表与表数组布局

Writer MUST 先输出当前表的非表项键值，再输出子表与表数组节；`Standard` 表 MUST 输出为 `[a.b]` 表头，`ArrayElement` 表数组 MUST 输出为每个元素一个 `[[a.b]]` 表头并展开该元素内容，`Inline` 表 MUST 作为父表的键值内联输出。子表相对顺序 MUST 与 DOM 表项顺序一致。每个表头的键值 MUST 位于其子表头之前；空标准表 MUST 仍输出表头；空文档 MUST 输出空文本。

#### Scenario: 根键值先于表头
- **WHEN** 根表依次含 `title = "x"`、`[server]` 子表与 `[db]` 子表
- **THEN** `title = "x"` 出现在 `[server]` 与 `[db]` 之前，且两个表节按表项顺序输出

#### Scenario: 表数组逐元素输出
- **WHEN** 根表的 `products` 为含两个 `ArrayElement` 表的数组
- **THEN** 输出两个 `[[products]]` 节，每节在其键值之后输出该元素独有的子表，再进入下一元素

#### Scenario: 空文档与空标准表
- **WHEN** 分别写出空 `TomlDocument` 与根表下空的 `Standard` 子表 `empty`
- **THEN** 空文档输出空文本；空子表输出 `[empty]` 表头

### Requirement: WriterOptions 格式选项

`TomlWriterOptions` SHALL 提供 `newline: String`（默认 `"\n"`）、`trailingNewline: Bool`（默认 `true`）与 `spacesAroundEquals: Bool`（默认 `true`），构造签名使用命名参数并带默认值。`newline` MUST 仅接受 `"\n"` 或 `"\r\n"`，否则 MUST 抛 `TomlException`（`WriterState`）。`spacesAroundEquals = false` 时 MUST 输出 `key=value`；`trailingNewline = true` 且输出非空时 MUST 以所选换行结尾。

#### Scenario: CRLF 与紧凑等号
- **WHEN** 使用 `TomlWriterOptions(newline: "\r\n", spacesAroundEquals: false, trailingNewline: true)` 写出 `a = 1`
- **THEN** 输出恰为 `a=1\r\n`

#### Scenario: 无尾随换行
- **WHEN** 使用 `trailingNewline: false` 写出 `a = 1`
- **THEN** 输出恰为 `a = 1`

#### Scenario: 非法换行符
- **WHEN** 使用 `TomlWriterOptions(newline: "\r")` 构造 writer
- **THEN** 抛出 `TomlException`，分类为 `WriterState`

### Requirement: 整树 DOM 校验与冲突拒绝

写出前或写出中，Writer MUST 校验 DOM 结构：同一表内重复键 MUST 抛 `WriterState`；直接作为表项值出现的 `ArrayElement` 表或 `Root` 表 MUST 抛 `WriterState`；数组混合 `ArrayElement` 表与其他值时 MUST 抛 `WriterState`；嵌套在值位置或数组中的 `ArrayElement` 表 MUST 抛 `WriterState`；表图存在循环引用时 MUST 抛 `WriterState` 而不是无限递归。

#### Scenario: 手工注入重复键被拒绝
- **WHEN** 通过 `entries.add` 向同一表加入两个同名键后写出
- **THEN** 抛出 `TomlException`，分类为 `WriterState`

#### Scenario: 循环表引用被拒绝
- **WHEN** 表 `a` 的 `self` 键指向 `TableValue(a)` 自身后写出
- **THEN** 抛出 `TomlException`（`WriterState`），不栈溢出

### Requirement: 增量写入接口

`TomlWriter` SHALL 提供增量接口：`startTable(path: TomlKeyPath, array!: Bool = false)`、`endTable()`、`keyValue(key: TomlKeyPath, value: TomlValue)`。初始当前表为隐式根表；`startTable` MUST 把相对当前表的路径压栈并输出相对根表绝对路径的表头（`array = true` 时输出 `[[...]]`）；`endTable()` MUST 弹出当前非根表；`keyValue` MUST 在当前表输出相对键值。当前表一旦开启过子表 MUST 不得再写键值，重复键/冲突 MUST 抛 `WriterState`，`endTable` 无表可弹与 `close()` 时仍有未闭合表 MUST 抛 `WriterState`。整树与增量写法 MUST NOT 混用。

#### Scenario: 增量写表数组
- **WHEN** 依次调用 `startTable(["items"], array: true)`、`keyValue(["id"], IntegerValue(1))`、`endTable()`，再重复一次 `id = 2`，最后 `close()`
- **THEN** 输出两个 `[[items]]` 节，各含对应 `id`，格式与等价 `TomlDocument` 整树输出一致

#### Scenario: 未闭合表关闭报错
- **WHEN** `startTable(["a"])` 后未调用 `endTable()` 直接 `close()`
- **THEN** 抛出 `TomlException`（`WriterState`）

#### Scenario: 整树与增量混用报错
- **WHEN** 先调用 `write(doc)` 再调用 `startTable(["a"])`，或先增量写入再调用 `write(doc)`
- **THEN** 抛出 `TomlException`（`WriterState`）

#### Scenario: 子表开启后回写父表键值报错
- **WHEN** 在根表 `startTable(["a"])`、`endTable()` 返回根表后调用 `keyValue(["x"], IntegerValue(1))`
- **THEN** 抛出 `TomlException`（`WriterState`）

### Requirement: 输出编码与缓冲

Writer MUST 只输出 UTF-8 字节，不提供其他字符集选项。写入 MUST 经内部缓冲批量写出，不得每个 token 调用一次底层 `OutputStream.write`；`flush()` 与 `close()` MUST 保证缓冲内容全部送达底层。输出 MUST 保持流式写出，不要求先在内存中拼出整份文档字符串。

#### Scenario: 大数据量批量写出
- **WHEN** 逐步增量写出大量键值并调用 `flush()`
- **THEN** 底层流收到的字节与最终序列化文本一致，且 `flush()` 前不要求所有内容已进入底层流

### Requirement: 生成与解析语义往返

对任意由解析器产生或按公开构造契约构造的合法 `TomlDocument`，使用默认选项写出后再由 `TomlParser.parse(text)` 解析，MUST 得到语义等价的值、表结构、表项顺序、表种类与数组顺序；仅允许原始注释、空白与键引号风格等非语义信息变化。

#### Scenario: 综合文档往返
- **WHEN** 解析一份包含根键、标准表、表数组、点分键、内联表、数组、全部标量类型与四种日期时间的文档，再写出并重新解析
- **THEN** 两次 DOM 的 `getPath` 结果、表项顺序与表种类一致，再次写出得到相同文本
