# 变更提案：新增 `f_version` 模块并以保护宏迁移应用版本提取

## Why

应用名称、版本号与启动 banner 的提取目前由 `fboot build` 在 `f_app.BuildCommand` 里临时创建 `<应用名>_stAtIc__` 模块、改写 workspace `cjpm.toml` 并调用 `cjpm init` 完成，既污染用户项目目录，又依赖 `_stAtIc__` 专用加载分支；`AppVersion` 已迁入 `f_verdef` 后，需要把这段提取逻辑迁回独立的 `f_version` 动态库模块，在编译期通过保护宏展开完成，彻底移除临时模块与 `_stAtIc__` 约定。

## What Changes

- 新增动态库模块 `f_version/`（版本号与全仓一致、登记 `.modules` 与根 `cjpm.toml`），依赖 `fountain::f_verdef`。
- `f_version` 新增 `ProtectedMacros` 包（`protected macro package fountain::f_version.ProtectedMacros`），声明 `public macro ExtractAppVersion`：在编译期读取当前项目 `cjpm.toml` 与 `banner.txt`，展开为顶层闭包 `private let _ = {=> AppVersion.set(banner, name, version) }()`。
- `f_version` 根包（`package fountain::f_version`）导入保护宏并放置 `@ExtractAppVersion()`，使模块初始化时完成 `AppVersion.set`，不再产生临时模块与运行期文件读取。
- 迁移原 `BuildCommand` 的提取逻辑（`cjpm.toml` 解析、名称回退、banner 读取、默认 ASCII banner、字符串转义）到 `f_version` 的编译期辅助包，行为与旧实现等价且补齐注释/键名前缀误匹配防护。
- `f_app` 清理：`BuildCommand` 删除版本提取、banner、临时模块创建/清理流程（`addModule` 保留供 `fboot module` 使用，不再被 `BuildCommand` 调用）；删除 `APP_STATIC_RESOURCE_SUFFIX` 及 `funcs.load` 中 `_stAtIc__` 专用加载分支与正则分支。
- `fboot workspace` 模板与示例应用依赖补充 `fountain::f_version`，保证应用构建时编译并加载 `f_version` 动态库以触发宏展开初始化。
- 同步更新 `f_version`/`f_app`/根 README 中英文档、依赖图产物与 `f_rpc` 中过时的 `_stAtIc__` 描述；清理 `fdemo`/`frpcdemo`/`fmqdemo`/`fdbmdemo` 启动脚本中 `_stAtIc__` 目录过滤分支。

## Capabilities

### New Capabilities

- `app-version-extraction`: 编译期从应用项目提取名称、版本号与启动 banner，并通过 `f_version` 模块初始化写入 `f_verdef.AppVersion` 的完整行为契约。

### Modified Capabilities

无（不修改既有 `f-version` 等 capability 的要求）。

## Impact

- 新增模块：`f_version/`（`cjpm.toml`、`src/f_version.cj`、`src/ProtectedMacros/ExtractAppVersion.cj`、`src/extract/AppVersionExtractor.cj`、单元测试、`README.md`/`README_en.md`、`doc/spec/add-f-version-macro-module/`）。
- 登记与依赖：根 `cjpm.toml`、`.modules`、`f_app/src/WorkspaceCommand.cj`、`fdemo`/`frpcdemo`/`fmqdemo`/`fdbmdemo` 的 `cjpm.toml`。
- 删除/简化：`f_app/src/BuildCommand.cj`、`f_app/src/constants.cj`（整体删除）、`f_app/src/funcs.cj`（`load` 清理，`addModule` 保留）。
- 文档：根 `README.md`/`README_en.md`、`f_app/README.md`/`README_en.md`、`f_rpc/README.md`/`README_en.md`、`.assets/README/module-dependencies.svg`、`.assets/README/module-dependency-matrix.svg`。
- 公开 API：`f_verdef.AppVersion` 签名与语义不变；`f_version` 根包不新增公开运行期 API，仅提供受保护的 `ExtractAppVersion` 宏与包初始化副作用。
- **BREAKING（构建期行为）**：不再生成 `<应用名>_stAtIc__` 模块、不再改写应用 `cjpm.toml`；应用（及 `fboot workspace` 生成项目）必须依赖 `fountain::f_version` 才会触发版本信息初始化。
