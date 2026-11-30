---
name: fountain-release-hardening
description: 当用户要求给 fountain 的 `f_*` 模块做发布前加固与依赖取证时使用：确认动态库有没有多余导出符号、有没有残留调试信息或绝对 RPATH、RELRO/NX 是否达标、依赖链（含 SDK 自带第三方库如 pcre2）有没有已知漏洞；也适用于「这个库能不能发」「导出面有没有问题」「有没有已知 CVE」「补丁版发布前验收」这类问法。产出可回归的白名单基线与一份带命令证据的结论。
---

# fountain-release-hardening — 发布前加固与依赖取证

## 概述

一条原则：**判据先于结论**。没有白名单，"多余导出"无从判定；没有查询链接，CVE 不算证据。这个技能把两件事固化成脚本：导出面/加固基线的比对，以及依赖清单的取证任务表。

它不负责利用链验证（那是 `fountain-pentest-module`），也不负责代码质量（那是 `fountain-review`）。

## 何时使用

- 模块要发版或发补丁，需要给"能不能发"的结论
- 怀疑 `.so` 暴露了内部符号、残留调试信息、RPATH 指向可写目录
- 要回答"依赖里有没有已知漏洞"，包括 SDK 打包进来的第三方库
- 想把一次性的加固检查变成每个 PR 自动跑的基线

## 逐模块推进（不许抽样）

审计对象是**全部模块**，共 64 个：59 个 `f_*` 目录，加上不带下划线的 `fboot`、`fdbm`、`fmq`、`fprobe`、`fhydra`。清单以磁盘为准，不以根 `cjpm.toml` 为准——59 个 `f_*` 里只有 40 个接入了根依赖，`f_jit`、`f_mq`、`f_protocol`、`f_rpc`、`f_uring` 等 19 个是独立模块，按依赖枚举会静默漏掉。

```bash
bash skills/fountain-release-hardening/scripts/module_sweep.sh --list | wc -l   # 64
```

逐模块执行用 `scripts/module_sweep.sh`（已实测：单模块超时、失败不中断、产出 TSV）：

```bash
bash skills/fountain-release-hardening/scripts/module_sweep.sh --mode build --timeout 600 --out modules.tsv
```

规则：

- 顺序按根依赖（近似拓扑序）走，上游坏了不会把下游一起误判；未接入根依赖的模块追加在后
- 单模块失败不中断。一个模块红不代表别的模块没问题，跑完再汇总
- 状态只有 `PASS` / `FAIL`（附错误首行）/ `TIMEOUT`，报告里**不允许出现"未跑"**
- 只有目录缺 `cjpm.toml` 才算 `N/A`，且要写判据
- 每个模块的日志留在 `/tmp/sweep_<module>.log`，报告里引用失败模块的那一行

审计本身也逐模块：每个模块一份 `<module>/expected-api.txt`，`surface_audit.sh` 对每个模块的 `.so` 各跑一次。**先 `--mode build` 再审计**，否则审的是上一轮的产物。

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
cat > /mnt/d/docs/work/cangjie/projects/fountain/f_cache/expected-api.txt <<'EOF'
...文件内容...
EOF

# 写法二：必须从 Windows 侧发起时，把上面整段存成 .sh，再执行
MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -- bash /mnt/d/docs/work/cangjie/projects/fountain/skills/.write_allowlist.sh
```

**不要把 heredoc 内联进 `bash -lc '...'`**：经 Git Bash 转发后重定向会失败（实测 `/tmp/x.cj: No such file or directory`）。同理，命令里含 `$`、`$(...)`、`$?` 时也必须走写法二，否则变量会在本地 shell 被提前展开成空串。

落盘后立刻核对三件事：`file` 显示 UTF-8 且不带 CRLF；`wc -c` 非 0（编辑器偶发写空文件）；`cjpm build` 能过。`.cj` 文件必须带 Apache 2.0 头且在 `package` 之前。

**改完必须重新 `cjpm build` 再跑 `surface_audit.sh`**——审计对象是编译产物，不重建就是在审旧库，结论会假性通过。

## 流程

1. **构建出真实产物**。审计只认编译结果，不认源码推断。`cjpm build` 后产物在 `<module>/target/release/<模块>@<org>/` 下，动态库名形如 `lib<模块>@<org>.so`。
2. **生成白名单初稿**并人工确认：
   ```bash
   scripts/surface_audit.sh --emit-allowlist '<lib.so>' > <module>/expected-api.txt
   ```
   逐条判断：公共 API 保留（含 `@C` 导出、被下游直接调用的类型），内部实现删除。前缀通配写 `f_cache_*`。
3. **跑审计**：`scripts/surface_audit.sh '<lib.so>' <module>/expected-api.txt`。退出码 1 即存在违例，违例清单在输出末段。
4. **依赖取证**：`python3 scripts/dep_inventory.py <module_dir> --lib '<lib.so>'` 生成待查表，再按表逐条查 NVD / GitHub Advisory / 厂商公告，把链接与结论回填。
5. **给结论**：每个检查项一行，三列——结论（通过/违例/未判定）、证据（命令 + 关键输出）、待办。没有证据的行必须写"未判定"，不要写成通过。
6. **固化**：`expected-api.txt` 进仓库；审计脚本进 PR 流水线；依赖表进发版检查单。

## 判据与红线

- **禁止 `ldd`**。它会触发目标库的加载器行为，等于执行被检查的代码。只解析：`readelf -d`、`nm -D`、`objdump`。
- **禁止无来源的 CVE**。编号、CVSS、修复版本三者必须来自可打开的页面并附链接。查不到就写"未验证"，不要给编号——编号看起来最像证据，也最容易被编造。
- **CVE 检索必须可复现**。不要用 `keywordSearch=pcre2` 随手搜（实测同一台机器三次运行给出三组不同 CVE，因为关键词检索结果不完整）。按 CPE 拉全量再按版本区间过滤：
  ```bash
  curl -s "https://services.nvd.nist.gov/rest/json/cves/2.0?virtualMatchString=cpe:2.3:a:pcre:pcre2&resultsPerPage=200"
  ```
  报告里记录查询 URL 与 `totalResults`，否则下一个人拿到的是另一组结论。产物里出现第三方库（`strings` 或 NEEDED 里看到 `pcre2`/`zlib`/`openssl`）就走这一步。
- **导出符号数量本身不是问题**。143 个导出既可能是正常 API 面，也可能是泄漏，只有白名单能判定。
- **strip 不是解法**。`strip --strip-unneeded` 对 `.dynsym` 无效；导出面只能靠 `-fvisibility=hidden`、显式导出标注、version script（`global: api; local: *;`）收敛。
- **测试代码不进发布产物**。检查有没有把 `@Bench`/`@Test` 注册编译进 release：这类注册会带来对 `libcangjie-std-unittest` 的硬依赖，`readelf -d` 的 NEEDED 里能直接看到。
- **间接依赖要追两层**。`NEEDED` 只给直接依赖；SDK 静态链接进来的库（如 `pcre2`）不出现在 NEEDED 里，但会随正则能力进入进程。用 `strings '<lib.so>' | grep -iE 'pcre2|zlib|openssl'` 粗查版本串，再查 CVE。

## 常见错误

| 错误 | 后果 | 正确做法 |
|---|---|---|
| 读源码判断"应该导出什么" | 与实际符号表不符，漏报最危险的意外导出 | 以 `nm -D --defined-only` 的实测集合为准 |
| 用 `ldd` 看依赖 | 加载恶意/损坏库时可执行其构造代码 | `readelf -d` 解析 NEEDED |
| 只查 `cjpm.toml` 里的依赖 | 漏掉 SDK 与镜像里的第三方 | 叠加 NEEDED + 字符串扫描 + 工具链版本 |
| 把审计脚本输出直接当报告 | 没有结论与待办，下一个人无法接手 | 三列结论表，未判定项单列 |
| 白名单一次写死不再更新 | API 演进后要么误报要么被整体忽略 | 每次改公共 API 都在同一 PR 更新白名单 |

## 测试后必做：写优化方案

审计跑完（不论通过还是违例）必须落一份优化方案到 `docs/review/<yyyy-MM-dd>/<module>.md`：

- `<yyyy-MM-dd>` 取运行当天，`<module>` 取模块目录名（如 `f_cache`）
- **文件已存在时不要覆盖**：追加一节 `## 测试驱动的优化方案（加固审计 HH:MM）`；同标题小节已存在则替换该小节
- 这一条不是可选项。没有落盘 = 这次审计只完成了一半，下一个人无法从对话记录里取到结论

必需小节，缺一不可：

1. **模块覆盖表与命令**：64 个模块逐行（模块 / 状态 / 命令 / 结果），与 `module_sweep.sh` 的 TSV 对齐，表里不许出现"未跑"；再写构建了什么、审计了哪些产物、退出码
2. **结论摘要**：通过 / 违例 / 未判定各几条，违例逐条列出
3. **优化方案**：每条给出「位置（`文件:行号` 或符号名）、证据（命令输出片段）、改法、优先级 P0–P2、验收方式」
4. **未验证项与下一步**：哪些没查（如间接依赖、其他架构产物）、为什么没查

硬规则：没有证据的条目不写，宁可写"未判定"；优化方案要能被别人直接执行，不能只写"建议收敛导出面"这种无法验收的话。

## 优化方案之后：修复流水线

方案落盘只是第一步。只要方案里有 P0/P1 条目，就必须走完下面五步才算这次审计结束；一条都没有时，在方案里写"本次无可执行项"即可，**不要为空变更建分支**——空变更只是噪音。

1. **建隔离工作区**（**REQUIRED SUB-SKILL:** `using-git-worktrees`）
   先在源工作区记下源分支：`git rev-parse --abbrev-ref HEAD`（例如 `sts/1.3.x`），写进方案头部。分支名用 `fix/<module>-<主题>-<yyyyMMdd>`，worktree 放 `.worktrees/<同名>`（与仓库既有 `feature/*` 的做法一致）。进入 worktree 后确认 `git status --porcelain` 为空、`cjpm test` 在基线上是绿的。

2. **按 TDD 改**（**REQUIRED SUB-SKILL:** `test-driven-development`）
   每条 P0/P1 先写一条会失败的用例，看到红灯再写最小实现。加固类条目最常见的可回归判据是脚本：导出面用 `surface_audit.sh` 退出码由 1 变 0，加固项用 `readelf` 的断言，依赖项用"NEEDED 里不再出现某个库"。

3. **走 OpenSpec 全流程**（**REQUIRED SUB-SKILL:** `openspec`）
   `openspec update` → `openspec list --json`。**若有在途变更，先问用户是继续它、归档它，还是允许并行开新的**，不要自己决定。随后 `openspec new change "<module>-<kebab 主题>"`，把方案条目逐条写成 tasks；propose 完成后**停下等用户评审**，评审通过才进入 apply。apply 之后 `openspec validate <name> --strict`（或走 `openspec-verify-change`），再 `openspec archive <name>`。

4. **合入并推送源分支**
   合并前在源工作区确认 `git status --porcelain` 为空——源检出可能被别的会话共用，**不要用 `git stash` 清理**，非空就停下来问。然后 `git fetch origin`、`git merge --no-ff fix/<分支名>`、`cjpm test` 全绿、`git push origin <源分支>`。推送前用 `git log --oneline origin/<源分支>..HEAD` 确认只含本次提交。

5. **回填**：把 worktree 路径、分支名、OpenSpec 变更名、合并提交号写回 `docs/review/<yyyy-MM-dd>/<module>.md` 对应条目的"验收方式"列。

红线：不删除 worktree、不删除分支、不强推；合并冲突解不了就停在这个状态并汇报，不要在源分支上 `--theirs` 糊过去；测试没全绿不许合。

## 产物

- `<module>/expected-api.txt`：导出符号基线，随 Git 演进
- `docs/review/<yyyy-MM-dd>/<module>.md`：测试驱动的优化方案（必产出）
- 一份 markdown 结论：检查项 / 结论 / 证据 / 待办
- 依赖取证表：组件 / 来源 / 版本 / 取证状态 / 链接

## 随包资源

- `scripts/surface_audit.sh`：导出面与加固基线检查，支持 `--emit-allowlist`
- `scripts/module_sweep.sh`：逐模块执行 `cjpm build`/`cjpm test`，产出覆盖 TSV；`--list` 打印 64 个模块的执行顺序（59 个 `f_*` + `fboot`/`fdbm`/`fmq`/`fprobe`/`fhydra`），另两个技能共用这一个脚本
- `scripts/dep_inventory.py`：解析 `cjpm.toml`/`cjpm.lock` 生成待查表，只列事实不猜 CVE
