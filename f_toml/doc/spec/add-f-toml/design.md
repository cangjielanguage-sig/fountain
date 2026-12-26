# Design: f_toml —— 通用 TOML 1.0 解析与生成模块

> 变更：`add-f-toml` ｜ 2026-12-26 ｜ 状态：待评审
>
> 行为依据：TOML v1.0.0 规范与 `f_toml` 规格 delta（`specs/f-toml/*/spec.md`）。本设计说明实现方式与取舍，不重复 proposal 的动机与规格的逐条验收。

## Context

`fountain` 已有 `f_xml` 作为通用 XML 能力的参照：单包动态库、拉模式唯一内核、推模式转译、`DomBuilder`、整树/增量 `Writer`、带行列号的统一异常与严格 TDD。当前仓库与仓颉 std/stdx 文档没有 TOML 解析/生成实现，`f_app` 仍用字符串扫描处理 `cjpm.toml`。

实现约束：

- 模块为 `fountain::f_toml`，单包、动态库；只依赖 `fountain::f_base`，不依赖 `f_xml`、`f_io`、`charset4cj` 或第三方库。
- 输入输出均为 UTF-8；不引入编码探测，不处理 XML 式命名空间/实体。
- 当前仓库所有 `.cj` 文件必须带 Apache-2.0 版权头（新建文件年份用 2026）。
- 编译与测试在 WSL Ubuntu-24.04（先 `source /mnt/d/docs/work/cangjie/cangjie.sh`）执行。
- 本次只新增 `f_toml` 并登记到根工程；不改其他模块源码。

## Goals / Non-Goals

**Goals:**

- 覆盖 TOML v1.0.0 的完整数据模型与语法：键/点分键、标准表、表数组、四种字符串、整数、浮点、布尔、四种日期时间、数组、内联表。
- 单一解析内核同时支撑拉模式、推模式（多回调与单回调）与 DOM，保证三者事件/语义一致。
- DOM 保持键与表项顺序、区分表种类，可查询也可编程构造；Writer 支持整树与增量两种生成方式并保证可往返。
- 严格错误定位（1-based `line`/`column` + `TomlErrorKind`）与安全上限，恶意输入不能导致栈溢出或无限内存增长。
- 与 `f_xml` 保持同层 API 风格与目录约定，同时按 TOML 的真实结构裁剪（无命名空间/实体/编码矩阵）。

**Non-Goals:**

- 不实现 TOML 1.1 扩展（`\e`、`\xHH`、多行内联表、内联表尾随逗号等）。
- 不保留注释、空白、键的原始引号形式或 `=` 两侧空格；Writer 输出规范文本，不承诺字节级格式保持。
- 不做 schema 映射、类型强制转换、默认值、环境变量展开、时间库转换。
- 不改造 `f_app` 使用 `f_toml`；不设置性能门禁（事件模式仅承诺不构建 DOM）。
- 不引入外部 TOML 测试套件运行时依赖；验收测试自包含在模块 `src/*_test.cj`。

## Decisions

### 1. 总体架构：拉模式唯一内核，事件流只有一套定义

```
InputStream / Array<Byte> / String / Path
                  │
                  ▼
        TomlCharStream（内部：严格 UTF-8 / BOM / CRLF / 行列号）
                  │
                  ▼
   TomlParserEngine（扫描 + 值解析 + 表语义解析与校验）
                  │  唯一事件序列 TomlEvent
      ┌───────────┼───────────────────────────┐
      ▼           ▼                           ▼
 TomlPullParser  TomlParser 推模式转译     TomlDomBuilder
  nextEvent()    parse(handler / lambda)        │
  skipTable()    （Stop / SkipTable）           ▼
                                           TomlDocument
```

- `TomlParserEngine` 负责词法、值解析、表/键语义校验与事件产出；`TomlPullParser` 只包装引擎与流资源。
- 推模式（多回调/单回调）与 `f_xml` 一样建立在拉模式之上：循环 `nextEvent()` → `match` 分派 → 根据 `TomlAction` 决定继续/跳过/停止。这样推拉不会出现两套解析逻辑。
- DOM 由内部 `TomlDomBuilder` 消费同一条事件流累积而成，不另写一套解析器；`TomlParser.parse(input/bytes/text/path)` 只是"拉模式 + DomBuilder"的快捷入口。
- 事件类型只有 `TomlEvent` 一个定义，不另设 `kind` 枚举；稳定文本用于推拉一致性测试。
- **取舍**：事件流携带完整的 `TomlValue`（大数组/内联表在该键值事件上一次性生成），没有在数组元素内部再切细粒度事件。原因是 TOML 的数组是单个值而非 XML 式重复标签，流式收益主要来自表数组（每个 `[[...]]` 元素仍逐表节产生事件）；同时保持事件模型简单、可穷尽。`f_xml` 的 sub-element 级流式语义在 TOML 没有直接对应。

替代方案：直接从解析器同时写 DOM 与回调两套代码——会造成语义校验和事件顺序漂移，不采纳。

### 2. 公开 API 草案

以下为新增公开面（包 `fountain::f_toml`）。所有声明了 `Equatable` 的 enum/struct 必须显式实现 `operator func ==`（仓颉不自动派生，参照 `f_xml` 的 `XmlAction` 等）。

#### 2.1 错误、异常、选项

```cangjie
public enum TomlErrorKind <: Equatable<TomlErrorKind> & ToString {
    | Syntax
    | DuplicateKey
    | TableConflict
    | InvalidValue
    | InvalidUtf8
    | LimitExceeded
    | WriterState
    public operator func ==(that: TomlErrorKind): Bool { ... }
    public func toString(): String { ... }
}

public class TomlException <: BaseException {
    public let line: Int64       // 1-based；0 表示位置未知
    public let column: Int64     // 1-based；0 表示位置未知
    public let kind: TomlErrorKind
    public init(message: String)
    public init(message: String, line: Int64, column: Int64,
                kind!: TomlErrorKind = TomlErrorKind.Syntax)
}

public struct TomlParserOptions {
    public let maxNestingDepth: Int64   // 默认 256
    public let maxStringBytes: Int64    // 默认 16 * 1024 * 1024
    public init(maxNestingDepth!: Int64 = 256,
                maxStringBytes!: Int64 = 16 * 1024 * 1024)
}

public struct TomlWriterOptions {
    public let newline: String           // 默认 "\n"；仅接受 "\n" / "\r\n"
    public let trailingNewline: Bool     // 默认 true
    public let spacesAroundEquals: Bool  // 默认 true
    public init(newline!: String = "\n", trailingNewline!: Bool = true,
                spacesAroundEquals!: Bool = true)
}
```

`TomlException` 消息在位置非 `0/0` 时统一追加 `（第 X 行第 Y 列）`（与 `f_xml` 一致），调用方只读 `message` 即可看到位置；`line == 0 && column == 0` 用于 writer 状态错误等与源码位置无关的错误。

#### 2.2 值、日期时间、键路径

```cangjie
public enum TomlValue <: ToString {
    | StringValue(String)
    | IntegerValue(Int64)
    | FloatValue(Float64)
    | BooleanValue(Bool)
    | OffsetDateTimeValue(TomlOffsetDateTime)
    | LocalDateTimeValue(TomlLocalDateTime)
    | LocalDateValue(TomlLocalDate)
    | LocalTimeValue(TomlLocalTime)
    | ArrayValue(TomlArray)
    | TableValue(TomlTable)
    public func toString(): String   // 规范内联 TOML 字面量
}

public enum TomlTableKind <: Equatable<TomlTableKind> & ToString {
    | Root
    | Standard
    | ArrayElement
    | Inline
    public operator func ==(that: TomlTableKind): Bool { ... }
    public func toString(): String { ... }
}

public struct TomlDate <: Equatable<TomlDate> & ToString {
    public let year: Int64
    public let month: Int64
    public let day: Int64
    public init(year: Int64, month: Int64, day: Int64)
    public func toString(): String       // YYYY-MM-DD
}

public struct TomlTime <: Equatable<TomlTime> & ToString {
    public let hour: Int64
    public let minute: Int64
    public let second: Int64
    public let fraction: String         // 小数点后的数字串；无小数秒为 ""
    public init(hour: Int64, minute: Int64, second: Int64, fraction!: String = "")
    public func toString(): String       // HH:MM:SS[.fraction]
}

public struct TomlOffsetDateTime <: Equatable<TomlOffsetDateTime> & ToString {
    public let date: TomlDate
    public let time: TomlTime
    public let offsetMinutes: Int64     // 带符号偏移分钟数；0 写出为 Z
    public init(date: TomlDate, time: TomlTime, offsetMinutes: Int64)
    public func toString(): String
}

public struct TomlLocalDateTime <: Equatable<TomlLocalDateTime> & ToString { ... }
public struct TomlLocalDate <: Equatable<TomlLocalDate> & ToString { ... }
public struct TomlLocalTime <: Equatable<TomlLocalTime> & ToString { ... }

public struct TomlKeyPath <: Equatable<TomlKeyPath> & ToString {
    public let segments: Array<String>
    public init(segments: Array<String>)
    public init(segment: String)
    public func isRoot(): Bool
    public func child(segment: String): TomlKeyPath
    public func toString(): String       // 点分键，必要时引号转义
    public operator func ==(that: TomlKeyPath): Bool { ... }
}
```

`fraction` 保存原始数字串（不转成纳秒），因此任意位数的小数秒可无损往返；`offsetMinutes` 用分钟数表达偏移，写出时 0 统一为 `Z`、非 0 输出 `±HH:MM`。本地日期时间/日期/时间各为独立 struct，避免 `?Int64` 字段组合出非法状态。

#### 2.3 表、数组、文档

```cangjie
public struct TomlEntry {
    public let key: String
    public let value: TomlValue
    public init(key: String, value: TomlValue)
}

public class TomlTable <: ToString {
    public var kind: TomlTableKind
    public let entries: ArrayList<TomlEntry>
    public init(kind!: TomlTableKind = TomlTableKind.Standard)
    public func get(key: String): ?TomlValue
    public func contains(key: String): Bool
    public func keys(): Array<String>
    public func set(key: String, value: TomlValue): Unit
    public func table(key: String): ?TomlTable
    public func array(key: String): ?TomlArray
    public func getPath(path: Array<String>): ?TomlValue
    public func toString(): String       // 以该表为根的规范 TOML
}

public class TomlArray <: ToString {
    public let items: ArrayList<TomlValue>
    public init(items!: Array<TomlValue> = [])
    public func add(value: TomlValue): TomlArray
    public func size(): Int64
    public func get(index: Int64): ?TomlValue
    public func toString(): String       // 规范内联数组文本
}

public class TomlDocument <: ToString {
    public let root: TomlTable
    public init()                         // 空 Root 根表
    public init(root: TomlTable)
    public func get(key: String): ?TomlValue
    public func getPath(path: Array<String>): ?TomlValue
    public func toString(): String       // 等价于默认选项整树写出
}
```

`TomlTable.set` 遇到已有键原位替换值、保留位置；否则追加。`entries` 公开为 `ArrayList` 以便构造，但 Writer 必须防御由此产生的重复键（直接 `entries.add` 可以绕过 `set`）。DOM 只保留语义数据，不暴露解析器内部状态；DOM 表种类与解析来源的映射见 §4.1。

#### 2.4 事件流与解析入口

```cangjie
public enum TomlEvent <: ToString {
    | StartDocument
    | StartTable(TomlKeyPath, TomlTableKind)
    | KeyValue(TomlKeyPath, TomlValue)
    | EndTable(TomlKeyPath)
    | EndDocument
    public func toString(): String
}

public enum TomlAction <: Equatable<TomlAction> & ToString {
    | Continue
    | SkipTable
    | Stop
    public operator func ==(that: TomlAction): Bool { ... }
    public func toString(): String { ... }
}

public interface TomlEventHandler {
    func onStartDocument(): TomlAction { TomlAction.Continue }
    func onStartTable(path: TomlKeyPath, kind: TomlTableKind): TomlAction { TomlAction.Continue }
    func onKeyValue(key: TomlKeyPath, value: TomlValue): TomlAction { TomlAction.Continue }
    func onEndTable(path: TomlKeyPath): TomlAction { TomlAction.Continue }
    func onEndDocument(): TomlAction { TomlAction.Continue }
}

public class TomlPullParser {
    public init(input: InputStream, options!: TomlParserOptions = TomlParserOptions())
    public func nextEvent(): ?TomlEvent
    public func skipTable(): Unit
    public func close(): Unit
}

public class TomlParser {
    public static func parse(input: InputStream, options!: TomlParserOptions = TomlParserOptions()): TomlDocument
    public static func parse(bytes: Array<Byte>, options!: TomlParserOptions = TomlParserOptions()): TomlDocument
    public static func parse(text: String, options!: TomlParserOptions = TomlParserOptions()): TomlDocument
    public static func parse(path: Path, options!: TomlParserOptions = TomlParserOptions()): TomlDocument
    public static func parse(input: InputStream, onEvent: (TomlEvent) -> TomlAction,
                             options!: TomlParserOptions = TomlParserOptions()): Unit
    public static func parse(input: InputStream, handler: TomlEventHandler,
                             options!: TomlParserOptions = TomlParserOptions()): Unit
}
```

事件语义详见 §4.6；`TomlPullParser` 的内部 `init(text: String, options)` 供 `parse(text)` 跳过字节解码使用（不公开）。`TomlEvent.toString()` 拟定格式：`START document`、`START table [a.b] Standard`、`VALUE [a.b.x] 1`、`END table [a.b]`、`END document`（根路径写作 `[]`；值使用 `TomlValue.toString()`）。该格式在实现时由测试锁定，不在业务代码里依赖具体文本。

#### 2.5 生成入口

```cangjie
public class TomlWriter {
    public init(output: OutputStream, options!: TomlWriterOptions = TomlWriterOptions())
    public func write(doc: TomlDocument): Unit
    public func write(table: TomlTable): Unit
    public func flush(): Unit
    public func close(): Unit

    // 增量接口（与整树不可混用）
    public func startTable(path: TomlKeyPath, array!: Bool = false): Unit
    public func endTable(): Unit
    public func keyValue(key: TomlKeyPath, value: TomlValue): Unit
}
```

### 3. 输入层与字符模型

`TomlCharStream` 是内部类，不作为公开 API（与 `f_xml` 暴露 `RuneSource` 不同——TOML 解析器不需要外部自定义字符源）：

- 严格 UTF-8：输入流按固定块读取并解码，块边界残留不完整多字节序列留到下一块；拒绝 overlong、代理区、超过 `U+10FFFF`、截断序列，错误分类 `InvalidUtf8`，位置为已解码字符的行列。
- 文档开头至多一个 UTF-8 BOM（字节 `EF BB BF`）被忽略；`String` 入口开头的一个 `U+FEFF` 同样视为 BOM 忽略；其他位置的 `U+FEFF` 不是空白（在字符串/注释之外按 `Syntax` 报错）。
- 换行统一为 LF：输入层的 CRLF 视为一个换行并归一为 LF；孤立 CR 在结构位置与多行字符串中都按 `Syntax` 报错。这样多行字符串值与解析位置不受平台换行影响。
- 行列号：1-based；行从 0/1 起计数，列按 Unicode 标量值计数（Tab 计 1 列），换行后列重置为 1。错误定位使用归一化后的字符位置。
- 输入源：`parse(path)` 用 `std.fs.File` 并在 `finally` 关闭；`parse(input)` 不自动关闭调用方流；`TomlPullParser.close()` 在底层实现 `Resource` 时关闭。

### 4. 解析器设计

#### 4.1 表语义解析：内部状态机

这是本模块最容易出错的部分，使用独立的内部 `TomlTableResolver` 同时服务解析器与增量 Writer，避免两份冲突规则漂移。它维护表节点的**内部来源**（不是公开 `TomlTableKind`）：

| 内部来源 | 产生方式 | 说明 |
|---|---|---|
| Root | 文档根 | 只作为根；不能作表头路径 |
| HeaderImplicit | 表头/表数组路径的中间祖先 | 可后置显式 `[path]`，或被子表节继续使用 |
| HeaderExplicit | `[path]` 显式定义 | 不能再次 `[path]`；点分键不能穿越它 |
| Dotted | 点分键创建的中间表 | 可被点分键继续扩展；不能 `[path]` 重定义；可声明其子表 `[dotted.child]` |
| ArrayTable | `[[path]]` 对应的数组节点 | 每次 `[[path]]` 追加新元素；不能 `[path]` |
| ArrayElement | ArrayTable 中追加的元素表 | 子表归属最近元素；不可被点分键当作普通表穿越 |
| Inline | `{ ... }` 内联表 | 完全封闭；不能外部扩展；点分键/表头均不可穿越 |
| Scalar/Array | 非表值或普通数组 | 不能作为表路径继续；普通数组不能 `[[...]]` 扩展 |

求解规则：

1. **表头 `[path]` / `[[path]]`**：路径始终从根开始解析。中间段缺失时创建 `HeaderImplicit`；中间段若指向 `ArrayTable`（且非空）则进入其**最后一个 `ArrayElement`**；中间段指向 `Inline` 或标量/普通数组时报 `TableConflict`；中间段指向其他表（HeaderImplicit/HeaderExplicit/Dotted）允许继续。最终段为 `[path]` 时：缺失创建 `HeaderExplicit`；`HeaderImplicit` 提升为 `HeaderExplicit`；`HeaderExplicit`/`Dotted`/`ArrayTable`/`ArrayElement`/`Inline`/标量/普通数组均报 `TableConflict`。最终段为 `[[path]]` 时：缺失创建 `ArrayTable` 并追加 `ArrayElement`；已有 `ArrayTable` 时追加新元素；其他状态一律 `TableConflict`。
2. **键值 `k1.k2...kn = v`**：在当前表（表节最后打开的 `HeaderExplicit` 表或 `ArrayElement` 表）内解析。前 n-1 段依次查找：缺失创建 `Dotted` 子表；已有 `HeaderImplicit` 或 `Dotted` 表则进入（进入 `HeaderImplicit` 后将其标记为 `Dotted`，表示已由点分键定义，之后不能再显式 `[path]`）；已有 `HeaderExplicit`/`ArrayTable`/`ArrayElement`/`Inline`/标量/普通数组则报 `TableConflict`。最后一段若已存在（任意类型）报 `DuplicateKey`；否则插入值。值若是内联表，标记 `Inline` 且其内部点分键创建的表也带 `Inline` 语义，外部不可扩展。
3. **表节作用域**：TOML 的键值属于最近一次表头对应的表，表头路径不相对当前表而是从根开始；因此 `[a]` 后的 `[a.b]` 是根路径 `a.b`，而 `[a]` 与 `[b]` 是根下兄弟。根表只在第一个表头之前接收键值；一旦进入表节，后续键值不再回根表。
4. **隐式父表与后置显式定义**：`[a.b.c]` 创建 `HeaderImplicit` 的 `a`、`b` 和 `HeaderExplicit` 的 `c`；之后 `[a]` 合法（提升 `a`），`[a.b]` 也合法（提升 `b`），但 `[a.b.c]` 重复报冲突。对点分键定义表（`fruit.apple.color` 后 `fruit.apple` 为 `Dotted`）不能再 `[fruit.apple]`，但 `[fruit.apple.texture]` 合法。
5. **数组表归属**：`[[fruits]]` 的第一个元素后出现 `[fruits.physical]` 时，中间段 `fruits` 解析到 `ArrayTable` 的最后元素，`physical` 成为该元素的子表；下一个 `[[fruits]]` 追加新元素后，新元素有独立的键集合与子表状态，不会继承前一个元素的子表。
6. **来源到公开 DOM 种类的映射**：根 → `Root`；`[path]` 表 → `Standard`；`[[path]]` 元素 → `ArrayElement`；`{...}` 及其内部表 → `Inline`；`HeaderImplicit` 与 `Dotted` 在 DOM 中统一为 `Standard`（Writer 会为它们输出合法表头，语义不变）。

事件流**不发出隐式父表事件**，也不把子表节嵌套在前一个表节事件内；表节点的父子关系通过 `TomlKeyPath` 的绝对路径表达。这是为了允许"先 `[a.b]` 后 `[a]`"以及表数组归属等合法 TOML 顺序，同时保持事件流是文件顺序的线性表节流。DOM 构建器按绝对路径重建隐式父表。

#### 4.2 文档与语句扫描

`TomlParserEngine` 的顶层循环（概念）：

```
nextEvent():
  StartDocument
  StartTable([], Root)
  loop:
    跳过 ws/comment/newline
    EOF -> 关闭当前表节（若有）、EndTable([])、EndDocument
    '[' -> parseTableHeader (可选跳过)
    else -> parseKeyValue (~) -> emit KeyValue
```

- 空白只认空格 `U+0020` 与 Tab `U+0009`（与 TOML ABNF 一致，不接受其他 Unicode 空白）。
- 注释 `#` 到行尾或 EOF，注释内不允许裸控制字符（Tab 与 `U+0020`–`U+007E`、非 ASCII 允许；`U+007F` 不允许）。注释在解析中直接丢弃，不产生事件也不进 DOM。
- 键值与表头后必须有换行或注释再换行/EOF；同一行不允许再出现第二个语句；分号不是分隔符。
- 表头 `[` 与 `[[` 必须相邻无空格；`[ [a] ]` 非法。表头内允许空格环绕键路径；`]` 后只允许空白/注释/换行/EOF。

#### 4.3 键解析

- 裸键：`[A-Za-z0-9_-]+`（ASCII，大小写敏感；非 ASCII 必须加引号）。
- 引号键：单行基本字符串或单行字面字符串（允许空串），复用字符串解析器；多行引号字符串不可作键。
- 点分键：段之间允许空格/Tab 环绕点号；每个段独立解码；空段（如 `a..b` 或 `.a`）非法；段数计入 `maxNestingDepth`。
- 解析结果统一为 `TomlKeyPath`。

#### 4.4 值解析

按首字符分派并先做精确词法校验，再构造 `TomlValue`：

- **基本字符串**：单行 `"` / 多行 `"""`。转义集合 `\b \t \n \f \r \" \\ \uXXXX \UXXXXXXXX`；`\u` 必须 4 位十六进制、`\U` 必须 8 位十六进制，码点拒绝代理区 `D800–DFFF` 与 `> U+10FFFF`。未转义控制字符禁止（Tab 允许；`U+007F` 禁止）；单行不允许换行。多行紧跟开定界符的第一个换行被裁掉；行尾反斜杠（后可跟空格/Tab 再换行）连同换行与后续空白/换行一起吞掉；`"""` 前 1~2 个 `"` 作为内容（连续 4/5 个引号合法，6 个及以上报错）。
- **字面字符串**：单行 `'` / 多行 `'''`；不做反斜杠转义；控制字符限制同基本字符串；多行首换行裁剪，同样处理结尾 4/5/6+ 个引号；反斜杠是普通字符。
- **整数**：见规格；十进制可选 `+`/`-`，`0x`/`0o`/`0b` 无符号。下划线只允许在两个数字之间。解析为任意精度中间值后检查 Int64 范围，溢出 `InvalidValue`。
- **浮点数**：先按 TOML 词法验证（必须有小数部分或指数部分、前导零规则、下划线位置、小写 `inf`/`nan` 及符号），再用 `Float64.parse`（经 `cangjie-doc-lookup` 核对的行为）转换并检查：有限字面量得到非有限值时按溢出报 `InvalidValue`；保留 `-0.0`；`nan` 规范化为 `Float64.NaN`，写出统一 `nan`。
- **布尔**：仅精确 `true` / `false`。
- **日期时间**：用确定性模式（数字位数与分隔符）识别四种形式，而不是用宽松日期库：
  - `YYYY-MM-DD`、`YYYY-MM-DD[Tt ]HH:MM:SS[.fraction]`、`HH:MM:SS[.fraction]`、带 `Z/z/±HH:MM` 的偏移形式；
  - 校验公历日期（含闰年）、月 1–12、日合法、时 0–23、分 0–59、秒 0–60（兼容 RFC 3339 闰秒语法，不判定闰秒表）、偏移时 0–23 / 分 0–59；小数秒 `fraction` 至少 1 位数字，保留原串；
  - `T`/`t`/空格分隔符统一构造对应值类型，`offsetMinutes` 由符号/时/分计算；本地形式不带偏移。
- **数组**：`[` 后允许空白/换行/注释；元素递归解析，逗号分隔，允许尾随逗号；空数组合法；元素异质允许；数组嵌套深度计入 `maxNestingDepth`。
- **内联表**：`{` 后仅允许单行空白；键值对以逗号分隔，禁止尾随逗号与结构内换行；空内联表合法；内部键值走与顶层相同的键/点分键/重复键规则，但表种类为 `Inline` 且不可外部扩展；嵌套数组/多行字符串内部允许其自身文法允许的换行。
- 所有值解析结束后必须确认后继字符合法（顶层键值后为注释/换行/EOF；数组内为逗号/`]`/空白/注释/换行；内联表内为逗号/`}`/空白），否则 `Syntax`。

#### 4.5 字符限制与安全上限

- `maxNestingDepth`：默认 256；同时约束数组/内联表的值递归深度与表头/点分键的路径段数。每进入一层数组或内联表、或路径段数超过上限即 `LimitExceeded`。解析使用带深度计数的显式检查，不依赖无限递归；超深（10000 层）必须在超限处抛异常，不能栈溢出。
- `maxStringBytes`：默认 16 MiB；按字符串值与引号键**解码后**的 UTF-8 字节数累计，在追加字符/转义结果时检查。超限 `LimitExceeded`。
- 限制状态属于解析器实例（`TomlParserOptions` 传入），无全局可变状态；并发解析互不影响。
- 字符串/键插值构造使用 `f_base.StringGenerator`（UTF-8 字节缓冲，避免 `String +` 的二次拷贝）；输入扫描按块读取，不把整个输入流一次性读入内存。
- 事件模式下解析器仍保留表结构与每个表的键集合（重复键检测必需），但不保留值；DOM 模式由 `DomBuilder` 持有全部值。`skipTable` 跳过期间仍推进扫描并校验语法/冲突，只是抑制事件分发。

#### 4.6 事件语义与 `skipTable()`

- 根：`StartDocument` → `StartTable([], Root)`；EOF 时若当前有表节先 `EndTable(cur)`，再 `EndTable([])` → `EndDocument`。
- 表节：每个 `[path]` 发出 `StartTable(path, Standard)`，`[[path]]` 每次追加发出 `StartTable(path, ArrayElement)`；遇到下一个表头前先发前一个表节的 `EndTable(prev)`。表节不互相嵌套发出（即使路径是父子），根表事件始终作为唯一外层。
- 键值：`KeyValue(absolutePath, value)`；绝对路径 = 当前表路径 + 点分键段。表数组中同一路径的不同元素通过事件顺序与当前表节区分，路径不包含元素下标。
- `skipTable()`：仅允许在刚产出 `StartTable` 后调用（否则抛 `TomlException`）。非根表节：继续扫描并校验，直到下一个表头不是当前路径的后代；跳过期间键值与后代表节事件均不发出；恢复时先发出当前表的 `EndTable`，随后正常处理那个非后代表头事件。根表节：跳过全文档内容，最后发出 `EndTable([])` 与 `EndDocument`。表数组当前元素的路径等于当前 `ArrayElement` 路径，因此下一个 `[[同路径]]` 是兄弟元素而不是后代，必须停在该事件之前。
- 推模式 `TomlAction`：`Stop` 在任意回调返回后立即停止读取与分发；`SkipTable` 只在 `onStartTable` 返回时有意义，其他回调返回视同 `Continue`（实现里集中由 dispatch 处理，不在接口层决定）。`TomlParser.parse(input, onEvent)` 的 lambda 返回 `TomlAction`，与 `handler` 走同一 dispatch。

#### 4.7 `TomlDomBuilder` 与解析入口

- `TomlDomBuilder` 是内部事件处理器：收到 `StartTable(Standard)` 时按绝对路径从根解析，缺失中间表创建 `Standard` 表，终点创建或复用已有 `Standard`（隐式父表被后置显式定义时不重复建节点）；`StartTable(ArrayElement)` 在路径终点取得/创建表数组（数组元素均为 `ArrayElement` 表），追加新元素；`KeyValue` 解析绝对路径、缺失中间表创建 `Standard`、最后一段写入；`EndTable` 不需要修改 DOM（路径解析按"最后一个数组元素"完成）。
- `TomlDocument.root` 是 `Root` 表；DOM 表项顺序按首次出现位置保留：`[[a]]` 的数组项在首次出现处，后追加元素只追加到数组内；`fruit.apple.color` 先创建 `fruit`/`apple` 表项，后续扩展复用。
- `TomlParser.parse(text)` 走内部字符源（已解码，不做字节嗅探）；`parse(bytes)`/`parse(input)` 走字节严格解码；`parse(path)` 内部 `File` + `try/finally` 关闭。DOM 入口不经过推模式回调，直接以拉模式循环喂给 `DomBuilder`；`Stop` 语义不适用于 DOM 入口。

### 5. Writer 设计

#### 5.1 整树写出

`TomlWriter.write(doc)` 调用 `writeTableContent(root, path=[], mode=Root)`；`write(table)` 把传入表当作文档根（不要求其 `kind` 为 `Root`，但嵌套出现 `Root` 值仍非法）。算法：

1. **校验**：遍历 DOM，维护引用身份栈检测循环引用；每个表检查 entries 中键不重复；按 §5.2 判定值上下文与表节上下文中的表种类；违规抛 `TomlException(kind: WriterState)`。
2. **当前表内容顺序**：先按 entries 顺序写出所有非"表节型"表项（标量、数组、内联表：`key = value\n`），再按 entries 顺序写出所有表节型表项（`Standard` 表头、`ArrayElement` 表数组）。这保证同一表头的键值都在其任何子表头之前，且不破坏同类表项的相对顺序。
3. **表头路径**：子表头 `[parent.key]`、`[[parent.key]]` 由根路径拼接并用键段转义生成；`Standard` 表自身输出表头及其内容（空表也输出表头）；一个数组元素中的子表在下一个元素之前输出（`[parent.child]` 仍归属最近元素）。
4. **数组表**：表项值为 `ArrayValue` 且元素全部为 `TableValue(ArrayElement)`（非空）时按 `[[path]]` 逐元素展开；空数组输出 `key = []`。若数组含任意 `ArrayElement` 但混有其他值，或 `ArrayElement` 出现在内联/数组值嵌套中，抛 `WriterState`。
5. **值上下文**：内联表、数组内嵌表一律按 `{ ... }` 输出（不输出表头）；`TableValue` 为 `Root`/`ArrayElement` 出现在值上下文时报 `WriterState`；`TableValue(Inline)` 作为表项时输出 `key = { ... }`，不产生表头。

#### 5.2 格式与转义

- 键段：匹配 `[A-Za-z0-9_-]+` 原样输出，否则输出基本字符串（复用字符串转义，含空串 `""`、引号、反斜杠、控制字符、点号/空格）。
- 字符串：统一基本字符串输出；控制字符 `\b \t \n \f \r` 与 `\"`、`\\` 转义，其余 `U+0000`–`U+001F` 与 `U+007F` 用 `\uXXXX` 转义（大写/小写数字由实现固定并由测试锁定）；非 ASCII 原样 UTF-8。
- 整数：`Int64.toString()` 十进制。
- 浮点：独立格式化辅助 `formatFloat(Float64)`，保证解析往返：有限整数值必须带 `.0`，`NaN` → `nan`，正/负无穷 → `inf`/`-inf`，负零 → `-0.0`；使用最短可往返十进制/指数形式（实现时以 `Float64.parse(formatFloat(x))` 位级/语义往返测试锁定；不依赖区域设置）。
- 布尔：`true` / `false`。
- 日期时间：`TomlDate`/`TomlTime` 等 `toString` 零填充：年 4 位、月日时分秒 2 位，小数秒只在非空时附 `.fraction`；偏移为 0 输出 `Z`，否则 `±HH:MM`；Writer 校验字段范围（非法字段抛 `InvalidValue`）。
- 行分隔：`TomlWriterOptions.newline` 仅 `"\n"` / `"\r\n"`，在 writer 构造时校验，否则 `WriterState`；顶层项/表头之间用所选换行；`trailingNewline` 为 true 且输出非空时末尾加所选换行，空文档输出空文本；`spacesAroundEquals` 控制 `=` 两侧是否各一个空格（默认 ` = `，false 时 `=`）。
- 选项的 `toString`/文档序列化使用默认 writer 选项。

#### 5.3 缓冲与生命周期

- 内部使用 UTF-8 字节累积缓冲（`StringGenerator` 或私有等价缓冲），达到阈值（参考 `f_xml` 的 16 KiB）批量 `OutputStream.write`；`flush()` 冲刷自有缓冲后调用 `output.flush()`；`close()` 冲刷、flush，并在 `output` 实现 `Resource` 时关闭；关闭后再调用任何写入/`flush` 抛 `WriterState`（`close()` 幂等）。
- 整树 `write` 同一 writer 只能调用一次；整树与增量互斥，混用立即 `WriterState`。
- `TomlWriterOptions` 默认 `trailingNewline = true` 使文件以换行结尾；`TomlDocument.toString()` 采用相同默认输出。

#### 5.4 增量写入状态机

增量接口面向大配置/流式导出，不先构造 DOM：

- 初始帧为隐式根表；维护当前表帧栈与共享 `TomlTableResolver` 的表状态（与解析器同一套表冲突规则）。`startTable(path, array)` 的 `path` **相对当前表**：压栈并写出 `[父路径.相对路径]` 或 `[[父路径.相对路径]]` 表头；`array = true` 表示新数组元素（仅当该路径当前为 `ArrayTable` 或首次创建时允许，重复调用追加元素），`array = false` 表示标准表（重复表头/与数组/标量冲突报 `WriterState`）。
- `keyValue(key, value)` 相对当前表写入 `key = value`；值必须能内联表示（`TableValue(Standard/Inline)` 在值位置按内联输出，`Root`/`ArrayElement` 出现在值内报 `WriterState`）。当前表一旦 `startTable` 开启过子表即被"封口"，`endTable()` 回到父表后不得再写父表键值（TOML 语法上父表已结束），否则 `WriterState`。
- `endTable()` 弹出当前非根表帧；无表可弹报 `WriterState`；`close()` 时仍有未闭合表帧报 `WriterState`。每次写表头前若前一个表节有内容，按换行规则分隔；根表键值必须先于任何 `startTable`。
- 增量写出的表/键在 schema 中登记，重复键与重复表头规则与整树校验一致；`TomlWriter` 不自动输出尾随换行直到 `close()`，由选项决定。

### 6. 错误、分类与消息

| 场景 | `TomlErrorKind` | 位置 |
|---|---|---|
| 结构语法（缺 `=`、缺逗号、未闭合字符串/数组、非法表头、孤立 CR、错误后续字符） | `Syntax` | 当前 token 起点或检测点 |
| 同表重复键（含点分键末段重复） | `DuplicateKey` | 重复键起点 |
| 表头重复、点分键/表头互踩、表数组与表/标量/普通数组冲突、扩展内联表 | `TableConflict` | 冲突路径/表头起点 |
| 非法数字/转义/Unicode 标量、整数溢出、浮点上溢、非法日期时间、值类型校验失败 | `InvalidValue` | 值起点或具体非法字符 |
| UTF-8 解码失败（截断/overlong/代理区/超范围） | `InvalidUtf8` | 坏字节对应行列 |
| 超深嵌套、超长字符串/键 | `LimitExceeded` | 进入超限层级或超限字符处 |
| Writer 状态（混用、关闭后调用、未闭合表、重复表头、重复键、非法 DOM 结构/循环） | `WriterState` | `0/0` |

消息一律中文并带位置后缀（除 `0/0`）；`TomlException` 构造时由内部 helper 统一拼接。所有入口（pull/push/DOM/writer）对同一错误给出一致分类与位置。

### 7. 依赖、工程登记与兼容性

- **模块依赖**：`f_toml/cjpm.toml` 仅含 `"fountain::f_base" = {path = "../f_base"}`；包配置、编译选项（`--dy-std -O2`）与平台 target 块直接对齐 `f_xml/cjpm.toml`（不含 `charset4cj`），`version` 与当前根 `cjpm.toml` 同步（当前 1.3.2030）。
- **目录布局**：`f_toml/src/` 单包 `fountain::f_toml`，按职责拆文件（异常/选项、值/日期时间/键路径、表/数组/文档、事件、字符源、扫描/值解析、表状态、解析引擎、拉解析器、DOM 构建器、Parser、Writer）；测试与实现同目录 `*_test.cj`。所有 `.cj` 含 Apache-2.0 头，LF 换行。
- **根工程登记**：根 `cjpm.toml` 增加 `fountain::f_toml` path 依赖；`.modules` 的 `[include]` 增加 `f_toml`；根 `README.md` / `README_en.md` 的「文档与格式 / Documents & formats」类别与详细文档章节加入 `f_toml`；模块 README 中英成对维护。依赖关系图按 `docs/模块依赖图/README.md` 的脚本重新生成（若脚本可运行）。
- **兼容性**：全部为新增公开 API，不影响任何既有模块；`f_toml/doc/spec/add-f-toml/` 保留四件套副本（`openspec/` 被忽略）。
- **核心内部复用**：`f_base` 的 `BaseException` / `StringGenerator`；不把 `f_xml` 当运行时依赖（仅借鉴其 API 风格与实现经验，代码独立）。

### 8. 测试策略（严格 TDD）

- **测试布局**：`f_toml/src/*_test.cj`，按 `f_xml` 的 `@Test` 风格；每项任务先用会失败的用例钉住行为，再写最小实现，测试失败原因必须是功能未实现/断言不满足，不是编译错误。
- **覆盖矩阵**：
  - 语法：空/仅注释/BOM/CRLF/孤立 CR；裸键/引号键/点分键/空键；表、隐式父表、后置显式表、表数组、数组表子表、全部冲突组合；四种字符串（转义、Unicode、多行裁剪、续行、引号串）；整数/浮点边界与溢出、布尔、四种日期时间（含闰年/非法范围/小数秒/偏移）；数组（多行、注释、尾随逗号、异质、缺失逗号）；内联表（空、嵌套、单行约束、尾随逗号、不可扩展）。
  - 事件：事件顺序与绝对路径、根/标准/数组元素表节、`skipTable`（子表、表数组兄弟、根、非法调用）、`Stop`、推拉三路日志逐行一致、`parse(input/bytes/text/path)` 一致、`parse(path)` 异常关闭。
  - Writer：键/字符串转义、全部标量与特殊浮点、数组/内联表、表顺序与表数组、空文档/空表、`TomlWriterOptions` 各组合、重复键/循环/非法 DOM、增量表数组/封口/未闭合/混用、缓冲与关闭生命周期。
  - 上限：`maxNestingDepth` 边界与 10000 层输入不栈溢出、`maxStringBytes` 边界；错误位置行列号与分类。
  - 往返：综合文档 `parse → write → parse → write` 文本稳定、语义一致。
- **执行环境**：WSL Ubuntu-24.04，先 `source /mnt/d/docs/work/cangjie/cangjie.sh`；模块内 `cjpm build`、`cjpm test`；完成后按仓库门禁做受影响模块与全量回归、`fboot build` / 可行时的全量测试，并提交前统一 LF。
- **验证**：`openspec validate add-f-toml --strict`；`openspec verify`（CRITICAL 清零）；`doc/spec/add-f-toml/` 与最终 OpenSpec 产物保持一致。

## Migration Plan

本次是纯新增模块，无数据迁移。上线顺序：先完成模块代码与测试并跑绿，再登记根 `cjpm.toml`/`.modules`/README，最后同步规格副本。回滚时移除 `f_toml/` 目录与根 `cjpm.toml`/`.modules`/README 的登记即可，不影响其他模块。分支 `feature/f_toml` 不自动合并或推送，交付前由用户确认合并流程。

## Risks / Trade-offs

- **TOML 表语义的边界组合很多** → 用独立 `TomlTableResolver` 集中规则并用冲突矩阵测试覆盖；`HeaderImplicit`/`Dotted`/`ArrayTable` 的来源区分在解析器和增量 Writer 共用，降低两套逻辑漂移。
- **事件流是文件顺序的表节流，而非逻辑父子嵌套** → 文档与规格明确说明绝对路径语义和表节关闭顺序；DOM 构建器按路径重建树；推拉一致性测试锁定不得随意改成嵌套形态。
- **TOML 内联表与数组换行例外规则易实现错** → 按 TOML 1.0 语法显式测试：内联表结构禁止换行/尾随逗号，但嵌套数组/多行字符串按值自身规则允许换行。
- **浮点格式化与 `Float64.parse` 的舍入/区域行为** → 实现前用 `cangjie-doc-lookup` 核对；以最短可往返、`1.0`/`-0.0`/`inf`/`nan` 及随机/边界往返测试锁定；不依赖平台默认格式。
- **注释与格式不保留** → 明确写入非目标；配置编辑类调用方若需要保留注释，应使用原始文本或后续独立变更，不影响语义 DOM 能力。
- **`skipTable` 仍校验被跳过内容** → 语义严格优先；如果后续性能场景需要完全跳过校验，需另开设计，不静默改变当前「非法输入仍报错」的契约。
- **性能未设门禁** → 事件模式不建 DOM、Writer 缓冲批量写先保证；性能基线留待后续独立变更，避免无实测依据的优化。

## Open Questions

无阻塞性开放问题。以下为已按合理假设确定、评审时请确认的取舍：

1. 文档开头接受一个 UTF-8 BOM 并忽略（TOML 规范未显式要求，但常见文件带 BOM；如需严格拒绝可改为选项）。
2. 注释不进入 DOM、不参与写出（语义解析优先；保留注释需额外格式化模型）。
3. 秒允许 `0..60`（兼容 RFC 3339 闰秒语法，不查闰秒表）；若要求严格 `0..59` 可在评审中调整。
4. 增量 Writer 的 `startTable` 路径相对当前表、父表开启子表后不可回写键值（与 TOML 语法一致的最简状态机）。
