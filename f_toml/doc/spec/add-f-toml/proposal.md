# Proposal: 新增 f_toml 通用 TOML 1.0 解析与生成模块

## Why

fountain 目前没有 TOML 解析与生成能力：仓库内 `f_app` 处理 `cjpm.toml` 仍靠字符串扫描、定位和替换，仓颉标准库与 stdx 文档中也没有现成的 TOML 解析库。TOML 已是配置文件和工程清单的主流格式，需要一个不绑定任何业务 schema 的通用模块，统一提供「严格语法解析 → 事件流 / DOM → 序列化」能力。

`f_xml` 已验证「拉模式唯一内核 + 推模式转译 + DomBuilder + Writer」的架构，以及 OpenSpec 六步与严格 TDD 的交付方式。`f_toml` 沿用同一范式，行为依据锁定为 TOML v1.0.0 规范，不引入第三方解析依赖。

## What Changes

- 新增 `fountain::f_toml` 模块（目录 `f_toml/`，动态库，`f_base` 单依赖，Apache-2.0 文件头），补齐 `f_toml/cjpm.toml`、中英 README 与模块设计/规格副本。
- 新增 TOML v1.0.0 严格解析能力：UTF-8 输入与可选首部 BOM、注释、空白与 CRLF、裸键/引号键/点分键、标准表与表数组、基本/字面/多行字符串、整数、浮点数（含 `inf`/`nan`）、布尔、四种日期时间、数组与内联表；检测重复键、表冲突、非法转义/数值/日期，错误统一带 1-based 行列号与分类 `TomlErrorKind`。
- 新增安全上限：可配置 `TomlParserOptions`，至少覆盖嵌套深度与单个字符串字节数，超限抛 `TomlException`（`LimitExceeded`），防止超深嵌套与超大值耗尽栈/内存；解析器实例级计数，无全局状态。
- 新增 DOM 模型：`TomlDocument`、`TomlTable`、`TomlTableKind`、`TomlEntry`、`TomlArray`、`TomlValue`、`TomlKeyPath` 与日期时间值类型；保留键与表项的插入顺序，提供按键/路径查询、表/数组取值、构造与序列化入口。
- 新增事件流模型：`TomlEvent`（文档/表节/键值/结束）、`TomlAction`、`TomlEventHandler`；`TomlPullParser` 为唯一解析内核，提供 `nextEvent()`、`skipTable()`、`close()`；`TomlParser` 提供推模式多回调、单回调 lambda，以及 `InputStream` / `Array<Byte>` / `String` / `Path` 建 DOM 的重载。
- 新增生成器 `TomlWriter`：整树（`TomlDocument` / `TomlTable`）与增量（`startTable` / `endTable` / `keyValue`）两种写法，输出 UTF-8；默认 LF、尾随换行、`=` 两侧带空格，可通过 `TomlWriterOptions` 调整换行与格式；整树与增量不可混用，非法 DOM/写入状态抛 `TomlException`（`WriterState`）。
- 工程登记：根 `cjpm.toml` 增加 `fountain::f_toml` path 依赖，`.modules` 的 `[include]` 加入 `f_toml`，根 `README.md` / `README_en.md` 的模块表与详细文档章节同步登记；全部新增 `.cj` 文件带 Apache-2.0 头。

## Capabilities

### New Capabilities

- `f-toml/syntax`: TOML v1.0.0 文档语法与值类型校验、键/表/数组语义、错误行列号与安全上限。
- `f-toml/dom`: TOML 值模型、键路径、有序 DOM（表/数组/内联表/表数组）及查询与构造契约。
- `f-toml/stream`: 拉模式事件流、推模式回调、表节事件语义、`skipTable()`、推拉事件日志一致性。
- `f-toml/writer`: 整树与增量 TOML 生成的转义、格式、表节排序、状态校验与输出缓冲契约。

### Modified Capabilities

无。本变更只新增 `f_toml` 模块及其登记，不改动既有模块的公开行为。

## Impact

- **新增代码**：`f_toml/src/*.cj`（解析器、DOM、事件流、Writer 与对应 `*_test.cj` 单元测试）；`f_toml/cjpm.toml`、`f_toml/README.md`、`f_toml/README_en.md`。
- **规格与设计落盘**：`f_toml/doc/spec/add-f-toml/`（`proposal.md`、`specs/f-toml/*/spec.md`、`design.md`、`tasks.md`）。`openspec/` 在 `.gitignore` 中，本地工作副本不随代码入库。
- **仓库登记**：根 `cjpm.toml`、`.modules`、根 `README.md`、根 `README_en.md`。
- **依赖**：仅依赖 `fountain::f_base`（`BaseException`、`StringGenerator` 等）；不依赖 `f_xml`、`f_io`、`charset4cj`，不新增第三方依赖。
- **对外 API**：全部为新增公开类型与函数；当前无既有 `f_toml` 调用方，不存在兼容性破坏。
- **既有模块**：不改 `f_app` 的 `cjpm.toml` 编辑逻辑（不在本次范围），也不改其他模块。
- **文档**：新增模块中英 README；根 README 中英同步；规格副本随代码入库。

## Out of Scope

- **TOML 1.1 特性**：不实现 `\e`、`\xHH`、多行内联表、内联表尾随逗号等 1.0 之外的扩展；行为以 TOML v1.0.0 为准。
- **格式与注释保留**：解析器接受并忽略注释，DOM/Writer 不保留原始注释、空白、缩进、键的原始引号形式或 `=` 两侧空格；Writer 输出规范化的合法 TOML，只保证语义等价的往返。
- **Schema 映射 / 序列化框架**：不做结构体自动映射、类型强制转换（如数字转字符串）、默认值、环境变量展开或验证规则。
- **时间库互操作**：日期时间以 TOML 值类型保存（保留日期/时间/偏移/小数秒精度），不转换为 `std.time` 或 `f_time` 类型。
- **性能门槛**：本次不设吞吐/内存基线门禁；事件模式不建 DOM 的结构先落地，后续需要时再单独做性能变更。
- **修改 `f_app`**：不把现有 `cjpm.toml` 字符串处理改造成使用 `f_toml`，留待后续独立变更。
