# Proposal: 增量发布（pub 只打包有变更的模块）

## Why

`fboot pub <x.y.z>` 目前会把 `.modules` 选出的全部模块都依次 `cjpm clean/bundle/publish`，一次发布约 73 个模块、
耗时极长且容易触发制品仓库限流。大部分模块在相邻版本之间并没有代码变更，重复打包没有收益。

## What Changes

改造 `f_app/src/PublishCommand.cj` 的 `publish` 流程，引入「发布前规划」：

- 候选集仍是 `.modules` 选出的 `includes`（`parseModulesSelection` / `resolveModulesSelection`，逻辑不变），
  作为 `ArrayQueue` 入队；
- 已判定的模块记入集合 `s`，队列中再次出现同一模块时忽略；
- 逐个出队模块 `m`：
  - 中心仓没有 `m`（查 `getPackageMetadata` 最新版本）→ 打包发布；
  - 中心仓已有 `m` → 用其最新已发布版本定位 `release-<版本>[.alpha|.beta]` tag，
    `git diff` 判断自该版本到当前工作区是否有实质变更（仅版本号改动不算变更）；
    未变更 → 跳过；有变更 → 打包发布；
  - 发布某模块时，依赖它的模块也必须以同一发布版本重新发布（级联，即使它们未变更也强制发布）；
  - 依赖版本改写：发布某模块时，其 `cjpm.toml` 中同项目模块依赖的版本号取该依赖模块在中心仓的最新已发布版本
    （本次发布的依赖写当前发布版本，本次跳过的依赖写其中心仓最新已发布版本，未变更的依赖不产生新版本）；
- 规划逻辑独立到 `f_app/src/PublishPlan.cj`（纯函数，便于单测）并补 `f_app/src/PublishPlan_test.cj`。

不改公开 API；`ModuleInfo` / 子命令契约不变。
