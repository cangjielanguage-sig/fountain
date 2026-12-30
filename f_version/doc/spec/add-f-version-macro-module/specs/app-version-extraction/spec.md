# Spec Delta

## Purpose

定义应用版本信息在编译期的提取与注入契约：由独立的 `f_version` 动态库模块通过受保护宏在编译期读取当前应用项目的名称、版本号与启动 banner，并展开顶层闭包在模块初始化时写入 `f_verdef.AppVersion`，同时约束 `fboot build` 不得再创建临时版本模块或改写项目配置。

## ADDED Requirements

### Requirement: 应用版本信息必须在编译期提取并注入

当应用项目依赖 `fountain::f_version` 并执行 `cjpm build` 时，`f_version` 的 `ExtractAppVersion` 保护宏 SHALL 在编译期读取当前编译工作目录的 `cjpm.toml`（`package.version` / `package.name` 或 `workspace` 根配置）与 `banner.txt`，并生成顶层初始化闭包 `private let _ = {=> AppVersion.set(banner, name, version) }()`；生成结果 MUST 只包含字符串字面量调用，运行期不得再读取 `cjpm.toml` 或 `banner.txt`。

#### Scenario: 自定义项目元数据与 banner

- **WHEN** 一个应用项目根目录的 `cjpm.toml` 声明 `name = "fixture_custom"`、`version = "9.8.7"`，且 `banner.txt` 包含单引号、双引号、反斜杠与换行的非空多行文本，项目依赖 path 形式的 `fountain::f_version`
- **THEN** 执行 `cjpm build` 后应用运行期读到 `AppVersion.name == "fixture_custom"`、`AppVersion.version == "9.8.7"`，且 `AppVersion.banner` 与 `banner.txt` 原文逐字符一致

#### Scenario: 没有自定义 banner 时使用默认横幅

- **WHEN** 应用项目不存在 `banner.txt` 或文件内容仅含空白
- **THEN** 应用运行期读到 `AppVersion.banner` 等于内置默认 ASCII banner 原文（含首行两个前导空格与末尾反斜杠行）
- **AND** `AppVersion.name` 与 `AppVersion.version` 仍按 `cjpm.toml` 正确设置

#### Scenario: workspace 项目缺少 name 时回退目录名

- **WHEN** 应用项目根的 `cjpm.toml` 只含 `[workspace] version = "2.5.0"` 而未声明 `name`，项目位于目录 `my_workspace`
- **THEN** 应用运行期读到 `AppVersion.name == "my_workspace"` 且 `AppVersion.version == "2.5.0"`

#### Scenario: 缺失或不可读配置不中断编译

- **WHEN** 应用项目缺少 `cjpm.toml`、`cjpm.toml` 不可读，或字段缺失、引号未闭合
- **THEN** 编译与宏展开不抛异常
- **AND** 未取到的 `version` 为空字符串，未取到的 `name` 回退为项目目录名，banner 回退默认值

### Requirement: 宏展开规则必须固定且不依赖临时模块

`f_version` SHALL 声明 `protected macro package fountain::f_version.ProtectedMacros`，并在其中声明 `public macro ExtractAppVersion(_: Tokens): Tokens`；`f_version` 根包 SHALL 导入该宏包并在根包内调用 `@ExtractAppVersion()`。宏展开结果 MUST 为顶层 `private let _ = {=> ... }()` 闭包，且只调用 `AppVersion.set` 一次。

#### Scenario: 宏包声明与触发位置符合契约

- **WHEN** 检查 `f_version/src/ProtectedMacros/ExtractAppVersion.cj` 与 `f_version/src/f_version.cj`
- **THEN** 前者首行包声明为 `protected macro package fountain::f_version.ProtectedMacros`，且存在 `public macro ExtractAppVersion(_: Tokens): Tokens`
- **AND** 后者在 `package fountain::f_version` 后导入 `fountain::f_version.ProtectedMacros.*` 并调用 `@ExtractAppVersion()`

#### Scenario: 不再创建临时模块或改写项目配置

- **WHEN** 对一个常规应用项目执行 `cjpm build`（依赖 `f_version`）
- **THEN** 项目根目录不出现任何 `*_stAtIc__` 目录或源文件
- **AND** 构建前后项目 `cjpm.toml` 内容逐字节一致
- **AND** 不再调用 `cjpm init --type=dynamic` 生成版本模块，也不再注册 `atExit` 清理

### Requirement: `f_version` 必须是依赖 `f_verdef` 的独立动态库模块

`f_version` SHALL 是一个 `output-type = "dynamic"` 的独立模块，模块名为 `f_version`，依赖 `fountain::f_verdef`；`AppVersion` 与 `FountainVersion` 仍归属 `f_verdef`，`f_version` 根包不新增其他公开运行期声明。`f_version` 的编译配置 SHALL 启用宏编译所需的 `--debug-macro`。

#### Scenario: 模块元数据与依赖方向

- **WHEN** 检查 `f_version/cjpm.toml` 与根 `cjpm.toml`、`.modules`
- **THEN** `f_version/cjpm.toml` 的 `name = "f_version"`、`output-type = "dynamic"`、编译选项包含 `--debug-macro`，且 `[dependencies]` 声明 `fountain::f_verdef` 的 path 依赖
- **AND** 根 `cjpm.toml` 与 `.modules` 的 `[include]` 均登记 `f_version`

#### Scenario: `f_version` 被应用依赖时完成初始化

- **WHEN** 应用项目的 `cjpm.toml` 直接依赖 `fountain::f_version` 并执行构建与启动
- **THEN** `f_version` 动态库被编译并加载，包初始化闭包执行 `AppVersion.set(banner, name, version)`
- **AND** 在未调用宏或未依赖 `f_version` 的进程中，`AppVersion` 保持未设置时的空字符串默认值

### Requirement: `fboot workspace` 生成项目必须依赖 `f_version`

`fboot workspace` 生成的 workspace 根 `cjpm.toml` SHALL 在 `[dependencies]` 中包含 `fountain::f_version`（版本号为当前 fboot 版本），同时保留 `f_base` 与 `f_verdef` 依赖；仓库内示例应用工作区 SHALL 同样通过 path 依赖 `f_version`。

#### Scenario: 生成模板包含新模块依赖

- **WHEN** 执行 `fboot workspace` 生成新工作区或检查 `WorkspaceCommand` 的模板文本
- **THEN** 生成的根 `cjpm.toml` 的 `[dependencies]` 同时含 `fountain::f_base`、`fountain::f_verdef`、`fountain::f_version`

#### Scenario: 仓库示例应用可触发宏初始化

- **WHEN** 检查 `fdemo`、`frpcdemo`、`fmqdemo`、`fdbmdemo` 的根 `cjpm.toml`
- **THEN** 每个工作区根依赖中除既有模块外均包含 `"fountain::f_version" = {path = "../f_version"}`

### Requirement: `f_app` 必须移除版本提取与 `_stAtIc__` 专用逻辑

`f_app` 的 `BuildCommand` SHALL 只负责解析参数并调用 `cjpm build`，MUST NOT 再包含版本/名称提取、banner 读取、代码生成、临时模块目录创建、workspace `cjpm.toml` 改写或 `atExit` 清理逻辑；`f_app` 中 `APP_STATIC_RESOURCE_SUFFIX` 常量与 `_stAtIc__` 加载分支 MUST 全部删除，动态库加载仅按 `--dylibPattern` 规则匹配。

#### Scenario: 构建流程不再经过临时模块

- **WHEN** 检查 `f_app/src/BuildCommand.cj` 与 `f_app/src/funcs.cj`、`f_app/src/constants.cj`
- **THEN** `BuildCommand.cj` 不再声明或调用 `extract`、`banner`、`appVersionModuleName`、`genCode`、`addModule`、`atExit`
- **AND** `constants.cj` 已删除且 `funcs.cj` 不再出现 `APP_STATIC_RESOURCE_SUFFIX`、`_stAtIc__` 或特殊优先加载分支

#### Scenario: 动态库加载语义保持

- **WHEN** 应用启动加载目标目录下的动态库
- **THEN** 加载逻辑按 `^lib.*(<dylibPattern>).*$` 匹配并加载全部匹配库
- **AND** 不再存在仅因库名以 `_stAtIc__` 结尾而提前加载的分支
