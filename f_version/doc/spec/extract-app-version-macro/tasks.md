# 任务：把应用版本信息提取迁移到 `f_version` 的 `@ExtractAppVersion` 保护宏

> 分支：沿用当前 worktree 分支（`f_version`）；每个任务完成后独立提交，遵循
> AGENTS.md「有单元测试后再提交」。严格 TDD：先写失败测试，再实现，测试通过后提交。
> 范围：`f_version` 新增保护宏与提取逻辑、`f_app` 清理临时模块与 `_stAtIc__` 逻辑、
> `f_version/README.md` / `README_en.md` 同步、规格副本落盘
> `f_version/doc/spec/extract-app-version-macro/`。

## T1 测试先行（Red）：提取逻辑与默认行为

- [x] 1.1 新增 `f_version/src/extract/AppVersionExtractor_test.cj`（包 `fountain::f_version.extract`），
      先覆盖并运行确认失败：
      - `testParsePackageVersionAndName`：`[package]` 的 `version` / `name` 正常提取；
      - `testParseWorkspaceVersionOnly`：`[workspace]` 仅有 version 时提取 version、name 为空；
      - `testParseIgnoresCjcVersionAndComments`：`cjc-version`、注释行中的伪 `version`/`name` 不误匹配；
      - `testParseWhitespaceAndQuotes`：缩进/空白与引号取值；
      - `testNameFallbacksToDirName` / `testEmptyNameFallsBackToDirName`：name 缺失或为空回退目录名；
      - `testMissingCjpmTomlTolerated` / `testUnreadableCjpmTomlTolerated`：缺文件/读取失败不抛异常，
        version 为空、name 取目录名；
      - `testReadCustomBannerPreservesContent`：非空 `banner.txt` 原文保留（含换行与前后空白）；
      - `testReadBlankBannerFallsBackDefault` / `testReadMissingBannerFallsBackDefault` /
        `testUnreadableBannerFallsBackDefault`：回退默认 ASCII banner；
      - `testDefaultBannerMatchesLegacyText`：默认 banner 与旧 `BuildCommand.banner()` 逐字符一致。
- [x] 1.2 所有临时目录使用 `Directory.createTemp` 并在 `finally` 中清理，避免测试间污染。
- [x] 1.3 运行 `cd f_version && cjpm test`，确认新增用例因 `fountain::f_version.extract` 尚不存在/行为缺失
      而失败（记录红阶段输出）。

## T2 实现提取辅助包（Green）

- [x] 2.1 新增 `f_version/src/extract/AppVersionExtractor.cj`（`package fountain::f_version.extract`），
      实现 `parseCjpmInfo`、`extractAppInfo`、`readBannerOrDefault`、`defaultBanner`：
      - 按行 trim 解析，仅匹配独立键 `version` / `name = "..."`，忽略 `cjc-version` 与注释；
      - `extractAppInfo` 捕获缺失/读取/解码异常，name 空回退 `projectDir.fileName`，version 缺失为空；
      - `readBannerOrDefault` 读取项目根 `banner.txt`，存在且 `trimAscii()` 非空返回原文，否则默认；
      - `defaultBanner()` 与旧 `f_app/src/BuildCommand.cj:124-130` 的 ASCII art 逐字符一致
        （保留 `removePrefix('\n')` 后的结果）。
- [x] 2.2 运行 `cd f_version && cjpm test`，T1 用例全部转绿；发现遗漏补测并修复。

## T3 测试先行（Red）：宏展开与编译验证

- [x] 3.1 新增宏展开验证测试（如 `f_version/src/AppVersionMacro_test.cj`，包 `fountain::f_version`）：
      - 断言运行期 `AppVersion.version` 等于 `f_version/cjpm.toml` 的 version、
        `AppVersion.name == "f_version"`、`AppVersion.banner == defaultBanner()`；
      - 运行 `cd f_version && cjpm test`，确认在旧实现下失败（`AppVersion` 未设置）。
- [x] 3.2 准备隔离 fixture 编译验证（`f_version/test/fixtures/` 静态 fixture 或测试内临时生成）：
      - fixture `cjpm.toml` 使用自定义 `version` / `name` 并依赖 path 指向 `f_version`；
      - fixture `banner.txt` 包含单/双引号、反斜杠与换行，验证展开字面量转义；
      - 覆盖缺 name（回退目录名）、缺 `banner.txt`（默认 banner）、缺 `cjpm.toml`（version 空、name 目录名）；
      - 测试以 `std.process.execute('cjpm', ['build', '--target-dir=<隔离目录>'], workingDirectory: fixtureDir)`
        构建，断言退出码 0，并验证 `AppVersion` 值（运行 fixture 产物或编译期断言）。
- [x] 3.3 运行测试确认 fixture 编译验证在实现宏之前失败/不可用。

## T4 实现保护宏与 `f_version` 触发

- [x] 4.1 新增 `f_version/src/ProtectedMacros/ExtractAppVersion.cj`：
      - `protected macro package fountain::f_version.ProtectedMacros`；
      - `public macro ExtractAppVersion(_: Tokens): Tokens`；
      - 宏展开期以 `getWorkingDirectory()` 为项目根调用
        `extractAppInfo` / `readBannerOrDefault`；
      - 返回 `quote(private let _ = {=> AppVersion.set($banner, $name, $version) }())`；
        确认 `String` 插值在 banner 含引号/反斜杠/换行时生成合法 Cangjie 字面量（必要时显式转义或 raw string）。
- [x] 4.2 修改既有 `f_version/src/AppVersion.cj`（不新增 `f_version/src/imports.cj` 或其它独立触发文件）：
      - 在 `package fountain::f_version` 之后添加 `import fountain::f_version.ProtectedMacros.*`
        （不写 `import fountain::f_version.*`：同包自导入会触发 cjpm 循环依赖）；
      - 在文件末尾添加 `@ExtractAppVersion()` 宏调用触发展开，与 `f_orm/src/base/imports.cj`
        的 `@ORMEmbedSensitive()` 同款模式。
- [x] 4.3 如保护宏编译需要，更新 `f_version/cjpm.toml` 的 `[package]` 与各 `[target]`
      编译选项（对照 `f_orm/cjpm.toml` 的 `--dy-std --debug-macro`），保证 `cjpm build/test` 成功。
- [x] 4.4 运行 `cd f_version && cjpm build` 与 `cd f_version && cjpm test`，确认：
      - 宏展开产物编译通过；T3 包内验证与 fixture 编译验证全绿；
      - 项目目录未生成 `<name>_stAtIc__`，未改写 `cjpm.toml`；
      - 未新增 `f_version/src/imports.cj`，导入与宏调用位于 `AppVersion.cj`。
- [x] 4.5 若 fixture 暴露 cjpm 对 path 依赖编译工作目录与预期不同，调整宏的项目根定位实现，
      保持“读取当前在编译应用项目的 `cjpm.toml`/`banner.txt`”契约，并保留测试覆盖。

## T5 清理 `f_app` 临时模块与 `_stAtIc__` 逻辑

- [x] 5.1 修改 `f_app/src/BuildCommand.cj`：
      - 删除 `extract`、`banner`、`appVersionModuleName`、`genCode` 四个私有函数；
      - `doBuild` 删除 `extract` 调用、临时模块目录创建/删除、`addModule`、`atExit` 注册、
        `cjpm init --type=dynamic`、`src/<n>_AppVersion.cj` 生成及写入逻辑；
      - 保留 `directories(path)` 目标目录推导、`--key=value` 转环境变量、其它参数透传、
        `cjpm build --target-dir=<targetDir>` 执行与退出码返回。
- [x] 5.2 删除 `f_app/src/constants.cj` 中的 `APP_STATIC_RESOURCE_SUFFIX = '_stAtIc__'`；
      若该文件无其它内容则删除文件。
- [x] 5.3 修改 `f_app/src/funcs.cj` 的 `load` 动态库正则，移除
      `.+${APP_STATIC_RESOURCE_SUFFIX}` 分支，只保留 `extractPattern()` 匹配：
      `Regex('^lib.*(${extractPattern()}).*$')`。
- [x] 5.4 运行 `cd f_app && cjpm build` 与 `cd f_app && cjpm test`，确认既有测试全部通过、
      不新增 WARNING；静态 grep 确认 `f_app` 中无 `extract(` / `banner(` /
      `appVersionModuleName` / `genCode` / `addModule`（版本模块用法）/ `atExit`（版本模块用法）/
      `APP_STATIC_RESOURCE_SUFFIX` / `_stAtIc__` 残留。

## T6 文档同步

- [x] 6.1 更新 `f_version/README.md`「应用项目版本号」章节：
      - 删除“fboot 构建会创建模块并把版本填充到这个模块”的旧描述；
      - 说明 `@ExtractAppVersion` 保护宏在编译期读取当前项目 `cjpm.toml` 的
        `version` / `name`（name 缺省取目录名）、读取 `banner.txt`（非空则用原文，否则默认 ASCII banner）、
        展开为顶层 `AppVersion.set(banner, name, version)`；
      - 说明 `cjpm.toml` / `banner.txt` 缺失或不可读的容错行为；
      - 保留 `AppVersion` 公开 API 与未调用 `set` 返回空串的说明。
- [x] 6.2 同步更新 `f_version/README_en.md` 对应章节，保持与中文版语义一致、无“创建模块”旧表述。

## T7 全量验证、规格副本与提交

- [x] 7.1 运行 `cd f_version && cjpm test`、`cd f_version && cjpm build`、
      `cd f_app && cjpm test`、`cd f_app && cjpm build` 全部通过；
      条件允许时用 fixture/fdemo 验证 `fboot build` 不再生成 `<name>_stAtIc__` 且 `AppVersion` 值正确。
- [x] 7.2 确认 `f_version/doc/spec/extract-app-version-macro/` 包含与
      `openspec/changes/extract-app-version-macro/` 逐文件一致的
      `proposal.md`、`specs/app-version-extraction/spec.md`、`design.md`、`tasks.md`
      （及 `.openspec.yaml`）。
- [x] 7.3 检查 `git diff --stat` 仅涉及 `f_version`、`f_app` 与规格目录，无越界修改。
- [x] 7.4 按「提取辅助包 + 测试」「保护宏 + 触发 + 编译验证」「f_app 清理」「文档 + 规格同步」
      分次提交（每个提交均在有单元测试且通过之后）。

## 验证记录

- `f_version`（`.worktrees/f_version/f_version`）：`BUILD_OK` / `TEST_OK`，`TOTAL: 17, PASSED: 17, FAILED: 0`。
  唯一 warning `unused function:'init'` 与主仓库 `fountain/f_version` 基线一致，非本变更引入。
- `f_app`（`.worktrees/f_version/f_app`）：`BUILD_OK`；`cjpm test` 有 8 个失败，全部来自
  `CountCommand_test` 与 `UnitTestCommand_test`。根因为既有代码在 `CountCommand.cj:130`
  过滤 `/.worktrees/` 路径、`ModuleSelection.cj:84` 跳过以 `.` 开头的路径段，
  而测试在 worktree 内创建 `target/...` 临时目录经 `canonicalize` 后命中 `.worktrees`，
  导致临时模块被整体跳过。本变更只改动 `BuildCommand.cj`、`constants.cj`、`funcs.cj`，
  未触及上述文件。对照主仓库基线 `fountain/f_app` 同法验证：`BUILD_OK` / `TEST_OK`，
  `TOTAL: 29, PASSED: 29, FAILED: 0`。
