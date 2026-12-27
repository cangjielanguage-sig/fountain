# Spec Delta

## Purpose

定义 `f_toml` 的事件流解析契约：以拉模式解析器为唯一内核，提供表节与键值事件、推模式回调与跳过当前表能力，并保证推/拉两个前端的事件序列一致。

## ADDED Requirements

### Requirement: TomlEvent 事件模型

`TomlEvent` SHALL 是公开 enum，分支为 `StartDocument`、`StartTable(TomlKeyPath, TomlTableKind)`、`KeyValue(TomlKeyPath, TomlValue)`、`EndTable(TomlKeyPath)`、`EndDocument`，并实现 `ToString` 输出稳定、可逐行比较的文本。`StartTable` 的 `kind` MUST 只取 `Root`、`Standard`、`ArrayElement`；内联表 MUST NOT 产生 `StartTable`，而是作为 `KeyValue` 的 `TomlValue` 载荷。`KeyValue.key` MUST 为自根表起的绝对键路径（包含当前表路径与点分键段）。

#### Scenario: 根表与标准表事件顺序
- **WHEN** 解析 `x = 1\n[server]\nhost = "a"`
- **THEN** 事件依次为 `StartDocument`、`StartTable([], Root)`、`KeyValue(["x"], 1)`、`StartTable(["server"], Standard)`、`KeyValue(["server", "host"], "a")`、`EndTable(["server"])`、`EndTable([])`、`EndDocument`

#### Scenario: 表数组每次追加都发出表事件
- **WHEN** 解析两个 `[[items]]` 块，各含 `id`
- **THEN** 依次出现两个 `StartTable(["items"], ArrayElement)`，各自后跟本元素的 `KeyValue` 与 `EndTable(["items"])`

#### Scenario: 内联表作为值载荷
- **WHEN** 解析 `t = { a = 1 }`
- **THEN** 只产生一个 `KeyValue(["t"], TableValue(...))`，其中表的 `kind` 为 `Inline`，不产生内联表子事件

### Requirement: 表节事件的作用域

文档根表 SHALL 在 `StartDocument` 后立即以 `StartTable([], Root)` 打开，并在 `EndDocument` 前以 `EndTable([])` 关闭。表头 `[path]` / `[[path]]` MUST 在其开始前关闭前一个非根表节（发出前一个 `EndTable`），再发出新表节的 `StartTable`；表节 MUST NOT 互相嵌套发出，即使路径存在父子关系。父表隐式创建时 MUST NOT 额外发 `StartTable`，其层级由绝对路径表达。

#### Scenario: 父表节先关闭再开启子表节
- **WHEN** 解析 `[a]\nx = 1\n[a.b]\ny = 2`
- **THEN** 事件中 `EndTable(["a"])` 在 `StartTable(["a", "b"], Standard)` 之前，且不存在 `StartTable` 的父表 `a` 被开启两次

#### Scenario: 仅隐式父表时不发父表事件
- **WHEN** 解析 `[a.b]\ny = 2`
- **THEN** 根表下直接发出 `StartTable(["a", "b"], Standard)`，不发出 `StartTable(["a"], ...)`

### Requirement: 推模式处理器与动作

`TomlEventHandler` SHALL 为公开 interface，提供带默认 `TomlAction.Continue` 实现的 `onStartDocument()`、`onStartTable(path, kind)`、`onKeyValue(key, value)`、`onEndTable(path)`、`onEndDocument()`；实现方 MUST 可以只覆盖关心的方法。`TomlAction` SHALL 为公开 enum，取值 `Continue`、`SkipTable`、`Stop`，实现 `Equatable` 与 `ToString`。`SkipTable` 仅在 `onStartTable` 返回时有意义；`Stop` MUST 立刻终止解析，不再读取后续输入或发出后续事件。

#### Scenario: 只覆盖一个回调方法
- **WHEN** 实现类只覆写 `onKeyValue` 并返回 `Continue`
- **THEN** 其余回调以默认实现运行，解析完整文档

#### Scenario: Stop 立即终止
- **WHEN** `onKeyValue` 在第一个键值事件返回 `TomlAction.Stop`
- **THEN** 解析立即结束，后续键值与 `EndDocument` 不再回调

### Requirement: 拉模式解析器与 skipTable

`TomlPullParser` SHALL 提供 `init(input: InputStream, options!: TomlParserOptions = TomlParserOptions())`、`nextEvent(): ?TomlEvent`、`skipTable(): Unit`、`close(): Unit`。`nextEvent()` 返回 `None` 表示文档结束（`EndDocument` 之后）。`skipTable()` MUST 只在刚产出 `StartTable` 事件之后调用，否则 MUST 抛 `TomlException`；调用后 MUST 跳过当前表剩余内容以及路径以当前表路径为前缀的后代表节，然后仍发出与当前 `StartTable` 匹配的 `EndTable`；对根表 `StartTable` 调用时跳过整个文档内容，随后发出 `EndTable([])` 与 `EndDocument`。

#### Scenario: 跳过当前表及其子表
- **WHEN** 解析 `[a]\nx = 1\n[a.b]\ny = 2\n[c]\nz = 3`，在 `StartTable(["a"], Standard)` 后调用 `skipTable()`
- **THEN** `nextEvent()` 返回 `EndTable(["a"])`，再下一个事件为 `StartTable(["c"], Standard)`；`a` 内的 `x`、`[a.b]` 的 `y` 与 `StartTable(["a", "b"])` 均不出现

#### Scenario: 跳过表数组的当前元素不越过下一元素
- **WHEN** 解析 `[[a]]\nx = 1\n[[a]]\nx = 2`，在第一个 `StartTable(["a"], ArrayElement)` 后调用 `skipTable()`
- **THEN** 下一个事件为 `EndTable(["a"])`，随后仍发出第二个 `StartTable(["a"], ArrayElement)` 及其键值

#### Scenario: 非法位置调用 skipTable
- **WHEN** 未在刚产出 `StartTable` 之后调用 `skipTable()`
- **THEN** 抛出 `TomlException`

### Requirement: TomlParser 解析入口

`TomlParser` SHALL 提供 `parse(input: InputStream, options!)`、`parse(bytes: Array<Byte>, options!)`、`parse(text: String, options!)`、`parse(path: Path, options!)` 四个 DOM 入口，以及 `parse(input, handler: TomlEventHandler, options!)` 与 `parse(input, onEvent: (TomlEvent) -> TomlAction, options!)` 两个事件入口。所有入口 MUST 使用同一套语法与表语义校验。`parse(path)` MUST 在成功或异常时关闭文件；其余入口 MUST NOT 自动关闭调用方传入的 `InputStream`。`TomlPullParser.close()` MUST 在底层对象实现 `Resource` 时关闭它。

#### Scenario: 四个 DOM 入口结果一致
- **WHEN** 对同一份合法文档分别通过 `InputStream`、`Array<Byte>`、`String` 与临时文件路径调用 `TomlParser.parse`
- **THEN** 四次返回的 DOM 查询结果与序列化文本一致

#### Scenario: parse(path) 异常时仍关闭文件
- **WHEN** 文件内容含语法错误，调用 `TomlParser.parse(path)`
- **THEN** 抛出 `TomlException`，且文件句柄已释放可立即删除

### Requirement: 推拉事件一致性

对同一输入与同一选项，`TomlPullParser.nextEvent()`、多回调 `TomlParser.parse(input, handler)` 与单回调 `TomlParser.parse(input, onEvent)` MUST 产生逐行相同的 `TomlEvent.toString()` 事件日志；对应控制动作 MUST 等价（`Stop` 对应停止读取，`SkipTable` 对应 `skipTable()`）。

#### Scenario: 三份事件日志逐行相同
- **WHEN** 对包含根键、标准表、表数组、内联表与数组值的文档分别运行拉模式、多回调与单回调
- **THEN** 三份事件日志文本逐行相等

#### Scenario: 推模式 SkipTable 与拉模式等价
- **WHEN** 多回调在 `onStartTable` 返回 `SkipTable`，拉模式在对应 `StartTable` 后调用 `skipTable()`
- **THEN** 两者后续事件日志逐行相同，且都先收到当前表的 `EndTable`

### Requirement: 事件文本稳定性

`TomlEvent.toString()` SHALL 输出稳定格式：文档事件为固定短文本，表事件包含绝对路径与表种类，键值事件包含绝对路径、值类型与可读值表示；格式不得依赖对象哈希或内存地址。该文本 MUST 可用于推/拉事件日志的逐行 diff。

#### Scenario: 同一事件多次序列化一致
- **WHEN** 对同一输入重复解析两次
- **THEN** 两次产生的事件日志逐行相等，且再次对同一事件调用 `toString()` 结果不变
