# 设计：新增 `f_version` 动态库模块并通过 `@ExtractAppVersion` 保护宏注入应用版本

## 1. 目标与硬约束

**目标**：把应用项目名称、版本号与启动 banner 的提取从 `f_app.BuildCommand` 的临时模块流程，迁移到新建的独立动态库模块 `f_version` 的编译期保护宏 `@ExtractAppVersion`。`f_version` 模块依赖 `f_verdef`；宏展开为顶层闭包，在 `f_version` 包初始化时调用 `f_verdef.AppVersion.set(...)`；`f_app` 不再创建临时模块、不再改写用户 `cjpm.toml`，并删除 `_stAtIc__` 相关代码与 `APP_STATIC_RESOURCE_SUFFIX`。

**硬约束（来自需求）**：

| 约束 | 判定方式 |
| --- | --- |
| 新模块 `f_version` 为动态链接库模块 | `f_version/cjpm.toml` 中 `name = "f_version"`、`output-type = "dynamic"` |
| 新模块依赖 `f_verdef` | `[dependencies]` 声明 `"fountain::f_verdef" = {path = "../f_verdef"}` |
| 宏包声明固定 | `f_version/src/ProtectedMacros/ExtractAppVersion.cj` 声明 `protected macro package fountain::f_version.ProtectedMacros` |
| 宏签名固定 | `public macro ExtractAppVersion(_: Tokens): Tokens` |
| 根包触发位置与形态 | `f_version` 根包导入 `fountain::f_version.ProtectedMacros.*` 并调用 `@ExtractAppVersion()` |
| 展开形态固定 | 顶层 `private let _ = {=> ... }()` 闭包，内部调用 `AppVersion.set(...)` |
| 不再创建临时模块 | 构建不生成 `<name>_stAtIc__` 目录、不改写 `cjpm.toml`、不执行 `cjpm init`、不注册 `atExit` 清理 |
| 提取语义保持 | `cjpm.toml` 的 `version` / `name` 解析、`name` 缺省回退目录名、banner 读取与默认 ASCII banner 与旧 `BuildCommand` 等价；缺失/异常输入不抛异常 |
| `f_app` 清理完整 | `BuildCommand` 提取/临时模块代码移除；`constants.cj` 删除；`funcs.load` 删除 `APP_STATIC_RESOURCE_SUFFIX` 与 `_stAtIc__` 特别分支 |
| 公开 API 不变 | `fountain::f_verdef.AppVersion` 既有公开成员签名与语义不变 |
| 严格 TDD | 先写失败用例并确认 Red，再最小实现转 Green |

## 2. 现状与问题

### 2.1 现有链路

- `f_app/src/BuildCommand.cj:52-93` `doBuild`：
  - `extract(workingDir)` 逐行读 `cjpm.toml`，匹配 `version`/`name`；`name` 为空时回退 `dir.fileName`；
  - `appVersionModuleName(n) = '${n}${APP_STATIC_RESOURCE_SUFFIX}'`（`constant = '_stAtIc__'`）；
  - `addModule(workingDir, versionModuleName)` 改写 workspace `cjpm.toml` 的 `members`，`atExit` 还原并删除临时目录；
  - `cjpm init --type=dynamic` 创建临时模块，`genCode` 生成 `src/<n>_AppVersion.cj`，内容为 `AppVersion.set(#'banner'#, 'name', 'version')`；
  - 最后执行 `cjpm build --target-dir=<targetDir> <args>`。
- `f_app/src/BuildCommand.cj:119-131` `banner()`：读 `getWorkingDirectory().join('banner.txt')`，存在且非空（`trimAscii()` 非空）返回原文，否则返回内置 ASCII banner（raw string 经 `removePrefix('\n')`）。
- `f_app/src/constants.cj:18`：`internal const APP_STATIC_RESOURCE_SUFFIX = '_stAtIc__'`（文件仅此一项）。
- `f_app/src/funcs.cj:107-116`：`load` 内动态库匹配正则为 `^lib.*(${extractPattern()}|.+${APP_STATIC_RESOURCE_SUFFIX}).*$`，且 `dylibPath.endsWith(APP_STATIC_RESOURCE_SUFFIX)` 时立即 `PackageInfo.load`，其余收集到 `toLoad` 后统一加载。
- `f_app/src/funcs.cj:55-66` `addModule` 同时被 `ModuleCommand`（`fboot module` 注册 `members`）使用，清理 `BuildCommand` 后必须保留，不随本次删除。
- 当前 `f_verdef/src/AppVersion.cj`：`public struct AppVersion` 提供 `set(banner, name, version)` 与只读属性 `banner`/`name`/`version`，未设置时为空串。

### 2.2 迁移动机

- 临时模块方案有固有缺陷：单模块项目或 `members` 写法不同会让 `addModule` 静默不生效；构建过程改写用户 `cjpm.toml`；构建失败/强杀可能残留临时目录；加载端需要 `_stAtIc__` 专用正则与优先加载分支。
- 仓库已有受保护宏先例：`f_orm/src/ProtectedMacros/EmbedSensitive.cj` 声明 `protected macro package fountain::f_orm.ProtectedMacros`，在包内以 `@ORMEmbedSensitive()` 触发展开为顶层闭包。迁移后 `f_app` 构建与加载逻辑回归单一职责。

## 3. 模块与包结构设计

### 3.1 文件布局

```text
f_version/
  cjpm.toml                                  # 新模块元数据、f_verdef 依赖、--debug-macro
  README.md / README_en.md                   # 模块说明（中英成对）
  src/
    f_version.cj                             # 根包 fountain::f_version，触发 @ExtractAppVersion()
    ProtectedMacros/
      ExtractAppVersion.cj                   # protected macro package fountain::f_version.ProtectedMacros
    extract/
      AppVersionExtractor.cj                 # 纯提取逻辑包 fountain::f_version.extract
      AppVersionExtractor_test.cj            # 提取逻辑单元测试（14 用例）
    AppVersionMacro_test.cj                  # 模块自展开验证
    AppVersionFixture_test.cj                # 独立 fixture 编译/运行验证
  doc/spec/add-f-version-macro-module/       # 本次变更规格副本（propose 落盘、archive 后覆盖）
f_app/
  src/BuildCommand.cj                        # 仅保留构建参数解析与 cjpm build 调用
  src/constants.cj                           # 删除（仅含 APP_STATIC_RESOURCE_SUFFIX）
  src/funcs.cj                               # 保留 addModule（ModuleCommand 使用），仅清理 _stAtIc__ 加载分支
  src/WorkspaceCommand.cj                    # 模板依赖补 fountain::f_version
```

### 3.2 包依赖方向（无环）

```text
fountain::f_version (根包)
  ├─ imports fountain::f_version.ProtectedMacros.*   （同模块宏包，编译期展开）
  └─ imports fountain::f_verdef.AppVersion           （外部依赖，展开代码解析目标）

fountain::f_version.ProtectedMacros (宏包)
  └─ imports fountain::f_version.extract.*           （同模块纯逻辑辅助包）

fountain::f_version.extract （仅依赖 std.fs / std.io / std.env，无宏）
```

- 保留独立的 `fountain::f_version.extract` 辅助包（旧方案已验证）：避免宏包直接承载可与单元测试分离的解析/文件容错逻辑；主包导入宏包、宏包导入辅助包、辅助包不反向依赖，依赖无环。
- 与旧方案（`f_version` 同时存放 `AppVersion`）的关键差异：`AppVersion` 归属 `f_verdef`，因此根包显式 `import fountain::f_verdef.AppVersion`，宏展开的 `AppVersion.set(...)` 在根包导入作用域内解析；`ProtectedMacros` 不导入根包，也不依赖 `f_verdef` 类型（只生成 token）。

### 3.3 `f_version/cjpm.toml`

以 `f_verdef/cjpm.toml` 为模板调整：

- `name = "f_version"`、`version = "1.3.2036"`（与全仓一致，发布脚本统一升版）、`output-type = "dynamic"`；
- `compile-option = "--dy-std --debug-macro"`、`override-compile-option = "--dy-std --debug-macro"`（宏包编译必需；沿用旧方案已验证写法；各平台 `[target.*]` 段沿用 `f_verdef` 的 `--dy-std` / `-ldl` 与 `path-option`）；
- 新增 `[dependencies]`：`"fountain::f_verdef" = {path = "../f_verdef"}`；
- `include = ["src"]`、`exclude = ["cjpm.toml.bak", "cjpm.lock", "target"]`、`repository` 指向 `.../tree/master/f_version`。

### 3.4 `extract` 辅助包（`fountain::f_version.extract`）

公开纯函数（供宏展开期调用与单测）：

```cj
package fountain::f_version.extract

public func parseCjpmInfo(toml: String): (String, String)
public func extractAppInfo(projectDir: Path): (String, String)
public func readBannerOrDefault(projectDir: Path): String
public func defaultBanner(): String
```

解析规则（保持旧 `BuildCommand` 可观察语义并修正隐患）：

1. 按行扫描（兼容 `\n` / `\r\n`），每行 `trimAscii()`；跳过空行与 `#` 注释行；
2. 仅匹配独立键 `version` / `name`：键后允许空白并紧跟 `=`，避免 `cjc-version`、`namespace` 等前缀误命中；
3. 取 `=` 后第一个 `"` 与随后的 `"` 之间的内容；未闭合/无引号忽略该行（旧实现按 `l.size - 1` 截断，遇到行尾注释会吞入多余字符）；
4. 不依赖 `[package]` / `[workspace]` 节名，按字段名扫描；`version` 与 `name` 均非空即提前结束；
5. `extractAppInfo` 读取 `projectDir/cjpm.toml`，文件缺失/不可读/解码异常全部吞掉回退：`version = ""`，`name` 为空回退 `projectDir.fileName`，最终结果不抛异常；
6. `readBannerOrDefault`：`banner.txt` 存在、可读且 `trimAscii()` 非空返回原文；否则返回 `defaultBanner()`；读取异常按缺失处理；
7. `defaultBanner()` 与旧 `BuildCommand.banner()` 逐字符一致：

```text
  _____                    __         .__
_/ ____\____  __ __  _____/  |______  |__| ____
\   __\/  _ \|  |  \/    \   __\__  \ |  |/    \
 |  | (  <_> )  |  /   |  \  |  / __ \|  |   |  \
 |__|  \____/|____/|___|  /__| (____  /__|___|  /
                        \/          \/        \/
```

### 3.5 保护宏（`fountain::f_version.ProtectedMacros`）

`f_version/src/ProtectedMacros/ExtractAppVersion.cj`：

```cj
protected macro package fountain::f_version.ProtectedMacros

import std.ast.*
import std.env.*
import fountain::f_version.extract.*

public macro ExtractAppVersion(_: Tokens): Tokens {
    let projectDir = getWorkingDirectory()
    let (version, name) = extractAppInfo(projectDir)
    let banner = readBannerOrDefault(projectDir)
    let bannerTok = stringLiteralToken(banner)
    let nameTok = stringLiteralToken(name)
    let versionTok = stringLiteralToken(version)
    quote(
        private let _ = {=>
            AppVersion.set($bannerTok, $nameTok, $versionTok)
        }()
    )
}
```

- `stringLiteralToken(s)` 构造 `Token(TokenKind.MULTILINE_RAW_STRING, s)` 直接承载任意原文；`std.ast` 在渲染原始字符串 Token 时若默认 `#'...'#` 定界符不足以避免内容中的 `'#` 序列构成闭合定界符，会自动增加两侧 `#` 数量（如 `##'...'##`），避免 `quote` 对 `String` 插值不转义导致 special banner 破坏生成代码。
- 编译期以 `getWorkingDirectory()` 定位当前被编译项目根：与旧 `banner()` 的取值来源一致，`fboot build` 在项目根目录以 `cjpm build` 工作目录编译，宏在编译依赖时继承该 cwd。
- 宏展开为顶层 `private let _`，在 `f_version` 包初始化时求值一次；展开体只含字面量与 `AppVersion.set` 调用，不含运行期文件读取。

### 3.6 `f_version` 根包触发

`f_version/src/f_version.cj`（文件名按模块门面约定；旧方案放在 `AppVersion.cj`，新模块中 `AppVersion` 已不在本包）：

```cj
package fountain::f_version

import fountain::f_verdef.AppVersion
import fountain::f_version.ProtectedMacros.*

@ExtractAppVersion()
```

- `import fountain::f_verdef.AppVersion` 为展开后的 `AppVersion.set(...)` 提供调用点解析；不写 `import fountain::f_version.*`（同包自导入在 cjpm 中触发 loop/循环依赖告警/错误）。
- 根包不提供其他公开运行期声明；`@ExtractAppVersion()` 在文件末尾单独触发，不新增 `imports.cj`（对齐旧方案验证过的形态）。

### 3.7 `f_app` 清理

**`f_app/src/BuildCommand.cj`**：`doBuild` 精简为：

1. 打印 `fboot build ...` 提示；
2. `directories(path)` 求 `workingDir`/`targetDir`；
3. 解析 `--key=value` 到 `envvars`、其余参数收集 `buildArgs`；
4. 组装 `cjpm build --target-dir=<targetDir> <buildArgs...>` 并 `execute('cjpm', argArray, workingDirectory: workingDir, environment: envvars)` 返回退出码。

删除私有函数 `extract`、`banner`、`appVersionModuleName`、`genCode`，以及 `doBuild` 中的 `version`/`name`/`versionModuleName`/`versionModuleDir`、`addModule` 调用/`atExit`/`removeIfExists(versionModuleDir)`/`Directory.create(versionModuleDir)`/`cjpm init`/`File.writeTo(appVersionPath)` 流程。`TestCommand` 复用 `doBuild`，随之不再生成临时模块。

**`f_app/src/funcs.cj`**：

- 保留 `addModule`（`ModuleCommand` 的 `fboot module` 仍用于把新模块登记进 workspace `members`）；
- `load` 内：

```cj
if (fi.path.fileName.endsWith(ext) && pattern.matches(fi.path.fileNameWithoutExtension)) {
    log.debug{"loading: ${fi.path}"}
    let dylibPath = fi.path.toString().replace(ext, '')
    toLoad.add(dylibPath)
}
```

与

```cj
if(dynamic){
    load(path, Regex('^lib.*(${extractPattern()}).*$'))
}
```

**`f_app/src/constants.cj`**：整个文件删除（仅含 `APP_STATIC_RESOURCE_SUFFIX`）。确认无其他引用。

### 3.8 依赖登记与模板/示例

- 根 `cjpm.toml` `[dependencies]` 增加 `"fountain::f_version" = {path = "./f_version"}`；
- `.modules` `[include]` 增加 `f_version`（与 `f_verdef` 相邻，中心仓可发布）；
- `f_app/src/WorkspaceCommand.cj` 模板 `[dependencies]` 在现有 `fountain::f_base`、`fountain::f_verdef` 基础上增加 `"fountain::f_version" = "${FVersion}"`；
- 示例工作区 `fdemo/cjpm.toml`、`frpcdemo/cjpm.toml`、`fmqdemo/cjpm.toml`、`fdbmdemo/cjpm.toml` 增加 `"fountain::f_version" = {path = "../f_version"}`（保留既有 `f_verdef` 依赖）；
- 示例启动脚本 `fdemo/boot-macos.sh`、`frpcdemo/boot.sh`、`frpcdemo/boot-macos.sh`、`frpcdemo/boot-win-gitbash.sh`、`fmqdemo/boot.sh`、`fdbmdemo/boot.sh` 删除 `_stAtIc__` 过滤条件/分支，其余平台过滤规则保持原样。

## 4. 边界场景与错误语义

| 场景 | 行为 |
| --- | --- |
| 项目根 `cjpm.toml` 缺失 | 不抛异常；`version = ""`，`name = 目录名`，banner 按文件情况取默认 |
| `cjpm.toml` 不可读（如路径为目录/权限） | 吞异常按缺失回退 |
| `name` 缺失或 `name = ""` | 回退 `projectDir.fileName`；目录名也为空时允许空串 |
| `version` 缺失 | 空字符串（不编造值） |
| 行内注释 / `cjc-version` / 含 `version` 子串的其他键 | 不误匹配 |
| `banner.txt` 缺失 / 仅空白 / 读取异常 | 使用 `defaultBanner()` |
| `banner.txt` 含引号、反斜杠、换行、`$` 等 | 宏生成合法字符串字面量，运行期值逐字符等于原文 |
| 宏包/根包编译 | `--debug-macro` 开启；`AppVersion.set` 在根包解析为 `f_verdef.AppVersion.set` |
| 应用未依赖 `f_version` | 宏不展开，`AppVersion` 保持未设置空串，不崩溃；文档说明必须依赖 `f_version` |
| 多次构建/失败中止 | 项目无临时目录、`cjpm.toml` 保持原样，不存在残留清理问题 |

**为何在编译期提取而非运行期闭包内读取文件**：运行期执行 `getWorkingDirectory()` 读到的是进程启动目录（部署环境任意），无法保证仍是项目根；编译期读取并把值作为字面量嵌入闭包，可保证应用运行期读到构建时的项目元数据，且与旧 `BuildCommand` 在构建时读取的时机一致。闭包形态仅用于满足顶层声明结构并承载初始化调用。

## 5. 测试设计（TDD）

### 5.1 提取辅助包单测（`f_version/src/extract/AppVersionExtractor_test.cj`）

覆盖 14 个用例：`parseCjpmInfo` 正常 `[package]`、仅 `[workspace] version`、注释与 `cjc-version` 干扰、空白/引号、未闭合引号；`extractAppInfo` 名称回退目录名、空 `name` 回退、缺 `cjpm.toml` 容错、不可读路径容错；`readBannerOrDefault` 自定义多行/前后空白保留、全空白回退、缺失回退、读取异常回退；`defaultBanner` 与旧文本逐字符一致。使用 `Directory.createTemp` 在 `f_version/target` 下建独立临时目录，`finally` 清理。

### 5.2 宏展开与 fixture 编译验证

1. **自展开验证**（`f_version/src/AppVersionMacro_test.cj`）：断言 `AppVersion.name == "f_version"`、`AppVersion.version` 等于当前 `f_version/cjpm.toml` 的 `version`、`AppVersion.banner == defaultBanner()`；在宏实现前 `AppVersion` 未被设置，该断言为 Red。
2. **fixture 编译/运行验证**（`f_version/src/AppVersionFixture_test.cj`）：在 `f_version/target` 下创建临时应用项目并 `cjpm build`，fixture 的 `cjpm.toml` 使用 `"fountain::f_version" = {path = "../.."}` 与 `"fountain::f_verdef" = {path = "../../../f_verdef"}`；运行生成的 executable 校验 `AppVersion`：
   - 自定义 name/version + banner 含单引号、双引号、反斜杠、多行与 `$` 等特殊字符；
   - 无 `banner.txt` 使用默认 banner（空白 `banner.txt` 回退默认由 `extract` 包单测覆盖）；
   - `[workspace] version` 且无 `name` 时回退项目目录名；
   - 缺失/不可读配置的容错由 `extract` 包单测覆盖（fixture 需有效 `cjpm.toml` 才能启动构建）。
3. **构建副作用断言**：fixture 构建前后断言 `cjpm.toml` 内容一致、fixture 根无 `*_stAtIc__` 目录/文件、未生成 `<name>_AppVersion.cj`。
4. **f_app 回归**：`f_app` 既有测试全绿；分别用 `fboot build`/构建后检查确认 `BuildCommand` 不再创建临时模块；静态检索 `f_app/src` 无 `APP_STATIC_RESOURCE_SUFFIX` / `_stAtIc__` / `extract(` / `genCode`。
5. 构建与全量回归：`f_version`、`f_verdef`、`f_app`、`f_rpc`、`f_log`、`f_dbd`、`fdbm` 及示例可在融合环境可用时执行 `fusion_build.sh` 回归；当前融合环境 SSH 不可达时记录阻塞，不伪造通过。

## 6. 文档更新

- `f_version/README.md` 与 `README_en.md`：新增模块说明（依赖 `f_verdef`、编译期保护宏提取 `cjpm.toml`/`banner.txt`、默认 banner、容错行为、应用必须依赖 `f_version`、不再创建临时模块）。
- 根 `README.md` / `README_en.md`：模块列表新增 `fountain::f_version` 条目并链接模块 README。
- `f_app/README.md` / `README_en.md`：删除“构建前临时生成 `<模块名>_stAtIc__` 版本模块”的描述与 `APP_STATIC_RESOURCE_SUFFIX` 条目；更新 `AppVersion` 来源为 `f_version` 编译期宏；更新动态库加载正则描述（去掉 `.+_stAtIc__`）。
- `f_rpc/README.md` / `README_en.md`：把“fboot 生成 `<模块名>_stAtIc__` 版本模块”更新为“`f_version` 模块初始化经 `@ExtractAppVersion` 宏设置 `AppVersion`”。
- `.assets/README/module-dependencies.svg` 与 `module-dependency-matrix.svg`：在 `docs/模块依赖图/` 执行 `extract_deps.py`、`gen_layered_svg.py`、`gen_matrix_svg.py` 重新生成并确认自检输出干净。
- 不在本次范围：`docs/review/`、`reviews/`、`docs/speech/`、`skills/` 下的历史/副本引用保持原样。

## 7. 兼容性与发布影响

- `f_verdef.AppVersion` 公开 API 不变；`fountain::f_verdef.*` 导入方无需修改。
- `f_version` 为新增模块并登记 `[include]` 发布；应用项目依赖 `fountain::f_version` 后才会加载该库并执行宏初始化。
- 删除临时模块机制属于构建期行为变更：旧构建产物中的 `<app>_stAtIc__` 模块不再需要；`funcs.load` 移除该后缀分支后，普通 `lib*` 动态库按 `dylibPattern` 加载，不依赖旧后缀。
- 版本号：新模块 `cjpm.toml` 初始为现仓统一版本 `1.3.2036`，后续由既有发布脚本递归更新。
- 旧方案教训：`--debug-macro`、`stringLiteralToken` 显式转义、同包自导入循环依赖、fixture 中 cwd 契约均已在旧实现验证；本次仅调整 `AppVersion` 包归属（`f_verdef`）并在根包显式导入 `fountain::f_verdef.AppVersion` 适配。

## 8. 验收判据

| 项 | 标准 |
| --- | --- |
| 编译 | `f_version`、`f_app` 构建成功；不新增 warning（除既有基线 warning） |
| 单测 | `f_version` 提取单测 + 自展开 + fixture 全绿；`f_app` 既有测试全绿 |
| 宏形态 | 宏包声明/宏签名/根包导入与触发符合 §3.5–3.6 |
| 清理 | `f_app` 无 `_stAtIc__`/`APP_STATIC_RESOURCE_SUFFIX`/临时模块生成代码；fixture 构建无副作用 |
| 登记 | 根 `cjpm.toml`、`.modules`、`WorkspaceCommand` 模板、四个示例工作区依赖齐全 |
| 文档 | 中英文 README 同步，依赖图重生成自检干净 |
| OpenSpec | validate `--strict` 无错误；verify 无 CRITICAL；archive 后 `f_version/doc/spec/add-f-version-macro-module/` 为最终版 |
