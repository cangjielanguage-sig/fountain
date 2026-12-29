# 提案：把应用版本信息提取迁移到 `f_version` 的 `@ExtractAppVersion` 保护宏

> 规划产物主副本：`openspec/changes/extract-app-version-macro/`。
> 入库副本：`f_version/doc/spec/extract-app-version-macro/`，两份逐文件保持一致。

## Why

当前 `fboot build` 为了把应用项目的名称、版本号和启动 banner 写进产物，会在 `f_app/src/BuildCommand.cj` 中执行一整套临时模块流程：

1. `extract(workingDir)` 读取项目根目录 `cjpm.toml` 的 `version` / `name`；
2. `banner()` 读取当前目录 `banner.txt`（不存在或空白则用内置 ASCII banner）；
3. 生成 `<模块名>_stAtIc__` 临时模块，执行 `cjpm init --type=dynamic`、写入
   `src/<模块名>_AppVersion.cj`，内容为 `AppVersion.set(<banner>, <name>, <version>)`；
4. 临时修改 workspace 根 `cjpm.toml` 的 `members` 加入该模块，注册 `atExit` 恢复
   `cjpm.toml` 并删除临时模块，进程退出前再手动清理；
5. 运行期 `f_app/src/funcs.cj` 的动态库加载正则还必须额外放行 `_stAtIc__` 后缀，
   `f_app/src/constants.cj` 专门保留 `APP_STATIC_RESOURCE_SUFFIX = '_stAtIc__'`。

这套做法把“应用版本信息”这一编译期元数据职责放在构建命令 `f_app` 中，且直接改动用户项目目录：
中途失败或强杀会留下临时模块和被改写的 `cjpm.toml`，每次构建多跑一次 `cjpm init` 和模块编译，
加载正则也长期带着只为该临时模块存在的特殊分支。

`f_version` 已经是应用版本信息（`AppVersion`）的归属模块，且仓库已有
`f_orm/src/ProtectedMacros/EmbedSensitive.cj` + `f_orm/src/base/imports.cj` 的成熟模式：
在模块自己的 `ProtectedMacros` 保护宏包里放编译期宏，在模块内 `import ...ProtectedMacros.*`
并调用 `@宏名()` 触发，编译期把值直接嵌进展开代码。把同样的模式用于应用版本信息，
即可在编译 `f_version` 时直接读取当前项目的 `cjpm.toml` / `banner.txt` 并展开为
`AppVersion.set(...)`，不再需要任何临时模块、workspace 改写或 `atExit` 清理。

## What Changes

### A. `f_version` 新增保护宏与提取逻辑

- 新增 `f_version/src/ProtectedMacros/ExtractAppVersion.cj`：
  - 声明 `protected macro package fountain::f_version.ProtectedMacros`；
  - 提供 `public macro ExtractAppVersion(_: Tokens): Tokens`；
  - 宏展开为顶层闭包：
    ```cj
    private let _ = {=>
        AppVersion.set(banner, name, version)
    }()
    ```
  - `banner` / `name` / `version` 在宏展开期提取并作为 Cangjie 字符串字面量嵌入：
    - 从当前在编译项目的 `cjpm.toml` 提取 `version` 与 `name`；
    - `name` 缺省或为空时取项目目录名；
    - 读取项目根 `banner.txt`，不存在、不可读或去除空白后为空时使用与现
      `BuildCommand.banner()` 完全一致的默认 ASCII banner；
    - `cjpm.toml` 缺失、不可读或无匹配字段时容错不抛异常（`version` 为空、`name` 取目录名）。
- 将可单测的纯提取逻辑抽到独立辅助包 `fountain::f_version.extract`
  （`f_version/src/extract/AppVersionExtractor.cj`），供保护宏在编译期调用，
  避免宏包与 `fountain::f_version` 主包形成循环依赖，同时让单元测试可直接覆盖
  `cjpm.toml` 解析、name 缺省、banner 读取与缺文件容错。
- 在 `f_version/src/AppVersion.cj` 中添加宏导入与触发（不新增 `f_version/src/imports.cj` 等独立触发文件）：
  - 在 `package fountain::f_version` 之后添加 `import fountain::f_version.ProtectedMacros.*`
    （不写 `import fountain::f_version.*`：同包自导入会触发 cjpm 循环依赖）；
  - 在文件末尾添加 `@ExtractAppVersion()` 宏调用触发展开，与
    `f_orm/src/base/imports.cj:32,38` 的 `@ORMEmbedSensitive()` 同款模式；
  - 不再创建任何临时模块。
- 如保护宏编译需要与 `f_orm/cjpm.toml` 对齐宏编译选项（例如 `--debug-macro`），
  在 `f_version/cjpm.toml` 中补齐，保证 `cd f_version && cjpm build/test` 正常。

### B. `f_app` 移除临时模块构建逻辑

- `f_app/src/BuildCommand.cj`：
  - 移除 `extract`、`banner`、`appVersionModuleName`、`genCode`；
  - `doBuild` 移除 `extract` 调用、临时模块目录创建/清理、`addModule`、`atExit` 注册、
    `cjpm init --type=dynamic` 子调用以及生成 `src/<name>_AppVersion.cj` 的代码；
  - 保留 `directories(path)` 的目标目录推导、`--key=value` 转环境变量、其余参数透传、
    `cjpm build --target-dir=<targetDir> <args>` 执行与退出码返回。
- `f_app/src/constants.cj`：删除 `APP_STATIC_RESOURCE_SUFFIX = '_stAtIc__'`；若文件无其它内容则一并删除。
- `f_app/src/funcs.cj`：`load` 中动态库过滤正则移除 `_stAtIc__` 分支，
  只按 `extractPattern()` 匹配普通动态库。

### C. 文档同步

- 同步更新 `f_version/README.md` 与 `f_version/README_en.md`：
  - 说明应用版本信息由 `@ExtractAppVersion` 宏在 `f_version` 编译期注入；
  - 说明 `cjpm.toml` 的 `version`/`name` 提取规则（`name` 缺省取目录名）、
    `banner.txt` 读取规则与默认 banner、缺失文件容错；
  - 删除“`fboot build` 会创建版本模块”的旧描述，说明 `AppVersion` 公开 API 不变。

### D. 严格 TDD 测试

- 先写失败测试再实现，覆盖：
  - `cjpm.toml` 中 `version` / `name` 解析（含 `[package]`、`[workspace]`、干扰键如 `cjc-version`）；
  - `name` 缺失/为空时回退目录名；
  - `banner.txt` 非空读取、空白/缺失/不可读回退默认 ASCII banner（内容与旧实现一致）；
  - `cjpm.toml` 缺失或不可读时的容错（不抛异常、`version` 为空、`name` 取目录名）；
  - 宏展开产物编译验证：`f_version` 自身（`src/AppVersion.cj` 末尾）带 `@ExtractAppVersion()` 编译通过，
    且运行期 `AppVersion` 三个属性被正确设置；并用隔离 fixture 项目验证自定义 `cjpm.toml` /
    `banner.txt`（含需转义字符）展开后的代码可以编译。
- 既有 `f_app` / `f_version` 测试与构建全部保持通过。

## Impact

- **修改代码**：
  - `f_version/src/ProtectedMacros/ExtractAppVersion.cj`（新增保护宏包）；
  - `f_version/src/extract/AppVersionExtractor.cj`（新增可测提取辅助包）；
  - `f_version/src/AppVersion.cj`（新增 `import fountain::f_version.ProtectedMacros.*`
    与文件末尾 `@ExtractAppVersion()` 触发，不新增独立触发文件）；
  - `f_version/cjpm.toml`（必要时补宏编译选项）；
  - `f_app/src/BuildCommand.cj`、`f_app/src/constants.cj`、`f_app/src/funcs.cj`（清理临时模块逻辑）。
- **新增测试**：
  - `f_version/src/extract/AppVersionExtractor_test.cj`；
  - `f_version` 包内宏展开运行时/编译验证测试及隔离 fixture。
- **公开 API**：`AppVersion` 的 `set` / `banner` / `name` / `version` 签名与语义不变；
  `BuildCommand` 的命令名与 `exec` 契约不变；`fountain::f_version.extract` 仅作为宏实现辅助包，
  不重导出到 `fountain::f_version`。
- **行为**：
  - 构建应用时不再在项目目录生成 `<name>_stAtIc__`、不再改写 workspace `cjpm.toml`、
    不再注册 `atExit` 清理；
  - 应用启动横幅、应用名、应用版本号的可观察结果保持不变（默认 banner 文本逐字符一致）；
  - `f_app` 动态库加载不再接受 `_stAtIc__` 后缀；普通 `extractPattern()` 匹配行为不变。
- **依赖/配置/协议**：不新增外部依赖；不改其它模块。

## Out of Scope

- 不修改 `AppVersion` 的公开 API、未调用 `set` 时返回空串的语义，以及 `f_log` 的 `%app` / `%appver` 实现。
- 不修改默认 ASCII banner 的文本内容（仅从 `BuildCommand.banner()` 等价迁移）。
- 不修改 `fboot build` 的 PATH 解析、`target-dir` 推导、`--key=value` 转环境变量及其它子命令行为。
- 不处理历史构建崩溃遗留的 `_stAtIc__` 临时模块自动迁移/清理（升级说明可提示人工删除）。
- 不引入运行时读取 `cjpm.toml` / `banner.txt` 的行为；提取固定在编译期完成。
- 不修改 `f_app/README.md` 等其它文档（本变更只要求 `f_version/README.md` 与 `README_en.md`）。
