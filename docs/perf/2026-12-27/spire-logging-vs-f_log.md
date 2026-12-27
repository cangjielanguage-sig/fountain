# Spire logging 与 fountain::f_log 性能对比（2026-12-27）

## 1. 范围与环境

- 目标：在同一进程中对比 Spire 日志模块（`soulsoft_extensions_logging` + `soulsoft_extensions_logging_console`）与 fountain `f_log` 的**逐条日志调用开销**与**启用控制台输出时的吞吐/并发表现**。
- 工具链：WSL2 Ubuntu 24.04，Intel Core Ultra 7 155H（22 vCPU），15 GiB RAM；`cjc 0.0.7 (cjcj)`、`cjpm 1.3.0-alpha.08`，stdx 为 `stdx/cjcj/linux_x86_64_cjnative`。
- 构建：`-O2 --dy-std -Woff unused -ldl`；f_log 来自本 worktree（分支 `perf/log-bench`，HEAD 489c8ad0c 的 `f_log` 源码）；Spire 日志模块来自 `D:/docs/work/cangjie/projects/spire`。构建副本在 `/tmp`（Spire 模块沿用 `static`→`dynamic`、移除 `-lcangjie-dynamicLoader-opensslFFI` 的构建适配）。
- 基准程序：`.autocode/perf/log-bench`（可执行文件 `main`），消息为 104 字节的 `MVC.accessLog:GET:/helloworld?; consumes:None; params:[]; returned:helloworld; status:200; elapsed:123us`。

## 2. 方法

- 两种模式：
  - `disabled`：日志级别设为 `ERROR`，循环调用 `debug(MSG)`（验证禁用级别调用的短路成本）；每轮 1,000,000 条。
  - `enabled`：日志级别设为 `INFO`，循环调用 `info(MSG)`，实际格式化并写入控制台；单线程每轮 100,000 条，8 线程每轮总计 400,000 条（每线程 50,000 条）。
- 控制台输出统一重定向到 `/dev/null`，不带磁盘 I/O；stdout 的格式化、入队、后台写线程仍全部执行。每次 `enabled` 校验（N=100）确认 f_log 与 Spire 都恰写出 310 行（10 预热 + 3×100 轮，包含 `MVC.accessLog` 文本）。
- 每轮前预热 `n/10` 次，正式 3 轮，每轮间隔 `sleep(300ms)` 排空异步队列，取 3 轮耗时中位数；`ns/op = 总耗时(ns) / n`，多线程时 `n` 为所有线程合计调用数（吞吐 = 每秒所有线程合计算出的日志条数）。
- f_log 配置：
  - `disabled` 与 `enabled_simple`：只有 console appender，`logger_appender_BenchConsole_pattern='%m'`（仅消息，`enabled_simple` 用于对比 pattern 开销）；
  - `enabled`（默认对比项）：console appender，pattern `[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m`。
- Spire 配置：`LoggerFactory.create { builder => setMinimumLevel(Info/Error); addConsole() }`，默认 `SimpleConsoleFormatter`（包含级别/分类/换行缩进）。
- 原始数据：优化前基线见第 3.1 节表格；优化后运行保存在 `.autocode/perf/results_optimized/`（同 `.autocode/perf/results/`，每次运行 3 轮纳秒数见同名 `.txt`）。

> 说明：第 3–5 节记录的是优化前基线（f_log 源码取自 `489c8ad0c`）；f_log 优化后的同基准结果见第 6 节。

## 3. 结果

### 3.1 汇总表

| 库 | 模式 / pattern | 线程 | 每轮调用数 | 3 轮耗时（ms） | 中位 ns/op | 中位吞吐（条/s） |
| --- | --- | ---: | ---: | --- | ---: | ---: |
| f_log | disabled | 1 | 1,000,000 | 136.63 / 118.71 / 113.60 | **118.7** | 8,424,000 |
| Spire | disabled | 1 | 1,000,000 | 55.26 / 55.82 / 50.34 | **55.3** | 18,096,000 |
| f_log | disabled | 8 | 1,000,000 | 291.80 / 295.25 / 291.98 | **292.0** | 3,425,000 |
| Spire | disabled | 8 | 1,000,000 | 19.35 / 12.14 / 12.45 | **12.45** | 80,329,000 |
| f_log | enabled（完整 pattern） | 1 | 100,000 | 832.61 / 839.45 / 834.72 | **8,347** | 119,800 |
| Spire | enabled（默认 formatter） | 1 | 100,000 | 353.32 / 348.75 / 347.49 | **3,487** | 286,700 |
| f_log | enabled（完整 pattern） | 8 | 400,000 | 4399.51 / 4421.92 / 4418.18 | **11,045** | 90,500 |
| Spire | enabled（默认 formatter） | 8 | 400,000 | 745.92 / 738.75 / 733.57 | **1,847** | 541,500 |
| f_log | enabled（`%m` 简化 pattern） | 1 | 100,000 | 355.67 / 354.12 / 359.07 | **3,557** | 281,200 |
| f_log | enabled（`%m` 简化 pattern） | 8 | 400,000 | 2552.01 / 2594.23 / 2541.68 | **6,380** | 156,700 |

### 3.2 关键比值

- **禁用级别调用（单线程）**：Spire 55.3 ns/op，f_log 118.7 ns/op，Spire 快 **2.15×**。
- **禁用级别调用（8 线程合计）**：Spire 80.3M 条/s（12.45 ns/op），f_log 3.43M 条/s（292 ns/op），Spire 快 **23.4×**；f_log 从 1 线程到 8 线程吞吐反而从 8.42M/s 降到 3.43M/s（0.41×，负扩展），Spire 则从 18.1M/s 升到 80.3M/s（4.44×）。
- **启用控制台输出（默认/完整格式）**：单线程 Spire 3,487 vs f_log 8,347 ns/op（Spire **2.39×**）；8 线程 Spire 541.5k vs f_log 90.5k 条/s（Spire **5.98×**）。
- **f_log pattern 成本**：同样启用控制台输出，f_log 完整 pattern（8,347 ns/op）比 `%m`（3,557 ns/op）慢 **2.35×**（单线程）；Spire 默认 formatter 在单线程与 f_log `%m` 基本持平（3,487 vs 3,557 ns/op，Spire 快约 2%）。
- **启用输出并发扩展**：f_log `%m` 从 1 线程 281.2k/s 降到 8 线程 156.7k/s（0.56×），完整 pattern 从 119.8k/s 降到 90.5k/s（0.76×）；Spire 从 286.7k/s 升到 541.5k/s（1.89×）。

## 4. 分析与结论

1. **禁用级别路径**：Spire 在 logger 层即按启用列表/`isEnabled` 过滤，未启用的调用不做定位、格式化与入队，因此开销接近普通虚调用（52–55 ns/op）。f_log 的 `LoggerAppenderFacade.append` 在 `logLevelEnabled` 短路之前就把消息闭包投递到 `ArrayBlockingQueue`（由后台线程消费后因级别不匹配而丢弃），因此即使关闭日志仍有约 115–120 ns/op 的成本；多线程共享队列锁进一步导致负扩展（8 线程降至 292 ns/op）。
2. **启用级别路径**：单线程下两者启用控制台的绝对吞吐在同一量级（f_log `%m` 3.56 µs/op vs Spire 3.49 µs/op）。f_log 使用带日期时间解析的完整 LogPattern 时格式化开销明显增加（+4.8 µs/op，2.35×）；Spire 默认 `SimpleConsoleFormatter` 的开销从结果看更接近 f_log 的 `%m`。
3. **并发场景**：Spire 的 8 线程启用输出提升到约 54.2 万条/s（受单一 console writer 线程限制，未到 8×），而 f_log 在两个 pattern 下并发都倒退，说明 f_log 的同步入队/锁竞争是并发请求下日志热路径的主要瓶颈。这也与此前端到端结果一致：去掉 f_log 依赖的 `f_mvc_nolog` 在 128 并发达到 256,785 req/s，而带日志 f_mvc 仅 59–72k req/s（见 `docs/perf/2026-12-27/spire-mvc-f_mvc_nolog-benchmark.md`）。
4. **建议**：在热路径上（如 f_mvc 的 accessLog/调试日志）使用 f_log 前应显式按 `logLevelEnabled` 短路；更根本的改进是让 `LoggerAppenderFacade` 在入队前检查级别，并降低多线程控制台/文件 appender 的队列锁竞争（无锁/分片队列或按线程缓冲）；accessLog 应做成可配置关闭或延迟格式化。

## 5. 局限与复现

- 本基准只测控制台 appender（Spire 该插件仅含 console provider；f_log 还支持文件/TCP/UDP/Unix，可另测）。控制台输出重定向到 `/dev/null`，不代表真实终端/文件 I/O 带宽；异步队列长度分别为 f_log 默认 1024、Spire 默认 2500。
- 单机 WSL、进程内微基准，未启用 CPU 隔离；3 轮中位数仍在低开销项（50 ns 级）存在约 10% 波动，8 线程测试受线程调度影响但差距远超波动。
- 复现脚本：`.autocode/perf/{prep_logbench.sh,build_logbench.sh,run_logbench.sh,run_flog_simple.sh,verify_logs.sh,run_all.sh}`；优化后结果 `.autocode/perf/results_optimized/`。

## 6. f_log 优化后结果（2026-12-27）

在 worktree `.worktrees/perf-log-bench`（分支 `perf/log-bench`）中对 `f_log` 源码做了优化，并用同一基准、同一参数重新构建测量。

### 6.1 优化内容

- `f_log/src/base/Logger.cj`、`AbstractLogger.cj`：把 `logLevelEnabled(level)` 短路前移到 `Logger.append` 及 `AbstractLogger.append/appendString` 入口。禁用级别不再构造 `() -> String` 闭包、不取 `DateTime.now()`/线程 id；字符串日志新增 `appendString` 快速路径，直接传递 `String`。
- `f_log/src/base/LoggerAppenderFacade.cj`、`LoggerWrapper.cj`：`LoggerAppenderFacade` 改为继承 `AbstractLogger`，不再继承 `AsyncLogger` 并省去第二层任务队列，直接把日志转发给已启用的 appender；`log(record)` 按 appender 级别过滤；`LoggerWrapper` 透传 `appendString`。
- `f_log/src/base/AsyncLogger.cj`：移除 `ArrayBlockingQueue<() -> Unit>` 闭包任务队列与每次日志的 `append` 闭包分配；改为按行入队的 `ArrayBlockingQueue<Array<Byte>>`。每个线程用 `ThreadLocal<LineBuffer>` 拼接整行，行尾 `\0` 时提交一次；后台线程批量取出连续多行写入并 flush。保留 `loggerAsyncTimeout`/`loggerAsyncTimeoutPolicy` 的 AlwaysWaiting/Discard/Abort 队列满策略。
- `f_log/src/base/LogPattern.cj`：`TimeLogPart` 在构造时把常见格式（`yyyy`/`yy`/`MM`/`dd`/`HH`/`mm`/`ss`/`S`/`SS`/`SSS` 及字面量）编译为 `FastTimeFormat`，格式化时直接拼数字；遇到不支持的时间字段或年份超出 0..9999 时退回标准 `DateTime.format(format)`，输出与 std 保持一致。
- `f_log/src/base/AbstractLogger.cj`：`locks` 由 `ConcurrentHashMap<String, Mutex>` 按 tag 取锁简化为单个 `Mutex` 字段。
- `f_log/src/output/LogWriterImpl.cj`：`writeString` 改用 `String.unsafeBytes()`，避免 `toArray()` 的逐次拷贝。
- `f_log/README.md`、`f_log/README_en.md`：同步更新 `LoggerAppenderFacade` 与异步队列说明。

### 6.2 优化前后对比

下表为同一基准、同一轮连续运行的 3 轮中位数；Spire 列取本次优化后运行（`results_optimized/`），优化前 f_log 列取自第 3.1 节基线。

| 库 / 模式 / pattern | 线程 | 每轮调用数 | 优化前 f_log（ns/op） | 优化后 f_log（ns/op） | 优化后 Spire（ns/op） | 优化后 f_log vs Spire |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| f_log disabled（Spire ERROR） | 1 | 1,000,000 | 118.7 | **34.2** | 63.1 | f_log 快 1.85× |
| f_log disabled（Spire ERROR） | 8 | 1,000,000 | 292.0 | **6.9** | 20.8 | f_log 快 3.02× |
| f_log enabled（完整 pattern）/ Spire 默认 formatter | 1 | 100,000 | 8,347 | **2,997.5** | 3,783.6 | f_log 快 1.26× |
| f_log enabled（完整 pattern）/ Spire 默认 formatter | 8 | 400,000 | 11,045 | **865.5** | 1,672.2 | f_log 快 1.93× |
| f_log enabled（`%m` 简化 pattern） | 1 | 100,000 | 3,557 | **442.0** | — | 比自身优化前快 8.05× |
| f_log enabled（`%m` 简化 pattern） | 8 | 400,000 | 6,380 | **807.5** | — | 比自身优化前快 7.90× |

吞吐（中位数）：

| 指标 | 优化前 f_log | 优化后 f_log | 优化后 Spire | 优化后 f_log / Spire |
| --- | ---: | ---: | ---: | ---: |
| disabled 1 线程（条/s） | 8.42M | **29.28M** | 15.84M | 1.85× |
| disabled 8 线程（条/s） | 3.43M | **145.29M** | 48.09M | 3.02× |
| enabled 完整 pattern 1 线程（条/s） | 119.8k | **333.6k** | 264.3k | 1.26× |
| enabled 完整 pattern 8 线程（条/s） | 90.5k | **1,155k** | 598.0k | 1.93× |
| enabled `%m` 1 线程（条/s） | 281.2k | **2,262.5k** | — | — |
| enabled `%m` 8 线程（条/s） | 156.7k | **1,238.4k** | — | — |

### 6.3 分析

1. 禁用级别从约 118.7 ns/op 降到 34.2 ns/op（单线程 3.47×），8 线程从 292.0 ns/op 降到 6.9 ns/op（42×），并且从“并发负扩展”变为正常扩展（8 线程吞吐 145.3M 条/s，接近单线程 29.3M 的 5 倍）；原因是禁用调用在入口处短路，不再投入共享队列，也没有锁/队列竞争。
2. 启用输出时，单线程完整 pattern 从 8.35 µs/op 降到 3.00 µs/op（2.78×），8 线程从 11.05 µs/op 降到 0.87 µs/op（12.8×）；主要收益来自去掉闭包任务队列与二次入队、`StringBuilder` 数字拼接替代每条日志的 `DateTime.format` 格式解析，以及整行批量写出。`%m` 简化 pattern 达到 0.44 µs/op，说明固定调用/入队成本已明显下降。
3. 优化后 f_log 在全部可比项上都快于 Spire：单线程完整 pattern 约快 1.26×，8 线程约快 1.93×；禁用调用单线程快 1.85×、8 线程快 3.02×。注意 f_log 完整 pattern 每行实际写出的字节数仍多于 Spire（本轮 310 行校验：f_log 46,190 字节 vs Spire 41,850 字节），即 f_log 在格式化内容更多的情况下仍取得更高吞吐。
4. 剩余开销中，按 `profile_patterns.sh` 的拆解（单线程 10 万条），`%m` 约 50 ms、增加日期时间约 +80 ms、增加 `[%level-%name]` 约 +70 ms、增加 `%tid` 约 +20 ms、完整 pattern 约 285 ms；若后续继续优化，可减少 pattern 分段写入与每行 `String` 中间对象（仍以不改变输出为前提）。

### 6.4 校验与局限

- 输出一致性：`verify_logs.sh` 确认 Spire 310 行 / 41,850 字节；f_log 完整 pattern 310 行 / 46,190 字节，样例 `[INFO-bench]2026/12/27,07:44:06.863067363|2;MVC.accessLog:...`；f_log `%m` 310 行 / 32,550 字节，与优化前校验口径一致。
- 本轮最终测量（`results_optimized/`）3 轮耗时：flog disabled t1 `[37.9, 34.2, 29.7]` ms、t8 `[12.8, 6.9, 5.8]` ms；flog enabled t1 `[301.5, 299.8, 297.1]` ms、t8 `[381.8, 332.7, 346.2]` ms；Spire disabled t1 `[75.0, 63.1, 62.0]` ms、t8 `[26.1, 20.8, 19.4]` ms；Spire enabled t1 `[382.8, 378.4, 377.3]` ms、t8 `[668.9, 687.7, 655.7]` ms。
- 局限仍同第 5 节：只测 console appender 且输出重定向 `/dev/null`，WSL 上 8 线程及 50 ns 级结果有波动（此前测量中 Spire disabled t8 曾低至约 12 ms，本轮 f_log 最低 5.8 ms）；所有优化均在 `f_log` 内部，未改变 `Logger`/`LoggerConfig` 的配置项与对外日志调用签名。优化改动尚未提交，仍在 worktree `.worktrees/perf-log-bench` 的工作区中。

## 7. 1–128 线程性能表现（2026-12-27）

### 7.1 方法

- 线程数取 1、2、4、8、16、32、64、128。每轮总调用数固定：disabled 模式 4,000,000 次（每线程调用数从 4,000,000 递减到 31,250），enabled 模式 102,400 次（每线程从 102,400 递减到 800）；各线程数均整除，无截断。
- disabled：日志级别设为 `ERROR`，循环调用 `debug(MSG)`；enabled：级别设为 `INFO`，循环调用 `info(MSG)`。f_log 使用完整 pattern `[%level-%name]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m`，Spire 使用 `addConsole()` 默认 `SimpleConsoleFormatter`。
- 每轮前预热 `n/10` 次，正式 3 轮取中位数，每轮间隔 `sleep(300ms)` 排空异步队列；控制台输出重定向到 `/dev/null`；线程创建与 join 计入每轮耗时；`ns/op = 轮耗时 / 总调用数`，吞吐 = 总调用数 / 轮耗时（多线程为所有线程合计）。
- 额外测量 f_log 的 `%m` 简化 pattern（同样 `n=102,400`），用于区分高线程下降来自格式化还是异步队列。
- 脚本：`.autocode/perf/run_threads_bench.sh`；原始数据：`.autocode/perf/results_threads/`。

### 7.2 disabled 模式结果（调用 `debug`，级别 `ERROR`，每轮 4,000,000 次）

| 线程 | f_log 中位耗时 ms | f_log ns/op | f_log 吞吐（条/s） | Spire 中位耗时 ms | Spire ns/op | Spire 吞吐（条/s） | Spire/f_log 耗时比 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 118.15 | 29.5 | 33,855,677 | 214.11 | 53.5 | 18,681,564 | 1.81× |
| 2 | 63.64 | 15.9 | 62,853,205 | 111.69 | 27.9 | 35,811,929 | 1.76× |
| 4 | 41.07 | 10.3 | 97,392,973 | 77.83 | 19.5 | 51,394,387 | 1.90× |
| 8 | 35.98 | 9.0 | 111,170,417 | 68.20 | 17.1 | 58,649,433 | 1.90× |
| 16 | 23.27 | 5.8 | 171,899,296 | 43.15 | 10.8 | 92,692,067 | 1.85× |
| 32 | 21.79 | 5.4 | 183,583,386 | 43.81 | 11.0 | 91,293,376 | 2.01× |
| 64 | 20.82 | 5.2 | 192,110,133 | 41.67 | 10.4 | 96,000,396 | 2.00× |
| 128 | 18.58 | 4.6 | 215,296,157 | 40.48 | 10.1 | 98,818,357 | 2.18× |

### 7.3 enabled 模式结果（调用 `info`，级别 `INFO`，每轮 102,400 次）

| 线程 | f_log 中位耗时 ms | f_log ns/op | f_log 吞吐（条/s） | Spire 中位耗时 ms | Spire ns/op | Spire 吞吐（条/s） | Spire/f_log 耗时比 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 302.93 | 2,958.3 | 338,033 | 389.41 | 3,802.8 | 262,964 | 1.29× |
| 2 | 131.72 | 1,286.4 | 777,392 | 179.17 | 1,749.7 | 571,522 | 1.36× |
| 4 | 58.86 | 574.8 | 1,739,839 | 226.75 | 2,214.3 | 451,602 | 3.85× |
| 8 | 74.56 | 728.1 | 1,373,428 | 228.39 | 2,230.3 | 448,361 | 3.06× |
| 16 | 123.32 | 1,204.3 | 830,330 | 235.20 | 2,296.8 | 435,382 | 1.91× |
| 32 | 114.83 | 1,121.4 | 891,782 | 219.44 | 2,143.0 | 466,639 | 1.91× |
| 64 | 134.53 | 1,313.7 | 761,195 | 228.63 | 2,232.7 | 447,892 | 1.70× |
| 128 | 182.41 | 1,781.3 | 561,383 | 238.89 | 2,332.9 | 428,645 | 1.31× |

f_log `%m` 简化 pattern（enabled，102,400 次）参考：

| 线程 | f_log `%m` 中位耗时 ms | ns/op | 吞吐（条/s） |
| ---: | ---: | ---: | ---: |
| 1 | 53.47 | 522.2 | 1,914,982 |
| 2 | 42.13 | 411.4 | 2,430,763 |
| 4 | 63.42 | 619.3 | 1,614,664 |
| 8 | 84.07 | 821.0 | 1,217,981 |
| 16 | 90.89 | 887.6 | 1,126,644 |
| 32 | 105.34 | 1,028.7 | 972,121 |
| 64 | 134.13 | 1,309.9 | 763,412 |
| 128 | 192.86 | 1,883.4 | 530,951 |

### 7.4 分析

1. **disabled 扩展性**：两者都随线程数增加而吞吐上升，并在 16–32 线程后趋缓（机器为 22 vCPU，32 线程起已超配）。f_log 从 1 线程 33.9M 条/s 升到 128 线程 215.3M 条/s（6.4×），Spire 从 18.7M 条/s 升到 98.8M 条/s（5.3×）；f_log 在全部 8 个线程数上都快于 Spire，领先幅度 1.76×–2.18×。
2. **enabled 扩展性**：两条曲线都受单后台控制台写线程/队列背压限制，但到达方式不同。f_log 在 4 线程达到峰值 1,739,839 条/s（574.8 ns/op），随后逐步下降到 128 线程 561,383 条/s（1,781.3 ns/op，为峰值的 0.32×）；Spire 在 2 线程达到峰值 571,522 条/s（1,749.7 ns/op），4–128 线程基本在 428k–467k 条/s 区间波动。f_log 峰值吞吐约为 Spire 的 3.0×，在 4 线程耗时比为 3.85×；全部线程数上 f_log 都快于 Spire，4 线程领先最多（3.85×），128 线程仍快 1.31×。
3. **高线程数下降的来源**：f_log `%m` 简化 pattern 的峰值也出现在 2 线程（2,430,763 条/s），之后随线程数增加持续下降，128 线程仅 530,951 条/s；说明 16 线程以上的下降主要来自共享异步队列与单一控制台消费者在高并发下的竞争/背压，而不是 `FastTimeFormat` 格式化本身。Spire 由于单消费者自身体系更早饱和（2 线程后就进入 ~450k 条/s 平台），继续增加线程时吞吐下降不明显。
4. **综合结论**：f_log 在禁用级别场景的线程扩展优于 Spire（最高快 2.18×），启用控制台输出时在 4 线程左右达到最佳（1.74M 条/s，约 575 ns/op），1–128 线程全区间都对 Spire 保持领先（1.29×–3.85×）；如果业务日志量大，建议控制并发日志写入线程数在 4–8 左右，避免 32+ 线程争用同一个异步控制台队列。

### 7.5 局限

- 本轮采用固定总调用数，高线程数时每线程调用量很小（enabled 在 128 线程时每线程仅 800 次），线程创建/回收开销占比上升；若改为每线程固定调用数，曲线形状可能略有不同，但已足以反映队列竞争趋势。
- 仅测 console appender 且输出重定向 `/dev/null`；真实文件/TCP appender、终端输出或磁盘写入会成为更强的瓶颈，需另行测量。
- 高线程数（16+）在 WSL 22 vCPU 上存在调度噪声，3 轮中位数中个别轮次波动较大（例如 f_log enabled 128 线程 170.9–194.5 ms），结论以趋势和量级为主。

## 8. f_log 快速格式化路径优化（2026-12-27，对比 JDK 27 + Log4j2 2.26.1）

### 8.1 优化内容

- `f_log/src/output/LineBuffer.cj` 新增 `LineBuffer`（可复用的字节行缓冲，`appendInt` 直接写十进制数字）与 `LineOutputStream` 接口；`SyncQueueOutputStream` 实现 `LineOutputStream.submitLine(bytes)`，整行一次入队，不再经过“每段一次 `ThreadLocal.get()` + 写 `LineBuffer` + `\0` 触发二次拷贝刷新”的旧路径。
- `f_log/src/base/LogPattern.cj`：`LogPattern` 编译时生成独立 `FastPart` token 列表，新增 `generateFast(name, level, message: String, now, tid, buf)`；level/name/message、字面量、`%tid`、时间、换行直接写入 `LineBuffer`，不逐段调用 `LogWriter`，不构造日期 `StringBuilder`/中间 `String`。
- `FastTimeFormat` 新增 `appendTo(buf, dt)`：一次性 `ensure(totalLen)` 后按字节下标写数字/字面量，并只读取格式实际需要的时间字段；`DateTime` 字段改用 `dt.date`（year/month/day 一次计算）与 `dt.time`（hour/minute/second 一次计算），避免此前 6 次重复的日期换算。年份超出 0..9999 时回退标准 `DateTime.format`。`LogPattern.generate` 旧路径保持兼容（`LogPattern_test` 使用的接口不变）。
- `f_log/src/output/LogWriterImpl.cj` 增加每线程 `currentLine()/submitLine()`；`AbstractLogger.writeLine` 在无异常时走快速路径，有异常时回退原 `pattern.generate + appendException + '\0'` 路径，保证异常输出语义不变。

### 8.2 结果（enabled，完整 pattern，每轮 102,400 次，3 轮中位数）

测试口径同第 7 节；Log4j2 使用 2.26.1（`Console + AsyncAppender(bufferSize=1024, blocking=true)`，pattern `[%p-%c]%d{yyyy/MM/dd,HH:mm:ss.SSS}|%tid;%m%n`，JDK 27 Corretto 27.0.1.1.4，默认 JVM，预热一整轮）。f_log 列取最新一轮，1 线程括号内为另一轮的波动值：

| 线程 | f_log 优化前 ns/op（第 7 节） | f_log 优化后 ns/op | f_log 条/s | Log4j2 2.26.1 ns/op | Log4j2 条/s | f_log / Log4j2 吞吐比 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 2,958.3 | 662.8（另一轮 530.6） | 1,508,742 | 891.1 | 1,122,155 | 1.34× |
| 2 | 1,286.4 | 408.5 | 2,447,689 | 990.1 | 1,010,020 | 2.42× |
| 4 | 574.8 | 578.2 | 1,729,426 | 1,258.3 | 794,709 | 2.18× |
| 8 | 728.1 | 702.5 | 1,423,567 | 2,047.0 | 488,515 | 2.91× |
| 16 | 1,204.3 | 830.6 | 1,203,981 | 3,042.3 | 328,702 | 3.66× |
| 32 | 1,121.4 | 1,009.7 | 990,433 | 5,708.9 | 175,165 | 5.65× |
| 64 | 1,313.7 | 1,208.4 | 827,555 | 9,164.0 | 109,122 | 7.58× |
| 128 | 1,781.3 | 2,077.7 | 481,310 | 12,383.5 | 80,752 | 5.96× |

- 单线程 enabled 从 2,958.3 ns/op 降到约 530–663 ns/op，完整 pattern 输出由 149 字节/行保持完全一致（`verify_logs.sh`：310 行 / 46,190 字节）；1–128 线程全部超过 Log4j2（1.34×–7.58×）。
- `%d{yyyy/MM/dd,HH:mm:ss.SSS}%m` 从约 133 ms/10 万条降到约 42 ms/10 万条，与 `%m` 的差异已收窄到噪声范围；完整 pattern 约 53 ms/10 万条（一轮），说明剩余开销主要来自日志入口、时钟/队列/后台写线程而非格式化。
- 注：disabled 路径未改动（仍约 29.5 ns/op）；Log4j2 的 disabled 数值 0.4–3.5 ns/op 是 JDK JIT 内联/提升后的结果，与 AOT 的 f_log 不可直接比较，本次目标为 enabled 实际输出路径。

## 9. disabled 路径级别缓存优化（2026-12-27）

- `LoggerWrapper` 在创建 facade 和 `refresh()` 时缓存六个级别的启用布尔值（`fastTrace/fastDebug/fastInfo/fastWarn/fastError/fastFatal`）；`Logger.debug/info/warn/error/trace/fatal(String)` 在 `Logger` 基类中直接检查缓存字段，命中启用才进入 `appendString` 快速路径，禁用时不再经过 `LoggerWrapper -> facade.load() -> appender.logLevelEnabled -> stdx enabled` 的多次虚调用与原子读取。
- `Logger.cj` 中单字符串日志方法保持非 open，避免调用方每次经虚表分发；非 `LoggerWrapper` 的其他 `AbstractLogger` 子类保持原 `logLevelEnabled` 路径。
- 实测（`result_fast/`，`cjc 0.0.7`）：disabled 1 线程从 26.2 ns/op 降到约 2.18 ns/op（另一次单线程复测约 1.96 ns/op），128 线程约 0.47 ns/op（2,111M 条/s）；16 线程及以上已快于 Log4j2（如 64 线程 0.43 vs 1.9 ns/op，128 线程 0.47 vs 3.5 ns/op），1–8 线程仍略慢（Log4j2 0.5–0.6 ns/op，JDK JIT 将静态级别检查内联/消除后的近空循环）。enabled 1 线程约 517.7 ns/op（1,931,670 条/s），2 线程约 426.1 ns/op（2,346,682 条/s），128 线程约 1,746.8 ns/op（572,481 条/s）。
- `f_log/README.md` 与 `README_en.md` 已覆盖为上述最新数据；输出经 `verify_logs.sh` 校验仍为 310 行 / 46,190 字节。
