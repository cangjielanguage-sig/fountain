# Spec delta: pub-incremental

## ADDED Requirement: 增量发布规划

`fboot pub <x.y.z>` 不再无条件打包发布全部候选模块，仅发布中心仓缺失或自上一发布版本有实质变更的模块；
发布模块的 `cjpm.toml` 中同项目依赖的版本号取该依赖模块在中心仓的最新已发布版本。

### Scenario: 中心仓没有该模块
- Given 模块 `m` 在 `.modules` 选出的候选集中，中心仓查不到 `m` 的任何版本
- When 规划发布
- Then `m` 进入待发布集合；其未变更的依赖模块仍按未变更规则跳过，不强制发布

### Scenario: 中心仓已有且自上一发布版本未变更
- Given `m` 在中心仓最新已发布版本为 `v`，存在 tag `release-v`（或 `.alpha` / `.beta`）
- And 自该 tag 以来 `m` 目录下只有版本号改动或没有任何改动
- When 规划发布
- Then `m` 跳过，不执行任何 `cjpm` 命令

### Scenario: 中心仓已有且自上一发布版本有变更
- Given `m` 自 `release-v` 以来有实质变更
- When 规划发布
- Then `m` 进入待发布集合；同时依赖 `m` 的模块也进入待发布集合，以同一发布版本重新发布
  （级联到它们的依赖方；未变更的依赖方同样强制发布）

### Scenario: 级联发布未变更的依赖方
- Given c 依赖 b、b 依赖 a，b 有变更而 a、c 未变更
- When 规划发布
- Then b 与 c 均以当前发布版本打包发布，a 跳过；b 的 `cjpm.toml` 对 a 的依赖写成 a 在中心仓的最新已发布版本，c 的 `cjpm.toml` 对 b 的依赖写成当前发布版本

### Scenario: 依赖版本按最新已发布版本改写
- Given 模块 `m` 本次发布版本为 `1.3.2031`，其依赖 `f_data` 本次也发布，依赖 `f_base` 本次跳过（中心仓最新已发布版本为 `1.3.2030`）
- When 改写 `m` 的 `cjpm.toml`
- Then `f_data` 写成 `"1.3.2031"`，`f_base` 写成 `"1.3.2030"`（未变更的依赖没有 `1.3.2031` 版制品，不能写成发布版本）

### Scenario: 依赖模块中心仓查不到版本
- Given 某依赖模块既不在本次发布集合中、中心仓也查不到版本
- When 解析依赖版本号
- Then 回退到当前发布版本

### Scenario: 已判定模块再次出队
- Given 模块 `m` 已判定（跳过或发布）
- When `m` 再次进入队列
- Then 忽略，不重复查询中心仓、不重复判定

### Scenario: git / tag 不可用
- Given 无法定位上一版本的 tag 或 git 不可用、不在 git 仓库
- When 规划发布
- Then 保守地把模块视为已变更（按原流程发布）
