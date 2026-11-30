---
name: fountain-property-test
description: 当用户要求给 fountain 模块的解析、编解码、时间/版本、集合等纯函数补测试并「尽可能发现边界缺陷」时使用；适用于往返不对称（decode(encode(x)) 不等于 x）、畸形输入导致崩溃或挂起、数值与长度边界、集合代数律、正则回溯这类症状；也用于把一次性手写边界用例升级成可重复生成、可最小化、失败即回归的属性测试。
---

# fountain-property-test — 用属性而不是用例找缺陷

## 概述

属性测试的判据不是"输出等于某个常量"，而是"某个关系必须恒成立"。这让它能在不写具体用例的情况下覆盖巨大输入空间，并且失败时给出**最小反例**——这正是手挑边界用例做不到的部分。

代价是：**没有 oracle 就没有属性测试**。关系写错比不写更糟，因为它会稳定地给出错误的绿灯。

## 何时使用

- 解析/序列化/编码：往返、幂等、语义等价变换
- 安全相关：篡改任意字节必须验签失败、过期必须拒绝
- 数值与长度：边界不溢出、单调、容量不变量
- 集合与缓存：交换律/结合律、淘汰序、容量上限

不用：并发状态机的交错问题（用不变量 + 确定性模拟），纯数据结构的 getter（没有输入空间）。

## 逐模块推进（不许抽样）

测试对象是**全部模块**，共 64 个：59 个 `f_*` 目录，加上不带下划线的 `fboot`、`fdbm`、`fmq`、`fprobe`、`fhydra`。清单以磁盘为准，不以根 `cjpm.toml` 为准——59 个 `f_*` 里只有 40 个接入了根依赖，`f_jit`、`f_mq`、`f_protocol`、`f_rpc`、`f_uring` 等 19 个是独立模块，按依赖枚举会静默漏掉。

```bash
bash skills/fountain-release-hardening/scripts/module_sweep.sh --list | wc -l   # 64
```

逐模块执行用 `skills/fountain-release-hardening/scripts/module_sweep.sh`（已实测：单模块超时、失败不中断、产出 TSV）：

```bash
bash skills/fountain-release-hardening/scripts/module_sweep.sh --mode test --timeout 600 --out modules.tsv
```

规则：

- 顺序按根依赖（近似拓扑序）走，上游坏了不会把下游一起误判；未接入根依赖的模块追加在后
- 单模块失败不中断。一个模块红不代表别的模块没问题，跑完再汇总
- 状态只有 `PASS` / `FAIL`（附错误首行）/ `TIMEOUT`，报告里**不允许出现"未跑"**
- 只有目录缺 `cjpm.toml` 才算 `N/A`，且要写判据

先跑一遍 `--mode test` 拿基线：哪些模块本来就没有测试文件、哪些本来就红。这决定了后面补性质的顺序——基线红的模块先修，别在一个坏的基线上加性质。属性测试本身按模块补：每个有纯函数入口（解析、编解码、排序、时间/版本）的模块至少一条性质；没有任何此类入口的模块记 `N/A` 并写判据，不许默认跳过。

## 前置：确认被测入口在哪个模块

先查依赖方向，再决定测试文件放哪。fountain 的模块依赖是单向的，放错模块会编译不过，或者被迫引入反向依赖。

实测过的例子：`Duration.parse` 不在 `f_time`，它是 `f_data` 里 `extend Duration` 提供的（`f_data` 依赖 `f_time`，反向不可引）。往返性质因此只能写在 `f_data`，`f_time` 只能锁 `toString` 的格式契约。

## 流程

1. **选三条性质**，从六类模板里挑，不要超过三条：往返（`decode(encode(x)) == x`）、幂等（`f(f(x)) == f(x)`）、单调（`a ≤ b ⇒ f(a) ≤ f(b)`）、等价变换（加空白、重排键、换数字表示）、不变量（`size ≤ cap`、计数守恒）、对照参考实现。
2. **写测试骨架**：复制 `assets/property_test.cj`，改 `package` 与三个可替换点（`propParse` / `propRender` / 定义域过滤）。
3. **生成语料**：
   ```bash
   python3 scripts/gen_cases.py --count 300 --seed 20261130 > <module>/src/<模块>_cases_gen.cj
   ```
   把生成文件的 `package` 改成目标模块。语料进仓库并固定 seed——**不可复现的随机测试等于没有测试**。
4. **跑**：`cjpm test`。失败时先看是哪条性质、哪个输入下标。
5. **最小化**：对失败输入做二分截断（保留仍失败的最短前缀/子串），再删单字符。目标是压到"一眼能看懂"的最小形态——字符串类通常 1–3 字符，数值边界可能是二十几个字符的极值串（例如 `-9223372036854775807s1us1ns` 这种），不要为了长度继续削。
6. **回归化**：把最小反例写成一条普通 `@Test`/`@TestCase` 常量用例，留在语料文件之外。语料是探索工具，回归用例是资产。
7. **处理红灯**：修实现；只有确认是标准库缺陷（本仓库修不了）时才 `@Skip[true]` + 一条待办。**不允许把红色用例留在主干**——它会让后续每次 `cjpm test` 都不可信。

## 断言写法（1.3.0 实测）

断言宏只有 `@Assert`，两种形态都可用：`@Assert(布尔表达式)` 与 `@Assert(实际值, 期望值)`。`@Expect(x).toBe(y)` 在 1.3.0 上编译失败：`error: undeclared identifier 'toBe'`——它是别的语言的习惯，不要照搬。

跳过用例用 `@Skip[true]`，本版本没有 `@Ignore`。

需要看中间值时用 `println` 输出，不要试图拼断言消息。需要"跳过输入"时用返回 `None` 的定义域过滤，不要用条件断言——被静默跳过的性质会伪装成通过，所以骨架里有一条 `@Assert(checked > 0)` 兜底。

生成语料时注意 `$`：仓颉字符串里 `$` 会触发插值，语料含 `${` 会导致 `unterminated string interpolation` 编译错误。`gen_cases.py` 已把 `$` 从字符池里排除；自己写生成器时要显式处理。

## 执行载体（写代码、跑测试都在这里）

先判平台，再决定**代码与测试的创建、修改**发生在哪（报告与方案属文档，可在任一环境写，它们不改编译产物）。判断完不要来回切：在 Windows 侧写 `.cj`、再回 WSL 编译，会带来 CRLF、路径混用、编辑器写空这三类问题，是这套技能最常见的失败来源。

| 当前环境 | 判定方式 | 代码与测试的创建 / 修改 / 构建 / 运行，全部在这里 |
|---|---|---|
| Windows | `uname` 含 `MINGW`/`MSYS`，或 `wsl -l -q` 能列出 Ubuntu-24.04 | WSL：`wsl -d Ubuntu-24.04 -- bash -lc '<命令>'`；需要连续操作时先 `wsl` 进交互 shell 再 `cd` 到仓库 |
| 鸿蒙 PC（融合开发引擎） | `uname -m` 为 `aarch64`，且 `CANGJIE_ROOT` 指向 `/mnt/linux_share/...` | 引擎终端内直接执行，**不要加 `wsl` 前缀** |

激活（命令相同，脚本不同）：

```bash
source <fountain>/cangjie.sh        # 融合开发环境
source <fountain>/cangjie-hmos.sh   # 鸿蒙本机
cj env 1.3.0 1.3.0                  # SDK 版本、stdx 版本，按仓库当时版本取
```

写文件也只在载体里做。可靠写法只有两种：

```bash
# 写法一：先 wsl 进交互 shell，再在 WSL 里直接写（首选）
cat > /mnt/d/docs/work/cangjie/projects/fountain/f_data/src/DurationProperty_test.cj <<'EOF'
...文件内容...
EOF

# 写法二：必须从 Windows 侧发起时，把上面整段存成 .sh，再执行
MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -- bash /mnt/d/docs/work/cangjie/projects/fountain/skills/.write_test.sh
```

**不要把 heredoc 内联进 `bash -lc '...'`**：经 Git Bash 转发后重定向会失败（实测 `/tmp/x.cj: No such file or directory`）。同理，命令里含 `$`、`$(...)`、`$?` 时也必须走写法二，否则变量会在本地 shell 被提前展开成空串。

落盘后立刻核对三件事：`file` 显示 UTF-8 且不带 CRLF；`wc -c` 非 0（编辑器偶发写空文件）；`cjpm test` 能过。`.cj` 文件必须带 Apache 2.0 头且在 `package` 之前，`package` 行要与目标模块一致。

语料文件与测试文件必须落在**同一个模块**，`package` 也要改成该模块，否则 `genCases()` 找不到，报的是"未定义标识符"而不是"文件放错层"。

## 常见错误

| 错误 | 后果 | 正确做法 |
|---|---|---|
| 用随机但不固定 seed | 失败后无法复现，等于丢掉了唯一的产出 | seed 写进文件名与注释 |
| 性质写成"结果不为空" | 恒真，永远绿灯 | 写成可反驳的关系（往返、守恒） |
| 只测合法输入 | 崩溃几乎都发生在畸形输入上 | 加一条"畸形必须返回 None 或抛受检异常" |
| 一次写十条性质 | 分不清哪条失败、维护成本爆炸 | 三条起步，跑绿再加 |
| 把语料当回归用例 | 语料随 seed 变，回归就失效 | 最小反例单独固化成常量用例 |
| 测试放进错误模块 | 编译失败或引入反向依赖 | 先查依赖方向再落文件 |

## 测试后必做：写优化方案

属性测试跑完（通过、失败、或只跑绿了一部分）都必须落一份优化方案到 `docs/review/<yyyy-MM-dd>/<module>.md`：

- `<yyyy-MM-dd>` 取运行当天，`<module>` 取被测模块目录名（测试放在 f_data 就写 `f_data`）
- **文件已存在时不要覆盖**：追加一节 `## 测试驱动的优化方案（属性测试 HH:MM）`；同标题小节已存在则替换该小节
- 通过也要写：写出"哪三条性质被验证、覆盖了哪些输入形态、还有哪些形态没被任何性质约束"，最后一项往往就是下次该补的

必需小节，缺一不可：

1. **模块覆盖表与命令**：64 个模块逐行（模块 / 状态 / 性质数 / 结果），与 `module_sweep.sh` 的 TSV 对齐，表里不许出现"未跑"；再写被测入口、性质清单、语料规模与 seed、失败与跳过数
2. **最小反例**：每个失败给一条最短输入、期望行为、实际行为
3. **优化方案**：每条给出「位置（`文件:行号`）、根因、改法、优先级 P0–P2、验收方式（哪条断言会由红转绿）」
4. **未验证项与下一步**：被 `@Skip` 的用例、没覆盖的输入形态、依赖了标准库而无法在本仓库修复的部分

硬规则：修了实现就必须在方案里写清"改了什么、为什么这么改"，否则下一个人只能靠 `git diff` 猜意图；只留测试不改实现的，要在方案里明确标"待决"。

## 优化方案之后：修复流水线

方案落盘只是第一步。只要方案里有 P0/P1 条目（典型是刚发现的最小反例对应的实现缺陷），就必须走完下面五步；只有"待决"项、没有 P0/P1 条目时，在方案里写明原因即可，不要为空变更建分支。

1. **建隔离工作区**（**REQUIRED SUB-SKILL:** `using-git-worktrees`）
   先 `git rev-parse --abbrev-ref HEAD` 记下源分支，写进方案头部。分支 `fix/<module>-<主题>-<yyyyMMdd>`，worktree 放 `.worktrees/<同名>`。进入后确认工作区干净、基线上 `cjpm test` 全绿。

2. **按 TDD 改**（**REQUIRED SUB-SKILL:** `test-driven-development`）
   反例就是你现成的红灯用例：先把最小反例写成常量 `@TestCase`（这一步不能省，语料文件不是回归资产），确认它失败，再改实现到转绿。改完把同类性质再跑一遍，确认没有把别的性质弄红。

3. **走 OpenSpec 全流程**（**REQUIRED SUB-SKILL:** `openspec`）
   `openspec update` → `openspec list --json`，**有在途变更先问用户**（继续 / 归档 / 允许并行）。然后 `openspec new change "<module>-<kebab 主题>"`，把"哪条性质、哪个反例、改成什么语义"写进 specs 与 tasks——属性测试的价值恰恰在语义，只写"修 bug"会让规格失去信息。propose 后**停下等用户评审**，再 apply → `openspec validate <name> --strict` → `openspec archive <name>`。

4. **合入并推送源分支**
   源工作区 `git status --porcelain` 为空才能合并（共享检出，**禁用 `git stash`**）；`git fetch origin`；`git merge --no-ff fix/<分支名>`；`cjpm test` 全绿；`git push origin <源分支>`；推送前 `git log --oneline origin/<源分支>..HEAD` 自检。

5. **回填**：worktree 路径、分支、变更名、合并提交号写回方案条目的"验收方式"列。若反例指向的是标准库缺陷（本仓库修不了），保持 `@Skip` 并把结论留在方案里，不要硬改本仓库去绕过。

红线：不删 worktree、不删分支、不强推；测试没全绿不许合；`@Skip` 只能用于"本仓库无法修复"的情形，不能用来让流水线变绿。

## 随包资源

- `scripts/gen_cases.py`：生成含量阶梯与结构边界的仓颉语料，零第三方依赖
- `assets/property_test.cj`：往返 + 畸形输入两条性质的可编译模板
