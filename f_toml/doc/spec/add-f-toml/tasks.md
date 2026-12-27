# Tasks

> 变更：`add-f-toml` ｜ 分支：`feature/f_toml`（工作树 `.worktrees/f_toml`）
>
> 全程严格 TDD：每条任务先写失败用例并确认失败原因正确（Red）→ 最小实现（Green）→ 重构（Refactor）→ 跑绿才勾选。
> 构建/测试在 WSL Ubuntu-24.04 执行：先 `source /mnt/d/docs/work/cangjie/cangjie.sh`，模块目录 `f_toml/` 下运行 `cjpm build` / `cjpm test`。
> 新增 `.cj` 文件一律带 Apache-2.0 头并使用 LF；只改 `f_toml/` 及根登记文件（`cjpm.toml`、`.modules`、根中英 README、依赖图产物）。

## 1. 模块骨架与工程登记

- [x] 1.1 创建 `f_toml/cjpm.toml`（按 `f_xml/cjpm.toml` 模板，仅保留 `"fountain::f_base" = {path = "../f_base"}` 依赖，`name = "f_toml"`，version 与根 `cjpm.toml` 当前版本一致，保留 `--dy-std -O2` 与全部 target 配置）和 `f_toml/src/f_toml.cj`（Apache-2.0 头 + `package fountain::f_toml` + 包文档）；在 WSL 模块目录运行 `cjpm build` 验证通过且产物为动态库。
- [x] 1.2 创建 `f_toml/README.md` / `f_toml/README_en.md` 骨架（模块定位、依赖、构建测试命令、目录导航），确认中英内容成对；用 `git diff --check` 与 `file`/换行检查确认无 CR 与空白错误。
- [x] 1.3 根工程登记：根 `cjpm.toml` 增加 `"fountain::f_toml" = {path = "./f_toml"}`，`.modules` 的 `[include]` 增加 `f_toml`，根 `README.md` / `README_en.md` 的模块分类表（文档与格式 / Documents & formats）与详细模块章节加入 `f_toml` 并链接到模块 README；验证根 `cjpm.toml` 解析/构建可用（`cjpm build` 或仓库现有根构建入口）且 `git diff` 只涉及登记文件与 `f_toml/`。

## 2. 公共模型：异常、选项、日期时间、键路径、容器

- [x] 2.1 先写 `f_toml/src/TomlException_test.cj`：`TomlErrorKind` 各值相等性/`toString`，`TomlException(message)` 的位置 `0/0`，带行列号消息包含「第 X 行第 Y 列」，`TomlParserOptions` 默认值与自定义值；→ 实现 `TomlException.cj`、`TomlOptions.cj`（枚举显式实现 `operator func ==`），`cjpm test` 通过。
- [x] 2.2 先写 `f_toml/src/TomlDateTime_test.cj`：`TomlDate`/`TomlTime`/`TomlOffsetDateTime`/`TomlLocalDateTime`/`TomlLocalDate`/`TomlLocalTime` 的构造、相等性、规范 `toString`（零填充、小数秒原串保留、偏移 0 输出 `Z`、非 0 输出 `±HH:MM`、`T` 分隔）；→ 实现 `TomlDateTime.cj`，`cjpm test` 通过。
- [x] 2.3 先写 `f_toml/src/TomlKeyPath_test.cj`：空根路径与 `isRoot()`、`child` 返回新路径、含点/空格/空段的 `toString` 引号转义、相等性按段比较（`["a.b","c"] != ["a","b.c"]`）；→ 实现 `TomlKeyPath.cj`，`cjpm test` 通过。
- [x] 2.4 先写 `f_toml/src/TomlModel_test.cj`：`TomlValue` 十分支可穷尽匹配、`TomlTableKind` 四值与相等性、`TomlTable.set` 原位覆盖与 `keys()` 顺序、`contains/table/array/getPath`、`TomlArray` 异质元素与越界返回 `None`、`TomlDocument()` 空 Root 根表与文档查询委托；→ 实现 `TomlValue.cj`、`TomlTable.cj`、`TomlArray.cj`、`TomlDocument.cj`（`TomlValue`/`TomlArray` 的内联 `toString` 在 7.1 以测试驱动补齐，`TomlDocument`/`TomlTable` 的整树 `toString` 在 7.5 补齐；在此之前相关类型暂不声明 `ToString`），`cjpm test` 通过。
- [x] 2.5 更新 `f_toml/README.md` / `README_en.md` 的模块概览、依赖与公共模型/API 章节（含类型签名与查询示例）；核对文档中的类型、方法与源码声明一致，并确认中英结构对应。

## 3. 输入字符层、键与字符串扫描

- [x] 3.1 先写 `f_toml/src/TomlCharStream_test.cj`：合法 UTF-8（含中文/emoji/跨块多字节）、非法 UTF-8（截断、overlong、代理区、超 `U+10FFFF`）分类 `InvalidUtf8` 且带行列号、开头单个 UTF-8 BOM 被忽略、CRLF 归一为 LF、孤立 CR 报 `Syntax`、Tab 计 1 列的 1-based 行列号；→ 实现内部 `TomlCharStream.cj`（`InputStream` 分块解码与 `String` 输入两条路径），`cjpm test` 通过。
- [x] 3.2 先写 `f_toml/src/TomlKey_test.cj`：裸键字符集与大小写、非 ASCII 裸键报错、基本/字面引号键（含空键）、点分键两侧空白、空段/首尾点报错、键路径段数超 `maxNestingDepth` 报 `LimitExceeded`；→ 实现键解析与表头路径解析基础（不含表语义），`cjpm test` 通过。
- [x] 3.3 先写 `f_toml/src/TomlString_test.cj`：单行基本字符串全部转义与非法转义、`\u`/`\U` 位数/代理区/超范围、未转义控制字符与 `U+007F` 拒绝、Tab 允许；单行字面字符串不转义且禁止控制字符/换行；→ 实现单行字符串扫描，`cjpm test` 通过。
- [x] 3.4 先写 `f_toml/src/TomlMultilineString_test.cj`：多行基本/字面字符串首换行裁剪、CRLF 归一、行尾反斜杠吞换行与后续空白/换行、结尾 4/5 个引号作内容与 6 个引号报错、字面多行不转义；→ 实现多行字符串扫描，`cjpm test` 通过。
- [x] 3.5 先写字符串/引号键字节上限用例（`TomlString_test.cj` 或 `TomlLimit_test.cj` 新增）：解码后 UTF-8 字节数达到/超过 `maxStringBytes` 的边界与 `LimitExceeded`；→ 在字符累积与键解码处接入实例级字节计数，`cjpm test` 通过。
- [x] 3.6 更新 `f_toml/README.md` / `README_en.md` 的输入编码、换行与字符串/键语法说明；核对文档所列转义、控制字符与上限与测试一致。

## 4. 表语义解析器 `TomlTableResolver`

- [x] 4.1 先写 `f_toml/src/TomlTableResolver_test.cj`（第一部分）：根表键值与重复键 `DuplicateKey`、`[a]`/`[a.b]`、隐式父表创建与后置显式 `[a]` 合法、重复 `[a]` 报 `TableConflict`、表头路径穿越标量/普通数组报冲突；→ 实现内部 `TomlTableResolver.cj` 的表头与键值状态转换，`cjpm test` 通过。
- [x] 4.2 先写 `TomlTableResolver_test.cj`（第二部分）：`[[a.b]]` 创建/重复追加、子表归属最近元素、子表不会泄漏到下一元素、`[[a]]` 与 `[a]`/标量/普通数组互踩冲突、嵌套数组表路径；→ 扩展解析器数组表规则，`cjpm test` 通过。
- [x] 4.3 先写 `TomlTableResolver_test.cj`（第三部分）：点分键创建 `Dotted` 表、同一表内扩展、点分键定义表后禁止 `[path]` 但允许 `[path.child]`、点分键穿越 `HeaderExplicit`/内联表/数组表报 `TableConflict`、扩展 `HeaderImplicit` 后标记为 `Dotted` 再显式定义报冲突；→ 完成点分键/来源状态规则，`cjpm test` 通过。
- [x] 4.4 更新 `f_toml/README.md` / `README_en.md` 的表、表数组、隐式父表、点分键与冲突规则说明；核对文档每条规则对应至少一个已通过用例。

## 5. 值解析：标量、数组与内联表

- [x] 5.1 先写 `f_toml/src/TomlIntegerBool_test.cj`：各进制、符号、下划线、前导零、Int64 边界与溢出、非法格式；`true`/`false` 及大小写错误；→ 实现整数值/布尔值解析，`cjpm test` 通过。
- [x] 5.2 先写 `f_toml/src/TomlFloat_test.cj`：小数/指数、下划线、前导零、合法/非法格式、`inf`/`+inf`/`-inf`/`nan`/`+nan`/`-nan`、`-0.0` 保留、有限字面量上溢报 `InvalidValue`；必要时用 `cangjie-doc-lookup` 核对 `Float64.parse` 并记录；→ 实现浮点解析，`cjpm test` 通过。
- [x] 5.3 先写 `f_toml/src/TomlDateTimeParse_test.cj`：四种日期时间形式、`T`/`t`/空格分隔、`Z`/`z`/`±HH:MM`、小数秒保留任意位数、闰年/月底/闰日、时/分/秒/偏移边界（秒允许 0..60）、非法日期时间报 `InvalidValue` 且带位置；→ 实现日期时间值解析，`cjpm test` 通过。
- [x] 5.4 先写 `f_toml/src/TomlArrayParse_test.cj`：空数组、跨行、注释、尾随逗号、异质元素、嵌套数组、缺失逗号/非法后继报错、嵌套深度上限 `LimitExceeded`；→ 实现数组值解析（含递归深度计数），`cjpm test` 通过。
- [x] 5.5 先写 `f_toml/src/TomlInlineTableParse_test.cj`：空内联表、键值/嵌套/点分键、结构内换行与尾随逗号/注释禁止、嵌套数组与多行字符串内部换行允许、内联表内重复键报错、内联表不可外部扩展；→ 实现内联表值解析并接入 `TomlTableResolver` 规则，`cjpm test` 通过。
- [x] 5.6 更新 `f_toml/README.md` / `README_en.md` 的值类型语法与日期时间格式说明；核对文档示例与测试/解析行为一致。

## 6. 解析引擎、事件流与 DOM

- [x] 6.1 先写 `f_toml/src/TomlPullParser_test.cj`（第一部分）：根键值与标准表节事件顺序、绝对键路径、根表 `StartTable/EndTable`、`EndDocument` 后 `nextEvent() == None`、`TomlEvent.toString()` 稳定格式；→ 实现 `TomlParserEngine.cj` + `TomlPullParser.cj` 的基本语句循环与表节事件，`cjpm test` 通过。
- [x] 6.2 先写 `TomlPullParser_test.cj`（第二部分）：表数组事件、隐式父表不发事件、`[a]` 后再 `[a.b]` 的事件顺序、根表关闭顺序、空文档/仅注释文档事件；→ 扩展引擎表解析与事件生成，`cjpm test` 通过。
- [x] 6.3 先写 `f_toml/src/TomlPushSkip_test.cj`：`TomlEventHandler` 默认方法只覆写一个回调、`TomlParser.parse(input, handler)` 与 lambda 重载、`Stop` 立即终止（后续不读/不发 `EndDocument`）、`SkipTable` 跳过子表与表数组当前元素、根表 `SkipTable`、非法位置调用 `skipTable` 抛异常；并加推/拉三路事件日志逐行一致用例；→ 实现推模式 dispatch 与 `skipTable()`，`cjpm test` 通过。
- [x] 6.4 先写 `f_toml/src/TomlDomParser_test.cj`：`TomlParser.parse(text/bytes/InputStream/Path)` 四种入口同结果、DOM 表种类（Root/Standard/ArrayElement/Inline）、表项/数组顺序、隐式父表与表数组子表归属、`parse(path)` 异常时关闭文件、`parse(input)` 不关闭调用方流；→ 实现 `TomlDomBuilder.cj` 与 `TomlParser.cj`（含内部 text 源），`cjpm test` 通过。
- [x] 6.5 更新 `f_toml/README.md` / `README_en.md` 的事件流、DOM 与解析入口章节，补齐推/拉/DOM 示例；核对示例签名与源码一致，并用可编译的最小示例或测试验证关键示例。

## 7. Writer：转义、标量、整树与选项

- [x] 7.1 先写 `f_toml/src/TomlWriterEscape_test.cj`：裸键/特殊键/空键引号规则、字符串 `\b \t \n \f \r \" \\` 与控制字符 `\uXXXX` 转义、非 ASCII UTF-8 原样、`TomlKeyPath.toString` 与 `TomlValue`/`TomlArray` 内联 `toString`；→ 实现转义与字面量格式化辅助，`cjpm test` 通过。
- [x] 7.2 先写 `f_toml/src/TomlWriterScalar_test.cj`：整数/布尔、浮点边界（`1.0`、`-0.0`、`inf`/`-inf`/`nan` 与随机/边界往返）、四种日期时间规范输出与非法字段校验、数组/内联表单行格式与无尾随逗号；→ 实现标量/容器写格式化，`cjpm test` 通过。
- [x] 7.3 先写 `f_toml/src/TomlWriterTree_test.cj`：根表非表项先于表头、`Standard` 表/空表、嵌套子表、表数组逐元素与元素内子表、空文档输出空文本、表项相对顺序；→ 实现 `TomlWriter` 整树写出与表布局，`cjpm test` 通过。
- [x] 7.4 先写 `f_toml/src/TomlWriterLifecycle_test.cj`：`TomlWriterOptions` 校验与输出（`\n`/`\r\n`、`trailingNewline`、`spacesAroundEquals`）、`flush`/`close` 资源与关闭后调用报错、重复整树写出报错、重复键 `entries.add`、`ArrayElement` 误用/混用、循环引用检测、缓冲批量写出；→ 实现选项校验、DOM 校验、循环检测与生命周期/缓冲，`cjpm test` 通过。
- [x] 7.5 先写 `f_toml/src/TomlRoundTrip_test.cj`：综合文档 `parse → write → parse → write` 文本稳定与语义一致（含所有值类型、点分键、表数组、内联表、顺序/表种类）、`TomlDocument.toString` / `TomlTable.toString` 与默认 Writer 输出一致；→ 补齐 `TomlDocument`/`TomlTable` 的 `ToString` 与往返修正，`cjpm test` 通过。
- [x] 7.6 更新 `f_toml/README.md` / `README_en.md` 的 Writer 整树、转义、格式选项与校验规则章节；核对示例与源码一致。

## 8. 增量 Writer

- [x] 8.1 先写 `f_toml/src/TomlWriterIncremental_test.cj`（第一部分）：初始根表键值、`startTable` 相对路径输出绝对表头、`endTable` 栈恢复、表数组逐元素、值与整树输出一致；→ 实现增量接口与帧栈/共享状态，`cjpm test` 通过。
- [x] 8.2 先写 `TomlWriterIncremental_test.cj`（第二部分）：父表开启子表后回写键值报 `WriterState`、重复键/重复表头/冲突、`endTable` 无表可弹、未闭合表 `close()` 报错、整树与增量混用报错、关闭后调用报错；→ 完善增量状态校验，`cjpm test` 通过。
- [x] 8.3 更新 `f_toml/README.md` / `README_en.md` 的增量写入章节与状态规则；核对示例与源码一致。

## 9. 安全上限、集成验收与交付

- [x] 9.1 先写/补全 `f_toml/src/TomlLimit_test.cj`：默认 `maxNestingDepth` 边界、10000 层嵌套输入抛 `LimitExceeded` 而非栈溢出、`maxStringBytes` 边界、实例级选项互不干扰（并发/交替解析若可行）；→ 修正实现使全部通过，`cjpm test` 通过。
- [x] 9.2 运行模块完整回归：WSL 中 `cjpm build`（动态库）与 `cjpm test` 全部通过，输出无新增 warning；记录命令与结果，确认所有任务组测试文件都在套件内且无跳过。
- [x] 9.3 运行仓库级集成门禁：根构建/测试入口（`cjpm build`、可行的 `fboot build`/全量 `cjpm test`）并记录结果；按 `docs/模块依赖图/README.md` 重画两张依赖图（若脚本可运行）并检查根 README 中英登记与模块 README 链接；执行 LF/版权头检查，确认只改了 `f_toml/` 与允许的根登记文件。
- [x] 9.4 同步规格副本并校验：运行 `openspec validate add-f-toml --strict` 通过；把 `proposal.md`、`specs/f-toml/*/spec.md`、`design.md`、`tasks.md` 同步到 `f_toml/doc/spec/add-f-toml/`（保留 `specs/` 结构），对比两份文件一致；确认 `doc/spec/` 副本已纳入 git 变更。

## Workflow follow-up

- 用户评审 `design.md` / `tasks.md` 并明确确认后，才进入 `opsx:apply` 实施本清单。
- apply 完成后执行 `opsx:verify`（CRITICAL 清零）与 `opsx:archive`，再用最终版覆盖更新 `f_toml/doc/spec/add-f-toml/`。
- 提交、推送与合并/打 tag 按仓库流程并由用户确认；不自动合并或推送本分支。
