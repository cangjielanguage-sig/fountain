# Tasks: 增量发布

- [x] 1.1 新增 `f_app/src/PublishPlan.cj`：`PublishPlan`、`planPublish`、`resolveDependencyVersions`、
      `dependencyTargetVersion`、`findReleaseTag`、`isVersionOnlyLine`、`isVersionOnlyDiff`、`modulesOfChangedFiles`、
      `gitOutput`、`gitTags`、`gitChangedModules`
- [x] 1.2 新增 `f_app/src/PublishPlan_test.cj` 并先以 Red 运行（未实现时编译失败）
- [x] 1.3 `PublishCommand` 接入规划：`latestPublishedVersion`（中心仓查最新已发布版本）、
      `planPublishModules`（组装回调/缓存与依赖版本解析）、`publish` 按计划跳过未变更模块、
      `replaceDependencies` 按依赖模块最新已发布版本改写（不再一律写成当前发布版本）
- [x] 1.4 更新 `f_app/README.md` 与 `f_app/README_en.md` 第 6 节（增量发布规划与依赖版本改写说明）与第 8 节（internal 符号清单）
- [x] 1.5 `cjpm test`（WSL，临时给 local-mode 模块加 `--mock=off`，不提交）：新增 12 个用例全绿；
      基线既有 8 个失败（CountCommand_test 5 / UnitTestCommand_test 3）与本次无关（worktree 路径含 `.worktrees`）
- [x] 1.6 `cjpm build` 通过
- [x] 1.7 级联发布：`planPublish` 中发布某模块时把依赖它的模块标记为必须随当前版本发布并重新入队（未变更也强制发布，继续级联）；
      未变更的依赖仍跳过并按中心仓最新已发布版本改写；补 `cascadesChangedModuleToAllTransitiveDependents`、
      `cascadesUnchangedDependentAndKeepsUnchangedDependencyOnCenterLatest` 用例，同步 README（中英）与文档
