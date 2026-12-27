# Spec delta: pub-incremental

## ADDED Requirement: 增量发布规划

`fboot pub <x.y.z>` 不再无条件打包发布全部候选模块，仅发布中心仓缺失或自上一发布版本有实质变更的模块，
以及这些模块在当前版本所需的内部依赖。

### Scenario: 中心仓没有该模块
- Given 模块 `m` 在 `.modules` 选出的候选集中，中心仓查不到 `m` 的任何版本
- When 规划发布
- Then `m` 进入待发布集合，并对其内部依赖递归要求在当前版本发布

### Scenario: 中心仓已有且自上一发布版本未变更
- Given `m` 在中心仓最新已发布版本为 `v`，存在 tag `release-v`（或 `.alpha` / `.beta`）
- And 自该 tag 以来 `m` 目录下只有版本号改动或没有任何改动
- When 规划发布
- Then `m` 跳过，不执行任何 `cjpm` 命令

### Scenario: 中心仓已有且自上一发布版本有变更
- Given `m` 自 `release-v` 以来有实质变更
- When 规划发布
- Then `m` 进入待发布集合；`m` 的内部依赖也必须在当前版本发布（即使它们未变更）；
  同时依赖 `m` 的模块重新进入候选队列进行判定（未变更的依赖方仍跳过）

### Scenario: 已判定模块再次出队
- Given 模块 `m` 已判定（跳过或发布）
- When `m` 再次进入队列
- Then 忽略，不重复查询中心仓、不重复判定

### Scenario: git / tag 不可用
- Given 无法定位上一版本的 tag 或 git 不可用、不在 git 仓库
- When 规划发布
- Then 保守地把模块视为已变更（按原流程发布）
