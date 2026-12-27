# f_toml

通用 **TOML v1.0.0** 解析与生成模块。不绑定任何业务 schema：配置文件、工程清单、工具链输入，只要符合 TOML 1.0，都可以用同一套「事件流 / DOM / 序列化」能力处理。

## 依赖

```
f_toml
├── f_base               BaseException / StringGenerator
└── std.io / std.fs      输入输出流、文件与路径
```

- 输入输出均为 UTF-8；不依赖 `f_xml`、`f_io` 或第三方库。

## 构建与测试

```bash
# WSL Ubuntu-24.04
source /mnt/d/docs/work/cangjie/cangjie.sh
cd f_toml
cjpm build
cjpm test
```

## 能力概览

- **解析**：严格 TOML v1.0.0 语法与值类型、表/点分键/表数组语义、行列号错误定位、安全上限。
- **事件流**：`TomlPullParser`（拉模式）+ `TomlParser.parse(...)` 推模式回调。
- **DOM**：`TomlDocument` / `TomlTable` / `TomlArray` / `TomlValue`。
- **生成**：`TomlWriter` 整树与增量写出。

## 输入与字符串/键

- 输入必须是严格 UTF-8；文档开头至多一个 UTF-8 BOM 被忽略。
- 换行接受 LF / CRLF 并归一为 LF；孤立 CR 报 `Syntax`。
- 行列号为 1-based，按 Unicode 标量值计数（Tab 计 1 列）。
- 键段为裸键 `[A-Za-z0-9_-]+` 或基本/字面引号字符串；空引号键合法；点分键点号两侧允许空白，空段非法。
- 基本字符串支持 `\b \t \n \f \r \" \\ \uXXXX \UXXXXXXXX`，非法转义/代理区/越界码点报 `InvalidValue`；字面字符串不做转义。
- 多行基本/字面字符串裁剪紧跟开定界符的首换行；多行基本字符串支持行尾反斜杠续行；结尾连续 3 个引号关闭、4/5 个引号含 1/2 个内容引号、6 个以上报错。
- 字符串与引号键解码后的 UTF-8 字节数受 `TomlParserOptions.maxStringBytes` 限制，超限报 `LimitExceeded`。

## 表、表数组与点分键

- 标准表 `[a.b]` 可从根路径指向隐式父表；隐式父表之后可用 `[a]` 显式定义，同一表不可重复定义。
- 表数组 `[[a.b]]` 每次出现向数组追加一个新表元素；后续子表 `[a.b.child]` 归属到最近一次追加的元素，不泄漏到下一元素。
- 点分键 `a.b = 1` 创建并定义中间表；由点分键定义的表不能再被 `[a.b]` 重定义，但其子表可声明为 `[a.b.child]`。
- 点分键不能穿过已用表头定义的表、内联表、表数组或标量；表头不能穿过标量/普通数组/内联表。
- 表与表数组、标量/普通数组互踩冲突一律报 `TableConflict`；同一表重复键报 `DuplicateKey`。

## 值类型语法

- 整数：十进制可带 `+`/`-`，`0x`/`0o`/`0b` 无符号；下划线只能在数字之间；十进制禁止冗余前导零；必须落在 Int64 范围。
- 浮点：必须有小数部分或指数部分；支持下划线、`inf`/`+inf`/`-inf`/`nan`/`+nan`/`-nan`（仅小写）；有限字面量溢出 binary64 报 `InvalidValue`；`-0.0` 保留符号。
- 布尔：仅 `true` / `false`。
- 日期时间：偏移日期时间（`Z`/`z`/`±HH:MM`）、本地日期时间、本地日期、本地时间；分隔符支持 `T`/`t`/空格；校验公历闰年与时分秒（秒允许 `0..60`）；小数秒数字串原样保留。
- 数组：可跨行、可带注释与尾随逗号，元素异质；缺少逗号/非法后继报 `Syntax`；嵌套深度受 `maxNestingDepth` 限制。
- 内联表：`{...}` 自身结构禁止换行、注释与尾随逗号（嵌套数组/多行字符串内部允许换行）；支持点分键与嵌套；内联表定义后不可外部扩展。

## 事件流与解析入口

```cangjie
import fountain::f_toml.*

// 拉模式：逐事件处理，不建 DOM
let parser = TomlPullParser(File("config.toml", OpenMode.Read))
while (let Some(event) <- parser.nextEvent()) {
    match (event) {
        case TomlEvent.KeyValue(path, value) => println("${path}: ${value}")
        case _ => ()
    }
}
parser.close()
```

- `TomlEvent`：`StartDocument` / `StartTable(path, kind)` / `KeyValue(absolutePath, value)` / `EndTable(path)` / `EndDocument`。
- 根表始终以 `StartTable([], Root)` 开始、`EndTable([])` 结束；表节事件按文件顺序平铺，前一个表节在下一个表头前结束，隐式父表不发事件。
- `skipTable()` 只能在刚收到 `StartTable` 后调用：跳过当前表剩余内容及其后代表节，仍发出匹配的 `EndTable`；表数组停在下一个同路径元素之前。
- 推模式：`TomlParser.parse(input, handler)`（`TomlEventHandler` 方法均有默认 `Continue` 实现）或 `TomlParser.parse(input, onEvent)` 单回调；`TomlAction.Stop` 立即终止，`SkipTable` 在 `onStartTable` 返回时等价于拉模式 `skipTable()`。
- DOM 入口：`TomlParser.parse(input / bytes / text / path)`；`parse(path)` 负责关闭文件，其余入口不关闭调用方流。推/拉事件日志逐行一致。

## Writer 整树生成

```cangjie
let output = ByteBuffer()
let writer = TomlWriter(output)
writer.write(doc)
writer.close()
```

- 默认输出格式：LF 换行、尾随换行、` = ` 两侧空格；可用 `TomlWriterOptions(newline: "\r\n", trailingNewline: false, spacesAroundEquals: false)` 调整；`newline` 仅接受 `"\n"` 与 `"\r\n"`。
- 键段匹配 `[A-Za-z0-9_-]+` 原样输出，否则使用基本字符串引号与转义；字符串控制字符转义为 `\b \t \n \f \r` 或 `\uXXXX`；非 ASCII 原样输出。
- 浮点使用最短可往返表示，整数值带 `.0`，`-0.0`、`inf`、`-inf`、`nan` 按规范输出；日期时间校验字段范围后输出规范文本。
- 表内容先输出非表项键值，再按原相对顺序输出 `[table]` 表头与 `[[array-table]]` 表数组；值位置的表一律输出为 `{ ... }` 内联表。
- 写出前校验重复键、循环引用、非法表种类组合与非法日期时间字段；错误分类为 `WriterState` 或 `InvalidValue`。
- `flush()` 冲刷缓冲并调用底层 flush；`close()` 关闭底层 `Resource`；关闭后再写入/`flush` 抛 `WriterState`；同一 Writer 整树只能写出一次。

## Writer 增量写入

```cangjie
let writer = TomlWriter(output)
writer.keyValue(TomlKeyPath(["title"]), TomlValue.StringValue("demo"))
writer.startTable(TomlKeyPath(["server"]))
writer.keyValue(TomlKeyPath(["host"]), TomlValue.StringValue("a"))
writer.startTable(TomlKeyPath(["tls"]))
writer.keyValue(TomlKeyPath(["enabled"]), TomlValue.BooleanValue(true))
writer.endTable()
writer.endTable()
writer.startTable(TomlKeyPath(["items"]), array: true)
writer.keyValue(TomlKeyPath(["id"]), TomlValue.IntegerValue(1))
writer.endTable()
writer.close()
```

- 初始当前表为隐式根表；`startTable(path, array)` 的 `path` 相对当前表，写出绝对路径表头（`[]` 或 `[[]]`）；`endTable()` 回到父表；`keyValue(key, value)` 写当前表的相对键值（可为点分键）。
- 当前表一旦开启子表即封口，回到该表后不能再写键值；关闭时仍有未闭合表、重复表头/键、与整树写出混用、关闭后再调用均报 `WriterState`。
- 值位置的表一律内联输出；日期时间等非法值按 `InvalidValue` 拒绝；增量输出与等价 `TomlDocument` 整树输出保持一致。

## 公共模型

- `TomlDocument`：非可空 `root: TomlTable`，提供 `get(key)` / `getPath(path)`。
- `TomlTable`：`kind: TomlTableKind`（`Root` / `Standard` / `ArrayElement` / `Inline`）与有序 `entries`；`set` 对已有键原位覆盖，`keys()` 保留插入顺序。
- `TomlArray`：有序异质 `items`，`add` 链式追加，越界 `get` 返回 `None`。
- `TomlValue`：十种分支，`StringValue` / `IntegerValue` / `FloatValue` / `BooleanValue` / 四种日期时间 / `ArrayValue` / `TableValue`。
- 日期时间：`TomlDate`、`TomlTime`、`TomlOffsetDateTime`、`TomlLocalDateTime`、`TomlLocalDate`、`TomlLocalTime`；偏移为 0 输出 `Z`，小数秒原串保留。
- `TomlKeyPath`：有序键段路径，相等性按段比较，`toString()` 输出点分键（必要时加引号转义）。
- 错误：`TomlException <: BaseException` 带 `line` / `column`（1-based）与 `TomlErrorKind`。

```cangjie
import fountain::f_toml.*

let doc = TomlDocument()
doc.root.set("server", TomlValue.TableValue(TomlTable()))
if (let Some(server) <- doc.root.table("server")) {
    server.set("port", TomlValue.IntegerValue(8080))
}
let port = doc.getPath(["server", "port"])
```

---

## 其他公开 API

以下声明未在上文展开，按「模块级 / 类型」分组列出（`extend` 里的成员归到被扩展的类型）；完整语义见 `src/` 下对应文件。

- 模块级：`TomlEntry`（struct）
- `TomlArray`：`size`（func）
- `TomlDate`：`let day: Int64`、`let month: Int64`、`let year: Int64`
- `TomlKeyPath`：`isRoot`（func）、`let segments: Array<String>`
- `TomlLocalDate`：`let date: TomlDate`
- `TomlLocalDateTime`：`let date: TomlDate`、`let time: TomlTime`
- `TomlLocalTime`：`let time: TomlTime`
- `TomlOffsetDateTime`：`let date: TomlDate`、`let offsetMinutes: Int64`、`let time: TomlTime`
- `TomlTable`：`contains`（func）
- `TomlTime`：`let fraction: String`、`let hour: Int64`、`let minute: Int64`、`let second: Int64`
