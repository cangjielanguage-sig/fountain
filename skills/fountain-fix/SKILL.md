---
name: fountain-fix
description: 当审查或测试已经跑完、手上有 `docs/review` 模块报告、`docs/penetration_testing` 测试报告或「测试驱动的优化方案」，需要把其中的问题真正修掉时使用；用户说「按报告修」「按 docs/review 最新日期逐模块生成修复方案」「把这些发现改掉」「继续修复流水线」「建 fix 分支修完合入」时同样适用；用本技能并点名某个模块（如 `f_a2a`）要求按审查报告修复时也适用；也适用于修复中途接手（已有 worktree、已开 change、断线重来）。不适用于只出报告、尚未审查就改需求、或只是查 API 的场景。
---

# fountain-fix — 按报告修掉问题（审查与测试的下半场）

## 概述

上游技能只负责产出证据与方案：`fountain-review`、`fountain-pentest-module`、`fountain-release-hardening`、`fountain-property-test`、`fountain-fuzz-target`。本技能负责把方案变成**可合并、可复测、可回溯**的提交，并且**每个问题先有一份落盘的修复方案**：隔离工作树 → 逐模块逐问题写方案（落盘 + 用户确认）→ 逐模块 OpenSpec 六步 + 严格 TDD → 复测 → 合入源分支 → 回填。

**四条不可让渡的原则：**

1. **一项一方案一 change 一提交**——一个发现 / 优化项一份修复方案、一个 OpenSpec change、一个提交，编号能回溯到报告条目。合并或拆分都会让「哪条发现 → 哪个方案 → 哪个提交」断链。
2. **先失败用例**——没看着用例红过就不算修复；实现先写、用例后补的一律删掉重来。
3. **范围就是方案写的那几处**——顺手重构、顺带优化相邻代码一律不做；要做得先回方案补条目、重新立项。
4. **拿不准就查文档**——仓颉特性、std / stdx / 模块 API 拿不准时，先用 `cangjie-doc-lookup` 查本地官方文档（`skill_paths.py check` → `search_docs.py`），方案与实现里引文档位置；查不到写 `待确认`，不凭记忆断言。

## 两种工作模式

| 触发 | 模式 | 读哪份报告 | 方案目录 | 推进 |
| --- | --- | --- | --- | --- |
| 只指定技能，没点名模块 | 模式 1 — 全仓 | `docs/review/<REVIEW_DATE>/` 的全部模块（顺序按 `todo.md`） | `<module>/doc/fix/<REVIEW_DATE>/<module>-<n>.md` | 一个模块的方案全落盘 → 该模块走 OpenSpec → 下一个模块 |
| 同时点名一个模块 | 模式 2 — 单模块 | 只读 `docs/review/<LastDate>/<module>.md`（有 `_v2.md` 用 v2） | `<module>/doc/<LastDate>/<module>-<n>.md` | 该模块的方案全落盘 → 该模块走完 OpenSpec 全流程 |

**判定**：用户原话里点名了仓库内一个模块目录（`f_*`，以及 `fboot` / `fdbm` / `fmq` / `fprobe` / `fhydra` 这类同族目录）→ 模式 2；没点名 → 模式 1。点名多个模块 → 一次只做一个，先问用户从哪个开始；点名的目录在仓库里不存在 → 问用户，不猜。

`<LastDate>` 取审查报告目录的日期（与 `REVIEW_DATE` 同一个值），不是今天。

**两种模式共用**：步骤 1 的隔离工作树、步骤 3 的一项一 change、步骤 4 的复测、步骤 5 的合入与回填。差异只在「读哪份报告、方案放哪、跑几个模块」。

**模式 2 的固定技能**（缺一不可）：`test-driven-development`（逐项 Red → Green → Refactor）、`fountain-develop-framework`（环境、版权头、测试布局、`doc/spec/` 落盘）；改模块 API / 行为时用 `fountain-api-lookup` 查该模块在用版本的签名，语言特性 / std / stdx 拿不准时用 `cangjie-doc-lookup` 查文档。

## 何时使用 / 不使用

用：审查 / 测试报告已落盘，要按它出修复方案并落地；用户说「按报告修」「逐模块生成修复方案」「把这些洞堵了」；修到一半断线要接着做。

不用：只审查 / 只测试（停在上游技能）；新功能开发或修非报告来源的缺陷（`fountain-develop-framework`，工作流 J）；只问 API（`fountain-api-lookup`）。

判定：**报告在，才进修复。** 修复方案可以没有——步骤 2 就是把它逐条写出来；报告缺失就回上游，不在对话里凭印象修。

## 输入契约（进门先确认，缺一项就停）

| 输入 | 来源 | 缺失时 |
| --- | --- | --- |
| 审查日期 `<ReviewLastDate>` | `docs/review/` 下最新的 `YYYY-MM-DD` 目录（`ls -1d docs/review/[0-9]*` 取最后一个） | 问用户指定日期 |
| 问题清单 | 模式 2 只读 `docs/review/<LastDate>/<module>.md`（`_v2` 优先）；模式 1 读 `docs/review/<REVIEW_DATE>/` 全部模块，汇总在 `reviews/<时间戳>/todo.md`、`review_summary.md` | 回上游技能补齐 |
| 逐项改法与验收方式 | 模块报告的「发现 / 建议」；加固 / 属性 / fuzz 的「测试驱动的优化方案」；渗透 `review/<日期>/<module>.md` 第 3 节 | 回上游写方案，或按步骤 2 现场写 |
| 方案落点 | 模式 1：`<module>/doc/fix/<REVIEW_DATE>/<module>-<n>.md`；模式 2：`<module>/doc/<LastDate>/<module>-<n>.md`；都是一题一份 | 步骤 2 创建 |
| 源分支 | `scope.md` 记录的分支；没有 `scope.md` 时取主检出 `git rev-parse --abbrev-ref HEAD`，并写进方案头部 | 问用户，不默认「当前分支」 |
| 修复范围 | review：严重 + 一般；加固 / 属性 / fuzz：P0 + P1；渗透：方案第 3 节逐项 | 问用户，不静默扩大或丢弃 |

**范围门禁：**

- review 的轻微项与 `[存量]` 默认只报不修，纳入与否由用户拍板；用户同意跳过的单列，不混进「已修复」。
- 加固 / 属性 / fuzz 方案里一条 P0/P1 都没有 → 在方案里写「本次无可执行项」后结束，**不为空变更建分支**。
- 渗透报告里修不动的项标 `未落地` 并写原因，不塞进下一项。
- review / 渗透的条目被用户全部跳过时，同样写「本次无可执行项」收尾，**不为空变更建分支**。

## 来源 → 落点对照

| 上游 | 清单 / 方案 | worktree / 分支 | 复测与回填 |
| --- | --- | --- | --- |
| `fountain-review` | `todo.md` + `review_summary.md`；编号 `<module>-<n>`（存量 `<module>-<n>S`） | `.worktrees/review-fix-<YYYYMMDD>` / `fix/review-<YYYYMMDD>` | 逐问题的提交号与 verify 结果，写回方案「修复记录」 |
| `fountain-pentest-module` | `review/<日期>/<module>.md`；编号 `O-xx` / `P-xx` | `.worktrees/pentest-fix-<YYYYMMDD>` / `fix/pentest-<YYYYMMDD>` | 三态结论追加到报告第 8 节；`O-xx` 标落地状态与提交号，写回方案「修复记录」 |
| `fountain-release-hardening` / `fountain-property-test` / `fountain-fuzz-target` | `docs/review/<日期>/<module>.md` 的「测试驱动的优化方案（加固 / 属性测试 / fuzz HH:MM）」小节 | `.worktrees/fix-<module>-<主题>-<YYYYMMDD>` / `fix/<module>-<主题>-<YYYYMMDD>` | 写回方案「修复记录」；fuzz 另记 target 是否进 nightly |

编号：review 用 `<module>-<n>`（存量 `<module>-<n>S`），渗透用 `O-xx`，加固 / 属性 / fuzz 用方案第 3 节的条目序号（`#1`、`#2`…）。提交信息里的 `<id>` 与报告 / 方案里的编号一致。

**修复方案落点**：模式 1 用 `<module>/doc/fix/<REVIEW_DATE>/<编号>.md`（其他来源用其报告所在目录的日期）；模式 2 用 `<module>/doc/<LastDate>/<编号>.md`。两种都是一题一份，随代码、用例、`doc/spec/` 一起提交，不放过程目录。

命名空间固定，互不覆盖：同名 worktree / 分支已存在（同日第二轮）**不复用也不覆盖**，停下问用户换日期后缀还是先处理已有工作树。

收尾策略按上游既有约定：review / 渗透合入后删掉本流程创建的**那一个** worktree 与分支；加固 / 属性 / fuzz 保留它们（它们的红线是不删 worktree、不删分支）。两种都不触碰别人的 worktree / 分支，也不跑 `git worktree prune`。

## 步骤 1 — 环境与隔离工作树

**先定落点，再动手。** Windows → `wsl -d Ubuntu-24.04 bash -lc "<命令>"`（默认发行版缺 liburing，结果不可信）；鸿蒙 PC → 融合开发引擎终端，不加 `wsl` 前缀；Linux 原生 → 就地。`git` 在检出所在侧执行，构建 / 测试在载体侧执行；**改前基线与复测必须同一环境**，WSL 与融合引擎的数字不可比。细节见 `fountain-develop-framework` 的 `references/environment.md`。

按 `using-git-worktrees`（**REQUIRED SUB-SKILL**）先判是否已在隔离工作树：

```bash
GIT_DIR=$(cd "$(git rev-parse --git-dir)" && pwd -P)
GIT_COMMON=$(cd "$(git rev-parse --git-common-dir)" && pwd -P)
git rev-parse --show-superproject-working-tree   # 有输出 = submodule，按普通仓库处理
```

- `GIT_DIR != GIT_COMMON` 且不是 submodule → 已在隔离工作树，**不要再建**，直接进步骤 2。
- 普通检出：优先平台原生 worktree 工具；没有才用 git。建之前确认目录已被 ignore（`git check-ignore -q .worktrees`），没 ignore 就先加进 `.gitignore` 再建——否则整棵树会被提交进仓库。

建树前先在主检出确认工作区干净；脏就停下问用户（提交 / 换干净检出），不擅自 `stash` 或 `checkout`。

```bash
# 主检出，git 侧
# 渗透：SOURCE 从 scope.md 抄；review / 测试类：取主检出当前分支
SOURCE=$(git rev-parse --abbrev-ref HEAD)   # 与用户确认后写进方案头部
git worktree add .worktrees/<命名> -b <分支名> "$SOURCE"
cd .worktrees/<命名>
git status --porcelain                      # 必须为空

# 载体侧（Windows 包 wsl -d Ubuntu-24.04 bash -lc "…"，鸿蒙在引擎终端）
cjpm test                                   # 基线必须全绿
```

- 基点 = 源分支**当前 HEAD**，不是报告里那个快照 commit。从测完到动手之间源分支若已前进，先看新提交有没有碰本模块：碰了就复核方案再改，别在旧认知上施工。
- 基线本来就红 → 停下问用户，**不在坏基线上加修复**（红了无法区分是谁弄的）。
- 此后所有改动、构建、测试、提交都在这个工作树内；主工作区一行不动。

## 步骤 2 — 逐模块生成修复方案（先落盘，再动手）

**先定日期与顺序：**

```bash
REVIEW_DATE=$(ls -1d docs/review/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] | sort | tail -1)
```

- `REVIEW_DATE` 是**审查日期**，不是今天：方案放进 `<方案目录>`（模式 1 是 `doc/fix/<REVIEW_DATE>/`，模式 2 是 `doc/<LastDate>/`），与报告同一天；用户指定日期时以用户为准。
- **模式 1** 的模块顺序按 `reviews/<时间戳>/todo.md` 的 `## <module>` 出现顺序；没有 `todo.md` 时按报告文件名排序。`reviews/` 是过程目录、不入库，worktree 里没有就去主检出读；`docs/review/` 已入库，worktree 里直接可用。**一个模块做完再下一个，不跨模块并行。**

**模式 2 跳过模块排序**：只处理点名的那个模块，问题清单取自 `docs/review/<LastDate>/<module>.md`（`_v2` 优先）；其他模块不读、不写方案。

**每个模块做四件事（模式 2 只做点名的那个）：**

1. **取问题清单**：`todo.md` 的该模块段（严重 + 一般）；没有汇总时读 `docs/review/<REVIEW_DATE>/<module>.md` 的「发现」节，只取严重 + 一般（模式 2 就是这一种，按「发现」节顺序编号）。渗透 / 加固 / 属性 / fuzz 从各自的报告与优化方案取（P0/P1 或方案第 3 节），编号沿用上游。轻微、优化方案、待验证假设不生成修复方案。
2. **先复核再写方案**：报告是快照，问题可能已被后续提交修掉、行号也可能已经变了。逐条读源码 / `git log` 确认仍存在；已消失的也写一份方案，标 `已消失` 并给判据，不硬造修复。方案用到仓颉特性 / API 时，先用 `cangjie-doc-lookup` 查证；改的是模块公开 API 时用 `fountain-api-lookup` 查在用版本，把文档 / 签名出处写进「改法」。
3. **一题一份方案**，写到 `<方案目录>/<module>-<n>.md`（模式 1 = `<module>/doc/fix/<REVIEW_DATE>/`，模式 2 = `<module>/doc/<LastDate>/`；目录不存在就建）。**不合并、不抽样、不覆盖同名文件**：同日重跑改存 `_v2`，头部注明与上一版的关系。
4. **需要用户拍板的先问**：公开 API / 契约变更、行为语义取舍、方案有争议、修复成本明显超出收益、跨模块根因归属——在方案里写「待确认」，用对话或提问工具问用户；把结论（日期 + 选择 + 理由）写回同一节，状态改 `已确认`。结论改变了改法的，先按结论改「改法」再改状态。**`待确认` 的方案不得 propose，更不得 apply。**

**方案模板（缺一节即未完成）：**

```markdown
# <module>-<n> <标题>

- 状态：待确认 / 已确认 / 修复中 / 已修复 / 未落地 / 跳过 / 已消失
- 来源：`docs/review/<REVIEW_DATE>/<module>.md`「<小节标题>」（严重 / 一般；存量）
- 位置：`<文件>:<行号>`
- 根因：一句话说清为什么会错，不重复报告原文
- 改法：改哪几个函数 / 数据结构，保持什么不变量；引用的文档位置
- 影响面：公开 API / 兼容性 / 依赖方向 / README 与规格
- 验证：先失败用例断言什么 + 回归范围（哪些模块 / 用例）
- 优先级：P0 / P1 / P2
- 风险与回退：失败时怎么退，能否分步

## 需要用户确认

- 待确认项：
- 选项与代价：
- 用户结论：<YYYY-MM-DD，选择 X / 理由>

（无需确认时写「无」，并给判据：为什么不需要拍板）

## 修复记录

- OpenSpec change：
- 提交：
- verify：
- 复测：
- 未验证项 / 下一步：
```

- **一个模块的方案全部落盘、该确认的都确认后**，才进步骤 3；模块内按报告顺序逐条修。
- 方案目录是模块的 `doc/` 子树（模式 1 是 `doc/fix/<REVIEW_DATE>/`，模式 2 是 `doc/<LastDate>/`），不是仓库根的 `docs/fix`；随模块入库。
- 方案落盘后按模块先提交一次（`docs(fix): <module> 修复方案`）；之后每个修复提交里更新对应方案的状态与「修复记录」，让方案与代码保持同一条时间线。

## 步骤 3 — 逐模块走 OpenSpec（一项一 change，不合并、不跳过）

```bash
# 0) 环境与在途变更
openspec update && openspec list --json

# 1) 规划：一次只描述一个条目，proposal 引用方案路径与编号
opsx:propose "<id> <标题>"

# 2) 用户评审 design.md / tasks.md —— 门禁，未确认就停在这里
# 3) 评审通过后再往下
opsx:apply            # 严格 TDD：先失败用例，再最小实现
opsx:verify           # CRITICAL 清零
opsx:archive

# 4) 一项一提交（含代码、用例、doc/spec/<变更名>/）
git add -A && git commit -m "fix(<module>): <id> <摘要>"
```

- **按模块推进**：模式 1 一个模块的全部方案走完 verify + archive + 提交，再开下一个模块；模式 2 只跑点名的那个模块，修完即收尾，不自动扩到别的模块。模块内按报告顺序逐条做，不跨模块并行。
- **有在途 change 先问用户**：继续它、归档它，还是允许并行开新的；不自己决定。
- **TDD 两条硬要求**：用例必须在改实现之前跑红，红灯贴进 `tasks.md` 或 `verify` 记录；断言来自方案条目的验收方式（渗透是第 3 节），不许换成更容易通过的弱断言。
- **拿不准先查文档**：写用例 / 改实现前，对仓颉特性、std / stdx 先跑 `cangjie-doc-lookup` 的 `skill_paths.py check` 与 `search_docs.py`；改模块公开 API / 配置时用 `fountain-api-lookup` 按在用版本查签名。文档与实现不一致时，把差异写进 `tasks.md` 并停下问用户。
- **反例先固化成常量用例**：属性测试的最小反例、fuzz 的 crash artifact，先落成 `@TestCase` 并确认它红。artifact / corpus 不进仓库——它们不是回归资产。
- **跨模块**：根因在别的模块（如经 `f_protocol` 可达的 `f_codec` 缺陷）时，proposal 标双归属（入口模块 / 根因模块），提交信息用根因模块名，统计只算一次。
- **加固类**的可回归判据是脚本：`surface_audit.sh` 退出码由 1 变 0、`readelf` 断言、NEEDED 里不再出现某个库。为让它通过去放宽白名单或删断言，等于把检查做废。
- **公开 API / 设计变更**：停下问用户，不自行扩大；契约保守（能加重载就不改既有签名）。
- **修不动**（复现不了、方案有争议、需要改公开 API）：停下问用户并标 `未落地`，不跳过、不塞进下一项。

## 步骤 4 — 复测（合并前，在 fix 分支上做）

对每条原发现重跑上游的验证用例，取三态：`已修复` / `仍存在` / `回归`。结论**追加到原报告**（渗透第 8 节；review 在模块报告末尾加「复测」小节），同时写回方案里的「修复记录」，不新开 `_retest.md`——一条问题一条时间线。

复测命令沿用上游：加固用 `surface_audit.sh` + `readelf` 断言，fuzz 用 `-runs=1 <artifact>` 复现后再 `cjpm test`，属性用 `cjpm test`，渗透重跑原报告里的攻击用例，review 重跑 apply 里写的用例。

性能 / 资源类必须给改前改后对照：同一 SDK、同一机器、同一环境、`-O2`（`cjpm test` 默认 `-O0`，同代码可能差一个数量级）、同一输入规模与分布、同一并发度；报绝对值 + 单位 + 中位数 + 离散程度。一次最快值不算证据，只报比例不算证据。

收益没达到方案里的断言 → 不「差不多就行」：要么继续改，要么把断言退回「待验证假设」并说明原因，经用户确认。数据不成立就撤回该优化，不留「看起来更快」的代码。

回归不止新用例：跑项目套件（`cjpm test` 全量 + 受影响模块；应用侧按 `fboot test` / 冒烟）。红的用例——包括不是本次引起的——按名写进汇报，别让滚过去的红字变成隐瞒。

## 步骤 5 — 合入与收尾

```bash
# 1) 先在 fix 分支上跑全量回归 + 步骤 4 的复测判据；全绿才往下
# 2) 回主检出合入
MAIN=$(cd "$(git rev-parse --path-format=absolute --git-common-dir)/.." && pwd)
cd "$MAIN"                      # 回主检出（git-common-dir 的父目录）
git status --porcelain          # 非空 → 停下问用户；不改不 stash（共享检出）
git fetch origin
git checkout <源分支>
git merge <分支名>              # 能快进就快进；上游方案写 --no-ff 的按方案
# 3) 合并后再跑一次全量回归，全绿才推
git log --oneline origin/<源分支>..HEAD   # 只含本次提交
git push origin <源分支>
```

仅 review / 渗透在推送后清掉本流程创建的那一个（加固 / 属性 / fuzz 的约定是保留）：

```bash
git worktree remove .worktrees/<命名>
git branch -d <分支名>
```

- 删除只按「来源 → 落点对照」的收尾约定执行：review / 渗透删本流程创建的那一个 worktree 与分支，加固 / 属性 / fuzz 保留；别人的 worktree / 分支（包括看起来 prunable 的）一律不动，`git worktree prune` 不跑。
- 冲突：停下问用户，不擅自选边，不在源分支上 `--theirs` 糊过去。源分支期间被别人推进过 → 先告知再合。
- 测试没全绿不许合、不许推，也不强推。
- **不回填不算完**：worktree 路径、分支名、change 名、合并提交号写回**方案**的「修复记录」（以及报告对应位置：`O-xx` 状态、报告第 8 节）；review 类没有验收列，就在汇报里按问题给提交号。

## 步骤 6 — 汇报

先说方案落盘情况（`<方案目录>` 下共几份、已确认 / 待确认 / 已消失各几条），再按项列「编号 / 提交号 / verify 结果 / 复测三态 / 性能前后数据」，说明已合入哪个源分支并推送，以及 worktree 与分支的处置（review / 渗透已删；加固 / 属性 / fuzz 保留）；跳过与 `未落地` 的项单列并注明原因。不输出报告全文，给目录路径。

## 红旗 — 出现任一条即停下重来

| 你正想做 | 现实 |
| --- | --- |
| 用户点名了模块，却按全仓生成方案 | 模式 2 只修该模块；全仓是模式 1 |
| 没点名模块却只修一个模块 | 模式 1 必须覆盖 `todo.md` 的全部模块 |
| 模式 2 把方案写到 `doc/fix/<日期>/` | 模式 1 才是 `doc/fix/`；模式 2 用 `<module>/doc/<LastDate>/` |
| 点名多个模块就合成一批做 | 一次一个，先问用户从哪个开始 |
| 模式 2 用旧的 `<module>.md` 而忽略 `_v2` | 有 `_v2` 以 v2 为准 |
| 没读 `docs/review` 最新日期就开始写方案 | 日期与目录会错位；先取 `REVIEW_DATE`，方案与报告同一天 |
| 方案只在对话里说，没写进 `<方案目录>` | 下一个人拿不到；一题一份落盘，随代码提交 |
| 一个模块只写了几条方案就进 OpenSpec | 剩下的问题又会回到「凭印象修」；该模块全部方案落盘再开工 |
| 需要用户拍板的问题自己定了 | 契约 / 语义 / 成本取舍不能替用户拍板；写「待确认」并问 |
| 确认结论只留在对话里，没写回方案 | 换个会话就丢了；日期 + 选择 + 理由写进「需要用户确认」 |
| 同名方案直接覆盖 | 历史判断丢失；改存 `_v2` 并注明与上一版的关系 |
| 审查是快照，不复核就照抄 | 问题可能已被修掉；逐条读源码 / `git log` 确认，已消失的标 `已消失` |
| 一个模块没修完就开下一个模块 | 模块内要闭环；跨模块并行会让复测与提交失去边界 |
| 报告 / 方案没落盘就开始改 | 那是在凭对话记忆修，没有验收口径；回上游补齐 |
| 先改实现，回头补用例 | TDD 铁律：没看着红过就不知道测的是不是问题；删掉实现从 Red 重来 |
| 凭记忆写仓颉 API / 语言特性 | 先查 `cangjie-doc-lookup`（`skill_paths.py check` → `search_docs.py`）；查不到写 `待确认`，别猜 |
| 「这个改动太小，不用写用例」 | 加固、边界、并发类修复恰恰最容易「看起来对」；写不出断言就退回假设区 |
| 一个 change 塞多个问题 / 一个问题拆多个提交 | 可回溯性断链，复测时说不清哪个提交对应哪条发现 |
| design / tasks 没过评审就 apply | propose 是门禁；跳过评审等于替用户拍板设计 |
| 顺手把相邻代码重构了 | 范围就是方案那几处；新想法回方案补条目，下次立项 |
| 修不动就跳过、不写原因 | 停下问用户，标 `未落地` 并单列；静默跳过等于伪造进度 |
| 测试没全绿就合 / 带红推送 / 强推 | 不许。红着合并让后续每次 `cjpm test` 都不可信 |
| 合到「当前分支」 | 合回记录的源分支；分支不对就问 |
| 删别人的 worktree / 分支，或跑 `prune` | 只删本流程创建的那一个 |
| 用 `git stash` 清理共享检出 | 源检出可能被别的会话共用；非空就停下问 |
| 把 artifact / corpus / `reviews/` / `pentests/` 提交进仓库 | 只提交方案（`<module>/doc/` 下的修复方案）、回归用例与交付报告（`docs/review/`、`docs/penetration_testing/`） |
| 复测新开一份 `_retest.md` | 追加到原报告，保持一条问题一条时间线 |
| 拿一次最快值、或跨环境数字下结论 | 不算证据：中位数 + 离散程度 + 同环境对照 |
| 为了过检查去改白名单 / 降断言 | 断言来自方案；改判据就是改需求，得用户点头 |
| 在 Windows 侧直接跑 `cjpm` / `cjc` | 进 `wsl -d Ubuntu-24.04`；默认发行版缺 liburing，结果不可信 |
| 拿 WSL 的基线对比融合引擎的复测 | 跨环境不可比；换环境就重采基线并标注 |
| 修完就结束，不回填报告 | 下一个人只能靠 `git diff` 猜意图；路径 / 分支 / change / 提交号必须写回 |

## 常见错误

| 错误 | 后果 | 正确做法 |
| --- | --- | --- |
| 模式 2 的方案目录用了 `doc/fix/` | 与模式 1 混在一起，找不到 | 模式 2 用 `doc/<LastDate>/` |
| 模式判断靠猜 | 全仓 / 单模块跑错方向 | 点名了不存在的模块、或点名多个 → 问用户 |
| 方案写到 `docs/fix/` 或仓库根 | 不属于任何模块，入库与查找都乱 | `<module>/doc/fix/<ReviewLastDate>/` 或 `<module>/doc/<LastDate>/` |
| 日期目录用今天 | 与审查报告对不上，回溯断链 | 用 `REVIEW_DATE`（审查日期） |
| 方案编号与 `todo.md` 不一致 | change / 提交 / 报告三方对不上 | 沿用报告编号，一处定义处处引用 |
| 多条问题塞进一份方案 | 无法单独确认、单独 change | 一题一份 |
| 「需要用户确认」只写「无」不给判据 | 事后无法判断当初该不该问 | 写「无」时也给判据 |
| 方案没有可断言的验证 | apply 时不知道用例该怎么红 | 「验证」写断言内容与回归范围 |
| 方案 / 用例引用了不存在的 API | 编译失败或语义写错 | 写之前查 `cangjie-doc-lookup`，出处写进方案 |
| 新增 `.cj` 没带 Apache 2.0 版权头 / 放在 `package` 之后 | 仓库规范不通过 | 头放 `package` 之前，年份取新建年 |
| 提交里混着 CRLF | diff 噪声、脚本执行失败 | 待提交文件换行符统一 LF |
| 公开 API 改了但 README 没更 | 中英文档与实现分叉 | README 与 README_en 成对同步 |
| 规格只留在 `openspec/` | 该目录可能被 ignore，回溯不到 | 同步到 `<模块>/doc/spec/<变更名>/` |
| 用例放在错误的模块 | 编译失败或引入反向依赖 | 先查依赖方向，用例放语义所属的层 |
| 把 `@Skip` 当绿灯 | 缺陷被静默吞掉 | 只用于「本仓库无法修复」，并写进方案的「未验证项 / 下一步」 |

## 前置与依赖

- **REQUIRED SUB-SKILL:** `using-git-worktrees` — 步骤 1 的隔离判定与建树按它走。
- **REQUIRED SUB-SKILL:** `test-driven-development` — 步骤 3 每项都走 Red → Green → Refactor，进 apply 前加载。
- **REQUIRED SUB-SKILL:** `opsx-propose` / `opsx-apply` / `opsx-verify` / `opsx-archive` — 一项一次 change，六步不合并。
- **REQUIRED BACKGROUND:** `fountain-develop-framework` — 执行环境（WSL / 融合引擎）、版权头、测试布局、`doc/spec/` 落盘与交付约定。
- **REQUIRED BACKGROUND:** `fountain-api-lookup` — 模式 2 改模块公开 API / 配置时，按在用版本查签名与用法（`fountain_lookup.py`），不凭 README 摘要或记忆。
- **REQUIRED SUB-SKILL:** `cangjie-doc-lookup` — **拿不准的仓颉特性 / API 必须查阅**：写方案、写用例、改实现前先跑 `scripts/skill_paths.py check`，再用 `scripts/search_docs.py <关键词>` 定位并读原文；查不到就在方案里写 `待确认`，不凭记忆断言。

技能没装时不要手写流程：`python <skill-root>/scripts/install_skill.py fountain`（从 fountain 仓库 `skills/` 装全部），装完 `install_skill.py list` 复验。

## 完成后的汇报

先给方案目录与条数（已确认 / 待确认 / 已消失 / 跳过），再按「编号 / 提交号 / verify / 复测三态 / 性能数据」逐项列；末尾给合入的源分支、推送状态、worktree 与分支的处置（review / 渗透已删，其余保留）、跳过与未落地项及原因。
