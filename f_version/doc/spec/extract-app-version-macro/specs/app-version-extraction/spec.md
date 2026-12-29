# app-version-extraction

## Purpose

定义应用版本信息从 `fboot build` 临时模块迁移到 `f_version` 编译期保护宏后的契约：
`f_version` 在编译期从当前应用项目的 `cjpm.toml` 提取 `version` / `name`、
从 `banner.txt`（或默认 ASCII banner）获取启动横幅，展开为顶层闭包调用
`AppVersion.set(banner, name, version)`；`f_app` 的构建与动态库加载不再依赖
`_stAtIc__` 临时模块。

## ADDED Requirements

### Requirement: 保护宏声明与展开形态

`f_version` MUST 新增 `src/ProtectedMacros/ExtractAppVersion.cj`：

- 声明 `protected macro package fountain::f_version.ProtectedMacros`；
- 提供 `public macro ExtractAppVersion(_: Tokens): Tokens`；
- 宏展开 MUST 为顶层闭包 `private let _ = {=> ... }()`，并在闭包体内调用
  `AppVersion.set(banner, name, version)`（参数顺序固定为 banner、name、version）；
- 展开 MUST NOT 产生任何临时模块、文件写入或 workspace `members` 改动。

#### Scenario: 宏展开形态

- **WHEN** 在 `f_version` 包内以 `@ExtractAppVersion()` 调用该宏并检查展开产物
- **THEN** 展开结果为 `private let _ = {=> AppVersion.set(...) }()` 形式的顶层声明，
  闭包被立即执行一次

#### Scenario: 运行期初始化结果

- **WHEN** 应用加载 `f_version` 编译产物并读取 `AppVersion`
- **THEN** `AppVersion.banner` / `AppVersion.name` / `AppVersion.version` 等于编译期从项目
  `banner.txt`（或默认 banner）与 `cjpm.toml` 提取到的值；`AppVersion.set` 只被展开代码调用一次

#### Scenario: 无需临时模块

- **WHEN** 使用 `fboot build` 构建应用项目
- **THEN** 不在项目目录创建 `<name>_stAtIc__` 模块，不改写 workspace `cjpm.toml`，
  不执行 `cjpm init --type=dynamic`，也不注册清理临时模块的 `atExit` 回调

### Requirement: `cjpm.toml` 版本与名称提取

宏展开期 MUST 从当前在编译项目的 `cjpm.toml` 读取 `version` 与 `name`：

1. 解析逐行 trim 后形如 `version = "<值>"` / `name = "<值>"` 的字段（`<值>` 位于引号内），
   支持 `[package]` 与 `[workspace]` 两种根 `cjpm.toml` 形态；
2. MUST NOT 把 `cjc-version` 等键误识别为 `version`，MUST NOT 把注释或其它键值当匹配；
3. `name` 缺失或提取结果为空时 MUST 回退为项目根目录名；
4. `version` 缺失或提取结果为空时 MUST 保持空字符串（不抛异常）；
5. `cjpm.toml` 不存在、不可读或内容无匹配字段时 MUST 容错：不导致编译失败，
   按 `version == ""`、`name == 项目目录名` 处理。

#### Scenario: 标准 package 配置

- **WHEN** 项目根 `cjpm.toml` 含 `[package]` 且 `version = "1.2.3"`、`name = "my_app"`
- **THEN** 提取结果为 `version = "1.2.3"`、`name = "my_app"`

#### Scenario: workspace 配置缺 name

- **WHEN** 项目根 `cjpm.toml` 仅含 `[workspace]` 的 `version = "1.3.2034"` 且无 `name` 字段
- **THEN** 提取结果为 `version = "1.3.2034"`、`name` 等于项目根目录名

#### Scenario: name 为空值回退目录名

- **WHEN** `cjpm.toml` 中 `name = ""` 或 name 字段缺失
- **THEN** `name` 取项目根目录名

#### Scenario: 干扰键与注释不误匹配

- **WHEN** `cjpm.toml` 含 `cjc-version = "1.2.0"`、`# version = "9.9.9"` 以及注释中的 `name` 文本
- **THEN** 这些行不会覆盖真实 `version` / `name` 提取结果；若真实字段缺失则版本保持空、名称回退目录名

#### Scenario: cjpm.toml 缺失容错

- **WHEN** 项目根目录不存在 `cjpm.toml`（或无法读取）
- **THEN** 提取过程不抛异常、不中断编译，得到 `version = ""`、`name = 目录名`

### Requirement: 启动 banner 读取与默认回退

宏展开期 MUST 读取当前项目根目录的 `banner.txt`：

1. 文件存在、可读且 `trimAscii()` 后非空时，使用文件原始文本作为 banner；
2. 文件不存在、不可读或仅含空白字符时，使用默认 ASCII banner；
3. 默认 banner MUST 与迁移前 `f_app/src/BuildCommand.cj` 中 `banner()` 的内置文本逐字符一致
   （保留开头 `removePrefix('\n')` 后的内容）；
4. 缺失/空白/不可读 banner 不得导致编译失败。

#### Scenario: 自定义 banner

- **WHEN** 项目根存在非空 `banner.txt`（包含多行文本）
- **THEN** 展开后的 `AppVersion.banner` 等于该文件原始文本（保留换行与前后空白）

#### Scenario: banner.txt 空白回退默认

- **WHEN** `banner.txt` 只包含空格/换行，或不存在，或不可读
- **THEN** 使用默认 ASCII banner，且编译成功

#### Scenario: 默认 banner 文本一致

- **WHEN** 没有自定义 `banner.txt` 时对比迁移前后启动横幅
- **THEN** 默认 banner 与旧 `BuildCommand.banner()` 的返回值完全一致

### Requirement: 宏展开值作为合法 Cangjie 字面量嵌入

宏 MUST 在编译期完成提取，并把 `banner` / `name` / `version` 作为合法的 Cangjie 字符串字面量
嵌入展开代码；MUST NOT 在运行期读取项目文件。包含引号、反斜杠、换行等特殊字符的 banner
展开后 MUST 能通过编译并保持原值。

#### Scenario: 特殊字符 banner 展开可编译

- **WHEN** 自定义 `banner.txt` 含单引号、双引号、反斜杠与换行
- **THEN** 宏展开产物通过编译，运行期 `AppVersion.banner` 与文件内容完全一致

#### Scenario: 运行期不依赖项目文件

- **WHEN** 编译完成后从其它工作目录运行应用并删除/修改项目 `cjpm.toml`、`banner.txt`
- **THEN** `AppVersion` 仍返回编译期嵌入的 banner/name/version

### Requirement: `f_version` 包内触发宏展开

`f_version` 包 MUST 按 `f_orm` 同款模式触发宏展开，且 MUST NOT 新增独立触发源文件：

1. MUST NOT 新增 `f_version/src/imports.cj` 或其它独立触发文件；
2. MUST 在 `f_version/src/AppVersion.cj` 的 `package fountain::f_version` 之后添加
   `import fountain::f_version.ProtectedMacros.*`（不写 `import fountain::f_version.*`：同包自导入会触发 cjpm 循环依赖）；
3. MUST 在 `f_version/src/AppVersion.cj` 文件末尾添加 `@ExtractAppVersion()` 宏调用触发，
   与 `f_orm/src/base/imports.cj` 的 `@ORMEmbedSensitive()` 同款模式；
4. 提供保护宏编译所需的 `f_version/cjpm.toml` 配置（如需要，与 `f_orm` 对齐宏编译选项）；
5. 构建 `f_version` 自身不需要创建任何额外临时模块。

#### Scenario: 编译 f_version 触发展开

- **WHEN** 执行 `cd f_version && cjpm build`（或 `cjpm test`）
- **THEN** `AppVersion.cj` 中的导入与文件末尾 `@ExtractAppVersion()` 触发保护宏展开、
  展开代码编译成功，且 `f_version` 包初始化后 `AppVersion` 已被设置

#### Scenario: 不新增独立触发源文件

- **WHEN** 检查 `f_version/src/` 文件列表与 `AppVersion.cj`
- **THEN** 不存在 `f_version/src/imports.cj`；`import fountain::f_version.ProtectedMacros.*`
  与 `@ExtractAppVersion()` 均位于 `AppVersion.cj`

#### Scenario: 不创建临时模块

- **WHEN** 编译 `f_version` 或通过 `fboot build` 构建应用
- **THEN** 仓库/项目目录中不出现 `<name>_stAtIc__` 目录，`cjpm.toml` 的 `members` 未被改写

### Requirement: `f_app` 移除临时模块与 `_stAtIc__` 专用逻辑

`f_app` MUST 完成以下清理且保持其余行为不变：

1. `f_app/src/BuildCommand.cj` 移除 `extract`、`banner`、`appVersionModuleName`、`genCode`
   以及 `doBuild` 中临时模块目录创建/清理、`addModule`、`atExit`、`cjpm init` 和代码生成逻辑；
2. `doBuild` 仍保留 `directories(path)` 目标目录推导、`--key=value` 参数转环境变量、
   其它参数透传、`cjpm build --target-dir=<targetDir> <args>` 执行与退出码返回；
3. `f_app/src/constants.cj` 删除 `APP_STATIC_RESOURCE_SUFFIX = '_stAtIc__'`（文件无其它内容则删除文件）；
4. `f_app/src/funcs.cj` 的 `load` 动态库过滤正则移除 `_stAtIc__` 分支，只按 `extractPattern()`
   匹配普通 `lib*.so/.dylib/.dll` 动态库；
5. `BuildCommand` 的 `command == "build"`、`exec` 与公开行为不变，`f_app` 既有测试通过。

#### Scenario: BuildCommand 不再处理版本模块

- **WHEN** 审查 `BuildCommand.cj` 与 `doBuild`
- **THEN** 不存在 `extract` / `banner` / `appVersionModuleName` / `genCode` / `atExit` /
  `cjpm init` / `_stAtIc__` 相关调用，构建只执行一次 `cjpm build`

#### Scenario: 加载正则不再放行 `_stAtIc__`

- **WHEN** 执行 `fboot run` 的动态库加载
- **THEN** 过滤正则仅保留 `extractPattern()` 分支，`_stAtIc__` 后缀不再有特殊匹配分支，
  普通 `lib*` 动态库匹配行为不变

#### Scenario: f_app 既有契约

- **WHEN** 运行 `cd f_app && cjpm test` / `cjpm build`
- **THEN** 既有测试全部通过、构建成功，`BuildCommand` 的命令名与参数/环境变量/目标目录语义不变

### Requirement: 严格 TDD 测试覆盖

本变更 MUST 按先失败后通过的 TDD 顺序新增仓颉单元测试与编译验证，至少覆盖：

1. `cjpm.toml` 解析：`version`/`name` 正常值、`[workspace]` 仅 version、`cjc-version`/注释干扰；
2. `name` 缺省与空值回退目录名；
3. `banner.txt`：自定义内容逐字保留、空白/缺失/不可读回退默认 banner、默认 banner 文本一致；
4. 缺文件容错：`cjpm.toml` 缺失/不可读不抛异常，banner 缺失不影响编译；
5. 宏展开产物编译验证：`f_version` 自身展开代码参与编译成功，隔离 fixture 项目验证
   自定义 `cjpm.toml`/`banner.txt`（含特殊字符）的展开产物可编译且值正确；
6. 既有 `f_version` / `f_app` 测试保持通过。

#### Scenario: 测试先行

- **WHEN** 实施本变更
- **THEN** 新增测试先提交并观察到在旧实现上失败，再实现功能使测试全部通过

#### Scenario: 编译验证 fixture

- **WHEN** 运行宏展开编译验证测试
- **THEN** 带有自定义项目元数据的 fixture 目录编译成功，展开的 `AppVersion.set` 参数为提取值

### Requirement: 文档同步

`f_version/README.md` 与 `f_version/README_en.md` MUST 同步更新：

1. 删除“`fboot build` 创建模块并写入版本”的旧描述；
2. 说明应用版本信息由 `@ExtractAppVersion` 保护宏在编译期从项目 `cjpm.toml` 与 `banner.txt`
   提取并调用 `AppVersion.set(banner, name, version)`；
3. 说明 `name` 缺省取目录名、`banner.txt` 缺失/空白使用默认 ASCII banner、`cjpm.toml`
   缺失容错；
4. 说明 `AppVersion` 的公开 API 与未调用 `set` 时返回空串的语义不变。

#### Scenario: 中英文文档一致

- **WHEN** 对比 `f_version/README.md` 与 `f_version/README_en.md` 的“应用项目版本号”章节
- **THEN** 两者描述同一套宏注入机制、提取规则、默认 banner 与容错语义，无“创建模块”旧表述
