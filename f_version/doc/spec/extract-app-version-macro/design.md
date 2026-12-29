# 设计：`f_version` 编译期 `@ExtractAppVersion` 保护宏

## 1. 目标与约束

**目标**：把应用项目名称、版本号与启动 banner 的提取从 `f_app.BuildCommand` 的
临时模块流程，迁移到 `f_version` 的编译期保护宏 `@ExtractAppVersion`。
`f_version` 包在编译时展开该宏，生成顶层 `AppVersion.set(banner, name, version)` 调用；
`f_app` 只负责调用 `cjpm build`，不再创建/清理临时模块，也不再需要 `_stAtIc__` 后缀分支。

**硬约束**：

| 约束 | 判定方式 |
| --- | --- |
| 宏包声明准确 | `src/ProtectedMacros/ExtractAppVersion.cj` 声明 `protected macro package fountain::f_version.ProtectedMacros` 与 `public macro ExtractAppVersion(_: Tokens): Tokens` |
| 触发位置固定 | 不新增 `src/imports.cj`；在 `src/AppVersion.cj` 添加 `import fountain::f_version.ProtectedMacros.*` 并在文件末尾添加 `@ExtractAppVersion()`（与 `f_orm/src/base/imports.cj` 的 `@ORMEmbedSensitive()` 同款） |
| 展开形态固定 | 展开为 `private let _ = {=> ... }()` 顶层闭包，闭包内调用 `AppVersion.set(banner, name, version)` |
| 编译期提取 | 宏展开时读取当前项目 `cjpm.toml` / `banner.txt` 并嵌入字符串字面量；运行期不读文件 |
| 提取语义保持 | `version`/`name` 解析、`name` 缺省目录名、默认 banner 文本与旧 `BuildCommand` 等价；缺失文件不抛异常 |
| 不创建临时模块 | 构建过程不产生 `<name>_stAtIc__`、不改 workspace `cjpm.toml`、不执行 `cjpm init`、不注册 `atExit` 清理 |
| `f_app` 清理完整 | `BuildCommand.cj` 删除 `extract`/`banner`/`appVersionModuleName`/`genCode` 与临时模块逻辑；`constants.cj` 删除 `APP_STATIC_RESOURCE_SUFFIX`；`funcs.cj` 正则删除 `_stAtIc__` 分支 |
| 公开 API 不变 | `fountain::f_version.AppVersion` 四个公开成员签名/语义不变；`BuildCommand` 命令名与 `exec` 不变 |
| 严格 TDD | 新增测试先写并确认失败，再实现；覆盖解析、name 缺省、banner 读取、缺文件容错、宏展开产物编译验证 |

## 2. 现状与问题

### 2.1 现有链路

- `f_app/src/BuildCommand.cj:52-93` `doBuild`：
  - `extract(workingDir)` 读 `workingDir/cjpm.toml` 的 `version` / `name`；
  - `appVersionModuleName(name) = '${name}${APP_STATIC_RESOURCE_SUFFIX}'`；
  - `addModule(workingDir, versionModuleName)` 改写 workspace `cjpm.toml` 的 `members`；
  - 注册 `atExit` 恢复 `cjpm.toml` 并删除临时模块；同步再删一次后创建目录；
  - `execute('cjpm', ['init', '--type=dynamic'], workingDirectory: versionModuleDir)`；
  - `genCode(n, version)` 写入 `src/${n}_AppVersion.cj`：
    ```
    package ${appVersionModuleName(name)}
    import fountain::f_version.AppVersion
    private let _ = AppVersion.set(#'${banner()}'#, '${name}', '${version}')
    ```
  - 最后执行 `cjpm build --target-dir=<targetDir> <args>`。
- `f_app/src/BuildCommand.cj:95-117` `extract`：逐行 trim 后以 `l.startsWith('version')` /
  `l.startsWith('name')` 且含 `"` 取值；`name` 空时用 `dir.fileName`；
  文件打开失败被 `try(file = ...)` 吞掉，返回空 version 与目录名 name。
- `f_app/src/BuildCommand.cj:119-131` `banner()`：读 `getWorkingDirectory()/banner.txt`，
  存在且 `trimAscii()` 非空则原样返回，否则返回内置 ASCII art（`removePrefix('\n')`）。
- `f_app/src/constants.cj:18`：`APP_STATIC_RESOURCE_SUFFIX = '_stAtIc__'`。
- `f_app/src/funcs.cj:115-117`：动态库加载正则为
  `^lib.*(${extractPattern()}|.+${APP_STATIC_RESOURCE_SUFFIX}).*$`。

### 2.2 为什么迁移到 `f_version` 保护宏

- `f_orm` 已验证保护宏模式：`f_orm/src/ProtectedMacros/EmbedSensitive.cj` 声明
  `protected macro package fountain::f_orm.ProtectedMacros`，`f_orm/src/base/imports.cj`
  `import fountain::f_orm.ProtectedMacros.*` 并以 `@ORMEmbedSensitive()` 触发；
  展开为 `private let _ = {=> ... }()`，把编译期计算结果直接嵌入运行时初始化。
- 应用版本信息本质是 `f_version.AppVersion` 的数据；把提取和 `AppVersion.set` 放到
  `f_version` 包自身的编译期展开中，可彻底移除临时模块、workspace 改写、`cjpm init`
  子进程和 `atExit` 清理，`f_app` 的构建与加载逻辑也回归简单。

## 3. 目录与包依赖设计

新增/调整文件：

```
f_version/
  cjpm.toml                              # 如需要，补 --debug-macro 等宏编译选项
  src/
    AppVersion.cj                        # 在 package 后 import ProtectedMacros.*；文件末尾 @ExtractAppVersion()
    ProtectedMacros/
      ExtractAppVersion.cj               # protected macro package fountain::f_version.ProtectedMacros
    extract/
      AppVersionExtractor.cj             # package fountain::f_version.extract（编译期/运行期共用纯逻辑）
      AppVersionExtractor_test.cj        # 单元测试
    AppVersionMacro_test.cj              # 宏展开运行时/编译验证测试（包 fountain::f_version 或 extract 测试）
  test/
    fixtures/...                         # 隔离 fixture 项目（如采用 cjpm build fixture 方案）
f_app/
  src/BuildCommand.cj                    # 删除版本提取与临时模块逻辑
  src/constants.cj                       # 删除 APP_STATIC_RESOURCE_SUFFIX（空则删除文件）
  src/funcs.cj                           # load 正则去掉 _stAtIc__ 分支
```

**包依赖方向（无环）**：

```
fountain::f_version ──imports──> fountain::f_version.ProtectedMacros (宏包)
fountain::f_version.ProtectedMacros ──imports──> fountain::f_version.extract (纯逻辑包)
fountain::f_version.extract            (仅依赖 std，不依赖上述两者)
```

- 纯提取逻辑放在 `fountain::f_version.extract` 而不是 `fountain::f_version` 主包：
  避免“主包导入宏包、宏包又导入主包”的循环依赖，同时让普通单元测试可直接
  `import fountain::f_version.extract.*` 调用。
- `fountain::f_version` 只按 `f_orm` 模式导入宏包并触发展开；
  展开代码位于 `fountain::f_version` 包内，可直接解析 `AppVersion.set(...)`。
- `extract` 包不被 `fountain::f_version` 重导出，不作为对外推荐 API；其公开函数仅服务于
  保护宏的编译期调用与测试。

## 4. 详细设计

### 4.1 纯提取辅助包 `fountain::f_version.extract`

`src/extract/AppVersionExtractor.cj`（包 `fountain::f_version.extract`）提供：

```cj
package fountain::f_version.extract

import std.env.*
import std.fs.*
import std.io.*

/** 解析 cjpm.toml 文本，返回 (version, name)；未找到时对应值为空串。 */
public func parseCjpmInfo(toml: String): (String, String)

/**
 * 从项目目录读取 cjpm.toml 并解析：
 * - 文件缺失/不可读/解析异常：version = ""，name = 目录名；
 * - name 缺失或为空：回退目录名；
 * - version 缺失或为空：保持 ""；
 * 任何情况下不抛异常。
 */
public func extractAppInfo(projectDir: Path): (String, String)

/** 读取项目根 banner.txt：存在、可读且 trimAscii() 非空返回原文；否则返回默认 ASCII banner。 */
public func readBannerOrDefault(projectDir: Path): String

/** 默认 ASCII banner（与旧 BuildCommand.banner() 逐字符一致）。 */
public func defaultBanner(): String
```

**`parseCjpmInfo` 解析规则**（保持旧实现语义并避免干扰键）：

1. 按行遍历（兼容 `\n` / `\r\n`），每行 `trimAscii()`；
2. 跳过空行、`#` 注释行；
3. 仅当行以 `version` 或 `name` 作为独立键起始（`version` 后允许空白再 `=`；
   `name` 同理）时匹配；`cjc-version` 等前缀不同或其它包含 `version`/`name` 的键不得匹配；
4. 取第一个引号（`"`）后的内容直到匹配的结束引号；未闭合或无引号则忽略该行；
5. 支持 `[package]` 与 `[workspace]` 两种根 `cjpm.toml`：不依赖节名，按字段名扫描即可
   （与旧实现一致，`fdemo/cjpm.toml` 的 `[workspace] version` 也能取到）；
6. 一旦 `version` 与 `name` 都非空可提前结束（保持旧行为）；最终 name 为空由
   `extractAppInfo` 用 `projectDir.fileName` 回退。

**`extractAppInfo` 容错**：

```cj
let tomlPath = projectDir.join('cjpm.toml')
var content = ''
try {
    if (exists(tomlPath)) {
        content = String.fromUtf8(File.readFrom(tomlPath))
    }
} catch (_: Exception) {
    content = ''
}
let (version, name) = parseCjpmInfo(content)
let resolvedName = if (name.isEmpty()) { projectDir.fileName } else { name }
(version, resolvedName)
```

- 若 `projectDir.fileName` 仍为空（极端路径），允许为空，不抛异常；
- `File.readFrom` / `String.fromUtf8` 异常全部吞掉并回退默认，不中断编译。

**`readBannerOrDefault`**：

```cj
let path = projectDir.join('banner.txt')
try {
    if (exists(path)) {
        let banner = String.fromUtf8(File.readFrom(path))
        if (!banner.trimAscii().isEmpty()) {
            return banner
        }
    }
} catch (_: Exception) {
    // 读取失败按缺失处理
}
defaultBanner()
```

`defaultBanner()` 返回与旧 `BuildCommand.banner()` 完全一致的字符串
（即旧 raw string 字面量经 `removePrefix('\n')` 后的内容）：

```
  _____                    __         .__
_/ ____\____  __ __  _____/  |______  |__| ____
\   __\/  _ \|  |  \/    \   __\__  \ |  |/    \
 |  | (  <_> )  |  /   |  \  |  / __ \|  |   |  \
 |__|  \____/|____/|___|  /__| (____  /__|___|  /
                        \/          \/        \/
```

实现时直接复制 `f_app/src/BuildCommand.cj:124-130` 的 raw string 字面量并保留
`removePrefix('\n')` 后的结果。

### 4.2 保护宏 `src/ProtectedMacros/ExtractAppVersion.cj`

```cj
protected macro package fountain::f_version.ProtectedMacros

import std.ast.*
import std.env.getWorkingDirectory
import fountain::f_version.extract.*

public macro ExtractAppVersion(_: Tokens): Tokens {
    let projectDir = getWorkingDirectory()
    let (version, name) = extractAppInfo(projectDir)
    let banner = readBannerOrDefault(projectDir)
    // 通过 quote 插值生成字符串字面量；确保包含引号/换行/反斜杠时被正确转义。
    quote(
        private let _ = {=>
            AppVersion.set($banner, $name, $version)
        }()
    )
}
```

实现注意：

- 宏参数 `_: Tokens` 表示不接收属性参数（调用形式固定 `@ExtractAppVersion()`）；
- 宏展开期读取项目根目录：以 `std.env.getWorkingDirectory()` 为准，与旧 `banner()` 使用
  当前工作目录读取 `banner.txt` 一致，并在 `fboot build` 调用 `cjpm build` 的项目目录下验证
  （fixture + `fdemo`/普通应用构建确认读到应用根 `cjpm.toml` 的版本和 `banner.txt`）；
- 若 `quote($banner)` 对字符串插值的转义行为不满足特殊字符场景（引号、反斜杠、换行、
  `#` 等），在宏内用 raw string 字面量或显式转义构造 `Tokens`，由测试中的特殊字符 banner
  编译验证用例保证可编译且值一致；
- 展开体为顶层 `private let _`，在 `f_version` 包初始化时执行一次；
- 不引入任何运行期文件读取，不引用 `cjpm.toml` / `banner.txt` 路径。

### 4.3 `f_version` 包内触发

不新增独立触发源文件（不创建 `f_version/src/imports.cj`），直接调整既有
`f_version/src/AppVersion.cj`（包 `fountain::f_version`）：

```cj
package fountain::f_version

import fountain::f_version.ProtectedMacros.*

public struct AppVersion {
    // ... 既有内容不变 ...
}

@ExtractAppVersion()
```

- 在 `package fountain::f_version` 之后添加 `import fountain::f_version.ProtectedMacros.*`
  （不写 `import fountain::f_version.*`：同包自导入会触发 cjpm 循环依赖，已实测确认）；
- 在 `AppVersion.cj` 文件末尾添加 `@ExtractAppVersion()` 宏调用，与
  `f_orm/src/base/imports.cj:32,38` 的 `@ORMEmbedSensitive()` 同款模式：
  导入保护宏包并以宏调用触发展开；
- 其余设计不变：编译期嵌入字面量，展开后的 `AppVersion.set(...)` 落在
  `fountain::f_version` 包内并引用同包 `AppVersion`；
- `f_version/cjpm.toml` 如因保护宏包编译需要增加参数字段（对照 `f_orm/cjpm.toml:33-34`
  的 `--debug-macro`），在 `[package]` 与 `[target]` 中对齐添加；
- 不需要新增临时模块，也不需要 `f_version` 之外的任何构建步骤。

### 4.4 `f_app` 清理

**`f_app/src/BuildCommand.cj`**：

- 删除以下私有函数：`extract(dir: Path): (String, String)`、`banner(): String`、
  `appVersionModuleName(name: String): String`、`genCode(name: String, version: String): String`；
- `doBuild(path, args)` 精简为：
  1. 打印提示与 `fboot build ${workingDir} --target-dir=${targetDir}`；
  2. 解析 `--key=value` 到 `envvars`，其余参数收集到 `buildArgs`；
  3. 构造 `cjpm build --target-dir=${targetDir} <buildArgs...>`；
  4. `return execute('cjpm', argArray, workingDirectory: workingDir, environment: envvars)`；
- 删除 `version` / `name` / `versionModuleName` / `versionModuleDir` / `addModule` /
  `atExit` / `removeIfExists` / `Directory.create` / `cjpm init` / `File.writeTo` 版本模块生成代码；
- `confirmBuildArgs`、`directories` 行为与 `BuildCommand.command == 'build'` 不变。

**`f_app/src/constants.cj`**：

- 删除 `internal const APP_STATIC_RESOURCE_SUFFIX = '_stAtIc__'`；
- 该文件仅此一项时删除文件（`Package` 源目录中无残留空文件）。

**`f_app/src/funcs.cj`**：

- `load` 第 116 行：
  ```cj
  // before
  load(path, Regex('^lib.*(${extractPattern()}|.+${APP_STATIC_RESOURCE_SUFFIX}).*$'))
  // after
  load(path, Regex('^lib.*(${extractPattern()}).*$'))
  ```
- 保证普通 `lib*` 动态库按 `dylibPattern` 加载的语义不变。

## 5. 测试设计（TDD）

按红-绿-重构执行：先添加测试并确认在旧实现上失败，再实现功能让测试全部通过。
所有测试放在 `f_version` 包内，使用仓颉单元测试框架（`@Test` / `@TestCase`）。

### 5.1 提取逻辑单元测试（`f_version/src/extract/AppVersionExtractor_test.cj`）

| 用例 | 输入 | 断言 |
| --- | --- | --- |
| `testParsePackageVersionAndName` | `[package]\n name = "my_app"\n version = "1.2.3"` | `("1.2.3", "my_app")` |
| `testParseWorkspaceVersionOnly` | `[workspace]\n version = "1.3.2034"`（无 name） | `version == "1.3.2034"`、name 为空，`extractAppInfo` 回退项目目录名 |
| `testParseIgnoresCjcVersionAndComments` | 含 `cjc-version = "1.2.0"`、`# version = "9.9.9"`、`# name = "fake"` | 不误匹配；真实字段缺失时 version 为空、name 为空 |
| `testParseWhitespaceAndQuotes` | 前后空格/制表符、`version = "1.0.0"` | 正常提取 |
| `testNameFallbacksToDirName` | `extractAppInfo` 指向临时目录 `myproj`，`cjpm.toml` 有 version 无 name | `name == "myproj"` |
| `testEmptyNameFallsBackToDirName` | `name = ""` | `name == 目录名` |
| `testMissingCjpmTomlTolerated` | 临时目录无 `cjpm.toml` | 不抛异常；`version == ""`、`name == 目录名` |
| `testUnreadableCjpmTomlTolerated` | 用目录占位模拟读取失败/不可读 | 不抛异常；按缺失回退 |
| `testReadCustomBannerPreservesContent` | 临时目录 `banner.txt` 含多行与前后空白 | 返回原文完全一致 |
| `testReadBlankBannerFallsBackDefault` | `banner.txt` 仅空白/换行 | 返回 `defaultBanner()` |
| `testReadMissingBannerFallsBackDefault` | 临时目录无 `banner.txt` | 返回 `defaultBanner()` |
| `testUnreadableBannerFallsBackDefault` | 路径为目录/读取失败 | 返回 `defaultBanner()`，不抛异常 |
| `testDefaultBannerMatchesLegacyText` | 无自定义 banner | 与旧 `BuildCommand.banner()` 同上 ASCII 文本逐字符一致（含开头两空格、末尾 `\/` 行） |

测试使用 `Directory.createTemp` 创建临时项目目录并在 `finally` 中 `removeIfExists`，
每个用例独立目录，避免相互污染。

### 5.2 宏展开编译验证

1. **包内自展开验证**（单元测试，随 `cjpm test` 编译执行）：
   - `f_version/src/AppVersion.cj` 末尾有 `@ExtractAppVersion()`；测试断言运行期
     `AppVersion.version == f_version/cjpm.toml 的 version`、
     `AppVersion.name == "f_version"`、
     `AppVersion.banner == defaultBanner()`（f_version 目录无自定义 banner.txt）；
   - 该测试在实现前失败（旧代码 `AppVersion` 未被设置），实现后通过，同时证明
     `f_version` 自身展开产物可通过编译并执行。
2. **隔离 fixture 编译验证**（`cjpm build` fixture）：
   - 在 `f_version/test/fixtures/` 放置最小项目（或测试运行时在临时目录生成）：
     - `cjpm.toml`：含自定义 `version`、`name`（及缺 name 变体）并依赖 path `f_version`；
     - `banner.txt`：包含引号、反斜杠、换行的自定义 banner；
     - 源码使用 `import fountain::f_version.*` 的 main/测试打印或断言 `AppVersion` 字段；
   - 测试通过 `std.process.execute('cjpm', ['build', '--target-dir=<隔离目录>'], workingDirectory: fixtureDir)`
     构建，断言退出码 0；必要时运行产物或反序列化验证 `AppVersion` 值等于 fixture 的
     `cjpm.toml`/`banner.txt`；
   - 验证缺失 `cjpm.toml` / `banner.txt` 的 fixture 仍可编译且使用默认值（缺 cjpm 时 version 空、
     name 目录名；banner 默认）；
   - 该测试覆盖：特殊字符转义、name 缺省、banner 读取/默认、缺文件容错、宏展开产物编译。
   - 若 `cjpm build` 对 path 依赖的编译工作目录不是 fixture 根目录（导致读不到 fixture 的
     `cjpm.toml`/`banner.txt`），以此测试为准调整宏的项目根定位实现（保持“读取当前在编译
     应用项目的 cjpm.toml/banner.txt”契约不变）。

### 5.3 `f_app` 回归与静态检查

- `cd f_app && cjpm build` + `cd f_app && cjpm test` 全绿（既有子命令/发布测试不受影响）；
- 静态检查：
  - `BuildCommand.cj` 不再出现 `extract(` / `banner(` / `appVersionModuleName` / `genCode` /
    `addModule` / `atExit` / `cjpm init`；
  - 全局 grep `APP_STATIC_RESOURCE_SUFFIX`、`_stAtIc__` 无源码引用；
  - `funcs.cj` 的 `load` 正则只保留 `extractPattern()` 分支；
  - 构建 `f_version` 与 `fdemo`（如环境允许）确认无 `<name>_stAtIc__` 目录、无 workspace
    `cjpm.toml` 修改，`AppVersion` 值来自应用根 `cjpm.toml` / `banner.txt`。

## 6. 文档更新

**`f_version/README.md`（应用项目版本号章节）**：

- 改为说明：应用项目使用 `fboot build` 时不再创建版本模块；`f_version` 通过保护宏
  `@ExtractAppVersion` 在编译期读取当前项目 `cjpm.toml` 的 `version`/`name`
  （`name` 缺省取目录名）与 `banner.txt`（不存在或空白用默认 ASCII banner），
  展开为顶层 `AppVersion.set(banner, name, version)`；
- 列出缺失 `cjpm.toml` / `banner.txt` 的容错行为；
- 保留 `AppVersion` 结构体公开 API 与“未调用 `set` 返回空串”的说明。

**`f_version/README_en.md`**：与中文版逐段对应同步上述内容。

## 7. 验收

| 项 | 标准 |
| --- | --- |
| 编译 | `cd f_version && cjpm build`、`cd f_app && cjpm build` 成功，不新增 WARNING |
| 单测 | `cd f_version && cjpm test` 全部通过（含新增提取/容错/宏展开测试）；`cd f_app && cjpm test` 通过 |
| 宏形态 | `ExtractAppVersion.cj` 包声明/函数签名符合规格；展开为顶层 `private let _ = {=> ... }()` 并调用 `AppVersion.set` |
| 触发位置 | 未新增 `f_version/src/imports.cj`；`AppVersion.cj` 在 `package` 后含 `import fountain::f_version.ProtectedMacros.*`、文件末尾含 `@ExtractAppVersion()` |
| 提取行为 | 解析/name 缺省/banner 默认/缺文件容错用例全绿；默认 banner 与旧实现逐字符一致 |
| 清理 | `f_app` 中 `BuildCommand` 临时模块逻辑、`APP_STATIC_RESOURCE_SUFFIX`、`_stAtIc__` 加载分支全部移除 |
| 构建实测 | 构建应用/fixture 不生成 `<name>_stAtIc__`、不改 `cjpm.toml`、`AppVersion` 正确设置 |
| 文档 | `f_version/README.md` 与 `README_en.md` 同步，无“创建模块”旧描述 |
| 规格副本 | `openspec/changes/extract-app-version-macro/` 与 `f_version/doc/spec/extract-app-version-macro/` 逐文件一致 |
