---
name: fountain-fuzz-target
description: 当用户要求用 stdx.fuzz 给 fountain 的解析、编解码、协议帧、正则封装等入口写模糊测试目标，或问「怎么对库做 fuzz」「怎么在 CI 里跑 fuzz」「fuzz 跑不起来 / 链接不到 LLVMFuzzerRunDriver」时使用；覆盖 cjc 直编命令、SDK 自带 libfuzzer 的链接写法、crash artifact 处理与夜间跑法。
---

# fountain-fuzz-target — 给库入口写 fuzz target

## 概述

`stdx.fuzz` 是 libFuzzer 的仓颉封装：你提供一个 `(Array<UInt8>) -> Int32` 的函数，引擎按覆盖率反馈变异字节流，命中崩溃就落一个 artifact。

它不是"扫一遍"的工具，是"持续跑"的筛子。单次 5 分钟的价值接近于零；接进 nightly 才有意义。

## 何时使用

- 入口接受不可信字节/字符串：JSON、HTTP 报文、URL、版本号、Duration、base64/hex、协议帧、正则封装
- 想补"人工想不到的输入"，而不是验证已知用例
- 需要给 `fuzz` 编译失败排错（`LLVMFuzzerRunDriver` 未定义、找不到 `libstdx.fuzz.a`）

不用：对象池、缓存、并发原语——它们的风险是状态机与竞态，fuzz 命中率接近零。

## 逐模块推进（不许抽样）

fuzz 也要逐模块覆盖，共 64 个：59 个 `f_*` 目录，加上不带下划线的 `fboot`、`fdbm`、`fmq`、`fprobe`、`fhydra`。清单以磁盘为准，不以根 `cjpm.toml` 为准——59 个 `f_*` 里只有 40 个接入了根依赖，`f_jit`、`f_mq`、`f_protocol`、`f_rpc`、`f_uring` 等 19 个是独立模块，按依赖枚举会静默漏掉。

```bash
bash skills/fountain-release-hardening/scripts/module_sweep.sh --list | wc -l   # 64
```

先跑一遍基线测试，确认模块本身是绿的；基线上就红的模块先修，不要在坏基线上写 target：

```bash
bash skills/fountain-release-hardening/scripts/module_sweep.sh --mode test --timeout 600 --out modules.tsv
```

规则：

- 顺序按根依赖（近似拓扑序），上游坏了不会把下游一起误判；未接入的模块追加在后
- 单模块失败不中断，跑完再汇总；状态只有 `PASS` / `FAIL` / `TIMEOUT`，报告里**不允许出现"未跑"**
- 每个模块要么有一个 target（`assets/fuzz_target.cj` 改入口即可），要么记 `N/A` 并写判据——"没有解析入口"是可接受的判据，"没时间"不是
- 一个 target 只覆盖一个入口。模块有多个不可信输入入口时逐入口建，别用一个 target 假装覆盖全部

## 前提（先确认，否则后面全是白工）

1. **平台**：`stdx.fuzz` 官方文档写明"不支持平台：Windows"。Windows 开发机必须走 WSL；鸿蒙 PC 在融合开发引擎终端里跑。
2. **stdx 已安装**：SDK 自带的 `modules/` 只有 `std`。stdx 是独立包，装在 `<CANGJIE_ROOT>/cangjie-linux-bin/stdx/<版本>/linux_x86_64_cjnative/`。
3. **libfuzzer 不用装 clang**：SDK 自带一份改造过的静态库，路径 `$CANGJIE_HOME/lib/linux_x86_64_cjnative/libclang_rt.fuzzer_no_main.a`（实测存在，2.2 MB）。官方文档另给了 `clang -print-runtime-dir` 的找法，但本仓库的 SDK 已自带，优先用它。

## 编译（实测命令）

```bash
source <fountain>/cangjie.sh
cj env 1.3.0 1.3.0

cjc fuzz_target.cj \
  -L "$CANGJIE_STDX_STATIC_PATH" -lstdx.fuzz \
  --import-path "$CANGJIE_STDX_STATIC_PATH" \
  --link-options="--whole-archive $CANGJIE_HOME/lib/linux_x86_64_cjnative/libclang_rt.fuzzer_no_main.a -no-whole-archive -lstdc++" \
  --sanitizer-coverage-inline-8bit-counters -lpthread \
  -o fuzz_target
```

三个参数缺一不可，原因分别是：

- `--sanitizer-coverage-inline-8bit-counters`：没有插桩就没有覆盖率反馈，fuzz 退化成纯随机。
- `--whole-archive`：cjc 调 ld 时 `libfuzzer.a` 排在 `libstdx.fuzz.a` 前面，后者依赖的 `LLVMFuzzerRunDriver` 会找不到符号。必须整包引入。
- `-lstdc++`：libfuzzer 自身依赖 C++ 标准库。

## 运行

```bash
./fuzz_target -max_total_time=300 -print_final_stats=1     # 5 分钟
./fuzz_target -runs=100000                                 # 定量
./fuzz_target corpus/                                      # 指定语料目录
```

CI 冒烟用 `-max_total_time=60`；nightly 用 30 分钟。首次接入不要上 OSS-Fuzz/ClusterFuzzLite，那是给有专职维护者的项目准备的。

## 目标函数怎么写

- 返回 `Int32`，普通错误一律 `return 0`。**只有确认是缺陷才抛异常**——实测：目标函数抛出的异常会让 libFuzzer 以 `ERROR: libFuzzer: fuzz target exited` 结束整个会话（本次 5 次执行即终止），不是"记录一次崩溃继续跑"。所以把"输入非法"和"实现有 bug"分开。
- 定义域过滤放在入口：空输入直接 `return 0`，避免把"参数缺失"当成崩溃。
- 语料种子用现有单测的输入，效果远好于空跑：把测试里出现过的字符串、报文样本放进 `corpus/`。
- 结构化输入（JSON/HTTP）纯字节变异命中率极低，先给字典（`-dict=`）再考虑文法。

## 崩溃处理

命中后工作目录出现 `crash-<hash>`，同屏打印 `Base64:` 一行。处理顺序：

1. `-runs=1 <artifact>` 复现，确认可重复；
2. 转成一条普通 `@Test` 常量用例（用 `skills/fountain-property-test` 的骨架），**这一条比 artifact 文件重要**——artifact 会随目录清理丢失，回归用例不会；
3. 修实现后重跑，确认 `-runs=1` 不再崩；
4. artifact 与 corpus 不要提交进仓库（体积大且含随机字节），只提交回归用例与字典。

## 执行载体（写代码、跑测试都在这里）

先判平台，再决定**代码与测试的创建、修改**发生在哪（报告与方案属文档，可在任一环境写，它们不改编译产物）。判断完不要来回切：在 Windows 侧写 `.cj`、再回 WSL 编译，会带来 CRLF、路径混用、编辑器写空这三类问题。对 fuzz 来说还多一层——`stdx.fuzz` 本身不支持 Windows，Windows 侧根本编译不过。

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
cat > /mnt/d/docs/work/cangjie/projects/fountain/f_data/fuzz/json_target.cj <<'EOF'
...文件内容...
EOF

# 写法二：必须从 Windows 侧发起时，把上面整段存成 .sh，再执行
MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -- bash /mnt/d/docs/work/cangjie/projects/fountain/skills/.write_target.sh
```

**不要把 heredoc 内联进 `bash -lc '...'`**：经 Git Bash 转发后重定向会失败（实测 `/tmp/x.cj: No such file or directory`）。编译命令里的 `$CANGJIE_STDX_STATIC_PATH` 同理，必须走写法二，否则会变成空值，症状是 `cannot find -lstdx.fuzz`。

落盘后立刻核对三件事：`file` 显示 UTF-8 且不带 CRLF；`wc -c` 非 0（编辑器偶发写空文件）；目标能编译并跑通 `-runs=10`。`.cj` 文件必须带 Apache 2.0 头。

fuzz 目标是独立可执行文件，用 `cjc` 直编、不进 `cjpm` 构建——所以它放哪个目录不影响 `cjpm build`，但**必须放在 `.gitignore` 覆盖的产物目录之外**，否则二进制与 corpus 会被误提交。

## 常见错误

| 错误 | 后果 | 正确做法 |
|---|---|---|
| 在 Windows 上直接 `cjc` | stdx.fuzz 不支持该平台，链接直接失败 | 走 WSL 或融合开发引擎 |
| 漏 `--whole-archive` | `undefined reference to LLVMFuzzerRunDriver` | 按上面的命令整包引入 |
| 目标里 `throw` 表示"输入非法" | 第一次非法输入就终止整个 fuzz 会话 | 非法输入 `return 0`，只有真缺陷才抛 |
| 不插桩 | 覆盖率恒为零，引擎退化为随机尝试 | 必带 `--sanitizer-coverage-inline-8bit-counters` |
| 只跑一次 60 秒就下结论 | 绝大多数缺陷不会在这个窗口内出现 | 接 nightly，按周看产出 |
| 把 crash 文件提交进仓库 | 仓库膨胀，且 artifact 不是回归用例 | 转成 `@Test` 常量用例后丢弃 artifact |

## 测试后必做：写优化方案

每一轮 fuzz 结束（哪怕零命中）都必须落一份优化方案到 `docs/review/<yyyy-MM-dd>/<module>.md`：

- `<yyyy-MM-dd>` 取运行当天，`<module>` 取被测模块目录名（如 `f_data`）
- **文件已存在时不要覆盖**：追加一节 `## 测试驱动的优化方案（fuzz HH:MM）`；同标题小节已存在则替换该小节
- 零命中同样要写：记录 `stat::number_of_executed_units`、`average_exec_per_sec`、语料增长，说明"跑了多少、覆盖到哪、下一轮该换什么策略"。没有产出统计的 fuzz 轮次等于没跑

必需小节，缺一不可：

1. **模块覆盖表与命令**：64 个模块逐行（模块 / 状态 / target 路径 / 执行数），与 `module_sweep.sh` 的 TSV 对齐，表里不许出现"未跑"；再写编译命令、运行参数、时长
2. **命中与产物**：crash artifact 的 Base64 输入、复现命令、已转成的回归用例路径（没有则写"零命中"）
3. **优化方案**：每条给出「位置（`文件:行号`）、根因、改法、优先级 P0–P2、验收方式（回归用例由红转绿；`-runs=1 <artifact>` 只用于复现，不作为验收）」
4. **未验证项与下一步**：语料/字典缺口、只跑了短窗口、未覆盖的分支、下一步该加哪个 target

硬规则：artifact 本身不是交付物，转成 `@Test` 才算；方案里必须能在不重新 fuzz 的前提下复现每条结论。

## 优化方案之后：修复流水线

方案落盘只是第一步。只要方案里有 P0/P1 条目（典型是 crash artifact 对应的缺陷），就必须走完下面五步；零命中时不要为空变更建分支，在方案里写清跑了多少、下一轮换什么策略即可。

1. **建隔离工作区**（**REQUIRED SUB-SKILL:** `using-git-worktrees`）
   先 `git rev-parse --abbrev-ref HEAD` 记下源分支并写进方案头部。分支 `fix/<module>-<主题>-<yyyyMMdd>`，worktree 放 `.worktrees/<同名>`。进入后确认工作区干净、基线 `cjpm test` 全绿。

2. **按 TDD 改**（**REQUIRED SUB-SKILL:** `test-driven-development`）
   先把 artifact 转成常量 `@TestCase` 并确认它失败（`-runs=1 <artifact>` 只是复现，不是回归资产），再改实现。改完重跑 `-runs=1`，并跑一次 `cjpm test` 确认没弄红别的用例。

3. **走 OpenSpec 全流程**（**REQUIRED SUB-SKILL:** `openspec`）
   `openspec update` → `openspec list --json`，**有在途变更先问用户**（继续 / 归档 / 允许并行）。`openspec new change "<module>-<kebab 主题>"`，tasks 里写清"哪个入口、哪类输入、期望的拒绝语义"。propose 后**停下等用户评审**；apply → `openspec validate <name> --strict` → `openspec archive <name>`。

4. **合入并推送源分支**
   源工作区 `git status --porcelain` 为空才合并（共享检出，**禁用 `git stash`**）；`git fetch origin`；`git merge --no-ff fix/<分支名>`；`cjpm test` 全绿；`git push origin <源分支>`；推送前 `git log --oneline origin/<源分支>..HEAD` 自检。

5. **回填**：worktree 路径、分支、变更名、合并提交号写回方案条目；同时记录这次 fuzz 的 target 是否已进 nightly，避免下次重复从零搭。

红线：artifact 与 corpus 不进仓库；不删 worktree、不删分支、不强推；测试没全绿不许合。

## 随包资源

- `assets/fuzz_target.cj`：可编译的目标模板，含"非法输入 return 0 / 真缺陷抛异常"的分离写法
