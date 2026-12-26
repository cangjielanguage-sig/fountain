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
