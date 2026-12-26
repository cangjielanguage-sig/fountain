# Spec Delta

## Purpose

定义 `f_toml` 的有序 DOM 数据模型：值类型与日期时间值、键路径、表/数组容器，以及解析结果与编程构造共同遵守的查询与修改契约。

## ADDED Requirements

### Requirement: TomlValue 判别与载荷

`TomlValue` SHALL 是公开 enum，分支固定为 `StringValue(String)`、`IntegerValue(Int64)`、`FloatValue(Float64)`、`BooleanValue(Bool)`、`OffsetDateTimeValue(TomlOffsetDateTime)`、`LocalDateTimeValue(TomlLocalDateTime)`、`LocalDateValue(TomlLocalDate)`、`LocalTimeValue(TomlLocalTime)`、`ArrayValue(TomlArray)`、`TableValue(TomlTable)`，并 SHALL 实现 `ToString`。调用方 MUST 能仅靠 `match` 穷尽所有 TOML 值类型。

#### Scenario: 十种值分支可穷尽匹配
- **WHEN** 对 `TomlValue` 写覆盖十个分支的 `match`
- **THEN** 编译通过且不需要 `_` 兜底

#### Scenario: 基本值与容器值构造
- **WHEN** 构造 `TomlValue.StringValue("x")`、`IntegerValue(1)`、`FloatValue(1.5)`、`BooleanValue(true)`、`ArrayValue(arr)`、`TableValue(tbl)`
- **THEN** 各分支载荷类型与构造值一致

### Requirement: 日期时间值类型

`f_toml` SHALL 提供 `TomlDate(year, month, day)`、`TomlTime(hour, minute, second, fraction)`、`TomlOffsetDateTime(date, time, offsetMinutes)`、`TomlLocalDateTime(date, time)`、`TomlLocalDate(date)`、`TomlLocalTime(time)`。`fraction` SHALL 是不含小数点的数字串（无小数秒为空串）；`offsetMinutes` SHALL 为带符号分钟数。各类型 MUST 实现 `ToString` 输出规范 TOML 文本：偏移为 0 输出 `Z`，非 0 输出 `±HH:MM`，日期时间分隔符输出 `T`。

#### Scenario: 日期时间规范字符串
- **WHEN** 构造 `TomlOffsetDateTime(TomlDate(1979, 5, 27), TomlTime(7, 32, 0, fraction: "500"), -300)` 与偏移为 0 的同类值
- **THEN** 前者 `toString()` 为 `1979-05-27T07:32:00.500-05:00`，后者以 `Z` 结尾

#### Scenario: 本地日期时间不带偏移
- **WHEN** 构造 `TomlLocalDateTime`、`TomlLocalDate`、`TomlLocalTime`
- **THEN** 其 `toString()` 分别输出不带时区后缀的日期时间、日期与时间

### Requirement: TomlKeyPath 键路径

`TomlKeyPath` SHALL 是公开 struct，保存有序键段 `segments: Array<String>`，实现 `Equatable` 与 `ToString`，提供 `init(segments: Array<String>)`、`init(segment: String)`、`isRoot(): Bool` 与 `child(segment: String): TomlKeyPath`。相等性 MUST 仅按键段序列逐段比较；`toString()` MUST 输出点分键（必要时以引号与转义包装键段）。

#### Scenario: 键段中的点不被拆开
- **WHEN** 构造 `TomlKeyPath(["a.b", "c"])`
- **THEN** 段数为 2，且与 `TomlKeyPath(["a", "b.c"])` 不相等

#### Scenario: 根路径与子路径
- **WHEN** 调用 `TomlKeyPath([]).isRoot()` 与 `TomlKeyPath([]).child("a").child("b")`
- **THEN** 前者为 `true`，后者段序列为 `["a", "b"]`

### Requirement: TomlEntry 与 TomlTable 有序表

`TomlEntry` SHALL 保存 `key: String` 与 `value: TomlValue`。`TomlTable` SHALL 提供 `var kind: TomlTableKind`、按插入顺序保存的 `entries: ArrayList<TomlEntry>`，以及 `get(key): ?TomlValue`、`contains(key): Bool`、`keys(): Array<String>`、`set(key, value): Unit`、`table(key): ?TomlTable`、`array(key): ?TomlArray` 与 `getPath(path): ?TomlValue`。`set` 遇到已有键 MUST 原位替换值并保留该键在序列中的位置，否则 MUST 追加到末尾。`keys()` MUST 按表项顺序返回键副本。

#### Scenario: 插入顺序与 keys 返回顺序
- **WHEN** 依次调用 `t.set("b", ...)`、`t.set("a", ...)`、`t.set("c", ...)`
- **THEN** `t.keys()` 等于 `["b", "a", "c"]`

#### Scenario: set 原位覆盖
- **WHEN** 表已有 `a = 1, b = 2, c = 3`，调用 `set("b", IntegerValue(9))`
- **THEN** 表项键顺序仍为 `a, b, c`，`get("b")` 返回 `Some(IntegerValue(9))`

#### Scenario: 按路径查询表
- **WHEN** 表 `a` 下有内联表 `b`，调用 `getPath(["a", "b", "x"])`
- **THEN** 命中 `x` 的值；路径经过非表值或缺失段时返回 `None`

### Requirement: TomlArray 有序数组

`TomlArray` SHALL 提供按插入顺序保存的 `items: ArrayList<TomlValue>`、链式 `add(value): TomlArray`、`size(): Int64` 与 `get(index): ?TomlValue`。越界或非法索引 MUST 返回 `None`，不得抛越界异常。数组 MUST 允许保存异质 `TomlValue`。

#### Scenario: 异质数组与越界查询
- **WHEN** 对空数组依次 `add` 整数、字符串、布尔，再调用 `get(0)` 与 `get(3)`
- **THEN** `size()` 为 3，`get(0)` 返回整数，`get(3)` 返回 `None`

### Requirement: 表种类语义

`TomlTableKind` SHALL 为公开 enum，取值 `Root`、`Standard`、`ArrayElement`、`Inline`，并实现 `Equatable` 与 `ToString`。`Root` 表示文档根表；`Standard` 表示以 `[header]` 输出的表；`ArrayElement` 表示 `[[header]]` 数组中追加的表元素；`Inline` 表示以 `{ ... }` 内联输出的表。DOM 构造方 MUST 能显式指定种类，解析结果 MUST 按上述语义设置种类。

#### Scenario: 构造各类表
- **WHEN** 分别构造 `TomlTable(kind: TomlTableKind.Root)`、`TomlTable(kind: TomlTableKind.Standard)`、`TomlTable(kind: TomlTableKind.ArrayElement)`、`TomlTable(kind: TomlTableKind.Inline)`
- **THEN** 各自 `kind` 与构造参数一致

### Requirement: TomlDocument 文档根

`TomlDocument` SHALL 提供非可空的 `root: TomlTable`、无参 `init()`（创建空 `Root` 表）、`init(root: TomlTable)`、`get(key): ?TomlValue`、`getPath(path: Array<String>): ?TomlValue` 与 `toString(): String`。空文档 MUST 合法且根表为空；`get`/`getPath` MUST 委托根表查询。`toString()` 输出规范 TOML 文本（与默认 `TomlWriter` 输出一致）。

#### Scenario: 空文档
- **WHEN** 调用 `TomlDocument()`
- **THEN** `root.kind == TomlTableKind.Root`，`root.entries.size == 0`

#### Scenario: 文档级查询委托根表
- **WHEN** 根表有 `server.port = 8080`，调用 `doc.getPath(["server", "port"])`
- **THEN** 返回 `Some(IntegerValue(8080))`

### Requirement: DOM 编程构造与解析结果同构

通过公开构造函数组成的 `TomlDocument` MUST 与解析得到的同语义文档具有相同的容器类型、表种类与查询结果；解析器 MUST 不向公开 DOM 注入内部解析状态字段。

#### Scenario: 解析与手工构造查询一致
- **WHEN** 对同一份文档分别调用 `TomlParser.parse(text)` 与手工构造 `TomlDocument`
- **THEN** 两者的值分支、表项顺序、表种类与 `getPath` 结果一致
