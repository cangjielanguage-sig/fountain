# Design: 增量发布规划

## 模块边界

- `f_app/src/PublishPlan.cj`（新增，internal）：
  - `PublishPlan`：`toPublish`（本次打包发布的模块）/ `skipped`（跳过的模块）；
  - `planPublish(includes, dependencies, latestPublished, changed)`：候选队列规划（纯逻辑，外部依赖用回调注入）；
  - `resolveDependencyVersions(includes, toPublish, latestPublished, publishVersion)`：依赖版本号解析；
  - `dependencyTargetVersion(line, versions, fallback)`：从依赖声明行解析模块名并取目标版本；
  - `findReleaseTag(tags, version)`：按版本号定位 `release-x.y.z` / `.alpha` / `.beta`；
  - `isVersionOnlyLine(line)` / `isVersionOnlyDiff(diff)`：识别纯版本号改动；
  - `modulesOfChangedFiles(files, moduleNames, rootModule)`：git 变更路径 → 模块名映射；
  - `gitOutput` / `gitTags` / `gitChangedModules`：git 子进程封装（`executeWithOutput`，失败返回 `None`）。
- `f_app/src/PublishCommand.cj`：
  - 新增 `latestPublishedVersion(organization, module)`（中心仓查最新已发布版本，失败按 `checkLoop` 退避重试；
    `600009` → 尚无该模块）；
  - 新增 `planPublishModules(includes, moduleInfos)` 组装回调；
  - `publish(...)` 先算计划、打印清单，再按原依赖顺序逐个发布 `plan.toPublish` 中的模块；
    被跳过模块直接 `moduleInfos.remove(m)`（不执行任何 `cjpm` 命令，依赖方不再等待）。

## 判定流程（对应需求 2.0–2.3）

1. `q = ArrayQueue(includes)`；`s` 为已判定集合，出队时 `s` 已包含则忽略；
2. 中心仓没有 `m`（`latestPublished(m)` 为 `None`）→ 发布 `m`；
3. 中心仓已有 `m`（返回最新已发布版本号 `v`）→ `changed(m, v)`：
   - 基准是 `m` 在中心仓的最新已发布版本号 `v`（不是全局上一个 release tag）；
   - `changed` = 在 `git diff --name-only release-<v>` 中 `m` 有实质变更；
     纯版本号改动（`cjpm.toml` 的 `version` / `cjc-version`、`FountainVersion.cj` 的 `Version` 常量）不算变更；
   - 未变更 → 跳过；
   - 有变更 → 发布 `m`，同时把依赖 `m` 的模块标记为「必须随当前版本发布」并重新入队
     （级联：未变更的依赖方也强制发布，并继续级联到它们的依赖方；如 c 依赖 b、b 依赖 a，b 变更则 c 同版本发布，未变更的 a 跳过）；
4. 依赖版本改写：发布某模块时，其 `cjpm.toml` 中同项目模块依赖的版本号取该依赖模块的**最新已发布版本**——
   本次发布的依赖写当前发布版本 `publishVersion`，本次跳过的依赖写它在中心仓的最新已发布版本
   （未变更的依赖本次没有新版本，写成当前发布版本会指向不存在的制品）；中心仓查不到时回退 `publishVersion`。
   `replaceDependencies` 接收 `dependencyVersions`，逐行用 `dependencyTargetVersion` 取目标版本；
5. 回退：找不到对应 tag、git 不可用、非 git 仓库时 `changed` 视为 `true`（保守地全部发布）。

## 边界场景

- 同名模块重复入队（依赖方重入队）：已判定集合 + 中心仓查询缓存保证每个模块只判定一次；
- 依赖环：与旧逻辑一致不做特殊处理；
- 已发布到当前版本（中断后重跑）：`checkPublished(..., once: true)` 原样保留（dry 模式跳过实际 `cjpm`）。

## 测试

`f_app/src/PublishPlan_test.cj`：`findReleaseTag`、`isVersionOnlyLine`、`isVersionOnlyDiff`、
`modulesOfChangedFiles`、`planPublish`（新模块/未变更跳过/变更只发布自身/级联未变更依赖方同版本发布/未变更传递依赖跳过/基准版本取自中心仓最新已发布版本）、
`resolveDependencyVersions`、`dependencyTargetVersion`，
以及 `gitChangedModules` 的真实临时 git 仓库集成用例。
