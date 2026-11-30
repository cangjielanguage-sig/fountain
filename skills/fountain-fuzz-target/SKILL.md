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

## 执行环境

| 场景 | 入口 |
|---|---|
| Windows 开发机 | `wsl -d Ubuntu-24.04 -- bash -lc '<命令>'` |
| 鸿蒙 PC（融合开发引擎） | 引擎终端直接执行，不加 `wsl` 前缀 |

Windows 传给 WSL 的命令含 `$` 时，先写进 `.sh` 文件再 `MSYS_NO_PATHCONV=1 wsl -d Ubuntu-24.04 -- bash <路径>`，否则变量会在本地被展开成空串。

## 常见错误

| 错误 | 后果 | 正确做法 |
|---|---|---|
| 在 Windows 上直接 `cjc` | stdx.fuzz 不支持该平台，链接直接失败 | 走 WSL 或融合开发引擎 |
| 漏 `--whole-archive` | `undefined reference to LLVMFuzzerRunDriver` | 按上面的命令整包引入 |
| 目标里 `throw` 表示"输入非法" | 第一次非法输入就终止整个 fuzz 会话 | 非法输入 `return 0`，只有真缺陷才抛 |
| 不插桩 | 覆盖率恒为零，引擎退化为随机尝试 | 必带 `--sanitizer-coverage-inline-8bit-counters` |
| 只跑一次 60 秒就下结论 | 绝大多数缺陷不会在这个窗口内出现 | 接 nightly，按周看产出 |
| 把 crash 文件提交进仓库 | 仓库膨胀，且 artifact 不是回归用例 | 转成 `@Test` 常量用例后丢弃 artifact |

## 随包资源

- `assets/fuzz_target.cj`：可编译的目标模板，含"非法输入 return 0 / 真缺陷抛异常"的分离写法
