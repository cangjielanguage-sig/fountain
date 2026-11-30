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

## 执行环境

两种环境执行同一组命令，只是入口不同：

| 场景 | 入口 |
|---|---|
| Windows 开发机 | `wsl -d Ubuntu-24.04 -- bash -lc '<命令>'` |
| 鸿蒙 PC（融合开发引擎） | 引擎终端内直接执行，不要加 `wsl` 前缀 |

前置动作两边一样，必须先激活环境，否则 `cjpm`/`cjc` 不在 PATH：

```bash
source <fountain>/cangjie.sh    # 融合开发环境用仓库自带脚本；鸿蒙本机用 cangjie-hmos.sh
cj env 1.3.0 1.3.0              # 参数是 SDK 版本 与 stdx 版本，按仓库当时版本取
```

Windows 侧传给 WSL 的命令里含有 `$(...)` / `$?` 时，外层要用脚本文件执行，否则会被本地 shell 提前展开：把命令写进 `probe.sh`，再 `wsl -d Ubuntu-24.04 -- bash <绝对路径>`（配合 `MSYS_NO_PATHCONV=1`）。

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

## 产物

- `<module>/expected-api.txt`：导出符号基线，随 Git 演进
- 一份 markdown 结论：检查项 / 结论 / 证据 / 待办
- 依赖取证表：组件 / 来源 / 版本 / 取证状态 / 链接

## 随包资源

- `scripts/surface_audit.sh`：导出面与加固基线检查，支持 `--emit-allowlist`
- `scripts/dep_inventory.py`：解析 `cjpm.toml`/`cjpm.lock` 生成待查表，只列事实不猜 CVE
