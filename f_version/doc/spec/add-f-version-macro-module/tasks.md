# 实施任务清单：新增 `f_version` 模块与 `@ExtractAppVersion` 保护宏

> 严格 TDD：每个行为任务先写失败用例并确认 Red（断言失败而非编译错误/拼写错误），再最小实现转 Green；测试绿后才勾选。融合环境不可达时在交付说明中如实记录，不跳过验证也不伪造通过。
>
> **状态（2026-12-30）**：代码、测试用例与文档已全部写完；当前鸿蒙侧融合环境 SSH 不可达且本机 cjpm 不可用，测试执行与回归（2.2、2.4、3.2、3.5、4.4、6.2、6.3、6.4 archive）待用户在可测试环境补跑后完成。

## 1. 模块骨架与依赖登记

- [x] 1.1 新建 `f_version/` 模块目录：按 `f_verdef/cjpm.toml` 模板写 `f_version/cjpm.toml`（`name = "f_version"`、`version = "1.3.2036"`、`output-type = "dynamic"`、compile-option 含 `--dy-std --debug-macro`、dependencies 声明 `"fountain::f_verdef" = {path = "../f_verdef"}`、repository 指向 `f_version`）。
- [x] 1.2 根 `cjpm.toml` 增加 `"fountain::f_version" = {path = "./f_version"}`；`.modules` 的 `[include]` 增加 `f_version`。
- [x] 1.3 `f_app/src/WorkspaceCommand.cj` 模板 `[dependencies]` 增加 `"fountain::f_version" = "${FVersion}"`（保留 `f_base`/`f_verdef`）；同步更新相关测试或说明（如有）。
- [x] 1.4 示例工作区 `fdemo/cjpm.toml`、`frpcdemo/cjpm.toml`、`fmqdemo/cjpm.toml`、`fdbmdemo/cjpm.toml` 增加 `"fountain::f_version" = {path = "../f_version"}`（保留既有依赖）。

## 2. TDD：提取辅助包 `fountain::f_version.extract`

- [x] 2.1 先写 `f_version/src/extract/AppVersionExtractor_test.cj`（14 用例）：`parseCjpmInfo` 的 `[package]`/`[workspace]`、注释与 `cjc-version` 干扰、空白与引号、未闭合引号；`extractAppInfo` 的 name 回退目录名、空 name 回退、缺 `cjpm.toml` 容错、不可读路径容错；`readBannerOrDefault` 自定义多行与前后空白保留、空白回退、缺失回退、读取异常回退；`defaultBanner` 与旧 `BuildCommand` 文本逐字符一致。
- [ ] 2.2 跑测试确认 Red（当前无实现/断言失败），记录失败输出。
- [x] 2.3 实现 `f_version/src/extract/AppVersionExtractor.cj`（`parseCjpmInfo`、`extractAppInfo`、`readBannerOrDefault`、`defaultBanner`），规则严格按 design §3.4：独立键匹配、注释跳过、引号配对、缺失/异常不抛异常、name 回退 `projectDir.fileName`。
- [ ] 2.4 跑 `f_version` 测试确认 14 用例全绿并勾选 2.1–2.3。

## 3. TDD：保护宏 `ExtractAppVersion` 与根包触发

- [x] 3.1 先写 `f_version/src/AppVersionMacro_test.cj` 与 `f_version/src/AppVersionFixture_test.cj`：
  - 自展开断言 `AppVersion.name == "f_version"`、`version` 等于 `f_version/cjpm.toml` 的 `version`、`banner == defaultBanner()`；
  - fixture 生成临时应用项目（`cjpm.toml` path 依赖 `../..` 的 f_version 与 `../../../f_verdef`），`cjpm build` 后运行 executable，断言自定义 name/version、含 `' " \ \n $` 等特殊字符的 banner 原文、无 banner/空白 banner 的默认值、`[workspace]` 缺 name 回退目录名；（缺 `cjpm.toml` 容错由 extract 单测覆盖）
  - fixture 断言构建前后 `cjpm.toml` 内容一致且项目根不存在任意 `*_stAtIc__` 目录/文件。
- [ ] 3.2 先建立最小可编译骨架（含根包占位但不触发 `AppVersion.set` 的版本），运行测试确认 Red 在于 `AppVersion` 未设置/未匹配断言。
- [x] 3.3 实现 `f_version/src/ProtectedMacros/ExtractAppVersion.cj`：`protected macro package fountain::f_version.ProtectedMacros`、`public macro ExtractAppVersion(_: Tokens): Tokens`，编译期用 `std.env.getWorkingDirectory()` + `extract` 包读取数据，`stringLiteralToken` 转义 `\ " \n \r \t \0 $` 后 `quote` 生成 `private let _ = {=> AppVersion.set($bannerTok, $nameTok, $versionTok) }()`。
- [x] 3.4 写 `f_version/src/f_version.cj`：`package fountain::f_version`、`import fountain::f_verdef.AppVersion`、`import fountain::f_version.ProtectedMacros.*`、`@ExtractAppVersion()`。
- [ ] 3.5 运行 `f_version` 单测与 fixture 测试确认全绿（自展开 + 全部 fixture 场景），勾选 3.1–3.4。
- [x] 3.6 静态核对宏展开形态、文件路径、`cjpm.toml` 无循环依赖告警，确认无运行期读取 `cjpm.toml`/`banner.txt` 的生成代码。

## 4. `f_app` 剥离版本提取与 `_stAtIc__` 逻辑

- [x] 4.1 修改 `f_app/src/BuildCommand.cj`：删除 `extract`、`banner`、`appVersionModuleName`、`genCode` 及 `doBuild` 中临时模块创建/`addModule`/`atExit`/`cjpm init`/生成源码逻辑，保留参数解析、`envvars` 与 `cjpm build` 执行。
- [x] 4.2 删除 `f_app/src/constants.cj`；修改 `f_app/src/funcs.cj`：保留 `addModule`（`ModuleCommand` 仍使用），`load` 去掉 `APP_STATIC_RESOURCE_SUFFIX` 分支，改为全部 `toLoad.add`，正则改为 `^lib.*(${extractPattern()}).*$`。
- [x] 4.3 全局（`f_app/src` 与源码）检索确认无 `APP_STATIC_RESOURCE_SUFFIX`、`_stAtIc__` 源码引用（保留 `AppVersionFixture_test.cj` 的副作用断言）；清理 6 个示例启动脚本的 `_stAtIc__` 过滤分支；确认 `TestCommand` 复用 `doBuild` 无新增编译问题。
- [ ] 4.4 运行 `f_app` 既有测试全绿；如可构建应用，执行一次 `fboot build`/构建冒烟确认临时模块无残留、`AppVersion` 正常设置。

## 5. 文档与生成物同步

- [x] 5.1 新增 `f_version/README.md` 与 `f_version/README_en.md`（成对）：模块职责、依赖 `f_verdef`、保护宏机制、默认 banner、容错行为、应用依赖要求。
- [x] 5.2 根 `README.md` / `README_en.md` 模块列表登记 `fountain::f_version` 并链接模块 README。
- [x] 5.3 更新 `f_app/README.md` / `README_en.md`：删除临时版本模块与 `APP_STATIC_RESOURCE_SUFFIX` 描述，更新 `AppVersion` 来源与 `load` 正则描述。
- [x] 5.4 更新 `f_rpc/README.md` / `README_en.md` 中 `<模块名>_stAtIc__` 版本模块的过时描述为 `f_version` 宏初始化说明。
- [x] 5.5 在 `docs/模块依赖图/` 执行 `extract_deps.py`、`gen_layered_svg.py`、`gen_matrix_svg.py` 重新生成两张 SVG，确认自检输出干净并包含 `f_version → f_verdef` 边。

## 6. 验证与 OpenSpec 收尾

- [x] 6.1 OpenSpec：`openspec validate add-f-version-macro-module --strict` 无错误；核对 proposal/specs/design/tasks 与最终实现一致。
- [ ] 6.2 回归（融合环境可达时）：`fusion_build.sh` 运行 `f_version`、`f_verdef`、`f_app`、`f_rpc`、`f_log`、`f_dbd`、`fdbm` 及受影响示例，记录 BUILD_OK/TEST_OK；环境不可达时如实记录待办。
- [ ] 6.3 执行 `opsx:verify`（或回退三对齐校验），CRITICAL 清零；记录 WARNING/SUGGESTION 与处理决定。
- [ ] 6.4 更新 `f_version/doc/spec/add-f-version-macro-module/` 副本为最终版；提交改动并推送；执行 `opsx:archive` 归档（归档后再次同步副本）。
